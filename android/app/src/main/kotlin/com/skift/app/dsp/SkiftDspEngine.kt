package com.skift.app.dsp

import android.content.Context
import android.content.Intent
import android.media.AudioAttributes
import android.media.AudioFormat
import android.media.AudioManager
import android.media.AudioTrack
import android.media.MediaCodecList
import android.media.Spatializer
import android.media.audiofx.AudioEffect
import android.os.Build
import android.os.Process
import android.provider.Settings
import androidx.annotation.OptIn
import androidx.media3.common.C
import androidx.media3.common.audio.AudioProcessor
import androidx.media3.common.util.UnstableApi
import androidx.media3.exoplayer.audio.AudioCapabilities
import com.skift.app.audio.bitperfect.BitPerfectMode
import com.skift.app.audio.bitperfect.BitPerfectOutput
import com.skift.app.audio.bitperfect.BitPerfectSettings
import com.skift.app.visualizer.SkiftAudioFftTap
import com.ryanheise.just_audio.AudioPlayer
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicBoolean
import java.util.concurrent.atomic.AtomicInteger
import kotlin.math.max
import kotlin.math.roundToInt

/**
 * Coordinates Media3 ExoPlayer real-time [SkiftDspAudioProcessor] instances,
 * the `com.skift.app/sound_lab_dsp` Flutter [MethodChannel], and the dedicated
 * pause-tail [AudioTrack] that lets Reverb and Delay tails ring out audibly the
 * moment music playback is suddenly paused.
 */
@OptIn(UnstableApi::class)
object SkiftDspEngine : AudioPlayer.AudioProcessorProvider {

    const val CHANNEL_NAME = "com.skift.app/sound_lab_dsp"

    private val processors = ConcurrentHashMap<String, SkiftDspAudioProcessor>()
    @Volatile
    private var activeProcessor: SkiftDspAudioProcessor? = null
    @Volatile
    private var currentParams: SkiftDspParams = SkiftDspParams()

    @Volatile internal var settings = SoundLabSettings(emptyMap<Any,Any>(),currentParams)
        private set
    private var lastTelemetryMs = -1L
    private var lastTelemetry: Map<String, Any>? = null

    internal var presets: PresetRuntime? = null
        private set

    override fun onPresetTrack(id: String) { presets?.track(id) }

    private fun applyPreset(raw: PresetParams) {
        val params = SkiftDspParams.fromMap(raw)
        updateAllParams(if ("volumeBoost" in raw) params else
            params.copy(volumeBoost = currentParams.volumeBoost),raw)
    }

    fun install(context: Context) {
        appContext = context.applicationContext
        AudioPlayer.audioProcessorProvider = this
        DvcController.install(context.applicationContext) {
            republishForDvcChange()
        }
        if (presets == null) {
            presets = PresetRuntime(context.applicationContext, ::applyPreset)
            presets?.start()
        }
    }

    private fun republishForDvcChange() {
        // Use the latest coherent preset on the same queue as normal edits.
        // A volume change must never cancel a pending spatial update.
        spatialControlExecutor.execute {
            val seq = spatialSyncSeq.get()
            val snapshot = settings
            for (proc in processors.values) publish(proc, snapshot, seq)
        }
    }

    override fun onAudioSessionIdChanged(playerId: String, audioSessionId: Int) {
        DvcController.onSessionChanged(playerId, audioSessionId)
    }

    override fun onAudioOutputReconfiguring(playerId: String) {
        DvcController.onOutputReconfiguring(playerId)
    }

    private val tailGeneration = AtomicInteger(0)
    private val tailDraining = AtomicBoolean(false)
    @Volatile
    private var tailThread: Thread? = null

    private val spatialSyncSeq = AtomicInteger(0)
    private val spatialControlExecutor = Executors.newSingleThreadScheduledExecutor { r ->
        Thread(r, "SkiftSpatialControl").apply { isDaemon = true }
    }

    @Volatile
    private var appContext: Context? = null
    @Volatile
    private var hwAtmosActive: Boolean = false
    @Volatile
    private var customFirWavPath: String? = null
    @Volatile
    private var spatializerListenerRegistered: Boolean = false

    fun attachToFlutterEngine(binaryMessenger: BinaryMessenger, context: Context? = null) {
        if (context != null) {
            appContext = context.applicationContext
            registerSpatializerListenerIfSupported(context.applicationContext)
            refreshHardwareAtmosState()
        }
        AudioPlayer.audioProcessorProvider = this
        if (context != null) install(context)
        val channel = MethodChannel(binaryMessenger, "com.skift.app/sound_lab_presets")
        presets?.notifySelection = { key -> channel.invokeMethod("onSelection", key) }
        // A cached Dart isolate can outlive its Activity. Reconcile the UI
        // with the current service selection without publishing a new DSP plan.
        presets?.session?.let { session ->
            if (session.preview == null) {
                channel.invokeMethod("onReattach", session.key.takeIf { session.draft == null })
            }
        }
        channel.setMethodCallHandler { call, result ->
            try {
                result.success(presets?.control(call.method, call.arguments as? Map<*,*> ?: emptyMap<Any,Any>()))
            } catch (ex: IllegalArgumentException) {
                result.error("preset", ex.message, null)
            }
        }
        MethodChannel(binaryMessenger, CHANNEL_NAME).setMethodCallHandler { call, result ->
            handleMethodCall(call, result)
        }
    }

    private fun registerSpatializerListenerIfSupported(ctx: Context) {
        if (spatializerListenerRegistered || Build.VERSION.SDK_INT < Build.VERSION_CODES.S_V2) return
        try {
            val am = ctx.getSystemService(Context.AUDIO_SERVICE) as? AudioManager ?: return
            val sp = am.spatializer
            val exec = Executors.newSingleThreadExecutor { r ->
                Thread(r, "SkiftSpatializerState").apply { isDaemon = true }
            }
            sp.addOnSpatializerStateChangedListener(
                exec,
                object : Spatializer.OnSpatializerStateChangedListener {
                    override fun onSpatializerEnabledChanged(spatializer: Spatializer, isEnabled: Boolean) {
                        refreshHardwareAtmosState()
                    }
                    override fun onSpatializerAvailableChanged(spatializer: Spatializer, isAvailable: Boolean) {
                        refreshHardwareAtmosState()
                    }
                }
            )
            spatializerListenerRegistered = true
        } catch (_: Throwable) {
        }
    }

    private fun refreshHardwareAtmosState() {
        val caps = queryAudioServiceCapabilities()
        val active = (caps["deviceDolbyAtmosDetected"] == true) ||
            ((caps["spatializerSupported"] == true) &&
                (caps["spatializerEnabled"] == true) &&
                (caps["spatializerAvailable"] == true))
        hwAtmosActive = active
        for (proc in processors.values) {
            proc.setHardwareAtmosActive(active)
        }
    }

    @Synchronized override fun createAudioProcessors(playerId: String): Array<AudioProcessor> {
        val proc = SkiftDspAudioProcessor(playerId)
        processors[playerId] = proc
        proc.submit(settings, spatialSyncSeq.get().toLong())
        proc.syncSpatialParams(currentParams, hwAtmosActive, customFirWavPath)
        if (activeProcessor==null) activeProcessor=proc
        // Inserted by wrapAudioSink upstream of Media3's PCM16 converter.
        return emptyArray()
    }

    internal fun processor(playerId: String) = checkNotNull(processors[playerId])

    internal fun watchGain(proc: SkiftDspAudioProcessor, generation: Long) {
        spatialControlExecutor.schedule({
            if (proc.reportGain(generation)) watchGain(proc, generation)
        }, 500, java.util.concurrent.TimeUnit.MILLISECONDS)
    }

    internal fun retryRelease(proc: SkiftDspAudioProcessor) {
        spatialControlExecutor.schedule({proc.releaseNative()},5,java.util.concurrent.TimeUnit.MILLISECONDS)
    }

    override fun onPlayerDisposed(playerId: String) {
        val removed = processors.remove(playerId)
        DvcController.onPlayerDisposed(playerId)
        if (removed != null) {
            spatialControlExecutor.execute { removed.releaseNative() }
            if (activeProcessor === removed) {
                cancelPauseTail(clearBuffers = true)
                activeProcessor = processors.values.firstOrNull()
            }
        }
    }

    internal fun isActiveProcessor(processor: SkiftDspAudioProcessor): Boolean {
        return activeProcessor === processor
    }

    internal fun onProcessorAudioFlow(processor: SkiftDspAudioProcessor) {
        activeProcessor = processor
        // If playback just resumed while a pause tail was still ringing out, stop
        // the tail AudioTrack cleanly without wiping the live DSP ring buffers.
        if (tailDraining.get()) {
            cancelPauseTail(clearBuffers = false)
        }
    }

    private fun handleMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "mixBass" -> {
                val amount = call.argument<Double>("cut") ?: 0.0
                call.argument<String>("player")?.let {
                    processors[it]?.setMixBass(amount.toFloat())
                }
                result.success(null)
            }
            "updateParams" -> {
                val map = call.arguments as? Map<*, *>
                if (map?.get("initial") == true && processors.isNotEmpty()) {
                    result.success(true)
                    return
                }
                if (map != null) presets?.update(map) ?: updateAllParams(SkiftDspParams.fromMap(map), map)
                result.success(true)
            }
            "setVolumeBoost" -> {
                val raw = (call.argument<Number>("volumeBoost"))?.toFloat() ?: 1f
                val safeBoost = if (raw.isFinite()) raw.coerceIn(1f, 2f) else 1f
                updateAllParams(currentParams.copy(volumeBoost = safeBoost))
                result.success(true)
            }
            "beginPauseTail" -> {
                val started = beginPauseTail()
                result.success(started)
            }
            "cancelPauseTail" -> {
                val clear = (call.argument<Boolean>("clearBuffers")) ?: false
                cancelPauseTail(clearBuffers = clear)
                result.success(true)
            }
            "clearBuffers" -> {
                cancelPauseTail(clearBuffers = true)
                SkiftAudioFftTap.clear()
                for (proc in processors.values) {
                    // Wait-free handoff so UI thread never blocks the real-time audio thread!
                    proc.requestClear()
                }
                result.success(true)
            }
            "setIndependentVolume" -> {
                val port = call.argument<Int>("port") ?: -1
                val enabled = call.argument<Boolean>("enabled") == true
                spatialControlExecutor.execute {
                    result.success(DvcController.setIndependentVolume(port, enabled))
                }
            }
            "getLabFrame" -> {
                val previous=call.argument<String>("token")
                val spectrum=call.argument<Boolean>("spectrum")==true
                val session=presets?.session
                val tier=when {
                    session?.preview!=null -> "Preview"
                    session?.draft!=null -> "Manual"
                    session?.key==null || session.key=="global" -> "Global"
                    session.key?.startsWith("song:")==true -> "Per-Song"
                    session.key==session.route.kind -> "Output Type"
                    else -> "Specific Device"
                }
                spatialControlExecutor.execute {
                    try {
                        var gr=0
                        var overload=false
                        var overFullScale=false
                        for (engine in processors.values) {
                            val meter=engine.meter()
                            gr=maxOf(gr,meter and 0x3fffffff)
                            overload=overload || (meter and 0x40000000)!=0
                            overFullScale=overFullScale || meter<0
                        }
                        val snapshot=settings
                        val proc = activeProcessor
                        val frame=mutableMapOf<String,Any>("gr" to gr/10000.0,
                            "overload" to overload, "overFullScale" to overFullScale,
                            "tier" to tier,"bypass" to snapshot.p.isBypassed,
                            "volumeBoost" to snapshot.p.volumeBoost.toDouble())
                        val level = DvcController.currentDb()
                        level?.bluetoothPort?.let {
                            frame["bluetoothPort"] = it
                            frame["independentVolume"] = level.localVolume
                        }
                        if (proc != null) {
                            frame["dvcActive"] = proc.dvcActive
                            frame["masterDb"] = proc.dvcMasterDb
                        }
                        if (proc?.fillLabFrame(frame,previous)!=true) {
                            frame["preview"]=true
                            val token="idle:${spatialSyncSeq.get()}"
                            if (previous!=token) {
                                NativeSoundLab.labResponse(0L,48000,snapshot.packed)?.let {
                                    frame["response"]=it
                                    frame["token"]=token
                                }
                            }
                        }
                        if (spectrum && frame["preview"]!=true) {
                            frame["spectrum"]=SkiftAudioFftTap.readLogSpectrumBands(48).toDoubleArray()
                        }
                        result.success(frame)
                    } catch(e: Exception) { result.error("lab_frame",e.message,null) }
                }
            }
            "getResponseCurve" -> {
                val points=(call.argument<Number>("points")?.toInt() ?: 512).coerceIn(256,512)
                val proc=activeProcessor
                spatialControlExecutor.execute { result.success(proc?.curve(points)) }
            }
            "getTelemetry" -> {
                val now = android.os.SystemClock.elapsedRealtime()
                if (now-lastTelemetryMs<34 && lastTelemetry!=null) {
                    result.success(lastTelemetry)
                    return
                }
                val proc = activeProcessor
                var flags=0
                var reduction=0
                for (engine in processors.values) {
                    val value=engine.meter()
                    flags=flags or value
                    reduction=maxOf(reduction,value and 0x3fffffff)
                }
                val limGr = reduction / 10000.0
                val sr = proc?.configuredRate ?: 48000
                val spatialTel = proc?.getNativeSpatialTelemetry() ?: emptyMap()
                lastTelemetryMs=now
                lastTelemetry=mapOf(
                        "gainReductionDb" to limGr,
                        "overload" to ((flags and 0x40000000)!=0),
                        "latencyFrames" to (proc?.latencyFrames ?: 0),
                        "queuedFrames" to (proc?.queuedFrames ?: 0),
                        "limiterGainReductionDb" to limGr,
                        "tailActive" to tailDraining.get(),
                        "sampleRate" to sr,
                        "activeProcessors" to processors.size,
                        "reverbWet" to currentParams.reverbWet.toDouble(),
                        "dvcActive" to (proc?.dvcActive == true),
                        "dvcMode" to (proc?.dvcMode ?: "off"),
                        "dvcMasterVolumeDb" to (proc?.dvcMasterDb ?: 0.0),
                        "isBypassed" to currentParams.isBypassed,
                        "spatialAudioService" to currentParams.spatialAudioService,
                        "dolbyOptiView" to currentParams.dolbyOptiView,
                        "nativeSpatialEngine" to NativeSpatialDsp.isLoaded,
                        "spatialTelemetry" to spatialTel,
                    )
                result.success(lastTelemetry)
            }
            "getSpatialTelemetry" -> {
                result.success(activeProcessor?.getNativeSpatialTelemetry() ?: emptyMap<String, Any>())
            }
            "loadSpatialFirWav" -> {
                val path = call.argument<String>("path")?.trim().orEmpty()
                if (path.isEmpty()) {
                    result.success(false)
                } else {
                    customFirWavPath = path
                    var ok = false
                    for (proc in processors.values) {
                        if (proc.loadFirWav(path)) ok = true
                    }
                    result.success(ok)
                }
            }
            "clearSpatialFirWav" -> {
                customFirWavPath = null
                for (proc in processors.values) {
                    proc.clearFirWav()
                }
                result.success(true)
            }
            "setHeadPose" -> {
                val yaw = (call.argument<Number>("yawDeg"))?.toFloat() ?: 0f
                val pitch = (call.argument<Number>("pitchDeg"))?.toFloat() ?: 0f
                for (proc in processors.values) {
                    proc.setHeadPose(yaw, pitch)
                }
                result.success(true)
            }
            "getSpectrumBands" -> {
                val count = (call.argument<Number>("bands"))?.toInt() ?: 48
                val stereo = call.argument<Boolean>("stereo") == true
                val drivers = call.argument<Boolean>("drivers") == true
                spatialControlExecutor.execute {
                    result.success(SkiftAudioFftTap.readLogSpectrumBands(count, stereo, drivers))
                }
            }
            "getAudioServiceCapabilities" -> {
                val caps = queryAudioServiceCapabilities()
                hwAtmosActive = (caps["deviceDolbyAtmosDetected"] == true) ||
                    ((caps["spatializerSupported"] == true) &&
                        (caps["spatializerEnabled"] == true) &&
                        (caps["spatializerAvailable"] == true))
                for (proc in processors.values) {
                    proc.setHardwareAtmosActive(hwAtmosActive)
                }
                result.success(caps)
            }
            "openSystemSpatialSettings" -> {
                result.success(openSystemSpatialSettings())
            }
            else -> result.notImplemented()
        }
    }

    private fun queryAudioServiceCapabilities(): Map<String, Any> {
        val ctx = appContext
        var spatializerSupported = false
        var spatializerEnabled = false
        var spatializerAvailable = false
        var headTrackerAvailable = false
        var deviceDolbyAtmosDetected = false
        var deviceDtsDetected = false
        var deviceDiracDetected = false
        var hardwareVendorLabel = ""
        var eac3JocSupported = false
        var ac4Supported = false
        var dtsBitstreamSupported = false
        var eac3JocDecoderSupported = false
        var eac3DecoderSupported = false
        var ac4DecoderSupported = false
        val spatialDecoderNames = linkedSetOf<String>()

        if (ctx != null) {
            try {
                val audioCaps = AudioCapabilities.getCapabilities(ctx, androidx.media3.common.AudioAttributes.DEFAULT, null)
                eac3JocSupported = audioCaps.supportsEncoding(C.ENCODING_E_AC3_JOC)
                ac4Supported = audioCaps.supportsEncoding(C.ENCODING_AC4)
                dtsBitstreamSupported = audioCaps.supportsEncoding(C.ENCODING_DTS) ||
                    audioCaps.supportsEncoding(C.ENCODING_DTS_HD)
            } catch (_: Throwable) {
            }
        }

        try {
            val codecList = MediaCodecList(MediaCodecList.REGULAR_CODECS)
            for (info in codecList.codecInfos) {
                if (info.isEncoder) continue
                for (rawType in info.supportedTypes) {
                    when (rawType.lowercase()) {
                        "audio/eac3-joc" -> {
                            eac3JocDecoderSupported = true
                            spatialDecoderNames.add(info.name)
                        }
                        "audio/eac3" -> {
                            eac3DecoderSupported = true
                            spatialDecoderNames.add(info.name)
                        }
                        "audio/ac4" -> {
                            ac4DecoderSupported = true
                            spatialDecoderNames.add(info.name)
                        }
                    }
                }
            }
        } catch (_: Throwable) {
        }

        if (ctx != null && Build.VERSION.SDK_INT >= Build.VERSION_CODES.S_V2) {
            try {
                val am = ctx.getSystemService(Context.AUDIO_SERVICE) as? AudioManager
                val sp = am?.spatializer
                if (sp != null) {
                    spatializerSupported =
                        sp.immersiveAudioLevel != Spatializer.SPATIALIZER_IMMERSIVE_LEVEL_NONE
                    spatializerEnabled = sp.isEnabled
                    spatializerAvailable = sp.isAvailable
                    headTrackerAvailable = sp.isHeadTrackerAvailable
                }
            } catch (_: Throwable) {
            }
        }

        try {
            val effects = AudioEffect.queryEffects()
            if (effects != null) {
                for (desc in effects) {
                    val combined = "${desc.name} ${desc.implementor} ${desc.uuid} ${desc.type}".lowercase()
                    if (combined.contains("dolby") ||
                        combined.contains("atmos") ||
                        combined.contains("9d4921da-8225-4f29-aefa-39537a04bcaa") ||
                        combined.contains("46d279d9-9be7-453d-9d7c-ef937f675587")
                    ) {
                        deviceDolbyAtmosDetected = true
                        if (hardwareVendorLabel.isEmpty()) {
                            hardwareVendorLabel = desc.name?.takeIf { it.isNotBlank() } ?: "Dolby Atmos"
                        }
                    }
                    if (combined.contains("dts")) {
                        deviceDtsDetected = true
                    }
                    if (combined.contains("dirac")) {
                        deviceDiracDetected = true
                    }
                }
            }
        } catch (_: Throwable) {
        }

        return mapOf(
            "spatializerSupported" to spatializerSupported,
            "spatializerEnabled" to spatializerEnabled,
            "spatializerAvailable" to spatializerAvailable,
            "headTrackerAvailable" to headTrackerAvailable,
            "deviceDolbyAtmosDetected" to deviceDolbyAtmosDetected,
            "deviceDtsDetected" to (deviceDtsDetected || dtsBitstreamSupported),
            "deviceDiracDetected" to deviceDiracDetected,
            "hardwareVendorLabel" to hardwareVendorLabel,
            "eac3JocSupported" to eac3JocSupported,
            "ac4Supported" to ac4Supported,
            "dtsBitstreamSupported" to dtsBitstreamSupported,
            "eac3JocDecoderSupported" to eac3JocDecoderSupported,
            "eac3DecoderSupported" to eac3DecoderSupported,
            "ac4DecoderSupported" to ac4DecoderSupported,
            "spatialDecoderNames" to spatialDecoderNames.toList(),
            "nativeSpatialEngineLoaded" to NativeSpatialDsp.isLoaded,
        )
    }

    private fun openSystemSpatialSettings(): Boolean {
        val ctx = appContext ?: return false
        return try {
            val panel = Intent(AudioEffect.ACTION_DISPLAY_AUDIO_EFFECT_CONTROL_PANEL).apply {
                putExtra(AudioEffect.EXTRA_PACKAGE_NAME, ctx.packageName)
                putExtra(AudioEffect.EXTRA_CONTENT_TYPE, AudioEffect.CONTENT_TYPE_MUSIC)
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            if (panel.resolveActivity(ctx.packageManager) != null) {
                ctx.startActivity(panel)
                true
            } else {
                val fallback = Intent(Settings.ACTION_SOUND_SETTINGS).apply {
                    addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                }
                ctx.startActivity(fallback)
                true
            }
        } catch (_: Throwable) {
            false
        }
    }

    @Synchronized fun updateAllParams(next: SkiftDspParams, raw: Map<*, *> = settings.raw) {
        val snapshot=SoundLabSettings(raw,next)
        settings=snapshot
        currentParams = next
        if (next.isBypassed || !next.hasAudibleTail) {
            cancelPauseTail(clearBuffers = next.isBypassed)
        }
        // Align Android OS Spatializer behavior so hardware Atmos/Spatializer activates
        // for Atmos/Resonance/Apple modes and NEVER double-processes our custom binaural HRIRs.
        val allowOsSpatializer = !next.isBypassed &&
            (next.spatialAudioService == "dolby_atmos" ||
                next.spatialAudioService == "dolby_resonance" ||
                next.spatialAudioService == "apple_spatial")
        AudioPlayer.setGlobalSpatializationBehavior(
            if (allowOsSpatializer) C.SPATIALIZATION_BEHAVIOR_AUTO else C.SPATIALIZATION_BEHAVIOR_NEVER
        )
        // Offload native spatial IR bank compilation onto a serial background thread
        // with sequence coalescing so rapid effect tapping never stalls the UI or audio pipeline.
        val seq = spatialSyncSeq.incrementAndGet()
        val atmosSnapshot = hwAtmosActive
        val firSnapshot = customFirWavPath
        spatialControlExecutor.execute {
            if (seq != spatialSyncSeq.get()) return@execute
            for (proc in processors.values) {
                if (seq != spatialSyncSeq.get()) return@execute
                publish(proc,snapshot,seq)
                proc.syncSpatialParams(next, atmosSnapshot, firSnapshot)
            }
        }
    }

    /**
     * Immediately takes over draining the active [SkiftDspAudioProcessor]'s live
     * reverb and stereo delay ring buffers into a dedicated stereo [AudioTrack] so
     * the acoustic tail audibly rings out when the user pauses ExoPlayer.
     */
    private fun publish(proc: SkiftDspAudioProcessor, snapshot: SoundLabSettings, seq: Int) {
        if (seq!=spatialSyncSeq.get()) return
        if (!proc.submit(snapshot,seq.toLong())) {
            spatialControlExecutor.schedule({publish(proc,snapshot,seq)},10,java.util.concurrent.TimeUnit.MILLISECONDS)
        }
    }

    fun beginPauseTail(): Boolean {
        if (BitPerfectOutput.status.value.active ||
            BitPerfectSettings.bitPerfectMode.value != BitPerfectMode.OFF
        ) {
            return false
        }
        val proc = activeProcessor ?: return false
        val params = currentParams
        if (!params.hasAudibleTail) return false

        // Invalidate any previous drain loop before starting a fresh one
        val myGen = tailGeneration.incrementAndGet()
        tailDraining.set(true)

        val worker = Thread(
            {
                drainTailLoop(proc, myGen)
            },
            "SkiftReverbTail-$myGen"
        ).apply {
            isDaemon = true
        }
        tailThread = worker
        worker.start()
        return true
    }

    fun cancelPauseTail(clearBuffers: Boolean) {
        tailGeneration.incrementAndGet()
        tailDraining.set(false)
        if (clearBuffers) {
            for (proc in processors.values) {
                proc.requestClear()
            }
        }
    }

    private fun drainTailLoop(proc: SkiftDspAudioProcessor, myGen: Int) {
        try {
            Process.setThreadPriority(Process.THREAD_PRIORITY_URGENT_AUDIO)
        } catch (_: Throwable) {
            // Non-fatal if OS restricts priority elevation
        }

        val sr = proc.configuredRate
        val minBufBytes = AudioTrack.getMinBufferSize(
            sr,
            AudioFormat.CHANNEL_OUT_STEREO,
            AudioFormat.ENCODING_PCM_16BIT,
        )
        if (minBufBytes <= 0) {
            tailDraining.set(false)
            return
        }

        val blockFrames = 512
        val pcm = ByteBuffer.allocateDirect(blockFrames*4).order(ByteOrder.nativeOrder())
        val bufferBytes = max(minBufBytes, blockFrames * 4 * 2)

        var track: AudioTrack? = null
        try {
            track = AudioTrack.Builder()
                .setAudioAttributes(
                    AudioAttributes.Builder()
                        .setUsage(AudioAttributes.USAGE_MEDIA)
                        .setContentType(AudioAttributes.CONTENT_TYPE_MUSIC)
                        .build()
                )
                .setAudioFormat(
                    AudioFormat.Builder()
                        .setEncoding(AudioFormat.ENCODING_PCM_16BIT)
                        .setSampleRate(sr)
                        .setChannelMask(AudioFormat.CHANNEL_OUT_STEREO)
                        .build()
                )
                .setTransferMode(AudioTrack.MODE_STREAM)
                .setBufferSizeInBytes(bufferBytes)
                .build()

            if (track.state != AudioTrack.STATE_INITIALIZED) {
                return
            }

            track.play()

            val p0 = currentParams
            val maxTailSec = max(
                p0.reverbDecaySec * 1.85f + 1.2f,
                if (p0.delayMix > 0.01f) (p0.delayTimeMs * 0.001f) * 8f + 1.5f else 1.5f,
            ).coerceIn(1.5f, 14.0f)
            val maxFrames = (maxTailSec * sr).roundToInt()

            var renderedFrames = 0

            while (renderedFrames < maxFrames) {
                val cancelled = tailGeneration.get() != myGen || !currentParams.hasAudibleTail

                if (cancelled) break
                pcm.clear()
                if (!proc.tail(pcm,blockFrames)) break
                val isLastBlock = renderedFrames+blockFrames>=maxFrames
                if (track.write(pcm,blockFrames*4,AudioTrack.WRITE_BLOCKING)<0) break

                renderedFrames += blockFrames

                if (isLastBlock) {
                    break
                }

            }
        } catch (_: Throwable) {
            // Safe cleanup in finally
        } finally {
            try {
                track?.pause()
                track?.flush()
                track?.release()
            } catch (_: Throwable) {
            }
            if (tailGeneration.get() == myGen) {
                tailDraining.set(false)
            }
        }
    }
}
