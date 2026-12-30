package com.skift.app.audio.bitperfect

import kotlin.math.floor
import kotlin.random.Random

/**
 * Pure, zero-allocation quantization dither engine supporting:
 * - **Flat TPDF** (1-LSB triangular probability density function)
 * - **Shibata 5th-order psychoacoustic noise-shaped dither** at 44.1/48 kHz
 *   (`H_noise(z) = 1 - sum(c[k] * z^-(k+1))`, ~18 dB noise reduction in the
 *   2–4 kHz human ear sensitivity peak) and 2nd-order ultrasonic noise shaper
 *   at 88.2 kHz+ (`(1 - 0.75 z^-1)^2`).
 *
 * Digital silence stays exact digital zero after the short error-decay tail.
 */
class ShibataDither(
    private val channels: Int,
    sampleRateHz: Int,
    val mode: DitherMode = DitherMode.SHIBATA_NS,
    seed: Int = 0x51B47A,
) {
    private val coeffs: DoubleArray = when {
        mode == DitherMode.TPDF -> DoubleArray(0)
        sampleRateHz <= 52_000 -> SHIBATA_44_48_COEFFS
        else -> ULTRASONIC_HIRES_COEFFS
    }
    private val order = coeffs.size
    private val errHist = Array(channels.coerceAtLeast(1)) { DoubleArray(maxOf(1, order)) }
    private val silenceRun = IntArray(channels.coerceAtLeast(1))
    private val rng = Random(seed)

    fun reset() {
        for (ch in errHist.indices) {
            errHist[ch].fill(0.0)
            silenceRun[ch] = 0
        }
    }

    /**
     * Quantizes normalized `sample` in `[-1.0, 1.0]` to a signed integer in
     * `[-scale, scale - 1]` (where `scale = 2^(validBits - 1)`).
     */
    fun quantize(channel: Int, sample: Double, scale: Double): Long {
        val ch = channel.coerceIn(0, errHist.lastIndex)
        if (!sample.isFinite()) return 0L

        if (sample == 0.0) {
            silenceRun[ch]++
            if (mode == DitherMode.TPDF || silenceRun[ch] > 32) {
                if (order > 0) errHist[ch].fill(0.0)
                return 0L
            }
        } else {
            silenceRun[ch] = 0
        }

        val target = sample * scale
        val tpdf = rng.nextDouble() - rng.nextDouble()

        if (order == 0) {
            val rounded = floor(target + tpdf + 0.5).coerceIn(-scale, scale - 1.0)
            return rounded.toLong()
        }

        val hist = errHist[ch]
        var feedback = 0.0
        for (k in 0 until order) {
            feedback += coeffs[k] * hist[k]
        }
        val u = target - feedback
        val q = floor(u + tpdf + 0.5).coerceIn(-scale, scale - 1.0)
        // Quantization error clamped strictly to prevent limit cycles on clipping edges.
        val err = (q - u).coerceIn(-2.0, 2.0)

        for (k in order - 1 downTo 1) {
            hist[k] = hist[k - 1]
        }
        hist[0] = err
        return q.toLong()
    }

    companion object {
        // Shibata 5th-order psychoacoustic curve (44.1 / 48 kHz)
        private val SHIBATA_44_48_COEFFS = doubleArrayOf(2.033, -2.165, 1.959, -1.590, 0.6149)

        // 2nd-order ultrasonic curve for >= 88.2 kHz: H(z) = (1 - 0.75*z^-1)^2
        private val ULTRASONIC_HIRES_COEFFS = doubleArrayOf(1.5, -0.5625)
    }
}
