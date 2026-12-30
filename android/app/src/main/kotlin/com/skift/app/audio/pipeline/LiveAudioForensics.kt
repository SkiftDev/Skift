package com.skift.app.audio.pipeline

import androidx.media3.common.C
import com.skift.app.audio.bitperfect.BitPerfectPcm
import java.nio.ByteBuffer
import java.nio.ByteOrder
import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.log10
import kotlin.math.max
import kotlin.math.pow
import kotlin.math.tan

/**
 * Real-time, zero-allocation audiophile forensic analyzer running on both the
 * Bit-Perfect direct path and the normal Sound Lab DSP path:
 *
 * 1. **24-Bit Activity LED Mask & Fake-24-Bit Detector** (RME DigiCheck-style):
 *    Tracks both live per-block active bits and track-cumulative non-zero LSBs,
 *    detecting 16-bit audio zero-padded inside 24/32-bit Hi-Res containers.
 * 2. **Decoded-to-Wire Bit-Integrity Proof (CRC32 + Bit-Diff Counter)**:
 *    Verifies frame-by-frame that integer PCM handed to the USB DAC transport
 *    matches Media3's decoded PCM with zero altered bits.
 * 3. **4x Oversampled ITU-R BS.1770-4 True-Peak (dBTP) & Intersample Peak (ISP)**:
 *    Uses the exact Annex 2 Table 1 48-tap polyphase FIR to detect overshoots
 *    above 0.0 dBTP even when raw sample values stay <= 0.0 dBFS.
 * 4. **Sample-Rate-Adaptive EBU R128 K-Weighted Short-Term LUFS (3 s) & Live DR**:
 *    Computes exact bilinear-transformed BS.1770-4 K-weighting coefficients for
 *    any sample rate (8..768 kHz), rolling 30 x 100 ms blocks into Short-Term
 *    LUFS and PLR/crest Dynamic Range (dB).
 *
 * Informational only — never alters the 0–100 Skift signal-path score.
 */
object LiveAudioForensics {

    data class Snapshot(
        val containerBitDepth: Int = 0,
        val effectiveBitDepth: Int = 0,
        val bitActivityMask: Int = 0,
        val isZeroPaddedBitDepth: Boolean = false,
        val samplePeakDbfs: Double = -120.0,
        val truePeakDbtp: Double = -120.0,
        val intersamplePeakCount: Long = 0L,
        val shortTermLufs: Double = -70.0,
        val liveDynamicRangeDb: Double = 0.0,
        val wireIntegrityFrames: Long = 0L,
        val wireBitDiffCount: Long = 0L,
        val wireCrc32Hex: String = "",
        val analyzedFrames: Long = 0L,
    ) {
        val wireIntegrityVerified: Boolean
            get() = wireIntegrityFrames > 0L && wireBitDiffCount == 0L

        fun toMap(): Map<String, Any?> = linkedMapOf(
            "forensicContainerBits" to containerBitDepth,
            "forensicEffectiveBits" to effectiveBitDepth,
            "forensicBitActivityMask" to bitActivityMask,
            "forensicZeroPaddedBitDepth" to isZeroPaddedBitDepth,
            "forensicSamplePeakDbfs" to samplePeakDbfs,
            "forensicTruePeakDbtp" to truePeakDbtp,
            "forensicIntersamplePeaks" to intersamplePeakCount,
            "forensicShortTermLufs" to shortTermLufs,
            "forensicDynamicRangeDb" to liveDynamicRangeDb,
            "forensicWireFrames" to wireIntegrityFrames,
            "forensicWireBitDiffs" to wireBitDiffCount,
            "forensicWireVerified" to wireIntegrityVerified,
            "forensicWireCrc32" to wireCrc32Hex,
            "forensicAnalyzedFrames" to analyzedFrames,
        )
    }

    // ITU-R BS.1770-4 Annex 2 Table 1: 48-tap (4 x 12) 4x oversampling polyphase FIR
    private val ITU_TP_P0 = floatArrayOf(
        0.0017089844f, 0.010986328f, -0.01965332f, 0.033203125f, -0.059448242f, 0.1373291f,
        0.97216797f, -0.10229492f, 0.047607422f, -0.026611328f, 0.014892578f, -0.008300781f,
    )
    private val ITU_TP_P1 = floatArrayOf(
        -0.029174805f, 0.029296875f, -0.051757812f, 0.08911133f, -0.1665039f, 0.4650879f,
        0.77978516f, -0.20031738f, 0.1015625f, -0.05822754f, 0.033081055f, -0.018920898f,
    )
    private val ITU_TP_P2 = floatArrayOf(
        -0.018920898f, 0.033081055f, -0.05822754f, 0.1015625f, -0.20031738f, 0.77978516f,
        0.4650879f, -0.1665039f, 0.08911133f, -0.051757812f, 0.029296875f, -0.029174805f,
    )
    private val ITU_TP_P3 = floatArrayOf(
        -0.008300781f, 0.014892578f, -0.026611328f, 0.047607422f, -0.10229492f, 0.97216797f,
        0.1373291f, -0.059448242f, 0.033203125f, -0.01965332f, 0.010986328f, 0.0017089844f,
    )

    // Standard IEEE 802.3 CRC-32 lookup table (allocation-free hot path).
    private val CRC32_TABLE = IntArray(256) { i ->
        var c = i
        repeat(8) {
            c = if ((c and 1) != 0) (c ushr 1) xor 0xEDB88320.toInt() else (c ushr 1)
        }
        c
    }

    /** Exact sample-rate-adaptive ITU-R BS.1770-4 K-weighting coefficients. */
    internal data class KWeightCoeffs(
        // Stage 1: +4 dB High Shelf @ 1681.97 Hz
        val s1b0: Double, val s1b1: Double, val s1b2: Double, val s1a1: Double, val s1a2: Double,
        // Stage 2: RLB High-Pass @ 38.14 Hz
        val s2b0: Double, val s2b1: Double, val s2b2: Double, val s2a1: Double, val s2a2: Double,
    )

    internal fun computeKWeightCoeffs(sampleRateHz: Int): KWeightCoeffs {
        val fs = sampleRateHz.coerceIn(8_000, 768_000).toDouble()

        // Stage 1: High-shelf pre-filter (head acoustics model)
        val f0 = 1681.974450955533
        val dbGain = 3.999843853973347
        val q1 = 0.7071752369554196
        val k1 = tan(PI * f0 / fs)
        val vh = 10.0.pow(dbGain / 20.0)
        val vb = vh.pow(0.4996667741545416)
        val a01 = 1.0 + k1 / q1 + k1 * k1
        val s1b0 = (vh + vb * k1 / q1 + k1 * k1) / a01
        val s1b1 = 2.0 * (k1 * k1 - vh) / a01
        val s1b2 = (vh - vb * k1 / q1 + k1 * k1) / a01
        val s1a1 = 2.0 * (k1 * k1 - 1.0) / a01
        val s1a2 = (1.0 - k1 / q1 + k1 * k1) / a01

        // Stage 2: Revised Low-frequency B-weighting (RLB) high-pass
        val f2 = 38.13547087602444
        val q2 = 0.5003270373238773
        val k2 = tan(PI * f2 / fs)
        val a02 = 1.0 + k2 / q2 + k2 * k2
        val s2b0 = 1.0 / a02
        val s2b1 = -2.0 / a02
        val s2b2 = 1.0 / a02
        val s2a1 = 2.0 * (k2 * k2 - 1.0) / a02
        val s2a2 = (1.0 - k2 / q2 + k2 * k2) / a02

        return KWeightCoeffs(s1b0, s1b1, s1b2, s1a1, s1a2, s2b0, s2b1, s2b2, s2a1, s2a2)
    }

    private const val LUFS_BLOCKS = 30 // 30 x 100 ms = 3.0 s Short-Term EBU R128 window
    private const val MIN_NON_SILENT_FOR_FAKE_BITDEPTH = 24_000L

    private val lock = Any()

    private var sampleRateHz = 48_000
    private var containerBits = 0
    private var kCoeffs = computeKWeightCoeffs(48_000)

    // 24-bit activity & fake-Hi-Res state
    private var cumulativeLsbMask32 = 0
    private var liveBitMask24 = 0
    private var nonSilentFrames = 0L
    private var analyzedFrames = 0L

    // True-Peak / ISP state (12-sample circular rings for L and R)
    private val tpRingL = FloatArray(12)
    private val tpRingR = FloatArray(12)
    private var tpPos = 0
    private var maxSamplePeak = 0.0
    private var maxTruePeak = 0.0
    private var windowPeak = 0.0
    private var ispCount = 0L

    // EBU R128 K-weighted 3s Short-Term LUFS + PLR/DR state
    private var s1z1L = 0.0; private var s1z2L = 0.0
    private var s1z1R = 0.0; private var s1z2R = 0.0
    private var s2z1L = 0.0; private var s2z2L = 0.0
    private var s2z1R = 0.0; private var s2z2R = 0.0
    private var blockEnergyL = 0.0
    private var blockEnergyR = 0.0
    private var rawBlockEnergyL = 0.0
    private var rawBlockEnergyR = 0.0
    private var blockFrames = 0
    private var blockTargetFrames = 4_800
    private val ringEnergyL = DoubleArray(LUFS_BLOCKS)
    private val ringEnergyR = DoubleArray(LUFS_BLOCKS)
    private val ringRawEnergy = DoubleArray(LUFS_BLOCKS)
    private val ringBlockPeak = DoubleArray(LUFS_BLOCKS)
    private var ringIdx = 0
    private var ringFilled = 0
    private var shortTermLufs = -70.0
    private var liveDrDb = 0.0

    // Decoded-to-wire bit-integrity state
    private var wireFrames = 0L
    private var wireBitDiffs = 0L
    private var wireCrc = -1 // ~0

    @Volatile
    private var published = Snapshot()
    @Volatile
    private var lastObservedAtMs = 0L

    fun snapshot(): Snapshot = published

    /** True when audio frames were analyzed within the last 2 seconds (gates live telemetry polling). */
    fun isFlowingRecently(): Boolean {
        val last = lastObservedAtMs
        if (last == 0L) return false
        val delta = System.currentTimeMillis() - last
        return delta in 0L..2_000L
    }

    fun reset(sampleRate: Int = 48_000, containerBitDepth: Int = 0) {
        synchronized(lock) {
            sampleRateHz = sampleRate.coerceIn(8_000, 768_000)
            containerBits = containerBitDepth.coerceIn(0, 32)
            kCoeffs = computeKWeightCoeffs(sampleRateHz)
            cumulativeLsbMask32 = 0
            liveBitMask24 = 0
            nonSilentFrames = 0L
            analyzedFrames = 0L
            tpRingL.fill(0f)
            tpRingR.fill(0f)
            tpPos = 0
            maxSamplePeak = 0.0
            maxTruePeak = 0.0
            windowPeak = 0.0
            ispCount = 0L
            s1z1L = 0.0; s1z2L = 0.0
            s1z1R = 0.0; s1z2R = 0.0
            s2z1L = 0.0; s2z2L = 0.0
            s2z1R = 0.0; s2z2R = 0.0
            blockEnergyL = 0.0
            blockEnergyR = 0.0
            rawBlockEnergyL = 0.0
            rawBlockEnergyR = 0.0
            blockFrames = 0
            blockTargetFrames = max(1, sampleRateHz / 10)
            ringEnergyL.fill(0.0)
            ringEnergyR.fill(0.0)
            ringRawEnergy.fill(0.0)
            ringBlockPeak.fill(0.0)
            ringIdx = 0
            ringFilled = 0
            shortTermLufs = -70.0
            liveDrDb = 0.0
            wireFrames = 0L
            wireBitDiffs = 0L
            wireCrc = -1
            lastObservedAtMs = 0L
            published = Snapshot(containerBitDepth = containerBits)
        }
    }

    /**
     * Analyzes a decoded integer PCM block (before transport write) and optionally
     * verifies bit-for-bit identity against the packed wire buffer handed to USB.
     *
     * Does NOT mutate [input]'s or [wireOutput]'s position or limit.
     */
    fun observeIntegerPcmBlock(
        input: ByteBuffer,
        inputOffset: Int,
        inputBytes: Int,
        inputEncoding: Int,
        channels: Int,
        sampleRate: Int,
        wireOutput: ByteBuffer? = null,
        wireOffset: Int = 0,
        wireBytes: Int = 0,
        wireBits: Int = 0,
        verifyWireIdentity: Boolean = false,
    ) {
        if (channels !in 1..2 || inputBytes <= 0) return
        val inBps = BitPerfectPcm.bytesPerSample(inputEncoding)
        if (inBps <= 0) return
        val inFrameBytes = inBps * channels
        val frames = inputBytes / inFrameBytes
        if (frames <= 0) return

        val detectedContainerBits = when (inputEncoding) {
            C.ENCODING_PCM_16BIT, C.ENCODING_PCM_16BIT_BIG_ENDIAN -> 16
            C.ENCODING_PCM_24BIT, C.ENCODING_PCM_24BIT_BIG_ENDIAN, C.ENCODING_PCM_FLOAT -> 24
            C.ENCODING_PCM_32BIT, C.ENCODING_PCM_32BIT_BIG_ENDIAN -> 32
            else -> 0
        }

        val inOrder = BitPerfectPcm.byteOrder(inputEncoding)
        val inView = input.duplicate().order(inOrder)
        inView.position(inputOffset)
        inView.limit(inputOffset + frames * inFrameBytes)

        val wireBps = wireBits / 8
        val wireView = wireOutput?.takeIf {
            verifyWireIdentity &&
                detectedContainerBits > 0 &&
                wireBps in 2..4 &&
                wireBytes >= frames * channels * wireBps
        }?.duplicate()?.order(ByteOrder.LITTLE_ENDIAN)?.apply {
            position(wireOffset)
            limit(wireOffset + frames * channels * wireBps)
        }

        synchronized(lock) {
            if (sampleRate > 0 && sampleRate != sampleRateHz) {
                reset(sampleRate, detectedContainerBits)
            } else if (detectedContainerBits > 0 && containerBits != detectedContainerBits) {
                containerBits = detectedContainerBits
            }

            var blockMask24 = 0
            for (f in 0 until frames) {
                var lSample32 = 0
                var rSample32 = 0
                var lNorm = 0.0
                var rNorm = 0.0
                var frameNonZero = false
                for (ch in 0 until channels) {
                    val s32: Int
                    val norm: Double
                    if (inputEncoding == C.ENCODING_PCM_FLOAT) {
                        val rawF = inView.float
                        val safeF = if (rawF.isFinite()) rawF else 0f
                        s32 = BitPerfectPcm.recover24(safeF) shl 8
                        norm = safeF.toDouble()
                        if (safeF != 0f) frameNonZero = true
                    } else {
                        s32 = readLeftAlignedInt32(inView, inputEncoding)
                        norm = s32 * INV_INT32
                        if (s32 != 0) frameNonZero = true
                    }
                    if (ch == 0) {
                        lSample32 = s32
                        lNorm = norm
                    } else {
                        rSample32 = s32
                        rNorm = norm
                    }

                    if (detectedContainerBits > 0) {
                        cumulativeLsbMask32 = cumulativeLsbMask32 or s32
                        val s24 = s32 shr 8
                        val mag24 = if (s24 == -8_388_608) 0x7FFFFF else abs(s24)
                        val signBit = if (s24 < 0) 0x800000 else 0
                        blockMask24 = blockMask24 or signBit or (mag24 and 0x7FFFFF)
                    }

                    if (wireView != null) {
                        val wire32 = readLittleEndianLeftAlignedInt32(wireView, wireBits)
                        if (wire32 != s32) {
                            wireBitDiffs++
                        }
                        wireCrc = updateCrc32Int(wireCrc, wire32)
                    }
                }
                if (channels == 1) {
                    rSample32 = lSample32
                    rNorm = lNorm
                }
                if (wireView != null) wireFrames++

                processNormalizedFrameLocked(lNorm, rNorm, frameNonZero)
            }
            liveBitMask24 = blockMask24
            lastObservedAtMs = System.currentTimeMillis()
            publishLocked()
        }
    }

    /**
     * Analyzes stereo normalized Float/Double PCM on the normal Sound Lab DSP path
     * (when Bit-Perfect is inactive) for live True-Peak, ISP, Short-Term LUFS, DR,
     * and bit-activity metering.
     */
    fun observeStereoFloatBlock(
        interleavedStereo: FloatArray,
        frameCount: Int,
        sampleRate: Int,
        sourceContainerBits: Int = 16,
    ) {
        if (frameCount <= 0 || interleavedStereo.size < frameCount * 2) return
        synchronized(lock) {
            if (sampleRate > 0 && sampleRate != sampleRateHz) {
                reset(sampleRate, sourceContainerBits)
            } else if (sourceContainerBits > 0 && containerBits == 0) {
                containerBits = sourceContainerBits
            }
            var blockMask24 = 0
            for (f in 0 until frameCount) {
                val l = interleavedStereo[f * 2]
                val r = interleavedStereo[f * 2 + 1]
                val safeL = if (l.isFinite()) l else 0f
                val safeR = if (r.isFinite()) r else 0f
                val s24L = BitPerfectPcm.recover24(safeL)
                val s24R = BitPerfectPcm.recover24(safeR)
                val magL = if (s24L == -8_388_608) 0x7FFFFF else abs(s24L)
                val magR = if (s24R == -8_388_608) 0x7FFFFF else abs(s24R)
                val signBits = (if (s24L < 0 || s24R < 0) 0x800000 else 0)
                blockMask24 = blockMask24 or signBits or (magL and 0x7FFFFF) or (magR and 0x7FFFFF)
                processNormalizedFrameLocked(safeL.toDouble(), safeR.toDouble(), safeL != 0f || safeR != 0f)
            }
            liveBitMask24 = blockMask24
            lastObservedAtMs = System.currentTimeMillis()
            publishLocked()
        }
    }

    private fun processNormalizedFrameLocked(l: Double, r: Double, nonZero: Boolean) {
        analyzedFrames++
        if (nonZero) nonSilentFrames++

        val absL = abs(l)
        val absR = abs(r)
        val samplePeak = max(absL, absR)
        if (samplePeak > maxSamplePeak) maxSamplePeak = samplePeak
        if (samplePeak > windowPeak) windowPeak = samplePeak

        // 4x ITU-R BS.1770-4 True-Peak polyphase FIR
        tpRingL[tpPos] = l.toFloat()
        tpRingR[tpPos] = r.toFloat()
        val tpL = ituTruePeak12(tpRingL, tpPos).toDouble()
        val tpR = ituTruePeak12(tpRingR, tpPos).toDouble()
        tpPos = (tpPos + 1) % 12
        val tp = max(tpL, tpR)
        if (tp > maxTruePeak) maxTruePeak = tp
        if (tp > 1.0005 && samplePeak <= 1.0001) {
            ispCount++
        }

        // K-weighting biquad cascade (Transposed Direct Form II)
        val c = kCoeffs
        val y1L = c.s1b0 * l + s1z1L
        s1z1L = c.s1b1 * l - c.s1a1 * y1L + s1z2L
        s1z2L = c.s1b2 * l - c.s1a2 * y1L
        val kL = c.s2b0 * y1L + s2z1L
        s2z1L = c.s2b1 * y1L - c.s2a1 * kL + s2z2L
        s2z2L = c.s2b2 * y1L - c.s2a2 * kL

        val y1R = c.s1b0 * r + s1z1R
        s1z1R = c.s1b1 * r - c.s1a1 * y1R + s1z2R
        s1z2R = c.s1b2 * r - c.s1a2 * y1R
        val kR = c.s2b0 * y1R + s2z1R
        s2z1R = c.s2b1 * y1R - c.s2a1 * kR + s2z2R
        s2z2R = c.s2b2 * y1R - c.s2a2 * kR

        blockEnergyL += kL * kL
        blockEnergyR += kR * kR
        rawBlockEnergyL += l * l
        rawBlockEnergyR += r * r
        blockFrames++

        if (blockFrames >= blockTargetFrames) {
            val invN = 1.0 / blockFrames
            ringEnergyL[ringIdx] = blockEnergyL * invN
            ringEnergyR[ringIdx] = blockEnergyR * invN
            ringRawEnergy[ringIdx] = 0.5 * (rawBlockEnergyL + rawBlockEnergyR) * invN
            ringBlockPeak[ringIdx] = windowPeak
            ringIdx = (ringIdx + 1) % LUFS_BLOCKS
            if (ringFilled < LUFS_BLOCKS) ringFilled++

            var sumL = 0.0
            var sumR = 0.0
            var sumRaw = 0.0
            var peak3s = 0.0
            for (i in 0 until ringFilled) {
                sumL += ringEnergyL[i]
                sumR += ringEnergyR[i]
                sumRaw += ringRawEnergy[i]
                if (ringBlockPeak[i] > peak3s) peak3s = ringBlockPeak[i]
            }
            val meanPower = (sumL + sumR) / ringFilled
            shortTermLufs = if (meanPower > 1e-10) {
                (-0.691 + 10.0 * log10(meanPower)).coerceIn(-70.0, 6.0)
            } else {
                -70.0
            }
            val perChMeanPower = sumRaw / ringFilled
            if (perChMeanPower > 1e-10 && peak3s > 1e-6) {
                // Per-channel TT-DR-style crest factor (pure sine = DR3, brickwalled = DR5, audiophile = DR12+)
                val rmsDb = 10.0 * log10(perChMeanPower)
                val peakDb = 20.0 * log10(peak3s)
                liveDrDb = (peakDb - rmsDb).coerceIn(0.0, 30.0)
            }
            blockEnergyL = 0.0
            blockEnergyR = 0.0
            rawBlockEnergyL = 0.0
            rawBlockEnergyR = 0.0
            blockFrames = 0
            windowPeak = 0.0
        }
    }

    private fun publishLocked() {
        val effBits = computeEffectiveBitsLocked()
        val zeroPadded = containerBits >= 24 &&
            nonSilentFrames >= MIN_NON_SILENT_FOR_FAKE_BITDEPTH &&
            effBits in 1..16
        val samplePeakDb = if (maxSamplePeak > 1e-6) (20.0 * log10(maxSamplePeak)).coerceIn(-120.0, 6.0) else -120.0
        val truePeakDb = if (maxTruePeak > 1e-6) (20.0 * log10(maxTruePeak)).coerceIn(-120.0, 12.0) else -120.0
        val crcHex = if (wireFrames > 0L) {
            (wireCrc.inv().toLong() and 0xFFFFFFFFL).toString(16).padStart(8, '0').uppercase()
        } else {
            ""
        }
        published = Snapshot(
            containerBitDepth = containerBits,
            effectiveBitDepth = effBits,
            bitActivityMask = liveBitMask24,
            isZeroPaddedBitDepth = zeroPadded,
            samplePeakDbfs = samplePeakDb,
            truePeakDbtp = truePeakDb,
            intersamplePeakCount = ispCount,
            shortTermLufs = shortTermLufs,
            liveDynamicRangeDb = liveDrDb,
            wireIntegrityFrames = wireFrames,
            wireBitDiffCount = wireBitDiffs,
            wireCrc32Hex = crcHex,
            analyzedFrames = analyzedFrames,
        )
    }

    private fun computeEffectiveBitsLocked(): Int {
        if (cumulativeLsbMask32 == 0) return containerBits
        val trailingZeros = Integer.numberOfTrailingZeros(cumulativeLsbMask32)
        val rawEffective = (32 - trailingZeros).coerceIn(1, 32)
        return if (containerBits > 0) rawEffective.coerceAtMost(containerBits) else rawEffective
    }

    private fun ituTruePeak12(ring: FloatArray, writeIdx: Int): Float {
        var p0 = 0f; var p1 = 0f; var p2 = 0f; var p3 = 0f
        var idx = writeIdx
        for (k in 0 until 12) {
            val s = ring[idx]
            p0 += s * ITU_TP_P0[k]
            p1 += s * ITU_TP_P1[k]
            p2 += s * ITU_TP_P2[k]
            p3 += s * ITU_TP_P3[k]
            idx = if (idx == 0) 11 else idx - 1
        }
        return max(max(abs(p0), abs(p1)), max(abs(p2), abs(p3)))
    }

    private fun readLeftAlignedInt32(buffer: ByteBuffer, encoding: Int): Int = when (encoding) {
        C.ENCODING_PCM_16BIT, C.ENCODING_PCM_16BIT_BIG_ENDIAN -> buffer.short.toInt() shl 16
        C.ENCODING_PCM_24BIT -> {
            val b0 = buffer.get().toInt() and 0xFF
            val b1 = buffer.get().toInt() and 0xFF
            val b2 = buffer.get().toInt()
            (b0 shl 8) or (b1 shl 16) or (b2 shl 24)
        }
        C.ENCODING_PCM_24BIT_BIG_ENDIAN -> {
            val b0 = buffer.get().toInt()
            val b1 = buffer.get().toInt() and 0xFF
            val b2 = buffer.get().toInt() and 0xFF
            (b0 shl 24) or (b1 shl 16) or (b2 shl 8)
        }
        C.ENCODING_PCM_32BIT, C.ENCODING_PCM_32BIT_BIG_ENDIAN -> buffer.int
        C.ENCODING_PCM_FLOAT -> {
            val f = buffer.float
            if (f.isFinite()) BitPerfectPcm.recover24(f) shl 8 else 0
        }
        else -> 0
    }

    private fun readLittleEndianLeftAlignedInt32(buffer: ByteBuffer, bits: Int): Int = when (bits) {
        16 -> buffer.short.toInt() shl 16
        24 -> {
            val b0 = buffer.get().toInt() and 0xFF
            val b1 = buffer.get().toInt() and 0xFF
            val b2 = buffer.get().toInt()
            (b0 shl 8) or (b1 shl 16) or (b2 shl 24)
        }
        32 -> buffer.int
        else -> 0
    }

    private fun updateCrc32Int(crc: Int, value: Int): Int {
        var c = crc
        c = (c ushr 8) xor CRC32_TABLE[(c xor (value and 0xFF)) and 0xFF]
        c = (c ushr 8) xor CRC32_TABLE[(c xor ((value ushr 8) and 0xFF)) and 0xFF]
        c = (c ushr 8) xor CRC32_TABLE[(c xor ((value ushr 16) and 0xFF)) and 0xFF]
        c = (c ushr 8) xor CRC32_TABLE[(c xor ((value ushr 24) and 0xFF)) and 0xFF]
        return c
    }

    private const val INV_INT32 = 1.0 / 2147483648.0
}
