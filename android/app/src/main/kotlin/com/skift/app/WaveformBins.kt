package com.skift.app

import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.exp
import kotlin.math.sqrt

/** Timestamp-indexed overview. No PCM retained and no per-frame allocation.
 * Reduce the two channels independently so out-of-phase stereo stays visible.
 * Each column stores peak, RMS, low and high energy fractions as four bytes.
 */
internal class WaveformBins(private val lengthMs: Int, private val bins: Int) {
    private val counts = IntArray(bins)
    private val peak = DoubleArray(bins)
    private val energy = DoubleArray(bins)
    private val lowEnergy = DoubleArray(bins)
    private val midEnergy = DoubleArray(bins)
    private val highEnergy = DoubleArray(bins)
    private val low = DoubleArray(2)
    private val smooth = DoubleArray(2)
    private var rate = 0
    private var a = 0.0
    private var b = 0.0

    fun configure(sampleRate: Int) {
        if (rate == sampleRate) return
        rate = sampleRate
        a = 1 - exp(-2 * PI * 200 / rate)
        b = 1 - exp(-2 * PI * 2200 / rate)
    }

    fun add(us: Long, ch: Int, sample: Float) {
        if (ch > 1 || !sample.isFinite()) return
        val i = (us * bins / (lengthMs * 1000L)).toInt()
        if (i !in 0 until bins) return
        val x = sample.toDouble().coerceIn(-1.0, 1.0)
        low[ch] += a * (x - low[ch])
        smooth[ch] += b * (x - smooth[ch])
        val mid = smooth[ch] - low[ch]
        val high = x - smooth[ch]
        lowEnergy[i] += low[ch] * low[ch]
        midEnergy[i] += mid * mid
        highEnergy[i] += high * high
        peak[i] = maxOf(peak[i], abs(x))
        energy[i] += x * x
        counts[i]++
    }

    fun finish(): ByteArray? {
        if (counts.count { it > 0 } < bins * .95) return null
        val output = ByteArray(bins * 4)
        for (i in counts.indices) {
            if (counts[i] == 0) continue
            val total = lowEnergy[i] + midEnergy[i] + highEnergy[i] + 1e-18
            output[i*4] = (255 * peak[i] + .5).toInt().toByte()
            output[i*4+1] = (255 * sqrt(energy[i] / counts[i]) + .5).toInt().toByte()
            output[i*4+2] = (255 * lowEnergy[i] / total).toInt().toByte()
            output[i*4+3] = (255 * highEnergy[i] / total).toInt().toByte()
        }
        return output
    }
}
