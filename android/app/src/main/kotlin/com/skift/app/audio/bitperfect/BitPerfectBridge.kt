package com.skift.app.audio.bitperfect

import android.content.Context
import android.content.Intent
import android.hardware.usb.UsbManager
import android.media.AudioDeviceInfo
import android.media.AudioManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import androidx.annotation.OptIn
import androidx.media3.common.util.UnstableApi
import androidx.media3.exoplayer.audio.AudioSink
import com.skift.app.audio.bitperfect.usb.DacDsdPreference
import com.skift.app.audio.bitperfect.usb.DacVolumePreference
import com.skift.app.audio.bitperfect.usb.UsbDacProfileStore
import com.skift.app.audio.bitperfect.usb.UsbDirectDevices
import com.skift.app.audio.dsd.DsdExtractorsFactory
import com.skift.app.audio.dsd.DsdPassthroughAudioRenderer
import com.skift.app.audio.pipeline.AudioPipelineProbe
import com.skift.app.audio.pipeline.LiveAudioForensics
import com.skift.app.dsp.SystemEqualizerManager
import com.ryanheise.just_audio.AudioPlayer
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import kotlin.math.roundToInt

internal fun shouldReconfigurePlayersForModeChange(
    previousMode: BitPerfectMode,
    newMode: BitPerfectMode,
    wasEngagedOrReady: Boolean,
    isEngagedOrReadyAfterChange: Boolean,
): Boolean {
    if (previousMode == newMode) return false
    return wasEngagedOrReady || isEngagedOrReadyAfterChange
}

/**
 * Flutter <-> Android bridge connecting Skift's UI and `just_audio` Media3
 * pipeline directly to Skift exact bit-perfect audio engine
 * ([BitPerfectRoutingSink], [BitPerfectAudioSink], [BitPerfectOutput],
 * [DacVolume], [UsbDirectDevices], Oboe AAudio Exclusive, libusb UAC1/UAC2,
 * Android 14 Bit-Perfect Mixer).
 */
@OptIn(UnstableApi::class)
object BitPerfectBridge :
    MethodChannel.MethodCallHandler,
    EventChannel.StreamHandler,
    AudioPlayer.AudioSinkWrapper {

    const val METHOD_CHANNEL = "com.skift.app/bit_perfect"
    const val EVENT_CHANNEL = "com.skift.app/bit_perfect_events"

    private val mainHandler = Handler(Looper.getMainLooper())
    private var appContext: Context? = null
    private var methodChannel: MethodChannel? = null
    private var eventChannel: EventChannel? = null
    @Volatile
    private var eventSink: EventChannel.EventSink? = null
    @Volatile
    private var livePollScheduled: Boolean = false

    private val liveTelemetryPoll = object : Runnable {
        override fun run() {
            livePollScheduled = false
            val st = BitPerfectOutput.status.value
            val flowing = st.active || st.openingUsb || LiveAudioForensics.isFlowingRecently()
            if (eventSink == null || !flowing) return
            pushStateToFlutter()
            scheduleLiveTelemetryPoll()
        }
    }

    private fun scheduleLiveTelemetryPoll() {
        val st = BitPerfectOutput.status.value
        val flowing = st.active || st.openingUsb || LiveAudioForensics.isFlowingRecently()
        if (livePollScheduled || eventSink == null || !flowing) return
        livePollScheduled = true
        mainHandler.postDelayed(liveTelemetryPoll, 750L)
    }

    /** Wait-free wakeup called from the normal DSP path so Live Forensics updates while playing. */
    internal fun notifyAudioFlowing() {
        if (livePollScheduled || eventSink == null) return
        mainHandler.post { scheduleLiveTelemetryPoll() }
    }

    private fun cancelLiveTelemetryPoll() {
        livePollScheduled = false
        mainHandler.removeCallbacks(liveTelemetryPoll)
    }

    @Volatile private var sourceTrackId: String? = null
    @Volatile private var sourceCodecName: String = "AAC-LC"
    @Volatile private var sourceSampleRate: Int = 44100
    @Volatile private var sourceBitDepth: Int = 16
    @Volatile private var sourceChannels: Int = 2
    @Volatile private var sourceBitrateKbps: Int = 130

    fun install(context: Context) {
        if (appContext != null) return
        val app = context.applicationContext
        appContext = app

        BitPerfectSettings.init(app)
        UsbDacProfileStore.init(app)
        UsbDirectDevices.init(app)
        BitPerfectOutput.watch(app)
        AudioPlayer.audioSinkWrapper = this
        AudioPlayer.extractorsFactoryWrapper = AudioPlayer.ExtractorsFactoryWrapper { delegate ->
            DsdExtractorsFactory(delegate)
        }
        AudioPlayer.extraAudioRenderersProvider = AudioPlayer.ExtraAudioRenderersProvider { handler, listener, sink ->
            arrayOf(DsdPassthroughAudioRenderer(handler, listener, sink))
        }
        AudioPlayer.decoderTelemetryListener = object : AudioPlayer.DecoderTelemetryListener {
            override fun onMediaTrackTransition(mediaId: String?) {
                AudioPipelineProbe.recordMediaTrackTransition(mediaId)
            }

            override fun onAudioDecoderInitialized(decoderName: String?) {
                AudioPipelineProbe.recordDecoderInitialized(decoderName)
            }

            override fun onAudioInputFormatChanged(
                sampleRateHz: Int,
                channelCount: Int,
                pcmEncoding: Int,
            ) {
                AudioPipelineProbe.recordAudioInputFormat(sampleRateHz, channelCount, pcmEncoding)
            }

            override fun onAudioInputFormatChanged(
                mediaId: String?,
                sampleRateHz: Int,
                channelCount: Int,
                pcmEncoding: Int,
            ) {
                AudioPipelineProbe.recordAudioInputFormat(sampleRateHz, channelCount, pcmEncoding, mediaId)
            }

            override fun onAudioTrackInitialized(
                encoding: Int,
                sampleRateHz: Int,
                channelConfig: Int,
                bufferSize: Int,
                offload: Boolean,
            ) {
                AudioPipelineProbe.recordAudioTrackInitialized(
                    encoding = encoding,
                    sampleRateHz = sampleRateHz,
                    channelConfig = channelConfig,
                    bufferSize = bufferSize,
                    offload = offload,
                )
            }

            override fun onAudioTrackInitialized(
                mediaId: String?,
                encoding: Int,
                sampleRateHz: Int,
                channelConfig: Int,
                bufferSize: Int,
                offload: Boolean,
            ) {
                AudioPipelineProbe.recordAudioTrackInitialized(
                    encoding = encoding,
                    sampleRateHz = sampleRateHz,
                    channelConfig = channelConfig,
                    bufferSize = bufferSize,
                    offload = offload,
                    mediaId = mediaId,
                )
            }
        }
        AudioPipelineProbe.onDecoderChanged = {
            pushStateToFlutter()
        }
    }

    fun attach(context: Context, messenger: BinaryMessenger) {
        install(context)
        val app = context.applicationContext
        SystemEqualizerManager.onActiveEffectStateChanged = {
            pushStateToFlutter()
        }
        AudioPlayer.onPreciseVolumeScaleChanged = Runnable {
            pushStateToFlutter()
        }
        AudioPipelineProbe.startBluetoothTracker(app)

        UsbDirectDevices.onChanged = {
            val wasEngagedOrReady = isBitPerfectEngagedOrReady()
            BitPerfectOutput.refreshReady(app)
            if (BitPerfectSettings.bitPerfectMode.value == BitPerfectMode.USB_DIRECT) {
                UsbDirectDevices.requestPermission(app)
            }
            if (wasEngagedOrReady || isBitPerfectEngagedOrReady()) {
                AudioPlayer.reconfigureAllPlayersGlobal()
            }
            pushStateToFlutter()
        }

        BitPerfectOutput.onStateChanged = {
            pushStateToFlutter()
        }
        DacVolume.onLevelChanged = {
            pushStateToFlutter()
        }

        if (BitPerfectSettings.bitPerfectMode.value == BitPerfectMode.USB_DIRECT) {
            UsbDirectDevices.requestPermission(app)
        }

        methodChannel?.setMethodCallHandler(null)
        eventChannel?.setStreamHandler(null)
        methodChannel = MethodChannel(messenger, METHOD_CHANNEL).also {
            it.setMethodCallHandler(this)
        }
        eventChannel = EventChannel(messenger, EVENT_CHANNEL).also {
            it.setStreamHandler(this)
        }
        pushStateToFlutter()
    }

    fun detach() {
        cancelLiveTelemetryPoll()
        AudioPipelineProbe.stopBluetoothTracker()
        SystemEqualizerManager.onActiveEffectStateChanged = null
        AudioPlayer.onPreciseVolumeScaleChanged = null
        methodChannel?.setMethodCallHandler(null)
        eventChannel?.setStreamHandler(null)
        eventSink = null
    }

    fun handleIntent(intent: Intent?) {
        val ctx = appContext ?: return
        if (intent?.action == UsbManager.ACTION_USB_DEVICE_ATTACHED) {
            if (BitPerfectSettings.bitPerfectMode.value != BitPerfectMode.OFF) {
                val smartMode = selectSmartActiveMode()
                if (smartMode != BitPerfectSettings.bitPerfectMode.value) {
                    applyBitPerfectMode(smartMode)
                    return
                }
                BitPerfectOutput.refreshReady(ctx)
                if (smartMode == BitPerfectMode.USB_DIRECT) {
                    UsbDirectDevices.requestPermission(ctx)
                }
            } else {
                BitPerfectOutput.refreshReady(ctx)
            }
            pushStateToFlutter()
        }
    }

    override fun wrapAudioSink(
        context: Context,
        playerId: String,
        normalSink: AudioSink,
    ): AudioSink {
        val bpSink = BitPerfectAudioSink(
            outputs = BitPerfectOutput.forContext(context),
            idleScheduler = AndroidIdleReleaseScheduler(),
        )
        val processor = com.skift.app.dsp.SkiftDspEngine.processor(playerId)
        return BitPerfectRoutingSink(com.skift.app.dsp.DspAudioSink(normalSink, processor), bpSink)
    }

    override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
        eventSink = events
        pushStateToFlutter()
        scheduleLiveTelemetryPoll()
    }

    override fun onCancel(arguments: Any?) {
        cancelLiveTelemetryPoll()
        eventSink = null
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "getTelemetry" -> result.success(buildPayload())
            "setBitPerfectEnabled" -> {
                val enabled = call.argument<Boolean>("enabled") ?: false
                applyBitPerfectEnabled(enabled)
                result.success(buildPayload())
            }
            "setBitPerfectMode" -> {
                val raw = call.argument<String>("mode")?.trim()?.uppercase().orEmpty()
                val mode = parseMode(raw)
                applyBitPerfectMode(mode)
                result.success(buildPayload())
            }
            "setConvertForLimitedDac" -> {
                val enabled = call.argument<Boolean>("enabled") ?: false
                BitPerfectSettings.setConvertForLimitedDac(enabled)
                if (isBitPerfectEngagedOrReady()) {
                    AudioPlayer.reconfigureAllPlayersGlobal()
                }
                pushStateToFlutter()
                result.success(buildPayload())
            }
            "setUsbAllowFixedVolume" -> {
                val enabled = call.argument<Boolean>("enabled") ?: false
                BitPerfectSettings.setUsbAllowFixedVolume(enabled)
                BitPerfectOutput.currentDacProfile(appContext)?.let { cur ->
                    BitPerfectOutput.applyActiveDacProfileUpdate(
                        cur.copy(
                            volumePreference = if (enabled) {
                                DacVolumePreference.FIXED_100
                            } else {
                                DacVolumePreference.AUTO
                            },
                        ),
                    )
                }
                if (enabled) {
                    BitPerfectOutput.clearFallback("volume_unavailable")
                }
                if (BitPerfectSettings.bitPerfectMode.value == BitPerfectMode.USB_DIRECT &&
                    isBitPerfectEngagedOrReady()
                ) {
                    AudioPlayer.reconfigureAllPlayersGlobal()
                }
                pushStateToFlutter()
                result.success(buildPayload())
            }
            "setKeepDacParked" -> {
                val enabled = call.argument<Boolean>("enabled") ?: false
                BitPerfectSettings.setKeepDacParked(enabled)
                BitPerfectOutput.currentDacProfile(appContext)?.let { cur ->
                    BitPerfectOutput.applyActiveDacProfileUpdate(cur.copy(keepDacParked = enabled))
                }
                pushStateToFlutter()
                result.success(buildPayload())
            }
            "setHardwareReplayGainEnabled" -> {
                val enabled = call.argument<Boolean>("enabled") ?: true
                BitPerfectSettings.setHardwareReplayGainEnabled(enabled)
                BitPerfectOutput.currentDacProfile(appContext)?.let { cur ->
                    BitPerfectOutput.applyActiveDacProfileUpdate(cur.copy(hardwareReplayGainEnabled = enabled))
                }
                pushStateToFlutter()
                result.success(buildPayload())
            }
            "setReplayGainOffsetDb" -> {
                val gainDb = (call.argument<Number>("gainDb"))?.toDouble()
                BitPerfectOutput.setReplayGainOffsetDb(gainDb)
                pushStateToFlutter()
                result.success(true)
            }
            "setDsdPreference" -> {
                val pref = DacDsdPreference.fromWire(call.argument<String>("preference"))
                BitPerfectSettings.setDsdPreference(pref)
                BitPerfectOutput.currentDacProfile(appContext)?.let { cur ->
                    BitPerfectOutput.applyActiveDacProfileUpdate(cur.copy(dsdPreference = pref))
                }
                if (BitPerfectSettings.bitPerfectMode.value == BitPerfectMode.USB_DIRECT &&
                    isBitPerfectEngagedOrReady()
                ) {
                    AudioPlayer.reconfigureAllPlayersGlobal()
                }
                pushStateToFlutter()
                result.success(buildPayload())
            }
            "setDsdPcmOptions" -> {
                call.argument<Int>("cutoffHz")?.let(BitPerfectSettings::setDsdPcmCutoffHz)
                call.argument<Int>("gainDb")?.let(BitPerfectSettings::setDsdPcmGainDb)
                if (isBitPerfectEngagedOrReady()) {
                    AudioPlayer.reconfigureAllPlayersGlobal()
                }
                pushStateToFlutter()
                result.success(buildPayload())
            }
            "setOversamplingOptions" -> {
                call.argument<String>("mode")?.let {
                    BitPerfectSettings.setOversamplingMode(OversamplingMode.fromWire(it))
                }
                call.argument<String>("filter")?.let {
                    BitPerfectSettings.setResamplerFilter(ResamplerFilterMode.fromWire(it))
                }
                call.argument<String>("dither")?.let {
                    BitPerfectSettings.setDitherMode(DitherMode.fromWire(it))
                }
                call.argument<String>("pcmToDsd")?.let {
                    BitPerfectSettings.setPcmToDsdMode(PcmToDsdMode.fromWire(it))
                }
                call.argument<Boolean>("dsp64Bit")?.let(BitPerfectSettings::setDsp64BitPrecision)
                if (isBitPerfectEngagedOrReady()) {
                    AudioPlayer.reconfigureAllPlayersGlobal()
                }
                pushStateToFlutter()
                result.success(buildPayload())
            }
            "getUsbXray" -> {
                result.success(BitPerfectOutput.activeUsbXray())
            }
            "setHardwareVolume" -> {
                val percent = (call.argument<Int>("percent") ?: 100).coerceIn(0, 100)
                val available = DacVolume.level.value != null
                if (available) {
                    DacVolume.set(percent / 100f)
                }
                result.success(available)
            }
            "requestUsbPermission" -> {
                val ctx = appContext
                if (ctx != null) {
                    UsbDirectDevices.forceRequestPermission(ctx)
                }
                result.success(true)
            }
            "setSourceMetadata" -> {
                val nextTrackId = call.argument<String>("trackId")?.takeIf { it.isNotBlank() }
                val nextCodec = call.argument<String>("codecName")?.takeIf { it.isNotBlank() } ?: sourceCodecName
                val nextRate = (call.argument<Int>("sampleRate") ?: sourceSampleRate).coerceAtLeast(8000)
                val nextBits = (call.argument<Int>("bitDepth") ?: sourceBitDepth).coerceIn(1, 32)
                val nextChannels = (call.argument<Int>("channels") ?: sourceChannels).coerceIn(1, 2)
                val trackOrFormatChanged =
                    (nextTrackId != null && nextTrackId != sourceTrackId) ||
                        !nextCodec.equals(sourceCodecName, ignoreCase = true) ||
                        nextRate != sourceSampleRate ||
                        nextBits != sourceBitDepth ||
                        nextChannels != sourceChannels
                sourceTrackId = nextTrackId ?: sourceTrackId
                sourceCodecName = nextCodec
                sourceSampleRate = nextRate
                sourceBitDepth = nextBits
                sourceChannels = nextChannels
                sourceBitrateKbps = (call.argument<Int>("bitrateKbps") ?: sourceBitrateKbps).coerceAtLeast(0)
                if (trackOrFormatChanged) {
                    AudioPipelineProbe.clearDecoder()
                }
                pushStateToFlutter()
                result.success(true)
            }
            else -> result.notImplemented()
        }
    }

    private fun applyBitPerfectEnabled(enabled: Boolean) {
        val target = if (!enabled) {
            BitPerfectMode.OFF
        } else {
            val current = BitPerfectSettings.bitPerfectMode.value
            if (current != BitPerfectMode.OFF) current else selectSmartActiveMode()
        }
        applyBitPerfectMode(target)
    }

    private fun isBitPerfectEngagedOrReady(): Boolean {
        val st = BitPerfectOutput.status.value
        return st.active || st.openingUsb || BitPerfectOutput.ready.value
    }

    private fun applyBitPerfectMode(mode: BitPerfectMode) {
        val previousMode = BitPerfectSettings.bitPerfectMode.value
        val wasEngagedOrReady = isBitPerfectEngagedOrReady()
        BitPerfectSettings.setBitPerfectMode(mode)
        val ctx = appContext
        if (ctx != null) {
            BitPerfectOutput.refreshReady(ctx)
            if (mode == BitPerfectMode.USB_DIRECT) {
                UsbDirectDevices.requestPermission(ctx)
            }
        }
        val isEngagedOrReadyAfterChange = isBitPerfectEngagedOrReady()
        if (shouldReconfigurePlayersForModeChange(
                previousMode = previousMode,
                newMode = mode,
                wasEngagedOrReady = wasEngagedOrReady,
                isEngagedOrReadyAfterChange = isEngagedOrReadyAfterChange,
            )
        ) {
            AudioPlayer.reconfigureAllPlayersGlobal()
        }
        pushStateToFlutter()
    }

    private fun selectSmartActiveMode(): BitPerfectMode {
        val ctx = appContext ?: return BitPerfectSettings.preferredActiveMode.value
        val usbAttached = UsbDirectDevices.manager(ctx)?.let(UsbDirectDevices::audioDevice) != null
        if (usbAttached) {
            val preferred = BitPerfectSettings.preferredActiveMode.value
            if (preferred == BitPerfectMode.USB_ANDROID && Build.VERSION.SDK_INT >= 34) {
                return BitPerfectMode.USB_ANDROID
            }
            return BitPerfectMode.USB_DIRECT
        }
        val audio = ctx.getSystemService(AudioManager::class.java)
        val wiredAttached = Build.VERSION.SDK_INT >= 27 &&
            audio?.getDevices(AudioManager.GET_DEVICES_OUTPUTS)?.any {
                it.type == AudioDeviceInfo.TYPE_WIRED_HEADPHONES ||
                    it.type == AudioDeviceInfo.TYPE_WIRED_HEADSET
            } == true
        if (wiredAttached) {
            return BitPerfectMode.DAP_EXCLUSIVE
        }
        return BitPerfectSettings.preferredActiveMode.value
    }

    private fun parseMode(raw: String): BitPerfectMode = when (raw) {
        "USB_DIRECT", "USBDIRECT" -> BitPerfectMode.USB_DIRECT
        "DAP_EXCLUSIVE", "DAPEXCLUSIVE", "AAUDIO_EXCLUSIVE" -> BitPerfectMode.DAP_EXCLUSIVE
        "USB_ANDROID", "USBANDROID", "ANDROID_MIXER" -> BitPerfectMode.USB_ANDROID
        else -> BitPerfectMode.OFF
    }

    fun pushStateToFlutter() {
        val sink = eventSink ?: return
        val payload = buildPayload()
        mainHandler.post {
            try {
                sink.success(payload)
            } catch (_: Throwable) {
            }
            val st = BitPerfectOutput.status.value
            if (st.active || st.openingUsb || LiveAudioForensics.isFlowingRecently()) {
                scheduleLiveTelemetryPoll()
            } else {
                cancelLiveTelemetryPoll()
            }
        }
    }

    fun buildPayload(): Map<String, Any?> {
        val mode = BitPerfectSettings.bitPerfectMode.value
        val status = BitPerfectOutput.status.value
        val hwVol = BitPerfectOutput.hardwareVolume.value
        val dacLevel = DacVolume.level.value
        val ready = BitPerfectOutput.ready.value

        val ctx = appContext
        val attachedUsbDevice = ctx?.let { UsbDirectDevices.manager(it)?.let(UsbDirectDevices::audioDevice) }
        val attachedUsbName = attachedUsbDevice?.productName?.takeIf { it.isNotBlank() }

        val outputModeCode = if (status.active || status.openingUsb) status.driverCode else 0

        val resolvedDeviceName = when {
            !status.deviceName.isNullOrBlank() -> status.deviceName
            attachedUsbName != null && mode == BitPerfectMode.USB_DIRECT -> attachedUsbName
            else -> "Standard Audio"
        }

        val hwVolSupported = hwVol?.available == true
        val swVolActive = status.softwareVolume || DacVolume.isSoftwareMode
        val liveAppliedGain = if (swVolActive) DacVolume.softwareGain() else status.appliedGain.toDouble()
        val softwareGainAttenuated = swVolActive && liveAppliedGain < 0.999
        val forensicSnap = LiveAudioForensics.snapshot()
        val wireBitDiffDetected = forensicSnap.wireIntegrityFrames > 0L && forensicSnap.wireBitDiffCount > 0L
        // Exact Skift separation + independent decoded-to-wire bit-diff enforcement:
        // `isExact` tracks PCM format/converter preservation and wire identity; software
        // volume is scored independently (-4 / -100) and blocks `isVerified` /
        // `isBitPerfectActive` without triggering the -12 PCM-altered penalty.
        val liveExact = status.exact && !wireBitDiffDetected
        val hwVolPercent = if (dacLevel != null) (dacLevel * 100f).roundToInt().coerceIn(0, 100) else 100
        val usbBus = if (outputModeCode == 1) BitPerfectOutput.activeUsbTelemetry() else null
        val usbBlocker = if (wireBitDiffDetected && outputModeCode == 1) {
            "WIRE_BIT_DIFF"
        } else {
            usbBus?.verificationBlocker(
                dacLimited = status.dacLimited,
                softwareGainAttenuated = softwareGainAttenuated,
            )
        }
        val verificationTier = when {
            status.openingUsb -> when (outputModeCode) {
                2 -> VerificationTier.EXCLUSIVE_REQUESTED
                3 -> VerificationTier.PLATFORM_REQUESTED
                4 -> VerificationTier.DIRECT_REQUESTED
                else -> VerificationTier.DIRECT_UNVERIFIED
            }
            outputModeCode == 1 -> if (usbBus != null && usbBlocker == null && !wireBitDiffDetected) {
                VerificationTier.VERIFIED
            } else {
                VerificationTier.DIRECT_UNVERIFIED
            }
            outputModeCode == 2 -> VerificationTier.EXCLUSIVE_REQUESTED
            outputModeCode == 3 -> VerificationTier.PLATFORM_REQUESTED
            outputModeCode == 4 -> VerificationTier.DIRECT_REQUESTED
            else -> null
        }
        // Only Direct USB with advancing frames passing all 8 runtime bus checks AND
        // zero decoded-to-wire bit diffs is verified.
        val liveVerified = status.active &&
            !status.openingUsb &&
            verificationTier == VerificationTier.VERIFIED &&
            liveExact &&
            !status.dacLimited &&
            !softwareGainAttenuated

        val activeAudioSessionId = runCatching { AudioPlayer.getActiveAudioSessionId() }.getOrDefault(0)
        val systemEqActive = runCatching {
            SystemEqualizerManager.isSystemEqActiveForSession(activeAudioSessionId)
        }.getOrDefault(false)
        val rootAudioEffectActive = runCatching {
            SystemEqualizerManager.isRootEffectActiveForSession(activeAudioSessionId)
        }.getOrDefault(false)
        val preciseVolumeScale = runCatching {
            AudioPlayer.getPreciseVolumeScaleGlobal().toDouble()
        }.getOrDefault(1.0)
        val activeDsdMode = when {
            status.dsdMode != DsdTransportMode.NONE -> status.dsdMode
            usbBus != null && usbBus.dsdMode != DsdTransportMode.NONE -> usbBus.dsdMode
            else -> DsdTransportMode.NONE
        }
        val activeDsdBitRate = when {
            status.dsdBitRate > 0 -> status.dsdBitRate
            usbBus?.dsdBitRate != null -> usbBus.dsdBitRate
            else -> 0
        }

        val effectiveSourceRate = if (status.sourceRateHz > 0) status.sourceRateHz else sourceSampleRate
        val effectiveSourceBits = if (status.sourceBits > 0) status.sourceBits else sourceBitDepth
        val probe = ctx?.let {
            AudioPipelineProbe.snapshot(
                context = it,
                requestedRateHz = effectiveSourceRate,
                requestedChannels = sourceChannels,
                requestedBitDepth = effectiveSourceBits,
            )
        } ?: emptyMap()

        val systemMixerRateHz = (probe["systemMixerRateHz"] as? Int) ?: 48000
        val actualTrackRateHz = (probe["actualOutputSampleRateHz"] as? Int) ?: 0
        val actualTrackBits = AudioPipelineProbe.actualOutputBitDepth()
        val effectiveOutputRate = when {
            status.sampleRateHz > 0 -> status.sampleRateHz
            actualTrackRateHz > 0 -> actualTrackRateHz
            else -> systemMixerRateHz
        }
        val effectiveOutputBits = when {
            status.outputBits > 0 -> status.outputBits
            actualTrackBits > 0 -> actualTrackBits
            else -> 16
        }

        val activeProfile = BitPerfectOutput.currentDacProfile(ctx)
        val usbXray = if (outputModeCode == 1) BitPerfectOutput.activeUsbXray() else null

        val payload = linkedMapOf<String, Any?>(
            "outputMode" to outputModeCode,
            "bitPerfectMode" to mode.name,
            "driverLabel" to (status.driver ?: defaultDriverLabel(mode)),
            "deviceName" to resolvedDeviceName,
            "codecName" to sourceCodecName,
            "sourceSampleRate" to effectiveSourceRate,
            "sourceBitDepth" to effectiveSourceBits,
            "sourceChannels" to sourceChannels,
            "bitrateKbps" to sourceBitrateKbps,
            "outputSampleRate" to effectiveOutputRate,
            "outputBitDepth" to effectiveOutputBits,
            "isBitPerfectActive" to (status.active && liveExact && !status.dacLimited && !softwareGainAttenuated),
            "isDirectActive" to status.active,
            "openingUsb" to status.openingUsb,
            "bitPerfectEnabled" to (mode != BitPerfectMode.OFF),
            "bitPerfectReady" to ready,
            "isExact" to liveExact,
            "isVerified" to liveVerified,
            "verificationTier" to verificationTier?.name,
            "dsdMode" to activeDsdMode.name,
            "dsdBitRate" to activeDsdBitRate,
            "systemEqActive" to systemEqActive,
            "rootAudioEffectActive" to rootAudioEffectActive,
            "preciseVolumeScale" to preciseVolumeScale,
            "isDacLimited" to status.dacLimited,
            "oversamplingActive" to status.oversamplingActive,
            "oversamplingMode" to BitPerfectSettings.oversamplingMode.value.wire,
            "resamplerFilter" to (status.resamplerFilter ?: BitPerfectSettings.resamplerFilter.value.wire),
            "ditherMode" to (status.ditherMode ?: BitPerfectSettings.ditherMode.value.wire),
            "pcmToDsdActive" to status.pcmToDsdActive,
            "pcmToDsdMode" to BitPerfectSettings.pcmToDsdMode.value.wire,
            "dsp64BitPrecision" to BitPerfectSettings.dsp64BitPrecision.value,
            "dsdPreference" to (activeProfile?.dsdPreference ?: BitPerfectSettings.dsdPreference.value).wire,
            "dsdPcmCutoffHz" to BitPerfectSettings.dsdPcmCutoffHz.value,
            "dsdPcmGainDb" to BitPerfectSettings.dsdPcmGainDb.value,
            "keepDacParked" to (activeProfile?.keepDacParked ?: BitPerfectSettings.keepDacParked.value),
            "hardwareReplayGainEnabled" to (activeProfile?.hardwareReplayGainEnabled ?: BitPerfectSettings.hardwareReplayGainEnabled.value),
            "hardwareReplayGainActive" to BitPerfectOutput.hardwareReplayGainActive,
            "hardwareReplayGainDb" to BitPerfectOutput.hardwareReplayGainAppliedDb,
            "dacProfileKey" to activeProfile?.dacKey,
            "fallbackReason" to status.fallbackReason,
            "convertForLimitedDac" to BitPerfectSettings.convertForLimitedDac.value,
            "usbAllowFixedVolume" to BitPerfectSettings.usbAllowFixedVolume.value,
            "isHardwareVolume" to hwVolSupported,
            "isSoftwareVolume" to swVolActive,
            "appliedGain" to liveAppliedGain,
            "hardwareVolumeSupported" to hwVolSupported,
            "hardwareVolumePercent" to hwVolPercent,
            "hardwareVolumeDb" to hwVol?.currentDb,
            "hardwareVolumeMinDb" to hwVol?.minDb,
            "hardwareVolumeMaxDb" to hwVol?.maxDb,
            "underrunCount" to (usbBus?.underruns?.toInt() ?: 0),
            "lostFrames" to (usbBus?.lostFrames ?: 0L),
            "shortUrbCount" to (usbBus?.shortUrbs?.toInt() ?: 0),
            "activeUrbsInFlight" to (usbBus?.activeUrbsInFlight ?: 0),
            "feedbackHz" to (usbBus?.feedbackHz ?: 0.0),
            "feedbackPpmCurrent" to (usbBus?.feedbackPpmCurrent ?: 0.0),
            "feedbackPpmJitter" to (usbBus?.feedbackPpmJitter ?: 0.0),
            "feedbackPpmHistory" to (usbBus?.feedbackPpmHistory ?: emptyList<Double>()),
            "effectiveRateHz" to (usbBus?.effectiveRateHz ?: 0.0),
            "lastTurnaroundUs" to (usbBus?.lastTurnaroundUs ?: 0L),
            "maxTurnaroundUs" to (usbBus?.maxTurnaroundUs ?: 0L),
            "uacVersion" to (usbBus?.uacVersion ?: 0),
            "clockVerified" to (usbBus?.clockVerified ?: false),
            "feedbackLocked" to (usbBus?.feedbackLocked ?: false),
            "payloadVerified" to (usbBus?.payloadVerified ?: false),
            "pacingMode" to usbBus?.pacingMode,
            "verificationBlocker" to usbBlocker,
            "streamElapsedMs" to (usbBus?.streamElapsedMs ?: 0L),
            "framesDelivered" to (usbBus?.framesDelivered ?: BitPerfectOutput.activeFramesDelivered()),
            "clockSourceId" to status.clockSourceId,
            "activeAltSetting" to status.activeAlternate,
            "usbXray" to usbXray,
            "nativeLibraryLoaded" to true,
        )
        payload.putAll(probe)
        payload.putAll(forensicSnap.toMap())
        return payload
    }

    private fun defaultDriverLabel(mode: BitPerfectMode): String = when (mode) {
        BitPerfectMode.OFF -> "Standard Audio"
        BitPerfectMode.USB_DIRECT -> BitPerfectDriver.USB_DIRECT.label
        BitPerfectMode.DAP_EXCLUSIVE -> BitPerfectDriver.AAUDIO_EXCLUSIVE.label
        BitPerfectMode.USB_ANDROID -> BitPerfectDriver.ANDROID_MIXER.label
    }
}
