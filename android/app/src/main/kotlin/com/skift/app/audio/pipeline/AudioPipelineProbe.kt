package com.skift.app.audio.pipeline

import android.content.Context
import android.media.AudioAttributes
import android.media.AudioDeviceInfo
import android.media.AudioFormat
import android.media.AudioManager
import android.media.AudioTrack
import android.media.Spatializer
import android.os.Build
import androidx.media3.common.C
import kotlin.math.abs
import kotlin.math.round

/**
 * Layer 1 (Data / Hardware Probe): collects authoritative Android audio route,
 * system mixer sample rate, Direct AudioTrack capability at the track's real
 * bit depth, USB endpoint capability, realtime Bluetooth A2DP codec telemetry
 * via [BluetoothAudioTracker], and media-ID-guarded Media3 decoder + AudioTrack
 * exactness stats ( `AudioOutputStatus` / `PrecisionAudioSink`).
 */
object AudioPipelineProbe {

    @Volatile var currentMediaId: String? = null
    @Volatile var decoderMediaId: String? = null
    @Volatile var decoderName: String? = null
    @Volatile var decoderOutputEncoding: String? = null
    @Volatile var decoderPcmEncoding: Int = C.ENCODING_INVALID
    @Volatile var decoderSampleRateHz: Int = 0
    @Volatile var decoderChannelCount: Int = 0

    @Volatile var audioTrackMediaId: String? = null
    @Volatile var actualAudioTrackEncoding: Int = C.ENCODING_INVALID
    @Volatile var actualAudioTrackSampleRateHz: Int = 0
    @Volatile var actualAudioTrackChannelCount: Int = 0
    @Volatile var actualAudioTrackBufferSize: Int = 0
    @Volatile var actualAudioTrackOffload: Boolean = false

    /**
     * True when the normal-path `SkiftDspAudioProcessor` performs a Float32
     * round-trip on non-16-bit integer PCM (always true in Skift's `DefaultAudioSink`
     * pipeline, where only stereo PCM16 has a zero-copy fast path).
     */
    @Volatile var normalPathUsesFloat32Dsp: Boolean = true

    /**
     * Null until observed on the current float-decoded track; latches to `false`
     * on the first sample that does not round-trip to 16-bit integer PCM, or
     * `true` once a non-silent exact block has been verified.
     */
    @Volatile var floatTo16ExactObserved: Boolean? = null

    val floatTo16Exact: Boolean get() = floatTo16ExactObserved == true

    private data class FormatSig(val sampleRateHz: Int, val channelCount: Int, val pcmEncoding: Int)
    private data class TrackSnap(
        val encoding: Int,
        val sampleRateHz: Int,
        val channelCount: Int,
        val bufferSize: Int,
        val offload: Boolean,
    )

    @Volatile private var previousTrackFormat: FormatSig? = null
    @Volatile private var previousAudioTrackSnap: TrackSnap? = null

    @Volatile var onDecoderChanged: (() -> Unit)? = null

    @Volatile private var bluetoothTracker: BluetoothAudioTracker? = null

    data class OutputExactness(
        val known: Boolean,
        val exact: Boolean,
        val detail: String?,
    )

    @Synchronized
    fun startBluetoothTracker(context: Context) {
        if (bluetoothTracker != null) {
            bluetoothTracker?.refreshCurrentDevice()
            return
        }
        val tracker = BluetoothAudioTracker(context.applicationContext) {
            onDecoderChanged?.invoke()
        }
        bluetoothTracker = tracker
        tracker.start()
    }

    @Synchronized
    fun stopBluetoothTracker() {
        bluetoothTracker?.stop()
        bluetoothTracker = null
    }

    /**
     * Resets track-specific decoder & AudioTrack telemetry on EVERY track
     * transition (including FLAC→FLAC format changes)
     * `AudioOutputStatus.onTrackTransition()`.
     */
    fun recordMediaTrackTransition(mediaId: String?) {
        val clean = mediaId?.trim()?.takeIf { it.isNotEmpty() }
        if (clean != null && clean == currentMediaId) return
        if (decoderSampleRateHz > 0 && decoderChannelCount > 0 && decoderPcmEncoding != C.ENCODING_INVALID) {
            previousTrackFormat = FormatSig(decoderSampleRateHz, decoderChannelCount, decoderPcmEncoding)
        }
        if (actualAudioTrackSampleRateHz > 0 && actualAudioTrackEncoding != C.ENCODING_INVALID) {
            previousAudioTrackSnap = TrackSnap(
                encoding = actualAudioTrackEncoding,
                sampleRateHz = actualAudioTrackSampleRateHz,
                channelCount = actualAudioTrackChannelCount,
                bufferSize = actualAudioTrackBufferSize,
                offload = actualAudioTrackOffload,
            )
        }
        currentMediaId = clean
        clearDecoder(preserveMediaId = true, preservePreviousTrack = true)
        if (!com.skift.app.audio.bitperfect.BitPerfectOutput.status.value.active) {
            LiveAudioForensics.reset()
        }
        onDecoderChanged?.invoke()
    }

    fun recordDecoderInitialized(name: String?) {
        val clean = name?.trim()?.takeIf { it.isNotEmpty() }
        if (decoderName != clean) {
            decoderName = clean
            onDecoderChanged?.invoke()
        }
    }

    fun recordAudioInputFormat(
        sampleRateHz: Int,
        channelCount: Int,
        pcmEncoding: Int,
        mediaId: String? = null,
    ) {
        val cleanId = mediaId?.trim()?.takeIf { it.isNotEmpty() }
        if (cleanId != null) {
            currentMediaId = cleanId
            decoderMediaId = cleanId
        }
        val encLabel = encodingLabel(pcmEncoding)
        val changed = decoderSampleRateHz != sampleRateHz ||
            decoderChannelCount != channelCount ||
            decoderOutputEncoding != encLabel ||
            decoderPcmEncoding != pcmEncoding
        decoderSampleRateHz = sampleRateHz
        decoderChannelCount = channelCount
        decoderOutputEncoding = encLabel
        decoderPcmEncoding = pcmEncoding
        // Gapless AudioTrack reuse: when Media3 transitions between two identical-format
        // tracks (e.g. FLAC 44.1/16 -> FLAC 44.1/16), DefaultAudioSink reuses the open
        // AudioTrack without re-firing onAudioTrackInitialized. Re-tag it ONLY when the
        // input format matches the previous track exactly.
        val prevFmt = previousTrackFormat
        val prevTrack = previousAudioTrackSnap
        if (cleanId != null &&
            actualAudioTrackSampleRateHz == 0 &&
            prevFmt != null &&
            prevTrack != null &&
            prevFmt.sampleRateHz == sampleRateHz &&
            prevFmt.channelCount == channelCount &&
            prevFmt.pcmEncoding == pcmEncoding
        ) {
            audioTrackMediaId = cleanId
            actualAudioTrackEncoding = prevTrack.encoding
            actualAudioTrackSampleRateHz = prevTrack.sampleRateHz
            actualAudioTrackChannelCount = prevTrack.channelCount
            actualAudioTrackBufferSize = prevTrack.bufferSize
            actualAudioTrackOffload = prevTrack.offload
            onDecoderChanged?.invoke()
            return
        }
        if (changed) {
            onDecoderChanged?.invoke()
        }
    }

    /**
     * Observes a float-decoded PCM block headed for a 16-bit output (zero allocation).
     * Latches `false` permanently on the first fractional sample; latches `true` once
     * a non-silent block maps cleanly to exact 16-bit integers (`x * 32768`).
     */
    fun observeFloatTo16Block(samples: FloatArray, sampleCount: Int) {
        if (floatTo16ExactObserved == false) return
        val n = minOf(sampleCount, samples.size)
        var sawNonZero = false
        for (i in 0 until n) {
            val s = samples[i]
            if (!s.isFinite()) {
                floatTo16ExactObserved = false
                return
            }
            if (s != 0f) sawNonZero = true
            val scaled = s * 32768f
            if (abs(scaled - round(scaled)) > 1e-3f) {
                floatTo16ExactObserved = false
                onDecoderChanged?.invoke()
                return
            }
        }
        if (sawNonZero && floatTo16ExactObserved == null) {
            floatTo16ExactObserved = true
            onDecoderChanged?.invoke()
        }
    }

    fun recordAudioTrackInitialized(
        encoding: Int,
        sampleRateHz: Int,
        channelConfig: Int,
        bufferSize: Int,
        offload: Boolean,
        mediaId: String? = null,
    ) {
        val cleanId = mediaId?.trim()?.takeIf { it.isNotEmpty() } ?: currentMediaId
        val channels = channelCountFromConfig(channelConfig)
        val changed = audioTrackMediaId != cleanId ||
            actualAudioTrackEncoding != encoding ||
            actualAudioTrackSampleRateHz != sampleRateHz ||
            actualAudioTrackChannelCount != channels ||
            actualAudioTrackBufferSize != bufferSize ||
            actualAudioTrackOffload != offload
        audioTrackMediaId = cleanId
        actualAudioTrackEncoding = encoding
        actualAudioTrackSampleRateHz = sampleRateHz
        actualAudioTrackChannelCount = channels
        actualAudioTrackBufferSize = bufferSize
        actualAudioTrackOffload = offload
        if (changed) {
            onDecoderChanged?.invoke()
        }
    }

    fun clearDecoder(
        preserveMediaId: Boolean = false,
        preservePreviousTrack: Boolean = false,
    ) {
        if (!preserveMediaId) {
            currentMediaId = null
        }
        if (!preservePreviousTrack) {
            previousTrackFormat = null
            previousAudioTrackSnap = null
        }
        decoderMediaId = null
        decoderName = null
        decoderOutputEncoding = null
        decoderPcmEncoding = C.ENCODING_INVALID
        decoderSampleRateHz = 0
        decoderChannelCount = 0
        audioTrackMediaId = null
        actualAudioTrackEncoding = C.ENCODING_INVALID
        actualAudioTrackSampleRateHz = 0
        actualAudioTrackChannelCount = 0
        actualAudioTrackBufferSize = 0
        actualAudioTrackOffload = false
        floatTo16ExactObserved = null
    }

    fun audioTrackMatchesCurrentSource(): Boolean {
        if (actualAudioTrackSampleRateHz <= 0 || actualAudioTrackEncoding == C.ENCODING_INVALID) {
            return false
        }
        val cur = currentMediaId
        val trackId = audioTrackMediaId
        return cur != null && trackId != null && cur == trackId
    }

    fun actualOutputBitDepth(): Int =
        if (audioTrackMatchesCurrentSource()) bitsForEncoding(actualAudioTrackEncoding) else 0

    fun snapshot(
        context: Context,
        requestedRateHz: Int,
        requestedChannels: Int,
        requestedBitDepth: Int = 16,
    ): Map<String, Any?> {
        val audioManager = context.getSystemService(AudioManager::class.java)
        val systemMixerRateHz = readSystemMixerRateHz(audioManager)
        val activeDevice = resolveActiveOutputDevice(audioManager)
        val routeKind = classifyRoute(activeDevice?.type)
        val transportLabel = classifyTransport(activeDevice?.type)
        val deviceName = resolveDeviceName(activeDevice, routeKind)
        val directSupported = probeDirectSupport(
            audioManager = audioManager,
            rateHz = if (requestedRateHz > 0) requestedRateHz else 48000,
            channels = if (requestedChannels == 1) 1 else 2,
            bitDepth = requestedBitDepth,
        )
        val usbCapability = activeDevice
            ?.takeIf {
                it.type == AudioDeviceInfo.TYPE_USB_DEVICE ||
                    it.type == AudioDeviceInfo.TYPE_USB_HEADSET ||
                    it.type == AudioDeviceInfo.TYPE_USB_ACCESSORY
            }
            ?.let(::describeUsbCapability)

        val btProfile = when (activeDevice?.type) {
            AudioDeviceInfo.TYPE_BLUETOOTH_A2DP -> "A2DP"
            AudioDeviceInfo.TYPE_BLE_HEADSET,
            AudioDeviceInfo.TYPE_BLE_SPEAKER,
            AudioDeviceInfo.TYPE_BLE_BROADCAST -> "LE Audio"
            AudioDeviceInfo.TYPE_HEARING_AID -> "Hearing Aid"
            AudioDeviceInfo.TYPE_BLUETOOTH_SCO -> "SCO"
            else -> null
        }

        val btTelemetry = if (routeKind == "BLUETOOTH") {
            bluetoothTracker?.telemetry
        } else {
            null
        }
        val namedBt = btTelemetry?.takeIf { it.hasNamedCodec }

        val matchesSource = audioTrackMatchesCurrentSource()
        val exactness = if (matchesSource) {
            evaluateOutputExactness(
                sourcePcmEncoding = decoderPcmEncoding,
                targetEncoding = actualAudioTrackEncoding,
                dspFloatRoundTrip = normalPathUsesFloat32Dsp,
                floatTo16Exact = floatTo16Exact,
            )
        } else {
            OutputExactness(known = false, exact = false, detail = null)
        }

        val systemSpatializerActive = readSystemSpatializerActive(audioManager)

        return mapOf(
            "decoderName" to decoderName,
            "decoderOutputEncoding" to decoderOutputEncoding,
            "decoderSampleRateHz" to decoderSampleRateHz,
            "decoderChannelCount" to decoderChannelCount,
            "audioTrackMatchesSource" to matchesSource,
            "actualOutputEncoding" to (if (matchesSource) encodingLabel(actualAudioTrackEncoding) else null),
            "actualOutputSampleRateHz" to (if (matchesSource) actualAudioTrackSampleRateHz else 0),
            "actualOutputChannelCount" to (if (matchesSource) actualAudioTrackChannelCount else 0),
            "outputExact" to exactness.exact,
            "outputExactKnown" to exactness.known,
            "outputExactDetail" to exactness.detail,
            "systemSpatializerActive" to systemSpatializerActive,
            "routeKind" to routeKind,
            "routeDeviceName" to deviceName,
            "routeTransportLabel" to transportLabel,
            "systemMixerRateHz" to systemMixerRateHz,
            "directPlaybackSupported" to directSupported,
            "usbCapability" to usbCapability,
            "bluetoothProfile" to btProfile,
            "bluetoothCodec" to namedBt?.codecName,
            "bluetoothCodecMode" to namedBt?.mode,
            "bluetoothCodecSampleRateHz" to namedBt?.sampleRateHz,
            "bluetoothCodecBitDepth" to namedBt?.bitDepth,
        )
    }

    /**
     * Exact Skift `PrecisionAudioSink.publishOutputExactness` rules aligned
     * with Skift's real normal-path DSP (`SkiftDspEngine` + `DefaultAudioSink`):
     * - 16-bit -> 16-bit / 24-bit / 32-bit / Float32: exact (power-of-two scaling)
     * - 24-bit -> 24-bit / 32-bit / Float32: exact (Float32 carries 24-bit significand)
     * - 24-bit -> 16-bit: inexact (precision reduced)
     * - 32-bit int: ALWAYS inexact when [dspFloatRoundTrip] is true because Float32's
     *   24-bit significand discards 8 bits regardless of output container width
     *   (matches Skift `PrecisionAudioSink.kt:948`).
     * - Float32 -> Float32: exact; Float32 -> 16-bit: exact only when [floatTo16Exact] is true.
     */
    internal fun evaluateOutputExactness(
        sourcePcmEncoding: Int,
        targetEncoding: Int,
        dspFloatRoundTrip: Boolean = true,
        floatTo16Exact: Boolean = false,
    ): OutputExactness {
        val src = normalizePcmEncoding(sourcePcmEncoding)
        val dst = normalizePcmEncoding(targetEncoding)
        if (src == C.ENCODING_INVALID || dst == C.ENCODING_INVALID) {
            return OutputExactness(known = false, exact = false, detail = null)
        }
        val exact = when (src) {
            C.ENCODING_PCM_16BIT ->
                dst == C.ENCODING_PCM_16BIT ||
                    dst == C.ENCODING_PCM_24BIT ||
                    dst == C.ENCODING_PCM_32BIT ||
                    dst == C.ENCODING_PCM_FLOAT
            C.ENCODING_PCM_24BIT ->
                dst == C.ENCODING_PCM_24BIT ||
                    dst == C.ENCODING_PCM_32BIT ||
                    dst == C.ENCODING_PCM_FLOAT
            C.ENCODING_PCM_FLOAT ->
                dst == C.ENCODING_PCM_FLOAT ||
                    (dst == C.ENCODING_PCM_16BIT && floatTo16Exact)
            C.ENCODING_PCM_32BIT -> !dspFloatRoundTrip && dst == C.ENCODING_PCM_32BIT
            else -> false
        }
        val srcLabel = humanEncodingLabel(src)
        val dstLabel = humanEncodingLabel(dst)
        val detail = when {
            exact -> "$srcLabel → $dstLabel"
            src == C.ENCODING_PCM_32BIT -> "32-bit integer PCM → $dstLabel; precision reduced"
            else -> "$srcLabel → $dstLabel; precision reduced"
        }
        return OutputExactness(known = true, exact = exact, detail = detail)
    }

    internal fun normalizePcmEncoding(encoding: Int): Int = when (encoding) {
        C.ENCODING_PCM_16BIT,
        C.ENCODING_PCM_16BIT_BIG_ENDIAN,
        AudioFormat.ENCODING_PCM_16BIT -> C.ENCODING_PCM_16BIT
        C.ENCODING_PCM_24BIT,
        C.ENCODING_PCM_24BIT_BIG_ENDIAN,
        AudioFormat.ENCODING_PCM_24BIT_PACKED -> C.ENCODING_PCM_24BIT
        C.ENCODING_PCM_32BIT,
        C.ENCODING_PCM_32BIT_BIG_ENDIAN,
        AudioFormat.ENCODING_PCM_32BIT -> C.ENCODING_PCM_32BIT
        C.ENCODING_PCM_FLOAT,
        AudioFormat.ENCODING_PCM_FLOAT -> C.ENCODING_PCM_FLOAT
        else -> C.ENCODING_INVALID
    }

    internal fun bitsForEncoding(encoding: Int): Int = when (normalizePcmEncoding(encoding)) {
        C.ENCODING_PCM_16BIT -> 16
        C.ENCODING_PCM_24BIT -> 24
        C.ENCODING_PCM_32BIT,
        C.ENCODING_PCM_FLOAT -> 32
        else -> 0
    }

    private fun humanEncodingLabel(normalizedEncoding: Int): String = when (normalizedEncoding) {
        C.ENCODING_PCM_16BIT -> "16-bit PCM"
        C.ENCODING_PCM_24BIT -> "24-bit PCM"
        C.ENCODING_PCM_32BIT -> "32-bit PCM"
        C.ENCODING_PCM_FLOAT -> "32-bit float"
        else -> "PCM"
    }

    private fun channelCountFromConfig(channelConfig: Int): Int {
        if (channelConfig <= 0) return 0
        if (channelConfig == AudioFormat.CHANNEL_OUT_MONO) return 1
        if (channelConfig == AudioFormat.CHANNEL_OUT_STEREO) return 2
        val bits = Integer.bitCount(channelConfig and 0xFFFFFFFC.toInt())
        return if (bits in 1..8) bits else 2
    }

    private fun readSystemSpatializerActive(audioManager: AudioManager?): Boolean {
        if (audioManager == null || Build.VERSION.SDK_INT < Build.VERSION_CODES.S_V2) return false
        return runCatching {
            val sp = audioManager.spatializer
            sp.isEnabled && sp.isAvailable &&
                sp.immersiveAudioLevel != Spatializer.SPATIALIZER_IMMERSIVE_LEVEL_NONE
        }.getOrDefault(false)
    }

    private fun readSystemMixerRateHz(audioManager: AudioManager?): Int {
        val raw = runCatching {
            audioManager?.getProperty(AudioManager.PROPERTY_OUTPUT_SAMPLE_RATE)?.toIntOrNull()
        }.getOrNull()
        return raw?.takeIf { it in 8000..768000 } ?: 48000
    }

    internal fun resolveActiveOutputDevice(audioManager: AudioManager?): AudioDeviceInfo? {
        if (audioManager == null) return null

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            val routed = runCatching {
                val attrs = AudioAttributes.Builder()
                    .setUsage(AudioAttributes.USAGE_MEDIA)
                    .setContentType(AudioAttributes.CONTENT_TYPE_MUSIC)
                    .build()
                audioManager.getAudioDevicesForAttributes(attrs)
            }.getOrNull()
            val primary = routed?.firstOrNull { it.isSink }
            if (primary != null) return primary
        }

        val outputs = runCatching {
            audioManager.getDevices(AudioManager.GET_DEVICES_OUTPUTS)
        }.getOrNull()?.filter { it.isSink } ?: return null
        if (outputs.isEmpty()) return null

        @Suppress("DEPRECATION")
        val a2dpOn = runCatching { audioManager.isBluetoothA2dpOn }.getOrDefault(false)
        if (a2dpOn) {
            outputs.firstOrNull { it.type == AudioDeviceInfo.TYPE_BLUETOOTH_A2DP }?.let { return it }
        }

        val priority = listOf(
            AudioDeviceInfo.TYPE_USB_DEVICE,
            AudioDeviceInfo.TYPE_USB_HEADSET,
            AudioDeviceInfo.TYPE_USB_ACCESSORY,
            AudioDeviceInfo.TYPE_WIRED_HEADPHONES,
            AudioDeviceInfo.TYPE_WIRED_HEADSET,
            AudioDeviceInfo.TYPE_BLE_HEADSET,
            AudioDeviceInfo.TYPE_BLE_SPEAKER,
            AudioDeviceInfo.TYPE_BLUETOOTH_A2DP,
            AudioDeviceInfo.TYPE_HDMI,
            AudioDeviceInfo.TYPE_HDMI_ARC,
            AudioDeviceInfo.TYPE_HDMI_EARC,
            AudioDeviceInfo.TYPE_BUILTIN_SPEAKER,
        )
        for (type in priority) {
            outputs.firstOrNull { it.type == type }?.let { return it }
        }
        return outputs.firstOrNull()
    }

    private fun classifyRoute(type: Int?): String = when (type) {
        AudioDeviceInfo.TYPE_USB_DEVICE,
        AudioDeviceInfo.TYPE_USB_HEADSET,
        AudioDeviceInfo.TYPE_USB_ACCESSORY -> "USB"
        AudioDeviceInfo.TYPE_BLUETOOTH_A2DP,
        AudioDeviceInfo.TYPE_BLUETOOTH_SCO,
        AudioDeviceInfo.TYPE_BLE_HEADSET,
        AudioDeviceInfo.TYPE_BLE_SPEAKER,
        AudioDeviceInfo.TYPE_BLE_BROADCAST,
        AudioDeviceInfo.TYPE_HEARING_AID -> "BLUETOOTH"
        AudioDeviceInfo.TYPE_WIRED_HEADPHONES,
        AudioDeviceInfo.TYPE_WIRED_HEADSET,
        AudioDeviceInfo.TYPE_LINE_ANALOG,
        AudioDeviceInfo.TYPE_LINE_DIGITAL,
        AudioDeviceInfo.TYPE_AUX_LINE -> "WIRED"
        AudioDeviceInfo.TYPE_HDMI,
        AudioDeviceInfo.TYPE_HDMI_ARC,
        AudioDeviceInfo.TYPE_HDMI_EARC -> "HDMI"
        else -> "PHONE"
    }

    private fun classifyTransport(type: Int?): String = when (type) {
        AudioDeviceInfo.TYPE_USB_DEVICE,
        AudioDeviceInfo.TYPE_USB_HEADSET,
        AudioDeviceInfo.TYPE_USB_ACCESSORY -> "USB Audio"
        AudioDeviceInfo.TYPE_BLUETOOTH_A2DP -> "Bluetooth A2DP"
        AudioDeviceInfo.TYPE_BLE_HEADSET,
        AudioDeviceInfo.TYPE_BLE_SPEAKER,
        AudioDeviceInfo.TYPE_BLE_BROADCAST -> "Bluetooth LE Audio"
        AudioDeviceInfo.TYPE_HEARING_AID -> "Hearing Aid"
        AudioDeviceInfo.TYPE_BLUETOOTH_SCO -> "Bluetooth SCO"
        AudioDeviceInfo.TYPE_WIRED_HEADPHONES,
        AudioDeviceInfo.TYPE_WIRED_HEADSET,
        AudioDeviceInfo.TYPE_LINE_ANALOG,
        AudioDeviceInfo.TYPE_LINE_DIGITAL,
        AudioDeviceInfo.TYPE_AUX_LINE -> "Wired Audio"
        AudioDeviceInfo.TYPE_HDMI,
        AudioDeviceInfo.TYPE_HDMI_ARC,
        AudioDeviceInfo.TYPE_HDMI_EARC -> "HDMI"
        else -> "Built-in Speaker"
    }

    private fun resolveDeviceName(device: AudioDeviceInfo?, routeKind: String): String {
        val name = device?.productName?.toString()?.trim().orEmpty()
        if (routeKind == "PHONE") return "Phone Speaker"
        if (name.isNotEmpty() && !name.equals(Build.MODEL, ignoreCase = true)) {
            return name
        }
        return when (routeKind) {
            "USB" -> "USB Audio DAC"
            "BLUETOOTH" -> "Bluetooth Audio"
            "WIRED" -> "Wired Headphones"
            "HDMI" -> "HDMI Audio"
            else -> "System Default"
        }
    }

    private fun probeDirectSupport(
        audioManager: AudioManager?,
        rateHz: Int,
        channels: Int,
        bitDepth: Int,
    ): Boolean {
        if (audioManager == null || Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) {
            return false
        }
        val encoding = when {
            bitDepth >= 32 && Build.VERSION.SDK_INT >= Build.VERSION_CODES.S -> AudioFormat.ENCODING_PCM_32BIT
            bitDepth >= 24 && Build.VERSION.SDK_INT >= Build.VERSION_CODES.S -> AudioFormat.ENCODING_PCM_24BIT_PACKED
            bitDepth >= 24 -> AudioFormat.ENCODING_PCM_FLOAT
            else -> AudioFormat.ENCODING_PCM_16BIT
        }
        return runCatching {
            val mask = if (channels == 1) AudioFormat.CHANNEL_OUT_MONO else AudioFormat.CHANNEL_OUT_STEREO
            val format = AudioFormat.Builder()
                .setEncoding(encoding)
                .setSampleRate(rateHz.coerceIn(8000, 384000))
                .setChannelMask(mask)
                .build()
            val attrs = AudioAttributes.Builder()
                .setUsage(AudioAttributes.USAGE_MEDIA)
                .setContentType(AudioAttributes.CONTENT_TYPE_MUSIC)
                .build()
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                AudioManager.getDirectPlaybackSupport(format, attrs) != AudioManager.DIRECT_PLAYBACK_NOT_SUPPORTED
            } else {
                @Suppress("DEPRECATION")
                AudioTrack.isDirectPlaybackSupported(format, attrs)
            }
        }.getOrDefault(false)
    }

    private fun describeUsbCapability(device: AudioDeviceInfo): String? {
        val rates = device.sampleRates.sorted()
        val encs = device.encodings.toList().mapNotNull(::androidEncodingLabel).distinct()
        val parts = mutableListOf<String>()
        if (encs.isNotEmpty()) parts += encs.joinToString("/")
        if (rates.isNotEmpty()) {
            val maxKhz = rates.last() / 1000.0
            val label = if (maxKhz == maxKhz.toInt().toDouble()) "${maxKhz.toInt()} kHz" else "${"%.1f".format(maxKhz)} kHz"
            parts += "up to $label"
        }
        return parts.takeIf { it.isNotEmpty() }?.joinToString(" · ")
    }

    private fun androidEncodingLabel(enc: Int): String? = when (enc) {
        AudioFormat.ENCODING_PCM_16BIT -> "16-bit"
        AudioFormat.ENCODING_PCM_24BIT_PACKED -> "24-bit"
        AudioFormat.ENCODING_PCM_32BIT -> "32-bit"
        AudioFormat.ENCODING_PCM_FLOAT -> "Float32"
        else -> null
    }

    private fun encodingLabel(media3PcmEncoding: Int): String? = when (normalizePcmEncoding(media3PcmEncoding)) {
        C.ENCODING_PCM_16BIT -> "PCM16"
        C.ENCODING_PCM_24BIT -> "PCM24"
        C.ENCODING_PCM_32BIT -> "PCM32"
        C.ENCODING_PCM_FLOAT -> "Float32"
        else -> null
    }
}
