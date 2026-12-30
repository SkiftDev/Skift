#pragma once

#include "larrbi_param_protocol.h"

#include <algorithm>
#include <array>
#include <cmath>
#include <cstdint>
#include <cstring>
#include <vector>

namespace larrbi {

static constexpr double kPi = 3.14159265358979323846;
static constexpr double kTwoPi = 6.28318530717958647692;
static constexpr float kInvSqrt8 = 0.35355339f;
static constexpr float kDenormalEps = 1e-20f;

static inline float clampf(float v, float lo, float hi) {
    return v < lo ? lo : (v > hi ? hi : v);
}

static inline double clampd(double v, double lo, double hi) {
    return v < lo ? lo : (v > hi ? hi : v);
}

static inline float safeSample(float x) {
    if (!std::isfinite(x)) return 0.0f;
    return (std::fabs(x) < kDenormalEps) ? 0.0f : x;
}

static inline double safeDouble(double x) {
    if (!std::isfinite(x)) return 0.0;
    return (std::fabs(x) < 1e-25) ? 0.0 : x;
}

static inline float softLimit(float x) {
    float s = safeSample(x);
    float a = std::fabs(s);
    if (a <= 0.996f) return s;
    float excess = (a - 0.996f) / 0.004f;
    float shaped = 0.996f + 0.004f * std::tanh(excess);
    return s >= 0.0f ? shaped : -shaped;
}

static constexpr float kItuTpP0[12] = {
    0.0017089844f, 0.010986328f, -0.01965332f, 0.033203125f, -0.059448242f, 0.1373291f,
    0.97216797f, -0.10229492f, 0.047607422f, -0.026611328f, 0.014892578f, -0.008300781f
};
static constexpr float kItuTpP1[12] = {
    -0.029174805f, 0.029296875f, -0.051757812f, 0.08911133f, -0.1665039f, 0.4650879f,
    0.77978516f, -0.20031738f, 0.1015625f, -0.05822754f, 0.033081055f, -0.018920898f
};
static constexpr float kItuTpP2[12] = {
    -0.018920898f, 0.033081055f, -0.05822754f, 0.1015625f, -0.20031738f, 0.77978516f,
    0.4650879f, -0.1665039f, 0.08911133f, -0.051757812f, 0.029296875f, -0.029174805f
};
static constexpr float kItuTpP3[12] = {
    -0.008300781f, 0.014892578f, -0.026611328f, 0.047607422f, -0.10229492f, 0.97216797f,
    0.1373291f, -0.059448242f, 0.033203125f, -0.01965332f, 0.010986328f, 0.0017089844f
};

static inline float ituTruePeak12(const float ring[12], int writeIdx) {
    float acc0 = 0.0f, acc1 = 0.0f, acc2 = 0.0f, acc3 = 0.0f;
    int idx = writeIdx;
    for (int k = 0; k < 12; ++k) {
        float x = ring[idx];
        acc0 += kItuTpP0[k] * x;
        acc1 += kItuTpP1[k] * x;
        acc2 += kItuTpP2[k] * x;
        acc3 += kItuTpP3[k] * x;
        idx = (idx == 0) ? 11 : (idx - 1);
    }
    return std::max(std::max(std::fabs(acc0), std::fabs(acc1)),
                    std::max(std::fabs(acc2), std::fabs(acc3)));
}

static inline bool factorMinPhasePhiPoly(double c0, double c1, double c2, double out3[3]) {
    double capC0 = c0;
    double capC1 = c0 + c1 + c2;
    double capC2 = -0.25 * c2;
    if (capC0 < -1e-12 || capC1 < -1e-12) return false;
    double sC0 = std::sqrt(std::max(0.0, capC0));
    double sC1 = std::sqrt(std::max(0.0, capC1));
    double w = 0.5 * (sC0 + sC1);
    double disc = w * w + capC2;
    if (disc < -1e-12) return false;
    double sD = std::sqrt(std::max(0.0, disc));
    double k0 = 0.5 * (w + sD);
    if (k0 <= 1e-15 || !std::isfinite(k0)) return false;
    out3[0] = k0;
    out3[1] = 0.5 * (sC0 - sC1);
    out3[2] = 0.5 * (w - sD);
    return true;
}

static inline void computeRbjPeakingCoeffs(double sr, double fc, double safeQ, double clampedGain, double out[5]) {
    double a = std::pow(10.0, clampedGain / 40.0);
    double w0 = kTwoPi * fc / sr;
    double cosW0 = std::cos(w0);
    double alpha = std::sin(w0) / (2.0 * safeQ);
    double invA0 = 1.0 / (1.0 + alpha / a);
    out[0] = (1.0 + alpha * a) * invA0;
    out[1] = (-2.0 * cosW0) * invA0;
    out[2] = (1.0 - alpha * a) * invA0;
    out[3] = (-2.0 * cosW0) * invA0;
    out[4] = (1.0 - alpha / a) * invA0;
}

static inline void computeRbjShelfCoeffs(double sr, double fc, double safeQ, double clampedGain, bool isHigh, double out[5]) {
    double a = std::pow(10.0, clampedGain / 40.0);
    double w0 = kTwoPi * fc / sr;
    double cosW0 = std::cos(w0);
    double alpha = std::sin(w0) / (2.0 * safeQ);
    double twoSqrtAAlpha = 2.0 * std::sqrt(a) * alpha;
    if (isHigh) {
        double invA0 = 1.0 / ((a + 1.0) - (a - 1.0) * cosW0 + twoSqrtAAlpha);
        out[0] = a * ((a + 1.0) + (a - 1.0) * cosW0 + twoSqrtAAlpha) * invA0;
        out[1] = -2.0 * a * ((a - 1.0) + (a + 1.0) * cosW0) * invA0;
        out[2] = a * ((a + 1.0) + (a - 1.0) * cosW0 - twoSqrtAAlpha) * invA0;
        out[3] = 2.0 * ((a - 1.0) - (a + 1.0) * cosW0) * invA0;
        out[4] = ((a + 1.0) - (a - 1.0) * cosW0 - twoSqrtAAlpha) * invA0;
    } else {
        double invA0 = 1.0 / ((a + 1.0) + (a - 1.0) * cosW0 + twoSqrtAAlpha);
        out[0] = a * ((a + 1.0) - (a - 1.0) * cosW0 + twoSqrtAAlpha) * invA0;
        out[1] = 2.0 * a * ((a - 1.0) - (a + 1.0) * cosW0) * invA0;
        out[2] = a * ((a + 1.0) - (a - 1.0) * cosW0 - twoSqrtAAlpha) * invA0;
        out[3] = -2.0 * ((a - 1.0) + (a + 1.0) * cosW0) * invA0;
        out[4] = ((a + 1.0) + (a - 1.0) * cosW0 - twoSqrtAAlpha) * invA0;
    }
}

static inline bool computeOrfanidisPeakingCoeffs(double sampleRate, double freqHz, double q, double gainDb, double out[5]) {
    if (std::fabs(gainDb) < 0.02) {
        out[0] = 1.0; out[1] = 0.0; out[2] = 0.0; out[3] = 0.0; out[4] = 0.0;
        return false;
    }
    double sr = clampd(sampleRate, 8000.0, 192000.0);
    double fc = clampd(freqHz, 15.0, sr * 0.495);
    double safeQ = clampd(q, 0.1, 18.0);
    double clampedGain = clampd(gainDb, -24.0, 24.0);

    if (fc < 0.03 * sr) {
        computeRbjPeakingCoeffs(sr, fc, safeQ, clampedGain, out);
        return true;
    }

    bool isCut = clampedGain < 0.0;
    double gAbs = std::fabs(clampedGain);
    double g = std::pow(10.0, gAbs / 20.0);
    double g2 = g * g;
    double aLin = std::sqrt(g);
    double aOverQ2 = (aLin / safeQ) * (aLin / safeQ);
    double invAQ2 = 1.0 / (aLin * safeQ * aLin * safeQ);

    double fNyq = 0.5 * sr;
    double uNyq = fNyq / fc - fc / fNyq;
    double h2Nyq = (uNyq * uNyq + aOverQ2) / (uNyq * uNyq + invAQ2);

    double sinHalfC = std::sin(kPi * fc / sr);
    double phiC = sinHalfC * sinHalfC;
    double inv1mp = 1.0 / std::max(1e-12, 1.0 - phiC);
    double cNyq = h2Nyq - 1.0;
    double cC = (g2 - 1.0) / std::max(1e-12, phiC);

    double p20 = (cNyq - cC) * inv1mp;
    double p2q1 = (h2Nyq - g2) * inv1mp;
    double p2q2 = (h2Nyq - g2 * phiC) * inv1mp;
    double p10 = cNyq - p20;
    double p1q1 = h2Nyq - p2q1;
    double p1q2 = h2Nyq - p2q2;

    static constexpr double kMults[7] = {0.15, 0.35, 0.60, 1.00, 1.60, 2.50, 4.00};
    double phis[14], ys[14];
    int ptCount = 0;
    double maxF = fNyq * 0.995;
    for (int m = 0; m < 7; ++m) {
        double ut = kMults[m] / safeQ;
        double s = std::sqrt(0.25 * ut * ut + 1.0);
        double fLo = fc * (-0.5 * ut + s);
        if (fLo > 5.0 && fLo < maxF) {
            double sh = std::sin(kPi * fLo / sr);
            phis[ptCount] = sh * sh;
            double u = fLo / fc - fc / fLo;
            ys[ptCount] = (u * u + aOverQ2) / (u * u + invAQ2);
            ++ptCount;
        }
        double fHi = fc * (0.5 * ut + s);
        if (fHi > 5.0 && fHi < maxF) {
            double sh = std::sin(kPi * fHi / sr);
            phis[ptCount] = sh * sh;
            double u = fHi / fc - fc / fHi;
            ys[ptCount] = (u * u + aOverQ2) / (u * u + invAQ2);
            ++ptCount;
        }
    }

    double q1Prev = 0.0, q2Prev = 0.0;
    bool hasBest = false;
    double bestB0 = 1.0, bestB1 = 0.0, bestB2 = 0.0, bestA1 = 0.0, bestA2 = 0.0;
    double num[3], den[3];

    for (int iter = 0; iter < 4; ++iter) {
        double a00 = 1e-14, a01 = 0.0, a11 = 1e-14, b0v = 0.0, b1v = 0.0;
        for (int i = 0; i < ptCount; ++i) {
            double phi = phis[i];
            double phi2 = phi * phi;
            double y = ys[i];
            double w = 1.0 / (y * std::max(1e-6, 1.0 + q1Prev * phi + q2Prev * phi2));
            double r0 = (p1q1 * phi + p2q1 * phi2 - y * phi) * w;
            double r1 = (p1q2 * phi + p2q2 * phi2 - y * phi2) * w;
            double bv = (y - 1.0 - p10 * phi - p20 * phi2) * w;
            a00 += r0 * r0; a01 += r0 * r1; a11 += r1 * r1;
            b0v += r0 * bv; b1v += r1 * bv;
        }
        double det = a00 * a11 - a01 * a01;
        if (std::fabs(det) < 1e-24) break;
        double q1 = (a11 * b0v - a01 * b1v) / det;
        double q2 = (a00 * b1v - a01 * b0v) / det;
        double p1 = p10 + p1q1 * q1 + p1q2 * q2;
        double p2 = p20 + p2q1 * q1 + p2q2 * q2;
        if (factorMinPhasePhiPoly(1.0, p1, p2, num) &&
            factorMinPhasePhiPoly(1.0, q1, q2, den)) {
            double invA0 = 1.0 / den[0];
            double nb0 = num[0] * invA0, nb1 = num[1] * invA0, nb2 = num[2] * invA0;
            double na1 = den[1] * invA0, na2 = den[2] * invA0;
            if (std::isfinite(nb0) && std::fabs(na2) < 0.999999 && std::fabs(na1) < 1.0 + na2 - 1e-9) {
                bestB0 = nb0; bestB1 = nb1; bestB2 = nb2; bestA1 = na1; bestA2 = na2;
                hasBest = true;
                q1Prev = q1; q2Prev = q2;
            }
        }
    }

    if (!hasBest) {
        computeRbjPeakingCoeffs(sr, fc, safeQ, clampedGain, out);
        return true;
    }
    if (isCut) {
        double invB0 = 1.0 / bestB0;
        out[0] = invB0; out[1] = bestA1 * invB0; out[2] = bestA2 * invB0;
        out[3] = bestB1 * invB0; out[4] = bestB2 * invB0;
    } else {
        out[0] = bestB0; out[1] = bestB1; out[2] = bestB2;
        out[3] = bestA1; out[4] = bestA2;
    }
    return true;
}

static inline bool computeMatchedShelfCoeffs(double sampleRate, double freqHz, double q, double gainDb, bool isHigh, double out[5]) {
    if (std::fabs(gainDb) < 0.02) {
        out[0] = 1.0; out[1] = 0.0; out[2] = 0.0; out[3] = 0.0; out[4] = 0.0;
        return false;
    }
    double sr = clampd(sampleRate, 8000.0, 192000.0);
    double fc = clampd(freqHz, 15.0, sr * 0.495);
    double safeQ = clampd(q, 0.1, 18.0);
    double clampedGain = clampd(gainDb, -24.0, 24.0);

    if (fc < 0.03 * sr) {
        computeRbjShelfCoeffs(sr, fc, safeQ, clampedGain, isHigh, out);
        return true;
    }

    bool isCut = clampedGain < 0.0;
    double gAbs = std::fabs(clampedGain);
    double aLin = std::pow(10.0, gAbs / 40.0);
    double sqrtAOverQ = std::sqrt(aLin) / safeQ;
    double fNyq = 0.5 * sr;

    auto analogH2 = [&](double f) -> double {
        double x = f / fc;
        double x2 = x * x;
        if (isHigh) {
            double nr = aLin * (1.0 - aLin * x2), ni = aLin * sqrtAOverQ * x;
            double dr = aLin - x2, di = sqrtAOverQ * x;
            return (nr * nr + ni * ni) / std::max(1e-24, dr * dr + di * di);
        } else {
            double nr = aLin * (aLin - x2), ni = aLin * sqrtAOverQ * x;
            double dr = 1.0 - aLin * x2, di = sqrtAOverQ * x;
            return (nr * nr + ni * ni) / std::max(1e-24, dr * dr + di * di);
        }
    };

    double a2 = aLin * aLin;
    double p0 = isHigh ? 1.0 : (a2 * a2);
    double h2Nyq = analogH2(fNyq);

    double phis[28], ys[28];
    int ptCount = 0;
    double maxF = fNyq * 0.995;
    for (int k = -10; k <= 10; ++k) {
        double f = fc * std::pow(2.0, k * 0.20);
        if (f > 5.0 && f < maxF) {
            double sh = std::sin(kPi * f / sr);
            phis[ptCount] = sh * sh;
            ys[ptCount] = analogH2(f);
            ++ptCount;
        }
    }
    static constexpr double kFracs[6] = {0.10, 0.30, 0.50, 0.70, 0.85, 0.95};
    for (int i = 0; i < 6 && ptCount < 28; ++i) {
        double f = kFracs[i] * fNyq;
        if (f > 5.0 && f < maxF) {
            double sh = std::sin(kPi * f / sr);
            phis[ptCount] = sh * sh;
            ys[ptCount] = analogH2(f);
            ++ptCount;
        }
    }

    double q1Prev = 0.0, q2Prev = 0.0;
    bool hasBest = false;
    double bestB0 = 1.0, bestB1 = 0.0, bestB2 = 0.0, bestA1 = 0.0, bestA2 = 0.0;
    double num[3], den[3];

    for (int iter = 0; iter < 4; ++iter) {
        double aug[3][4] = {};
        for (int i = 0; i < ptCount; ++i) {
            double phi = phis[i];
            double phi2 = phi * phi;
            double y = ys[i];
            double w = 1.0 / (y * std::max(1e-6, 1.0 + q1Prev * phi + q2Prev * phi2));
            double r0 = (phi - phi2) * w;
            double r1 = (h2Nyq * phi2 - y * phi) * w;
            double r2 = (h2Nyq * phi2 - y * phi2) * w;
            double bv = (y - p0 * (1.0 - phi2) - h2Nyq * phi2) * w;
            aug[0][0] += r0 * r0; aug[0][1] += r0 * r1; aug[0][2] += r0 * r2; aug[0][3] += r0 * bv;
            aug[1][0] += r1 * r0; aug[1][1] += r1 * r1; aug[1][2] += r1 * r2; aug[1][3] += r1 * bv;
            aug[2][0] += r2 * r0; aug[2][1] += r2 * r1; aug[2][2] += r2 * r2; aug[2][3] += r2 * bv;
        }
        aug[0][0] += 1e-14; aug[1][1] += 1e-14; aug[2][2] += 1e-14;

        bool singular = false;
        for (int col = 0; col < 3; ++col) {
            int piv = col;
            double maxAbs = std::fabs(aug[col][col]);
            for (int r = col + 1; r < 3; ++r) {
                double v = std::fabs(aug[r][col]);
                if (v > maxAbs) { maxAbs = v; piv = r; }
            }
            if (piv != col) {
                for (int k = 0; k < 4; ++k) std::swap(aug[col][k], aug[piv][k]);
            }
            double diag = aug[col][col];
            if (std::fabs(diag) < 1e-18) { singular = true; break; }
            double invD = 1.0 / diag;
            for (int k = col; k < 4; ++k) aug[col][k] *= invD;
            for (int r = 0; r < 3; ++r) {
                if (r == col) continue;
                double f = aug[r][col];
                for (int k = col; k < 4; ++k) aug[r][k] -= f * aug[col][k];
            }
        }
        if (singular) break;
        double p1 = aug[0][3], q1 = aug[1][3], q2 = aug[2][3];
        double p2 = h2Nyq * (1.0 + q1 + q2) - p0 - p1;
        if (factorMinPhasePhiPoly(p0, p1, p2, num) &&
            factorMinPhasePhiPoly(1.0, q1, q2, den)) {
            double invA0 = 1.0 / den[0];
            double nb0 = num[0] * invA0, nb1 = num[1] * invA0, nb2 = num[2] * invA0;
            double na1 = den[1] * invA0, na2 = den[2] * invA0;
            if (std::isfinite(nb0) && std::fabs(na2) < 0.999999 && std::fabs(na1) < 1.0 + na2 - 1e-9) {
                bestB0 = nb0; bestB1 = nb1; bestB2 = nb2; bestA1 = na1; bestA2 = na2;
                hasBest = true;
                q1Prev = q1; q2Prev = q2;
            }
        }
    }

    if (!hasBest) {
        computeRbjShelfCoeffs(sr, fc, safeQ, clampedGain, isHigh, out);
        return true;
    }
    if (isCut) {
        double invB0 = 1.0 / bestB0;
        out[0] = invB0; out[1] = bestA1 * invB0; out[2] = bestA2 * invB0;
        out[3] = bestB1 * invB0; out[4] = bestB2 * invB0;
    } else {
        out[0] = bestB0; out[1] = bestB1; out[2] = bestB2;
        out[3] = bestA1; out[4] = bestA2;
    }
    return true;
}

static inline double coeffsMagDb(const double c[5], double sr, double freqHz) {
    double f = clampd(freqHz, 10.0, sr * 0.495);
    double w = kTwoPi * f / sr;
    double cw = std::cos(w);
    double sw = std::sin(w);
    double c2w = cw * cw - sw * sw;
    double s2w = 2.0 * sw * cw;
    double nr = c[0] + c[1] * cw + c[2] * c2w;
    double ni = -(c[1] * sw + c[2] * s2w);
    double dr = 1.0 + c[3] * cw + c[4] * c2w;
    double di = -(c[3] * sw + c[4] * s2w);
    double magSq = clampd((nr * nr + ni * ni) / std::max(1e-18, dr * dr + di * di), 1e-12, 1e12);
    return 10.0 * std::log10(magSq);
}

static inline float dbToLin(float db) {
    return std::pow(10.0f, db * 0.05f);
}

static inline float wordsToFloat(uint32_t w) {
    float f = 0.0f;
    std::memcpy(&f, &w, sizeof(float));
    return std::isfinite(f) ? f : 0.0f;
}

struct ParametricBand {
    float freqHz = 1000.0f;
    float gainDb = 0.0f;
    float q = 1.41f;
    uint8_t type = kBandPeaking;
    uint8_t channel = kChanStereo;
    bool enabled = false;

    bool isAudiblyActive() const {
        if (!enabled) return false;
        if (type == kBandLowPass || type == kBandHighPass || type == kBandBandPass) return true;
        return std::fabs(gainDb) >= 0.05f;
    }
};

struct DspSnapshot {
    bool masterBypass = false;
    bool liveBroadcastBypass = false;
    float pitchFactor = 1.0f;

    float tapeWobble = 0.0f;
    float vinylCrackle = 0.0f;

    uint8_t reverbSpace = kReverbHall;
    float reverbWet = 0.0f;
    float reverbDecaySec = 2.8f;
    float reverbPreDelayMs = 20.0f;
    float reverbHfDampingHz = 8000.0f;

    bool delayPingPong = true;
    float delayMix = 0.0f;
    float delayTimeMs = 320.0f;
    float delayFeedback = 0.42f;
    float delayToneHz = 4500.0f;

    uint8_t stutterShape = kStutterSquare;
    float stutterDepth = 0.0f;
    float stutterRateHz = 8.0f;
    float autoPanDepth = 0.0f;
    float autoPanRateHz = 1.5f;

    float overdrive = 0.0f;
    float bitcrusher = 0.0f;
    float chorusMix = 0.0f;
    float chorusRateHz = 1.2f;

    bool toneEnabled = true;
    float bassGainDb = 0.0f;
    float bassFreqHz = 95.0f;
    float bassQ = 0.71f;
    float trebleGainDb = 0.0f;
    float trebleFreqHz = 6500.0f;
    float trebleQ = 0.71f;

    float compMix = 0.0f;
    float compThresholdDb = -18.0f;
    float compRatio = 4.0f;
    float compMakeupDb = 0.0f;
    float compAttackMs = 10.0f;
    float compReleaseMs = 180.0f;

    bool spatial8d = false;
    float stereoPan = 0.0f;
    float stereoWidth = 1.0f;
    float orbit8dSpeedHz = 0.14f;
    bool monoDownmix = false;
    bool swapChannels = false;
    uint8_t monoMode = 0; // 0=sum, 1=left, 2=right
    float monoBassHz = 0.0f;
    float stereoExpander = 0.0f;
    float centerFocusDb = 0.0f;
    float crossfeedLevel = 0.0f;

    bool eqEnabled = true;
    bool eqModeParametric = false;
    uint8_t graphicBandCount = 10;
    std::array<float, kMaxGraphicBands> graphicBandsDb{};
    uint8_t parametricCount = 0;
    std::array<ParametricBand, kMaxParametricBands> parametricBands{};

    float preampDb = 0.0f;
    bool limiterEnabled = true;
    float limiterThresholdDb = -0.3f;

    uint8_t filterType = kFilterOff;
    float filterCutoffNorm = 1.0f;
    float filterResonanceQ = 1.0f;

    float autoEqPreampDb = 0.0f;
    std::array<float, kMaxAutoEqIsoBands> autoEqIsoBandsDb{};
    uint8_t autoEqFilterCount = 0;
    std::array<ParametricBand, kMaxAutoEqFilters> autoEqFilters{};

    float volumeBoost = 1.0f;
    float preciseFineGainDb = 0.0f;

    bool isBypassed() const {
        return masterBypass || liveBroadcastBypass;
    }

    bool isCompletelyNeutral() const {
        if (volumeBoost > 1.005f) return false;
        if (std::fabs(preciseFineGainDb) > 0.02f) return false;
        if (isBypassed()) return true;
        if (std::fabs(pitchFactor - 1.0f) > 0.002f) return false;
        if (tapeWobble > 0.005f || vinylCrackle > 0.005f) return false;
        if (reverbWet > 0.005f || delayMix > 0.005f) return false;
        if (stutterDepth > 0.005f || autoPanDepth > 0.005f) return false;
        if (overdrive > 0.005f || bitcrusher > 0.005f || chorusMix > 0.005f) return false;
        if (toneEnabled && (std::fabs(bassGainDb) > 0.05f || std::fabs(trebleGainDb) > 0.05f)) return false;
        if (compMix > 0.005f) return false;
        if (spatial8d || std::fabs(stereoPan) > 0.01f || std::fabs(stereoWidth - 1.0f) > 0.01f) return false;
        if (monoDownmix || swapChannels) return false;
        if (monoBassHz >= 50.0f || stereoExpander > 0.005f || std::fabs(centerFocusDb) > 0.05f || crossfeedLevel > 0.005f) return false;
        if (std::fabs(preampDb) > 0.05f) return false;
        if (limiterEnabled) return false;
        if (filterType != kFilterOff) return false;
        if (eqEnabled) {
            if (eqModeParametric) {
                for (uint32_t i = 0; i < parametricCount && i < kMaxParametricBands; ++i) {
                    if (parametricBands[i].isAudiblyActive()) return false;
                }
            } else {
                uint32_t cnt = std::min<uint32_t>(graphicBandCount, kMaxGraphicBands);
                for (uint32_t i = 0; i < cnt; ++i) {
                    if (std::fabs(graphicBandsDb[i]) > 0.05f) return false;
                }
            }
        }
        if (autoEqFilterCount > 0) {
            if (std::fabs(autoEqPreampDb) > 0.05f) return false;
            for (uint32_t i = 0; i < autoEqFilterCount && i < kMaxAutoEqFilters; ++i) {
                if (autoEqFilters[i].isAudiblyActive()) return false;
            }
        } else {
            for (float g : autoEqIsoBandsDb) {
                if (std::fabs(g) > 0.05f) return false;
            }
        }
        return true;
    }

    static DspSnapshot fromWireWords(const uint32_t* w, uint32_t count) {
        DspSnapshot s{};
        if (!w || count < kWordGraphicStart) return s;

        uint32_t flags = w[kWordFlags];
        s.masterBypass        = (flags & kFlagMasterBypass) != 0;
        s.liveBroadcastBypass = (flags & kFlagLiveBroadcastBypass) != 0;
        s.delayPingPong       = (flags & kFlagDelayPingPong) != 0;
        s.toneEnabled         = (flags & kFlagToneEnabled) != 0;
        s.spatial8d           = (flags & kFlagSpatial8d) != 0;
        s.monoDownmix         = (flags & kFlagMonoDownmix) != 0;
        s.swapChannels        = (flags & kFlagSwapChannels) != 0;
        s.eqEnabled           = (flags & kFlagEqEnabled) != 0;
        s.eqModeParametric    = (flags & kFlagEqModeParametric) != 0;
        s.limiterEnabled      = (flags & kFlagLimiterEnabled) != 0;
        s.monoMode            = static_cast<uint8_t>((flags >> kFlagMonoModeShift) & 0x3u);

        uint32_t enums = w[kWordEnums];
        s.reverbSpace      = static_cast<uint8_t>(enums & 0xFFu);
        s.stutterShape     = static_cast<uint8_t>((enums >> 8) & 0xFFu);
        s.filterType       = static_cast<uint8_t>((enums >> 16) & 0xFFu);
        uint8_t gCount     = static_cast<uint8_t>((enums >> 24) & 0xFFu);
        s.graphicBandCount = (gCount == 5 || gCount == 10 || gCount == 15 || gCount == 31) ? gCount : 10;

        uint32_t counts = w[kWordCounts];
        s.parametricCount   = static_cast<uint8_t>(std::min<uint32_t>(counts & 0xFFu, kMaxParametricBands));
        s.autoEqFilterCount = static_cast<uint8_t>(std::min<uint32_t>((counts >> 8) & 0xFFu, kMaxAutoEqFilters));

        s.pitchFactor = clampf(wordsToFloat(w[kWordPitchFactor]), 0.50f, 2.00f);
        if (s.pitchFactor <= 0.0f) s.pitchFactor = 1.0f;

        auto fAt = [&](uint32_t idx, float lo, float hi) -> float {
            return idx < count ? clampf(wordsToFloat(w[idx]), lo, hi) : lo;
        };

        uint32_t k = kWordScalarsStart;
        s.tapeWobble        = fAt(k++, 0.0f, 1.0f);
        s.vinylCrackle      = fAt(k++, 0.0f, 1.0f);
        s.reverbWet         = fAt(k++, 0.0f, 1.0f);
        s.reverbDecaySec    = fAt(k++, 0.3f, 10.0f);
        s.reverbPreDelayMs  = fAt(k++, 0.0f, 120.0f);
        s.reverbHfDampingHz = fAt(k++, 1200.0f, 18000.0f);
        s.delayMix          = fAt(k++, 0.0f, 1.0f);
        s.delayTimeMs       = fAt(k++, 20.0f, 1200.0f);
        s.delayFeedback     = fAt(k++, 0.0f, 0.90f);
        s.delayToneHz       = fAt(k++, 600.0f, 16000.0f);
        s.stutterDepth      = fAt(k++, 0.0f, 1.0f);
        s.stutterRateHz     = fAt(k++, 0.5f, 32.0f);
        s.autoPanDepth      = fAt(k++, 0.0f, 1.0f);
        s.autoPanRateHz     = fAt(k++, 0.05f, 12.0f);
        s.overdrive         = fAt(k++, 0.0f, 1.0f);
        s.bitcrusher        = fAt(k++, 0.0f, 1.0f);
        s.chorusMix         = fAt(k++, 0.0f, 1.0f);
        s.chorusRateHz      = fAt(k++, 0.1f, 8.0f);
        s.bassGainDb        = fAt(k++, -15.0f, 15.0f);
        s.bassFreqHz        = fAt(k++, 30.0f, 250.0f);
        s.bassQ             = fAt(k++, 0.25f, 4.0f);
        s.trebleGainDb      = fAt(k++, -15.0f, 15.0f);
        s.trebleFreqHz      = fAt(k++, 2000.0f, 16000.0f);
        s.trebleQ           = fAt(k++, 0.25f, 4.0f);
        s.compMix           = fAt(k++, 0.0f, 1.0f);
        s.compThresholdDb   = fAt(k++, -48.0f, 0.0f);
        s.compRatio         = fAt(k++, 1.0f, 20.0f);
        s.compMakeupDb      = fAt(k++, -12.0f, 24.0f);
        s.compAttackMs      = fAt(k++, 0.5f, 150.0f);
        s.compReleaseMs     = fAt(k++, 20.0f, 1000.0f);
        s.stereoPan         = fAt(k++, -1.0f, 1.0f);
        s.stereoWidth       = fAt(k++, 0.0f, 2.0f);
        s.orbit8dSpeedHz    = fAt(k++, 0.03f, 2.0f);
        s.preampDb          = fAt(k++, -24.0f, 18.0f);
        s.limiterThresholdDb = fAt(k++, -12.0f, 0.0f);
        s.filterCutoffNorm  = fAt(k++, 0.0f, 1.0f);
        s.filterResonanceQ  = fAt(k++, 0.5f, 12.0f);
        s.autoEqPreampDb    = fAt(k++, -20.0f, 12.0f);
        s.volumeBoost       = fAt(k++, 1.0f, 2.0f);
        s.preciseFineGainDb = fAt(k++, -18.0f, 6.0f);

        for (uint32_t i = 0; i < kMaxGraphicBands; ++i) {
            uint32_t idx = kWordGraphicStart + i;
            s.graphicBandsDb[i] = idx < count ? clampf(wordsToFloat(w[idx]), -24.0f, 24.0f) : 0.0f;
        }
        for (uint32_t i = 0; i < kMaxAutoEqIsoBands; ++i) {
            uint32_t idx = kWordAutoEqIsoStart + i;
            s.autoEqIsoBandsDb[i] = idx < count ? clampf(wordsToFloat(w[idx]), -24.0f, 24.0f) : 0.0f;
        }
        for (uint32_t i = 0; i < s.parametricCount; ++i) {
            uint32_t base = kWordParametricStart + i * 4u;
            if (base + 3u >= count) break;
            ParametricBand& b = s.parametricBands[i];
            b.freqHz  = clampf(wordsToFloat(w[base + 0u]), 20.0f, 20000.0f);
            b.gainDb  = clampf(wordsToFloat(w[base + 1u]), -24.0f, 24.0f);
            b.q       = clampf(wordsToFloat(w[base + 2u]), 0.1f, 18.0f);
            uint32_t meta = w[base + 3u];
            b.type    = static_cast<uint8_t>(meta & 0xFFu);
            b.channel = static_cast<uint8_t>((meta >> 8) & 0xFFu);
            b.enabled = ((meta >> 16) & 1u) != 0;
        }
        for (uint32_t i = 0; i < s.autoEqFilterCount; ++i) {
            uint32_t base = kWordAutoEqFiltStart + i * 4u;
            if (base + 3u >= count) break;
            ParametricBand& b = s.autoEqFilters[i];
            b.freqHz  = clampf(wordsToFloat(w[base + 0u]), 20.0f, 20000.0f);
            b.gainDb  = clampf(wordsToFloat(w[base + 1u]), -24.0f, 24.0f);
            b.q       = clampf(wordsToFloat(w[base + 2u]), 0.1f, 18.0f);
            uint32_t meta = w[base + 3u];
            b.type    = static_cast<uint8_t>(meta & 0xFFu);
            b.channel = static_cast<uint8_t>((meta >> 8) & 0xFFu);
            b.enabled = ((meta >> 16) & 1u) != 0;
        }
        s.monoBassHz     = kWordMonoBassHz < count ? clampf(wordsToFloat(w[kWordMonoBassHz]), 0.0f, 300.0f) : 0.0f;
        s.stereoExpander = kWordStereoExpander < count ? clampf(wordsToFloat(w[kWordStereoExpander]), 0.0f, 1.0f) : 0.0f;
        s.centerFocusDb  = kWordCenterFocusDb < count ? clampf(wordsToFloat(w[kWordCenterFocusDb]), -6.0f, 6.0f) : 0.0f;
        s.crossfeedLevel = kWordCrossfeedLevel < count ? clampf(wordsToFloat(w[kWordCrossfeedLevel]), 0.0f, 1.0f) : 0.0f;
        return s;
    }
};

struct StereoBiquad {
    double b0 = 1.0, b1 = 0.0, b2 = 0.0, a1 = 0.0, a2 = 0.0;
    double tb0 = 1.0, tb1 = 0.0, tb2 = 0.0, ta1 = 0.0, ta2 = 0.0;
    double db0 = 0.0, db1 = 0.0, db2 = 0.0, da1 = 0.0, da2 = 0.0;
    int rampRemaining = 0;
    double z1L = 0.0, z2L = 0.0, z1R = 0.0, z2R = 0.0;
    uint8_t channelMode = kChanStereo;
    bool active = false;
    bool targetActive = false;
    bool hasProcessed = false;

    void resetState() {
        z1L = z2L = z1R = z2R = 0.0;
        b0 = tb0; b1 = tb1; b2 = tb2; a1 = ta1; a2 = ta2;
        rampRemaining = 0;
        active = targetActive;
        hasProcessed = false;
    }

    void applyTarget(double nb0, double nb1, double nb2, double na1, double na2,
                     bool nextActive, uint8_t chan, int rampSamples) {
        if (!std::isfinite(nb0) || !std::isfinite(nb1) || !std::isfinite(nb2) ||
            !std::isfinite(na1) || !std::isfinite(na2) ||
            std::fabs(na2) >= 0.999999 || std::fabs(na1) >= 1.0 + na2 - 1e-9) {
            setPassthrough(rampSamples);
            return;
        }
        if (chan != channelMode && nextActive && active) {
            z1L = z2L = z1R = z2R = 0.0;
        }
        channelMode = chan;
        targetActive = nextActive;
        tb0 = nb0; tb1 = nb1; tb2 = nb2; ta1 = na1; ta2 = na2;

        bool unchanged = std::fabs(tb0 - b0) < 1e-12 &&
                         std::fabs(tb1 - b1) < 1e-12 &&
                         std::fabs(tb2 - b2) < 1e-12 &&
                         std::fabs(ta1 - a1) < 1e-12 &&
                         std::fabs(ta2 - a2) < 1e-12;
        if (unchanged) {
            rampRemaining = 0;
            active = nextActive;
            return;
        }
        if (!hasProcessed || rampSamples <= 1) {
            b0 = tb0; b1 = tb1; b2 = tb2; a1 = ta1; a2 = ta2;
            rampRemaining = 0;
            active = nextActive;
        } else {
            double invN = 1.0 / static_cast<double>(rampSamples);
            db0 = (tb0 - b0) * invN;
            db1 = (tb1 - b1) * invN;
            db2 = (tb2 - b2) * invN;
            da1 = (ta1 - a1) * invN;
            da2 = (ta2 - a2) * invN;
            rampRemaining = rampSamples;
            active = true;
        }
    }

    void setPassthrough(int rampSamples = 0) {
        applyTarget(1.0, 0.0, 0.0, 0.0, 0.0, false, channelMode, rampSamples);
    }

    void setPeaking(double sr, double freqHz, double q, double gainDb, uint8_t chan = kChanStereo, int rampSamples = 0) {
        double c[5];
        if (!computeOrfanidisPeakingCoeffs(sr, freqHz, q, gainDb, c)) {
            setPassthrough(rampSamples);
            return;
        }
        applyTarget(c[0], c[1], c[2], c[3], c[4], true, chan, rampSamples);
    }

    void setLowShelf(double sr, double freqHz, double gainDb, double q = 0.7071, uint8_t chan = kChanStereo, int rampSamples = 0) {
        double c[5];
        if (!computeMatchedShelfCoeffs(sr, freqHz, q, gainDb, false, c)) {
            setPassthrough(rampSamples);
            return;
        }
        applyTarget(c[0], c[1], c[2], c[3], c[4], true, chan, rampSamples);
    }

    void setHighShelf(double sr, double freqHz, double gainDb, double q = 0.7071, uint8_t chan = kChanStereo, int rampSamples = 0) {
        double c[5];
        if (!computeMatchedShelfCoeffs(sr, freqHz, q, gainDb, true, c)) {
            setPassthrough(rampSamples);
            return;
        }
        applyTarget(c[0], c[1], c[2], c[3], c[4], true, chan, rampSamples);
    }

    void setLowPass(double sr, double freqHz, double q, uint8_t chan = kChanStereo, int rampSamples = 0) {
        double safeSr = clampd(sr, 8000.0, 192000.0);
        double fc = clampd(freqHz, 15.0, safeSr * 0.49);
        double safeQ = clampd(q, 0.1, 18.0);
        double w0 = kTwoPi * fc / safeSr;
        if (fc >= 0.03 * safeSr) {
            double inv2Q = 0.5 / safeQ;
            double expNeg = std::exp(-inv2Q * w0);
            double na1 = (inv2Q <= 1.0)
                ? -2.0 * expNeg * std::cos(std::sqrt(1.0 - inv2Q * inv2Q) * w0)
                : -2.0 * expNeg * std::cosh(std::sqrt(inv2Q * inv2Q - 1.0) * w0);
            double na2 = std::exp(-2.0 * inv2Q * w0);
            double capA0 = (1.0 + na1 + na2) * (1.0 + na1 + na2);
            double capA1 = (1.0 - na1 + na2) * (1.0 - na1 + na2);
            double capA2 = -4.0 * na2;
            double sh = std::sin(0.5 * w0);
            double phi1 = sh * sh, phi0 = 1.0 - phi1;
            double dW0 = capA0 * phi0 + capA1 * phi1 + 4.0 * capA2 * phi0 * phi1;
            double r = kPi / w0, r2 = r * r, rOverQ = r / safeQ;
            double denNyq = (1.0 - r2) * (1.0 - r2) + rOverQ * rOverQ;
            double b0Sq = capA0, b1Sq = capA1 / std::max(1e-18, denNyq);
            double b2C = (safeQ * safeQ * dW0 - b0Sq * phi0 - b1Sq * phi1) / std::max(4.0 * phi0 * phi1, 1e-18);
            double sB0 = std::sqrt(std::max(0.0, b0Sq)), sB1 = std::sqrt(std::max(0.0, b1Sq));
            double w = 0.5 * (sB0 + sB1), sD = std::sqrt(std::max(0.0, w * w + b2C));
            applyTarget(0.5 * (w + sD), 0.5 * (sB0 - sB1), 0.5 * (w - sD), na1, na2, true, chan, rampSamples);
            return;
        }
        double cosW0 = std::cos(w0);
        double alpha = std::sin(w0) / (2.0 * safeQ);
        double invA0 = 1.0 / (1.0 + alpha);
        double nb0 = ((1.0 - cosW0) * 0.5) * invA0;
        applyTarget(nb0, (1.0 - cosW0) * invA0, nb0, (-2.0 * cosW0) * invA0, (1.0 - alpha) * invA0, true, chan, rampSamples);
    }

    void setHighPass(double sr, double freqHz, double q, uint8_t chan = kChanStereo, int rampSamples = 0) {
        double safeSr = clampd(sr, 8000.0, 192000.0);
        double fc = clampd(freqHz, 15.0, safeSr * 0.49);
        double safeQ = clampd(q, 0.1, 18.0);
        double w0 = kTwoPi * fc / safeSr;
        if (fc >= 0.03 * safeSr) {
            double inv2Q = 0.5 / safeQ;
            double expNeg = std::exp(-inv2Q * w0);
            double na1 = (inv2Q <= 1.0)
                ? -2.0 * expNeg * std::cos(std::sqrt(1.0 - inv2Q * inv2Q) * w0)
                : -2.0 * expNeg * std::cosh(std::sqrt(inv2Q * inv2Q - 1.0) * w0);
            double na2 = std::exp(-2.0 * inv2Q * w0);
            double capA0 = (1.0 + na1 + na2) * (1.0 + na1 + na2);
            double capA1 = (1.0 - na1 + na2) * (1.0 - na1 + na2);
            double capA2 = -4.0 * na2;
            double sh = std::sin(0.5 * w0);
            double phi1 = sh * sh, phi0 = 1.0 - phi1;
            double dW0 = capA0 * phi0 + capA1 * phi1 + 4.0 * capA2 * phi0 * phi1;
            double k = safeQ * std::sqrt(std::max(0.0, dW0)) / std::max(4.0 * phi1, 1e-12);
            applyTarget(k, -2.0 * k, k, na1, na2, true, chan, rampSamples);
            return;
        }
        double cosW0 = std::cos(w0);
        double alpha = std::sin(w0) / (2.0 * safeQ);
        double invA0 = 1.0 / (1.0 + alpha);
        double nb0 = ((1.0 + cosW0) * 0.5) * invA0;
        applyTarget(nb0, -(1.0 + cosW0) * invA0, nb0, (-2.0 * cosW0) * invA0, (1.0 - alpha) * invA0, true, chan, rampSamples);
    }

    void setBandPass(double sr, double freqHz, double q, uint8_t chan = kChanStereo, int rampSamples = 0) {
        double safeSr = clampd(sr, 8000.0, 192000.0);
        double fc = clampd(freqHz, 15.0, safeSr * 0.49);
        double safeQ = clampd(q, 0.1, 18.0);
        double w0 = kTwoPi * fc / safeSr;
        if (fc >= 0.03 * safeSr) {
            double inv2Q = 0.5 / safeQ;
            double expNeg = std::exp(-inv2Q * w0);
            double na1 = (inv2Q <= 1.0)
                ? -2.0 * expNeg * std::cos(std::sqrt(1.0 - inv2Q * inv2Q) * w0)
                : -2.0 * expNeg * std::cosh(std::sqrt(inv2Q * inv2Q - 1.0) * w0);
            double na2 = std::exp(-2.0 * inv2Q * w0);
            double capA0 = (1.0 + na1 + na2) * (1.0 + na1 + na2);
            double capA1 = (1.0 - na1 + na2) * (1.0 - na1 + na2);
            double capA2 = -4.0 * na2;
            double sh = std::sin(0.5 * w0);
            double phi1 = sh * sh, phi0 = 1.0 - phi1;
            double dW0 = capA0 * phi0 + capA1 * phi1 + 4.0 * capA2 * phi0 * phi1;
            double r = kPi / w0, r2 = r * r, rOverQ = r / safeQ;
            double denNyq = (1.0 - r2) * (1.0 - r2) + rOverQ * rOverQ;
            double b1Sq = capA1 * (rOverQ * rOverQ) / std::max(1e-18, denNyq);
            double b2C = (dW0 - b1Sq * phi1) / std::max(4.0 * phi0 * phi1, 1e-18);
            double w = 0.5 * std::sqrt(std::max(0.0, b1Sq)), sD = std::sqrt(std::max(0.0, w * w + b2C));
            applyTarget(0.5 * (w + sD), -w, 0.5 * (w - sD), na1, na2, true, chan, rampSamples);
            return;
        }
        double cosW0 = std::cos(w0);
        double alpha = std::sin(w0) / (2.0 * safeQ);
        double invA0 = 1.0 / (1.0 + alpha);
        applyTarget(alpha * invA0, 0.0, -alpha * invA0, (-2.0 * cosW0) * invA0, (1.0 - alpha) * invA0, true, chan, rampSamples);
    }

    void setFromSpec(double sr, const ParametricBand& spec, int rampSamples = 0) {
        if (!spec.isAudiblyActive()) { setPassthrough(rampSamples); return; }
        switch (spec.type) {
            case kBandLowShelf:  setLowShelf(sr, spec.freqHz, spec.gainDb, spec.q, spec.channel, rampSamples); break;
            case kBandHighShelf: setHighShelf(sr, spec.freqHz, spec.gainDb, spec.q, spec.channel, rampSamples); break;
            case kBandLowPass:   setLowPass(sr, spec.freqHz, spec.q, spec.channel, rampSamples); break;
            case kBandHighPass:  setHighPass(sr, spec.freqHz, spec.q, spec.channel, rampSamples); break;
            case kBandBandPass:  setBandPass(sr, spec.freqHz, spec.q, spec.channel, rampSamples); break;
            default:             setPeaking(sr, spec.freqHz, spec.q, spec.gainDb, spec.channel, rampSamples); break;
        }
    }

    inline void process64(double& l, double& r) {
        if (!active) return;
        hasProcessed = true;
        if (rampRemaining > 0) {
            b0 += db0; b1 += db1; b2 += db2; a1 += da1; a2 += da2;
            if (--rampRemaining == 0) {
                b0 = tb0; b1 = tb1; b2 = tb2; a1 = ta1; a2 = ta2;
                active = targetActive;
                if (!active) { z1L = z2L = z1R = z2R = 0.0; }
            }
        }
        if (channelMode != kChanRight) {
            double yL = b0 * l + z1L;
            z1L = safeDouble(b1 * l - a1 * yL + z2L);
            z2L = safeDouble(b2 * l - a2 * yL);
            l = yL;
        }
        if (channelMode != kChanLeft) {
            double yR = b0 * r + z1R;
            z1R = safeDouble(b1 * r - a1 * yR + z2R);
            z2R = safeDouble(b2 * r - a2 * yR);
            r = yR;
        }
    }
};

// Studio-grade stereo 1024-point 75%-overlap STFT Phase Vocoder pitch shifter.
// Eliminates the rhythmic grain-splice stutter & -3 dB tremolo of time-domain
// delay-line pitch shifters, with zero-latency bypass when |pitch - 1.0| < 0.002.
class StereoPitchShifter {
public:
    static constexpr int kFftSize = 1024;
    static constexpr int kHalfBins = kFftSize / 2 + 1; // 513
    static constexpr int kOversample = 4;
    static constexpr int kHopSize = kFftSize / kOversample; // 256 (5.33 ms @ 48 kHz)
    static constexpr int kLog2N = 10;

    StereoPitchShifter() {
        initTables();
        reset();
    }

    void configure(int sampleRate) {
        sampleRate_ = std::max(8000, sampleRate);
        reset();
    }

    void reset() {
        for (int c = 0; c < 2; ++c) {
            ch_[c].inFifo.fill(0.0f);
            ch_[c].outAccum.fill(0.0f);
            ch_[c].outFifo.fill(0.0f);
            ch_[c].lastPhase.fill(0.0f);
            ch_[c].sumPhase.fill(0.0f);
        }
        rover_ = kFftSize - kHopSize;
        wasActive_ = false;
    }

    inline void process(float& l, float& r, float pitchFactor) {
        if (std::fabs(pitchFactor - 1.0f) < 0.002f) {
            if (wasActive_) reset();
            return;
        }
        wasActive_ = true;

        ch_[0].inFifo[rover_] = l;
        ch_[1].inFifo[rover_] = r;

        int outIdx = rover_ - (kFftSize - kHopSize);
        l = ch_[0].outFifo[outIdx];
        r = ch_[1].outFifo[outIdx];

        rover_++;
        if (rover_ >= kFftSize) {
            rover_ = kFftSize - kHopSize;
            processChannelFrame(ch_[0], pitchFactor);
            processChannelFrame(ch_[1], pitchFactor);
        }
    }

private:
    struct ChannelState {
        std::array<float, kFftSize> inFifo{};
        std::array<float, kFftSize * 2> outAccum{};
        std::array<float, kHopSize> outFifo{};
        std::array<float, kHalfBins> lastPhase{};
        std::array<float, kHalfBins> sumPhase{};
    };

    void initTables() {
        for (int i = 0; i < kFftSize; ++i) {
            window_[i] = 0.5f * (1.0f - std::cos(static_cast<float>(kTwoPi) * static_cast<float>(i) / static_cast<float>(kFftSize)));
        }
        for (int i = 0; i < kFftSize / 2; ++i) {
            double ang = -kTwoPi * static_cast<double>(i) / static_cast<double>(kFftSize);
            twRe_[i] = static_cast<float>(std::cos(ang));
            twIm_[i] = static_cast<float>(std::sin(ang));
        }
        for (int i = 0; i < kFftSize; ++i) {
            int rev = 0;
            int x = i;
            for (int b = 0; b < kLog2N; ++b) {
                rev = (rev << 1) | (x & 1);
                x >>= 1;
            }
            bitRev_[i] = static_cast<uint16_t>(rev);
        }
    }

    void runFft(float* re, float* im, bool inverse) const {
        for (int i = 0; i < kFftSize; ++i) {
            int j = bitRev_[i];
            if (i < j) {
                std::swap(re[i], re[j]);
                std::swap(im[i], im[j]);
            }
        }
        for (int len = 2; len <= kFftSize; len <<= 1) {
            int half = len >> 1;
            int step = kFftSize / len;
            for (int i = 0; i < kFftSize; i += len) {
                int twIdx = 0;
                for (int j = 0; j < half; ++j) {
                    float wr = twRe_[twIdx];
                    float wi = inverse ? -twIm_[twIdx] : twIm_[twIdx];
                    twIdx += step;
                    int u = i + j;
                    int v = u + half;
                    float tr = re[v] * wr - im[v] * wi;
                    float ti = re[v] * wi + im[v] * wr;
                    re[v] = re[u] - tr;
                    im[v] = im[u] - ti;
                    re[u] += tr;
                    im[u] += ti;
                }
            }
        }
        if (inverse) {
            constexpr float invN = 1.0f / static_cast<float>(kFftSize);
            for (int i = 0; i < kFftSize; ++i) {
                re[i] *= invN;
                im[i] *= invN;
            }
        }
    }

    static inline float wrapPhase(float p) {
        constexpr float pi = static_cast<float>(kPi);
        int q = static_cast<int>(p / pi);
        if (q >= 0) q += (q & 1);
        else        q -= (q & 1);
        return p - pi * static_cast<float>(q);
    }

    void processChannelFrame(ChannelState& st, float pitchFactor) {
        constexpr float expPhase = static_cast<float>(kTwoPi) / static_cast<float>(kOversample);
        constexpr float freqScale = static_cast<float>(kOversample) / static_cast<float>(kTwoPi);
        // Exact COLA gain for 75%-overlap Hann analysis + Hann synthesis: sum(w^2) == 1.5
        constexpr float olaNorm = 1.0f / 1.5f;

        for (int i = 0; i < kFftSize; ++i) {
            fftRe_[i] = st.inFifo[i] * window_[i];
            fftIm_[i] = 0.0f;
        }
        runFft(fftRe_.data(), fftIm_.data(), false);

        // Analysis: magnitude & true bin frequency
        for (int k = 0; k < kHalfBins; ++k) {
            float re = fftRe_[k];
            float im = fftIm_[k];
            float mag = std::sqrt(re * re + im * im);
            float phase = std::atan2(im, re);

            float dp = phase - st.lastPhase[k];
            st.lastPhase[k] = phase;
            dp -= static_cast<float>(k) * expPhase;
            dp = wrapPhase(dp);
            anaMag_[k] = mag;
            anaFreq_[k] = static_cast<float>(k) + dp * freqScale;
        }

        // Pitch mapping (dominant-bin frequency selection avoids smearing)
        synMag_.fill(0.0f);
        synFreq_.fill(0.0f);
        synPeakMag_.fill(0.0f);
        for (int k = 0; k < kHalfBins; ++k) {
            int dst = static_cast<int>(std::lrint(static_cast<float>(k) * pitchFactor));
            if (dst >= 0 && dst < kHalfBins) {
                float m = anaMag_[k];
                synMag_[dst] += m;
                if (m >= synPeakMag_[dst]) {
                    synPeakMag_[dst] = m;
                    synFreq_[dst] = anaFreq_[k] * pitchFactor;
                }
            }
        }

        // Synthesis with continuous phase accumulation
        for (int k = 0; k < kHalfBins; ++k) {
            float m = synMag_[k];
            if (m > 1e-9f) {
                float adv = synFreq_[k] * expPhase;
                float ph = wrapPhase(st.sumPhase[k] + adv);
                st.sumPhase[k] = ph;
                fftRe_[k] = m * std::cos(ph);
                fftIm_[k] = m * std::sin(ph);
            } else {
                st.sumPhase[k] = wrapPhase(st.sumPhase[k] + static_cast<float>(k) * expPhase);
                fftRe_[k] = 0.0f;
                fftIm_[k] = 0.0f;
            }
        }
        // Hermitian symmetry for real-valued IFFT output
        fftIm_[0] = 0.0f;
        fftIm_[kFftSize / 2] = 0.0f;
        for (int k = 1; k < kFftSize / 2; ++k) {
            fftRe_[kFftSize - k] = fftRe_[k];
            fftIm_[kFftSize - k] = -fftIm_[k];
        }

        runFft(fftRe_.data(), fftIm_.data(), true);

        // Windowed overlap-add into output accumulator
        for (int i = 0; i < kFftSize; ++i) {
            st.outAccum[i] += fftRe_[i] * window_[i] * olaNorm;
        }
        for (int i = 0; i < kHopSize; ++i) {
            st.outFifo[i] = safeSample(st.outAccum[i]);
        }
        // Shift accumulator & input FIFO by kHopSize
        std::memmove(st.outAccum.data(), st.outAccum.data() + kHopSize, kFftSize * sizeof(float));
        std::memset(st.outAccum.data() + kFftSize, 0, kHopSize * sizeof(float));
        std::memmove(st.inFifo.data(), st.inFifo.data() + kHopSize, (kFftSize - kHopSize) * sizeof(float));
    }

    int sampleRate_ = 48000;
    int rover_ = kFftSize - kHopSize;
    bool wasActive_ = false;
    std::array<ChannelState, 2> ch_{};

    // Shared scratch buffers & precomputed tables (single-threaded audio process())
    std::array<float, kFftSize> window_{};
    std::array<float, kFftSize / 2> twRe_{};
    std::array<float, kFftSize / 2> twIm_{};
    std::array<uint16_t, kFftSize> bitRev_{};
    std::array<float, kFftSize> fftRe_{};
    std::array<float, kFftSize> fftIm_{};
    std::array<float, kHalfBins> anaMag_{};
    std::array<float, kHalfBins> anaFreq_{};
    std::array<float, kHalfBins> synMag_{};
    std::array<float, kHalfBins> synFreq_{};
    std::array<float, kHalfBins> synPeakMag_{};
};

// Lightweight fixed-coefficient Direct-Form-II-Transposed stereo biquad for constant-0dB-peak pinna bands.
class FixedStereoBiquad {
public:
    void configureBpf0dB(double sr, double freqHz, double q) {
        double safeF = clampd(freqHz, 60.0, sr * 0.44);
        double w0 = kTwoPi * safeF / sr;
        double alpha = std::sin(w0) / (2.0 * std::max(0.25, q));
        double invA0 = 1.0 / (1.0 + alpha);
        b0_ = static_cast<float>(alpha * invA0);
        b2_ = static_cast<float>(-alpha * invA0);
        a1_ = static_cast<float>(-2.0 * std::cos(w0) * invA0);
        a2_ = static_cast<float>((1.0 - alpha) * invA0);
    }

    void reset() {
        z1L_ = z2L_ = z1R_ = z2R_ = 0.0f;
    }

    inline float processL(float x) {
        float y = b0_ * x + z1L_;
        z1L_ = safeSample(-a1_ * y + z2L_);
        z2L_ = safeSample(b2_ * x - a2_ * y);
        return y;
    }

    inline float processR(float x) {
        float y = b0_ * x + z1R_;
        z1R_ = safeSample(-a1_ * y + z2R_);
        z2R_ = safeSample(b2_ * x - a2_ * y);
        return y;
    }

private:
    float b0_ = 0.0f, b2_ = 0.0f, a1_ = 0.0f, a2_ = 0.0f;
    float z1L_ = 0.0f, z2L_ = 0.0f, z1R_ = 0.0f, z2R_ = 0.0f;
};

// First-order Schroeder allpass diffuser for lush reverb input density (1:1 LarrbiDspCore parity).
struct AllpassLine {
    std::vector<float> buf;
    int idx = 0;

    explicit AllpassLine(int len = 241) : buf(std::max(8, len), 0.0f), idx(0) {}

    void resize(int len) {
        int safe = std::max(8, len);
        if (static_cast<int>(buf.size()) != safe) {
            buf.assign(safe, 0.0f);
            idx = 0;
        }
    }

    void clear() {
        std::fill(buf.begin(), buf.end(), 0.0f);
        idx = 0;
    }

    inline float process(float input, float gain) {
        float delayed = buf[idx];
        float v = safeSample(input + delayed * gain);
        buf[idx] = v;
        if (++idx >= static_cast<int>(buf.size())) idx = 0;
        return delayed - v * gain;
    }
};

class LarrbiNativeDsp {
public:
    static constexpr int kMaxDelaySamples = 72000;
    static constexpr int kTapeBufSize = 2048;
    static constexpr int kChorusBufSize = 4096;
    static constexpr int kPreDelayBufSize = 16384;
    static constexpr int kErBufSize = 24576;
    static constexpr int kItdBufSize = 256;
    static constexpr int kCfBufSize = 256;
    static constexpr int kFdnMaxCap = 12288;

    LarrbiNativeDsp() {
        configureSampleRate(48000);
    }

    void configureSampleRate(int sr) {
        sampleRate_ = std::max(8000, std::min(192000, sr));
        pitchShifter_.configure(sampleRate_);

        delayLen_ = std::max(24000, std::min(kMaxDelaySamples, static_cast<int>(sampleRate_ * 1.5)));
        delayL_.assign(delayLen_, 0.0f);
        delayR_.assign(delayLen_, 0.0f);

        double srScale = static_cast<double>(sampleRate_) / 48000.0;
        apL1_.resize(std::max(16, static_cast<int>(std::lround(241.0 * srScale))));
        apL2_.resize(std::max(16, static_cast<int>(std::lround(577.0 * srScale))));
        apR1_.resize(std::max(16, static_cast<int>(std::lround(263.0 * srScale))));
        apR2_.resize(std::max(16, static_cast<int>(std::lround(613.0 * srScale))));
        apSide1_.resize(std::max(8, static_cast<int>(std::lround(37.0 * srScale))));
        apSide2_.resize(std::max(12, static_cast<int>(std::lround(79.0 * srScale))));

        orbitErLen_ = std::max(512, static_cast<int>(std::lround(sampleRate_ * 0.042)));
        orbitErL_.assign(orbitErLen_, 0.0f);
        orbitErR_.assign(orbitErLen_, 0.0f);
        orbitErPos_ = 0;
        orbitFrontBpf_.configureBpf0dB(static_cast<double>(sampleRate_), 3800.0, 1.10);
        orbitRearNotchBpf_.configureBpf0dB(static_cast<double>(sampleRate_), 7400.0, 2.20);
        orbitRearWarmBpf_.configureBpf0dB(static_cast<double>(sampleRate_), 1200.0, 1.20);

        for (int i = 0; i < 8; ++i) {
            fdnBuf_[i].assign(kFdnMaxCap, 0.0f);
            fdnLen_[i] = 2048;
            fdnPos_[i] = 0;
            fdnGain_[i] = 0.85f;
            fdnLp_[i] = 0.0f;
        }
        lastReverbSpace_ = 255;
        lastReverbDecay_ = -1.0f;
        lastReverbDamp_ = -1.0f;

        dedLimLookaheadLen_ = std::max(16, static_cast<int>(std::lround(sampleRate_ * 0.0030)));
        dedLimAudioDelayLen_ = dedLimLookaheadLen_ + 5;
        dedLimDelayL_.assign(dedLimAudioDelayLen_, 0.0f);
        dedLimDelayR_.assign(dedLimAudioDelayLen_, 0.0f);
        dedLimDelayWrite_ = 0;
        dedDequeCap_ = dedLimLookaheadLen_ + 4;
        dedPeakIdx_.assign(dedDequeCap_, 0);
        dedPeakVal_.assign(dedDequeCap_, 0.0f);
        dedPeakHead_ = 0;
        dedPeakTail_ = 0;
        dedSampleCounter_ = 0;
        dedLimHoldCounter_ = 0;
        int b1Len = std::max(4, dedLimLookaheadLen_ / 2);
        int b2Len = std::max(4, dedLimLookaheadLen_ - b1Len);
        dedLimBox1_.assign(b1Len, 1.0f);
        dedLimBox2_.assign(b2Len, 1.0f);
        dedLimBox1Sum_ = static_cast<double>(b1Len);
        dedLimBox2Sum_ = static_cast<double>(b2Len);
        dedLimBox1Idx_ = 0;
        dedLimBox2Idx_ = 0;
        dedTpRingL_.fill(0.0f);
        dedTpRingR_.fill(0.0f);
        dedTpWrite_ = 0;

        int bgDelLen = std::max(1, dedLimLookaheadLen_ - 1);
        bassGuardDelLoL_.assign(bgDelLen, 0.0f);
        bassGuardDelLoR_.assign(bgDelLen, 0.0f);
        bassGuardDelHiL_.assign(bgDelLen, 0.0f);
        bassGuardDelHiR_.assign(bgDelLen, 0.0f);
        bassGuardDelWrite_ = 0;
        bassGuardPeakIdx_.assign(dedDequeCap_, 0);
        bassGuardPeakVal_.assign(dedDequeCap_, 0.0f);
        bassGuardPeakHead_ = bassGuardPeakTail_ = 0;
        bassGuardBox1_.assign(b1Len, 1.0f);
        bassGuardBox2_.assign(b2Len, 1.0f);
        bassGuardBox1Sum_ = static_cast<double>(b1Len);
        bassGuardBox2Sum_ = static_cast<double>(b2Len);
        bassGuardBox1Idx_ = bassGuardBox2Idx_ = 0;
        bassGuardLp1L_ = bassGuardLp2L_ = bassGuardHp1L_ = bassGuardHp2L_ = 0.0f;
        bassGuardLp1R_ = bassGuardLp2R_ = bassGuardHp1R_ = bassGuardHp2R_ = 0.0f;
        bassGuardEnv_ = 1.0f;
        bassGuardHoldCounter_ = 0;

        resetState();
        rebuildFilters(params_);
    }

    void resetState() {
        pitchShifter_.reset();
        tapeL_.fill(0.0f); tapeR_.fill(0.0f); tapePos_ = 0;
        wobblePhaseSlow_ = 0.0; wobblePhaseFast_ = 0.0;
        vinylPink_ = 0.0f; vinylPopEnvL_ = 0.0f; vinylPopEnvR_ = 0.0f;
        rngState_ = 0x13579BDFu;
        chorusL_.fill(0.0f); chorusR_.fill(0.0f); chorusPos_ = 0; chorusPhase_ = 0.0;
        std::fill(delayL_.begin(), delayL_.end(), 0.0f);
        std::fill(delayR_.begin(), delayR_.end(), 0.0f);
        delayPos_ = 0; delayToneLpL_ = delayToneLpR_ = 0.0f;
        preDelayL_.fill(0.0f); preDelayR_.fill(0.0f); preDelayPos_ = 0;
        erL_.fill(0.0f); erR_.fill(0.0f); erPos_ = 0;
        apL1_.clear(); apL2_.clear(); apR1_.clear(); apR2_.clear();
        for (int i = 0; i < 8; ++i) {
            std::fill(fdnBuf_[i].begin(), fdnBuf_[i].end(), 0.0f);
            fdnPos_[i] = 0;
            fdnLp_[i] = 0.0f;
        }
        stutterPhase_ = 0.0; stutterEnvSmoothed_ = 1.0f;
        autoPanPhase_ = 0.0; orbitPhase_ = 0.0;
        orbitSpeedSmoothed_ = clampd(static_cast<double>(params_.orbit8dSpeedHz), 0.05, 1.50);
        orbitMusicMultSmoothed_ = 1.0;
        orbitFastEnv_ = 0.0f; orbitMidEnv_ = 0.0f; orbitSlowRef_ = 0.18f;
        orbitGrooveEnv_ = 0.0f; orbitDepthSmoothed_ = 0.68f;
        orbitWetSmoothed_ = 0.0f;
        orbitBassLpL_ = orbitBassLpR_ = 0.0f;
        crushHoldL_ = crushHoldR_ = 0.0f; crushCounter_ = 0.0f;
        compEnv_ = 0.0f;
        itdL_.fill(0.0f); itdR_.fill(0.0f); itdPos_ = 0;
        hsPrevInL_ = hsPrevOutL_ = 0.0f;
        hsPrevInR_ = hsPrevOutR_ = 0.0f;
        orbitFrontBpf_.reset();
        orbitRearNotchBpf_.reset();
        orbitRearWarmBpf_.reset();
        rearLpL_ = rearLpR_ = 0.0f;
        std::fill(orbitErL_.begin(), orbitErL_.end(), 0.0f);
        std::fill(orbitErR_.begin(), orbitErR_.end(), 0.0f);
        orbitErPos_ = 0;
        orbitErLpL_ = orbitErLpR_ = 0.0f;
        monoBassLp1L_ = monoBassLp2L_ = 0.0f;
        monoBassLp1R_ = monoBassLp2R_ = 0.0f;
        apSide1_.clear(); apSide2_.clear();
        cfL_.fill(0.0f); cfR_.fill(0.0f); cfPos_ = 0;
        cfLpL_ = cfLpR_ = 0.0f;
        std::fill(dedLimDelayL_.begin(), dedLimDelayL_.end(), 0.0f);
        std::fill(dedLimDelayR_.begin(), dedLimDelayR_.end(), 0.0f);
        dedLimDelayWrite_ = 0;
        dedPeakHead_ = dedPeakTail_ = 0;
        dedSampleCounter_ = 0;
        dedLimHoldCounter_ = 0;
        std::fill(dedLimBox1_.begin(), dedLimBox1_.end(), 1.0f);
        std::fill(dedLimBox2_.begin(), dedLimBox2_.end(), 1.0f);
        dedLimBox1Sum_ = static_cast<double>(dedLimBox1_.size());
        dedLimBox2Sum_ = static_cast<double>(dedLimBox2_.size());
        dedLimBox1Idx_ = 0;
        dedLimBox2Idx_ = 0;
        dedTpRingL_.fill(0.0f);
        dedTpRingR_.fill(0.0f);
        dedTpWrite_ = 0;
        bassGuardLp1L_ = bassGuardLp2L_ = bassGuardHp1L_ = bassGuardHp2L_ = 0.0f;
        bassGuardLp1R_ = bassGuardLp2R_ = bassGuardHp1R_ = bassGuardHp2R_ = 0.0f;
        bassGuardEnv_ = 1.0f;
        bassGuardHoldCounter_ = 0;
        std::fill(bassGuardDelLoL_.begin(), bassGuardDelLoL_.end(), 0.0f);
        std::fill(bassGuardDelLoR_.begin(), bassGuardDelLoR_.end(), 0.0f);
        std::fill(bassGuardDelHiL_.begin(), bassGuardDelHiL_.end(), 0.0f);
        std::fill(bassGuardDelHiR_.begin(), bassGuardDelHiR_.end(), 0.0f);
        bassGuardDelWrite_ = 0;
        bassGuardPeakHead_ = bassGuardPeakTail_ = 0;
        std::fill(bassGuardBox1_.begin(), bassGuardBox1_.end(), 1.0f);
        std::fill(bassGuardBox2_.begin(), bassGuardBox2_.end(), 1.0f);
        bassGuardBox1Sum_ = static_cast<double>(bassGuardBox1_.size());
        bassGuardBox2Sum_ = static_cast<double>(bassGuardBox2_.size());
        bassGuardBox1Idx_ = bassGuardBox2Idx_ = 0;
        limGain_ = 1.0f;
        limSlowGain_ = 1.0f;
        preampSmoothed_ = 1.0;
        bassShelf_.resetState();
        trebleShelf_.resetState();
        subSonicGuard_.resetState();
        sweepFilter_.resetState();
        for (auto& b : eqBiquads_) b.resetState();
        for (auto& b : autoEqBiquads_) b.resetState();
    }

    void applyParams(const DspSnapshot& next) {
        params_ = next;
        rebuildFilters(params_);
    }

    int sampleRate() const { return sampleRate_; }

    void processStereoInterleaved(float* out, const float* in, size_t frames, bool accumulate) {
        if (frames == 0) return;

        if (params_.isCompletelyNeutral() && orbitWetSmoothed_ <= 0.0005f) {
            orbitWetSmoothed_ = 0.0f;
            if (!accumulate) {
                if (out != in) std::memcpy(out, in, frames * 2 * sizeof(float));
            } else {
                for (size_t i = 0; i < frames * 2; ++i) out[i] += in[i];
            }
            return;
        }

        const bool bypassed = params_.isBypassed();
        const double sr = static_cast<double>(sampleRate_);
        const double invSr = 1.0 / sr;
        const float srF = static_cast<float>(sr);

        const float pitchFactor = params_.pitchFactor;
        const bool pitchActive = !bypassed && std::fabs(pitchFactor - 1.0f) >= 0.002f;

        // Preamp + Precise Volume fine trim (smoothed 12 ms like LarrbiDspCore)
        const double targetPreampLin = std::pow(10.0, ((bypassed ? 0.0 : static_cast<double>(params_.preampDb)) + static_cast<double>(params_.preciseFineGainDb)) * 0.05);
        const double preampSmoothCoeff = 1.0 - std::exp(-1.0 / (0.012 * sr));
        const double autoEqPreampLin = (!bypassed && params_.autoEqFilterCount > 0) ? std::pow(10.0, static_cast<double>(params_.autoEqPreampDb) * 0.05) : 1.0;

        // Creative stage precomputed constants (1:1 LarrbiDspCore parity)
        const float wobbleBase = 0.006f * srF;
        const float wobbleDepth = params_.tapeWobble * 0.0042f * srF;

        const float driveAmt = 1.0f + 13.0f * std::pow(params_.overdrive, 1.35f);
        const float driveInvNorm = 1.0f / std::tanh(driveAmt);

        const float crushHoldStep = 1.0f + params_.bitcrusher * 19.0f;
        const float crushLevels = std::pow(2.0f, 16.0f - params_.bitcrusher * 12.2f);
        const float crushInvLevels = 1.0f / crushLevels;

        const float chorusBase = 0.011f * srF;
        const float chorusDepth = 0.005f * srF;
        const double chorusInc = kTwoPi * params_.chorusRateHz * invSr;

        const double stutterInc = params_.stutterRateHz * invSr;
        const float stutterSmoothCoeff = static_cast<float>(1.0 - std::exp(-1.0 / (0.0025 * sr)));
        const double autoPanInc = kTwoPi * params_.autoPanRateHz * invSr;
        const bool use8d = params_.spatial8d || orbitWetSmoothed_ > 0.0005f;
        const double orbitSpeedCoeff = 1.0 - std::exp(-1.0 / (0.060 * sr));
        const double orbitMusicMultCoeff = 1.0 - std::exp(-1.0 / (0.450 * sr));
        const float orbitFastAtkCoeff = static_cast<float>(1.0 - std::exp(-1.0 / (0.018 * sr)));
        const float orbitFastRelCoeff = static_cast<float>(1.0 - std::exp(-1.0 / (0.160 * sr)));
        const float orbitMidAtkCoeff = static_cast<float>(1.0 - std::exp(-1.0 / (0.250 * sr)));
        const float orbitMidRelCoeff = static_cast<float>(1.0 - std::exp(-1.0 / (0.700 * sr)));
        const float orbitSlowRefCoeff = static_cast<float>(1.0 - std::exp(-1.0 / (10.0 * sr)));
        const float orbitGrooveAtkCoeff = static_cast<float>(1.0 - std::exp(-1.0 / (0.550 * sr)));
        const float orbitGrooveRelCoeff = static_cast<float>(1.0 - std::exp(-1.0 / (1.600 * sr)));
        const float orbitDepthCoeff = static_cast<float>(1.0 - std::exp(-1.0 / (0.350 * sr)));
        const float orbitWetCoeff = static_cast<float>(1.0 - std::exp(-1.0 / (0.020 * sr)));
        const float orbitBassCoeff = clampf(static_cast<float>(1.0 - std::exp(-kTwoPi * 135.0 * invSr)), 0.001f, 0.45f);
        const float maxItdSamples = 0.000520f * srF;
        const float itdBaseDelay = maxItdSamples * 0.5f + 4.0f;
        const float hsK = static_cast<float>(2.0 * sr / (kTwoPi * 1100.0));
        const float hsInvDenom = 1.0f / (1.0f + hsK);
        const float hsA1 = (1.0f - hsK) * hsInvDenom;
        const float rearLpCoeff = static_cast<float>(1.0 - std::exp(-kTwoPi * 5800.0 * invSr));
        const float orbitErLpCoeff = static_cast<float>(1.0 - std::exp(-kTwoPi * 7800.0 * invSr));
        const int erTapOpp1 = std::max(1, std::min(orbitErLen_ - 2, static_cast<int>(std::lround(0.0113 * sr))));
        const int erTapOpp2 = std::max(1, std::min(orbitErLen_ - 2, static_cast<int>(std::lround(0.0217 * sr))));
        const int erTapSame1 = std::max(1, std::min(orbitErLen_ - 2, static_cast<int>(std::lround(0.0169 * sr))));
        const int erTapSame2 = std::max(1, std::min(orbitErLen_ - 2, static_cast<int>(std::lround(0.0311 * sr))));

        const bool useMono = params_.monoDownmix;
        const bool useWidth = std::fabs(params_.stereoWidth - 1.0f) > 0.01f;
        const bool useStereoX = params_.stereoExpander > 0.005f;
        const bool useCenterFocus = std::fabs(params_.centerFocusDb) > 0.05f;
        const bool useMonoBass = !useMono && (params_.monoBassHz >= 50.0f || (useStereoX && params_.monoBassHz < 1.0f));
        const bool useCrossfeed = !useMono && params_.crossfeedLevel > 0.005f;
        const float effectiveMonoBassHz = params_.monoBassHz >= 50.0f ? clampf(params_.monoBassHz, 50.0f, 300.0f) : 115.0f;
        const float monoBassCoeff = clampf(static_cast<float>(1.0 - std::exp(-kTwoPi * static_cast<double>(effectiveMonoBassHz) * invSr)), 0.001f, 0.45f);
        const float centerFocusLinear = useCenterFocus ? dbToLin(clampf(params_.centerFocusDb, -6.0f, 6.0f)) : 1.0f;
        const float cfLpCoeff = clampf(static_cast<float>(1.0 - std::exp(-kTwoPi * 700.0 * invSr)), 0.005f, 0.5f);
        const float cfDelaySamples = clampf(0.00026f * srF, 2.0f, static_cast<float>(kCfBufSize - 2));
        const float cfFeedGain = clampf(params_.crossfeedLevel, 0.0f, 1.0f) * 0.42f;
        const float cfDryGain = 1.0f - cfFeedGain * 0.32f;

        const float delaySamples = clampf(params_.delayTimeMs * 0.001f * srF, 16.0f, static_cast<float>(delayLen_ - 4));
        const float delaySamplesR = params_.delayPingPong ? clampf(delaySamples * 0.992f, 16.0f, static_cast<float>(delayLen_ - 4)) : delaySamples;
        const float delayLpCoeff = static_cast<float>(1.0 - std::exp(-kTwoPi * clampd(params_.delayToneHz, 400.0, sr * 0.44) * invSr));

        const int preDelaySamp = std::max(0, std::min(kPreDelayBufSize - 2,
            static_cast<int>(std::lround(params_.reverbPreDelayMs * 0.001 * sr))));
        const float reverbDryGain = static_cast<float>(std::cos(params_.reverbWet * 0.42 * kPi));
        const float reverbWetGain = static_cast<float>(std::sin(params_.reverbWet * 0.50 * kPi)) * 1.45f;
        const bool isReverseSpace = (params_.reverbSpace == kReverbReverse);
        float erScale = 1.0f;
        switch (params_.reverbSpace) {
            case kReverbRoom:      erScale = 0.55f; break;
            case kReverbCathedral: erScale = 1.45f; break;
            case kReverbPlate:     erScale = 0.70f; break;
            default:               erScale = 1.00f; break;
        }

        const float compAtkCoeff = static_cast<float>(std::exp(-1.0 / std::max(1.0, params_.compAttackMs * 0.001 * sr)));
        const float compRelCoeff = static_cast<float>(std::exp(-1.0 / std::max(1.0, params_.compReleaseMs * 0.001 * sr)));
        const float compMakeup = dbToLin(params_.compMakeupDb);

        const bool useLimiter = (!bypassed && params_.limiterEnabled) || params_.volumeBoost > 1.005f;
        const float limCeiling = dbToLin(clampf(params_.limiterThresholdDb, -12.0f, 0.0f));
        const float limTpGate = limCeiling * 0.45f;
        const float limFastRelCoeff = static_cast<float>(std::exp(-1.0 / (0.075 * sr)));
        const float limSlowRelCoeff = static_cast<float>(std::exp(-1.0 / (0.160 * sr)));
        const int limHoldSamples = std::max(1, static_cast<int>(std::lround(0.026 * sr)));
        const double lrG = std::tan(kPi * 160.0 / sr);
        const float bgXoverCoeff = clampf(static_cast<float>(lrG / (1.0 + lrG)), 0.001f, 0.45f);
        const float bgRelCoeff = static_cast<float>(std::exp(-1.0 / (0.180 * sr)));
        const int bgHoldSamples = std::max(1, static_cast<int>(std::lround(0.032 * sr)));
        const float volBoost = params_.volumeBoost;

        for (size_t i = 0; i < frames; ++i) {
            float l = safeSample(in[i * 2]);
            float r = safeSample(in[i * 2 + 1]);

            if (!bypassed) {
                // Stage 0: STFT Phase Vocoder Pitch Shift (0 ms bypass when Vector varispeed active!)
                if (pitchActive) {
                    pitchShifter_.process(l, r, pitchFactor);
                }

                // Stage 1: Tape Wobble & Vinyl Crackle (exact LarrbiDspCore parity)
                if (params_.tapeWobble > 0.005f) {
                    tapeL_[tapePos_] = l;
                    tapeR_[tapePos_] = r;
                    float mod = static_cast<float>(std::sin(wobblePhaseSlow_) * 0.72 + std::sin(wobblePhaseFast_) * 0.28);
                    float dSamp = wobbleBase + mod * wobbleDepth;
                    l = readLinearWrap(tapeL_, kTapeBufSize, tapePos_, dSamp);
                    r = readLinearWrap(tapeR_, kTapeBufSize, tapePos_, dSamp + 0.6f);
                    tapePos_ = (tapePos_ + 1) & (kTapeBufSize - 1);
                    wobblePhaseSlow_ += kTwoPi * 0.55 * invSr;
                    wobblePhaseFast_ += kTwoPi * 6.10 * invSr;
                    if (wobblePhaseSlow_ > kTwoPi) wobblePhaseSlow_ -= kTwoPi;
                    if (wobblePhaseFast_ > kTwoPi) wobblePhaseFast_ -= kTwoPi;
                }
                if (params_.vinylCrackle > 0.005f) {
                    float white = nextRandUnit() * 2.0f - 1.0f;
                    vinylPink_ = 0.965f * vinylPink_ + 0.035f * white;
                    float hiss = vinylPink_ * params_.vinylCrackle * 0.032f;
                    float popTrigger = nextRandUnit();
                    float threshold = 0.99935f - params_.vinylCrackle * 0.0016f;
                    if (popTrigger > threshold) {
                        float burst = (nextRandUnit() * 0.30f + 0.10f) * params_.vinylCrackle;
                        if (nextRandUnit() > 0.5f) vinylPopEnvL_ += burst;
                        else                       vinylPopEnvR_ += burst;
                    }
                    float popL = vinylPopEnvL_ * (nextRandUnit() * 2.0f - 1.0f);
                    float popR = vinylPopEnvR_ * (nextRandUnit() * 2.0f - 1.0f);
                    vinylPopEnvL_ *= 0.84f;
                    vinylPopEnvR_ *= 0.84f;
                    l += hiss + popL;
                    r += hiss + popR;
                }

                // Stage 2–5: 64-Bit Double-Precision Preamp, AutoEQ, Tone, EQ Bank & Sweep Filter
                {
                    double l64 = static_cast<double>(l);
                    double r64 = static_cast<double>(r);

                    // Stage 2A: Smooth Preamp + Precise Volume Trim
                    preampSmoothed_ += (targetPreampLin - preampSmoothed_) * preampSmoothCoeff;
                    l64 *= preampSmoothed_;
                    r64 *= preampSmoothed_;

                    // Stage 2B: Headphone AutoEQ
                    if (autoEqPreampLin != 1.0) {
                        l64 *= autoEqPreampLin;
                        r64 *= autoEqPreampLin;
                    }
                    for (int b = 0; b < activeAutoEqCount_; ++b) {
                        autoEqBiquads_[activeAutoEqSlots_[b]].process64(l64, r64);
                    }

                    // Stage 3: Tone Shaper
                    if (bassShelf_.active) bassShelf_.process64(l64, r64);
                    if (trebleShelf_.active) trebleShelf_.process64(l64, r64);

                    // Stage 4: 64-bit Orfanidis Graphic / Parametric EQ (persistent per-slot state)
                    for (int b = 0; b < activeEqCount_; ++b) {
                        eqBiquads_[activeEqSlots_[b]].process64(l64, r64);
                    }

                    // Stage 4B: 20 Hz Sub-Sonic DC/Excursion Guard (only active during heavy bass boost)
                    if (subSonicGuard_.active) subSonicGuard_.process64(l64, r64);

                    // Stage 5: Sweep Filter
                    if (sweepFilter_.active) sweepFilter_.process64(l64, r64);

                    l = static_cast<float>(l64);
                    r = static_cast<float>(r64);
                }

                // Stage 6: Overdrive, Bitcrusher, Stereo Chorus
                if (params_.overdrive > 0.005f) {
                    float bias = 0.06f * params_.overdrive;
                    float biasTanh = std::tanh(bias * driveAmt);
                    float satL = (std::tanh((l + bias) * driveAmt) - biasTanh) * driveInvNorm;
                    float satR = (std::tanh((r + bias) * driveAmt) - biasTanh) * driveInvNorm;
                    l += (satL - l) * params_.overdrive;
                    r += (satR - r) * params_.overdrive;
                }
                if (params_.bitcrusher > 0.005f) {
                    crushCounter_ += 1.0f;
                    if (crushCounter_ >= crushHoldStep) {
                        crushCounter_ -= crushHoldStep;
                        crushHoldL_ = std::round(l * crushLevels) * crushInvLevels;
                        crushHoldR_ = std::round(r * crushLevels) * crushInvLevels;
                    }
                    float mix = std::min(1.0f, params_.bitcrusher * 1.15f);
                    l += (crushHoldL_ - l) * mix;
                    r += (crushHoldR_ - r) * mix;
                }
                if (params_.chorusMix > 0.005f) {
                    chorusL_[chorusPos_] = l;
                    chorusR_[chorusPos_] = r;
                    float dL = chorusBase + static_cast<float>(std::sin(chorusPhase_)) * chorusDepth;
                    float dR = chorusBase + static_cast<float>(std::cos(chorusPhase_)) * chorusDepth;
                    float wL = readLinearWrap(chorusL_, kChorusBufSize, chorusPos_, dL);
                    float wR = readLinearWrap(chorusR_, kChorusBufSize, chorusPos_, dR);
                    chorusPos_ = (chorusPos_ + 1) & (kChorusBufSize - 1);
                    chorusPhase_ += chorusInc;
                    if (chorusPhase_ > kTwoPi) chorusPhase_ -= kTwoPi;
                    float cm = params_.chorusMix;
                    l = l * (1.0f - 0.35f * cm) + wL * (0.65f * cm);
                    r = r * (1.0f - 0.35f * cm) + wR * (0.65f * cm);
                }

                // Stage 7: Stutter Gate (2.5 ms smoothing) & Auto-Pan
                if (params_.stutterDepth > 0.005f) {
                    double ph = stutterPhase_;
                    float rawGate = 1.0f;
                    switch (params_.stutterShape) {
                        case kStutterSaw: {
                            double inv = 1.0 - ph;
                            rawGate = static_cast<float>(inv * inv);
                            break;
                        }
                        case kStutterSine: {
                            double s = 0.5 + 0.35 * std::sin(kTwoPi * ph) + 0.15 * std::sin(kTwoPi * 2.0 * ph + 0.6);
                            rawGate = clampf(static_cast<float>(s), 0.0f, 1.0f);
                            break;
                        }
                        case kStutterTriangle:
                            rawGate = ph < 0.5 ? static_cast<float>(ph * 2.0) : static_cast<float>((1.0 - ph) * 2.0);
                            break;
                        default:
                            rawGate = ph < 0.5 ? 1.0f : 0.0f;
                            break;
                    }
                    stutterEnvSmoothed_ += (rawGate - stutterEnvSmoothed_) * stutterSmoothCoeff;
                    float g = (1.0f - params_.stutterDepth) + params_.stutterDepth * stutterEnvSmoothed_;
                    l *= g;
                    r *= g;
                    stutterPhase_ += stutterInc;
                    if (stutterPhase_ >= 1.0) stutterPhase_ -= 1.0;
                }
                if (params_.autoPanDepth > 0.005f) {
                    float panPos = clampf(static_cast<float>(std::sin(autoPanPhase_)) * params_.autoPanDepth, -1.0f, 1.0f);
                    double ang = (panPos + 1.0) * 0.25 * kPi;
                    l *= static_cast<float>(std::cos(ang) * 1.4142135);
                    r *= static_cast<float>(std::sin(ang) * 1.4142135);
                    autoPanPhase_ += autoPanInc;
                    if (autoPanPhase_ > kTwoPi) autoPanPhase_ -= kTwoPi;
                }

                // Stage 8: Swap, Smart Mono, Bass-Safe StereoX Pro Expander, Center Focus, BS2B Crossfeed & 8D Orbit
                if (params_.swapChannels) {
                    std::swap(l, r);
                }
                if (useMono) {
                    float m = (params_.monoMode == 1u) ? l : ((params_.monoMode == 2u) ? r : 0.5f * (l + r));
                    l = m;
                    r = m;
                } else if (useMonoBass || useWidth || useStereoX || useCenterFocus) {
                    float mid = 0.5f * (l + r) * centerFocusLinear;
                    float side = 0.5f * (l - r);
                    if (useMonoBass) {
                        monoBassLp1L_ = safeSample(monoBassLp1L_ + (side - monoBassLp1L_) * monoBassCoeff);
                        float sideHp1 = side - monoBassLp1L_;
                        monoBassLp2L_ = safeSample(monoBassLp2L_ + (sideHp1 - monoBassLp2L_) * monoBassCoeff);
                        side = sideHp1 - monoBassLp2L_;
                    }
                    float totalWidth = clampf(params_.stereoWidth + params_.stereoExpander * 0.95f, 0.0f, 2.8f);
                    side *= totalWidth;
                    if (useStereoX) {
                        monoBassLp1R_ = safeSample(monoBassLp1R_ + (mid - monoBassLp1R_) * monoBassCoeff);
                        float midHi = mid - monoBassLp1R_;
                        float diffSide = apSide2_.process(apSide1_.process(side + midHi * (0.24f * params_.stereoExpander), 0.52f), 0.46f);
                        side += diffSide * (0.48f * params_.stereoExpander);
                        float sideGainNorm = 1.0f / (1.0f + 0.12f * params_.stereoExpander);
                        mid *= sideGainNorm;
                        side *= sideGainNorm;
                    }
                    l = mid + side;
                    r = mid - side;
                }
                if (useCrossfeed) {
                    cfL_[cfPos_] = l;
                    cfR_[cfPos_] = r;
                    float delL = readLinearWrap(cfL_, kCfBufSize, cfPos_, cfDelaySamples);
                    float delR = readLinearWrap(cfR_, kCfBufSize, cfPos_, cfDelaySamples);
                    cfPos_ = (cfPos_ + 1) & (kCfBufSize - 1);
                    cfLpL_ = safeSample(cfLpL_ + (delL - cfLpL_) * cfLpCoeff);
                    cfLpR_ = safeSample(cfLpR_ + (delR - cfLpR_) * cfLpCoeff);
                    l = l * cfDryGain + cfLpR_ * cfFeedGain;
                    r = r * cfDryGain + cfLpL_ * cfFeedGain;
                }
                if (std::fabs(params_.stereoPan) > 0.01f) {
                    double ang = (clampf(params_.stereoPan, -1.0f, 1.0f) + 1.0) * 0.25 * kPi;
                    l *= static_cast<float>(std::cos(ang) * 1.4142135);
                    r *= static_cast<float>(std::sin(ang) * 1.4142135);
                }
                if (use8d) {
                    const float dryL = l;
                    const float dryR = r;

                    const float targetWet = params_.spatial8d ? 1.0f : 0.0f;
                    orbitWetSmoothed_ = safeSample(orbitWetSmoothed_ + (targetWet - orbitWetSmoothed_) * orbitWetCoeff);
                    if (!params_.spatial8d && orbitWetSmoothed_ < 0.0005f) orbitWetSmoothed_ = 0.0f;
                    orbitSpeedSmoothed_ += (static_cast<double>(params_.orbit8dSpeedHz) - orbitSpeedSmoothed_) * orbitSpeedCoeff;

                    const float azSin = static_cast<float>(std::sin(orbitPhase_));
                    const float azCos = static_cast<float>(std::cos(orbitPhase_));
                    const float frontAmt = clampf(azCos, 0.0f, 1.0f);
                    const float rearAmt = clampf(-azCos, 0.0f, 1.0f);

                    // 1. Phase-coherent 140 Hz Sub-Bass Anchor Split
                    orbitBassLpL_ = safeSample(orbitBassLpL_ + (l - orbitBassLpL_) * orbitBassCoeff);
                    orbitBassLpR_ = safeSample(orbitBassLpR_ + (r - orbitBassLpR_) * orbitBassCoeff);
                    const float loL = orbitBassLpL_;
                    const float loR = orbitBassLpR_;
                    const float hiL = l - loL;
                    const float hiR = r - loR;

                    // 1B. Smart Music-Adaptive Dynamics Analyzer (Loudness-normalized Section + Kick/Beat Flux)
                    const float instAmp = 0.5f * (std::fabs(dryL) + std::fabs(dryR));
                    const float bassPunch = 0.5f * (std::fabs(loL) + std::fabs(loR));
                    const float musicSample = instAmp + bassPunch * 0.45f;
                    const float fastC = musicSample > orbitFastEnv_ ? orbitFastAtkCoeff : orbitFastRelCoeff;
                    orbitFastEnv_ = safeSample(orbitFastEnv_ + (musicSample - orbitFastEnv_) * fastC);
                    const float midC = musicSample > orbitMidEnv_ ? orbitMidAtkCoeff : orbitMidRelCoeff;
                    orbitMidEnv_ = safeSample(orbitMidEnv_ + (musicSample - orbitMidEnv_) * midC);
                    const float refTarget = std::max(orbitMidEnv_, 0.04f);
                    orbitSlowRef_ = safeSample(orbitSlowRef_ + (refTarget - orbitSlowRef_) * orbitSlowRefCoeff);

                    const float invRef = 1.0f / std::max(orbitSlowRef_, 0.04f);
                    const float sectionLift = clampf((orbitMidEnv_ * invRef - 0.55f) / 1.10f, 0.0f, 1.0f);
                    const float beatFlux = clampf((orbitFastEnv_ - orbitMidEnv_) * invRef, 0.0f, 1.3f);
                    const float grooveC = beatFlux > orbitGrooveEnv_ ? orbitGrooveAtkCoeff : orbitGrooveRelCoeff;
                    orbitGrooveEnv_ = safeSample(orbitGrooveEnv_ + (beatFlux - orbitGrooveEnv_) * grooveC);
                    const float groove = clampf(orbitGrooveEnv_ * 2.4f, 0.0f, 1.0f);
                    const float activity = clampf(orbitMidEnv_ / 0.022f, 0.0f, 1.0f);
                    const float musicEnergy = clampf(0.55f * sectionLift + 0.45f * groove, 0.0f, 1.0f);

                    const float targetDepth = 0.64f + 0.08f * musicEnergy;
                    orbitDepthSmoothed_ = safeSample(orbitDepthSmoothed_ + (targetDepth - orbitDepthSmoothed_) * orbitDepthCoeff);

                    const float bassMid = 0.5f * (loL + loR);
                    const float bassSide = 0.5f * (loL - loR) * 0.72f;
                    const float bassSway = azSin * 0.12f;
                    const float outBassL = (bassMid + bassSide) * (1.0f - bassSway);
                    const float outBassR = (bassMid - bassSide) * (1.0f + bassSway);

                    // 2. Dual Virtual-Speaker Soundstage Rotation (±26° aperture, balanced depth)
                    const float sinA = azSin * 0.8987940f - azCos * 0.4383711f;
                    const float sinB = azSin * 0.8987940f + azCos * 0.4383711f;
                    const float panD = orbitDepthSmoothed_;
                    const float gLA = std::sqrt(0.5f * (1.0f - panD * sinA));
                    const float gRA = std::sqrt(0.5f * (1.0f + panD * sinA));
                    const float gLB = std::sqrt(0.5f * (1.0f - panD * sinB));
                    const float gRB = std::sqrt(0.5f * (1.0f + panD * sinB));
                    const float stageL = (hiL * gLA + hiR * gLB) * 0.75f;
                    const float stageR = (hiL * gRA + hiR * gRB) * 0.75f;

                    // 3. C-infinity Smooth Woodworth ITD with 4-Point Catmull-Rom Cubic Interpolation
                    itdL_[itdPos_] = stageL;
                    itdR_[itdPos_] = stageR;
                    const float itdShape = azSin * (0.84f + 0.16f * azSin * azSin);
                    const float halfItd = 0.5f * itdShape * maxItdSamples;
                    float earL = readCubicWrap(itdL_, kItdBufSize, itdPos_, itdBaseDelay + halfItd);
                    float earR = readCubicWrap(itdR_, kItdBufSize, itdPos_, itdBaseDelay - halfItd);
                    itdPos_ = (itdPos_ + 1) & (kItdBufSize - 1);

                    // 4. Crisp Brown-Duda Head-Shadow Filter (0.0 dB flat in front/rear, +0.8 dB near ear, -5.2 dB far ear)
                    const float nearL = clampf(-azSin, 0.0f, 1.0f);
                    const float farL = clampf(azSin, 0.0f, 1.0f);
                    const float alphaL = 1.0f + 0.10f * nearL - 0.45f * farL;
                    const float alphaR = 1.0f + 0.10f * farL - 0.45f * nearL;
                    const float b0L = (alphaL * hsK + 1.0f) * hsInvDenom;
                    const float b1L = (1.0f - alphaL * hsK) * hsInvDenom;
                    const float hsOutL = safeSample(b0L * earL + b1L * hsPrevInL_ - hsA1 * hsPrevOutL_);
                    hsPrevInL_ = earL;
                    hsPrevOutL_ = hsOutL;
                    earL = hsOutL;

                    const float b0R = (alphaR * hsK + 1.0f) * hsInvDenom;
                    const float b1R = (1.0f - alphaR * hsK) * hsInvDenom;
                    const float hsOutR = safeSample(b0R * earR + b1R * hsPrevInR_ - hsA1 * hsPrevOutR_);
                    hsPrevInR_ = earR;
                    hsPrevOutR_ = hsOutR;
                    earR = hsOutR;

                    // 5. Airy KEMAR / Blauert Pinna Front-Back Cues (zero muffling)
                    const float frontL = orbitFrontBpf_.processL(earL);
                    const float frontR = orbitFrontBpf_.processR(earR);
                    const float notchL = orbitRearNotchBpf_.processL(earL);
                    const float notchR = orbitRearNotchBpf_.processR(earR);
                    const float warmL = orbitRearWarmBpf_.processL(earL);
                    const float warmR = orbitRearWarmBpf_.processR(earR);
                    earL += frontL * (0.11f * frontAmt) - notchL * (0.24f * rearAmt) + warmL * (0.08f * rearAmt);
                    earR += frontR * (0.11f * frontAmt) - notchR * (0.24f * rearAmt) + warmR * (0.08f * rearAmt);

                    rearLpL_ = safeSample(rearLpL_ + (earL - rearLpL_) * rearLpCoeff);
                    rearLpR_ = safeSample(rearLpR_ + (earR - rearLpR_) * rearLpCoeff);
                    const float rearVeil = rearAmt * 0.22f;
                    earL += (rearLpL_ - earL) * rearVeil;
                    earR += (rearLpR_ - earR) * rearVeil;

                    const float distGain = 1.0f - 0.06f * rearAmt + 0.03f * std::fabs(azSin);
                    earL *= distGain;
                    earR *= distGain;

                    // 6. Airy 7.8 kHz Binaural Externalization Early-Reflection Room Halo
                    orbitErLpL_ = safeSample(orbitErLpL_ + (earL - orbitErLpL_) * orbitErLpCoeff);
                    orbitErLpR_ = safeSample(orbitErLpR_ + (earR - orbitErLpR_) * orbitErLpCoeff);
                    orbitErL_[orbitErPos_] = orbitErLpL_;
                    orbitErR_[orbitErPos_] = orbitErLpR_;
                    int idxOpp1 = orbitErPos_ - erTapOpp1; if (idxOpp1 < 0) idxOpp1 += orbitErLen_;
                    int idxOpp2 = orbitErPos_ - erTapOpp2; if (idxOpp2 < 0) idxOpp2 += orbitErLen_;
                    int idxSame1 = orbitErPos_ - erTapSame1; if (idxSame1 < 0) idxSame1 += orbitErLen_;
                    int idxSame2 = orbitErPos_ - erTapSame2; if (idxSame2 < 0) idxSame2 += orbitErLen_;
                    const float haloL = orbitErR_[idxOpp1] * 0.42f + orbitErR_[idxOpp2] * 0.28f +
                        orbitErL_[idxSame1] * 0.30f + orbitErL_[idxSame2] * 0.20f;
                    const float haloR = orbitErL_[idxOpp1] * 0.42f + orbitErL_[idxOpp2] * 0.28f +
                        orbitErR_[idxSame1] * 0.30f + orbitErR_[idxSame2] * 0.20f;
                    if (++orbitErPos_ >= orbitErLen_) orbitErPos_ = 0;
                    const float haloMix = (0.09f + 0.04f * musicEnergy) * (1.0f + 0.24f * rearAmt);

                    const float wetL = outBassL + earL + haloL * haloMix;
                    const float wetR = outBassR + earR + haloR * haloMix;

                    l = dryL + (wetL - dryL) * orbitWetSmoothed_;
                    r = dryR + (wetR - dryR) * orbitWetSmoothed_;

                    // 7. Fluid Music-Reactive Rotation + Fast Side-Sweep Glide (never lingers on Left or Right)
                    const double rawMusicMult = 0.78 + 0.34 * sectionLift + 0.30 * groove;
                    const double targetMusicMult = clampd(0.68 + (rawMusicMult - 0.68) * activity, 0.68, 1.50);
                    orbitMusicMultSmoothed_ += (targetMusicMult - orbitMusicMultSmoothed_) * orbitMusicMultCoeff;

                    const double sideGlide = (1.0 + 0.55 * static_cast<double>(azSin) * static_cast<double>(azSin)) / 1.275;
                    const double instHz = std::min(2.2, orbitSpeedSmoothed_ * orbitMusicMultSmoothed_ * sideGlide);

                    orbitPhase_ += kTwoPi * instHz * invSr;
                    if (orbitPhase_ >= kTwoPi) orbitPhase_ -= kTwoPi;
                }

                // Stage 9: Stereo / Ping-Pong Delay
                if (params_.delayMix > 0.005f) {
                    float tapL = readLinearVec(delayL_, delayPos_, delaySamples);
                    float tapR = readLinearVec(delayR_, delayPos_, delaySamplesR);
                    delayToneLpL_ = safeSample(delayToneLpL_ + (tapL - delayToneLpL_) * delayLpCoeff);
                    delayToneLpR_ = safeSample(delayToneLpR_ + (tapR - delayToneLpR_) * delayLpCoeff);
                    if (params_.delayPingPong) {
                        float monoFeed = 0.5f * (l + r);
                        delayL_[delayPos_] = safeSample(monoFeed + delayToneLpR_ * params_.delayFeedback);
                        delayR_[delayPos_] = safeSample(delayToneLpL_ * params_.delayFeedback);
                    } else {
                        delayL_[delayPos_] = safeSample(l + delayToneLpL_ * params_.delayFeedback);
                        delayR_[delayPos_] = safeSample(r + delayToneLpR_ * params_.delayFeedback);
                    }
                    if (++delayPos_ >= delayLen_) delayPos_ = 0;
                    float dm = params_.delayMix;
                    l = l * (1.0f - 0.35f * dm) + tapL * dm;
                    r = r * (1.0f - 0.35f * dm) + tapR * dm;
                }

                // Stage 10: Studio Convolution-Style Reverb (1:1 LarrbiDspCore: Pre-Delay + ER + 2-Stage Allpass + 8-Line Hadamard FDN)
                if (params_.reverbWet > 0.005f) {
                    float revOutL = 0.0f, revOutR = 0.0f;
                    stepReverb(l, r, preDelaySamp, erScale, isReverseSpace, sr, revOutL, revOutR);
                    l = l * reverbDryGain + revOutL * reverbWetGain;
                    r = r * reverbDryGain + revOutR * reverbWetGain;
                }

                // Stage 11: Dynamics Compressor
                if (params_.compMix > 0.005f) {
                    float peak = std::max(std::fabs(l), std::fabs(r));
                    float coeff = peak > compEnv_ ? compAtkCoeff : compRelCoeff;
                    compEnv_ = safeSample(coeff * compEnv_ + (1.0f - coeff) * peak);
                    float envDb = 20.0f * std::log10(std::max(compEnv_, 1e-6f));
                    float overDb = std::max(0.0f, envDb - params_.compThresholdDb);
                    float grDb = overDb * (1.0f - 1.0f / std::max(1.0f, params_.compRatio));
                    float g = dbToLin(-grDb) * compMakeup;
                    l += (l * g - l) * params_.compMix;
                    r += (r * g - r) * params_.compMix;
                }
            } else {
                // Keep Precise Volume fine gain active even if creative FX are bypassed
                preampSmoothed_ += (targetPreampLin - preampSmoothed_) * preampSmoothCoeff;
                l *= static_cast<float>(preampSmoothed_);
                r *= static_cast<float>(preampSmoothed_);
            }

            // Stage 12: Volume Boost & 3.0 ms 4x True-Peak Look-Ahead Limiter (1:1 LarrbiDspCore)
            l *= volBoost;
            r *= volBoost;

            if (useLimiter) {
                int n = ++dedSampleCounter_;
                int b1Len = static_cast<int>(dedLimBox1_.size());
                int b2Len = static_cast<int>(dedLimBox2_.size());

                // Stage A: Phase-Coherent LR2 160 Hz 2-Band Split Bass-Safe Dynamic Guard (eliminates bass crackle)
                float vLp1L = (l - bassGuardLp1L_) * bgXoverCoeff;
                float lp1L = vLp1L + bassGuardLp1L_; bassGuardLp1L_ = safeSample(lp1L + vLp1L);
                float vLp2L = (lp1L - bassGuardLp2L_) * bgXoverCoeff;
                float loL = vLp2L + bassGuardLp2L_; bassGuardLp2L_ = safeSample(loL + vLp2L);
                float vHp1L = (l - bassGuardHp1L_) * bgXoverCoeff;
                float lph1L = vHp1L + bassGuardHp1L_; bassGuardHp1L_ = safeSample(lph1L + vHp1L);
                float hp1L = l - lph1L;
                float vHp2L = (hp1L - bassGuardHp2L_) * bgXoverCoeff;
                float lph2L = vHp2L + bassGuardHp2L_; bassGuardHp2L_ = safeSample(lph2L + vHp2L);
                float hiL = -(hp1L - lph2L);

                float vLp1R = (r - bassGuardLp1R_) * bgXoverCoeff;
                float lp1R = vLp1R + bassGuardLp1R_; bassGuardLp1R_ = safeSample(lp1R + vLp1R);
                float vLp2R = (lp1R - bassGuardLp2R_) * bgXoverCoeff;
                float loR = vLp2R + bassGuardLp2R_; bassGuardLp2R_ = safeSample(loR + vLp2R);
                float vHp1R = (r - bassGuardHp1R_) * bgXoverCoeff;
                float lph1R = vHp1R + bassGuardHp1R_; bassGuardHp1R_ = safeSample(lph1R + vHp1R);
                float hp1R = r - lph1R;
                float vHp2R = (hp1R - bassGuardHp2R_) * bgXoverCoeff;
                float lph2R = vHp2R + bassGuardHp2R_; bassGuardHp2R_ = safeSample(lph2R + vHp2R);
                float hiR = -(hp1R - lph2R);
                float lowPeak = std::max(std::fabs(loL), std::fabs(loR));
                float rawBg = softKneeLimiterGain(lowPeak, limCeiling * 0.72f, 0.10f);
                if (rawBg < bassGuardEnv_) {
                    bassGuardEnv_ = rawBg;
                    bassGuardHoldCounter_ = bgHoldSamples;
                } else if (bassGuardHoldCounter_ > 0) {
                    --bassGuardHoldCounter_;
                } else {
                    bassGuardEnv_ = safeSample(bgRelCoeff * bassGuardEnv_ + (1.0f - bgRelCoeff) * rawBg);
                }
                while (bassGuardPeakHead_ != bassGuardPeakTail_ &&
                       bassGuardPeakIdx_[bassGuardPeakHead_] <= n - dedLimLookaheadLen_) {
                    bassGuardPeakHead_ = (bassGuardPeakHead_ + 1) % dedDequeCap_;
                }
                while (bassGuardPeakHead_ != bassGuardPeakTail_) {
                    int prevTail = (bassGuardPeakTail_ - 1 + dedDequeCap_) % dedDequeCap_;
                    if (bassGuardPeakVal_[prevTail] >= bassGuardEnv_) {
                        bassGuardPeakTail_ = prevTail;
                    } else {
                        break;
                    }
                }
                bassGuardPeakIdx_[bassGuardPeakTail_] = n;
                bassGuardPeakVal_[bassGuardPeakTail_] = bassGuardEnv_;
                bassGuardPeakTail_ = (bassGuardPeakTail_ + 1) % dedDequeCap_;
                float bassMinGain = bassGuardPeakVal_[bassGuardPeakHead_];

                bassGuardBox1Sum_ += static_cast<double>(bassMinGain) - static_cast<double>(bassGuardBox1_[bassGuardBox1Idx_]);
                bassGuardBox1_[bassGuardBox1Idx_] = bassMinGain;
                if (++bassGuardBox1Idx_ >= b1Len) bassGuardBox1Idx_ = 0;
                float bassAvg1 = clampf(static_cast<float>(bassGuardBox1Sum_ / static_cast<double>(b1Len)), 0.01f, 1.0f);

                bassGuardBox2Sum_ += static_cast<double>(bassAvg1) - static_cast<double>(bassGuardBox2_[bassGuardBox2Idx_]);
                bassGuardBox2_[bassGuardBox2Idx_] = bassAvg1;
                if (++bassGuardBox2Idx_ >= b2Len) bassGuardBox2Idx_ = 0;
                if ((n & 4095) == 0) {
                    double bs1 = 0.0;
                    for (int j = 0; j < b1Len; ++j) bs1 += static_cast<double>(bassGuardBox1_[j]);
                    bassGuardBox1Sum_ = bs1;
                    double bs2 = 0.0;
                    for (int j = 0; j < b2Len; ++j) bs2 += static_cast<double>(bassGuardBox2_[j]);
                    bassGuardBox2Sum_ = bs2;
                }
                float bassAppliedGain = clampf(static_cast<float>(bassGuardBox2Sum_ / static_cast<double>(b2Len)), 0.01f, 1.0f);

                int bgDelLen = static_cast<int>(bassGuardDelLoL_.size());
                float delLoL = bassGuardDelLoL_[bassGuardDelWrite_];
                float delLoR = bassGuardDelLoR_[bassGuardDelWrite_];
                float delHiL = bassGuardDelHiL_[bassGuardDelWrite_];
                float delHiR = bassGuardDelHiR_[bassGuardDelWrite_];
                bassGuardDelLoL_[bassGuardDelWrite_] = loL;
                bassGuardDelLoR_[bassGuardDelWrite_] = loR;
                bassGuardDelHiL_[bassGuardDelWrite_] = hiL;
                bassGuardDelHiR_[bassGuardDelWrite_] = hiR;
                if (++bassGuardDelWrite_ >= bgDelLen) bassGuardDelWrite_ = 0;

                float stageInL = delLoL * bassAppliedGain + delHiL;
                float stageInR = delLoR * bassAppliedGain + delHiR;

                // Stage B: Broadcast ITU-R BS.1770-4 4x True-Peak C1 S-Curve Brickwall
                int wIdx = (dedTpWrite_ == 11) ? 0 : (dedTpWrite_ + 1);
                dedTpWrite_ = wIdx;
                dedTpRingL_[wIdx] = stageInL;
                dedTpRingR_[wIdx] = stageInR;

                int cIdx = (wIdx >= 6) ? (wIdx - 6) : (wIdx + 6);
                int pIdx = (wIdx >= 5) ? (wIdx - 5) : (wIdx + 7);
                float samplePeak = std::max(
                    std::max(std::fabs(dedTpRingL_[cIdx]), std::fabs(dedTpRingR_[cIdx])),
                    std::max(std::fabs(dedTpRingL_[pIdx]), std::fabs(dedTpRingR_[pIdx]))
                );
                float inPeak = (samplePeak > limTpGate)
                    ? std::max(samplePeak, std::max(ituTruePeak12(dedTpRingL_.data(), wIdx),
                                                    ituTruePeak12(dedTpRingR_.data(), wIdx)))
                    : samplePeak;

                float rawGain = softKneeLimiterGain(inPeak, limCeiling, 0.05f);
                if (rawGain < limGain_) {
                    limGain_ = rawGain;
                    dedLimHoldCounter_ = limHoldSamples;
                } else if (dedLimHoldCounter_ > 0) {
                    --dedLimHoldCounter_;
                } else {
                    limGain_ = safeSample(limFastRelCoeff * limGain_ + (1.0f - limFastRelCoeff) * rawGain);
                }
                if (rawGain < limSlowGain_) {
                    limSlowGain_ = rawGain;
                } else {
                    float relC = (rawGain >= 0.999f) ? limFastRelCoeff : limSlowRelCoeff;
                    limSlowGain_ = safeSample(relC * limSlowGain_ + (1.0f - relC) * rawGain);
                }
                float envGain = clampf(std::min(limGain_, limSlowGain_ * 1.03f), 0.01f, 1.0f);

                while (dedPeakHead_ != dedPeakTail_ &&
                       dedPeakIdx_[dedPeakHead_] <= n - dedLimLookaheadLen_) {
                    dedPeakHead_ = (dedPeakHead_ + 1) % dedDequeCap_;
                }
                while (dedPeakHead_ != dedPeakTail_) {
                    int prevTail = (dedPeakTail_ - 1 + dedDequeCap_) % dedDequeCap_;
                    if (dedPeakVal_[prevTail] >= envGain) {
                        dedPeakTail_ = prevTail;
                    } else {
                        break;
                    }
                }
                dedPeakIdx_[dedPeakTail_] = n;
                dedPeakVal_[dedPeakTail_] = envGain;
                dedPeakTail_ = (dedPeakTail_ + 1) % dedDequeCap_;
                float windowMinGain = dedPeakVal_[dedPeakHead_];

                dedLimBox1Sum_ += static_cast<double>(windowMinGain) - static_cast<double>(dedLimBox1_[dedLimBox1Idx_]);
                dedLimBox1_[dedLimBox1Idx_] = windowMinGain;
                if (++dedLimBox1Idx_ >= b1Len) dedLimBox1Idx_ = 0;
                float avg1 = clampf(static_cast<float>(dedLimBox1Sum_ / static_cast<double>(b1Len)), 0.01f, 1.0f);

                dedLimBox2Sum_ += static_cast<double>(avg1) - static_cast<double>(dedLimBox2_[dedLimBox2Idx_]);
                dedLimBox2_[dedLimBox2Idx_] = avg1;
                if (++dedLimBox2Idx_ >= b2Len) dedLimBox2Idx_ = 0;
                if ((n & 4095) == 0) {
                    double s1 = 0.0;
                    for (int j = 0; j < b1Len; ++j) s1 += static_cast<double>(dedLimBox1_[j]);
                    dedLimBox1Sum_ = s1;
                    double s2 = 0.0;
                    for (int j = 0; j < b2Len; ++j) s2 += static_cast<double>(dedLimBox2_[j]);
                    dedLimBox2Sum_ = s2;
                }
                float appliedGain = clampf(static_cast<float>(dedLimBox2Sum_ / static_cast<double>(b2Len)), 0.01f, 1.0f);

                float delayedL = dedLimDelayL_[dedLimDelayWrite_];
                float delayedR = dedLimDelayR_[dedLimDelayWrite_];
                dedLimDelayL_[dedLimDelayWrite_] = stageInL;
                dedLimDelayR_[dedLimDelayWrite_] = stageInR;
                if (++dedLimDelayWrite_ >= dedLimAudioDelayLen_) dedLimDelayWrite_ = 0;

                l = softLimit(delayedL * appliedGain);
                r = softLimit(delayedR * appliedGain);
            } else {
                l = softLimit(l);
                r = softLimit(r);
            }

            if (accumulate) {
                out[i * 2]     += l;
                out[i * 2 + 1] += r;
            } else {
                out[i * 2]      = l;
                out[i * 2 + 1]  = r;
            }
        }
    }

private:
    static inline float softKneeLimiterGain(float drivenPeak, float ceiling, float knee) {
        float kneeStart = ceiling - knee * 0.5f;
        float kneeEnd = ceiling + knee * 0.5f;
        if (drivenPeak <= kneeStart) return 1.0f;
        if (drivenPeak < kneeEnd) {
            float u = (drivenPeak - kneeStart) / knee;
            float shapedPeak = drivenPeak - 0.5f * knee * u * u;
            return clampf(shapedPeak / drivenPeak, 0.01f, 1.0f);
        }
        return clampf(ceiling / std::max(drivenPeak, 1e-6f), 0.01f, 1.0f);
    }

    inline void stepReverb(float inL, float inR, int preDelaySamp, float erScale,
                           bool isReverseSpace, double sr, float& outL, float& outR) {
        // 1. Pre-delay circular buffer
        preDelayL_[preDelayPos_] = inL;
        preDelayR_[preDelayPos_] = inR;
        int pdRead = (preDelayPos_ - preDelaySamp) & (kPreDelayBufSize - 1);
        float pdL = preDelayL_[pdRead];
        float pdR = preDelayR_[pdRead];
        preDelayPos_ = (preDelayPos_ + 1) & (kPreDelayBufSize - 1);

        // 2. Early reflections / Reverse swell multi-tap network
        erL_[erPos_] = pdL;
        erR_[erPos_] = pdR;
        float erOutL = 0.0f, erOutR = 0.0f;
        if (isReverseSpace) {
            static constexpr float kRevMs[6] = {42.0f, 84.0f, 128.0f, 174.0f, 224.0f, 276.0f};
            static constexpr float kRevGains[6] = {0.10f, 0.19f, 0.32f, 0.49f, 0.72f, 1.00f};
            for (int t = 0; t < 6; ++t) {
                int off = std::max(1, std::min(kErBufSize - 1, static_cast<int>(kRevMs[t] * 0.001 * sr)));
                int rIdx = erPos_ - off;
                if (rIdx < 0) rIdx += kErBufSize;
                float g = kRevGains[t] * 0.34f;
                erOutL += erL_[rIdx] * g;
                erOutR += erR_[rIdx] * g;
            }
        } else {
            static constexpr float kErMsL[6] = {7.1f, 13.7f, 21.3f, 31.9f, 44.3f, 59.1f};
            static constexpr float kErMsR[6] = {9.3f, 16.9f, 25.1f, 36.7f, 49.7f, 65.3f};
            static constexpr float kErGains[6] = {0.55f, 0.44f, 0.36f, 0.28f, 0.22f, 0.16f};
            for (int t = 0; t < 6; ++t) {
                int offL = std::max(1, std::min(kErBufSize - 1, static_cast<int>(kErMsL[t] * erScale * 0.001 * sr)));
                int offR = std::max(1, std::min(kErBufSize - 1, static_cast<int>(kErMsR[t] * erScale * 0.001 * sr)));
                int rIdxL = erPos_ - offL;
                if (rIdxL < 0) rIdxL += kErBufSize;
                int rIdxR = erPos_ - offR;
                if (rIdxR < 0) rIdxR += kErBufSize;
                float g = kErGains[t] * 0.24f;
                erOutL += erL_[rIdxL] * g;
                erOutR += erR_[rIdxR] * g;
            }
        }
        if (++erPos_ >= kErBufSize) erPos_ = 0;

        // 3. Two-stage Schroeder input allpass diffusion per channel (lush silk density!)
        float diffL = apL2_.process(apL1_.process(pdL + erOutL * 0.45f, reverbAllpassGain_), reverbAllpassGain_);
        float diffR = apR2_.process(apR1_.process(pdR + erOutR * 0.45f, reverbAllpassGain_), reverbAllpassGain_);

        // 4. Read 8 FDN lines + per-line HF damping lowpass
        float tap[8];
        for (int k = 0; k < 8; ++k) {
            float raw = fdnBuf_[k][fdnPos_[k]];
            float damped = safeSample(fdnLp_[k] + (raw - fdnLp_[k]) * fdnDampCoeff_);
            fdnLp_[k] = damped;
            tap[k] = damped;
        }

        // 5. Orthonormal 8-point Fast Walsh-Hadamard Transform (H_8 / sqrt(8))
        float a0 = tap[0] + tap[1], a1 = tap[0] - tap[1];
        float a2 = tap[2] + tap[3], a3 = tap[2] - tap[3];
        float a4 = tap[4] + tap[5], a5 = tap[4] - tap[5];
        float a6 = tap[6] + tap[7], a7 = tap[6] - tap[7];
        float b0 = a0 + a2, b1 = a1 + a3, b2 = a0 - a2, b3 = a1 - a3;
        float b4 = a4 + a6, b5 = a5 + a7, b6 = a4 - a6, b7 = a5 - a7;
        float mixed[8] = {
            (b0 + b4) * kInvSqrt8, (b1 + b5) * kInvSqrt8,
            (b2 + b6) * kInvSqrt8, (b3 + b7) * kInvSqrt8,
            (b0 - b4) * kInvSqrt8, (b1 - b5) * kInvSqrt8,
            (b2 - b6) * kInvSqrt8, (b3 - b7) * kInvSqrt8,
        };

        // 6. Write diffused stereo input + RT60-calibrated feedback into 8 FDN lines
        float inInjectL = diffL * 0.32f;
        float inInjectR = diffR * 0.32f;
        for (int k = 0; k < 8; ++k) {
            float inject = ((k & 1) == 0) ? inInjectL : inInjectR;
            int idx = fdnPos_[k];
            fdnBuf_[k][idx] = safeSample(inject + mixed[k] * fdnGain_[k]);
            int nextIdx = idx + 1;
            fdnPos_[k] = (nextIdx >= fdnLen_[k]) ? 0 : nextIdx;
        }

        // 7. Decorrelated stereo output tap sum + early reflections
        float lateL = (tap[0] - tap[2] + tap[4] - tap[6]) * 0.52f;
        float lateR = (tap[1] - tap[3] + tap[5] - tap[7]) * 0.52f;
        outL = erOutL * 0.65f + lateL;
        outR = erOutR * 0.65f + lateR;
    }

    void solveLinearInPlace(int n, const double* rhs, double* out) {
        for (int r = 0; r < n; ++r) {
            for (int c = 0; c < n; ++c) solverAug_[r][c] = solverMatrix_[r][c];
            solverAug_[r][n] = rhs[r];
        }
        for (int col = 0; col < n; ++col) {
            int piv = col;
            double maxAbs = std::fabs(solverAug_[col][col]);
            for (int r = col + 1; r < n; ++r) {
                double v = std::fabs(solverAug_[r][col]);
                if (v > maxAbs) { maxAbs = v; piv = r; }
            }
            if (piv != col) {
                for (int k = col; k <= n; ++k) std::swap(solverAug_[col][k], solverAug_[piv][k]);
            }
            double diag = solverAug_[col][col];
            if (std::fabs(diag) < 1e-12) continue;
            double invDiag = 1.0 / diag;
            for (int k = col; k <= n; ++k) solverAug_[col][k] *= invDiag;
            for (int r = 0; r < n; ++r) {
                if (r == col) continue;
                double f = solverAug_[r][col];
                if (std::fabs(f) < 1e-15) continue;
                for (int k = col; k <= n; ++k) solverAug_[r][k] -= f * solverAug_[col][k];
            }
        }
        for (int r = 0; r < n; ++r) out[r] = solverAug_[r][n];
    }

    void solveGraphicBandGains(double sr, const double* freqs, const float* targets, int count, double q) {
        bool anyActive = false;
        for (int i = 0; i < count; ++i) {
            double t = clampd(static_cast<double>(targets[i]), -15.0, 15.0);
            if (std::fabs(t) >= 0.02) anyActive = true;
        }
        if (!anyActive || count <= 0) {
            for (int i = 0; i < count; ++i) solverGains_[i] = 0.0;
            return;
        }
        constexpr double midWeight = 0.50;
        int m = 0;
        for (int i = 0; i < count; ++i) {
            double ti = clampd(static_cast<double>(targets[i]), -15.0, 15.0);
            solverCtrlFreqs_[m] = freqs[i];
            solverCtrlTargets_[m] = ti;
            solverCtrlWeights_[m] = 1.0;
            ++m;
            if (i + 1 < count) {
                double tiNext = clampd(static_cast<double>(targets[i + 1]), -15.0, 15.0);
                solverCtrlFreqs_[m] = std::sqrt(freqs[i] * freqs[i + 1]);
                solverCtrlTargets_[m] = 0.5 * (ti + tiNext);
                solverCtrlWeights_[m] = midWeight;
                ++m;
            }
        }
        constexpr double refGain = 6.0;
        constexpr double ridge = 0.004;
        for (int j = 0; j < count; ++j) {
            computeOrfanidisPeakingCoeffs(sr, freqs[j], q, refGain, solverCoeffs_[j]);
            for (int k = 0; k < m; ++k) {
                solverDesignMat_[k][j] = coeffsMagDb(solverCoeffs_[j], sr, solverCtrlFreqs_[k]) / refGain;
            }
        }
        for (int r = 0; r < count; ++r) {
            for (int c = 0; c < count; ++c) {
                double sum = 0.0;
                for (int k = 0; k < m; ++k) {
                    sum += solverCtrlWeights_[k] * solverDesignMat_[k][r] * solverDesignMat_[k][c];
                }
                solverMatrix_[r][c] = sum;
            }
            solverMatrix_[r][r] += ridge;
        }
        for (int r = 0; r < count; ++r) {
            double sum = 0.0;
            for (int k = 0; k < m; ++k) {
                sum += solverCtrlWeights_[k] * solverDesignMat_[k][r] * solverCtrlTargets_[k];
            }
            solverErr_[r] = sum;
        }
        solveLinearInPlace(count, solverErr_, solverGains_);
        for (int j = 0; j < count; ++j) solverGains_[j] = clampd(solverGains_[j], -20.0, 20.0);

        for (int iter = 0; iter < 4; ++iter) {
            for (int j = 0; j < count; ++j) {
                computeOrfanidisPeakingCoeffs(sr, freqs[j], q, solverGains_[j], solverCoeffs_[j]);
            }
            double maxErr = 0.0;
            for (int k = 0; k < m; ++k) {
                double sumDb = 0.0;
                for (int j = 0; j < count; ++j) {
                    if (std::fabs(solverGains_[j]) >= 0.02) {
                        sumDb += coeffsMagDb(solverCoeffs_[j], sr, solverCtrlFreqs_[k]);
                    }
                }
                double e = solverCtrlTargets_[k] - sumDb;
                solverCtrlErr_[k] = e;
                if (std::fabs(e) > maxErr) maxErr = std::fabs(e);
            }
            if (maxErr < 0.02) break;
            for (int r = 0; r < count; ++r) {
                double sum = 0.0;
                for (int k = 0; k < m; ++k) {
                    sum += solverCtrlWeights_[k] * solverDesignMat_[k][r] * solverCtrlErr_[k];
                }
                solverErr_[r] = sum;
            }
            solveLinearInPlace(count, solverErr_, solverDelta_);
            for (int j = 0; j < count; ++j) {
                solverGains_[j] = clampd(solverGains_[j] + 0.85 * solverDelta_[j], -20.0, 20.0);
            }
        }
    }

    void rebuildFilters(const DspSnapshot& p) {
        double sr = static_cast<double>(sampleRate_);

        // Reverb FDN geometry & RT60 decay calibration (exact LarrbiDspCore parity)
        double spaceScale = 1.00;
        switch (p.reverbSpace) {
            case kReverbRoom:      spaceScale = 0.56; reverbAllpassGain_ = 0.48f; break;
            case kReverbCathedral: spaceScale = 1.52; reverbAllpassGain_ = 0.64f; break;
            case kReverbPlate:     spaceScale = 0.78; reverbAllpassGain_ = 0.68f; break;
            case kReverbReverse:   spaceScale = 1.12; reverbAllpassGain_ = 0.60f; break;
            default:               spaceScale = 1.00; reverbAllpassGain_ = 0.58f; break;
        }
        if (p.reverbSpace != lastReverbSpace_ || std::fabs(p.reverbDecaySec - lastReverbDecay_) > 0.005f) {
            static constexpr int kFdnBase48k[8] = {1499, 1787, 2111, 2447, 2801, 3187, 3581, 3989};
            double srScale = sr / 48000.0;
            double decaySec = clampd(p.reverbDecaySec, 0.3, 8.0);
            for (int i = 0; i < 8; ++i) {
                int targetLen = std::max(64, std::min(kFdnMaxCap - 1,
                    static_cast<int>(std::lround(kFdnBase48k[i] * spaceScale * srScale))));
                fdnLen_[i] = targetLen;
                if (fdnPos_[i] >= targetLen) fdnPos_[i] = 0;
                double delaySec = static_cast<double>(targetLen) / sr;
                fdnGain_[i] = static_cast<float>(clampd(std::pow(10.0, -3.0 * delaySec / decaySec), 0.05, 0.994));
            }
            lastReverbSpace_ = p.reverbSpace;
            lastReverbDecay_ = p.reverbDecaySec;
        }
        if (std::fabs(p.reverbHfDampingHz - lastReverbDamp_) > 1.0f) {
            double dampHz = clampd(p.reverbHfDampingHz, 800.0, sr * 0.44);
            fdnDampCoeff_ = clampf(static_cast<float>(1.0 - std::exp(-kTwoPi * dampHz / sr)), 0.02f, 0.995f);
            lastReverbDamp_ = p.reverbHfDampingHz;
        }

        // Tone Shaper
        const int rampSamples = std::max(32, static_cast<int>(std::lround(sr * 0.008)));
        if (p.toneEnabled) {
            bassShelf_.setLowShelf(sr, p.bassFreqHz, p.bassGainDb, p.bassQ, kChanStereo, rampSamples);
            trebleShelf_.setHighShelf(sr, p.trebleFreqHz, p.trebleGainDb, p.trebleQ, kChanStereo, rampSamples);
        } else {
            bassShelf_.setPassthrough(rampSamples);
            trebleShelf_.setPassthrough(rampSamples);
        }

        // Graphic or Parametric EQ (persistent per-slot 64-bit state + interaction-compensated Graphic EQ)
        activeEqCount_ = 0;
        if (!p.eqEnabled) {
            for (int i = 0; i < static_cast<int>(kMaxParametricBands); ++i) {
                eqBiquads_[i].setPassthrough(rampSamples);
                if (eqBiquads_[i].active) activeEqSlots_[activeEqCount_++] = i;
            }
        } else if (p.eqModeParametric) {
            int cnt = std::min<int>(p.parametricCount, kMaxParametricBands);
            for (int i = 0; i < cnt; ++i) {
                eqBiquads_[i].setFromSpec(sr, p.parametricBands[i], rampSamples);
                if (eqBiquads_[i].active) activeEqSlots_[activeEqCount_++] = i;
            }
            for (int i = cnt; i < static_cast<int>(kMaxParametricBands); ++i) {
                eqBiquads_[i].setPassthrough(rampSamples);
                if (eqBiquads_[i].active) activeEqSlots_[activeEqCount_++] = i;
            }
        } else {
            static constexpr double kFreqs5[5] = {60.0, 230.0, 910.0, 3600.0, 14000.0};
            static constexpr double kFreqs10[10] = {
                32.0, 64.0, 125.0, 250.0, 500.0, 1000.0, 2000.0, 4000.0, 8000.0, 16000.0
            };
            static constexpr double kFreqs15[15] = {
                25.0, 40.0, 63.0, 100.0, 160.0, 250.0, 400.0, 630.0,
                1000.0, 1600.0, 2500.0, 4000.0, 6300.0, 10000.0, 16000.0
            };
            static constexpr double kFreqs31[31] = {
                20.0, 25.0, 31.5, 40.0, 50.0, 63.0, 80.0, 100.0, 125.0, 160.0,
                200.0, 250.0, 315.0, 400.0, 500.0, 630.0, 800.0, 1000.0, 1250.0, 1600.0,
                2000.0, 2500.0, 3150.0, 4000.0, 5000.0, 6300.0, 8000.0, 10000.0, 12500.0, 16000.0, 20000.0
            };
            const double* freqs = kFreqs10;
            int count = 10;
            double q = 0.90;
            switch (p.graphicBandCount) {
                case 5:  freqs = kFreqs5;  count = 5;  q = 0.58; break;
                case 15: freqs = kFreqs15; count = 15; q = 1.40; break;
                case 31: freqs = kFreqs31; count = 31; q = 2.75; break;
                default: freqs = kFreqs10; count = 10; q = 0.90; break;
            }
            solveGraphicBandGains(sr, freqs, p.graphicBandsDb.data(), count, q);
            for (int i = 0; i < count; ++i) {
                eqBiquads_[i].setPeaking(sr, freqs[i], q, solverGains_[i], kChanStereo, rampSamples);
                if (eqBiquads_[i].active) activeEqSlots_[activeEqCount_++] = i;
            }
            for (int i = count; i < static_cast<int>(kMaxParametricBands); ++i) {
                eqBiquads_[i].setPassthrough(rampSamples);
                if (eqBiquads_[i].active) activeEqSlots_[activeEqCount_++] = i;
            }
        }

        // Automatic 20 Hz Butterworth Sub-Sonic DC/Excursion Guard during heavy bass boost
        bool hasHeavyBassBoost = p.toneEnabled && p.bassGainDb > 0.5f;
        if (!hasHeavyBassBoost && p.eqEnabled) {
            if (p.eqModeParametric) {
                int cnt = std::min<int>(p.parametricCount, kMaxParametricBands);
                for (int i = 0; i < cnt; ++i) {
                    const auto& b = p.parametricBands[i];
                    if (b.isAudiblyActive() && b.gainDb > 1.5f &&
                        (b.freqHz <= 125.0f || b.type == kBandLowShelf)) {
                        hasHeavyBassBoost = true;
                        break;
                    }
                }
            } else {
                int checkCnt = (p.graphicBandCount == 5) ? 1 : (p.graphicBandCount == 15 ? 4 : (p.graphicBandCount == 31 ? 9 : 3));
                for (int i = 0; i < checkCnt && i < static_cast<int>(p.graphicBandsDb.size()); ++i) {
                    if (p.graphicBandsDb[i] > 1.5f) { hasHeavyBassBoost = true; break; }
                }
            }
        }
        if (hasHeavyBassBoost) {
            subSonicGuard_.setHighPass(sr, 14.5, 0.7071, kChanStereo, rampSamples);
        } else {
            subSonicGuard_.setPassthrough(rampSamples);
        }

        // Sweep Filter
        if (p.filterType != kFilterOff) {
            double fc = 20.0 * std::pow(1000.0, clampd(p.filterCutoffNorm, 0.0, 1.0));
            switch (p.filterType) {
                case kFilterLp: sweepFilter_.setLowPass(sr, fc, p.filterResonanceQ, kChanStereo, rampSamples); break;
                case kFilterHp: sweepFilter_.setHighPass(sr, fc, p.filterResonanceQ, kChanStereo, rampSamples); break;
                case kFilterBp: sweepFilter_.setBandPass(sr, fc, p.filterResonanceQ, kChanStereo, rampSamples); break;
                default:        sweepFilter_.setPassthrough(rampSamples); break;
            }
        } else {
            sweepFilter_.setPassthrough(rampSamples);
        }

        // AutoEQ
        activeAutoEqCount_ = 0;
        if (p.autoEqFilterCount > 0) {
            int cnt = std::min<int>(p.autoEqFilterCount, kMaxAutoEqFilters);
            for (int i = 0; i < cnt; ++i) {
                autoEqBiquads_[i].setFromSpec(sr, p.autoEqFilters[i], rampSamples);
                if (autoEqBiquads_[i].active) activeAutoEqSlots_[activeAutoEqCount_++] = i;
            }
            for (int i = cnt; i < static_cast<int>(kMaxAutoEqFilters); ++i) {
                autoEqBiquads_[i].setPassthrough(rampSamples);
                if (autoEqBiquads_[i].active) activeAutoEqSlots_[activeAutoEqCount_++] = i;
            }
        } else {
            static constexpr double kIso10[10] = {
                32.0, 64.0, 125.0, 250.0, 500.0, 1000.0, 2000.0, 4000.0, 8000.0, 16000.0
            };
            solveGraphicBandGains(sr, kIso10, p.autoEqIsoBandsDb.data(), 10, 0.90);
            for (int i = 0; i < 10; ++i) {
                autoEqBiquads_[i].setPeaking(sr, kIso10[i], 0.90, solverGains_[i], kChanStereo, rampSamples);
                if (autoEqBiquads_[i].active) activeAutoEqSlots_[activeAutoEqCount_++] = i;
            }
            for (int i = 10; i < static_cast<int>(kMaxAutoEqFilters); ++i) {
                autoEqBiquads_[i].setPassthrough(rampSamples);
                if (autoEqBiquads_[i].active) activeAutoEqSlots_[activeAutoEqCount_++] = i;
            }
        }
    }

    inline float nextRandUnit() {
        uint32_t x = rngState_;
        x ^= x << 13;
        x ^= x >> 17;
        x ^= x << 5;
        rngState_ = x;
        return static_cast<float>(x & 0x7FFFFFFFu) / 2147483647.0f;
    }

    template <size_t N>
    static inline float readLinearWrap(const std::array<float, N>& buf, int size, int writePos, float delaySamples) {
        float rp = static_cast<float>(writePos) - delaySamples;
        while (rp < 0.0f) rp += static_cast<float>(size);
        int i0 = static_cast<int>(rp) & (size - 1);
        int i1 = (i0 + 1) & (size - 1);
        float fr = rp - std::floor(rp);
        return buf[i0] + (buf[i1] - buf[i0]) * fr;
    }

    template <size_t N>
    static inline float readCubicWrap(const std::array<float, N>& buf, int size, int writePos, float delaySamples) {
        float clamped = clampf(delaySamples, 2.0f, static_cast<float>(size - 3));
        float rp = static_cast<float>(writePos) - clamped;
        while (rp < 0.0f) rp += static_cast<float>(size);
        float fFloor = std::floor(rp);
        int mask = size - 1;
        int i1 = static_cast<int>(fFloor) & mask;
        float frac = clampf(rp - fFloor, 0.0f, 1.0f);
        int i0 = (i1 - 1) & mask;
        int i2 = (i1 + 1) & mask;
        int i3 = (i1 + 2) & mask;
        float y0 = buf[i0];
        float y1 = buf[i1];
        float y2 = buf[i2];
        float y3 = buf[i3];
        float c0 = y1;
        float c1 = 0.5f * (y2 - y0);
        float c2 = y0 - 2.5f * y1 + 2.0f * y2 - 0.5f * y3;
        float c3 = 0.5f * (y3 - y0) + 1.5f * (y1 - y2);
        return ((c3 * frac + c2) * frac + c1) * frac + c0;
    }

    static inline float readLinearVec(const std::vector<float>& buf, int writePos, float delaySamples) {
        int len = static_cast<int>(buf.size());
        float rp = static_cast<float>(writePos) - delaySamples;
        while (rp < 0.0f) rp += static_cast<float>(len);
        int i0 = static_cast<int>(rp) % len;
        int i1 = (i0 + 1) % len;
        float fr = rp - std::floor(rp);
        return buf[i0] + (buf[i1] - buf[i0]) * fr;
    }

    int sampleRate_ = 48000;
    DspSnapshot params_{};
    double preampSmoothed_ = 1.0;

    StereoPitchShifter pitchShifter_{};

    std::array<float, kTapeBufSize> tapeL_{};
    std::array<float, kTapeBufSize> tapeR_{};
    int tapePos_ = 0;
    double wobblePhaseSlow_ = 0.0;
    double wobblePhaseFast_ = 0.0;
    float vinylPink_ = 0.0f, vinylPopEnvL_ = 0.0f, vinylPopEnvR_ = 0.0f;
    uint32_t rngState_ = 0x13579BDFu;

    StereoBiquad bassShelf_{};
    StereoBiquad trebleShelf_{};
    StereoBiquad subSonicGuard_{};
    StereoBiquad sweepFilter_{};
    std::array<StereoBiquad, kMaxParametricBands> eqBiquads_{};
    std::array<int, kMaxParametricBands> activeEqSlots_{};
    int activeEqCount_ = 0;
    std::array<StereoBiquad, kMaxAutoEqFilters> autoEqBiquads_{};
    std::array<int, kMaxAutoEqFilters> activeAutoEqSlots_{};
    int activeAutoEqCount_ = 0;

    double solverMatrix_[32][32]{};
    double solverAug_[32][33]{};
    double solverGains_[32]{};
    double solverErr_[32]{};
    double solverDelta_[32]{};
    double solverCoeffs_[32][5]{};
    double solverCtrlFreqs_[64]{};
    double solverCtrlTargets_[64]{};
    double solverCtrlWeights_[64]{};
    double solverDesignMat_[64][32]{};
    double solverCtrlErr_[64]{};

    float crushHoldL_ = 0.0f, crushHoldR_ = 0.0f, crushCounter_ = 0.0f;

    std::array<float, kChorusBufSize> chorusL_{};
    std::array<float, kChorusBufSize> chorusR_{};
    int chorusPos_ = 0;
    double chorusPhase_ = 0.0;

    double stutterPhase_ = 0.0;
    float stutterEnvSmoothed_ = 1.0f;
    double autoPanPhase_ = 0.0;
    double orbitPhase_ = 0.0;
    double orbitSpeedSmoothed_ = 0.14;
    double orbitMusicMultSmoothed_ = 1.0;
    float orbitFastEnv_ = 0.0f;
    float orbitMidEnv_ = 0.0f;
    float orbitSlowRef_ = 0.18f;
    float orbitGrooveEnv_ = 0.0f;
    float orbitDepthSmoothed_ = 0.68f;
    float orbitWetSmoothed_ = 0.0f;
    float orbitBassLpL_ = 0.0f, orbitBassLpR_ = 0.0f;

    std::array<float, kItdBufSize> itdL_{};
    std::array<float, kItdBufSize> itdR_{};
    int itdPos_ = 0;
    float hsPrevInL_ = 0.0f, hsPrevOutL_ = 0.0f;
    float hsPrevInR_ = 0.0f, hsPrevOutR_ = 0.0f;
    FixedStereoBiquad orbitFrontBpf_{};
    FixedStereoBiquad orbitRearNotchBpf_{};
    FixedStereoBiquad orbitRearWarmBpf_{};
    float rearLpL_ = 0.0f, rearLpR_ = 0.0f;
    std::vector<float> orbitErL_{};
    std::vector<float> orbitErR_{};
    int orbitErLen_ = 2048;
    int orbitErPos_ = 0;
    float orbitErLpL_ = 0.0f, orbitErLpR_ = 0.0f;
    float monoBassLp1L_ = 0.0f, monoBassLp2L_ = 0.0f;
    float monoBassLp1R_ = 0.0f, monoBassLp2R_ = 0.0f;
    AllpassLine apSide1_{37}, apSide2_{79};
    std::array<float, kCfBufSize> cfL_{};
    std::array<float, kCfBufSize> cfR_{};
    int cfPos_ = 0;
    float cfLpL_ = 0.0f, cfLpR_ = 0.0f;

    std::vector<float> delayL_{};
    std::vector<float> delayR_{};
    int delayLen_ = 72000;
    int delayPos_ = 0;
    float delayToneLpL_ = 0.0f, delayToneLpR_ = 0.0f;

    std::array<float, kPreDelayBufSize> preDelayL_{};
    std::array<float, kPreDelayBufSize> preDelayR_{};
    int preDelayPos_ = 0;
    std::array<float, kErBufSize> erL_{};
    std::array<float, kErBufSize> erR_{};
    int erPos_ = 0;
    AllpassLine apL1_{241}, apL2_{577}, apR1_{263}, apR2_{613};
    std::array<std::vector<float>, 8> fdnBuf_{};
    std::array<int, 8> fdnLen_{};
    std::array<int, 8> fdnPos_{};
    std::array<float, 8> fdnGain_{};
    std::array<float, 8> fdnLp_{};
    float fdnDampCoeff_ = 0.5f;
    float reverbAllpassGain_ = 0.58f;
    uint8_t lastReverbSpace_ = 255;
    float lastReverbDecay_ = -1.0f;
    float lastReverbDamp_ = -1.0f;

    float compEnv_ = 0.0f;

    int dedLimLookaheadLen_ = 144;
    int dedLimAudioDelayLen_ = 149;
    std::vector<float> dedLimDelayL_{};
    std::vector<float> dedLimDelayR_{};
    int dedLimDelayWrite_ = 0;
    int dedDequeCap_ = 148;
    std::vector<int> dedPeakIdx_{};
    std::vector<float> dedPeakVal_{};
    int dedPeakHead_ = 0, dedPeakTail_ = 0;
    int dedSampleCounter_ = 0;
    int dedLimHoldCounter_ = 0;
    std::array<float, 12> dedTpRingL_{};
    std::array<float, 12> dedTpRingR_{};
    int dedTpWrite_ = 0;
    std::vector<float> dedLimBox1_{};
    std::vector<float> dedLimBox2_{};
    double dedLimBox1Sum_ = 72.0;
    double dedLimBox2Sum_ = 72.0;
    int dedLimBox1Idx_ = 0;
    int dedLimBox2Idx_ = 0;
    float bassGuardLp1L_ = 0.0f, bassGuardLp2L_ = 0.0f, bassGuardHp1L_ = 0.0f, bassGuardHp2L_ = 0.0f;
    float bassGuardLp1R_ = 0.0f, bassGuardLp2R_ = 0.0f, bassGuardHp1R_ = 0.0f, bassGuardHp2R_ = 0.0f;
    float bassGuardEnv_ = 1.0f;
    int bassGuardHoldCounter_ = 0;
    std::vector<float> bassGuardDelLoL_{};
    std::vector<float> bassGuardDelLoR_{};
    std::vector<float> bassGuardDelHiL_{};
    std::vector<float> bassGuardDelHiR_{};
    int bassGuardDelWrite_ = 0;
    std::vector<int> bassGuardPeakIdx_{};
    std::vector<float> bassGuardPeakVal_{};
    int bassGuardPeakHead_ = 0, bassGuardPeakTail_ = 0;
    std::vector<float> bassGuardBox1_{};
    std::vector<float> bassGuardBox2_{};
    double bassGuardBox1Sum_ = 72.0;
    double bassGuardBox2Sum_ = 72.0;
    int bassGuardBox1Idx_ = 0, bassGuardBox2Idx_ = 0;
    float limGain_ = 1.0f;
    float limSlowGain_ = 1.0f;
};

} // namespace larrbi
