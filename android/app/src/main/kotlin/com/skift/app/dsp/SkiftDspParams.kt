package com.skift.app.dsp

import kotlin.math.abs

/**
 * Single validated parametric biquad band specification passed from Flutter
 * to [SkiftDspCore] (supports Peaking, Low/High Shelf, Low/High/Band Pass
 * and independent Stereo / Left / Right channel routing).
 */
data class ParametricBandSpec(
    val type: String = "peaking",
    val freqHz: Float = 1000f,
    val gainDb: Float = 0f,
    val q: Float = 1.5f,
    val channel: String = "stereo",
    val enabled: Boolean = true,
) {
    val isAudiblyActive: Boolean
        get() {
            if (!enabled) return false
            return when (type) {
                "low_pass", "high_pass", "band_pass", "band_pass_apo", "notch" -> true
                else -> abs(gainDb) >= 0.05f
            }
        }
}

/**
 * Immutable, bounds-validated snapshot of every Sound Lab DSP module parameter.
 * Passed from Flutter over `com.skift.app/sound_lab_dsp` and consumed lock-free
 * by [SkiftDspCore] on the real-time audio thread.
 */
data class SkiftDspParams(
    val masterBypass: Boolean = false,
    val liveBroadcastBypass: Boolean = false,
    // Module 01: Tempo & Tape (speed/pitch handled by ExoPlayer; wobble & crackle in DSP)
    val tapeWobble: Float = 0f,
    val vinylCrackle: Float = 0f,
    // Module 03: Convolution-Style Studio Reverb
    val reverbSpace: String = "hall",
    val reverbWet: Float = 0f,
    val reverbDecaySec: Float = 2.8f,
    val reverbPreDelayMs: Float = 20f,
    val reverbHfDampingHz: Float = 8000f,
    // Module 04: Stereo Delay
    val delayPingPong: Boolean = true,
    val delayMix: Float = 0f,
    val delayTimeMs: Float = 320f,
    val delayFeedback: Float = 0.42f,
    val delayToneHz: Float = 4500f,
    // Module 05: Stutter Gate & Auto-Pan
    val stutterShape: String = "square",
    val stutterDepth: Float = 0f,
    val stutterRateHz: Float = 8f,
    val autoPanDepth: Float = 0f,
    val autoPanRateHz: Float = 1.5f,
    // Module 06: Saturation, Bitcrusher & Chorus
    val overdrive: Float = 0f,
    val bitcrusher: Float = 0f,
    val chorusMix: Float = 0f,
    val chorusRateHz: Float = 1.2f,
    // Module 07: Skift EQ Parallel Tone (Bass LP 90Hz Q 0.8 [0..22.5 dB], Treble HP 10kHz Q 0.6 [0..15 dB])
    val toneEnabled: Boolean = true,
    val bassGainDb: Float = 0f,
    val bassFreqHz: Float = 90f,
    val bassQ: Float = 0.8f,
    val trebleGainDb: Float = 0f,
    val trebleFreqHz: Float = 10000f,
    val trebleQ: Float = 0.6f,
    // Module 08: Dynamics Compressor
    val compMix: Float = 0f,
    val compThresholdDb: Float = -18f,
    val compRatio: Float = 4f,
    val compMakeupDb: Float = 0f,
    val compAttackMs: Float = 10f,
    val compReleaseMs: Float = 180f,
    // Module 09: Spatial, StereoX Pro Expander, Smart Mono, BS2B Crossfeed & Audio Services
    val spatialAudioService: String = "off",
    val dolbyOptiView: Boolean = false,
    val spatial8d: Boolean = false,
    val stereoPan: Float = 0f,
    val stereoWidth: Float = 1f,
    val orbit8dSpeedHz: Float = 0.14f,
    val monoDownmix: Boolean = false,
    val swapChannels: Boolean = false,
    val monoMode: String = "sum",
    val monoBassHz: Float = 0f,
    val stereoExpander: Float = 0f,
    val centerFocusDb: Float = 0f,
    val crossfeedLevel: Float = 0f,
    /** BS2B headphone crossfeed preset: `"default"` (700 Hz/4.5 dB), `"cmoy"` (700 Hz/6 dB), `"jmeier"` (650 Hz/9.5 dB). */
    val crossfeedPreset: String = "default",
    /** Applies transparent -3.0 dB intersample-peak-safe headroom ahead of the output stage. */
    val autoIspHeadroom: Boolean = false,
    // Module 10: Skift EQ-Grade Graphic (5–32) + Parametric (up to 64) EQ, Preamp, Limiter & Filter
    val eqEnabled: Boolean = true,
    val eqMode: String = "graphic",
    val graphicBandCount: Int = 10,
    val graphicBandsDb: FloatArray = FloatArray(0),
    val parametricBands: List<ParametricBandSpec> = emptyList(),
    val preampDb: Float = 0f,
    val limiterEnabled: Boolean = true,
    val limiterThresholdDb: Float = 0f,
    val eqBandsDb: FloatArray = FloatArray(10),
    val filterType: String = "off",
    val filterCutoffNorm: Float = 1f,
    val filterResonanceQ: Float = 1f,
    // Module 11: Headphone AutoEQ (Native Parametric Filters + 10-band ISO fallback)
    val autoEqBandsDb: FloatArray = FloatArray(10),
    val autoEqPreampDb: Float = 0f,
    val autoEqFilters: List<ParametricBandSpec> = emptyList(),
    // Stage 12: Transparent Look-Ahead True-Peak Volume Maximizer (1.0 = unity, up to 2.0 = +6.02 dB)
    val volumeBoost: Float = 1f,
) {
    val isBypassed: Boolean
        get() = masterBypass || liveBroadcastBypass

    /** True when the transparent Look-Ahead Mastering Maximizer is boosting above 100%. */
    val hasVolumeBoost: Boolean
        get() = volumeBoost > 1.005f

    /** True when pause should spawn a live tail-drain AudioTrack. */
    val hasAudibleTail: Boolean
        get() = !isBypassed && (reverbWet > 0.01f || delayMix > 0.01f)

    /** True when every DSP module AND volume maximizer are inactive (bit-exact passthrough). */
    val isCompletelyNeutral: Boolean
        get() {
            if (hasVolumeBoost) return false
            if (isBypassed) return true
            if (tapeWobble > 0.005f || vinylCrackle > 0.005f) return false
            if (reverbWet > 0.005f || delayMix > 0.005f) return false
            if (stutterDepth > 0.005f || autoPanDepth > 0.005f) return false
            if (overdrive > 0.005f || bitcrusher > 0.005f || chorusMix > 0.005f) return false
            if (toneEnabled && (abs(bassGainDb) > 0.05f || abs(trebleGainDb) > 0.05f)) return false
            if (compMix > 0.005f) return false
            if (spatialAudioService != "off" || dolbyOptiView) return false
            if (spatial8d || abs(stereoPan) > 0.01f || abs(stereoWidth - 1f) > 0.01f) return false
            if (monoDownmix || swapChannels) return false
            if (monoBassHz >= 50f || stereoExpander > 0.005f || abs(centerFocusDb) > 0.05f || crossfeedLevel > 0.005f) return false
            if (autoIspHeadroom) return false
            if (abs(preampDb) > 0.05f) return false
            if (limiterEnabled) return false
            if (filterType != "off") return false
            if (eqEnabled) {
                if (eqMode == "parametric") {
                    for (b in parametricBands) if (b.isAudiblyActive) return false
                } else {
                    val activeGraphic = if (graphicBandsDb.isNotEmpty()) graphicBandsDb else eqBandsDb
                    for (g in activeGraphic) if (abs(g) > 0.05f) return false
                }
            }
            if (autoEqFilters.isNotEmpty()) {
                if (abs(autoEqPreampDb) > 0.05f) return false
                for (f in autoEqFilters) if (f.isAudiblyActive) return false
            } else {
                for (g in autoEqBandsDb) if (abs(g) > 0.05f) return false
            }
            return true
        }

    companion object {
        private fun readFloat(
            map: Map<*, *>,
            key: String,
            fallback: Float,
            min: Float,
            max: Float,
        ): Float {
            val raw = map[key]
            val value = when (raw) {
                is Number -> raw.toFloat()
                is String -> raw.toFloatOrNull() ?: fallback
                else -> fallback
            }
            if (!value.isFinite()) return fallback
            return value.coerceIn(min, max)
        }

        private fun readInt(
            map: Map<*, *>,
            key: String,
            fallback: Int,
            min: Int,
            max: Int,
        ): Int {
            val raw = map[key]
            val value = when (raw) {
                is Number -> raw.toInt()
                is String -> raw.toIntOrNull() ?: fallback
                else -> fallback
            }
            return value.coerceIn(min, max)
        }

        private fun readBool(map: Map<*, *>, key: String, fallback: Boolean): Boolean {
            return when (val raw = map[key]) {
                is Boolean -> raw
                is Number -> raw.toInt() != 0
                else -> fallback
            }
        }

        private fun readString(map: Map<*, *>, key: String, fallback: String): String {
            val raw = map[key]?.toString()?.trim()?.lowercase()
            return if (raw.isNullOrEmpty()) fallback else raw
        }

        private fun readBandArray(map: Map<*, *>, key: String, fixedLen: Int = 10, maxDb: Float = 12f): FloatArray {
            val out = FloatArray(fixedLen)
            val raw = map[key]
            if (raw is List<*>) {
                val n = minOf(fixedLen, raw.size)
                for (i in 0 until n) {
                    val v = (raw[i] as? Number)?.toFloat() ?: 0f
                    out[i] = if (v.isFinite()) v.coerceIn(-maxDb, maxDb) else 0f
                }
            }
            return out
        }

        private fun readVariableBandArray(map: Map<*, *>, key: String, maxLen: Int = 32, maxDb: Float = 15f): FloatArray {
            val raw = map[key] as? List<*> ?: return FloatArray(0)
            val n = minOf(maxLen, raw.size)
            val out = FloatArray(n)
            for (i in 0 until n) {
                val v = (raw[i] as? Number)?.toFloat() ?: 0f
                out[i] = if (v.isFinite()) v.coerceIn(-maxDb, maxDb) else 0f
            }
            return out
        }

        private fun readParametricList(map: Map<*, *>, key: String, maxLen: Int = 64): List<ParametricBandSpec> {
            val raw = map[key] as? List<*> ?: return emptyList()
            val out = ArrayList<ParametricBandSpec>(minOf(maxLen, raw.size))
            for (item in raw) {
                if (out.size >= maxLen) break
                val m = item as? Map<*, *> ?: continue
                val type = readString(m, "type", "peaking")
                val freq = readFloat(m, "freqHz", 1000f, 20f, 24000f)
                val gain = readFloat(m, "gainDb", 0f, -36f, 36f)
                val q = readFloat(m, "q", 1.5f, 0.1f, 30f)
                val channel = readString(m, "channel", "stereo")
                val enabled = readBool(m, "enabled", true)
                out.add(
                    ParametricBandSpec(
                        type = type,
                        freqHz = freq,
                        gainDb = gain,
                        q = q,
                        channel = channel,
                        enabled = enabled,
                    )
                )
            }
            return out
        }

        fun fromMap(map: Map<*, *>?): SkiftDspParams {
            if (map == null) return SkiftDspParams()
            val eq10 = readBandArray(map, "eqBands", fixedLen = 10, maxDb = 15f)
            val graphicVar = readVariableBandArray(map, "graphicBands", maxLen = 32, maxDb = 15f)
            val safeCount = readInt(map, "graphicBandCount", 10, 5, 32)
            return SkiftDspParams(
                masterBypass = readBool(map, "masterBypass", false),
                liveBroadcastBypass = readBool(map, "liveBroadcastBypass", false),
                tapeWobble = readFloat(map, "tapeWobble", 0f, 0f, 1f),
                vinylCrackle = readFloat(map, "vinylCrackle", 0f, 0f, 1f),
                reverbSpace = readString(map, "reverbSpace", "hall"),
                reverbWet = readFloat(map, "reverbWet", 0f, 0f, 1f),
                reverbDecaySec = readFloat(map, "reverbDecay", 2.8f, 0.3f, 8.0f),
                reverbPreDelayMs = readFloat(map, "reverbPreDelayMs", 20f, 0f, 200f),
                reverbHfDampingHz = readFloat(map, "reverbHfDampingHz", 8000f, 800f, 16000f),
                delayPingPong = readBool(map, "delayPingPong", true),
                delayMix = readFloat(map, "delayMix", 0f, 0f, 1f),
                delayTimeMs = readFloat(map, "delayTimeMs", 320f, 20f, 1000f),
                delayFeedback = readFloat(map, "delayFeedback", 0.42f, 0f, 0.90f),
                delayToneHz = readFloat(map, "delayToneHz", 4500f, 400f, 14000f),
                stutterShape = readString(map, "stutterShape", "square"),
                stutterDepth = readFloat(map, "stutterDepth", 0f, 0f, 1f),
                stutterRateHz = readFloat(map, "stutterRateHz", 8f, 0.5f, 24f),
                autoPanDepth = readFloat(map, "autoPanDepth", 0f, 0f, 1f),
                autoPanRateHz = readFloat(map, "autoPanRateHz", 1.5f, 0.1f, 10f),
                overdrive = readFloat(map, "overdrive", 0f, 0f, 1f),
                bitcrusher = readFloat(map, "bitcrusher", 0f, 0f, 1f),
                chorusMix = readFloat(map, "chorusMix", 0f, 0f, 1f),
                chorusRateHz = readFloat(map, "chorusRateHz", 1.2f, 0.1f, 8f),
                toneEnabled = readBool(map, "toneEnabled", true),
                bassGainDb = readFloat(map, "bassGainDb", 0f, 0f, 15f),
                bassFreqHz = readFloat(map, "bassFreqHz", 90f, 20f, 250f),
                bassQ = readFloat(map, "bassQ", 0.8f, 0.1f, 2f),
                trebleGainDb = readFloat(map, "trebleGainDb", 0f, 0f, 15f),
                trebleFreqHz = readFloat(map, "trebleFreqHz", 10000f, 5000f, 15000f),
                trebleQ = readFloat(map, "trebleQ", 0.6f, 0.1f, 2f),
                compMix = readFloat(map, "compMix", 0f, 0f, 1f),
                compThresholdDb = readFloat(map, "compThresholdDb", -18f, -45f, 0f),
                compRatio = readFloat(map, "compRatio", 4f, 1.5f, 20f),
                compMakeupDb = readFloat(map, "compMakeupDb", 0f, 0f, 15f),
                compAttackMs = readFloat(map, "compAttackMs", 10f, 1f, 100f),
                compReleaseMs = readFloat(map, "compReleaseMs", 180f, 30f, 600f),
                spatialAudioService = readString(map, "spatialAudioService", "off"),
                dolbyOptiView = readBool(map, "dolbyOptiView", false),
                spatial8d = readBool(map, "spatial8d", false),
                stereoPan = readFloat(map, "stereoPan", 0f, -1f, 1f),
                stereoWidth = readFloat(map, "stereoWidth", 1f, 0f, 2f),
                orbit8dSpeedHz = readFloat(map, "orbit8dSpeedHz", 0.14f, 0.05f, 1.5f),
                monoDownmix = readBool(map, "monoDownmix", false),
                swapChannels = readBool(map, "swapChannels", false),
                monoMode = readString(map, "monoMode", "sum"),
                monoBassHz = readFloat(map, "monoBassHz", 0f, 0f, 300f),
                stereoExpander = readFloat(map, "stereoExpander", 0f, 0f, 1f),
                centerFocusDb = readFloat(map, "centerFocusDb", 0f, -6f, 6f),
                crossfeedLevel = readFloat(map, "crossfeedLevel", 0f, 0f, 1f),
                crossfeedPreset = readString(map, "crossfeedPreset", "default"),
                autoIspHeadroom = readBool(map, "autoIspHeadroom", false),
                eqEnabled = readBool(map, "eqEnabled", true),
                eqMode = readString(map, "eqMode", "graphic"),
                graphicBandCount = safeCount,
                graphicBandsDb = graphicVar,
                parametricBands = readParametricList(map, "parametricBands", maxLen = 64),
                preampDb = readFloat(map, "preampDb", 0f, -24f, 24f),
                limiterEnabled = readBool(map, "limiterEnabled", true),
                limiterThresholdDb = readFloat(map, "limiterThresholdDb", 0f, -24f, 0f),
                eqBandsDb = eq10,
                filterType = readString(map, "filterType", "off"),
                filterCutoffNorm = readFloat(map, "filterCutoffNorm", 1f, 0f, 1f),
                filterResonanceQ = readFloat(map, "filterResonanceQ", 1f, 0.5f, 18f),
                autoEqBandsDb = readBandArray(map, "autoEqBands", fixedLen = 10, maxDb = 12f),
                autoEqPreampDb = readFloat(map, "autoEqPreampDb", 0f, -24f, 12f),
                autoEqFilters = readParametricList(map, "autoEqFilters", maxLen = 64),
                volumeBoost = readFloat(map, "volumeBoost", 1f, 1f, 2f),
            )
        }
    }
}
