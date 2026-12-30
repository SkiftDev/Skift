package com.skift.app.dsp

import java.nio.ByteBuffer
import kotlin.math.log10
import kotlin.math.pow

internal object NativeSoundLab {
    init { System.loadLibrary("skift_spatial_dsp") }
    external fun create(rate: Int, params: DoubleArray, map: IntArray?, trace: Boolean = false): Long
    external fun gainTrace(handle: Long): DoubleArray?
    external fun destroy(handle: Long)
    external fun reset(handle: Long)
    external fun latency(handle: Long): Int
    external fun meter(handle: Long, queuedFrames: Int): Int
    external fun curve(handle: Long, points: Int): DoubleArray
    external fun curveVersion(handle: Long): Int
    external fun labResponse(handle: Long, rate: Int, preview: DoubleArray?): DoubleArray?
    external fun update(handle: Long, params: DoubleArray, revision: Long): Int
    external fun process(handle: Long, input: ByteBuffer?, offset: Int, format: Int, channels: Int,
                         output: ByteBuffer, outFormat: Int, frames: Int, dither: Int, spatial: Long): Boolean
}

// Control-only binary64 parameter snapshot. Mirrors sound_lab_jni.cpp (1005 doubles).
internal class SoundLabSettings(
    val raw: Map<*, *>, val p: SkiftDspParams,
    val paired: Boolean = false,
    val level: DvcController.Level? = null,
) {
    val packed = pack()
    private fun flag(x: Boolean) = if (x) 1.0 else 0.0
    private fun num(key: String, default: Number, low: Number, high: Number) =
        ((raw[key] as? Number)?.toDouble()?.takeIf { it.isFinite() } ?: default.toDouble())
            .coerceIn(low.toDouble(), high.toDouble())

    private fun pack(): DoubleArray {
        val count = num("graphicBandCount", 10, 5, 32).toInt()
        val a = DoubleArray(1005)
        var i = 0

        val dvcRequested = raw["dvcEnabled"] != false
        // With synced Bluetooth volume the DP boost and PCM pad cancel.
        // Keep the same software plan when Android reuses the wired session
        // after we release its boost. Never attach a boost to queued audio.
        val remote = level?.localVolume == false
        val dvcEffective = (paired || remote) && dvcRequested && !p.isBypassed && level != null
        val dspBorderGain = raw["dspBorderGain"]?.let { it == true }
            ?: raw["smoothGains"]?.let { it == true }
            ?: true
        val softwareMasterVol = dvcEffective || raw["softwareMasterVolume"] != false
        val preampDb = num("preampDb", p.preampDb, -24, 24)
        val noDvcHeadroomDb = num("noDvcHeadroomDb", -6.0, -24, 0)
        val boostDb = if (p.volumeBoost > 1.005f) 20.0 * log10(p.volumeBoost.toDouble()) else 0.0
        val explicitMaster = (raw["masterVolumeDb"] as? Number)?.toDouble()?.takeIf { it.isFinite() }
        // Flutter's playerVolume, ReplayGain, fine scale and crossfades already
        // reach AudioTrack. Only STREAM_MUSIC belongs to the DVC master.
        val masterDb = if (dvcEffective) {
            checkNotNull(level).masterDb
        } else ((explicitMaster ?: 0.0) + boostDb).coerceIn(-200.0, 10.0)
        val replayGainDb = num("replayGainDb", 0, -48, 48)
        val autoEqDb = num("autoEqPreampDb", p.autoEqPreampDb, -24, 12)

        a[i++] = flag(p.isBypassed) // bypass
        a[i++] = flag(p.eqEnabled) // eqEnabled
        a[i++] = flag(p.eqMode == "graphic") // mode (0=Parametric, 1=Graphic)
        a[i++] = flag(raw["autoPreamp"] == true) // autoPreamp
        a[i++] = flag(dvcEffective) // dvcEnabled
        a[i++] = flag(dspBorderGain) // dspBorderGain ([ctx+0x154] & 1)
        a[i++] = flag(softwareMasterVol) // softwareMasterVolume
        a[i++] = preampDb * 100.0 // preampMb
        a[i++] = noDvcHeadroomDb * 100.0 // noDvcHeadroomMb
        a[i++] = masterDb * 100.0 // masterMb
        a[i++] = replayGainDb * 100.0 // replayGainMb
        a[i++] = autoEqDb * 100.0 // autoEqMb
        a[i++] = 1.0 // trackVolumeLinear

        // Stage 1: Skift EQ Tone (Band.y maps 0..15 dB -> [0..1], equ5 scales to bassMaxDb up to 22.5 dB)
        val bassNorm = (raw["bassNorm"] as? Number)?.toDouble()?.takeIf { it.isFinite() }?.coerceIn(0.0, 1.0)
            ?: (num("bassGainDb", p.bassGainDb, 0, 15.0) / 15.0).coerceIn(0.0, 1.0)
        val trebleNorm = (raw["trebleNorm"] as? Number)?.toDouble()?.takeIf { it.isFinite() }?.coerceIn(0.0, 1.0)
            ?: (num("trebleGainDb", p.trebleGainDb, 0, 15.0) / 15.0).coerceIn(0.0, 1.0)
        a[i++] = flag(p.toneEnabled) // tone.enabled
        a[i++] = if (p.toneEnabled) bassNorm else 0.0 // tone.bassNorm
        a[i++] = num("bassFreqHz", p.bassFreqHz, 20, 250) // tone.bassHz
        a[i++] = num("bassQ", p.bassQ, 0.1, 2.0) // tone.bassQ
        a[i++] = if (p.toneEnabled) trebleNorm else 0.0 // tone.trebleNorm
        a[i++] = num("trebleFreqHz", p.trebleFreqHz, 5000, 15000) // tone.trebleHz
        a[i++] = num("trebleQ", p.trebleQ, 0.1, 2.0) // tone.trebleQ

        // Effects & Peak Limiter (Skift EQ StereoX width = 1 + 2 * clamp(stereoX, 0, 1))
        a[i++] = (num("stereoWidth", 1, 0, 2) + 2.0 * p.stereoExpander.coerceIn(0f, 1f)).coerceIn(0.0, 3.0) // effects.width
        a[i++] = num("monoBassHz", 0, 0, 300) // effects.monoBassHz
        a[i++] = num("stereoPan", 0, -1, 1) // effects.balance
        a[i++] = num("centerFocusDb", 0, -6, 6) // effects.centerDb
        a[i++] = flag(raw["panLaw"] == "constantPower") // effects.constantPower
        a[i++] = flag(p.monoDownmix) // effects.mono
        a[i++] = when (p.monoMode) { "left" -> 1.0; "right" -> 2.0; "side", "difference" -> 3.0; else -> 0.0 } // effects.monoSource
        a[i++] = flag(p.swapChannels) // effects.swap
        a[i++] = when (p.reverbSpace) { "studio", "room", "plate" -> 0.0; "auditorium", "cathedral" -> 2.0; else -> 1.0 } // effects.room
        a[i++] = num("reverbWet", 0, 0, 1) // effects.wet
        a[i++] = num("roomSize", 1, 0.5, 1.75) // effects.roomSize
        a[i++] = num("reverbWidth", 1, 0, 2) // effects.reverbWidth
        a[i++] = num("reverbDecay", 2.8, 0.3, 8) // effects.decaySec
        a[i++] = num("reverbPreDelayMs", 20, 0, 200) // effects.preDelayMs
        a[i++] = num("reverbHfDampingHz", 8000, 800, 16000) // effects.dampingHz
        a[i++] = flag(p.limiterEnabled || p.hasVolumeBoost) // effects.limiter
        a[i++] = flag(raw["scaledLimiterThreshold"] == true) // effects.scaledLimiterThreshold
        a[i++] = num("limiterThresholdDb", p.limiterThresholdDb, -24, 0) // effects.thresholdDb
        a[i++] = p.overdrive.toDouble() // effects.drive
        a[i++] = p.bitcrusher.toDouble() // effects.crush
        a[i++] = p.chorusMix.toDouble() // effects.chorus
        a[i++] = p.chorusRateHz.toDouble() // effects.chorusHz
        a[i++] = p.tapeWobble.toDouble() // effects.wobble
        a[i++] = p.vinylCrackle.toDouble() // effects.crackle
        a[i++] = p.stutterDepth.toDouble() // effects.gate
        a[i++] = p.stutterRateHz.toDouble() // effects.gateHz
        a[i++] = p.autoPanDepth.toDouble() // effects.pan
        a[i++] = p.autoPanRateHz.toDouble() // effects.panHz
        a[i++] = p.delayMix.toDouble() // effects.echo
        a[i++] = p.delayTimeMs.toDouble() // effects.echoMs
        a[i++] = p.delayFeedback.toDouble() // effects.feedback
        a[i++] = p.delayToneHz.toDouble() // effects.echoHz
        a[i++] = p.crossfeedLevel.toDouble() // effects.crossfeed
        a[i++] = p.compMix.toDouble() // effects.compressor
        a[i++] = p.compThresholdDb.toDouble() // effects.compThreshold
        a[i++] = p.compRatio.toDouble() // effects.ratio
        a[i++] = p.compMakeupDb.toDouble() // effects.makeup
        a[i++] = p.compAttackMs.toDouble() // effects.attackMs
        a[i++] = p.compReleaseMs.toDouble() // effects.releaseMs
        a[i++] = when (p.stutterShape) { "sine" -> 1.0; "triangle" -> 2.0; else -> 0.0 } // effects.gateShape
        a[i++] = flag(p.delayPingPong) // effects.pingPong
        a[i++] = if (p.spatial8d) p.orbit8dSpeedHz.toDouble() else 0.0 // effects.orbit
        a[i++] = when (p.crossfeedPreset) { "cmoy" -> 700.0; "jmeier" -> 650.0; else -> 700.0 } // effects.crossfeedHz
        a[i++] = if (p.crossfeedPreset == "cmoy") 0.00025 else 0.0003 // effects.crossfeedDelay

        // Sweep filter (Skift EQ native Filter enum: 0=LP, 1=HP, 2=BP, 7=Notch)
        a[i++] = flag(p.filterType != "off") // sweep.enabled
        a[i++] = when (p.filterType) { "highpass" -> 1.0; "bandpass" -> 2.0; "notch" -> 7.0; else -> 0.0 } // sweep.type
        a[i++] = 20.0 * 1000.0.pow(p.filterCutoffNorm.toDouble()) // sweep.hz
        a[i++] = p.filterResonanceQ.toDouble() // sweep.q

        // Stage 2: Skift EQ Graphic EQ (5..32 log-spaced BP bands, normalized [-1..1])
        a[i++] = count.toDouble() // graphic.count
        a[i++] = flag(raw["graphicCustom"] == true) // graphic.custom
        a[i++] = num("graphicStartHz", 31.0, 15, 23999) // graphic.firstHz
        a[i++] = num("graphicEndHz", 16000.0, 21, 24000) // graphic.lastHz
        // Bypass, disabled DVC and uncertain Bluetooth volume all cancel DP.
        a[i++] = when {
            !paired -> 0.0
            dvcEffective -> checkNotNull(level).padDb
            else -> DvcController.RESERVE_DB
        }
        val graphic = (raw["graphicBands"] as? List<*>)?.takeIf { it.size == count }
            ?: raw["eqBands"] as? List<*>
        for (slot in 0 until 32) {
            val gDb = (graphic?.getOrNull(slot) as? Number)?.toDouble()?.takeIf { it.isFinite() } ?: 0.0
            a[i++] = (gDb / 15.0).coerceIn(-1.0, 1.0)
        }

        // Stage 3: User Parametric (normalized [-1..1], Q [0.1..12.0]) & AutoEQ Correction (raw dB, Q [0.1..30.0])
        fun encode(key: String, isAutoEq: Boolean) {
            val start = i++
            val bands = (raw[key] as? List<*>)?.filterIsInstance<Map<*, *>>() ?: emptyList()
            val fallback = if (isAutoEq && bands.isEmpty()) raw["autoEqBands"] as? List<*> else null
            val iso = doubleArrayOf(31.5, 63.0, 125.0, 250.0, 500.0, 1000.0, 2000.0, 4000.0, 8000.0, 16000.0)
            val n = fallback?.size?.coerceAtMost(10) ?: bands.size.coerceAtMost(64)
            a[start] = n.toDouble()
            val ids = HashSet<Int>()
            for (j in 0 until n) {
                val b = bands.getOrNull(j)
                fun field(id: String, default: Double) = (b?.get(id) as? Number)?.toDouble()
                    ?.takeIf { it.isFinite() } ?: default
                // Skift EQ native Filter IDs: 0=LP, 1=HP, 2=BP, 3=PK, 4=LS, 5=HS, 6=BP_APO, 7=Notch
                a[i++] = when (b?.get("type")?.toString()?.lowercase()) {
                    "low_pass", "lp", "lpq" -> 0.0
                    "high_pass", "hp", "hpq" -> 1.0
                    "band_pass", "bp" -> 2.0
                    "low_shelf", "ls", "lsc" -> 4.0
                    "high_shelf", "hs", "hsc" -> 5.0
                    "band_pass_apo", "bp_apo", "bpa" -> 6.0
                    "notch", "no" -> 7.0
                    else -> 3.0 // peaking
                }
                a[i++] = if (fallback != null) iso[j] else field("freqHz", 1000.0).coerceIn(20.0, 24000.0)
                val rawGain = (fallback?.get(j) as? Number)?.toDouble()?.takeIf { it.isFinite() }
                    ?: field("gainDb", 0.0)
                a[i++] = if (isAutoEq) {
                    rawGain.coerceIn(-36.0, 36.0)
                } else {
                    (rawGain / 15.0).coerceIn(-1.0, 1.0)
                }
                val maxQ = if (isAutoEq) 30.0 else 12.0
                a[i++] = field("q", if (fallback != null) 1.4 else 1.5).coerceIn(0.1, maxQ)
                a[i++] = when (b?.get("channel")?.toString()?.lowercase()) { "left", "l" -> 1.0; "right", "r" -> 2.0; else -> 3.0 }
                a[i++] = flag(b?.get("enabled") != false)
                val id = b?.get("id")?.toString()?.hashCode() ?: 0
                a[i++] = if (ids.add(id)) (id.toLong() and 0xffffffffL).toDouble() else 0.0
            }
            i = start + 1 + 7 * 64
        }
        encode("parametricBands", isAutoEq = false)
        encode("autoEqFilters", isAutoEq = true)
        a[i++] = if (dvcEffective) checkNotNull(level).makeupDb else 0.0
        // Bluetooth headroom protects the transport even with the user
        // limiter off. Slot 35 alone controls the optional limiter.
        a[i++] = flag(!p.isBypassed && (!dvcEffective || !paired) &&
            (remote || level?.bluetoothPort != null || (paired && level == null)))
        check(i == a.size)
        return a
    }
}
