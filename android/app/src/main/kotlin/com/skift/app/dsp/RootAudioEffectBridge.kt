package com.skift.app.dsp

import android.media.audiofx.AudioEffect
import java.lang.reflect.Constructor
import java.lang.reflect.Method
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.util.UUID

/**
 * Bridge to the native rooted AudioFlinger effect library (`liblarrbi_fx.so`,
 * installed via APatch / Magisk / KernelSU module `SkiftSoundLab-RootDSP-v1.0.zip`).
 *
 * Uses public [AudioEffect.queryEffects] for detection and Android's
 * `@UnsupportedAppUsage` `AudioEffect(UUID, UUID, int, int)` +
 * `setParameter(int[], short[])` (delta-encoded staging + atomic commit) so
 * full Sound Lab DSP (Pitch Shift, 8D Orbit, Reverb, Delay, Tape, Stutter,
 * Overdrive, Chorus, Tone, Compressor, 32-Band PEQ, Sweep Filter, AutoEQ,
 * Look-Ahead Limiter & Precise Volume) works reliably even on Android 14/15
 * with `targetSdk = 35`.
 */
object RootAudioEffectBridge {

    val TYPE_UUID: UUID = UUID.fromString("a84f3d90-7c12-4b5a-9e21-4c6172726200")
    val IMPL_UUID: UUID = UUID.fromString("a84f3d90-7c12-4b5a-9e21-4c6172726269")
    const val MODULE_ZIP_NAME = "SkiftSoundLab-RootDSP-v1.0.zip"

    private const val PARAM_STAGE_WORD = 0x4C520001
    private const val PARAM_COMMIT = 0x4C520002
    private const val PARAM_FULL_PACKET = 0x4C520003
    private const val PROTOCOL_VERSION: Short = 1

    private const val WORD_FLAGS = 0
    private const val WORD_ENUMS = 1
    private const val WORD_COUNTS = 2
    private const val WORD_PITCH_FACTOR = 3
    private const val WORD_SCALARS_START = 4
    private const val WORD_GRAPHIC_START = 44
    private const val WORD_AUTOEQ_ISO_START = 75
    private const val WORD_PARAMETRIC_START = 85
    private const val WORD_AUTOEQ_FILT_START = 213
    private const val WORD_MONO_BASS_HZ = 277
    private const val WORD_STEREO_EXPANDER = 278
    private const val WORD_CENTER_FOCUS_DB = 279
    private const val WORD_CROSSFEED_LEVEL = 280
    private const val TOTAL_PACKET_WORDS = 281

    private const val FLAG_MASTER_BYPASS = 1 shl 0
    private const val FLAG_LIVE_BROADCAST_BYPASS = 1 shl 1
    private const val FLAG_DELAY_PING_PONG = 1 shl 2
    private const val FLAG_TONE_ENABLED = 1 shl 3
    private const val FLAG_SPATIAL_8D = 1 shl 4
    private const val FLAG_MONO_DOWNMIX = 1 shl 5
    private const val FLAG_SWAP_CHANNELS = 1 shl 6
    private const val FLAG_EQ_ENABLED = 1 shl 7
    private const val FLAG_EQ_MODE_PARAMETRIC = 1 shl 8
    private const val FLAG_LIMITER_ENABLED = 1 shl 9
    private const val FLAG_MONO_MODE_SHIFT = 10

    private val audioEffectCtor: Constructor<AudioEffect>? by lazy {
        try {
            AudioEffect::class.java.getDeclaredConstructor(
                UUID::class.java,
                UUID::class.java,
                Int::class.javaPrimitiveType,
                Int::class.javaPrimitiveType,
            ).apply { isAccessible = true }
        } catch (_: Throwable) {
            null
        }
    }

    private val setParamIntShortMethod: Method? by lazy {
        try {
            AudioEffect::class.java.getDeclaredMethod(
                "setParameter",
                IntArray::class.java,
                ShortArray::class.java,
            ).apply { isAccessible = true }
        } catch (_: Throwable) {
            null
        }
    }

    private val setParamBytesMethod: Method? by lazy {
        try {
            AudioEffect::class.java.getDeclaredMethod(
                "setParameter",
                ByteArray::class.java,
                ByteArray::class.java,
            ).apply { isAccessible = true }
        } catch (_: Throwable) {
            null
        }
    }

    /**
     * Checks via Android's public [AudioEffect.queryEffects] whether
     * `liblarrbi_fx.so` is registered in AudioFlinger (`audio_effects.xml`).
     */
    fun isModuleInstalled(): Boolean {
        return try {
            val effects = AudioEffect.queryEffects() ?: return false
            effects.any { it.uuid == IMPL_UUID }
        } catch (_: Throwable) {
            false
        }
    }

    /**
     * Encodes [params] + [pitchFactor] + [preciseFineGainDb] into the fixed
     * 277-word little-endian wire layout matching `skift_param_protocol.h`.
     */
    fun encodeWireWords(
        params: SkiftDspParams,
        pitchFactor: Float,
        preciseFineGainDb: Float,
    ): IntArray {
        val w = IntArray(TOTAL_PACKET_WORDS)

        var flags = 0
        if (params.masterBypass) flags = flags or FLAG_MASTER_BYPASS
        if (params.liveBroadcastBypass) flags = flags or FLAG_LIVE_BROADCAST_BYPASS
        if (params.delayPingPong) flags = flags or FLAG_DELAY_PING_PONG
        if (params.toneEnabled) flags = flags or FLAG_TONE_ENABLED
        if (params.spatial8d) flags = flags or FLAG_SPATIAL_8D
        if (params.monoDownmix) flags = flags or FLAG_MONO_DOWNMIX
        if (params.swapChannels) flags = flags or FLAG_SWAP_CHANNELS
        if (params.eqEnabled) flags = flags or FLAG_EQ_ENABLED
        if (params.eqMode == "parametric") flags = flags or FLAG_EQ_MODE_PARAMETRIC
        if (params.limiterEnabled) flags = flags or FLAG_LIMITER_ENABLED
        val monoModeId = when (params.monoMode) {
            "left" -> 1
            "right" -> 2
            else -> 0
        }
        flags = flags or ((monoModeId and 0x3) shl FLAG_MONO_MODE_SHIFT)
        w[WORD_FLAGS] = flags

        val revId = when (params.reverbSpace) {
            "room" -> 1
            "cathedral" -> 2
            "plate" -> 3
            "spring" -> 4
            "reverse" -> 5
            else -> 0
        }
        val stutterId = when (params.stutterShape) {
            "sine" -> 1
            "saw" -> 2
            "triangle" -> 3
            else -> 0
        }
        val filterId = when (params.filterType) {
            "lowpass", "lp" -> 1
            "highpass", "hp" -> 2
            "bandpass", "bp" -> 3
            else -> 0
        }
        val graphicCount = when (params.graphicBandCount) {
            5, 10, 15, 31 -> params.graphicBandCount
            else -> 10
        }
        w[WORD_ENUMS] = (revId and 0xFF) or
            ((stutterId and 0xFF) shl 8) or
            ((filterId and 0xFF) shl 16) or
            ((graphicCount and 0xFF) shl 24)

        val pCount = params.parametricBands.size.coerceAtMost(32)
        val aeCount = params.autoEqFilters.size.coerceAtMost(16)
        w[WORD_COUNTS] = (pCount and 0xFF) or ((aeCount and 0xFF) shl 8)
        w[WORD_PITCH_FACTOR] = pitchFactor.coerceIn(0.5f, 2.0f).toRawBits()

        var k = WORD_SCALARS_START
        fun putF(v: Float) {
            w[k++] = (if (v.isFinite()) v else 0f).toRawBits()
        }
        putF(params.tapeWobble)
        putF(params.vinylCrackle)
        putF(params.reverbWet)
        putF(params.reverbDecaySec)
        putF(params.reverbPreDelayMs)
        putF(params.reverbHfDampingHz)
        putF(params.delayMix)
        putF(params.delayTimeMs)
        putF(params.delayFeedback)
        putF(params.delayToneHz)
        putF(params.stutterDepth)
        putF(params.stutterRateHz)
        putF(params.autoPanDepth)
        putF(params.autoPanRateHz)
        putF(params.overdrive)
        putF(params.bitcrusher)
        putF(params.chorusMix)
        putF(params.chorusRateHz)
        putF(params.bassGainDb)
        putF(params.bassFreqHz)
        putF(params.bassQ)
        putF(params.trebleGainDb)
        putF(params.trebleFreqHz)
        putF(params.trebleQ)
        putF(params.compMix)
        putF(params.compThresholdDb)
        putF(params.compRatio)
        putF(params.compMakeupDb)
        putF(params.compAttackMs)
        putF(params.compReleaseMs)
        putF(params.stereoPan)
        putF(params.stereoWidth)
        putF(params.orbit8dSpeedHz)
        putF(params.preampDb)
        putF(params.limiterThresholdDb)
        putF(params.filterCutoffNorm)
        putF(params.filterResonanceQ)
        putF(params.autoEqPreampDb)
        putF(params.volumeBoost)
        putF(preciseFineGainDb.coerceIn(-18f, 6f))

        val activeGraphic = if (params.graphicBandsDb.isNotEmpty()) params.graphicBandsDb else params.eqBandsDb
        for (i in 0 until 31) {
            val g = if (i < activeGraphic.size && activeGraphic[i].isFinite()) activeGraphic[i] else 0f
            w[WORD_GRAPHIC_START + i] = g.toRawBits()
        }
        for (i in 0 until 10) {
            val g = if (i < params.autoEqBandsDb.size && params.autoEqBandsDb[i].isFinite()) params.autoEqBandsDb[i] else 0f
            w[WORD_AUTOEQ_ISO_START + i] = g.toRawBits()
        }
        for (i in 0 until pCount) {
            encodeBandSpec(w, WORD_PARAMETRIC_START + i * 4, params.parametricBands[i])
        }
        for (i in 0 until aeCount) {
            encodeBandSpec(w, WORD_AUTOEQ_FILT_START + i * 4, params.autoEqFilters[i])
        }
        w[WORD_MONO_BASS_HZ] = params.monoBassHz.coerceIn(0f, 300f).toRawBits()
        w[WORD_STEREO_EXPANDER] = params.stereoExpander.coerceIn(0f, 1f).toRawBits()
        w[WORD_CENTER_FOCUS_DB] = params.centerFocusDb.coerceIn(-6f, 6f).toRawBits()
        w[WORD_CROSSFEED_LEVEL] = params.crossfeedLevel.coerceIn(0f, 1f).toRawBits()
        return w
    }

    private fun encodeBandSpec(w: IntArray, base: Int, b: ParametricBandSpec) {
        w[base + 0] = b.freqHz.coerceIn(20f, 20000f).toRawBits()
        w[base + 1] = b.gainDb.coerceIn(-24f, 24f).toRawBits()
        w[base + 2] = b.q.coerceIn(0.1f, 18f).toRawBits()
        val typeId = when (b.type) {
            "low_shelf" -> 1
            "high_shelf" -> 2
            "low_pass" -> 3
            "high_pass" -> 4
            "band_pass" -> 5
            else -> 0
        }
        val chanId = when (b.channel) {
            "left" -> 1
            "right" -> 2
            else -> 0
        }
        val enBit = if (b.enabled) 1 else 0
        w[base + 3] = (typeId and 0xFF) or ((chanId and 0xFF) shl 8) or (enBit shl 16)
    }

    fun createSession(sessionId: Int): RootEffectSession? {
        val ctor = audioEffectCtor ?: return null
        return try {
            val fx = ctor.newInstance(TYPE_UUID, IMPL_UUID, 0, sessionId)
            RootEffectSession(fx)
        } catch (_: Throwable) {
            null
        }
    }

    class RootEffectSession internal constructor(private val effect: AudioEffect) {
        private var lastSentWords: IntArray? = null

        fun applyFullDsp(
            params: SkiftDspParams,
            pitchFactor: Float,
            preciseFineGainDb: Float,
            active: Boolean,
        ): Boolean {
            return try {
                if (!active) {
                    effect.enabled = false
                    return true
                }
                val words = encodeWireWords(params, pitchFactor, preciseFineGainDb)
                val activeWordCount = computeActiveWordCount(params)

                val sent = sendDirectPacket(words, activeWordCount) ||
                    sendDeltaChunked(words, activeWordCount)
                if (!sent) return false

                effect.enabled = true
                true
            } catch (_: Throwable) {
                false
            }
        }

        private fun computeActiveWordCount(params: SkiftDspParams): Int {
            val hasSpatialPro = params.monoBassHz >= 50f ||
                params.stereoExpander > 0.005f ||
                kotlin.math.abs(params.centerFocusDb) > 0.05f ||
                params.crossfeedLevel > 0.005f
            return when {
                hasSpatialPro -> TOTAL_PACKET_WORDS
                params.autoEqFilters.isNotEmpty() ->
                    WORD_AUTOEQ_FILT_START + params.autoEqFilters.size.coerceAtMost(16) * 4
                params.parametricBands.isNotEmpty() ->
                    WORD_PARAMETRIC_START + params.parametricBands.size.coerceAtMost(32) * 4
                else -> WORD_PARAMETRIC_START
            }
        }

        private fun sendDirectPacket(words: IntArray, count: Int): Boolean {
            val method = setParamBytesMethod ?: return false
            return try {
                val pBuf = ByteBuffer.allocate(4).order(ByteOrder.nativeOrder()).putInt(PARAM_FULL_PACKET).array()
                val vBuf = ByteBuffer.allocate(count * 4).order(ByteOrder.nativeOrder())
                for (i in 0 until count) vBuf.putInt(words[i])
                val rc = (method.invoke(effect, pBuf, vBuf.array()) as? Int) ?: -1
                if (rc == AudioEffect.SUCCESS) {
                    lastSentWords = words.copyOf()
                    true
                } else {
                    false
                }
            } catch (_: Throwable) {
                false
            }
        }

        private fun sendDeltaChunked(words: IntArray, count: Int): Boolean {
            val method = setParamIntShortMethod ?: return false
            val prev = lastSentWords
            val pArr = IntArray(2)
            val vArr = ShortArray(2)
            var changed = prev == null
            for (i in 0 until count) {
                val w = words[i]
                if (prev == null || i >= prev.size || prev[i] != w) {
                    pArr[0] = PARAM_STAGE_WORD
                    pArr[1] = i
                    vArr[0] = (w and 0xFFFF).toShort()
                    vArr[1] = ((w ushr 16) and 0xFFFF).toShort()
                    val rc = (method.invoke(effect, pArr, vArr) as? Int) ?: -1
                    if (rc != AudioEffect.SUCCESS) return false
                    changed = true
                }
            }
            if (changed) {
                pArr[0] = PARAM_COMMIT
                pArr[1] = count
                vArr[0] = PROTOCOL_VERSION
                vArr[1] = 0
                val rc = (method.invoke(effect, pArr, vArr) as? Int) ?: -1
                if (rc != AudioEffect.SUCCESS) return false
                lastSentWords = words.copyOf()
            }
            return true
        }

        fun release() {
            try {
                effect.enabled = false
                effect.release()
            } catch (_: Throwable) {
            }
        }
    }
}
