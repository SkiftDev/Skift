package com.skift.app.dsp

import java.nio.ByteBuffer

/**
 * Lazy-loaded JNI bridge to the real-time C++17 Spatial Audio & Audiophile DSP
 * engine (`libskift_spatial_dsp.so`).
 *
 * Cold-start safe: `System.loadLibrary("skift_spatial_dsp")` is only invoked
 * when audio playback configures a processor or when a Spatial Audio Service /
 * Dolby OptiView mode is activated. Gracefully returns `isAvailable = false`
 * on headless JVM unit tests where Android native `.so` binaries are absent.
 */
class NativeSpatialDsp private constructor(private var handle: Long) : AutoCloseable {
    internal val pointer get() = handle

    companion object {
        const val MODE_OFF = 0
        const val MODE_DOLBY_ATMOS = 1
        const val MODE_DOLBY_RESONANCE = 2
        const val MODE_DIRAC_LIVE = 3
        const val MODE_DTS_X = 4
        const val MODE_MERIDIAN = 5
        const val MODE_THX = 6
        const val MODE_SONY_360RA = 7
        const val MODE_APPLE_SPATIAL = 8
        const val MODE_AURO_3D = 9
        const val MODE_IMAX_ENHANCED = 10
        const val MODE_WAVES_NX = 11
        const val MODE_BBE_SONIC = 12

        @Volatile
        private var loadAttempted = false

        @Volatile
        var isLoaded: Boolean = false
            private set

        @Synchronized
        fun ensureLoaded(): Boolean {
            if (loadAttempted) return isLoaded
            loadAttempted = true
            isLoaded = try {
                System.loadLibrary("skift_spatial_dsp")
                true
            } catch (_: Throwable) {
                false
            }
            return isLoaded
        }

        fun create(sampleRate: Int = 48000): NativeSpatialDsp? {
            if (!ensureLoaded()) return null
            val h = try {
                nativeCreate(sampleRate.coerceIn(8000, 192000))
            } catch (_: Throwable) {
                0L
            }
            return if (h != 0L) NativeSpatialDsp(h) else null
        }

        fun serviceIdToMode(id: String): Int = when (id.trim().lowercase()) {
            "dolby_atmos" -> MODE_DOLBY_ATMOS
            "dolby_resonance" -> MODE_DOLBY_RESONANCE
            "dirac_live" -> MODE_DIRAC_LIVE
            "dts_x" -> MODE_DTS_X
            "meridian" -> MODE_MERIDIAN
            "thx" -> MODE_THX
            "sony_360ra" -> MODE_SONY_360RA
            "apple_spatial" -> MODE_APPLE_SPATIAL
            "auro_3d" -> MODE_AURO_3D
            "imax_enhanced" -> MODE_IMAX_ENHANCED
            "waves_nx" -> MODE_WAVES_NX
            "bbe_sonic" -> MODE_BBE_SONIC
            else -> MODE_OFF
        }

        @JvmStatic private external fun nativeCreate(sampleRate: Int): Long
        @JvmStatic private external fun nativeDestroy(handle: Long)
        @JvmStatic private external fun nativeConfigure(handle: Long, sampleRate: Int, inputChannels: Int)
        @JvmStatic private external fun nativeReset(handle: Long)
        @JvmStatic private external fun nativeSetMode(handle: Long, mode: Int)
        @JvmStatic private external fun nativeSetOptiView(handle: Long, enabled: Boolean)
        @JvmStatic private external fun nativeSetBypass(handle: Long, bypassed: Boolean)
        @JvmStatic private external fun nativeSetHwAtmosActive(handle: Long, active: Boolean)
        @JvmStatic private external fun nativeSetHeadPose(handle: Long, yawDeg: Float, pitchDeg: Float)
        @JvmStatic private external fun nativeLoadFirWav(handle: Long, wavPath: String): Boolean
        @JvmStatic private external fun nativeClearFirWav(handle: Long)
        @JvmStatic private external fun nativeProcessDirect(
            handle: Long,
            inDirectBuf: ByteBuffer,
            outDirectBuf: ByteBuffer,
            frameCount: Int,
            inputChannels: Int,
        ): Int
        @JvmStatic private external fun nativeProcessFloatArray(
            handle: Long,
            inArr: FloatArray,
            outArr: FloatArray,
            frameCount: Int,
            inputChannels: Int,
        ): Int
        @JvmStatic private external fun nativeIsActive(handle: Long): Boolean
        @JvmStatic private external fun nativeGetTelemetry(handle: Long, outPacked: FloatArray): Boolean
    }

    private val telemetryScratch = FloatArray(14)

    fun configure(sampleRate: Int, inputChannels: Int) {
        val h = handle
        if (h != 0L) nativeConfigure(h, sampleRate, inputChannels)
    }

    fun reset() {
        val h = handle
        if (h != 0L) nativeReset(h)
    }

    fun setServiceId(serviceId: String) {
        val h = handle
        if (h != 0L) nativeSetMode(h, serviceIdToMode(serviceId))
    }

    fun setOptiView(enabled: Boolean) {
        val h = handle
        if (h != 0L) nativeSetOptiView(h, enabled)
    }

    fun setBypass(bypassed: Boolean) {
        val h = handle
        if (h != 0L) nativeSetBypass(h, bypassed)
    }

    fun setHardwareAtmosActive(active: Boolean) {
        val h = handle
        if (h != 0L) nativeSetHwAtmosActive(h, active)
    }

    fun setHeadPose(yawDeg: Float, pitchDeg: Float) {
        val h = handle
        if (h != 0L) nativeSetHeadPose(h, yawDeg, pitchDeg)
    }

    fun loadFirWav(wavPath: String): Boolean {
        val h = handle
        return h != 0L && nativeLoadFirWav(h, wavPath)
    }

    fun clearFirWav() {
        val h = handle
        if (h != 0L) nativeClearFirWav(h)
    }

    fun processDirect(
        inDirectBuf: ByteBuffer,
        outDirectBuf: ByteBuffer,
        frameCount: Int,
        inputChannels: Int,
    ): Boolean {
        val h = handle
        if (h == 0L || frameCount <= 0) return false
        return nativeProcessDirect(h, inDirectBuf, outDirectBuf, frameCount, inputChannels) != 0
    }

    fun processFloatArray(
        inArr: FloatArray,
        outArr: FloatArray,
        frameCount: Int,
        inputChannels: Int,
    ): Boolean {
        val h = handle
        if (h == 0L || frameCount <= 0) return false
        return nativeProcessFloatArray(h, inArr, outArr, frameCount, inputChannels) != 0
    }

    fun isActive(): Boolean {
        val h = handle
        return h != 0L && nativeIsActive(h)
    }

    fun getTelemetry(): Map<String, Any> {
        val h = handle
        if (h == 0L || !nativeGetTelemetry(h, telemetryScratch)) {
            return emptyMap()
        }
        return mapOf(
            "activeMode" to telemetryScratch[0].toInt(),
            "sampleRate" to telemetryScratch[1].toInt(),
            "inputChannels" to telemetryScratch[2].toInt(),
            "dolbyOptiView" to (telemetryScratch[3] != 0f),
            "hardwareAtmosActive" to (telemetryScratch[4] != 0f),
            "hardwarePassthrough" to (telemetryScratch[5] != 0f),
            "customFirLoaded" to (telemetryScratch[6] != 0f),
            "firTapCount" to telemetryScratch[7].toInt(),
            "mqaSyncDetected" to (telemetryScratch[8] != 0f),
            "crossfading" to (telemetryScratch[9] != 0f),
            "coherenceEstimate" to telemetryScratch[10].toDouble(),
            "headYawDeg" to telemetryScratch[11].toDouble(),
            "outputPeakDbfs" to telemetryScratch[12].toDouble(),
            "processingMicros" to telemetryScratch[13].toDouble(),
        )
    }

    override fun close() {
        val h = handle
        handle = 0L
        if (h != 0L) nativeDestroy(h)
    }
}
