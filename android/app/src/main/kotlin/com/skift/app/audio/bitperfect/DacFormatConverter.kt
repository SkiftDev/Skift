/*
 * Copyright (C) 2026 BitChord Project
 * Adapted from BitChord.
 * SPDX-License-Identifier: Apache-2.0
 * Modified for Skift on 2026-12-30. See THIRD_PARTY_NOTICES.md.
 */
/*
 * SPDX-License-Identifier: Apache-2.0.
 * Extended with Oppenheim-Schafer Minimum-Phase, Apodizing FIR, and
 * Shibata psychoacoustic noise-shaped dither for Skift.
 */
package com.skift.app.audio.bitperfect

import java.nio.ByteBuffer
import java.nio.ByteOrder
import kotlin.math.PI
import kotlin.math.ceil
import kotlin.math.cos
import kotlin.math.exp
import kotlin.math.hypot
import kotlin.math.ln
import kotlin.math.min
import kotlin.math.sin
import kotlin.math.sqrt

/**
 * Fits a track to a DAC's limits OR applies user-requested integer-ratio
 * oversampling (`2x / 4x / Max Integer`) with selectable HQPlayer-class FIR
 * phase/roll-off topology and psychoacoustic noise-shaped dither:
 *
 * - **Linear-Phase Kaiser** (symmetric zero-phase-distortion sinc)
 * - **Minimum-Phase** (Oppenheim-Schafer real-cepstral transform: zero pre-ringing)
 * - **Apodizing** (steep Nyquist stopband reaching full attenuation before `0.5 * fs`)
 * - **Shibata Noise-Shaped** or **Flat TPDF** quantization dither
 *
 * Any stream through here is never reported as 1:1 bit-perfect.
 */
internal class DacFormatConverter(
    private val encoding: Int,
    private val channels: Int,
    inputRate: Int,
    outputRate: Int,
    validBits: Int,
    private val containerBits: Int,
    val filterMode: ResamplerFilterMode = ResamplerFilterMode.LINEAR_PHASE,
    val ditherMode: DitherMode = DitherMode.SHIBATA_NS,
) {
    private val inFrameBytes = BitPerfectPcm.bytesPerSample(encoding) * channels
    private val outFrameBytes = containerBits / 8 * channels
    private val resampler = if (inputRate != outputRate) {
        Resampler(inputRate, outputRate, channels, filterMode)
    } else {
        null
    }
    private val frame = DoubleArray(channels)
    private val dither = ShibataDither(channels = channels, sampleRateHz = outputRate, mode = ditherMode, seed = 0)
    private val scale = (1L shl (validBits - 1)).toDouble()
    private val leftShift = 32 - validBits

    /** Converts until [input] has no whole frame left or [output] has no room for one. */
    fun process(input: ByteBuffer, output: ByteBuffer) {
        input.order(BitPerfectPcm.byteOrder(encoding))
        output.order(ByteOrder.LITTLE_ENDIAN)
        val resampler = resampler
        if (resampler == null) {
            while (input.remaining() >= inFrameBytes && output.remaining() >= outFrameBytes) {
                readFrame(input)
                writeFrame(output)
            }
            return
        }
        while (true) {
            while (resampler.ready) {
                if (output.remaining() < outFrameBytes) return
                resampler.pull(frame)
                writeFrame(output)
            }
            if (input.remaining() < inFrameBytes) return
            readFrame(input)
            resampler.push(frame)
        }
    }

    /**
     * After the last input: writes the frames still inside the filter, which
     * otherwise would cut off the end of the track. Returns true once none are left.
     */
    fun drain(output: ByteBuffer): Boolean {
        val resampler = resampler ?: return true
        output.order(ByteOrder.LITTLE_ENDIAN)
        while (!resampler.drained) {
            while (!resampler.ready) resampler.pushSilence()
            if (output.remaining() < outFrameBytes) return false
            resampler.pull(frame)
            writeFrame(output)
        }
        return true
    }

    fun reset() {
        resampler?.reset()
        dither.reset()
    }

    private fun readFrame(input: ByteBuffer) {
        for (channel in 0 until channels) frame[channel] = BitPerfectPcm.readNormalized(input, encoding)
    }

    private fun writeFrame(output: ByteBuffer) {
        for (channel in 0 until channels) {
            val quantized = dither.quantize(channel, frame[channel], scale)
            BitPerfectPcm.putSample(output, (quantized shl leftShift).toInt(), containerBits)
        }
    }

    /**
     * Polyphase FIR resampler over the exact rational ratio `(outputRate / inputRate)`
     * supporting Linear-Phase, Cepstral Minimum-Phase, and Apodizing kernels.
     */
    internal class Resampler(
        inputRate: Int,
        outputRate: Int,
        private val channels: Int,
        private val filterMode: ResamplerFilterMode = ResamplerFilterMode.LINEAR_PHASE,
    ) {
        private val divisor = gcd(inputRate, outputRate)
        private val upFactor = outputRate / divisor
        private val downFactor = inputRate / divisor

        private val halfTaps = ceil(ZERO_CROSSINGS * maxOf(1.0, downFactor.toDouble() / upFactor)).toInt()
        internal val taps = halfTaps * 2
        internal val table = buildTable()

        private val history = DoubleArray(taps * 2 * channels)
        private var filled = 0
        private var start = 0
        private var phase = 0
        private var pushed = 0L
        private var pulled = 0L

        init {
            reset()
        }

        val ready: Boolean get() = start + taps <= filled

        val drained: Boolean
            get() = pulled >= (pushed * upFactor + downFactor - 1) / downFactor

        fun push(frame: DoubleArray) {
            pushed++
            append(frame)
        }

        fun pushSilence() {
            makeRoom()
            history.fill(0.0, filled * channels, (filled + 1) * channels)
            filled++
        }

        fun pull(into: DoubleArray) {
            val row = phase * taps
            for (channel in 0 until channels) {
                var sum = 0.0
                var at = start * channels + channel
                for (tap in 0 until taps) {
                    sum += table[row + tap] * history[at]
                    at += channels
                }
                into[channel] = sum * HEADROOM
            }
            phase += downFactor
            start += phase / upFactor
            phase %= upFactor
            pulled++
        }

        fun reset() {
            history.fill(0.0)
            // Minimum-phase concentrates impulse energy at the start (minimal group delay);
            // linear-phase and apodizing centre on halfTaps - 1.
            filled = if (filterMode == ResamplerFilterMode.MINIMUM_PHASE) taps - 1 else halfTaps - 1
            start = 0
            phase = 0
            pushed = 0
            pulled = 0
        }

        private fun append(frame: DoubleArray) {
            makeRoom()
            frame.copyInto(history, filled * channels)
            filled++
        }

        private fun makeRoom() {
            if ((filled + 1) * channels <= history.size) return
            history.copyInto(history, 0, start * channels, filled * channels)
            filled -= start
            start = 0
        }

        private fun buildTable(): DoubleArray {
            val cutoffFactor = when (filterMode) {
                ResamplerFilterMode.APODIZING -> APODIZING_CUTOFF
                ResamplerFilterMode.LINEAR_PHASE, ResamplerFilterMode.MINIMUM_PHASE -> CUTOFF
            }
            val beta = if (filterMode == ResamplerFilterMode.APODIZING) APODIZING_BETA else KAISER_BETA
            val cutoff = 0.5 * cutoffFactor * min(1.0, upFactor.toDouble() / downFactor)

            if (filterMode == ResamplerFilterMode.MINIMUM_PHASE && upFactor * taps <= MAX_CEPSTRAL_PROTOTYPE) {
                return buildMinimumPhaseTable(cutoff, beta)
            }

            val result = DoubleArray(upFactor * taps)
            val windowDivisor = besselI0(beta)
            for (row in 0 until upFactor) {
                val offset = row.toDouble() / upFactor
                var sum = 0.0
                for (tap in 0 until taps) {
                    val distance = offset - (tap - (halfTaps - 1))
                    val position = distance / halfTaps
                    val window = besselI0(beta * sqrt(maxOf(0.0, 1.0 - position * position))) / windowDivisor
                    val value = sinc(2.0 * cutoff * distance) * window
                    result[row * taps + tap] = value
                    sum += value
                }
                if (sum != 0.0) {
                    for (tap in 0 until taps) result[row * taps + tap] /= sum
                }
            }
            return result
        }

        /**
         * Builds the full upsampled linear-phase prototype `h[0..L-1]`, converts
         * it to its exact minimum-phase counterpart via the Oppenheim-Schafer
         * real-cepstral transform (zero pre-ringing, identical magnitude spectrum),
         * and decomposes back into `upFactor` normalized polyphase rows.
         */
        private fun buildMinimumPhaseTable(cutoffPerInputSample: Double, beta: Double): DoubleArray {
            val protoLen = upFactor * taps
            val halfProto = (protoLen - 1) * 0.5
            val windowDivisor = besselI0(beta)
            val proto = DoubleArray(protoLen)
            for (n in 0 until protoLen) {
                val distInput = (n - halfProto) / upFactor.toDouble()
                val pos = (n - halfProto) / (halfProto + 1.0)
                val w = besselI0(beta * sqrt(maxOf(0.0, 1.0 - pos * pos))) / windowDivisor
                proto[n] = sinc(2.0 * cutoffPerInputSample * distInput) * w
            }

            val minPhaseProto = toMinimumPhase(proto)
            val result = DoubleArray(upFactor * taps)
            // Note: history[start + tap] has older samples at lower tap indices and
            // newest samples at tap = taps - 1, so causal min-phase impulse index k=0
            // multiplies the newest sample (tap = taps - 1).
            for (row in 0 until upFactor) {
                var sum = 0.0
                for (tap in 0 until taps) {
                    val causalIdx = (taps - 1 - tap) * upFactor + row
                    val v = minPhaseProto[causalIdx]
                    result[row * taps + tap] = v
                    sum += v
                }
                if (sum != 0.0) {
                    for (tap in 0 until taps) result[row * taps + tap] /= sum
                }
            }
            return result
        }
    }

    companion object {
        private const val ZERO_CROSSINGS = 16
        private const val KAISER_BETA = 9.0
        private const val APODIZING_BETA = 10.5
        private const val CUTOFF = 0.96
        /** Reaches full stopband attenuation cleanly before 0.5 * fs (eliminates Nyquist ringing). */
        private const val APODIZING_CUTOFF = 0.908
        /** Keeps cepstral FFT fast (< 8 ms) for all standard audio rate ratios (e.g. 44.1 -> 352.8, 44.1 -> 48). */
        private const val MAX_CEPSTRAL_PROTOTYPE = 8_192

        /** 0.25 dB of headroom so intersample peaks created by band-limiting do not clip. */
        private const val HEADROOM = 0.9716
        private const val MAX_TABLE_ENTRIES = 1_048_576

        /** Whether [inputRate] -> [outputRate] fits in a bounded polyphase sinc table. */
        fun canResample(inputRate: Int, outputRate: Int): Boolean {
            if (inputRate <= 0 || outputRate <= 0) return false
            if (inputRate == outputRate) return true
            val d = gcd(inputRate, outputRate)
            val up = (outputRate / d).toLong()
            val down = (inputRate / d).toLong()
            val halfTaps = ceil(ZERO_CROSSINGS * maxOf(1.0, down.toDouble() / up.toDouble())).toLong()
            val entries = up * halfTaps * 2L
            return entries in 1L..MAX_TABLE_ENTRIES
        }

        private fun sinc(x: Double): Double = if (x == 0.0) 1.0 else sin(PI * x) / (PI * x)

        private fun besselI0(x: Double): Double {
            var sum = 1.0
            var term = 1.0
            val half = x / 2.0
            for (k in 1..20) {
                term *= (half / k) * (half / k)
                sum += term
                if (term < 1e-12 * sum) break
            }
            return sum
        }

        private fun gcd(a: Int, b: Int): Int = if (b == 0) a else gcd(b, a % b)

        /**
         * Pure Oppenheim-Schafer real-cepstral minimum-phase conversion (exposed
         * internally for isolated spectral & pre-ringing unit verification).
         */
        internal fun toMinimumPhase(linearPrototype: DoubleArray): DoubleArray {
            val len = linearPrototype.size
            var fftSize = 1
            while (fftSize < len * 4) fftSize = fftSize shl 1
            fftSize = maxOf(fftSize, 1024)

            val re = DoubleArray(fftSize)
            val im = DoubleArray(fftSize)
            linearPrototype.copyInto(re, 0, 0, len)

            fftRadix2(re, im, inverse = false)
            for (k in 0 until fftSize) {
                val mag = hypot(re[k], im[k])
                re[k] = ln(maxOf(mag, 1e-12))
                im[k] = 0.0
            }
            fftRadix2(re, im, inverse = true)

            // Causal minimum-phase cepstral liftering window
            val half = fftSize / 2
            for (n in 1 until half) {
                re[n] *= 2.0
                im[n] = 0.0
            }
            im[0] = 0.0
            im[half] = 0.0
            for (n in half + 1 until fftSize) {
                re[n] = 0.0
                im[n] = 0.0
            }

            fftRadix2(re, im, inverse = false)
            for (k in 0 until fftSize) {
                val e = exp(re[k].coerceIn(-30.0, 30.0))
                val phase = im[k]
                re[k] = e * cos(phase)
                im[k] = e * sin(phase)
            }
            fftRadix2(re, im, inverse = true)

            return DoubleArray(len) { re[it] }
        }

        internal fun fftRadix2(re: DoubleArray, im: DoubleArray, inverse: Boolean) {
            val n = re.size
            var j = 0
            for (i in 1 until n) {
                var bit = n shr 1
                while (j and bit != 0) {
                    j = j xor bit
                    bit = bit shr 1
                }
                j = j xor bit
                if (i < j) {
                    val tr = re[i]; re[i] = re[j]; re[j] = tr
                    val ti = im[i]; im[i] = im[j]; im[j] = ti
                }
            }
            val sign = if (inverse) 1.0 else -1.0
            var len = 2
            while (len <= n) {
                val ang = sign * 2.0 * PI / len
                val wLenRe = cos(ang)
                val wLenIm = sin(ang)
                var i = 0
                while (i < n) {
                    var wRe = 1.0
                    var wIm = 0.0
                    val half = len shr 1
                    for (k in 0 until half) {
                        val uRe = re[i + k]
                        val uIm = im[i + k]
                        val vRe = re[i + k + half] * wRe - im[i + k + half] * wIm
                        val vIm = re[i + k + half] * wIm + im[i + k + half] * wRe
                        re[i + k] = uRe + vRe
                        im[i + k] = uIm + vIm
                        re[i + k + half] = uRe - vRe
                        im[i + k + half] = uIm - vIm
                        val nextWRe = wRe * wLenRe - wIm * wLenIm
                        wIm = wRe * wLenIm + wIm * wLenRe
                        wRe = nextWRe
                    }
                    i += len
                }
                len = len shl 1
            }
            if (inverse) {
                val invN = 1.0 / n
                for (i in 0 until n) {
                    re[i] *= invN
                    im[i] *= invN
                }
            }
        }
    }
}
