package com.skift.app.dsp

import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.cos
import kotlin.math.cosh
import kotlin.math.exp
import kotlin.math.ln
import kotlin.math.log10
import kotlin.math.max
import kotlin.math.min
import kotlin.math.pow
import kotlin.math.roundToInt
import kotlin.math.sin
import kotlin.math.sqrt
import kotlin.math.tan
import kotlin.math.tanh

/**
 * Pure Kotlin real-time 32-bit float stereo DSP engine powering all 11 Sound Lab modules.
 *
 * Zero Android framework dependencies so every DSP module and the pause-tail reverb
 * decay can be verified directly in JVM unit tests with real PCM waveforms.
 *
 * Allocation-free inside [processStereo] and [processTailStereo].
 */
class SkiftDspCore(initialSampleRate: Int = 48000) {

    companion object {
        private const val TWO_PI = 2.0 * PI
        private const val INV_SQRT_8 = 0.35355339f
        private const val DENORMAL_EPS = 1e-20f

        private val EQ_FREQS_5_HZ = doubleArrayOf(
            60.0, 230.0, 910.0, 3600.0, 14000.0
        )

        private val EQ_FREQS_HZ = doubleArrayOf(
            32.0, 64.0, 125.0, 250.0, 500.0, 1000.0, 2000.0, 4000.0, 8000.0, 16000.0
        )

        private val EQ_FREQS_15_HZ = doubleArrayOf(
            25.0, 40.0, 63.0, 100.0, 160.0, 250.0, 400.0, 630.0,
            1000.0, 1600.0, 2500.0, 4000.0, 6300.0, 10000.0, 16000.0
        )

        private val EQ_FREQS_31_HZ = doubleArrayOf(
            20.0, 25.0, 31.5, 40.0, 50.0, 63.0, 80.0, 100.0, 125.0, 160.0,
            200.0, 250.0, 315.0, 400.0, 500.0, 630.0, 800.0, 1000.0, 1250.0, 1600.0,
            2000.0, 2500.0, 3150.0, 4000.0, 5000.0, 6300.0, 8000.0, 10000.0, 12500.0, 16000.0, 20000.0
        )

        // Mutually prime FDN base lengths at 48 kHz (31 ms .. 83 ms)
        private val FDN_BASE_LENGTHS_48K = intArrayOf(
            1499, 1787, 2111, 2447, 2801, 3187, 3581, 3989
        )

        // Mutually prime 4-line pre-EQ spatial room FDN base lengths at 48 kHz (19 ms .. 37 ms)
        private val SVC_FDN_BASE_48K = intArrayOf(911, 1187, 1451, 1759)
        private val SVC_ER_TAPS_MS_L = floatArrayOf(6.2f, 12.8f, 20.4f, 31.1f)
        private val SVC_ER_TAPS_MS_R = floatArrayOf(8.5f, 15.6f, 24.3f, 35.8f)
        private val SVC_ER_GAINS = floatArrayOf(0.52f, 0.39f, 0.28f, 0.19f)

        // Early-reflection tap times in milliseconds (L/R interleaved pairs)
        private val ER_TAPS_MS_L = floatArrayOf(7.1f, 13.7f, 21.3f, 31.9f, 44.3f, 59.1f)
        private val ER_TAPS_MS_R = floatArrayOf(9.3f, 16.9f, 25.1f, 36.7f, 49.7f, 65.3f)
        private val ER_GAINS = floatArrayOf(0.55f, 0.44f, 0.36f, 0.28f, 0.22f, 0.16f)

        // Reverse-space progressive swell tap times (ms) and rising weights
        private val REV_SWELL_MS = floatArrayOf(42f, 84f, 128f, 174f, 224f, 276f)
        private val REV_SWELL_GAINS = floatArrayOf(0.10f, 0.19f, 0.32f, 0.49f, 0.72f, 1.00f)

        private fun safeSample(x: Float): Float {
            if (!x.isFinite()) return 0f
            return if (abs(x) < DENORMAL_EPS) 0f else x
        }

        private fun safeDouble(x: Double): Double {
            if (!x.isFinite()) return 0.0
            return if (abs(x) < 1e-25) 0.0 else x
        }

        /**
         * Transparent final safety guard starting only above -0.035 dBFS (0.996).
         * Keeps clean mastered tracks (-0.3..0 dBFS) 100% bit-linear with zero
         * premature tanh waveshaping distortion.
         */
        private fun softLimit(x: Float): Float {
            val s = safeSample(x)
            val a = abs(s)
            if (a <= 0.996f) return s
            val excess = (a - 0.996f) / 0.004f
            val shaped = 0.996f + 0.004f * tanh(excess.toDouble()).toFloat()
            return if (s >= 0f) shaped else -shaped
        }

        // ITU-R BS.1770-4 Annex 2 Table 1: 48-tap (4x12) 4x oversampling polyphase FIR true-peak detector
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

        private val PEAKING_SKIRT_MULTS = doubleArrayOf(0.15, 0.35, 0.60, 1.00, 1.60, 2.50, 4.00)
        private val SHELF_NYQ_FRACS = doubleArrayOf(0.10, 0.30, 0.50, 0.70, 0.85, 0.95)

        /**
         * Analytical Fejér-Riesz minimum-phase spectral factorization of a quadratic
         * polynomial `P(phi) = c0 + c1*phi + c2*phi^2` where `phi = sin^2(w/2)`.
         */
        private fun factorMinPhasePhiPoly(
            c0: Double,
            c1: Double,
            c2: Double,
            out: DoubleArray,
            offset: Int,
        ): Boolean {
            val capC0 = c0
            val capC1 = c0 + c1 + c2
            val capC2 = -0.25 * c2
            if (capC0 < -1e-12 || capC1 < -1e-12) return false
            val sC0 = sqrt(max(0.0, capC0))
            val sC1 = sqrt(max(0.0, capC1))
            val w = 0.5 * (sC0 + sC1)
            val disc = w * w + capC2
            if (disc < -1e-12) return false
            val sD = sqrt(max(0.0, disc))
            val k0 = 0.5 * (w + sD)
            if (k0 <= 1e-15 || !k0.isFinite()) return false
            out[offset] = k0
            out[offset + 1] = 0.5 * (sC0 - sC1)
            out[offset + 2] = 0.5 * (w - sD)
            return true
        }

        private fun computeRbjPeakingCoeffs(
            sr: Double,
            fc: Double,
            safeQ: Double,
            clampedGain: Double,
            out: DoubleArray,
        ) {
            val a = 10.0.pow(clampedGain / 40.0)
            val w0 = TWO_PI * fc / sr
            val cosW0 = cos(w0)
            val sinW0 = sin(w0)
            val alpha = sinW0 / (2.0 * safeQ)
            val invA0 = 1.0 / (1.0 + alpha / a)
            out[0] = (1.0 + alpha * a) * invA0
            out[1] = (-2.0 * cosW0) * invA0
            out[2] = (1.0 - alpha * a) * invA0
            out[3] = (-2.0 * cosW0) * invA0
            out[4] = (1.0 - alpha / a) * invA0
        }

        private fun computeRbjShelfCoeffs(
            sr: Double,
            fc: Double,
            safeQ: Double,
            clampedGain: Double,
            isHigh: Boolean,
            out: DoubleArray,
        ) {
            val a = 10.0.pow(clampedGain / 40.0)
            val w0 = TWO_PI * fc / sr
            val cosW0 = cos(w0)
            val sinW0 = sin(w0)
            val alpha = sinW0 / (2.0 * safeQ)
            val twoSqrtAAlpha = 2.0 * sqrt(a) * alpha
            if (isHigh) {
                val invA0 = 1.0 / ((a + 1.0) - (a - 1.0) * cosW0 + twoSqrtAAlpha)
                out[0] = a * ((a + 1.0) + (a - 1.0) * cosW0 + twoSqrtAAlpha) * invA0
                out[1] = -2.0 * a * ((a - 1.0) + (a + 1.0) * cosW0) * invA0
                out[2] = a * ((a + 1.0) + (a - 1.0) * cosW0 - twoSqrtAAlpha) * invA0
                out[3] = 2.0 * ((a - 1.0) - (a + 1.0) * cosW0) * invA0
                out[4] = ((a + 1.0) - (a - 1.0) * cosW0 - twoSqrtAAlpha) * invA0
            } else {
                val invA0 = 1.0 / ((a + 1.0) + (a - 1.0) * cosW0 + twoSqrtAAlpha)
                out[0] = a * ((a + 1.0) - (a - 1.0) * cosW0 + twoSqrtAAlpha) * invA0
                out[1] = 2.0 * a * ((a - 1.0) - (a + 1.0) * cosW0) * invA0
                out[2] = a * ((a + 1.0) - (a - 1.0) * cosW0 - twoSqrtAAlpha) * invA0
                out[3] = -2.0 * ((a - 1.0) + (a + 1.0) * cosW0) * invA0
                out[4] = ((a + 1.0) + (a - 1.0) * cosW0 - twoSqrtAAlpha) * invA0
            }
        }

        /**
         * Studio-grade Sanathanan-Koerner Fejér-Riesz Nyquist-matched peaking biquad
         * written into [out] = `[b0, b1, b2, a1, a2]`.
         * Matches exact continuous-time analog DC, peak at `fc`, Nyquist gain, and both
         * bell skirts all the way to 20 kHz at 44.1 / 48 kHz (even for wide Q < 0.7 bells
         * where classic Orfanidis clamps `G1` and explodes bandwidth), with exact machine-epsilon
         * reciprocal boost/cut cancellation (`H_cut(z) = 1 / H_boost(z)`).
         */
        private fun computeOrfanidisPeakingCoeffs(
            sampleRate: Double,
            freqHz: Double,
            q: Double,
            gainDb: Double,
            out: DoubleArray,
        ): Boolean {
            if (abs(gainDb) < 0.02) {
                out[0] = 1.0; out[1] = 0.0; out[2] = 0.0; out[3] = 0.0; out[4] = 0.0
                return false
            }
            val sr = sampleRate.coerceIn(8000.0, 192000.0)
            val fc = freqHz.coerceIn(15.0, sr * 0.495)
            val safeQ = q.coerceIn(0.1, 18.0)
            val clampedGain = gainDb.coerceIn(-24.0, 24.0)

            if (fc < 0.03 * sr) {
                computeRbjPeakingCoeffs(sr, fc, safeQ, clampedGain, out)
                return true
            }

            val isCut = clampedGain < 0.0
            val gAbs = abs(clampedGain)
            val g = 10.0.pow(gAbs / 20.0)
            val g2 = g * g
            val aLin = sqrt(g)
            val aOverQ2 = (aLin / safeQ) * (aLin / safeQ)
            val invAQ2 = 1.0 / (aLin * safeQ * aLin * safeQ)

            val fNyq = 0.5 * sr
            val uNyq = fNyq / fc - fc / fNyq
            val h2Nyq = (uNyq * uNyq + aOverQ2) / (uNyq * uNyq + invAQ2)

            val sinHalfC = sin(PI * fc / sr)
            val phiC = sinHalfC * sinHalfC
            val inv1mp = 1.0 / max(1e-12, 1.0 - phiC)
            val cNyq = h2Nyq - 1.0
            val cC = (g2 - 1.0) / max(1e-12, phiC)

            val p20 = (cNyq - cC) * inv1mp
            val p2q1 = (h2Nyq - g2) * inv1mp
            val p2q2 = (h2Nyq - g2 * phiC) * inv1mp
            val p10 = cNyq - p20
            val p1q1 = h2Nyq - p2q1
            val p1q2 = h2Nyq - p2q2

            val phis = DoubleArray(14)
            val ys = DoubleArray(14)
            var ptCount = 0
            val maxF = fNyq * 0.995
            for (m in PEAKING_SKIRT_MULTS) {
                val ut = m / safeQ
                val s = sqrt(0.25 * ut * ut + 1.0)
                val fLo = fc * (-0.5 * ut + s)
                if (fLo > 5.0 && fLo < maxF) {
                    val sh = sin(PI * fLo / sr)
                    phis[ptCount] = sh * sh
                    val u = fLo / fc - fc / fLo
                    ys[ptCount] = (u * u + aOverQ2) / (u * u + invAQ2)
                    ptCount++
                }
                val fHi = fc * (0.5 * ut + s)
                if (fHi > 5.0 && fHi < maxF) {
                    val sh = sin(PI * fHi / sr)
                    phis[ptCount] = sh * sh
                    val u = fHi / fc - fc / fHi
                    ys[ptCount] = (u * u + aOverQ2) / (u * u + invAQ2)
                    ptCount++
                }
            }

            var q1Prev = 0.0
            var q2Prev = 0.0
            var hasBest = false
            var bestB0 = 1.0; var bestB1 = 0.0; var bestB2 = 0.0; var bestA1 = 0.0; var bestA2 = 0.0
            val fac = DoubleArray(6)

            for (iter in 0 until 4) {
                var a00 = 1e-14; var a01 = 0.0; var a11 = 1e-14
                var b0v = 0.0; var b1v = 0.0
                for (i in 0 until ptCount) {
                    val phi = phis[i]
                    val phi2 = phi * phi
                    val y = ys[i]
                    val dEst = max(1e-6, 1.0 + q1Prev * phi + q2Prev * phi2)
                    val w = 1.0 / (y * dEst)
                    val r0 = (p1q1 * phi + p2q1 * phi2 - y * phi) * w
                    val r1 = (p1q2 * phi + p2q2 * phi2 - y * phi2) * w
                    val bv = (y - 1.0 - p10 * phi - p20 * phi2) * w
                    a00 += r0 * r0
                    a01 += r0 * r1
                    a11 += r1 * r1
                    b0v += r0 * bv
                    b1v += r1 * bv
                }
                val det = a00 * a11 - a01 * a01
                if (abs(det) < 1e-24) break
                val q1 = (a11 * b0v - a01 * b1v) / det
                val q2 = (a00 * b1v - a01 * b0v) / det
                val p1 = p10 + p1q1 * q1 + p1q2 * q2
                val p2 = p20 + p2q1 * q1 + p2q2 * q2
                if (factorMinPhasePhiPoly(1.0, p1, p2, fac, 0) &&
                    factorMinPhasePhiPoly(1.0, q1, q2, fac, 3)
                ) {
                    val invA0 = 1.0 / fac[3]
                    val nb0 = fac[0] * invA0
                    val nb1 = fac[1] * invA0
                    val nb2 = fac[2] * invA0
                    val na1 = fac[4] * invA0
                    val na2 = fac[5] * invA0
                    if (nb0.isFinite() && abs(na2) < 0.999999 && abs(na1) < 1.0 + na2 - 1e-9) {
                        bestB0 = nb0; bestB1 = nb1; bestB2 = nb2; bestA1 = na1; bestA2 = na2
                        hasBest = true
                        q1Prev = q1
                        q2Prev = q2
                    }
                }
            }

            if (!hasBest) {
                computeRbjPeakingCoeffs(sr, fc, safeQ, clampedGain, out)
                return true
            }

            if (isCut) {
                val invB0 = 1.0 / bestB0
                out[0] = invB0
                out[1] = bestA1 * invB0
                out[2] = bestA2 * invB0
                out[3] = bestB1 * invB0
                out[4] = bestB2 * invB0
            } else {
                out[0] = bestB0
                out[1] = bestB1
                out[2] = bestB2
                out[3] = bestA1
                out[4] = bestA2
            }
            return true
        }

        /**
         * Studio-grade Sanathanan-Koerner Fejér-Riesz Nyquist-matched 2nd-order Q-factor
         * Low-Shelf / High-Shelf biquad. Eliminates bilinear high-shelf cramping (+1.4 dB at
         * 12–19 kHz on 44.1 kHz audio) while preserving exact RBJ Q-factor resonance and
         * exact reciprocal boost/cut cancellation.
         */
        private fun computeMatchedShelfCoeffs(
            sampleRate: Double,
            freqHz: Double,
            q: Double,
            gainDb: Double,
            isHigh: Boolean,
            out: DoubleArray,
        ): Boolean {
            if (abs(gainDb) < 0.02) {
                out[0] = 1.0; out[1] = 0.0; out[2] = 0.0; out[3] = 0.0; out[4] = 0.0
                return false
            }
            val sr = sampleRate.coerceIn(8000.0, 192000.0)
            val fc = freqHz.coerceIn(15.0, sr * 0.495)
            val safeQ = q.coerceIn(0.1, 18.0)
            val clampedGain = gainDb.coerceIn(-24.0, 24.0)

            if (fc < 0.03 * sr) {
                computeRbjShelfCoeffs(sr, fc, safeQ, clampedGain, isHigh, out)
                return true
            }

            val isCut = clampedGain < 0.0
            val gAbs = abs(clampedGain)
            val aLin = 10.0.pow(gAbs / 40.0)
            val sqrtAOverQ = sqrt(aLin) / safeQ
            val fNyq = 0.5 * sr

            fun analogH2(f: Double): Double {
                val x = f / fc
                val x2 = x * x
                return if (isHigh) {
                    val nr = aLin * (1.0 - aLin * x2)
                    val ni = aLin * sqrtAOverQ * x
                    val dr = aLin - x2
                    val di = sqrtAOverQ * x
                    (nr * nr + ni * ni) / max(1e-24, dr * dr + di * di)
                } else {
                    val nr = aLin * (aLin - x2)
                    val ni = aLin * sqrtAOverQ * x
                    val dr = 1.0 - aLin * x2
                    val di = sqrtAOverQ * x
                    (nr * nr + ni * ni) / max(1e-24, dr * dr + di * di)
                }
            }

            val a2 = aLin * aLin
            val p0 = if (isHigh) 1.0 else a2 * a2
            val h2Nyq = analogH2(fNyq)

            val phis = DoubleArray(28)
            val ys = DoubleArray(28)
            var ptCount = 0
            val maxF = fNyq * 0.995
            for (k in -10..10) {
                val f = fc * 2.0.pow(k * 0.20)
                if (f > 5.0 && f < maxF) {
                    val sh = sin(PI * f / sr)
                    phis[ptCount] = sh * sh
                    ys[ptCount] = analogH2(f)
                    ptCount++
                }
            }
            for (frac in SHELF_NYQ_FRACS) {
                val f = frac * fNyq
                if (f > 5.0 && f < maxF && ptCount < 28) {
                    val sh = sin(PI * f / sr)
                    phis[ptCount] = sh * sh
                    ys[ptCount] = analogH2(f)
                    ptCount++
                }
            }

            var q1Prev = 0.0
            var q2Prev = 0.0
            var hasBest = false
            var bestB0 = 1.0; var bestB1 = 0.0; var bestB2 = 0.0; var bestA1 = 0.0; var bestA2 = 0.0
            val fac = DoubleArray(6)
            val aug = Array(3) { DoubleArray(4) }

            for (iter in 0 until 4) {
                for (r in 0 until 3) {
                    aug[r][0] = 0.0; aug[r][1] = 0.0; aug[r][2] = 0.0; aug[r][3] = 0.0
                }
                for (i in 0 until ptCount) {
                    val phi = phis[i]
                    val phi2 = phi * phi
                    val y = ys[i]
                    val dEst = max(1e-6, 1.0 + q1Prev * phi + q2Prev * phi2)
                    val w = 1.0 / (y * dEst)
                    val r0 = (phi - phi2) * w
                    val r1 = (h2Nyq * phi2 - y * phi) * w
                    val r2 = (h2Nyq * phi2 - y * phi2) * w
                    val bv = (y - p0 * (1.0 - phi2) - h2Nyq * phi2) * w
                    aug[0][0] += r0 * r0; aug[0][1] += r0 * r1; aug[0][2] += r0 * r2; aug[0][3] += r0 * bv
                    aug[1][0] += r1 * r0; aug[1][1] += r1 * r1; aug[1][2] += r1 * r2; aug[1][3] += r1 * bv
                    aug[2][0] += r2 * r0; aug[2][1] += r2 * r1; aug[2][2] += r2 * r2; aug[2][3] += r2 * bv
                }
                aug[0][0] += 1e-14; aug[1][1] += 1e-14; aug[2][2] += 1e-14

                var singular = false
                for (col in 0 until 3) {
                    var piv = col
                    var maxAbs = abs(aug[col][col])
                    for (r in col + 1 until 3) {
                        val v = abs(aug[r][col])
                        if (v > maxAbs) { maxAbs = v; piv = r }
                    }
                    if (piv != col) {
                        val tmp = aug[col]; aug[col] = aug[piv]; aug[piv] = tmp
                    }
                    val diag = aug[col][col]
                    if (abs(diag) < 1e-18) { singular = true; break }
                    val invD = 1.0 / diag
                    for (k in col..3) aug[col][k] *= invD
                    for (r in 0 until 3) {
                        if (r == col) continue
                        val f = aug[r][col]
                        for (k in col..3) aug[r][k] -= f * aug[col][k]
                    }
                }
                if (singular) break
                val p1 = aug[0][3]
                val q1 = aug[1][3]
                val q2 = aug[2][3]
                val p2 = h2Nyq * (1.0 + q1 + q2) - p0 - p1
                if (factorMinPhasePhiPoly(p0, p1, p2, fac, 0) &&
                    factorMinPhasePhiPoly(1.0, q1, q2, fac, 3)
                ) {
                    val invA0 = 1.0 / fac[3]
                    val nb0 = fac[0] * invA0
                    val nb1 = fac[1] * invA0
                    val nb2 = fac[2] * invA0
                    val na1 = fac[4] * invA0
                    val na2 = fac[5] * invA0
                    if (nb0.isFinite() && abs(na2) < 0.999999 && abs(na1) < 1.0 + na2 - 1e-9) {
                        bestB0 = nb0; bestB1 = nb1; bestB2 = nb2; bestA1 = na1; bestA2 = na2
                        hasBest = true
                        q1Prev = q1
                        q2Prev = q2
                    }
                }
            }

            if (!hasBest) {
                computeRbjShelfCoeffs(sr, fc, safeQ, clampedGain, isHigh, out)
                return true
            }

            if (isCut) {
                val invB0 = 1.0 / bestB0
                out[0] = invB0
                out[1] = bestA1 * invB0
                out[2] = bestA2 * invB0
                out[3] = bestB1 * invB0
                out[4] = bestB2 * invB0
            } else {
                out[0] = bestB0
                out[1] = bestB1
                out[2] = bestB2
                out[3] = bestA1
                out[4] = bestA2
            }
            return true
        }

        private fun coeffsMagDb(c: DoubleArray, sr: Double, freqHz: Double): Double {
            val f = freqHz.coerceIn(10.0, sr * 0.495)
            val w = TWO_PI * f / sr
            val cw = cos(w)
            val sw = sin(w)
            val c2w = cw * cw - sw * sw
            val s2w = 2.0 * sw * cw
            val nr = c[0] + c[1] * cw + c[2] * c2w
            val ni = -(c[1] * sw + c[2] * s2w)
            val dr = 1.0 + c[3] * cw + c[4] * c2w
            val di = -(c[3] * sw + c[4] * s2w)
            val magSq = ((nr * nr + ni * ni) / max(1e-18, dr * dr + di * di)).coerceIn(1e-12, 1e12)
            return 10.0 * log10(magSq)
        }

        /**
         * Broadcast-grade ITU-R BS.1770-4 48-tap (4x12) polyphase FIR 4x True-Peak estimator
         * reading from a 12-sample circular history buffer where [writeIdx] holds the newest sample.
         * Achieves < 0.05 dB inter-sample peak accuracy even on worst-case `fs/4` signals.
         */
        private fun ituTruePeak12(ring: FloatArray, writeIdx: Int): Float {
            var acc0 = 0f; var acc1 = 0f; var acc2 = 0f; var acc3 = 0f
            var idx = writeIdx
            var k = 0
            while (k < 12) {
                val x = ring[idx]
                acc0 += ITU_TP_P0[k] * x
                acc1 += ITU_TP_P1[k] * x
                acc2 += ITU_TP_P2[k] * x
                acc3 += ITU_TP_P3[k] * x
                idx = if (idx == 0) 11 else idx - 1
                k++
            }
            var peak = max(abs(acc0), abs(acc1))
            val p23 = max(abs(acc2), abs(acc3))
            if (p23 > peak) peak = p23
            return peak
        }
    }

    /**
     * 64-bit double-precision stereo transposed Direct Form II biquad filter with
     * smooth per-sample linear coefficient ramping (click-free / zipper-free slider drags).
     */
    private class StereoBiquad {
        var b0 = 1.0
        var b1 = 0.0
        var b2 = 0.0
        var a1 = 0.0
        var a2 = 0.0

        private var tb0 = 1.0
        private var tb1 = 0.0
        private var tb2 = 0.0
        private var ta1 = 0.0
        private var ta2 = 0.0

        private var db0 = 0.0
        private var db1 = 0.0
        private var db2 = 0.0
        private var da1 = 0.0
        private var da2 = 0.0
        private var rampRemaining = 0

        var active = false
        private var targetActive = false
        private var hasProcessedSamples = false
        /** 0 = stereo (L+R), 1 = left only, 2 = right only */
        var channelMode = 0

        private var z1L = 0.0
        private var z2L = 0.0
        private var z1R = 0.0
        private var z2R = 0.0

        private val tmpCoeffs = DoubleArray(5)

        fun resetState() {
            z1L = 0.0; z2L = 0.0; z1R = 0.0; z2R = 0.0
            b0 = tb0; b1 = tb1; b2 = tb2; a1 = ta1; a2 = ta2
            rampRemaining = 0
            active = targetActive
            hasProcessedSamples = false
        }

        private fun applyTarget(
            nb0: Double,
            nb1: Double,
            nb2: Double,
            na1: Double,
            na2: Double,
            nextActive: Boolean,
            channel: Int,
            rampSamples: Int,
        ) {
            // Schur-Cohn stability guard for second-order IIR denominator
            if (!nb0.isFinite() || !nb1.isFinite() || !nb2.isFinite() ||
                !na1.isFinite() || !na2.isFinite() ||
                abs(na2) >= 0.999999 || abs(na1) >= 1.0 + na2 - 1e-9
            ) {
                setPassthrough(rampSamples)
                return
            }

            if (channel != channelMode && nextActive && active) {
                z1L = 0.0; z2L = 0.0; z1R = 0.0; z2R = 0.0
            }
            channelMode = channel
            targetActive = nextActive
            tb0 = nb0; tb1 = nb1; tb2 = nb2; ta1 = na1; ta2 = na2

            val unchanged = abs(tb0 - b0) < 1e-12 &&
                abs(tb1 - b1) < 1e-12 &&
                abs(tb2 - b2) < 1e-12 &&
                abs(ta1 - a1) < 1e-12 &&
                abs(ta2 - a2) < 1e-12

            if (unchanged) {
                rampRemaining = 0
                active = nextActive
                return
            }

            if (!hasProcessedSamples || rampSamples <= 1) {
                b0 = tb0; b1 = tb1; b2 = tb2; a1 = ta1; a2 = ta2
                rampRemaining = 0
                active = nextActive
            } else {
                val invN = 1.0 / rampSamples.toDouble()
                db0 = (tb0 - b0) * invN
                db1 = (tb1 - b1) * invN
                db2 = (tb2 - b2) * invN
                da1 = (ta1 - a1) * invN
                da2 = (ta2 - a2) * invN
                rampRemaining = rampSamples
                active = true
            }
        }

        fun setPassthrough(rampSamples: Int = 0) {
            applyTarget(1.0, 0.0, 0.0, 0.0, 0.0, false, channelMode, rampSamples)
        }

        fun setPeaking(
            sampleRate: Double,
            freqHz: Double,
            q: Double,
            gainDb: Double,
            channel: Int = 0,
            rampSamples: Int = 0,
        ) {
            if (!computeOrfanidisPeakingCoeffs(sampleRate, freqHz, q, gainDb, tmpCoeffs)) {
                setPassthrough(rampSamples)
                return
            }
            applyTarget(
                tmpCoeffs[0], tmpCoeffs[1], tmpCoeffs[2], tmpCoeffs[3], tmpCoeffs[4],
                true, channel, rampSamples,
            )
        }

        fun setLowShelf(
            sampleRate: Double,
            freqHz: Double,
            gainDb: Double,
            q: Double = 0.7071,
            channel: Int = 0,
            rampSamples: Int = 0,
        ) {
            if (!computeMatchedShelfCoeffs(sampleRate, freqHz, q, gainDb, isHigh = false, out = tmpCoeffs)) {
                setPassthrough(rampSamples)
                return
            }
            applyTarget(
                tmpCoeffs[0], tmpCoeffs[1], tmpCoeffs[2], tmpCoeffs[3], tmpCoeffs[4],
                true, channel, rampSamples,
            )
        }

        fun setHighShelf(
            sampleRate: Double,
            freqHz: Double,
            gainDb: Double,
            q: Double = 0.7071,
            channel: Int = 0,
            rampSamples: Int = 0,
        ) {
            if (!computeMatchedShelfCoeffs(sampleRate, freqHz, q, gainDb, isHigh = true, out = tmpCoeffs)) {
                setPassthrough(rampSamples)
                return
            }
            applyTarget(
                tmpCoeffs[0], tmpCoeffs[1], tmpCoeffs[2], tmpCoeffs[3], tmpCoeffs[4],
                true, channel, rampSamples,
            )
        }

        fun setParametric(sampleRate: Double, spec: ParametricBandSpec, rampSamples: Int = 0) {
            if (!spec.enabled) {
                setPassthrough(rampSamples)
                return
            }
            val ch = when (spec.channel) {
                "left", "l" -> 1
                "right", "r" -> 2
                else -> 0
            }
            when (spec.type) {
                "low_shelf", "lsc", "ls" -> setLowShelf(
                    sampleRate, spec.freqHz.toDouble(), spec.gainDb.toDouble(), spec.q.toDouble(), ch, rampSamples
                )
                "high_shelf", "hsc", "hs" -> setHighShelf(
                    sampleRate, spec.freqHz.toDouble(), spec.gainDb.toDouble(), spec.q.toDouble(), ch, rampSamples
                )
                "low_pass", "lp", "lpq" -> setSweepFilter(
                    sampleRate, "lowpass", spec.freqHz.toDouble(), spec.q.toDouble(), ch, rampSamples
                )
                "high_pass", "hp", "hpq" -> setSweepFilter(
                    sampleRate, "highpass", spec.freqHz.toDouble(), spec.q.toDouble(), ch, rampSamples
                )
                "band_pass", "bp" -> setSweepFilter(
                    sampleRate, "bandpass", spec.freqHz.toDouble(), spec.q.toDouble(), ch, rampSamples
                )
                else -> setPeaking(
                    sampleRate, spec.freqHz.toDouble(), spec.q.toDouble(), spec.gainDb.toDouble(), ch, rampSamples
                )
            }
        }

        fun setSweepFilter(
            sampleRate: Double,
            type: String,
            cutoffHz: Double,
            q: Double,
            channel: Int = 0,
            rampSamples: Int = 0,
        ) {
            if (type == "off") {
                setPassthrough(rampSamples)
                return
            }
            val sr = sampleRate.coerceIn(8000.0, 192000.0)
            val fc = cutoffHz.coerceIn(15.0, sr * 0.49)
            val safeQ = q.coerceIn(0.1, 18.0)
            val w0 = TWO_PI * fc / sr

            // Vicanek (2016) Nyquist-matched LP / HP / BP above 3% sample rate eliminates bilinear cramping
            if (fc >= 0.03 * sr && (type == "lowpass" || type == "highpass" || type == "bandpass")) {
                val inv2Q = 0.5 / safeQ
                val expNeg = exp(-inv2Q * w0)
                val na1 = if (inv2Q <= 1.0) {
                    -2.0 * expNeg * cos(sqrt(1.0 - inv2Q * inv2Q) * w0)
                } else {
                    -2.0 * expNeg * cosh(sqrt(inv2Q * inv2Q - 1.0) * w0)
                }
                val na2 = exp(-2.0 * inv2Q * w0)
                val capA0 = (1.0 + na1 + na2) * (1.0 + na1 + na2)
                val capA1 = (1.0 - na1 + na2) * (1.0 - na1 + na2)
                val capA2 = -4.0 * na2
                val sh = sin(0.5 * w0)
                val phi1 = sh * sh
                val phi0 = 1.0 - phi1
                val dW0 = capA0 * phi0 + capA1 * phi1 + 4.0 * capA2 * phi0 * phi1
                val r = PI / w0
                val r2 = r * r
                val rOverQ = r / safeQ
                val denNyq = (1.0 - r2) * (1.0 - r2) + rOverQ * rOverQ

                val nb0: Double
                val nb1: Double
                val nb2: Double
                when (type) {
                    "lowpass" -> {
                        val b0Sq = capA0
                        val b1Sq = capA1 / max(1e-18, denNyq)
                        val b2Coef = (safeQ * safeQ * dW0 - b0Sq * phi0 - b1Sq * phi1) / max(4.0 * phi0 * phi1, 1e-18)
                        val sB0 = sqrt(max(0.0, b0Sq))
                        val sB1 = sqrt(max(0.0, b1Sq))
                        val w = 0.5 * (sB0 + sB1)
                        val sDisc = sqrt(max(0.0, w * w + b2Coef))
                        nb0 = 0.5 * (w + sDisc)
                        nb1 = 0.5 * (sB0 - sB1)
                        nb2 = 0.5 * (w - sDisc)
                    }
                    "highpass" -> {
                        val k = safeQ * sqrt(max(0.0, dW0)) / max(4.0 * phi1, 1e-12)
                        nb0 = k
                        nb1 = -2.0 * k
                        nb2 = k
                    }
                    else -> { // bandpass
                        val b1Sq = capA1 * (rOverQ * rOverQ) / max(1e-18, denNyq)
                        val b2Coef = (dW0 - b1Sq * phi1) / max(4.0 * phi0 * phi1, 1e-18)
                        val w = 0.5 * sqrt(max(0.0, b1Sq))
                        val sDisc = sqrt(max(0.0, w * w + b2Coef))
                        nb0 = 0.5 * (w + sDisc)
                        nb1 = -w
                        nb2 = 0.5 * (w - sDisc)
                    }
                }
                applyTarget(nb0, nb1, nb2, na1, na2, true, channel, rampSamples)
                return
            }

            val cosW0 = cos(w0)
            val sinW0 = sin(w0)
            val alpha = sinW0 / (2.0 * safeQ)
            val invA0 = 1.0 / (1.0 + alpha)

            val nb0: Double
            val nb1: Double
            val nb2: Double
            when (type) {
                "lowpass" -> {
                    nb0 = ((1.0 - cosW0) * 0.5) * invA0
                    nb1 = (1.0 - cosW0) * invA0
                    nb2 = nb0
                }
                "highpass" -> {
                    nb0 = ((1.0 + cosW0) * 0.5) * invA0
                    nb1 = -(1.0 + cosW0) * invA0
                    nb2 = nb0
                }
                "bandpass" -> {
                    nb0 = alpha * invA0
                    nb1 = 0.0
                    nb2 = -alpha * invA0
                }
                "notch" -> {
                    nb0 = invA0
                    nb1 = (-2.0 * cosW0) * invA0
                    nb2 = nb0
                }
                else -> {
                    setPassthrough(rampSamples)
                    return
                }
            }
            applyTarget(
                nb0, nb1, nb2, (-2.0 * cosW0) * invA0, (1.0 - alpha) * invA0,
                true, channel, rampSamples,
            )
        }

        fun advanceRampIfNeeded() {
            if (rampRemaining > 0) {
                b0 += db0; b1 += db1; b2 += db2; a1 += da1; a2 += da2
                if (--rampRemaining == 0) {
                    b0 = tb0; b1 = tb1; b2 = tb2; a1 = ta1; a2 = ta2
                    active = targetActive
                    if (!active) {
                        z1L = 0.0; z2L = 0.0; z1R = 0.0; z2R = 0.0
                    }
                }
            }
        }

        fun processL(x: Double): Double {
            hasProcessedSamples = true
            val y = b0 * x + z1L
            z1L = safeDouble(b1 * x - a1 * y + z2L)
            z2L = safeDouble(b2 * x - a2 * y)
            return y
        }

        fun processR(x: Double): Double {
            hasProcessedSamples = true
            val y = b0 * x + z1R
            z1R = safeDouble(b1 * x - a1 * y + z2R)
            z2R = safeDouble(b2 * x - a2 * y)
            return y
        }

        fun processL(x: Float): Float = processL(x.toDouble()).toFloat()
        fun processR(x: Float): Float = processR(x.toDouble()).toFloat()

        /**
         * High-throughput band-outer 64-bit TDF-II block processor.
         * Keeps coefficients and delay states in local CPU registers for the entire block
         * with zero per-sample virtual calls, zero branch overhead in steady state, and
         * once-per-block denormal flushing (6x–10x faster on low-end ARM LITTLE cores).
         */
        fun processBlock64(bufL: DoubleArray, bufR: DoubleArray, frameCount: Int) {
            if (!active || frameCount <= 0) return
            hasProcessedSamples = true
            var i = 0
            val ch = channelMode
            var lz1L = z1L
            var lz2L = z2L
            var lz1R = z1R
            var lz2R = z2R

            // 1. Smooth coefficient ramp prefix (only runs for ~8 ms after a slider change)
            if (rampRemaining > 0) {
                var lb0 = b0; var lb1 = b1; var lb2 = b2; var la1 = a1; var la2 = a2
                val ldb0 = db0; val ldb1 = db1; val ldb2 = db2; val lda1 = da1; val lda2 = da2
                var rem = rampRemaining
                while (i < frameCount && rem > 0) {
                    lb0 += ldb0; lb1 += ldb1; lb2 += ldb2; la1 += lda1; la2 += lda2
                    if (--rem == 0) {
                        lb0 = tb0; lb1 = tb1; lb2 = tb2; la1 = ta1; la2 = ta2
                    }
                    if (ch != 2) {
                        val x = bufL[i]
                        val y = lb0 * x + lz1L
                        lz1L = lb1 * x - la1 * y + lz2L
                        lz2L = lb2 * x - la2 * y
                        bufL[i] = y
                    }
                    if (ch != 1) {
                        val x = bufR[i]
                        val y = lb0 * x + lz1R
                        lz1R = lb1 * x - la1 * y + lz2R
                        lz2R = lb2 * x - la2 * y
                        bufR[i] = y
                    }
                    i++
                }
                b0 = lb0; b1 = lb1; b2 = lb2; a1 = la1; a2 = la2
                rampRemaining = rem
                if (rem == 0 && !targetActive) {
                    active = false
                    z1L = 0.0; z2L = 0.0; z1R = 0.0; z2R = 0.0
                    return
                }
            }

            // 2. Register-hot steady-state loop (99.9% of all audio blocks)
            if (i < frameCount) {
                val lb0 = b0; val lb1 = b1; val lb2 = b2; val la1 = a1; val la2 = a2
                when (ch) {
                    0 -> {
                        while (i < frameCount) {
                            val xL = bufL[i]
                            val yL = lb0 * xL + lz1L
                            lz1L = lb1 * xL - la1 * yL + lz2L
                            lz2L = lb2 * xL - la2 * yL
                            bufL[i] = yL

                            val xR = bufR[i]
                            val yR = lb0 * xR + lz1R
                            lz1R = lb1 * xR - la1 * yR + lz2R
                            lz2R = lb2 * xR - la2 * yR
                            bufR[i] = yR
                            i++
                        }
                    }
                    1 -> {
                        while (i < frameCount) {
                            val xL = bufL[i]
                            val yL = lb0 * xL + lz1L
                            lz1L = lb1 * xL - la1 * yL + lz2L
                            lz2L = lb2 * xL - la2 * yL
                            bufL[i] = yL
                            i++
                        }
                    }
                    else -> {
                        while (i < frameCount) {
                            val xR = bufR[i]
                            val yR = lb0 * xR + lz1R
                            lz1R = lb1 * xR - la1 * yR + lz2R
                            lz2R = lb2 * xR - la2 * yR
                            bufR[i] = yR
                            i++
                        }
                    }
                }
            }

            z1L = safeDouble(lz1L)
            z2L = safeDouble(lz2L)
            z1R = safeDouble(lz1R)
            z2R = safeDouble(lz2R)
        }
    }

    /** Lightweight fixed-coefficient Direct-Form-II-Transposed stereo biquad for constant-0dB-peak pinna bands. */
    private class FixedStereoBiquad {
        private var b0 = 0f
        private var b2 = 0f
        private var a1 = 0f
        private var a2 = 0f
        private var z1L = 0f
        private var z2L = 0f
        private var z1R = 0f
        private var z2R = 0f

        fun configureBpf0dB(sr: Double, freqHz: Double, q: Double) {
            val safeF = freqHz.coerceIn(60.0, sr * 0.44)
            val w0 = TWO_PI * safeF / sr
            val alpha = sin(w0) / (2.0 * q.coerceAtLeast(0.25))
            val invA0 = 1.0 / (1.0 + alpha)
            b0 = (alpha * invA0).toFloat()
            b2 = (-alpha * invA0).toFloat()
            a1 = (-2.0 * cos(w0) * invA0).toFloat()
            a2 = ((1.0 - alpha) * invA0).toFloat()
        }

        fun reset() {
            z1L = 0f
            z2L = 0f
            z1R = 0f
            z2R = 0f
        }

        fun processL(x: Float): Float {
            val y = b0 * x + z1L
            z1L = safeSample(-a1 * y + z2L)
            z2L = safeSample(b2 * x - a2 * y)
            return y
        }

        fun processR(x: Float): Float {
            val y = b0 * x + z1R
            z1R = safeSample(-a1 * y + z2R)
            z2R = safeSample(b2 * x - a2 * y)
            return y
        }
    }

    /** First-order Schroeder allpass diffuser for reverb input density. */
    private class AllpassLine(length: Int) {
        private var buf = FloatArray(max(8, length))
        private var idx = 0

        fun resize(length: Int) {
            val safe = max(8, length)
            if (buf.size != safe) {
                buf = FloatArray(safe)
                idx = 0
            }
        }

        fun clear() {
            buf.fill(0f)
            idx = 0
        }

        fun process(input: Float, gain: Float): Float {
            val delayed = buf[idx]
            val v = safeSample(input + delayed * gain)
            buf[idx] = v
            if (++idx >= buf.size) idx = 0
            return delayed - v * gain
        }
    }

    var sampleRate: Int = initialSampleRate.coerceIn(8000, 192000)
        private set

    @Volatile
    var lastGainReductionDb: Float = 0f
        private set

    @Volatile
    var lastLimiterGainReductionDb: Float = 0f
        private set

    @Volatile
    private var pendingParams: SkiftDspParams = SkiftDspParams()
    private var params: SkiftDspParams = SkiftDspParams()
    @Volatile
    private var coeffsDirty = true
    @Volatile
    private var pendingClearState = false
    @Volatile
    private var pendingClearTail = false
    @Volatile
    private var audioSettledNeutral = true
    private var hasProcessedAudio = false

    // Per-sample smoothers eliminating clicks/zipper noise when toggling or switching any sound effect
    private var wobbleWetSmoothed = 0f
    private var svcMakeupSmoothed = 1f
    private var svcWidthSmoothed = 1f
    private var svcExpanderSmoothed = 0f
    private var svcCenterSmoothed = 1f
    private var svcCrossfeedSmoothed = 0f
    private var svcRoomWetSmoothed = 0f
    private var svcRoomFade = 1f
    private var pendingSvcRoomScale = -1.0
    private var autoEqPreampSmoothed = 1.0
    private var overdriveSmoothed = 0f
    private var bitcrusherSmoothed = 0f
    private var chorusMixSmoothed = 0f
    private var stutterDepthSmoothed = 0f
    private var autoPanDepthSmoothed = 0f
    private var swapMixSmoothed = 0f
    private var monoMixSmoothed = 0f
    private var activeMonoMode = "sum"
    private var stereoWidthSmoothed = 1f
    private var stereoExpanderSmoothed = 0f
    private var centerFocusSmoothed = 1f
    private var crossfeedSmoothed = 0f
    private var stereoPanSmoothed = 0f
    private var delayMixSmoothed = 0f
    private var delaySamplesSmoothed = -1f
    private var reverbWetSmoothed = 0f
    private var reverbPreDelaySmoothed = -1f
    private var reverbSpaceFade = 1f
    private var pendingReverbSpace: String? = null
    private var compMixSmoothed = 0f
    private var compMakeupSmoothed = 1f
    private var dedLimWetSmoothed = 0f
    private var maxWetSmoothed = 0f

    // Reusable 64-bit block scratch buffers for band-outer EQ processing (zero per-block allocation)
    private var workL64 = DoubleArray(4096)
    private var workR64 = DoubleArray(4096)

    // --- Stage 1: Tape Wobble & Vinyl Crackle ---
    private var wobbleBufL = FloatArray(1024)
    private var wobbleBufR = FloatArray(1024)
    private var wobbleWrite = 0
    private var wobblePhaseSlow = 0.0
    private var wobblePhaseFast = 0.0
    private var rngState = 0x13579BDF
    private var vinylPink = 0f
    private var vinylPopEnvL = 0f
    private var vinylPopEnvR = 0f

    // --- Stage 1B: Pre-EQ Audio Services (Dolby OptiView + Spatial Audio Engines) ---
    // Shapes the acoustic stage BEFORE the equaliser, independent of streaming fidelity.
    private val svcFilters = Array(6) { StereoBiquad() }
    private val activeSvcSlots = IntArray(6)
    private var activeSvcCount = 0
    private var svcWidth = 1f
    private var svcExpander = 0f
    private var svcCenterLinear = 1f
    private var svcMonoBassHz = 0f
    private var svcCrossfeed = 0f
    private var svcCrossfeedMs = 0.24f
    private var svcRoomWet = 0f
    private var svcRoomDecay = 0.45f
    private var svcRoomDampHz = 7000f
    private var svcHeightLift = 0f
    private var svcMakeupLinear = 1f
    private var svcMonoLp1 = 0f
    private var svcMonoLp2 = 0f
    private var svcMidHpLp = 0f
    private val svcApSide1 = AllpassLine(43)
    private val svcApSide2 = AllpassLine(89)
    private var svcCfBufL = FloatArray(64)
    private var svcCfBufR = FloatArray(64)
    private var svcCfWrite = 0
    private var svcCfLpL = 0f
    private var svcCfLpR = 0f
    private var svcRoomBufL = FloatArray(4096)
    private var svcRoomBufR = FloatArray(4096)
    private var svcRoomWrite = 0
    private val svcFdnBufs = Array(4) { FloatArray(2048) }
    private val svcFdnLen = IntArray(4) { 1024 }
    private val svcFdnIdx = IntArray(4)
    private val svcFdnLp = FloatArray(4)
    private var svcFdnDampCoeff = 0.45f
    private var svcRoomScale = 1.0
    private var lastSvcId = "off"
    private var lastSvcOptiView = false

    /**
     * When true (on Android devices where native C++ `libskift_spatial_dsp.so`
     * handles Stage 1B), Kotlin skips its duplicate Stage 1B path. Stays false
     * in headless JVM unit tests where `.so` libraries are not loaded.
     */
    @Volatile
    var skipKotlinAudioServiceStage: Boolean = false

    // --- Stage 2-5: Preamp, Persistent 64-bit AutoEQ & 32-Band EQ Banks, Tone Shaper, Sweep Filter ---
    private var preampTargetLinear = 1.0
    private var preampSmoothed = 1.0
    private var autoEqPreampLinear = 1.0
    private val autoEqFilters = Array(16) { StereoBiquad() }
    private val bassShelf = StereoBiquad()
    private val trebleShelf = StereoBiquad()
    private val subSonicGuard = StereoBiquad()
    private val eqBankFilters = Array(32) { StereoBiquad() }
    private val sweepFilter = StereoBiquad()

    // Active slot index lists (each filter keeps its OWN persistent 64-bit delay state!)
    private var activeAutoCount = 0
    private val activeAutoSlots = IntArray(16)
    private var activeEqCount = 0
    private val activeEqSlots = IntArray(32)

    // Pre-allocated solver scratch arrays for 2N-1 midpoint-weighted Välimäki-Liski Graphic EQ
    private val solverMatrix = Array(32) { DoubleArray(32) }
    private val solverAug = Array(32) { DoubleArray(33) }
    private val solverGains = DoubleArray(32)
    private val solverErr = DoubleArray(32)
    private val solverDelta = DoubleArray(32)
    private val solverCoeffs = Array(32) { DoubleArray(5) }
    private val solverCtrlFreqs = DoubleArray(64)
    private val solverCtrlTargets = DoubleArray(64)
    private val solverCtrlWeights = DoubleArray(64)
    private val solverDesignMat = Array(64) { DoubleArray(32) }
    private val solverCtrlErr = DoubleArray(64)

    // --- Stage 6: Bitcrusher & Stereo Chorus ---
    private var crushCounter = 0f
    private var crushHoldL = 0f
    private var crushHoldR = 0f
    private var chorusBufL = FloatArray(2048)
    private var chorusBufR = FloatArray(2048)
    private var chorusWrite = 0
    private var chorusPhase = 0.0

    // --- Stage 7: Stutter Gate & Auto-Pan ---
    private var stutterPhase = 0.0
    private var stutterEnvSmoothed = 1f
    private var autoPanPhase = 0.0

    // --- Stage 8: Spatial, StereoX Pro Expander, Bass-Safe Mono, Center Focus, BS2B Crossfeed & 8D ---
    private var orbitPhase = 0.0
    private var orbitSpeedSmoothed = 0.14
    private var orbitMusicMultSmoothed = 1.0
    private var orbitFastEnv = 0f
    private var orbitMidEnv = 0f
    private var orbitSlowRef = 0.18f
    private var orbitGrooveEnv = 0f
    private var orbitDepthSmoothed = 0.68f
    private var orbitWetSmoothed = 0f
    private var orbitBassLpL = 0f
    private var orbitBassLpR = 0f
    private var itdBufL = FloatArray(192)
    private var itdBufR = FloatArray(192)
    private var itdWrite = 0
    private var hsPrevInL = 0f
    private var hsPrevOutL = 0f
    private var hsPrevInR = 0f
    private var hsPrevOutR = 0f
    private val orbitFrontBpf = FixedStereoBiquad()
    private val orbitRearNotchBpf = FixedStereoBiquad()
    private val orbitRearWarmBpf = FixedStereoBiquad()
    private var rearLpL = 0f
    private var rearLpR = 0f
    private var orbitErBufL = FloatArray(2048)
    private var orbitErBufR = FloatArray(2048)
    private var orbitErWrite = 0
    private var orbitErLpL = 0f
    private var orbitErLpR = 0f
    // Bass-safe 2-stage lowpass split state (keeps sub-bass dead center while widening highs)
    private var monoBassLp1L = 0f
    private var monoBassLp2L = 0f
    private var monoBassLp1R = 0f
    private var monoBassLp2R = 0f
    // Side-channel micro-allpass decorrelators for psychoacoustic StereoX Pro depth
    private val apSide1 = AllpassLine(37)
    private val apSide2 = AllpassLine(79)
    // BS2B audiophile headphone crossfeed (presets: default 700 Hz/4.5 dB, cmoy 700 Hz/6 dB, jmeier 650 Hz/9.5 dB)
    private var cfBufL = FloatArray(256)
    private var cfBufR = FloatArray(256)
    private var cfWrite = 0
    private var cfLpL = 0f
    private var cfLpR = 0f
    // 64-bit double-precision BS2B crossfeed state for end-to-end 64-bit DSP path
    private var cfBufL64 = DoubleArray(256)
    private var cfBufR64 = DoubleArray(256)
    private var cfWrite64 = 0
    private var cfLpL64 = 0.0
    private var cfLpR64 = 0.0
    private var ispHeadroomSmoothed = 1.0

    internal data class Bs2bSpec(
        val cutoffHz: Double,
        val feedScale: Double,
        val dryAttenScale: Double,
        val delaySec: Double,
    )

    internal fun resolveBs2bSpec(preset: String): Bs2bSpec = when (preset.trim().lowercase()) {
        "cmoy" -> Bs2bSpec(cutoffHz = 700.0, feedScale = 0.50, dryAttenScale = 0.34, delaySec = 0.00026)
        "jmeier" -> Bs2bSpec(cutoffHz = 650.0, feedScale = 0.34, dryAttenScale = 0.25, delaySec = 0.00028)
        else -> Bs2bSpec(cutoffHz = 700.0, feedScale = 0.60, dryAttenScale = 0.38, delaySec = 0.00026)
    }

    // --- Stage 9: Stereo / Ping-Pong Delay ---
    private var delayBufL = FloatArray(52000)
    private var delayBufR = FloatArray(52000)
    private var delayWrite = 0
    private var delayLpL = 0f
    private var delayLpR = 0f

    // --- Stage 10: Studio Convolution-Style Reverb (Pre-Delay + ER + 8-line Hadamard FDN) ---
    private var preDelayBufL = FloatArray(12000)
    private var preDelayBufR = FloatArray(12000)
    private var preDelayWrite = 0
    private var erBufL = FloatArray(16000)
    private var erBufR = FloatArray(16000)
    private var erWrite = 0
    private val apL1 = AllpassLine(241)
    private val apL2 = AllpassLine(577)
    private val apR1 = AllpassLine(263)
    private val apR2 = AllpassLine(613)
    private val fdnBufs = Array(8) { FloatArray(4096) }
    private val fdnLengths = IntArray(8) { 2048 }
    private val fdnIndices = IntArray(8)
    private val fdnGains = FloatArray(8) { 0.85f }
    private val fdnLpState = FloatArray(8)
    private val fdnTap = FloatArray(8)
    private val fdnMixed = FloatArray(8)
    private var fdnDampCoeff = 0.5f
    private var reverbAllpassGain = 0.58f
    private var activeReverbSpace = "hall"
    private var lastReverbSpaceForLen = ""
    private var lastReverbDecayForGain = -1f
    private var lastReverbDampForCoeff = -1f

    // --- Stage 11: Dynamics Compressor & Broadcast ITU-R BS.1770-4 C1 S-Curve Look-Ahead Limiter ---
    private var compEnv = 0f
    private var dedicatedLimGain = 1f
    private var dedicatedLimSlowGain = 1f
    private var dedLimHoldCounter = 0
    private var dedLimLookaheadLen = 144
    private var dedLimAudioDelayLen = 149
    private var dedLimDelayL = FloatArray(149)
    private var dedLimDelayR = FloatArray(149)
    private var dedLimDelayWrite = 0
    private var dedLimPeakIdx = IntArray(148)
    private var dedLimPeakVal = FloatArray(148)
    private var dedLimPeakHead = 0
    private var dedLimPeakTail = 0
    private var dedLimSampleCounter = 0
    // 12-sample circular history per channel for ITU-R BS.1770-4 48-tap 4x polyphase True-Peak FIR
    private val dedTpRingL = FloatArray(12)
    private val dedTpRingR = FloatArray(12)
    private var dedTpWrite = 0
    // C1-continuous 2-stage cascaded boxcar S-curve look-ahead gain envelope (0.000 dB overshoot)
    private var dedLimBox1 = FloatArray(72) { 1f }
    private var dedLimBox2 = FloatArray(72) { 1f }
    private var dedLimBox1Sum = 72.0
    private var dedLimBox2Sum = 72.0
    private var dedLimBox1Idx = 0
    private var dedLimBox2Idx = 0
    private var dedLimOutL = 0f
    private var dedLimOutR = 0f
    // Phase-coherent LR2 160 Hz 2-Band Split Bass-Safe Dynamic Guard (eliminates bass crackle & vocal ducking)
    private var bassGuardLp1L = 0f
    private var bassGuardLp2L = 0f
    private var bassGuardHp1L = 0f
    private var bassGuardHp2L = 0f
    private var bassGuardLp1R = 0f
    private var bassGuardLp2R = 0f
    private var bassGuardHp1R = 0f
    private var bassGuardHp2R = 0f
    private var bassGuardEnv = 1f
    private var bassGuardHoldCounter = 0
    private var bassGuardDelLoL = FloatArray(144)
    private var bassGuardDelLoR = FloatArray(144)
    private var bassGuardDelHiL = FloatArray(144)
    private var bassGuardDelHiR = FloatArray(144)
    private var bassGuardDelWrite = 0
    private var bassGuardPeakIdx = IntArray(148)
    private var bassGuardPeakVal = FloatArray(148)
    private var bassGuardPeakHead = 0
    private var bassGuardPeakTail = 0
    private var bassGuardBox1 = FloatArray(72) { 1f }
    private var bassGuardBox2 = FloatArray(72) { 1f }
    private var bassGuardBox1Sum = 72.0
    private var bassGuardBox2Sum = 72.0
    private var bassGuardBox1Idx = 0
    private var bassGuardBox2Idx = 0

    // --- Stage 12: Transparent 5-Stage Look-Ahead True-Peak Mastering Maximizer (101%..200%) ---
    private val maxSubGuard = StereoBiquad()
    private val maxPresence = StereoBiquad()
    private var maxLookaheadLen = 240
    private var maxDelayL = FloatArray(240)
    private var maxDelayR = FloatArray(240)
    private var maxDelayWrite = 0
    private var maxPeakIdx = IntArray(244)
    private var maxPeakVal = FloatArray(244)
    private var maxPeakHead = 0
    private var maxPeakTail = 0
    private var maxSampleCounter = 0
    private var maxPrevInL = 0f
    private var maxPrevInR = 0f
    private var maxPrev2InL = 0f
    private var maxPrev2InR = 0f
    private var maxBoostSmoothed = 1f
    private var maxLowLpL = 0f
    private var maxLowLpR = 0f
    private var maxLowGain = 1f
    private var maxHighGain = 1f
    private var maxLimGain = 1f

    init {
        configure(this.sampleRate)
    }

    fun configure(newSampleRate: Int) {
        val sr = newSampleRate.coerceIn(8000, 192000)
        sampleRate = sr

        // Resize circular buffers cleanly for the active sample rate
        val wobbleSize = max(512, (sr * 0.025).roundToInt())
        wobbleBufL = FloatArray(wobbleSize)
        wobbleBufR = FloatArray(wobbleSize)
        wobbleWrite = 0

        val chorusSize = max(1024, (sr * 0.045).roundToInt())
        chorusBufL = FloatArray(chorusSize)
        chorusBufR = FloatArray(chorusSize)
        chorusWrite = 0

        val itdSize = max(64, (sr * 0.004).roundToInt())
        itdBufL = FloatArray(itdSize)
        itdBufR = FloatArray(itdSize)
        itdWrite = 0

        val orbitErSize = max(512, (sr * 0.042).roundToInt())
        orbitErBufL = FloatArray(orbitErSize)
        orbitErBufR = FloatArray(orbitErSize)
        orbitErWrite = 0
        orbitFrontBpf.configureBpf0dB(sr.toDouble(), 3800.0, 1.10)
        orbitRearNotchBpf.configureBpf0dB(sr.toDouble(), 7400.0, 2.20)
        orbitRearWarmBpf.configureBpf0dB(sr.toDouble(), 1200.0, 1.20)

        val maxDelaySamples = max(4096, (sr * 1.15).roundToInt())
        delayBufL = FloatArray(maxDelaySamples)
        delayBufR = FloatArray(maxDelaySamples)
        delayWrite = 0

        val preDelaySize = max(1024, (sr * 0.25).roundToInt())
        preDelayBufL = FloatArray(preDelaySize)
        preDelayBufR = FloatArray(preDelaySize)
        preDelayWrite = 0

        val erSize = max(2048, (sr * 0.35).roundToInt())
        erBufL = FloatArray(erSize)
        erBufR = FloatArray(erSize)
        erWrite = 0

        val srScale = sr / 48000.0
        apL1.resize((241 * srScale).roundToInt())
        apL2.resize((577 * srScale).roundToInt())
        apR1.resize((263 * srScale).roundToInt())
        apR2.resize((613 * srScale).roundToInt())
        apSide1.resize(max(8, (37 * srScale).roundToInt()))
        apSide2.resize(max(12, (79 * srScale).roundToInt()))

        val cfSize = max(32, (sr * 0.002).roundToInt())
        cfBufL = FloatArray(cfSize)
        cfBufR = FloatArray(cfSize)
        cfWrite = 0

        // Pre-EQ Audio Services stage buffers
        svcApSide1.resize(max(8, (43 * srScale).roundToInt()))
        svcApSide2.resize(max(12, (89 * srScale).roundToInt()))
        svcCfBufL = FloatArray(cfSize)
        svcCfBufR = FloatArray(cfSize)
        svcCfWrite = 0
        val svcRoomSize = max(1024, (sr * 0.095).roundToInt())
        svcRoomBufL = FloatArray(svcRoomSize)
        svcRoomBufR = FloatArray(svcRoomSize)
        svcRoomWrite = 0
        for (i in 0 until 4) {
            val cap = max(256, (SVC_FDN_BASE_48K[i] * 1.45 * srScale).roundToInt() + 16)
            svcFdnBufs[i] = FloatArray(cap)
            svcFdnLen[i] = (SVC_FDN_BASE_48K[i] * srScale).roundToInt().coerceIn(64, cap - 1)
            svcFdnIdx[i] = 0
            svcFdnLp[i] = 0f
        }
        lastSvcId = ""
        lastSvcOptiView = false

        // Allocate FDN lines large enough for cathedral (1.55x) at active sample rate
        val maxScale = 1.60 * srScale
        for (i in 0 until 8) {
            val cap = max(512, (FDN_BASE_LENGTHS_48K[i] * maxScale).roundToInt() + 16)
            fdnBufs[i] = FloatArray(cap)
            fdnIndices[i] = 0
            fdnLpState[i] = 0f
        }

        lastReverbSpaceForLen = ""
        lastReverbDecayForGain = -1f
        lastReverbDampForCoeff = -1f

        // 3.0 ms C1 S-curve look-ahead + 5.5-sample ITU-R BS.1770-4 4x polyphase FIR True-Peak alignment
        dedLimLookaheadLen = max(16, (sr * 0.0030).roundToInt())
        dedLimAudioDelayLen = dedLimLookaheadLen + 5
        dedLimDelayL = FloatArray(dedLimAudioDelayLen)
        dedLimDelayR = FloatArray(dedLimAudioDelayLen)
        dedLimDelayWrite = 0
        val dedDequeCap = dedLimLookaheadLen + 4
        dedLimPeakIdx = IntArray(dedDequeCap)
        dedLimPeakVal = FloatArray(dedDequeCap)
        dedLimPeakHead = 0
        dedLimPeakTail = 0
        dedLimSampleCounter = 0
        dedLimHoldCounter = 0
        val box1Len = max(4, dedLimLookaheadLen / 2)
        val box2Len = max(4, dedLimLookaheadLen - box1Len)
        dedLimBox1 = FloatArray(box1Len) { 1f }
        dedLimBox2 = FloatArray(box2Len) { 1f }
        dedLimBox1Sum = box1Len.toDouble()
        dedLimBox2Sum = box2Len.toDouble()
        dedLimBox1Idx = 0
        dedLimBox2Idx = 0
        dedTpRingL.fill(0f)
        dedTpRingR.fill(0f)
        dedTpWrite = 0

        // Phase-coherent 2-Band Split Bass-Safe Dynamic Guard buffers (3.0 ms look-ahead)
        val bgDelLen = max(1, dedLimLookaheadLen - 1)
        bassGuardDelLoL = FloatArray(bgDelLen)
        bassGuardDelLoR = FloatArray(bgDelLen)
        bassGuardDelHiL = FloatArray(bgDelLen)
        bassGuardDelHiR = FloatArray(bgDelLen)
        bassGuardDelWrite = 0
        bassGuardPeakIdx = IntArray(dedDequeCap)
        bassGuardPeakVal = FloatArray(dedDequeCap)
        bassGuardPeakHead = 0
        bassGuardPeakTail = 0
        bassGuardBox1 = FloatArray(box1Len) { 1f }
        bassGuardBox2 = FloatArray(box2Len) { 1f }
        bassGuardBox1Sum = box1Len.toDouble()
        bassGuardBox2Sum = box2Len.toDouble()
        bassGuardBox1Idx = 0
        bassGuardBox2Idx = 0
        bassGuardLp1L = 0f; bassGuardLp2L = 0f; bassGuardHp1L = 0f; bassGuardHp2L = 0f
        bassGuardLp1R = 0f; bassGuardLp2R = 0f; bassGuardHp1R = 0f; bassGuardHp2R = 0f
        bassGuardEnv = 1f
        bassGuardHoldCounter = 0

        // 5.0 ms circular look-ahead delay & O(1) monotonic sliding-window peak buffer
        maxLookaheadLen = max(16, (sr * 0.005).roundToInt())
        maxDelayL = FloatArray(maxLookaheadLen)
        maxDelayR = FloatArray(maxLookaheadLen)
        maxDelayWrite = 0
        val dequeCap = maxLookaheadLen + 4
        maxPeakIdx = IntArray(dequeCap)
        maxPeakVal = FloatArray(dequeCap)
        maxPeakHead = 0
        maxPeakTail = 0
        maxSampleCounter = 0

        coeffsDirty = true
        clearState()
    }

    fun updateParams(newParams: SkiftDspParams) {
        pendingParams = newParams
        coeffsDirty = true
    }

    fun getParams(): SkiftDspParams = pendingParams

    fun isCurrentlyNeutral(): Boolean =
        pendingParams.isCompletelyNeutral && params.isCompletelyNeutral && !coeffsDirty && audioSettledNeutral

    /** Wait-free clear request from UI thread (consumed at top of audio thread without lock stall). */
    fun requestClearState() {
        pendingClearState = true
    }

    /** Wait-free tail clear request from UI thread (consumed at top of audio thread without lock stall). */
    fun requestClearTailBuffers() {
        pendingClearTail = true
    }

    /** Clears all delay lines, reverb buffers, and filter states (on seek or new track). */
    fun clearState() {
        hasProcessedAudio = false
        audioSettledNeutral = pendingParams.isCompletelyNeutral && params.isCompletelyNeutral
        wobbleWetSmoothed = 0f
        svcMakeupSmoothed = 1f
        svcWidthSmoothed = 1f
        svcExpanderSmoothed = 0f
        svcCenterSmoothed = 1f
        svcCrossfeedSmoothed = 0f
        svcRoomWetSmoothed = 0f
        svcRoomFade = 1f
        pendingSvcRoomScale = -1.0
        autoEqPreampSmoothed = autoEqPreampLinear
        overdriveSmoothed = 0f
        bitcrusherSmoothed = 0f
        chorusMixSmoothed = 0f
        stutterDepthSmoothed = 0f
        autoPanDepthSmoothed = 0f
        swapMixSmoothed = 0f
        monoMixSmoothed = 0f
        activeMonoMode = "sum"
        stereoWidthSmoothed = 1f
        stereoExpanderSmoothed = 0f
        centerFocusSmoothed = 1f
        crossfeedSmoothed = 0f
        stereoPanSmoothed = 0f
        delayMixSmoothed = 0f
        delaySamplesSmoothed = -1f
        reverbWetSmoothed = 0f
        reverbPreDelaySmoothed = -1f
        reverbSpaceFade = 1f
        pendingReverbSpace = null
        compMixSmoothed = 0f
        compMakeupSmoothed = 1f
        dedLimWetSmoothed = 0f
        maxWetSmoothed = 0f

        wobbleBufL.fill(0f)
        wobbleBufR.fill(0f)
        wobbleWrite = 0
        vinylPink = 0f
        vinylPopEnvL = 0f
        vinylPopEnvR = 0f

        for (f in autoEqFilters) f.resetState()
        for (f in svcFilters) f.resetState()
        svcMonoLp1 = 0f
        svcMonoLp2 = 0f
        svcMidHpLp = 0f
        svcApSide1.clear()
        svcApSide2.clear()
        svcCfBufL.fill(0f)
        svcCfBufR.fill(0f)
        svcCfWrite = 0
        svcCfLpL = 0f
        svcCfLpR = 0f
        svcRoomBufL.fill(0f)
        svcRoomBufR.fill(0f)
        svcRoomWrite = 0
        for (i in 0 until 4) {
            svcFdnBufs[i].fill(0f)
            svcFdnIdx[i] = 0
            svcFdnLp[i] = 0f
        }
        bassShelf.resetState()
        trebleShelf.resetState()
        subSonicGuard.resetState()
        for (f in eqBankFilters) f.resetState()
        sweepFilter.resetState()
        preampSmoothed = preampTargetLinear

        crushCounter = 0f
        crushHoldL = 0f
        crushHoldR = 0f
        chorusBufL.fill(0f)
        chorusBufR.fill(0f)
        chorusWrite = 0

        stutterEnvSmoothed = 1f
        orbitWetSmoothed = 0f
        orbitSpeedSmoothed = params.orbit8dSpeedHz.toDouble().coerceIn(0.05, 1.50)
        orbitMusicMultSmoothed = 1.0
        orbitPhase = 0.0
        orbitFastEnv = 0f
        orbitMidEnv = 0f
        orbitSlowRef = 0.18f
        orbitGrooveEnv = 0f
        orbitDepthSmoothed = 0.68f
        orbitBassLpL = 0f
        orbitBassLpR = 0f
        itdBufL.fill(0f)
        itdBufR.fill(0f)
        itdWrite = 0
        hsPrevInL = 0f
        hsPrevOutL = 0f
        hsPrevInR = 0f
        hsPrevOutR = 0f
        orbitFrontBpf.reset()
        orbitRearNotchBpf.reset()
        orbitRearWarmBpf.reset()
        rearLpL = 0f
        rearLpR = 0f
        orbitErBufL.fill(0f)
        orbitErBufR.fill(0f)
        orbitErWrite = 0
        orbitErLpL = 0f
        orbitErLpR = 0f
        monoBassLp1L = 0f; monoBassLp2L = 0f
        monoBassLp1R = 0f; monoBassLp2R = 0f
        apSide1.clear(); apSide2.clear()
        cfBufL.fill(0f); cfBufR.fill(0f); cfWrite = 0
        cfLpL = 0f; cfLpR = 0f
        cfBufL64.fill(0.0); cfBufR64.fill(0.0); cfWrite64 = 0
        cfLpL64 = 0.0; cfLpR64 = 0.0
        ispHeadroomSmoothed = 1.0

        clearTailBuffers()
        compEnv = 0f
        dedicatedLimGain = 1f
        dedicatedLimSlowGain = 1f
        dedLimHoldCounter = 0
        dedLimDelayL.fill(0f)
        dedLimDelayR.fill(0f)
        dedLimDelayWrite = 0
        dedLimPeakHead = 0
        dedLimPeakTail = 0
        dedLimSampleCounter = 0
        dedLimBox1.fill(1f)
        dedLimBox2.fill(1f)
        dedLimBox1Sum = dedLimBox1.size.toDouble()
        dedLimBox2Sum = dedLimBox2.size.toDouble()
        dedLimBox1Idx = 0
        dedLimBox2Idx = 0
        dedTpRingL.fill(0f)
        dedTpRingR.fill(0f)
        dedTpWrite = 0
        bassGuardLp1L = 0f; bassGuardLp2L = 0f; bassGuardHp1L = 0f; bassGuardHp2L = 0f
        bassGuardLp1R = 0f; bassGuardLp2R = 0f; bassGuardHp1R = 0f; bassGuardHp2R = 0f
        bassGuardEnv = 1f
        bassGuardHoldCounter = 0
        bassGuardDelLoL.fill(0f)
        bassGuardDelLoR.fill(0f)
        bassGuardDelHiL.fill(0f)
        bassGuardDelHiR.fill(0f)
        bassGuardDelWrite = 0
        bassGuardPeakHead = 0
        bassGuardPeakTail = 0
        bassGuardBox1.fill(1f)
        bassGuardBox2.fill(1f)
        bassGuardBox1Sum = bassGuardBox1.size.toDouble()
        bassGuardBox2Sum = bassGuardBox2.size.toDouble()
        bassGuardBox1Idx = 0
        bassGuardBox2Idx = 0
        lastGainReductionDb = 0f
        lastLimiterGainReductionDb = 0f

        maxSubGuard.resetState()
        maxPresence.resetState()
        maxDelayL.fill(0f)
        maxDelayR.fill(0f)
        maxDelayWrite = 0
        maxPeakHead = 0
        maxPeakTail = 0
        maxSampleCounter = 0
        maxPrevInL = 0f
        maxPrevInR = 0f
        maxPrev2InL = 0f
        maxPrev2InR = 0f
        maxBoostSmoothed = params.volumeBoost.coerceIn(1f, 2f)
        maxLowLpL = 0f
        maxLowLpR = 0f
        maxLowGain = 1f
        maxHighGain = 1f
        maxLimGain = 1f
    }

    /** Clears specifically time-based echo & reverb ring buffers. */
    fun clearTailBuffers() {
        delayBufL.fill(0f)
        delayBufR.fill(0f)
        delayWrite = 0
        delayLpL = 0f
        delayLpR = 0f

        preDelayBufL.fill(0f)
        preDelayBufR.fill(0f)
        preDelayWrite = 0
        erBufL.fill(0f)
        erBufR.fill(0f)
        erWrite = 0
        apL1.clear()
        apL2.clear()
        apR1.clear()
        apR2.clear()
        for (i in 0 until 8) {
            fdnBufs[i].fill(0f)
            fdnIndices[i] = 0
            fdnLpState[i] = 0f
        }
        svcRoomBufL.fill(0f)
        svcRoomBufR.fill(0f)
        svcRoomWrite = 0
        for (i in 0 until 4) {
            svcFdnBufs[i].fill(0f)
            svcFdnIdx[i] = 0
            svcFdnLp[i] = 0f
        }
    }

    /** Solves `solverMatrix * out = rhs` via Gaussian elimination with partial pivoting (zero allocation). */
    private fun solveLinearInPlace(n: Int, rhs: DoubleArray, out: DoubleArray) {
        for (r in 0 until n) {
            val dst = solverAug[r]
            val src = solverMatrix[r]
            for (c in 0 until n) dst[c] = src[c]
            dst[n] = rhs[r]
        }
        for (col in 0 until n) {
            var piv = col
            var maxAbs = abs(solverAug[col][col])
            for (r in col + 1 until n) {
                val v = abs(solverAug[r][col])
                if (v > maxAbs) {
                    maxAbs = v
                    piv = r
                }
            }
            if (piv != col) {
                val tmp = solverAug[col]
                solverAug[col] = solverAug[piv]
                solverAug[piv] = tmp
            }
            val diag = solverAug[col][col]
            if (abs(diag) < 1e-12) continue
            val invDiag = 1.0 / diag
            val pivRow = solverAug[col]
            for (k in col..n) pivRow[k] *= invDiag
            for (r in 0 until n) {
                if (r == col) continue
                val row = solverAug[r]
                val factor = row[col]
                if (abs(factor) < 1e-15) continue
                for (k in col..n) row[k] -= factor * pivRow[k]
            }
        }
        for (r in 0 until n) out[r] = solverAug[r][n]
    }

    /**
     * Full 2N-1 midpoint-weighted Välimäki-Liski (2017) interaction-compensated Graphic EQ solver
     * (zero heap allocations). Constrains both band centers (`weight = 1.0`) and geometric midpoints
     * (`weight = 0.50`) via weighted normal equations `(A^T W A + ridge*I) g = A^T W t` plus 4 damped
     * Gauss-Newton iterations — slashing flat-boost comb ripple by 4.5x–7x while hitting band centers
     * within < 0.10 dB.
     */
    private fun solveGraphicBandGains(sr: Double, freqs: DoubleArray, targetGains: FloatArray, count: Int, q: Double) {
        var anyActive = false
        for (i in 0 until count) {
            val t = targetGains[i].toDouble().coerceIn(-15.0, 15.0)
            if (abs(t) >= 0.02) anyActive = true
        }
        if (!anyActive || count <= 0) {
            for (i in 0 until count) solverGains[i] = 0.0
            return
        }

        val midWeight = 0.50
        var m = 0
        for (i in 0 until count) {
            val ti = targetGains[i].toDouble().coerceIn(-15.0, 15.0)
            solverCtrlFreqs[m] = freqs[i]
            solverCtrlTargets[m] = ti
            solverCtrlWeights[m] = 1.0
            m++
            if (i + 1 < count) {
                val tiNext = targetGains[i + 1].toDouble().coerceIn(-15.0, 15.0)
                solverCtrlFreqs[m] = sqrt(freqs[i] * freqs[i + 1])
                solverCtrlTargets[m] = 0.5 * (ti + tiNext)
                solverCtrlWeights[m] = midWeight
                m++
            }
        }

        val refGain = 6.0
        val ridge = 0.004
        for (j in 0 until count) {
            computeOrfanidisPeakingCoeffs(sr, freqs[j], q, refGain, solverCoeffs[j])
            for (k in 0 until m) {
                solverDesignMat[k][j] = coeffsMagDb(solverCoeffs[j], sr, solverCtrlFreqs[k]) / refGain
            }
        }

        for (r in 0 until count) {
            for (c in 0 until count) {
                var sum = 0.0
                for (k in 0 until m) {
                    sum += solverCtrlWeights[k] * solverDesignMat[k][r] * solverDesignMat[k][c]
                }
                solverMatrix[r][c] = sum
            }
            solverMatrix[r][r] += ridge
        }

        for (r in 0 until count) {
            var sum = 0.0
            for (k in 0 until m) {
                sum += solverCtrlWeights[k] * solverDesignMat[k][r] * solverCtrlTargets[k]
            }
            solverErr[r] = sum
        }
        solveLinearInPlace(count, solverErr, solverGains)
        for (j in 0 until count) solverGains[j] = solverGains[j].coerceIn(-20.0, 20.0)

        for (iter in 0 until 4) {
            for (j in 0 until count) {
                computeOrfanidisPeakingCoeffs(sr, freqs[j], q, solverGains[j], solverCoeffs[j])
            }
            var maxErr = 0.0
            for (k in 0 until m) {
                var sumDb = 0.0
                val fk = solverCtrlFreqs[k]
                for (j in 0 until count) {
                    if (abs(solverGains[j]) >= 0.02) {
                        sumDb += coeffsMagDb(solverCoeffs[j], sr, fk)
                    }
                }
                val e = solverCtrlTargets[k] - sumDb
                solverCtrlErr[k] = e
                if (abs(e) > maxErr) maxErr = abs(e)
            }
            if (maxErr < 0.02) break
            for (r in 0 until count) {
                var sum = 0.0
                for (k in 0 until m) {
                    sum += solverCtrlWeights[k] * solverDesignMat[k][r] * solverCtrlErr[k]
                }
                solverErr[r] = sum
            }
            solveLinearInPlace(count, solverErr, solverDelta)
            for (j in 0 until count) {
                solverGains[j] = (solverGains[j] + 0.85 * solverDelta[j]).coerceIn(-20.0, 20.0)
            }
        }
    }

    private fun commitReverbSpaceGeometry(space: String, decaySecIn: Float, sr: Double, clearBuffers: Boolean) {
        activeReverbSpace = space
        val spaceScale = when (space) {
            "room" -> 0.56
            "cathedral" -> 1.52
            "plate" -> 0.78
            "reverse" -> 1.12
            else -> 1.00 // hall
        }
        reverbAllpassGain = when (space) {
            "plate" -> 0.68f
            "cathedral" -> 0.64f
            "room" -> 0.48f
            "reverse" -> 0.60f
            else -> 0.58f
        }
        val srScale = sr / 48000.0
        val decaySec = decaySecIn.toDouble().coerceIn(0.3, 8.0)
        for (i in 0 until 8) {
            val maxCap = fdnBufs[i].size
            val targetLen = (FDN_BASE_LENGTHS_48K[i] * spaceScale * srScale)
                .roundToInt()
                .coerceIn(64, maxCap - 1)
            fdnLengths[i] = targetLen
            if (fdnIndices[i] >= targetLen) fdnIndices[i] = 0
            val delaySec = targetLen / sr
            val g = 10.0.pow(-3.0 * delaySec / decaySec).coerceIn(0.05, 0.994)
            fdnGains[i] = g.toFloat()
        }
        if (clearBuffers) {
            preDelayBufL.fill(0f)
            preDelayBufR.fill(0f)
            preDelayWrite = 0
            erBufL.fill(0f)
            erBufR.fill(0f)
            erWrite = 0
            apL1.clear()
            apL2.clear()
            apR1.clear()
            apR2.clear()
            for (i in 0 until 8) {
                fdnBufs[i].fill(0f)
                fdnIndices[i] = 0
                fdnLpState[i] = 0f
            }
        }
        lastReverbSpaceForLen = space
        lastReverbDecayForGain = decaySecIn
    }

    private fun refreshCoefficients(p: SkiftDspParams) {
        val sr = sampleRate.toDouble()
        // Smooth 15 ms coefficient ramp eliminates clicks, bass thumps & zipper noise on all switches
        val rampSamples = max(64, (sr * 0.015).roundToInt())

        if (p.isBypassed) {
            preampTargetLinear = 1.0
            autoEqPreampLinear = 1.0
            refreshAudioServiceCoefficients(sr, p, rampSamples)
            var autoCount = 0
            for (i in 0 until 16) {
                autoEqFilters[i].setPassthrough(rampSamples)
                if (autoEqFilters[i].active) activeAutoSlots[autoCount++] = i
            }
            activeAutoCount = autoCount
            bassShelf.setPassthrough(rampSamples)
            trebleShelf.setPassthrough(rampSamples)
            var eqCount = 0
            for (i in 0 until 32) {
                eqBankFilters[i].setPassthrough(rampSamples)
                if (eqBankFilters[i].active) activeEqSlots[eqCount++] = i
            }
            activeEqCount = eqCount
            subSonicGuard.setPassthrough(rampSamples)
            sweepFilter.setPassthrough(rampSamples)
            if (p.hasVolumeBoost) {
                maxSubGuard.setSweepFilter(sr, "highpass", 22.0, 0.7071, 0, rampSamples)
                val boostFraction = (p.volumeBoost - 1f).coerceIn(0f, 1f)
                maxPresence.setPeaking(sr, 3000.0, 0.72, 1.6 * boostFraction, 0, rampSamples)
            } else {
                maxSubGuard.setPassthrough(rampSamples)
                maxPresence.setPassthrough(rampSamples)
            }
            coeffsDirty = false
            return
        }

        // True Preamp stage (smooth 64-bit linear target from -15..+15 dB)
        preampTargetLinear = if (abs(p.preampDb) >= 0.02f) {
            10.0.pow(p.preampDb.coerceIn(-15f, 15f) / 20.0)
        } else {
            1.0
        }

        // Stage 1B: Pre-EQ Audio Services (Spatial Audio Engine + Dolby OptiView)
        refreshAudioServiceCoefficients(sr, p, rampSamples)

        // Native Parametric AutoEQ when exact filters are supplied, else interaction-compensated 10-band ISO fallback
        var autoCount = 0
        if (p.autoEqFilters.isNotEmpty()) {
            val count = minOf(16, p.autoEqFilters.size)
            for (i in 0 until count) {
                autoEqFilters[i].setParametric(sr, p.autoEqFilters[i], rampSamples)
                if (autoEqFilters[i].active) activeAutoSlots[autoCount++] = i
            }
            for (i in count until 16) {
                autoEqFilters[i].setPassthrough(rampSamples)
                if (autoEqFilters[i].active) activeAutoSlots[autoCount++] = i
            }
            autoEqPreampLinear = if (abs(p.autoEqPreampDb) >= 0.02f) {
                10.0.pow(p.autoEqPreampDb.coerceIn(-24f, 12f) / 20.0)
            } else {
                1.0
            }
        } else {
            val autoCnt = minOf(10, p.autoEqBandsDb.size)
            solveGraphicBandGains(sr, EQ_FREQS_HZ, p.autoEqBandsDb, autoCnt, 0.90)
            for (i in 0 until autoCnt) {
                autoEqFilters[i].setPeaking(sr, EQ_FREQS_HZ[i], 0.90, solverGains[i], 0, rampSamples)
                if (autoEqFilters[i].active) activeAutoSlots[autoCount++] = i
            }
            for (i in autoCnt until 16) {
                autoEqFilters[i].setPassthrough(rampSamples)
                if (autoEqFilters[i].active) activeAutoSlots[autoCount++] = i
            }
            autoEqPreampLinear = 1.0
        }
        activeAutoCount = autoCount

        // Tone Shaper (true RBJ Q-factor Bass & Treble shelves + independent enable switch)
        if (p.toneEnabled) {
            bassShelf.setLowShelf(sr, p.bassFreqHz.toDouble(), p.bassGainDb.toDouble(), p.bassQ.toDouble(), 0, rampSamples)
            trebleShelf.setHighShelf(sr, p.trebleFreqHz.toDouble(), p.trebleGainDb.toDouble(), p.trebleQ.toDouble(), 0, rampSamples)
        } else {
            bassShelf.setPassthrough(rampSamples)
            trebleShelf.setPassthrough(rampSamples)
        }

        // Skift EQ-grade 64-bit EQ Bank with persistent per-slot state & Orfanidis/Välimäki-Liski accuracy
        var eqCount = 0
        if (!p.eqEnabled) {
            for (i in 0 until 32) {
                eqBankFilters[i].setPassthrough(rampSamples)
                if (eqBankFilters[i].active) activeEqSlots[eqCount++] = i
            }
        } else if (p.eqMode == "parametric") {
            val count = minOf(32, p.parametricBands.size)
            for (i in 0 until count) {
                eqBankFilters[i].setParametric(sr, p.parametricBands[i], rampSamples)
                if (eqBankFilters[i].active) activeEqSlots[eqCount++] = i
            }
            for (i in count until 32) {
                eqBankFilters[i].setPassthrough(rampSamples)
                if (eqBankFilters[i].active) activeEqSlots[eqCount++] = i
            }
        } else {
            val useGraphic = p.graphicBandsDb.isNotEmpty()
            val freqs = when (p.graphicBandCount) {
                5 -> EQ_FREQS_5_HZ
                15 -> EQ_FREQS_15_HZ
                31 -> EQ_FREQS_31_HZ
                else -> EQ_FREQS_HZ
            }
            val q = when (p.graphicBandCount) {
                5 -> 0.58
                15 -> 1.40
                31 -> 2.75
                else -> 0.90
            }
            val gains = if (useGraphic && p.graphicBandsDb.size == freqs.size) {
                p.graphicBandsDb
            } else {
                p.eqBandsDb
            }
            val count = minOf(32, minOf(freqs.size, gains.size))
            solveGraphicBandGains(sr, freqs, gains, count, q)
            for (i in 0 until count) {
                eqBankFilters[i].setPeaking(sr, freqs[i], q, solverGains[i], 0, rampSamples)
                if (eqBankFilters[i].active) activeEqSlots[eqCount++] = i
            }
            for (i in count until 32) {
                eqBankFilters[i].setPassthrough(rampSamples)
                if (eqBankFilters[i].active) activeEqSlots[eqCount++] = i
            }
        }
        activeEqCount = eqCount

        // Automatic 20 Hz Butterworth Sub-Sonic DC/Excursion Guard when Bass boost is active:
        // removes inaudible 5–20 Hz rumble that steals headroom and causes headphone/speaker crackle.
        var hasHeavyBassBoost = p.toneEnabled && p.bassGainDb > 0.5f
        if (!hasHeavyBassBoost && p.eqEnabled) {
            if (p.eqMode == "parametric") {
                for (b in p.parametricBands) {
                    if (b.enabled && b.gainDb > 1.5f &&
                        (b.freqHz <= 125f || b.type == "low_shelf" || b.type == "lsc" || b.type == "ls")
                    ) {
                        hasHeavyBassBoost = true
                        break
                    }
                }
            } else {
                val freqs = when (p.graphicBandCount) {
                    5 -> EQ_FREQS_5_HZ
                    15 -> EQ_FREQS_15_HZ
                    31 -> EQ_FREQS_31_HZ
                    else -> EQ_FREQS_HZ
                }
                val gains = if (p.graphicBandsDb.size == freqs.size) p.graphicBandsDb else p.eqBandsDb
                val lim = minOf(freqs.size, gains.size)
                for (i in 0 until lim) {
                    if (freqs[i] <= 125.0 && gains[i] > 1.5f) {
                        hasHeavyBassBoost = true
                        break
                    }
                }
            }
        }
        if (hasHeavyBassBoost) {
            subSonicGuard.setSweepFilter(sr, "highpass", 14.5, 0.7071, 0, rampSamples)
        } else {
            subSonicGuard.setPassthrough(rampSamples)
        }

        val cutoffHz = 20.0 * 1000.0.pow(p.filterCutoffNorm.toDouble().coerceIn(0.0, 1.0))
        sweepFilter.setSweepFilter(sr, p.filterType, cutoffHz, p.filterResonanceQ.toDouble(), 0, rampSamples)

        // Stage 12 Maximizer filters: 22Hz sub-sonic DC guard + Fletcher-Munson presence lift
        if (p.hasVolumeBoost) {
            maxSubGuard.setSweepFilter(sr, "highpass", 22.0, 0.7071, 0, rampSamples)
            val boostFraction = (p.volumeBoost - 1f).coerceIn(0f, 1f)
            val presenceDb = 1.6 * boostFraction
            maxPresence.setPeaking(sr, 3000.0, 0.72, presenceDb, 0, rampSamples)
        } else {
            maxSubGuard.setPassthrough(rampSamples)
            maxPresence.setPassthrough(rampSamples)
        }

        // Reverb FDN geometry & RT60 decay calibration (clickless crossfade on live space switch)
        val space = p.reverbSpace
        val spaceChanged = space != lastReverbSpaceForLen
        if (spaceChanged) {
            if (!hasProcessedAudio || reverbWetSmoothed <= 0.001f) {
                pendingReverbSpace = null
                reverbSpaceFade = 1f
                commitReverbSpaceGeometry(space, p.reverbDecaySec, sr, clearBuffers = hasProcessedAudio)
            } else {
                // Defer FDN buffer resize/clear until reverbSpaceFade ramps smoothly to 0.0!
                pendingReverbSpace = space
            }
        } else if (abs(p.reverbDecaySec - lastReverbDecayForGain) > 0.005f) {
            commitReverbSpaceGeometry(activeReverbSpace, p.reverbDecaySec, sr, clearBuffers = false)
        }

        if (abs(p.reverbHfDampingHz - lastReverbDampForCoeff) > 1f) {
            val dampHz = p.reverbHfDampingHz.toDouble().coerceIn(800.0, sr * 0.44)
            fdnDampCoeff = (1.0 - exp(-TWO_PI * dampHz / sr)).toFloat().coerceIn(0.02f, 0.995f)
            lastReverbDampForCoeff = p.reverbHfDampingHz
        }

        coeffsDirty = false
    }

    /**
     * Configures the pre-EQ 64-bit voicing biquads and spatial stage acoustics
     * for [SkiftDspParams.spatialAudioService] and [SkiftDspParams.dolbyOptiView].
     */
    private fun refreshAudioServiceCoefficients(
        sr: Double,
        p: SkiftDspParams,
        rampSamples: Int,
    ) {
        val svc = if (p.isBypassed) "off" else p.spatialAudioService
        val opti = !p.isBypassed && p.dolbyOptiView
        val changed = svc != lastSvcId || opti != lastSvcOptiView

        // Defaults (true neutral passthrough)
        var width = 1f
        var expander = 0f
        var centerDb = 0f
        var monoBass = 0f
        var crossfeed = 0f
        var crossfeedMs = 0.24f
        var roomWet = 0f
        var roomDecay = 0.42f
        var roomDampHz = 7000f
        var roomScale = 1.0
        var heightLift = 0f
        var makeupDb = 0.0

        // Reset slots 0..3 first; active profile populates what it needs
        for (i in 0 until 4) svcFilters[i].setPassthrough(rampSamples)

        when (svc) {
            "dolby_atmos" -> {
                // Balanced cinematic height + spacious 3D stage with clear dialogue center
                svcFilters[0].setLowShelf(sr, 82.0, 1.6, 0.72, 0, rampSamples)
                svcFilters[1].setPeaking(sr, 2400.0, 1.15, 1.0, 0, rampSamples)
                svcFilters[2].setPeaking(sr, 7500.0, 1.35, 1.5, 0, rampSamples) // pinna elevation cue
                svcFilters[3].setHighShelf(sr, 12500.0, 1.1, 0.70, 0, rampSamples)
                width = 1.26f; expander = 0.34f; centerDb = 0.7f; monoBass = 110f
                crossfeed = 0.14f; crossfeedMs = 0.22f
                roomWet = 0.14f; roomDecay = 0.56f; roomDampHz = 7800f; roomScale = 1.05
                heightLift = 0.20f; makeupDb = -0.5
            }
            "dolby_resonance" -> {
                // Wider stage, stronger overhead height cues & deeper resonant room
                svcFilters[0].setLowShelf(sr, 85.0, 2.8, 0.74, 0, rampSamples)
                svcFilters[1].setPeaking(sr, 220.0, 0.90, 0.9, 0, rampSamples)
                svcFilters[2].setPeaking(sr, 8500.0, 1.15, 2.2, 0, rampSamples) // tall height cue
                svcFilters[3].setHighShelf(sr, 13500.0, 1.5, 0.70, 0, rampSamples)
                width = 1.48f; expander = 0.56f; centerDb = 0.6f; monoBass = 120f
                crossfeed = 0.12f; crossfeedMs = 0.25f
                roomWet = 0.24f; roomDecay = 0.74f; roomDampHz = 7200f; roomScale = 1.32
                heightLift = 0.32f; makeupDb = -1.0
            }
            "dirac_live" -> {
                // Phase-coherent, neutral & precise — tight controlled bass, zero bloat
                svcFilters[0].setPeaking(sr, 125.0, 1.30, -1.0, 0, rampSamples) // de-bloat upper bass
                svcFilters[1].setPeaking(sr, 1800.0, 1.25, 0.85, 0, rampSamples)
                svcFilters[2].setPeaking(sr, 4600.0, 1.40, 0.75, 0, rampSamples)
                width = 1.06f; expander = 0.0f; centerDb = 0.8f; monoBass = 90f
                crossfeed = 0.16f; crossfeedMs = 0.21f
                roomWet = 0.0f; heightLift = 0.0f; makeupDb = 0.0
            }
            "dts_x" -> {
                // Huge tight sub-bass punch, crisp sparkle, wide enveloping surround
                svcFilters[0].setLowShelf(sr, 92.0, 5.5, 0.76, 0, rampSamples)
                svcFilters[1].setPeaking(sr, 3800.0, 1.15, 1.6, 0, rampSamples)
                svcFilters[2].setHighShelf(sr, 9000.0, 3.8, 0.72, 0, rampSamples)
                svcFilters[3].setPeaking(sr, 280.0, 1.20, -0.7, 0, rampSamples) // keep low-mids punchy
                width = 1.36f; expander = 0.44f; centerDb = 0.5f; monoBass = 125f
                crossfeed = 0.08f; crossfeedMs = 0.20f
                roomWet = 0.13f; roomDecay = 0.52f; roomDampHz = 9800f; roomScale = 1.02
                heightLift = 0.22f; makeupDb = -1.2
            }
            "meridian" -> {
                // Warm, intimate mid-bass body with lush vocals and silky softened treble
                svcFilters[0].setLowShelf(sr, 110.0, 2.2, 0.68, 0, rampSamples)
                svcFilters[1].setPeaking(sr, 260.0, 0.95, 1.1, 0, rampSamples)
                svcFilters[2].setPeaking(sr, 950.0, 1.10, 0.9, 0, rampSamples)
                svcFilters[3].setHighShelf(sr, 8200.0, -2.4, 0.65, 0, rampSamples)
                width = 1.08f; expander = 0.14f; centerDb = 1.2f; monoBass = 95f
                crossfeed = 0.32f; crossfeedMs = 0.27f
                roomWet = 0.10f; roomDecay = 0.46f; roomDampHz = 4400f; roomScale = 0.82
                heightLift = 0.06f; makeupDb = -1.0
            }
            "thx" -> {
                // Cinema reference balance with articulate present mids & dialogue clarity
                svcFilters[0].setLowShelf(sr, 60.0, 1.0, 0.71, 0, rampSamples)
                svcFilters[1].setPeaking(sr, 1500.0, 1.05, 2.0, 0, rampSamples)
                svcFilters[2].setPeaking(sr, 3200.0, 1.20, 1.6, 0, rampSamples)
                svcFilters[3].setHighShelf(sr, 10500.0, 0.5, 0.71, 0, rampSamples)
                width = 1.22f; expander = 0.24f; centerDb = 1.1f; monoBass = 100f
                crossfeed = 0.18f; crossfeedMs = 0.24f
                roomWet = 0.11f; roomDecay = 0.50f; roomDampHz = 6800f; roomScale = 0.96
                heightLift = 0.14f; makeupDb = -1.1
            }
            "sony_360ra" -> {
                // Spherical 360° object stage with pronounced side decorrelation & airy highs
                svcFilters[0].setLowShelf(sr, 80.0, 1.1, 0.72, 0, rampSamples)
                svcFilters[1].setPeaking(sr, 7200.0, 1.35, 1.7, 0, rampSamples)
                svcFilters[2].setHighShelf(sr, 12800.0, 1.9, 0.72, 0, rampSamples)
                width = 1.44f; expander = 0.62f; centerDb = 0.5f; monoBass = 115f
                crossfeed = 0.15f; crossfeedMs = 0.19f
                roomWet = 0.18f; roomDecay = 0.60f; roomDampHz = 9200f; roomScale = 1.14
                heightLift = 0.28f; makeupDb = -1.3
            }
            "apple_spatial" -> {
                // Front-stage binaural HRTF localization with clean studio air
                svcFilters[0].setPeaking(sr, 3000.0, 1.25, 1.3, 0, rampSamples)
                svcFilters[1].setPeaking(sr, 8000.0, 1.60, -0.7, 0, rampSamples) // outer-ear notch
                svcFilters[2].setHighShelf(sr, 11200.0, 1.4, 0.70, 0, rampSamples)
                width = 1.18f; expander = 0.28f; centerDb = 1.0f; monoBass = 100f
                crossfeed = 0.28f; crossfeedMs = 0.25f
                roomWet = 0.09f; roomDecay = 0.44f; roomDampHz = 7600f; roomScale = 0.88
                heightLift = 0.18f; makeupDb = -0.8
            }
            "auro_3d" -> {
                // Three-layer vertical acoustic height — natural symphonic hall ambience
                svcFilters[0].setPeaking(sr, 160.0, 0.90, 1.2, 0, rampSamples)
                svcFilters[1].setPeaking(sr, 4200.0, 1.20, 0.8, 0, rampSamples)
                svcFilters[2].setHighShelf(sr, 11500.0, 1.6, 0.68, 0, rampSamples)
                width = 1.32f; expander = 0.40f; centerDb = 0.5f; monoBass = 105f
                crossfeed = 0.16f; crossfeedMs = 0.24f
                roomWet = 0.26f; roomDecay = 0.78f; roomDampHz = 9400f; roomScale = 1.40
                heightLift = 0.34f; makeupDb = -1.5
            }
            "imax_enhanced" -> {
                // Deep theatrical LFE punch + wide cinematic headroom
                svcFilters[0].setLowShelf(sr, 80.0, 4.5, 0.80, 0, rampSamples)
                svcFilters[1].setPeaking(sr, 2200.0, 1.10, 1.4, 0, rampSamples)
                svcFilters[2].setHighShelf(sr, 9000.0, 1.8, 0.72, 0, rampSamples)
                width = 1.38f; expander = 0.42f; centerDb = 0.9f; monoBass = 110f
                crossfeed = 0.12f; crossfeedMs = 0.23f
                roomWet = 0.16f; roomDecay = 0.62f; roomDampHz = 8200f; roomScale = 1.20
                heightLift = 0.24f; makeupDb = -1.2
            }
            "waves_nx" -> {
                // Nearfield studio control-room speakers on headphones
                svcFilters[0].setLowShelf(sr, 85.0, 0.6, 0.71, 0, rampSamples)
                svcFilters[1].setPeaking(sr, 2800.0, 1.30, 0.7, 0, rampSamples)
                svcFilters[2].setPeaking(sr, 6500.0, 1.50, -0.4, 0, rampSamples)
                width = 1.04f; expander = 0.10f; centerDb = 0.8f; monoBass = 85f
                crossfeed = 0.42f; crossfeedMs = 0.27f
                roomWet = 0.08f; roomDecay = 0.36f; roomDampHz = 5600f; roomScale = 0.72
                heightLift = 0.05f; makeupDb = -0.5
            }
            "bbe_sonic" -> {
                // BBE Lo-Contour + harmonic brilliance process
                svcFilters[0].setLowShelf(sr, 65.0, 2.8, 0.80, 0, rampSamples)
                svcFilters[1].setPeaking(sr, 420.0, 1.15, -0.9, 0, rampSamples)
                svcFilters[2].setHighShelf(sr, 8000.0, 3.0, 0.72, 0, rampSamples)
                width = 1.16f; expander = 0.22f; centerDb = 0.4f; monoBass = 115f
                crossfeed = 0.0f; roomWet = 0.0f; heightLift = 0.0f; makeupDb = -1.5
            }
        }

        // Dolby OptiView lossless studio micro-detail layer (stacks cleanly with any spatial service)
        if (opti) {
            svcFilters[4].setLowShelf(sr, 55.0, 0.9, 0.71, 0, rampSamples)
            svcFilters[5].setHighShelf(sr, 12500.0, 1.3, 0.65, 0, rampSamples)
            if (svc == "off") {
                width = 1.08f
                monoBass = 100f
                centerDb = 0.35f
            } else {
                width = (width + 0.05f).coerceAtMost(1.60f)
            }
            makeupDb -= 0.4
        } else {
            svcFilters[4].setPassthrough(rampSamples)
            svcFilters[5].setPassthrough(rampSamples)
        }

        var count = 0
        for (i in 0 until 6) {
            if (svcFilters[i].active) activeSvcSlots[count++] = i
        }
        activeSvcCount = count
        svcWidth = width
        svcExpander = expander
        svcCenterLinear = 10.0.pow(centerDb / 20.0).toFloat()
        svcMonoBassHz = monoBass
        svcCrossfeed = crossfeed
        svcCrossfeedMs = crossfeedMs
        svcRoomWet = roomWet
        svcRoomDecay = roomDecay
        svcRoomDampHz = roomDampHz
        svcHeightLift = heightLift
        svcMakeupLinear = 10.0.pow(makeupDb / 20.0).toFloat()

        val srScale = sr / 48000.0
        val roomScaleChanged = abs(roomScale - svcRoomScale) > 0.01
        if (changed || roomScaleChanged) {
            if (!hasProcessedAudio || svcRoomWetSmoothed <= 0.001f) {
                pendingSvcRoomScale = -1.0
                svcRoomFade = 1f
                svcRoomScale = roomScale
                for (i in 0 until 4) {
                    val cap = svcFdnBufs[i].size
                    svcFdnLen[i] = (SVC_FDN_BASE_48K[i] * roomScale * srScale)
                        .roundToInt()
                        .coerceIn(64, cap - 1)
                    if (svcFdnIdx[i] >= svcFdnLen[i]) svcFdnIdx[i] = 0
                }
                if (changed && (svc == "off" || roomWet <= 0.005f || roomScaleChanged)) {
                    svcRoomBufL.fill(0f)
                    svcRoomBufR.fill(0f)
                    svcRoomWrite = 0
                    for (i in 0 until 4) {
                        svcFdnBufs[i].fill(0f)
                        svcFdnIdx[i] = 0
                        svcFdnLp[i] = 0f
                    }
                }
            } else if (roomScaleChanged) {
                // Defer FDN resize & clear until svcRoomFade smoothly reaches 0.0
                pendingSvcRoomScale = roomScale
            }
        }
        val dampClamped = roomDampHz.toDouble().coerceIn(1500.0, sr * 0.44)
        svcFdnDampCoeff = (1.0 - exp(-TWO_PI * dampClamped / sr)).toFloat().coerceIn(0.03f, 0.99f)
        lastSvcId = svc
        lastSvcOptiView = opti
    }

    private fun nextRandUnit(): Float {
        var x = rngState
        x = x xor (x shl 13)
        x = x xor (x ushr 17)
        x = x xor (x shl 5)
        rngState = x
        return (x and 0x7FFFFFFF).toFloat() / 2147483647f
    }

    private fun readFractional(buf: FloatArray, writeIdx: Int, delaySamples: Float): Float {
        val len = buf.size
        val clamped = delaySamples.coerceIn(1f, (len - 2).toFloat())
        var readPos = writeIdx - clamped
        if (readPos < 0f) readPos += len
        val i0 = readPos.toInt() % len
        val i1 = (i0 + 1) % len
        val frac = readPos - readPos.toInt()
        return buf[i0] + (buf[i1] - buf[i0]) * frac
    }

    /** 4-point Catmull-Rom cubic fractional delay reader (zero HF flutter & click-free ITD modulation). */
    private fun readCubic(buf: FloatArray, writeIdx: Int, delaySamples: Float): Float {
        val len = buf.size
        val clamped = delaySamples.coerceIn(2f, (len - 3).toFloat())
        var readPos = writeIdx - clamped
        if (readPos < 0f) readPos += len
        val iRaw = readPos.toInt()
        val i1 = if (iRaw >= len) 0 else iRaw
        val frac = (readPos - iRaw).coerceIn(0f, 1f)
        val i0 = if (i1 == 0) len - 1 else i1 - 1
        val i2 = if (i1 + 1 >= len) 0 else i1 + 1
        val i3 = if (i2 + 1 >= len) 0 else i2 + 1
        val y0 = buf[i0]
        val y1 = buf[i1]
        val y2 = buf[i2]
        val y3 = buf[i3]
        val c0 = y1
        val c1 = 0.5f * (y2 - y0)
        val c2 = y0 - 2.5f * y1 + 2.0f * y2 - 0.5f * y3
        val c3 = 0.5f * (y3 - y0) + 1.5f * (y1 - y2)
        return ((c3 * frac + c2) * frac + c1) * frac + c0
    }

    /**
     * Processes [frameCount] stereo interleaved float samples in-place (`[L0, R0, L1, R1, ...]`).
     */
    fun processStereo(interleaved: FloatArray, frameCount: Int) {
        if (frameCount <= 0) return
        if (pendingClearState) {
            pendingClearState = false
            pendingClearTail = false
            clearState()
        } else if (pendingClearTail) {
            pendingClearTail = false
            clearTailBuffers()
        }
        val nextP = pendingParams
        if (coeffsDirty || nextP !== params) {
            params = nextP
            refreshCoefficients(nextP)
        }
        val p = params
        val sr = sampleRate.toDouble()
        val invSr = 1.0 / sr
        val runCreativeFx = !p.isBypassed

        // Target values (bypass smoothly targets neutral on every single module!)
        val targetWobbleWet = if (runCreativeFx && p.tapeWobble > 0.005f) 1f else 0f
        val targetSvcMakeup = if (runCreativeFx && !skipKotlinAudioServiceStage) svcMakeupLinear else 1f
        val targetSvcWidth = if (runCreativeFx && !skipKotlinAudioServiceStage) svcWidth else 1f
        val targetSvcExpander = if (runCreativeFx && !skipKotlinAudioServiceStage) svcExpander else 0f
        val targetSvcCenter = if (runCreativeFx && !skipKotlinAudioServiceStage) svcCenterLinear else 1f
        val targetSvcCrossfeed = if (runCreativeFx && !skipKotlinAudioServiceStage) svcCrossfeed else 0f
        val targetSvcRoomWet = if (runCreativeFx && !skipKotlinAudioServiceStage) svcRoomWet else 0f
        val targetOverdrive = if (runCreativeFx) p.overdrive.coerceIn(0f, 1f) else 0f
        val targetBitcrusher = if (runCreativeFx) p.bitcrusher.coerceIn(0f, 1f) else 0f
        val targetChorusMix = if (runCreativeFx) p.chorusMix.coerceIn(0f, 1f) else 0f
        val targetStutterDepth = if (runCreativeFx) p.stutterDepth.coerceIn(0f, 1f) else 0f
        val targetAutoPanDepth = if (runCreativeFx) p.autoPanDepth.coerceIn(0f, 1f) else 0f
        val targetSwapMix = if (runCreativeFx && p.swapChannels) 1f else 0f
        val targetMonoMix = if (runCreativeFx && p.monoDownmix) 1f else 0f
        if (runCreativeFx && p.monoDownmix) {
            activeMonoMode = p.monoMode
        }
        val targetStereoWidth = if (runCreativeFx) p.stereoWidth.coerceIn(0f, 2f) else 1f
        val targetStereoExpander = if (runCreativeFx) p.stereoExpander.coerceIn(0f, 1f) else 0f
        val targetCenterFocus = if (runCreativeFx && abs(p.centerFocusDb) > 0.05f) {
            10.0.pow(p.centerFocusDb.coerceIn(-6f, 6f) / 20.0).toFloat()
        } else {
            1f
        }
        val targetCrossfeed = if (runCreativeFx && !p.monoDownmix) p.crossfeedLevel.coerceIn(0f, 1f) else 0f
        val targetStereoPan = if (runCreativeFx) p.stereoPan.coerceIn(-1f, 1f) else 0f
        val targetDelayMix = if (runCreativeFx) p.delayMix.coerceIn(0f, 1f) else 0f
        val targetDelaySamples = (p.delayTimeMs * 0.001 * sr).toFloat()
            .coerceIn(16f, (delayBufL.size - 4).toFloat())
        val targetReverbWet = if (runCreativeFx) p.reverbWet.coerceIn(0f, 1f) else 0f
        val targetPreDelaySamples = (p.reverbPreDelayMs * 0.001 * sr).toFloat()
            .coerceIn(0f, (preDelayBufL.size - 3).toFloat())
        val targetCompMix = if (runCreativeFx) p.compMix.coerceIn(0f, 1f) else 0f
        val targetCompMakeup = if (runCreativeFx) 10.0.pow(p.compMakeupDb / 20.0).toFloat() else 1f
        val targetDedLimWet = if (runCreativeFx && p.limiterEnabled) 1f else 0f
        val targetMaxWet = if (p.hasVolumeBoost) 1f else 0f

        // On cold start (fresh engine or right after clearState on seek/new track), snap
        // smoothers to the initial targets so steady-state starts immediately with zero lag.
        if (!hasProcessedAudio) {
            wobbleWetSmoothed = targetWobbleWet
            svcMakeupSmoothed = targetSvcMakeup
            svcWidthSmoothed = targetSvcWidth
            svcExpanderSmoothed = targetSvcExpander
            svcCenterSmoothed = targetSvcCenter
            svcCrossfeedSmoothed = targetSvcCrossfeed
            svcRoomWetSmoothed = targetSvcRoomWet
            preampSmoothed = preampTargetLinear
            autoEqPreampSmoothed = autoEqPreampLinear
            overdriveSmoothed = targetOverdrive
            bitcrusherSmoothed = targetBitcrusher
            chorusMixSmoothed = targetChorusMix
            stutterDepthSmoothed = targetStutterDepth
            autoPanDepthSmoothed = targetAutoPanDepth
            swapMixSmoothed = targetSwapMix
            monoMixSmoothed = targetMonoMix
            stereoWidthSmoothed = targetStereoWidth
            stereoExpanderSmoothed = targetStereoExpander
            centerFocusSmoothed = targetCenterFocus
            crossfeedSmoothed = targetCrossfeed
            stereoPanSmoothed = targetStereoPan
            delayMixSmoothed = targetDelayMix
            delaySamplesSmoothed = targetDelaySamples
            reverbWetSmoothed = targetReverbWet
            reverbPreDelaySmoothed = targetPreDelaySamples
            compMixSmoothed = targetCompMix
            compMakeupSmoothed = targetCompMakeup
            dedLimWetSmoothed = targetDedLimWet
            maxWetSmoothed = targetMaxWet
            hasProcessedAudio = true
        } else {
            if (delaySamplesSmoothed < 0f) delaySamplesSmoothed = targetDelaySamples
            if (reverbPreDelaySmoothed < 0f) reverbPreDelaySmoothed = targetPreDelaySamples
        }

        val fxSmoothCoeff = (1.0 - exp(-1.0 / (0.015 * sr))).toFloat()
        val delayTimeGlideCoeff = (1.0 - exp(-1.0 / (0.030 * sr))).toFloat()
        val spaceFadeStep = (1.0 / (0.015 * sr)).toFloat()

        val preampSmoothCoeff = 1.0 - exp(-1.0 / (0.014 * sr))
        val usePreamp = abs(preampTargetLinear - 1.0) > 0.0002 || abs(preampSmoothed - 1.0) > 0.0002
        val useAutoPreamp = abs(autoEqPreampLinear - 1.0) > 0.0002 || abs(autoEqPreampSmoothed - 1.0) > 0.0002
        val autoCount = activeAutoCount
        val eqCount = activeEqCount
        val useBassShelf = bassShelf.active
        val useTrebleShelf = trebleShelf.active
        val useSubSonicGuard = subSonicGuard.active
        val useSweep = sweepFilter.active

        val useWobble = targetWobbleWet > 0.0005f || wobbleWetSmoothed > 0.0005f
        val useCrackle = runCreativeFx && p.vinylCrackle > 0.005f
        val useOverdrive = targetOverdrive > 0.0005f || overdriveSmoothed > 0.0005f
        val useCrush = targetBitcrusher > 0.0005f || bitcrusherSmoothed > 0.0005f
        val useChorus = targetChorusMix > 0.0005f || chorusMixSmoothed > 0.0005f
        val useStutter = targetStutterDepth > 0.0005f || stutterDepthSmoothed > 0.0005f
        val useAutoPan = targetAutoPanDepth > 0.0005f || autoPanDepthSmoothed > 0.0005f
        val useSwap = targetSwapMix > 0.0005f || swapMixSmoothed > 0.0005f
        val useMono = targetMonoMix > 0.0005f || monoMixSmoothed > 0.0005f
        val useWidth = abs(targetStereoWidth - 1f) > 0.001f || abs(stereoWidthSmoothed - 1f) > 0.001f
        val useStereoX = targetStereoExpander > 0.0005f || stereoExpanderSmoothed > 0.0005f
        val useCenterFocus = abs(targetCenterFocus - 1f) > 0.0005f || abs(centerFocusSmoothed - 1f) > 0.0005f
        val useMonoBass = runCreativeFx && !p.monoDownmix && (p.monoBassHz >= 50f || (useStereoX && p.monoBassHz < 1f))
        val useCrossfeed = targetCrossfeed > 0.0005f || crossfeedSmoothed > 0.0005f
        val useStaticPan = abs(targetStereoPan) > 0.001f || abs(stereoPanSmoothed) > 0.001f
        val use8d = (runCreativeFx && p.spatial8d) || orbitWetSmoothed > 0.0005f
        val useDelay = targetDelayMix > 0.0005f || delayMixSmoothed > 0.0005f
        val useReverb = targetReverbWet > 0.0005f || reverbWetSmoothed > 0.0005f
        val useComp = targetCompMix > 0.0005f || compMixSmoothed > 0.0005f
        val useDedicatedLimiter = targetDedLimWet > 0.0005f || dedLimWetSmoothed > 0.0005f
        val useVolumeMaximizer = targetMaxWet > 0.0005f || maxWetSmoothed > 0.0005f || maxBoostSmoothed > 1.0005f

        val useSvcFilters = !skipKotlinAudioServiceStage &&
            (activeSvcCount > 0 || abs(targetSvcMakeup - 1f) > 0.0005f || abs(svcMakeupSmoothed - 1f) > 0.0005f)
        val useSvcStage = !skipKotlinAudioServiceStage && (
            abs(targetSvcWidth - 1f) > 0.002f || abs(svcWidthSmoothed - 1f) > 0.002f ||
                targetSvcExpander > 0.0005f || svcExpanderSmoothed > 0.0005f ||
                abs(targetSvcCenter - 1f) > 0.001f || abs(svcCenterSmoothed - 1f) > 0.001f ||
                (runCreativeFx && svcMonoBassHz >= 50f)
            )
        val useSvcCf = !skipKotlinAudioServiceStage && (targetSvcCrossfeed > 0.0005f || svcCrossfeedSmoothed > 0.0005f)
        val useSvcRoom = !skipKotlinAudioServiceStage && (targetSvcRoomWet > 0.0005f || svcRoomWetSmoothed > 0.0005f)
        val runAudioService = useSvcFilters || useSvcStage || useSvcCf || useSvcRoom

        val runEqBlock = usePreamp || autoCount > 0 || useAutoPreamp || useBassShelf ||
            useTrebleShelf || useSubSonicGuard || eqCount > 0 || useSweep ||
            (runCreativeFx && p.autoIspHeadroom) || abs(ispHeadroomSmoothed - 1.0) > 0.0002

        val hasPostEqCreative = useOverdrive || useCrush || useChorus || useStutter || useAutoPan ||
            useSwap || useMono || useMonoBass || useWidth || useStereoX || useCenterFocus ||
            useCrossfeed || useStaticPan || use8d || useDelay || useReverb || useComp

        val completelySettledNeutral = p.isCompletelyNeutral &&
            !useWobble && !useCrackle && !runAudioService && !runEqBlock &&
            !hasPostEqCreative && !useDedicatedLimiter && !useVolumeMaximizer

        if (completelySettledNeutral) {
            audioSettledNeutral = true
            orbitWetSmoothed = 0f
            preampSmoothed = 1.0
            autoEqPreampSmoothed = 1.0
            dedicatedLimGain = 1f
            dedicatedLimSlowGain = 1f
            dedLimHoldCounter = 0
            lastGainReductionDb = 0f
            lastLimiterGainReductionDb = 0f
            return
        }
        audioSettledNeutral = false

        val dedicatedLimCeiling = 10.0.pow(p.limiterThresholdDb.coerceIn(-12f, 0f) / 20.0).toFloat()
        val dedicatedLimTpGate = dedicatedLimCeiling * 0.45f
        // Bass-safe 26 ms hold (> half-cycle of 20 Hz) + program-dependent dual release eliminates 20–60 Hz buzz
        val dedicatedLimFastRelCoeff = exp(-1.0 / (0.075 * sr)).toFloat()
        val dedicatedLimSlowRelCoeff = exp(-1.0 / (0.160 * sr)).toFloat()
        val dedicatedLimHoldSamples = max(1, (0.026 * sr).roundToInt())
        val lrG = tan(PI * 160.0 / sr)
        val bassGuardXoverCoeff = (lrG / (1.0 + lrG)).toFloat().coerceIn(0.001f, 0.45f)
        val bassGuardRelCoeff = exp(-1.0 / (0.180 * sr)).toFloat()
        val bassGuardHoldSamples = max(1, (0.032 * sr).roundToInt())
        val dedDequeCap = dedLimPeakIdx.size
        val effectiveMonoBassHz = if (p.monoBassHz >= 50f) p.monoBassHz.coerceIn(50f, 300f) else 115f
        val monoBassCoeff = (1.0 - exp(-TWO_PI * effectiveMonoBassHz.toDouble() / sr)).toFloat().coerceIn(0.001f, 0.45f)
        val bs2b = resolveBs2bSpec(p.crossfeedPreset)
        val cfLpCoeff = (1.0 - exp(-TWO_PI * bs2b.cutoffHz / sr)).toFloat().coerceIn(0.005f, 0.5f)
        val cfDelaySamples = (bs2b.delaySec * sr).toFloat().coerceIn(2f, (cfBufL.size - 2).toFloat())
        val cfFeedScale = bs2b.feedScale.toFloat()
        val cfDryAttenScale = bs2b.dryAttenScale.toFloat()
        val targetIspGain = if (runCreativeFx && p.autoIspHeadroom) 0.7079457843841379 else 1.0

        // --- Stage 1: Tape Wobble & Vinyl Crackle (clickless dry/wet blend) ---
        if (useWobble || useCrackle) {
            val wobbleBaseSamples = (0.006 * sr).toFloat()
            val wobbleDepthSamples = (p.tapeWobble * 0.0042 * sr).toFloat()
            var k = 0
            while (k < frameCount) {
                val idx = k shl 1
                var l = safeSample(interleaved[idx])
                var r = safeSample(interleaved[idx + 1])
                if (useWobble) {
                    wobbleWetSmoothed += (targetWobbleWet - wobbleWetSmoothed) * fxSmoothCoeff
                    if (targetWobbleWet == 0f && wobbleWetSmoothed < 0.0004f) wobbleWetSmoothed = 0f
                    wobbleBufL[wobbleWrite] = l
                    wobbleBufR[wobbleWrite] = r
                    val mod = (sin(wobblePhaseSlow) * 0.72 + sin(wobblePhaseFast) * 0.28).toFloat()
                    val dSamples = wobbleBaseSamples + mod * wobbleDepthSamples
                    val wL = readFractional(wobbleBufL, wobbleWrite, dSamples)
                    val wR = readFractional(wobbleBufR, wobbleWrite, dSamples + 0.6f)
                    if (++wobbleWrite >= wobbleBufL.size) wobbleWrite = 0
                    wobblePhaseSlow += TWO_PI * 0.55 * invSr
                    wobblePhaseFast += TWO_PI * 6.10 * invSr
                    if (wobblePhaseSlow > TWO_PI) wobblePhaseSlow -= TWO_PI
                    if (wobblePhaseFast > TWO_PI) wobblePhaseFast -= TWO_PI
                    val ww = wobbleWetSmoothed
                    l += (wL - l) * ww
                    r += (wR - r) * ww
                }
                if (useCrackle) {
                    val white = nextRandUnit() * 2f - 1f
                    vinylPink = 0.965f * vinylPink + 0.035f * white
                    val hiss = vinylPink * p.vinylCrackle * 0.032f
                    val popTrigger = nextRandUnit()
                    val threshold = 0.99935f - p.vinylCrackle * 0.0016f
                    if (popTrigger > threshold) {
                        val burst = (nextRandUnit() * 0.30f + 0.10f) * p.vinylCrackle
                        if (nextRandUnit() > 0.5f) vinylPopEnvL += burst else vinylPopEnvR += burst
                    }
                    val popL = vinylPopEnvL * (nextRandUnit() * 2f - 1f)
                    val popR = vinylPopEnvR * (nextRandUnit() * 2f - 1f)
                    vinylPopEnvL *= 0.84f
                    vinylPopEnvR *= 0.84f
                    l += hiss + popL
                    r += hiss + popR
                }
                interleaved[idx] = l
                interleaved[idx + 1] = r
                k++
            }
        }

        // --- Stage 1B: Pre-EQ Audio Services (Spatial Audio Engine + Dolby OptiView) ---
        // Runs strictly BEFORE the Equaliser so EQ shapes the already-staged signal.
        // Skipped when native C++ `libskift_spatial_dsp.so` already ran Stage 1B.
        if (runAudioService) {
            // 1B-A: 64-bit acoustic voicing & HRTF / OptiView filter bank
            if (useSvcFilters) {
                if (workL64.size < frameCount) {
                    workL64 = DoubleArray(frameCount)
                    workR64 = DoubleArray(frameCount)
                }
                val bL = workL64
                val bR = workR64
                var mk = svcMakeupSmoothed
                var k = 0
                while (k < frameCount) {
                    val idx = k shl 1
                    mk += (targetSvcMakeup - mk) * fxSmoothCoeff
                    val mD = mk.toDouble()
                    bL[k] = safeSample(interleaved[idx]).toDouble() * mD
                    bR[k] = safeSample(interleaved[idx + 1]).toDouble() * mD
                    k++
                }
                if (abs(targetSvcMakeup - mk) < 0.0003f) mk = targetSvcMakeup
                svcMakeupSmoothed = mk
                var fIdx = 0
                while (fIdx < activeSvcCount) {
                    svcFilters[activeSvcSlots[fIdx]].processBlock64(bL, bR, frameCount)
                    fIdx++
                }
                k = 0
                while (k < frameCount) {
                    val idx = k shl 1
                    interleaved[idx] = bL[k].toFloat()
                    interleaved[idx + 1] = bR[k].toFloat()
                    k++
                }
            }

            // 1B-B: Pre-EQ Spatial Stage (Bass-safe M/S + Allpass Decorrelation + ITD Crossfeed + 4-Line Room/Height FDN)
            if (useSvcStage || useSvcCf || useSvcRoom) {
                val mbHz = if (svcMonoBassHz >= 50f) svcMonoBassHz.toDouble() else 105.0
                val mbCoeff = (1.0 - exp(-TWO_PI * mbHz / sr)).toFloat().coerceIn(0.001f, 0.45f)
                val cfLpC = (1.0 - exp(-TWO_PI * 740.0 / sr)).toFloat().coerceIn(0.005f, 0.5f)
                val cfDel = ((svcCrossfeedMs * 0.001) * sr).toFloat().coerceIn(2f, (svcCfBufL.size - 2).toFloat())
                val erScale = (sr / 1000.0).toFloat()
                val erMax = (svcRoomBufL.size - 2).toFloat()
                val decay = svcRoomDecay
                val dampC = svcFdnDampCoeff
                val hLift = svcHeightLift
                val srScale = sr / 48000.0

                var k = 0
                while (k < frameCount) {
                    val idx = k shl 1
                    var l = safeSample(interleaved[idx])
                    var r = safeSample(interleaved[idx + 1])

                    if (useSvcStage) {
                        svcWidthSmoothed += (targetSvcWidth - svcWidthSmoothed) * fxSmoothCoeff
                        svcExpanderSmoothed += (targetSvcExpander - svcExpanderSmoothed) * fxSmoothCoeff
                        svcCenterSmoothed += (targetSvcCenter - svcCenterSmoothed) * fxSmoothCoeff
                        val expAmt = svcExpanderSmoothed
                        val wTotal = (svcWidthSmoothed + expAmt * 0.55f).coerceIn(0.5f, 2.3f)
                        val cGain = svcCenterSmoothed
                        var mid = 0.5f * (l + r) * cGain
                        var side = 0.5f * (l - r)
                        if (svcMonoBassHz >= 50f || expAmt > 0.005f) {
                            svcMonoLp1 = safeSample(svcMonoLp1 + (side - svcMonoLp1) * mbCoeff)
                            val hp1 = side - svcMonoLp1
                            svcMonoLp2 = safeSample(svcMonoLp2 + (hp1 - svcMonoLp2) * mbCoeff)
                            side = hp1 - svcMonoLp2
                        }
                        side *= wTotal
                        if (expAmt > 0.0005f) {
                            svcMidHpLp = safeSample(svcMidHpLp + (mid - svcMidHpLp) * mbCoeff)
                            val midHi = mid - svcMidHpLp
                            val diff = svcApSide2.process(
                                svcApSide1.process(side + midHi * (0.20f * expAmt), 0.50f),
                                0.45f,
                            )
                            side += diff * (0.36f * expAmt)
                            val norm = 1f / (1f + 0.14f * expAmt)
                            mid *= norm
                            side *= norm
                        }
                        l = mid + side
                        r = mid - side
                    }

                    if (useSvcCf) {
                        svcCrossfeedSmoothed += (targetSvcCrossfeed - svcCrossfeedSmoothed) * fxSmoothCoeff
                        val cfFeed = svcCrossfeedSmoothed * 0.40f
                        val cfDry = 1f - cfFeed * 0.30f
                        svcCfBufL[svcCfWrite] = l
                        svcCfBufR[svcCfWrite] = r
                        val dL = readFractional(svcCfBufL, svcCfWrite, cfDel)
                        val dR = readFractional(svcCfBufR, svcCfWrite, cfDel)
                        if (++svcCfWrite >= svcCfBufL.size) svcCfWrite = 0
                        svcCfLpL = safeSample(svcCfLpL + (dL - svcCfLpL) * cfLpC)
                        svcCfLpR = safeSample(svcCfLpR + (dR - svcCfLpR) * cfLpC)
                        l = l * cfDry + svcCfLpR * cfFeed
                        r = r * cfDry + svcCfLpL * cfFeed
                    }

                    if (useSvcRoom) {
                        svcRoomWetSmoothed += (targetSvcRoomWet - svcRoomWetSmoothed) * fxSmoothCoeff
                        if (pendingSvcRoomScale > 0.0) {
                            svcRoomFade = max(0f, svcRoomFade - spaceFadeStep)
                            if (svcRoomFade <= 0.0005f) {
                                svcRoomScale = pendingSvcRoomScale
                                pendingSvcRoomScale = -1.0
                                svcRoomBufL.fill(0f)
                                svcRoomBufR.fill(0f)
                                svcRoomWrite = 0
                                for (j in 0 until 4) {
                                    val cap = svcFdnBufs[j].size
                                    svcFdnLen[j] = (SVC_FDN_BASE_48K[j] * svcRoomScale * srScale)
                                        .roundToInt()
                                        .coerceIn(64, cap - 1)
                                    svcFdnBufs[j].fill(0f)
                                    svcFdnIdx[j] = 0
                                    svcFdnLp[j] = 0f
                                }
                            }
                        } else if (svcRoomFade < 1f) {
                            svcRoomFade = min(1f, svcRoomFade + spaceFadeStep)
                        }
                        val roomWet = svcRoomWetSmoothed * svcRoomFade
                        val roomDry = 1f - roomWet * 0.22f
                        svcRoomBufL[svcRoomWrite] = l
                        svcRoomBufR[svcRoomWrite] = r
                        var erL = 0f
                        var erR = 0f
                        var t = 0
                        while (t < 4) {
                            val tapL = (SVC_ER_TAPS_MS_L[t] * erScale).coerceIn(2f, erMax)
                            val tapR = (SVC_ER_TAPS_MS_R[t] * erScale).coerceIn(2f, erMax)
                            val g = SVC_ER_GAINS[t]
                            val sL = readFractional(svcRoomBufL, svcRoomWrite, tapL)
                            val sR = readFractional(svcRoomBufR, svcRoomWrite, tapR)
                            erL += (sL + sR * hLift) * g
                            erR += (sR + sL * hLift) * g
                            t++
                        }
                        if (++svcRoomWrite >= svcRoomBufL.size) svcRoomWrite = 0

                        // 4-line Householder/Hadamard diffuser for resonant room depth
                        val y0 = svcFdnBufs[0][svcFdnIdx[0]]
                        val y1 = svcFdnBufs[1][svcFdnIdx[1]]
                        val y2 = svcFdnBufs[2][svcFdnIdx[2]]
                        val y3 = svcFdnBufs[3][svcFdnIdx[3]]
                        val sum = 0.5f * (y0 + y1 + y2 + y3)
                        val m0 = safeSample((sum - y0) * decay)
                        val m1 = safeSample((sum - y1) * decay)
                        val m2 = safeSample((sum - y2) * decay)
                        val m3 = safeSample((sum - y3) * decay)
                        svcFdnLp[0] = safeSample(svcFdnLp[0] + (m0 - svcFdnLp[0]) * dampC)
                        svcFdnLp[1] = safeSample(svcFdnLp[1] + (m1 - svcFdnLp[1]) * dampC)
                        svcFdnLp[2] = safeSample(svcFdnLp[2] + (m2 - svcFdnLp[2]) * dampC)
                        svcFdnLp[3] = safeSample(svcFdnLp[3] + (m3 - svcFdnLp[3]) * dampC)

                        val injL = (l * 0.5f + erL * 0.35f) * 0.45f
                        val injR = (r * 0.5f + erR * 0.35f) * 0.45f
                        svcFdnBufs[0][svcFdnIdx[0]] = safeSample(svcFdnLp[0] + injL)
                        svcFdnBufs[1][svcFdnIdx[1]] = safeSample(svcFdnLp[1] + injR)
                        svcFdnBufs[2][svcFdnIdx[2]] = safeSample(svcFdnLp[2] + (injL - injR) * 0.7071f)
                        svcFdnBufs[3][svcFdnIdx[3]] = safeSample(svcFdnLp[3] + (injL + injR) * 0.7071f)
                        for (j in 0 until 4) {
                            var ni = svcFdnIdx[j] + 1
                            if (ni >= svcFdnLen[j]) ni = 0
                            svcFdnIdx[j] = ni
                        }
                        val tailL = (y0 + y2 * 0.7f - y3 * 0.35f) * 0.42f + erL * 0.48f
                        val tailR = (y1 - y2 * 0.7f + y3 * 0.35f) * 0.42f + erR * 0.48f
                        l = l * roomDry + tailL * roomWet
                        r = r * roomDry + tailR * roomWet
                    }

                    // Preserve full float32 headroom into Preamp / AutoEQ / EQ / Look-Ahead Limiter
                    interleaved[idx] = safeSample(l)
                    interleaved[idx + 1] = safeSample(r)
                    k++
                }
                if (targetSvcRoomWet == 0f && svcRoomWetSmoothed < 0.0005f) {
                    svcRoomWetSmoothed = 0f
                    svcRoomBufL.fill(0f)
                    svcRoomBufR.fill(0f)
                    svcRoomWrite = 0
                    for (j in 0 until 4) {
                        svcFdnBufs[j].fill(0f)
                        svcFdnIdx[j] = 0
                        svcFdnLp[j] = 0f
                    }
                }
                if (abs(targetSvcWidth - svcWidthSmoothed) < 0.0005f) svcWidthSmoothed = targetSvcWidth
                if (targetSvcExpander == 0f && svcExpanderSmoothed < 0.0004f) svcExpanderSmoothed = 0f
                if (abs(targetSvcCenter - svcCenterSmoothed) < 0.0004f) svcCenterSmoothed = targetSvcCenter
                if (targetSvcCrossfeed == 0f && svcCrossfeedSmoothed < 0.0004f) svcCrossfeedSmoothed = 0f
            }
        }

        // --- Stages 2–5: Band-Outer 64-Bit Register-Hot Preamp, AutoEQ, Tone, 32-Band EQ & Sweep ---
        if (runEqBlock) {
            if (workL64.size < frameCount) {
                workL64 = DoubleArray(frameCount)
                workR64 = DoubleArray(frameCount)
            }
            val bL = workL64
            val bR = workR64

            val useIsp = abs(targetIspGain - 1.0) > 0.0002 || abs(ispHeadroomSmoothed - 1.0) > 0.0002
            // Unpack float32 interleaved -> double64 planar (plus smooth preamp, AutoEQ preamp & ISP headroom)
            if (usePreamp || useAutoPreamp || useIsp) {
                var pre = preampSmoothed
                val target = preampTargetLinear
                var autoPre = autoEqPreampSmoothed
                val autoTarget = autoEqPreampLinear
                var isp = ispHeadroomSmoothed
                var k = 0
                while (k < frameCount) {
                    val idx = k shl 1
                    pre += (target - pre) * preampSmoothCoeff
                    autoPre += (autoTarget - autoPre) * preampSmoothCoeff
                    isp += (targetIspGain - isp) * preampSmoothCoeff
                    val g = pre * autoPre * isp
                    bL[k] = safeSample(interleaved[idx]).toDouble() * g
                    bR[k] = safeSample(interleaved[idx + 1]).toDouble() * g
                    k++
                }
                if (abs(target - pre) < 0.0001) pre = target
                if (abs(autoTarget - autoPre) < 0.0001) autoPre = autoTarget
                if (abs(targetIspGain - isp) < 0.0001) isp = targetIspGain
                preampSmoothed = pre
                autoEqPreampSmoothed = autoPre
                ispHeadroomSmoothed = isp
            } else {
                var k = 0
                while (k < frameCount) {
                    val idx = k shl 1
                    bL[k] = safeSample(interleaved[idx]).toDouble()
                    bR[k] = safeSample(interleaved[idx + 1]).toDouble()
                    k++
                }
            }

            // 2B. AutoEQ (band-outer register-hot 64-bit biquads)
            var b = 0
            while (b < autoCount) {
                autoEqFilters[activeAutoSlots[b]].processBlock64(bL, bR, frameCount)
                b++
            }

            // 3. Tone Shaper (Bass & Treble shelves)
            if (useBassShelf) bassShelf.processBlock64(bL, bR, frameCount)
            if (useTrebleShelf) trebleShelf.processBlock64(bL, bR, frameCount)

            // 4. 32-Band Graphic / Parametric EQ Bank (band-outer register-hot 64-bit biquads)
            b = 0
            while (b < eqCount) {
                eqBankFilters[activeEqSlots[b]].processBlock64(bL, bR, frameCount)
                b++
            }

            // 4B. 20 Hz Sub-Sonic DC/Excursion Guard (only active during heavy bass boost)
            if (useSubSonicGuard) subSonicGuard.processBlock64(bL, bR, frameCount)

            // 5. Sweep Filter
            if (useSweep) sweepFilter.processBlock64(bL, bR, frameCount)

            // Pack double64 planar -> float32 interleaved
            var k = 0
            while (k < frameCount) {
                val idx = k shl 1
                interleaved[idx] = bL[k].toFloat()
                interleaved[idx + 1] = bR[k].toFloat()
                k++
            }

            // Compact active biquad slot lists after ramp-to-passthrough completes
            if (p.isBypassed || !p.eqEnabled) {
                var nextAuto = 0
                for (s in 0 until activeAutoCount) {
                    val slot = activeAutoSlots[s]
                    if (autoEqFilters[slot].active) activeAutoSlots[nextAuto++] = slot
                }
                activeAutoCount = nextAuto
                var nextEq = 0
                for (s in 0 until activeEqCount) {
                    val slot = activeEqSlots[s]
                    if (eqBankFilters[slot].active) activeEqSlots[nextEq++] = slot
                }
                activeEqCount = nextEq
            }
            if (!skipKotlinAudioServiceStage && activeSvcCount > 0 && (p.isBypassed || (p.spatialAudioService == "off" && !p.dolbyOptiView))) {
                var nextSvc = 0
                for (s in 0 until activeSvcCount) {
                    val slot = activeSvcSlots[s]
                    if (svcFilters[slot].active) activeSvcSlots[nextSvc++] = slot
                }
                activeSvcCount = nextSvc
            }
        }

        // Fast-path check: when ONLY EQ/Tone/AutoEQ + Limiter are active (no creative time-domain FX),
        // skip all 11 creative stages completely to minimize CPU load on low-end backgrounded devices!
        var minLimGain = 1f
        var minMaxGain = 1f
        var peakGrDb = 0f

        if (!hasPostEqCreative && !useVolumeMaximizer) {
            if (useDedicatedLimiter) {
                var i = 0
                while (i < frameCount) {
                    val idx = i shl 1
                    val dryL = safeSample(interleaved[idx])
                    val dryR = safeSample(interleaved[idx + 1])
                    dedLimWetSmoothed += (targetDedLimWet - dedLimWetSmoothed) * fxSmoothCoeff
                    val appliedLimGain = stepDedicatedLimiter(
                        inL = dryL,
                        inR = dryR,
                        ceiling = dedicatedLimCeiling,
                        tpGate = dedicatedLimTpGate,
                        fastRelCoeff = dedicatedLimFastRelCoeff,
                        slowRelCoeff = dedicatedLimSlowRelCoeff,
                        holdSamples = dedicatedLimHoldSamples,
                        bassXoverCoeff = bassGuardXoverCoeff,
                        bassRelCoeff = bassGuardRelCoeff,
                        bassHoldSamples = bassGuardHoldSamples,
                        dequeCap = dedDequeCap,
                    )
                    if (appliedLimGain < minLimGain) minLimGain = appliedLimGain
                    val wLim = dedLimWetSmoothed
                    interleaved[idx] = softLimit(dryL + (dedLimOutL - dryL) * wLim)
                    interleaved[idx + 1] = softLimit(dryR + (dedLimOutR - dryR) * wLim)
                    i++
                }
                if (targetDedLimWet == 0f && dedLimWetSmoothed < 0.0004f) dedLimWetSmoothed = 0f
                else if (targetDedLimWet == 1f && dedLimWetSmoothed > 0.9996f) dedLimWetSmoothed = 1f
            } else {
                var i = 0
                val nSamples = frameCount shl 1
                while (i < nSamples) {
                    interleaved[i] = softLimit(interleaved[i])
                    i++
                }
            }
            lastGainReductionDb = 0f
            lastLimiterGainReductionDb = if (minLimGain < 0.999f) {
                (-20.0 * log10(max(minLimGain.toDouble(), 1e-4))).toFloat()
            } else {
                0f
            }
            return
        }

        val maxTargetBoost = p.volumeBoost.coerceIn(1f, 2f)
        val maxBoostSmoothCoeff = (1.0 - exp(-1.0 / (0.018 * sr))).toFloat()
        val maxXoverCoeff = (1.0 - exp(-TWO_PI * 180.0 / sr)).toFloat().coerceIn(0.001f, 0.45f)
        val maxLowAtkCoeff = exp(-1.0 / (0.0030 * sr)).toFloat()
        val maxLowRelCoeff = exp(-1.0 / (0.045 * sr)).toFloat()
        val maxHighAtkCoeff = exp(-1.0 / (0.0020 * sr)).toFloat()
        val maxHighRelCoeff = exp(-1.0 / (0.032 * sr)).toFloat()
        val maxLimAtkCoeff = exp(-1.0 / (0.00080 * sr)).toFloat()
        val maxLimRelCoeff = exp(-1.0 / (0.032 * sr)).toFloat()
        val dequeCap = maxPeakIdx.size

        val driveAmt = 1f + 13f * p.overdrive.toDouble().pow(1.35).toFloat()
        val driveInvNorm = 1f / tanh(driveAmt.toDouble()).toFloat()

        val crushHoldStep = 1f + p.bitcrusher * 19f
        val crushLevels = 2.0.pow(16.0 - p.bitcrusher * 12.2).toFloat()
        val crushInvLevels = 1f / crushLevels

        val chorusBaseSamples = (0.011 * sr).toFloat()
        val chorusDepthSamples = (0.005 * sr).toFloat()
        val chorusInc = TWO_PI * p.chorusRateHz * invSr

        val stutterInc = p.stutterRateHz * invSr
        val stutterSmoothCoeff = (1.0 - exp(-1.0 / (0.0025 * sr))).toFloat()
        val autoPanInc = TWO_PI * p.autoPanRateHz * invSr
        val orbitSpeedCoeff = 1.0 - exp(-1.0 / (0.060 * sr))
        val orbitMusicMultCoeff = 1.0 - exp(-1.0 / (0.450 * sr))
        val orbitFastAtkCoeff = (1.0 - exp(-1.0 / (0.018 * sr))).toFloat()
        val orbitFastRelCoeff = (1.0 - exp(-1.0 / (0.160 * sr))).toFloat()
        val orbitMidAtkCoeff = (1.0 - exp(-1.0 / (0.250 * sr))).toFloat()
        val orbitMidRelCoeff = (1.0 - exp(-1.0 / (0.700 * sr))).toFloat()
        val orbitSlowRefCoeff = (1.0 - exp(-1.0 / (10.0 * sr))).toFloat()
        val orbitGrooveAtkCoeff = (1.0 - exp(-1.0 / (0.550 * sr))).toFloat()
        val orbitGrooveRelCoeff = (1.0 - exp(-1.0 / (1.600 * sr))).toFloat()
        val orbitDepthCoeff = (1.0 - exp(-1.0 / (0.350 * sr))).toFloat()
        val orbitWetCoeff = (1.0 - exp(-1.0 / (0.020 * sr))).toFloat()
        val orbitBassCoeff = (1.0 - exp(-TWO_PI * 135.0 / sr)).toFloat().coerceIn(0.001f, 0.45f)
        val maxItdSamples = (0.000520 * sr).toFloat()
        val itdBaseDelay = maxItdSamples * 0.5f + 4.0f
        val hsK = (2.0 * sr / (TWO_PI * 1100.0)).toFloat()
        val hsInvDenom = 1f / (1f + hsK)
        val hsA1 = (1f - hsK) * hsInvDenom
        val rearLpCoeff = (1.0 - exp(-TWO_PI * 5800.0 / sr)).toFloat()
        val orbitErLpCoeff = (1.0 - exp(-TWO_PI * 7800.0 / sr)).toFloat()
        val orbitErLen = orbitErBufL.size
        val erTapOpp1 = (0.0113 * sr).roundToInt().coerceIn(1, orbitErLen - 2)
        val erTapOpp2 = (0.0217 * sr).roundToInt().coerceIn(1, orbitErLen - 2)
        val erTapSame1 = (0.0169 * sr).roundToInt().coerceIn(1, orbitErLen - 2)
        val erTapSame2 = (0.0311 * sr).roundToInt().coerceIn(1, orbitErLen - 2)

        val delayLpCoeff = (1.0 - exp(-TWO_PI * p.delayToneHz.coerceIn(400f, (sr * 0.44).toFloat()) / sr)).toFloat()

        var isReverseSpace = activeReverbSpace == "reverse"
        var erScale = when (activeReverbSpace) {
            "room" -> 0.55f
            "cathedral" -> 1.45f
            "plate" -> 0.70f
            "reverse" -> 1.0f
            else -> 1.0f
        }

        val compAttackCoeff = exp(-1.0 / (p.compAttackMs * 0.001 * sr)).toFloat()
        val compReleaseCoeff = exp(-1.0 / (p.compReleaseMs * 0.001 * sr)).toFloat()

        var i = 0
        while (i < frameCount) {
            val idx = i shl 1
            var l = safeSample(interleaved[idx])
            var r = safeSample(interleaved[idx + 1])

            // --- 6. Saturation (Overdrive), Bitcrusher & Stereo Chorus ---
            if (useOverdrive) {
                overdriveSmoothed += (targetOverdrive - overdriveSmoothed) * fxSmoothCoeff
                val od = overdriveSmoothed
                if (od > 0.0005f) {
                    val satL = (tanh(((l + 0.06f * od) * driveAmt).toDouble()).toFloat() -
                        tanh((0.06f * od * driveAmt).toDouble()).toFloat()) * driveInvNorm
                    val satR = (tanh(((r + 0.06f * od) * driveAmt).toDouble()).toFloat() -
                        tanh((0.06f * od * driveAmt).toDouble()).toFloat()) * driveInvNorm
                    l += (satL - l) * od
                    r += (satR - r) * od
                }
            }

            if (useCrush) {
                bitcrusherSmoothed += (targetBitcrusher - bitcrusherSmoothed) * fxSmoothCoeff
                val bc = bitcrusherSmoothed
                crushCounter += 1f
                if (crushCounter >= crushHoldStep) {
                    crushCounter -= crushHoldStep
                    crushHoldL = (l * crushLevels).roundToInt() * crushInvLevels
                    crushHoldR = (r * crushLevels).roundToInt() * crushInvLevels
                }
                val mix = min(1f, bc * 1.15f)
                l += (crushHoldL - l) * mix
                r += (crushHoldR - r) * mix
            }

            if (useChorus) {
                chorusMixSmoothed += (targetChorusMix - chorusMixSmoothed) * fxSmoothCoeff
                chorusBufL[chorusWrite] = l
                chorusBufR[chorusWrite] = r
                val dL = chorusBaseSamples + sin(chorusPhase).toFloat() * chorusDepthSamples
                val dR = chorusBaseSamples + cos(chorusPhase).toFloat() * chorusDepthSamples
                val wetL = readFractional(chorusBufL, chorusWrite, dL)
                val wetR = readFractional(chorusBufR, chorusWrite, dR)
                if (++chorusWrite >= chorusBufL.size) chorusWrite = 0
                chorusPhase += chorusInc
                if (chorusPhase > TWO_PI) chorusPhase -= TWO_PI
                val cm = chorusMixSmoothed
                l = l * (1f - 0.35f * cm) + wetL * (0.65f * cm)
                r = r * (1f - 0.35f * cm) + wetR * (0.65f * cm)
            }

            // --- 7. Stutter Gate & Auto-Pan ---
            if (useStutter) {
                stutterDepthSmoothed += (targetStutterDepth - stutterDepthSmoothed) * fxSmoothCoeff
                val sd = stutterDepthSmoothed
                val ph = stutterPhase
                val rawGate = when (p.stutterShape) {
                    "saw" -> {
                        val inv = 1.0 - ph
                        (inv * inv).toFloat()
                    }
                    "sine" -> {
                        // Syncopated musical groove pulse
                        val s = 0.5 + 0.35 * sin(TWO_PI * ph) + 0.15 * sin(TWO_PI * 2.0 * ph + 0.6)
                        s.toFloat().coerceIn(0f, 1f)
                    }
                    else -> if (ph < 0.5) 1f else 0f // 1/16 square gate
                }
                stutterEnvSmoothed += (rawGate - stutterEnvSmoothed) * stutterSmoothCoeff
                val gain = (1f - sd) + sd * stutterEnvSmoothed
                l *= gain
                r *= gain
                stutterPhase += stutterInc
                if (stutterPhase >= 1.0) stutterPhase -= 1.0
            }

            if (useAutoPan) {
                autoPanDepthSmoothed += (targetAutoPanDepth - autoPanDepthSmoothed) * fxSmoothCoeff
                val panPos = (sin(autoPanPhase) * autoPanDepthSmoothed).toFloat().coerceIn(-1f, 1f)
                val angle = (panPos + 1f) * 0.25 * PI
                val gL = (cos(angle) * 1.4142135).toFloat()
                val gR = (sin(angle) * 1.4142135).toFloat()
                l *= gL
                r *= gR
                autoPanPhase += autoPanInc
                if (autoPanPhase > TWO_PI) autoPanPhase -= TWO_PI
            }

            // --- 8. Smart Mono, Bass-Safe StereoX Pro Expander, Center Focus, BS2B Crossfeed & Binaural 8D ---
            if (useSwap) {
                swapMixSmoothed += (targetSwapMix - swapMixSmoothed) * fxSmoothCoeff
                val sw = swapMixSmoothed
                val origL = l
                val origR = r
                l = origL + (origR - origL) * sw
                r = origR + (origL - origR) * sw
            }

            if (useMono || useMonoBass || useWidth || useStereoX || useCenterFocus) {
                if (useMono) {
                    monoMixSmoothed += (targetMonoMix - monoMixSmoothed) * fxSmoothCoeff
                }
                val stereoOutL: Float
                val stereoOutR: Float
                if (useMonoBass || useWidth || useStereoX || useCenterFocus) {
                    stereoWidthSmoothed += (targetStereoWidth - stereoWidthSmoothed) * fxSmoothCoeff
                    stereoExpanderSmoothed += (targetStereoExpander - stereoExpanderSmoothed) * fxSmoothCoeff
                    centerFocusSmoothed += (targetCenterFocus - centerFocusSmoothed) * fxSmoothCoeff
                    var mid = 0.5f * (l + r) * centerFocusSmoothed
                    var side = 0.5f * (l - r)
                    if (useMonoBass) {
                        // Studio M/S Mono Maker: 2-stage 12 dB/oct high-pass on Side channel only.
                        monoBassLp1L = safeSample(monoBassLp1L + (side - monoBassLp1L) * monoBassCoeff)
                        val sideHp1 = side - monoBassLp1L
                        monoBassLp2L = safeSample(monoBassLp2L + (sideHp1 - monoBassLp2L) * monoBassCoeff)
                        side = sideHp1 - monoBassLp2L
                    }
                    val se = stereoExpanderSmoothed
                    val totalWidth = (stereoWidthSmoothed + se * 0.95f).coerceIn(0f, 2.8f)
                    side *= totalWidth
                    if (se > 0.0005f) {
                        monoBassLp1R = safeSample(monoBassLp1R + (mid - monoBassLp1R) * monoBassCoeff)
                        val midHi = mid - monoBassLp1R
                        val diffSide = apSide2.process(
                            apSide1.process(side + midHi * (0.24f * se), 0.52f),
                            0.46f,
                        )
                        side += diffSide * (0.48f * se)
                        val sideGainNorm = 1f / (1f + 0.12f * se)
                        mid *= sideGainNorm
                        side *= sideGainNorm
                    }
                    stereoOutL = mid + side
                    stereoOutR = mid - side
                } else {
                    stereoOutL = l
                    stereoOutR = r
                }

                if (useMono && monoMixSmoothed > 0.0005f) {
                    val mono = when (activeMonoMode) {
                        "left" -> l
                        "right" -> r
                        else -> 0.5f * (l + r)
                    }
                    val mm = monoMixSmoothed
                    l = stereoOutL + (mono - stereoOutL) * mm
                    r = stereoOutR + (mono - stereoOutR) * mm
                } else {
                    l = stereoOutL
                    r = stereoOutR
                }
            }

            if (useCrossfeed) {
                crossfeedSmoothed += (targetCrossfeed - crossfeedSmoothed) * fxSmoothCoeff
                val cfFeedGain = crossfeedSmoothed * cfFeedScale
                val cfDryGain = 1f - cfFeedGain * cfDryAttenScale
                // BS2B Audiophile Headphone Crossfeed (Default / Chu Moy / Jan Meier preset)
                cfBufL[cfWrite] = l
                cfBufR[cfWrite] = r
                val delL = readFractional(cfBufL, cfWrite, cfDelaySamples)
                val delR = readFractional(cfBufR, cfWrite, cfDelaySamples)
                if (++cfWrite >= cfBufL.size) cfWrite = 0
                cfLpL = safeSample(cfLpL + (delL - cfLpL) * cfLpCoeff)
                cfLpR = safeSample(cfLpR + (delR - cfLpR) * cfLpCoeff)
                l = l * cfDryGain + cfLpR * cfFeedGain
                r = r * cfDryGain + cfLpL * cfFeedGain
            }

            if (useStaticPan) {
                stereoPanSmoothed += (targetStereoPan - stereoPanSmoothed) * fxSmoothCoeff
                val angle = (stereoPanSmoothed.coerceIn(-1f, 1f) + 1f) * 0.25 * PI
                l *= (cos(angle) * 1.4142135).toFloat()
                r *= (sin(angle) * 1.4142135).toFloat()
            }

            if (use8d) {
                val dryL = l
                val dryR = r

                // Smooth engagement & base-speed anchor ramps (zero pops on toggle or fader drag)
                val targetWet = if (runCreativeFx && p.spatial8d) 1f else 0f
                orbitWetSmoothed = safeSample(orbitWetSmoothed + (targetWet - orbitWetSmoothed) * orbitWetCoeff)
                if ((!runCreativeFx || !p.spatial8d) && orbitWetSmoothed < 0.0005f) orbitWetSmoothed = 0f
                orbitSpeedSmoothed += (p.orbit8dSpeedHz.toDouble() - orbitSpeedSmoothed) * orbitSpeedCoeff

                val azSin = sin(orbitPhase).toFloat() // -1 = Left, +1 = Right
                val azCos = cos(orbitPhase).toFloat() // +1 = Front, -1 = Rear
                val frontAmt = azCos.coerceIn(0f, 1f)
                val rearAmt = (-azCos).coerceIn(0f, 1f)

                // 1. Phase-coherent 140 Hz Sub-Bass Anchor Split (lo + hi == input exactly)
                orbitBassLpL = safeSample(orbitBassLpL + (l - orbitBassLpL) * orbitBassCoeff)
                orbitBassLpR = safeSample(orbitBassLpR + (r - orbitBassLpR) * orbitBassCoeff)
                val loL = orbitBassLpL
                val loR = orbitBassLpR
                val hiL = l - loL
                val hiR = r - loR

                // 1B. Smart Music-Adaptive Dynamics Analyzer (Loudness-normalized Section + Kick/Beat Flux)
                val instAmp = 0.5f * (abs(dryL) + abs(dryR))
                val bassPunch = 0.5f * (abs(loL) + abs(loR))
                val musicSample = instAmp + bassPunch * 0.45f
                val fastC = if (musicSample > orbitFastEnv) orbitFastAtkCoeff else orbitFastRelCoeff
                orbitFastEnv = safeSample(orbitFastEnv + (musicSample - orbitFastEnv) * fastC)
                val midC = if (musicSample > orbitMidEnv) orbitMidAtkCoeff else orbitMidRelCoeff
                orbitMidEnv = safeSample(orbitMidEnv + (musicSample - orbitMidEnv) * midC)
                val refTarget = max(orbitMidEnv, 0.04f)
                orbitSlowRef = safeSample(orbitSlowRef + (refTarget - orbitSlowRef) * orbitSlowRefCoeff)

                val invRef = 1f / max(orbitSlowRef, 0.04f)
                val sectionLift = ((orbitMidEnv * invRef - 0.55f) / 1.10f).coerceIn(0f, 1f)
                val beatFlux = ((orbitFastEnv - orbitMidEnv) * invRef).coerceIn(0f, 1.3f)
                val grooveC = if (beatFlux > orbitGrooveEnv) orbitGrooveAtkCoeff else orbitGrooveRelCoeff
                orbitGrooveEnv = safeSample(orbitGrooveEnv + (beatFlux - orbitGrooveEnv) * grooveC)
                val groove = (orbitGrooveEnv * 2.4f).coerceIn(0f, 1f)
                val activity = (orbitMidEnv / 0.022f).coerceIn(0f, 1f)
                val musicEnergy = (0.55f * sectionLift + 0.45f * groove).coerceIn(0f, 1f)

                // Dynamic orbital depth stays comfortable & balanced (never hard-slammed into one ear)
                val targetDepth = 0.64f + 0.08f * musicEnergy
                orbitDepthSmoothed = safeSample(orbitDepthSmoothed + (targetDepth - orbitDepthSmoothed) * orbitDepthCoeff)

                // Sub-bass stays plush, deep, and centered with gentle ±12% sympathetic sway
                val bassMid = 0.5f * (loL + loR)
                val bassSide = 0.5f * (loL - loR) * 0.72f
                val bassSway = azSin * 0.12f
                val outBassL = (bassMid + bassSide) * (1f - bassSway)
                val outBassR = (bassMid - bassSide) * (1f + bassSway)

                // 2. Dual Virtual-Speaker Soundstage Rotation (±26° aperture, balanced depth)
                // Keeps BOTH ears full and every instrument present across the full 360° orbit
                val sinA = azSin * 0.8987940f - azCos * 0.4383711f
                val sinB = azSin * 0.8987940f + azCos * 0.4383711f
                val panD = orbitDepthSmoothed
                val gLA = sqrt(0.5f * (1f - panD * sinA))
                val gRA = sqrt(0.5f * (1f + panD * sinA))
                val gLB = sqrt(0.5f * (1f - panD * sinB))
                val gRB = sqrt(0.5f * (1f + panD * sinB))
                val stageL = (hiL * gLA + hiR * gLB) * 0.75f
                val stageR = (hiL * gRA + hiR * gRB) * 0.75f

                // 3. C-infinity Smooth Woodworth ITD with 4-Point Catmull-Rom Cubic Interpolation
                // Fixed symmetric baseDelay >= 4 samples eliminates ALL zero-crossing clicks and HF flutter
                itdBufL[itdWrite] = stageL
                itdBufR[itdWrite] = stageR
                val itdShape = azSin * (0.84f + 0.16f * azSin * azSin)
                val halfItd = 0.5f * itdShape * maxItdSamples
                var earL = readCubic(itdBufL, itdWrite, itdBaseDelay + halfItd)
                var earR = readCubic(itdBufR, itdWrite, itdBaseDelay - halfItd)
                if (++itdWrite >= itdBufL.size) itdWrite = 0

                // 4. Crisp Brown-Duda Head-Shadow Filter (0.0 dB flat in front/rear, +0.8 dB near ear, -5.2 dB far ear)
                val nearL = (-azSin).coerceIn(0f, 1f)
                val farL = azSin.coerceIn(0f, 1f)
                val alphaL = 1.0f + 0.10f * nearL - 0.45f * farL
                val alphaR = 1.0f + 0.10f * farL - 0.45f * nearL
                val b0L = (alphaL * hsK + 1f) * hsInvDenom
                val b1L = (1f - alphaL * hsK) * hsInvDenom
                val hsOutL = safeSample(b0L * earL + b1L * hsPrevInL - hsA1 * hsPrevOutL)
                hsPrevInL = earL
                hsPrevOutL = hsOutL
                earL = hsOutL

                val b0R = (alphaR * hsK + 1f) * hsInvDenom
                val b1R = (1f - alphaR * hsK) * hsInvDenom
                val hsOutR = safeSample(b0R * earR + b1R * hsPrevInR - hsA1 * hsPrevOutR)
                hsPrevInR = earR
                hsPrevOutR = hsOutR
                earR = hsOutR

                // 5. Airy KEMAR / Blauert Pinna Front-Back Cues (crystal clear — zero muffling!)
                val frontL = orbitFrontBpf.processL(earL)
                val frontR = orbitFrontBpf.processR(earR)
                val notchL = orbitRearNotchBpf.processL(earL)
                val notchR = orbitRearNotchBpf.processR(earR)
                val warmL = orbitRearWarmBpf.processL(earL)
                val warmR = orbitRearWarmBpf.processR(earR)
                earL += frontL * (0.11f * frontAmt) - notchL * (0.24f * rearAmt) + warmL * (0.08f * rearAmt)
                earR += frontR * (0.11f * frontAmt) - notchR * (0.24f * rearAmt) + warmR * (0.08f * rearAmt)

                // Light 5.8 kHz airy rear cue instead of heavy low-pass muffling
                rearLpL = safeSample(rearLpL + (earL - rearLpL) * rearLpCoeff)
                rearLpR = safeSample(rearLpR + (earR - rearLpR) * rearLpCoeff)
                val rearVeil = rearAmt * 0.22f
                earL += (rearLpL - earL) * rearVeil
                earR += (rearLpR - earR) * rearVeil

                // Gentle distance contour (keeps rear clear and present)
                val distGain = 1f - 0.06f * rearAmt + 0.03f * abs(azSin)
                earL *= distGain
                earR *= distGain

                // 6. Airy 7.8 kHz Binaural Externalization Early-Reflection Room Halo
                orbitErLpL = safeSample(orbitErLpL + (earL - orbitErLpL) * orbitErLpCoeff)
                orbitErLpR = safeSample(orbitErLpR + (earR - orbitErLpR) * orbitErLpCoeff)
                orbitErBufL[orbitErWrite] = orbitErLpL
                orbitErBufR[orbitErWrite] = orbitErLpR
                var idxOpp1 = orbitErWrite - erTapOpp1
                if (idxOpp1 < 0) idxOpp1 += orbitErLen
                var idxOpp2 = orbitErWrite - erTapOpp2
                if (idxOpp2 < 0) idxOpp2 += orbitErLen
                var idxSame1 = orbitErWrite - erTapSame1
                if (idxSame1 < 0) idxSame1 += orbitErLen
                var idxSame2 = orbitErWrite - erTapSame2
                if (idxSame2 < 0) idxSame2 += orbitErLen
                val haloL = orbitErBufR[idxOpp1] * 0.42f + orbitErBufR[idxOpp2] * 0.28f +
                    orbitErBufL[idxSame1] * 0.30f + orbitErBufL[idxSame2] * 0.20f
                val haloR = orbitErBufL[idxOpp1] * 0.42f + orbitErBufL[idxOpp2] * 0.28f +
                    orbitErBufR[idxSame1] * 0.30f + orbitErBufR[idxSame2] * 0.20f
                if (++orbitErWrite >= orbitErLen) orbitErWrite = 0
                val haloMix = (0.09f + 0.04f * musicEnergy) * (1f + 0.24f * rearAmt)

                val wetL = outBassL + earL + haloL * haloMix
                val wetR = outBassR + earR + haloR * haloMix

                l = dryL + (wetL - dryL) * orbitWetSmoothed
                r = dryR + (wetR - dryR) * orbitWetSmoothed

                // 7. Fluid Music-Reactive Rotation + Fast Side-Sweep Glide (never lingers on Left or Right!)
                // Smooth 450 ms macro-musical speed tracks verse -> groove -> chorus drop without stalls or jitter
                val rawMusicMult = 0.78 + 0.34 * sectionLift + 0.30 * groove
                val targetMusicMult = (0.68 + (rawMusicMult - 0.68) * activity).coerceIn(0.68, 1.50)
                orbitMusicMultSmoothed += (targetMusicMult - orbitMusicMultSmoothed) * orbitMusicMultCoeff

                // Normalized side-sweep contour: glides 55% faster past ±90° ears so sound never parks on one side
                val sideGlide = (1.0 + 0.55 * azSin.toDouble() * azSin.toDouble()) / 1.275
                val instHz = min(2.2, orbitSpeedSmoothed * orbitMusicMultSmoothed * sideGlide)

                orbitPhase += TWO_PI * instHz * invSr
                if (orbitPhase >= TWO_PI) orbitPhase -= TWO_PI
            }

            // --- 9. Stereo / Ping-Pong Delay ---
            if (useDelay) {
                delayMixSmoothed += (targetDelayMix - delayMixSmoothed) * fxSmoothCoeff
                delaySamplesSmoothed += (targetDelaySamples - delaySamplesSmoothed) * delayTimeGlideCoeff
                val dSmp = delaySamplesSmoothed.coerceIn(16f, (delayBufL.size - 4).toFloat())
                val dSmpR = if (p.delayPingPong) {
                    (dSmp * 0.992f).coerceIn(16f, (delayBufR.size - 4).toFloat())
                } else {
                    dSmp
                }
                val tapL = readFractional(delayBufL, delayWrite, dSmp)
                val tapR = readFractional(delayBufR, delayWrite, dSmpR)
                delayLpL = safeSample(delayLpL + (tapL - delayLpL) * delayLpCoeff)
                delayLpR = safeSample(delayLpR + (tapR - delayLpR) * delayLpCoeff)

                if (p.delayPingPong) {
                    val monoFeed = 0.5f * (l + r)
                    delayBufL[delayWrite] = safeSample(monoFeed + delayLpR * p.delayFeedback)
                    delayBufR[delayWrite] = safeSample(delayLpL * p.delayFeedback)
                } else {
                    delayBufL[delayWrite] = safeSample(l + delayLpL * p.delayFeedback)
                    delayBufR[delayWrite] = safeSample(r + delayLpR * p.delayFeedback)
                }
                if (++delayWrite >= delayBufL.size) delayWrite = 0

                val dm = delayMixSmoothed
                l = l * (1f - 0.35f * dm) + tapL * dm
                r = r * (1f - 0.35f * dm) + tapR * dm
            }

            // --- 10. Studio Convolution-Style Reverb (clickless wet & space crossfade) ---
            if (useReverb) {
                reverbWetSmoothed += (targetReverbWet - reverbWetSmoothed) * fxSmoothCoeff
                reverbPreDelaySmoothed += (targetPreDelaySamples - reverbPreDelaySmoothed) * delayTimeGlideCoeff
                val nextSpace = pendingReverbSpace
                if (nextSpace != null) {
                    reverbSpaceFade = max(0f, reverbSpaceFade - spaceFadeStep)
                    if (reverbSpaceFade <= 0.0005f) {
                        commitReverbSpaceGeometry(nextSpace, p.reverbDecaySec, sr, clearBuffers = true)
                        pendingReverbSpace = null
                        isReverseSpace = activeReverbSpace == "reverse"
                        erScale = when (activeReverbSpace) {
                            "room" -> 0.55f
                            "cathedral" -> 1.45f
                            "plate" -> 0.70f
                            "reverse" -> 1.0f
                            else -> 1.0f
                        }
                    }
                } else if (reverbSpaceFade < 1f) {
                    reverbSpaceFade = min(1f, reverbSpaceFade + spaceFadeStep)
                }
                val effRevWet = reverbWetSmoothed * reverbSpaceFade
                stepReverbIntoFields(
                    inL = l,
                    inR = r,
                    preDelaySamples = reverbPreDelaySmoothed,
                    erScale = erScale,
                    isReverseSpace = isReverseSpace,
                    sr = sr,
                )
                val revDryG = cos(effRevWet * 0.42 * PI).toFloat()
                val revWetG = sin(effRevWet * 0.50 * PI).toFloat() * 1.45f
                l = l * revDryG + revOutL * revWetG
                r = r * revDryG + revOutR * revWetG
            }

            // --- 11. Dynamics Compressor & Safety Limiter ---
            if (useComp) {
                compMixSmoothed += (targetCompMix - compMixSmoothed) * fxSmoothCoeff
                compMakeupSmoothed += (targetCompMakeup - compMakeupSmoothed) * fxSmoothCoeff
                val peak = max(abs(l), abs(r))
                val coeff = if (peak > compEnv) compAttackCoeff else compReleaseCoeff
                compEnv = safeSample(coeff * compEnv + (1f - coeff) * peak)
                val envDb = 20.0 * log10(max(compEnv.toDouble(), 1e-6))
                val overDb = (envDb - p.compThresholdDb).coerceAtLeast(0.0)
                val grDb = (overDb * (1.0 - 1.0 / p.compRatio)).toFloat()
                if (grDb > peakGrDb) peakGrDb = grDb
                val gainLinear = 10.0.pow(-grDb / 20.0).toFloat() * compMakeupSmoothed
                val compL = l * gainLinear
                val compR = r * gainLinear
                val cm = compMixSmoothed
                l += (compL - l) * cm
                r += (compR - r) * cm
            }

            // --- 11B. Broadcast ITU-R BS.1770-4 C1 S-Curve Zero-Overshoot Look-Ahead Limiter ---
            if (useDedicatedLimiter) {
                dedLimWetSmoothed += (targetDedLimWet - dedLimWetSmoothed) * fxSmoothCoeff
                val appliedLimGain = stepDedicatedLimiter(
                    inL = l,
                    inR = r,
                    ceiling = dedicatedLimCeiling,
                    tpGate = dedicatedLimTpGate,
                    fastRelCoeff = dedicatedLimFastRelCoeff,
                    slowRelCoeff = dedicatedLimSlowRelCoeff,
                    holdSamples = dedicatedLimHoldSamples,
                    bassXoverCoeff = bassGuardXoverCoeff,
                    bassRelCoeff = bassGuardRelCoeff,
                    bassHoldSamples = bassGuardHoldSamples,
                    dequeCap = dedDequeCap,
                )
                if (appliedLimGain < minLimGain) minLimGain = appliedLimGain
                val wLim = dedLimWetSmoothed
                l += (dedLimOutL - l) * wLim
                r += (dedLimOutR - r) * wLim
            }

            // --- 12. 2-Band Adaptive Look-Ahead True-Peak Mastering Maximizer (101%..200%) ---
            if (useVolumeMaximizer) {
                val preMaxL = l
                val preMaxR = r
                maxWetSmoothed += (targetMaxWet - maxWetSmoothed) * fxSmoothCoeff
                // Zipper-free smooth boost ramp (1.0 -> 2.0)
                maxBoostSmoothed += (maxTargetBoost - maxBoostSmoothed) * maxBoostSmoothCoeff
                val boostDepth = (maxBoostSmoothed - 1f).coerceIn(0f, 1f)

                // 12A. Sub-sonic 22Hz rumble guard so inaudible DC never steals limiter headroom
                if (maxSubGuard.active) {
                    l = maxSubGuard.processL(l)
                    r = maxSubGuard.processR(r)
                }

                // 12B. Phase-coherent 2-band crossover split (180 Hz): low + high == input exactly
                // Prevents bass drum hits from ducking vocals and high frequencies.
                maxLowLpL = safeSample(maxLowLpL + (l - maxLowLpL) * maxXoverCoeff)
                maxLowLpR = safeSample(maxLowLpR + (r - maxLowLpR) * maxXoverCoeff)
                var lowL = maxLowLpL
                var lowR = maxLowLpR
                var highL = l - lowL
                var highR = r - lowR

                // 12C. Subtle vocal presence/air lift on mid-high band only
                if (maxPresence.active) {
                    highL = maxPresence.processL(highL)
                    highR = maxPresence.processR(highR)
                }

                // Per-band mastering drive + fast-recovering stereo-linked soft-knee levellers
                val lowDrive = 1f + boostDepth * 1.45f   // up to +7.8 dB warm low-end body
                val highDrive = 1f + boostDepth * 2.10f  // up to +9.8 dB clear mid/high loudness

                val lowDrivenPeak = max(abs(lowL), abs(lowR)) * lowDrive
                val lowDesired = softKneeLimiterGain(lowDrivenPeak, ceiling = 0.74f, knee = 0.24f)
                val lowCoeff = if (lowDesired < maxLowGain) maxLowAtkCoeff else maxLowRelCoeff
                maxLowGain = safeSample(lowCoeff * maxLowGain + (1f - lowCoeff) * lowDesired)
                val lowTotal = lowDrive * maxLowGain
                lowL *= lowTotal
                lowR *= lowTotal

                val highDrivenPeak = max(abs(highL), abs(highR)) * highDrive
                val highDesired = softKneeLimiterGain(highDrivenPeak, ceiling = 0.88f, knee = 0.26f)
                val highCoeff = if (highDesired < maxHighGain) maxHighAtkCoeff else maxHighRelCoeff
                maxHighGain = safeSample(highCoeff * maxHighGain + (1f - highCoeff) * highDesired)
                val highTotal = highDrive * maxHighGain
                highL *= highTotal
                highR *= highTotal

                // Recombine phase-coherent bands before final look-ahead true-peak ceiling
                l = lowL + highL
                r = lowR + highR

                // 12D. 2x inter-sample true-peak estimate on incoming future signal
                val midL = 0.5f * (maxPrevInL + l) - 0.125f * (l - 2f * maxPrevInL + maxPrev2InL)
                val midR = 0.5f * (maxPrevInR + r) - 0.125f * (r - 2f * maxPrevInR + maxPrev2InR)
                maxPrev2InL = maxPrevInL
                maxPrev2InR = maxPrevInR
                maxPrevInL = l
                maxPrevInR = r
                val futureTp = max(max(abs(l), abs(r)), max(abs(midL), abs(midR)))

                // O(1) monotonic deque sliding-window peak over 5.0 ms look-ahead
                val n = ++maxSampleCounter
                while (maxPeakHead != maxPeakTail &&
                    maxPeakIdx[maxPeakHead] <= n - maxLookaheadLen
                ) {
                    maxPeakHead = (maxPeakHead + 1) % dequeCap
                }
                while (maxPeakHead != maxPeakTail) {
                    val prevTail = (maxPeakTail - 1 + dequeCap) % dequeCap
                    if (maxPeakVal[prevTail] <= futureTp) {
                        maxPeakTail = prevTail
                    } else {
                        break
                    }
                }
                maxPeakIdx[maxPeakTail] = n
                maxPeakVal[maxPeakTail] = futureTp
                maxPeakTail = (maxPeakTail + 1) % dequeCap
                val windowPeak = maxPeakVal[maxPeakHead]

                // Read audio delayed by 5.0 ms so gain reduction completes BEFORE transient arrives
                val delayedL = maxDelayL[maxDelayWrite]
                val delayedR = maxDelayR[maxDelayWrite]
                maxDelayL[maxDelayWrite] = l
                maxDelayR[maxDelayWrite] = r
                if (++maxDelayWrite >= maxLookaheadLen) maxDelayWrite = 0

                // Final true-peak brickwall ceiling (-0.25 dBFS = 0.972f) with fast recovery
                val limDesired = softKneeLimiterGain(windowPeak, ceiling = 0.972f, knee = 0.12f)
                val limCoeff = if (limDesired < maxLimGain) maxLimAtkCoeff else maxLimRelCoeff
                maxLimGain = safeSample(limCoeff * maxLimGain + (1f - limCoeff) * limDesired)

                val combinedReduction = min(maxLimGain, min(maxLowGain, maxHighGain))
                if (combinedReduction < minMaxGain) minMaxGain = combinedReduction

                val maxOutL = delayedL * maxLimGain
                val maxOutR = delayedR * maxLimGain
                val wMax = maxWetSmoothed
                l = preMaxL + (maxOutL - preMaxL) * wMax
                r = preMaxR + (maxOutR - preMaxR) * wMax
            }

            interleaved[idx] = softLimit(l)
            interleaved[idx + 1] = softLimit(r)
            i++
        }

        // Snap smoothers that reached zero/neutral and silently clear faded-out tail buffers
        if (targetOverdrive == 0f && overdriveSmoothed < 0.0004f) overdriveSmoothed = 0f
        if (targetBitcrusher == 0f && bitcrusherSmoothed < 0.0004f) bitcrusherSmoothed = 0f
        if (targetChorusMix == 0f && chorusMixSmoothed < 0.0004f) chorusMixSmoothed = 0f
        if (targetStutterDepth == 0f && stutterDepthSmoothed < 0.0004f) stutterDepthSmoothed = 0f
        if (targetAutoPanDepth == 0f && autoPanDepthSmoothed < 0.0004f) autoPanDepthSmoothed = 0f
        if (targetSwapMix == 0f && swapMixSmoothed < 0.0004f) swapMixSmoothed = 0f
        else if (targetSwapMix == 1f && swapMixSmoothed > 0.9996f) swapMixSmoothed = 1f
        if (targetMonoMix == 0f && monoMixSmoothed < 0.0004f) monoMixSmoothed = 0f
        else if (targetMonoMix == 1f && monoMixSmoothed > 0.9996f) monoMixSmoothed = 1f
        if (abs(targetStereoWidth - stereoWidthSmoothed) < 0.0005f) stereoWidthSmoothed = targetStereoWidth
        if (targetStereoExpander == 0f && stereoExpanderSmoothed < 0.0004f) stereoExpanderSmoothed = 0f
        if (abs(targetCenterFocus - centerFocusSmoothed) < 0.0004f) centerFocusSmoothed = targetCenterFocus
        if (targetCrossfeed == 0f && crossfeedSmoothed < 0.0004f) crossfeedSmoothed = 0f
        if (abs(targetStereoPan - stereoPanSmoothed) < 0.0005f) stereoPanSmoothed = targetStereoPan
        if (targetCompMix == 0f && compMixSmoothed < 0.0004f) compMixSmoothed = 0f
        if (targetDedLimWet == 0f && dedLimWetSmoothed < 0.0004f) dedLimWetSmoothed = 0f
        else if (targetDedLimWet == 1f && dedLimWetSmoothed > 0.9996f) dedLimWetSmoothed = 1f
        if (targetMaxWet == 0f && maxWetSmoothed < 0.0004f) {
            maxWetSmoothed = 0f
            maxBoostSmoothed = 1f
        }
        if (targetDelayMix == 0f && delayMixSmoothed < 0.0004f) {
            delayMixSmoothed = 0f
            delayBufL.fill(0f)
            delayBufR.fill(0f)
            delayWrite = 0
            delayLpL = 0f
            delayLpR = 0f
        }
        if (targetReverbWet == 0f && reverbWetSmoothed < 0.0004f) {
            reverbWetSmoothed = 0f
            preDelayBufL.fill(0f)
            preDelayBufR.fill(0f)
            preDelayWrite = 0
            erBufL.fill(0f)
            erBufR.fill(0f)
            erWrite = 0
            apL1.clear(); apL2.clear(); apR1.clear(); apR2.clear()
            for (j in 0 until 8) {
                fdnBufs[j].fill(0f)
                fdnIndices[j] = 0
                fdnLpState[j] = 0f
            }
        }

        if (minMaxGain < 0.999f) {
            val maxGrDb = (-20.0 * log10(max(minMaxGain.toDouble(), 1e-4))).toFloat()
            if (maxGrDb > peakGrDb) peakGrDb = maxGrDb
        }
        lastGainReductionDb = peakGrDb
        lastLimiterGainReductionDb = if (minLimGain < 0.999f) {
            (-20.0 * log10(max(minLimGain.toDouble(), 1e-4))).toFloat()
        } else {
            0f
        }
    }

    /**
     * Renders [frameCount] stereo frames of pure decaying **Reverb & Delay Tail**
     * with ZERO dry input (used immediately when the user suddenly pauses playback!).
     *
     * Returns the RMS amplitude of the rendered tail block so the tail AudioTrack
     * knows cleanly when the acoustic decay has faded into silence.
     */
    fun processTailStereo(interleaved: FloatArray, frameCount: Int): Float {
        if (frameCount <= 0) return 0f
        val nextP = pendingParams
        if (coeffsDirty || nextP !== params) {
            params = nextP
            refreshCoefficients(nextP)
        }
        val p = params
        if (!p.hasAudibleTail) {
            for (k in 0 until (frameCount shl 1)) interleaved[k] = 0f
            return 0f
        }

        val sr = sampleRate.toDouble()
        val useDelay = p.delayMix > 0.005f
        val useReverb = p.reverbWet > 0.005f

        val delaySamples = (p.delayTimeMs * 0.001 * sr).toFloat()
            .coerceIn(16f, (delayBufL.size - 4).toFloat())
        val delaySamplesR = if (p.delayPingPong) {
            (delaySamples * 0.992f).coerceIn(16f, (delayBufR.size - 4).toFloat())
        } else {
            delaySamples
        }
        val delayLpCoeff = (1.0 - exp(-TWO_PI * p.delayToneHz.coerceIn(400f, (sr * 0.44).toFloat()) / sr)).toFloat()

        val preDelaySamples = (p.reverbPreDelayMs * 0.001 * sr).roundToInt()
            .coerceIn(0, preDelayBufL.size - 2)
        val reverbWetGain = sin(p.reverbWet * 0.50 * PI).toFloat() * 1.45f
        val isReverseSpace = activeReverbSpace == "reverse"
        val erScale = when (activeReverbSpace) {
            "room" -> 0.55f
            "cathedral" -> 1.45f
            "plate" -> 0.70f
            "reverse" -> 1.0f
            else -> 1.0f
        }

        var sumSq = 0.0
        var i = 0
        while (i < frameCount) {
            var l = 0f
            var r = 0f

            // Drain stereo delay ring buffers (feeding 0.0f dry input)
            if (useDelay) {
                val tapL = readFractional(delayBufL, delayWrite, delaySamples)
                val tapR = readFractional(delayBufR, delayWrite, delaySamplesR)
                delayLpL = safeSample(delayLpL + (tapL - delayLpL) * delayLpCoeff)
                delayLpR = safeSample(delayLpR + (tapR - delayLpR) * delayLpCoeff)

                if (p.delayPingPong) {
                    delayBufL[delayWrite] = safeSample(delayLpR * p.delayFeedback)
                    delayBufR[delayWrite] = safeSample(delayLpL * p.delayFeedback)
                } else {
                    delayBufL[delayWrite] = safeSample(delayLpL * p.delayFeedback)
                    delayBufR[delayWrite] = safeSample(delayLpR * p.delayFeedback)
                }
                if (++delayWrite >= delayBufL.size) delayWrite = 0

                l = tapL * p.delayMix
                r = tapR * p.delayMix
            }

            // Drain reverb pre-delay, early reflections, diffusers & 8-line FDN
            // (any remaining delay tail also feeds naturally into the room reverb!)
            if (useReverb) {
                stepReverbIntoFields(
                    inL = l,
                    inR = r,
                    preDelaySamples = preDelaySamples.toFloat(),
                    erScale = erScale,
                    isReverseSpace = isReverseSpace,
                    sr = sr,
                )
                l += revOutL * reverbWetGain
                r += revOutR * reverbWetGain
            }

            val outL = softLimit(l)
            val outR = softLimit(r)
            val idx = i shl 1
            interleaved[idx] = outL
            interleaved[idx + 1] = outR
            sumSq += (outL * outL + outR * outR)
            i++
        }

        return sqrt(sumSq / (frameCount * 2.0)).toFloat()
    }

    // Reusable 2-float holder to guarantee zero heap allocation per sample
    private var revOutL = 0f
    private var revOutR = 0f

    private fun stepReverbIntoFields(
        inL: Float,
        inR: Float,
        preDelaySamples: Float,
        erScale: Float,
        isReverseSpace: Boolean,
        sr: Double,
    ) {
        // 1. Pre-delay circular buffer with smooth fractional interpolation (zero click on drag)
        val pdSize = preDelayBufL.size
        preDelayBufL[preDelayWrite] = inL
        preDelayBufR[preDelayWrite] = inR
        val pdL: Float
        val pdR: Float
        if (preDelaySamples <= 0.5f) {
            pdL = inL
            pdR = inR
        } else {
            pdL = readFractional(preDelayBufL, preDelayWrite, preDelaySamples)
            pdR = readFractional(preDelayBufR, preDelayWrite, preDelaySamples)
        }
        if (++preDelayWrite >= pdSize) preDelayWrite = 0

        // 2. Early reflections / Reverse swell multi-tap network
        val erSize = erBufL.size
        erBufL[erWrite] = pdL
        erBufR[erWrite] = pdR
        var erOutL = 0f
        var erOutR = 0f
        if (isReverseSpace) {
            for (t in 0 until REV_SWELL_MS.size) {
                val off = ((REV_SWELL_MS[t] * 0.001 * sr).toInt()).coerceIn(1, erSize - 1)
                var rIdx = erWrite - off
                if (rIdx < 0) rIdx += erSize
                val g = REV_SWELL_GAINS[t] * 0.34f
                erOutL += erBufL[rIdx] * g
                erOutR += erBufR[rIdx] * g
            }
        } else {
            for (t in 0 until ER_TAPS_MS_L.size) {
                val offL = ((ER_TAPS_MS_L[t] * erScale * 0.001 * sr).toInt()).coerceIn(1, erSize - 1)
                val offR = ((ER_TAPS_MS_R[t] * erScale * 0.001 * sr).toInt()).coerceIn(1, erSize - 1)
                var rIdxL = erWrite - offL
                if (rIdxL < 0) rIdxL += erSize
                var rIdxR = erWrite - offR
                if (rIdxR < 0) rIdxR += erSize
                val g = ER_GAINS[t] * 0.24f
                erOutL += erBufL[rIdxL] * g
                erOutR += erBufR[rIdxR] * g
            }
        }
        if (++erWrite >= erSize) erWrite = 0

        // 3. Two-stage input allpass diffusion per channel
        val diffL = apL2.process(apL1.process(pdL + erOutL * 0.45f, reverbAllpassGain), reverbAllpassGain)
        val diffR = apR2.process(apR1.process(pdR + erOutR * 0.45f, reverbAllpassGain), reverbAllpassGain)

        // 4. Read 8 FDN lines + apply per-line HF damping lowpass
        for (k in 0 until 8) {
            val raw = fdnBufs[k][fdnIndices[k]]
            val damped = safeSample(fdnLpState[k] + (raw - fdnLpState[k]) * fdnDampCoeff)
            fdnLpState[k] = damped
            fdnTap[k] = damped
        }

        // 5. Orthonormal 8-point Fast Walsh-Hadamard Transform (H_8 / sqrt(8))
        val a0 = fdnTap[0] + fdnTap[1]; val a1 = fdnTap[0] - fdnTap[1]
        val a2 = fdnTap[2] + fdnTap[3]; val a3 = fdnTap[2] - fdnTap[3]
        val a4 = fdnTap[4] + fdnTap[5]; val a5 = fdnTap[4] - fdnTap[5]
        val a6 = fdnTap[6] + fdnTap[7]; val a7 = fdnTap[6] - fdnTap[7]

        val b0 = a0 + a2; val b1 = a1 + a3; val b2 = a0 - a2; val b3 = a1 - a3
        val b4 = a4 + a6; val b5 = a5 + a7; val b6 = a4 - a6; val b7 = a5 - a7

        fdnMixed[0] = (b0 + b4) * INV_SQRT_8
        fdnMixed[1] = (b1 + b5) * INV_SQRT_8
        fdnMixed[2] = (b2 + b6) * INV_SQRT_8
        fdnMixed[3] = (b3 + b7) * INV_SQRT_8
        fdnMixed[4] = (b0 - b4) * INV_SQRT_8
        fdnMixed[5] = (b1 - b5) * INV_SQRT_8
        fdnMixed[6] = (b2 - b6) * INV_SQRT_8
        fdnMixed[7] = (b3 - b7) * INV_SQRT_8

        // 6. Write diffused stereo input + attenuated feedback back into the 8 FDN lines
        val inInjectL = diffL * 0.32f
        val inInjectR = diffR * 0.32f
        for (k in 0 until 8) {
            val inject = if ((k and 1) == 0) inInjectL else inInjectR
            val nextVal = safeSample(inject + fdnMixed[k] * fdnGains[k])
            val idx = fdnIndices[k]
            fdnBufs[k][idx] = nextVal
            val nextIdx = idx + 1
            fdnIndices[k] = if (nextIdx >= fdnLengths[k]) 0 else nextIdx
        }

        // 7. Decorrelated stereo output tap sum + early reflections
        val lateL = (fdnTap[0] - fdnTap[2] + fdnTap[4] - fdnTap[6]) * 0.52f
        val lateR = (fdnTap[1] - fdnTap[3] + fdnTap[5] - fdnTap[7]) * 0.52f
        revOutL = erOutL * 0.65f + lateL
        revOutR = erOutR * 0.65f + lateR
    }

    /**
     * Mastering 2-Stage Crackle-Free True-Peak Look-Ahead Limiter:
     *  - Stage A: Phase-coherent 140 Hz 2-Band Split Bass-Safe Dynamic Guard (32 ms hold, 260 ms
     *    release, C1 S-curve look-ahead) smoothly controls excessive sub-bass BEFORE the wideband
     *    brickwall so vocals & treble never duck, pump, or crackle on +12 dB Bass knob boosts.
     *    Bit-exact unity (`low + high == input`) whenever bass stays below headroom ceiling.
     *  - Stage B: Broadcast ITU-R BS.1770-4 4x Polyphase FIR True-Peak C1 S-Curve Brickwall
     *    (26 ms hold, 90/260 ms dual release) guaranteeing 0.000 dB inter-sample overshoot.
     */
    private fun stepDedicatedLimiter(
        inL: Float,
        inR: Float,
        ceiling: Float,
        tpGate: Float,
        fastRelCoeff: Float,
        slowRelCoeff: Float,
        holdSamples: Int,
        bassXoverCoeff: Float,
        bassRelCoeff: Float,
        bassHoldSamples: Int,
        dequeCap: Int,
    ): Float {
        val n = ++dedLimSampleCounter
        val b1Len = dedLimBox1.size
        val b2Len = dedLimBox2.size

        // --- Stage A: Phase-Coherent LR2 160 Hz 2-Band Split Bass-Safe Dynamic Guard ---
        // Bilinear 2nd-order Linkwitz-Riley: lp2 - hp2 == exact 0.000 dB allpass everywhere, -24 dB 40Hz isolation!
        val vLp1L = (inL - bassGuardLp1L) * bassXoverCoeff
        val lp1L = vLp1L + bassGuardLp1L; bassGuardLp1L = safeSample(lp1L + vLp1L)
        val vLp2L = (lp1L - bassGuardLp2L) * bassXoverCoeff
        val loL = vLp2L + bassGuardLp2L; bassGuardLp2L = safeSample(loL + vLp2L)
        val vHp1L = (inL - bassGuardHp1L) * bassXoverCoeff
        val lph1L = vHp1L + bassGuardHp1L; bassGuardHp1L = safeSample(lph1L + vHp1L)
        val hp1L = inL - lph1L
        val vHp2L = (hp1L - bassGuardHp2L) * bassXoverCoeff
        val lph2L = vHp2L + bassGuardHp2L; bassGuardHp2L = safeSample(lph2L + vHp2L)
        val hiL = -(hp1L - lph2L)

        val vLp1R = (inR - bassGuardLp1R) * bassXoverCoeff
        val lp1R = vLp1R + bassGuardLp1R; bassGuardLp1R = safeSample(lp1R + vLp1R)
        val vLp2R = (lp1R - bassGuardLp2R) * bassXoverCoeff
        val loR = vLp2R + bassGuardLp2R; bassGuardLp2R = safeSample(loR + vLp2R)
        val vHp1R = (inR - bassGuardHp1R) * bassXoverCoeff
        val lph1R = vHp1R + bassGuardHp1R; bassGuardHp1R = safeSample(lph1R + vHp1R)
        val hp1R = inR - lph1R
        val vHp2R = (hp1R - bassGuardHp2R) * bassXoverCoeff
        val lph2R = vHp2R + bassGuardHp2R; bassGuardHp2R = safeSample(lph2R + vHp2R)
        val hiR = -(hp1R - lph2R)

        val lowPeak = max(abs(loL), abs(loR))
        val rawBassGain = softKneeLimiterGain(lowPeak, ceiling = ceiling * 0.72f, knee = 0.10f)
        if (rawBassGain < bassGuardEnv) {
            bassGuardEnv = rawBassGain
            bassGuardHoldCounter = bassHoldSamples
        } else if (bassGuardHoldCounter > 0) {
            bassGuardHoldCounter--
        } else {
            bassGuardEnv = safeSample(bassRelCoeff * bassGuardEnv + (1f - bassRelCoeff) * rawBassGain)
        }
        while (bassGuardPeakHead != bassGuardPeakTail &&
            bassGuardPeakIdx[bassGuardPeakHead] <= n - dedLimLookaheadLen
        ) {
            bassGuardPeakHead = (bassGuardPeakHead + 1) % dequeCap
        }
        while (bassGuardPeakHead != bassGuardPeakTail) {
            val prevTail = (bassGuardPeakTail - 1 + dequeCap) % dequeCap
            if (bassGuardPeakVal[prevTail] >= bassGuardEnv) {
                bassGuardPeakTail = prevTail
            } else {
                break
            }
        }
        bassGuardPeakIdx[bassGuardPeakTail] = n
        bassGuardPeakVal[bassGuardPeakTail] = bassGuardEnv
        bassGuardPeakTail = (bassGuardPeakTail + 1) % dequeCap
        val bassMinGain = bassGuardPeakVal[bassGuardPeakHead]

        bassGuardBox1Sum += bassMinGain.toDouble() - bassGuardBox1[bassGuardBox1Idx].toDouble()
        bassGuardBox1[bassGuardBox1Idx] = bassMinGain
        if (++bassGuardBox1Idx >= b1Len) bassGuardBox1Idx = 0
        val bassAvg1 = (bassGuardBox1Sum / b1Len.toDouble()).toFloat().coerceIn(0.01f, 1f)

        bassGuardBox2Sum += bassAvg1.toDouble() - bassGuardBox2[bassGuardBox2Idx].toDouble()
        bassGuardBox2[bassGuardBox2Idx] = bassAvg1
        if (++bassGuardBox2Idx >= b2Len) bassGuardBox2Idx = 0
        if ((n and 4095) == 0) {
            var bs1 = 0.0
            var j = 0
            while (j < b1Len) { bs1 += bassGuardBox1[j].toDouble(); j++ }
            bassGuardBox1Sum = bs1
            var bs2 = 0.0
            j = 0
            while (j < b2Len) { bs2 += bassGuardBox2[j].toDouble(); j++ }
            bassGuardBox2Sum = bs2
        }
        val bassAppliedGain = (bassGuardBox2Sum / b2Len.toDouble()).toFloat().coerceIn(0.01f, 1f)

        val bgDelLen = bassGuardDelLoL.size
        val delLoL = bassGuardDelLoL[bassGuardDelWrite]
        val delLoR = bassGuardDelLoR[bassGuardDelWrite]
        val delHiL = bassGuardDelHiL[bassGuardDelWrite]
        val delHiR = bassGuardDelHiR[bassGuardDelWrite]
        bassGuardDelLoL[bassGuardDelWrite] = loL
        bassGuardDelLoR[bassGuardDelWrite] = loR
        bassGuardDelHiL[bassGuardDelWrite] = hiL
        bassGuardDelHiR[bassGuardDelWrite] = hiR
        if (++bassGuardDelWrite >= bgDelLen) bassGuardDelWrite = 0

        val stageInL = delLoL * bassAppliedGain + delHiL
        val stageInR = delLoR * bassAppliedGain + delHiR

        // --- Stage B: ITU-R BS.1770-4 4x Polyphase FIR True-Peak C1 S-Curve Brickwall ---
        val wIdx = if (dedTpWrite == 11) 0 else dedTpWrite + 1
        dedTpWrite = wIdx
        dedTpRingL[wIdx] = stageInL
        dedTpRingR[wIdx] = stageInR

        // Sample-aligned center tap (delay = 6 samples, phase-locked to ITU-1770 group delay 5.5)
        val cIdx = if (wIdx >= 6) wIdx - 6 else wIdx + 6
        val pIdx = if (wIdx >= 5) wIdx - 5 else wIdx + 7
        val samplePeak = max(
            max(abs(dedTpRingL[cIdx]), abs(dedTpRingR[cIdx])),
            max(abs(dedTpRingL[pIdx]), abs(dedTpRingR[pIdx])),
        )
        val inPeak = if (samplePeak > tpGate) {
            val tpL = ituTruePeak12(dedTpRingL, wIdx)
            val tpR = ituTruePeak12(dedTpRingR, wIdx)
            max(samplePeak, max(tpL, tpR))
        } else {
            samplePeak
        }

        // Instantaneous target gain + 26 ms bass-safe hold + tight dual-release envelope
        val rawGain = softKneeLimiterGain(inPeak, ceiling = ceiling, knee = 0.05f)
        if (rawGain < dedicatedLimGain) {
            dedicatedLimGain = rawGain
            dedLimHoldCounter = holdSamples
        } else if (dedLimHoldCounter > 0) {
            dedLimHoldCounter--
        } else {
            dedicatedLimGain = safeSample(fastRelCoeff * dedicatedLimGain + (1f - fastRelCoeff) * rawGain)
        }
        if (rawGain < dedicatedLimSlowGain) {
            dedicatedLimSlowGain = rawGain
        } else {
            // Program-dependent release: smooth 160 ms under sustained bass, fast 75 ms when audio clears ceiling
            val relC = if (rawGain >= 0.999f) fastRelCoeff else slowRelCoeff
            dedicatedLimSlowGain = safeSample(relC * dedicatedLimSlowGain + (1f - relC) * rawGain)
        }
        val envGain = min(dedicatedLimGain, dedicatedLimSlowGain * 1.03f).coerceIn(0.01f, 1f)

        // O(1) monotonic sliding-window MINIMUM gain over lookahead L = M1 + M2
        while (dedLimPeakHead != dedLimPeakTail &&
            dedLimPeakIdx[dedLimPeakHead] <= n - dedLimLookaheadLen
        ) {
            dedLimPeakHead = (dedLimPeakHead + 1) % dequeCap
        }
        while (dedLimPeakHead != dedLimPeakTail) {
            val prevTail = (dedLimPeakTail - 1 + dequeCap) % dequeCap
            if (dedLimPeakVal[prevTail] >= envGain) {
                dedLimPeakTail = prevTail
            } else {
                break
            }
        }
        dedLimPeakIdx[dedLimPeakTail] = n
        dedLimPeakVal[dedLimPeakTail] = envGain
        dedLimPeakTail = (dedLimPeakTail + 1) % dequeCap
        val windowMinGain = dedLimPeakVal[dedLimPeakHead]

        // 2-stage cascaded boxcar (C1-continuous S-curve attack, exact 0.000 dB overshoot at exit)
        dedLimBox1Sum += windowMinGain.toDouble() - dedLimBox1[dedLimBox1Idx].toDouble()
        dedLimBox1[dedLimBox1Idx] = windowMinGain
        if (++dedLimBox1Idx >= b1Len) dedLimBox1Idx = 0
        val avg1 = (dedLimBox1Sum / b1Len.toDouble()).toFloat().coerceIn(0.01f, 1f)

        dedLimBox2Sum += avg1.toDouble() - dedLimBox2[dedLimBox2Idx].toDouble()
        dedLimBox2[dedLimBox2Idx] = avg1
        if (++dedLimBox2Idx >= b2Len) dedLimBox2Idx = 0
        // Periodic exact re-sum every 4096 samples prevents any cumulative float drift over long sessions
        if ((n and 4095) == 0) {
            var s1 = 0.0
            var j = 0
            while (j < b1Len) { s1 += dedLimBox1[j].toDouble(); j++ }
            dedLimBox1Sum = s1
            var s2 = 0.0
            j = 0
            while (j < b2Len) { s2 += dedLimBox2[j].toDouble(); j++ }
            dedLimBox2Sum = s2
        }
        val appliedGain = (dedLimBox2Sum / b2Len.toDouble()).toFloat().coerceIn(0.01f, 1f)

        // Read phase-aligned delayed audio (L + 5 samples = 3.0 ms lookahead + ITU-1770 FIR group delay)
        val delayedL = dedLimDelayL[dedLimDelayWrite]
        val delayedR = dedLimDelayR[dedLimDelayWrite]
        dedLimDelayL[dedLimDelayWrite] = stageInL
        dedLimDelayR[dedLimDelayWrite] = stageInR
        if (++dedLimDelayWrite >= dedLimAudioDelayLen) dedLimDelayWrite = 0

        dedLimOutL = delayedL * appliedGain
        dedLimOutR = delayedR * appliedGain
        return min(appliedGain, bassAppliedGain)
    }

    /**
     * Returns true when every active DSP stage can execute end-to-end in IEEE-754
     * 64-bit double precision (zero Float32 truncation): Preamp, Auto ISP Headroom,
     * AutoEQ, Tone, Graphic/Parametric EQ, Sub-Sonic Guard, Sweep Filter, and
     * BS2B Headphone Crossfeed.
     */
    fun canRunPure64BitPath(): Boolean {
        val p = pendingParams
        if (p.hasVolumeBoost) return false
        if (p.isBypassed) return true
        if (p.tapeWobble > 0.005f || p.vinylCrackle > 0.005f) return false
        if (p.reverbWet > 0.005f || p.delayMix > 0.005f) return false
        if (p.stutterDepth > 0.005f || p.autoPanDepth > 0.005f) return false
        if (p.overdrive > 0.005f || p.bitcrusher > 0.005f || p.chorusMix > 0.005f) return false
        if (p.compMix > 0.005f || p.limiterEnabled) return false
        if (p.spatialAudioService != "off" || p.dolbyOptiView) return false
        if (p.spatial8d || abs(p.stereoPan) > 0.01f || abs(p.stereoWidth - 1f) > 0.01f) return false
        if (p.monoDownmix || p.swapChannels || p.monoBassHz >= 50f ||
            p.stereoExpander > 0.005f || abs(p.centerFocusDb) > 0.05f
        ) return false
        // Also wait until any fading creative FX smoothers have fully settled to zero.
        if (wobbleWetSmoothed > 0.0005f || overdriveSmoothed > 0.0005f ||
            bitcrusherSmoothed > 0.0005f || chorusMixSmoothed > 0.0005f ||
            stutterDepthSmoothed > 0.0005f || autoPanDepthSmoothed > 0.0005f ||
            swapMixSmoothed > 0.0005f || monoMixSmoothed > 0.0005f ||
            abs(stereoWidthSmoothed - 1f) > 0.001f || stereoExpanderSmoothed > 0.0005f ||
            abs(centerFocusSmoothed - 1f) > 0.0005f || abs(stereoPanSmoothed) > 0.001f ||
            orbitWetSmoothed > 0.0005f || delayMixSmoothed > 0.0005f ||
            reverbWetSmoothed > 0.0005f || compMixSmoothed > 0.0005f ||
            dedLimWetSmoothed > 0.0005f || maxWetSmoothed > 0.0005f ||
            svcRoomWetSmoothed > 0.0005f || svcCrossfeedSmoothed > 0.0005f ||
            svcExpanderSmoothed > 0.0005f || abs(svcWidthSmoothed - 1f) > 0.002f
        ) return false
        return true
    }

    /**
     * End-to-end 64-bit IEEE-754 double-precision stereo processing path
     * (53-bit significand: preserves full 32-bit integer PCM resolution across
     * Preamp, Auto ISP Headroom, AutoEQ, Tone, 32-band EQ, Sub-Sonic Guard,
     * Sweep Filter, and BS2B Crossfeed with zero Float32 intermediate rounding).
     */
    fun processStereo64(interleaved: DoubleArray, frameCount: Int) {
        if (frameCount <= 0) return
        if (pendingClearState) {
            pendingClearState = false
            pendingClearTail = false
            clearState()
        } else if (pendingClearTail) {
            pendingClearTail = false
            clearTailBuffers()
        }
        val nextP = pendingParams
        if (coeffsDirty || nextP !== params) {
            params = nextP
            refreshCoefficients(nextP)
        }
        val p = params
        val sr = sampleRate.toDouble()
        val runCreativeFx = !p.isBypassed
        val targetCrossfeed = if (runCreativeFx && !p.monoDownmix) p.crossfeedLevel.coerceIn(0f, 1f) else 0f
        val targetIspGain = if (runCreativeFx && p.autoIspHeadroom) 0.7079457843841379 else 1.0

        if (!hasProcessedAudio) {
            preampSmoothed = preampTargetLinear
            autoEqPreampSmoothed = autoEqPreampLinear
            ispHeadroomSmoothed = targetIspGain
            crossfeedSmoothed = targetCrossfeed
            hasProcessedAudio = true
        }

        val preampSmoothCoeff = 1.0 - exp(-1.0 / (0.014 * sr))
        val fxSmoothCoeff = 1.0 - exp(-1.0 / (0.015 * sr))
        val usePreamp = abs(preampTargetLinear - 1.0) > 0.0002 || abs(preampSmoothed - 1.0) > 0.0002
        val useAutoPreamp = abs(autoEqPreampLinear - 1.0) > 0.0002 || abs(autoEqPreampSmoothed - 1.0) > 0.0002
        val useIsp = abs(targetIspGain - 1.0) > 0.0002 || abs(ispHeadroomSmoothed - 1.0) > 0.0002
        val useCrossfeed = targetCrossfeed > 0.0005f || crossfeedSmoothed > 0.0005f
        val autoCount = activeAutoCount
        val eqCount = activeEqCount
        val useBassShelf = bassShelf.active
        val useTrebleShelf = trebleShelf.active
        val useSubSonicGuard = subSonicGuard.active
        val useSweep = sweepFilter.active

        val anyActive = usePreamp || useAutoPreamp || useIsp || useCrossfeed ||
            autoCount > 0 || eqCount > 0 || useBassShelf || useTrebleShelf ||
            useSubSonicGuard || useSweep
        if (!anyActive) {
            audioSettledNeutral = p.isCompletelyNeutral
            lastGainReductionDb = 0f
            lastLimiterGainReductionDb = 0f
            return
        }
        audioSettledNeutral = false

        if (workL64.size < frameCount) {
            workL64 = DoubleArray(frameCount)
            workR64 = DoubleArray(frameCount)
        }
        val bL = workL64
        val bR = workR64

        if (usePreamp || useAutoPreamp || useIsp) {
            var pre = preampSmoothed
            var autoPre = autoEqPreampSmoothed
            var isp = ispHeadroomSmoothed
            val target = preampTargetLinear
            val autoTarget = autoEqPreampLinear
            var k = 0
            while (k < frameCount) {
                val idx = k shl 1
                pre += (target - pre) * preampSmoothCoeff
                autoPre += (autoTarget - autoPre) * preampSmoothCoeff
                isp += (targetIspGain - isp) * preampSmoothCoeff
                val g = pre * autoPre * isp
                bL[k] = safeDouble(interleaved[idx]) * g
                bR[k] = safeDouble(interleaved[idx + 1]) * g
                k++
            }
            if (abs(target - pre) < 0.0001) pre = target
            if (abs(autoTarget - autoPre) < 0.0001) autoPre = autoTarget
            if (abs(targetIspGain - isp) < 0.0001) isp = targetIspGain
            preampSmoothed = pre
            autoEqPreampSmoothed = autoPre
            ispHeadroomSmoothed = isp
        } else {
            var k = 0
            while (k < frameCount) {
                val idx = k shl 1
                bL[k] = safeDouble(interleaved[idx])
                bR[k] = safeDouble(interleaved[idx + 1])
                k++
            }
        }

        var b = 0
        while (b < autoCount) {
            autoEqFilters[activeAutoSlots[b]].processBlock64(bL, bR, frameCount)
            b++
        }
        if (useBassShelf) bassShelf.processBlock64(bL, bR, frameCount)
        if (useTrebleShelf) trebleShelf.processBlock64(bL, bR, frameCount)
        b = 0
        while (b < eqCount) {
            eqBankFilters[activeEqSlots[b]].processBlock64(bL, bR, frameCount)
            b++
        }
        if (useSubSonicGuard) subSonicGuard.processBlock64(bL, bR, frameCount)
        if (useSweep) sweepFilter.processBlock64(bL, bR, frameCount)

        if (useCrossfeed) {
            val bs2b = resolveBs2bSpec(p.crossfeedPreset)
            val lpC = (1.0 - exp(-TWO_PI * bs2b.cutoffHz / sr)).coerceIn(0.005, 0.5)
            val delaySamples = (bs2b.delaySec * sr).coerceIn(2.0, (cfBufL64.size - 2).toDouble())
            val bufLen = cfBufL64.size
            var cfSmooth = crossfeedSmoothed.toDouble()
            val cfTarget = targetCrossfeed.toDouble()
            var k = 0
            while (k < frameCount) {
                cfSmooth += (cfTarget - cfSmooth) * fxSmoothCoeff
                val feed = cfSmooth * bs2b.feedScale
                val dry = 1.0 - feed * bs2b.dryAttenScale
                val curL = bL[k]
                val curR = bR[k]
                cfBufL64[cfWrite64] = curL
                cfBufR64[cfWrite64] = curR
                val delL = readFractional64(cfBufL64, cfWrite64, delaySamples)
                val delR = readFractional64(cfBufR64, cfWrite64, delaySamples)
                if (++cfWrite64 >= bufLen) cfWrite64 = 0
                cfLpL64 = safeDouble(cfLpL64 + (delL - cfLpL64) * lpC)
                cfLpR64 = safeDouble(cfLpR64 + (delR - cfLpR64) * lpC)
                bL[k] = curL * dry + cfLpR64 * feed
                bR[k] = curR * dry + cfLpL64 * feed
                k++
            }
            crossfeedSmoothed = if (abs(cfTarget - cfSmooth) < 0.0004) targetCrossfeed else cfSmooth.toFloat()
        }

        var k = 0
        while (k < frameCount) {
            val idx = k shl 1
            interleaved[idx] = safeDouble(bL[k])
            interleaved[idx + 1] = safeDouble(bR[k])
            k++
        }

        if (p.isBypassed || !p.eqEnabled) {
            var nextAuto = 0
            for (s in 0 until activeAutoCount) {
                val slot = activeAutoSlots[s]
                if (autoEqFilters[slot].active) activeAutoSlots[nextAuto++] = slot
            }
            activeAutoCount = nextAuto
            var nextEq = 0
            for (s in 0 until activeEqCount) {
                val slot = activeEqSlots[s]
                if (eqBankFilters[slot].active) activeEqSlots[nextEq++] = slot
            }
            activeEqCount = nextEq
        }
        lastGainReductionDb = 0f
        lastLimiterGainReductionDb = 0f
    }

    private fun readFractional64(buf: DoubleArray, writeIdx: Int, delaySamples: Double): Double {
        val size = buf.size
        var pos = writeIdx.toDouble() - delaySamples
        while (pos < 0.0) pos += size
        val idx0 = pos.toInt() % size
        val idx1 = (idx0 + 1) % size
        val frac = pos - pos.toInt()
        return buf[idx0] + (buf[idx1] - buf[idx0]) * frac
    }

    /** Quadratic soft-knee peak gain computer: unity below kneeStart, smooth ceiling above. */
    private fun softKneeLimiterGain(drivenPeak: Float, ceiling: Float, knee: Float): Float {
        val kneeStart = ceiling - knee * 0.5f
        val kneeEnd = ceiling + knee * 0.5f
        return when {
            drivenPeak <= kneeStart -> 1f
            drivenPeak < kneeEnd -> {
                val u = (drivenPeak - kneeStart) / knee
                val shapedPeak = drivenPeak - 0.5f * knee * u * u
                (shapedPeak / drivenPeak).coerceIn(0.01f, 1f)
            }
            else -> (ceiling / drivenPeak).coerceIn(0.01f, 1f)
        }
    }
}
