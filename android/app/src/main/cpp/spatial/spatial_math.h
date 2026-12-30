#pragma once

#include <algorithm>
#include <array>
#include <cmath>
#include <cstdint>
#include <cstring>
#include <vector>

namespace skift::spatial {

static constexpr double kPi    = 3.14159265358979323846;
static constexpr double kTwoPi = 6.28318530717958647692;
static constexpr float  kDenormEps = 1e-24f;
static constexpr double kDenormEps64 = 1e-30;

inline float flushDenorm(float x) noexcept {
    if (!std::isfinite(x)) return 0.0f;
    return (std::fabs(x) < kDenormEps) ? 0.0f : x;
}

inline double flushDenorm64(double x) noexcept {
    if (!std::isfinite(x)) return 0.0;
    return (std::fabs(x) < kDenormEps64) ? 0.0 : x;
}

inline double dbToLinear(double db) noexcept {
    return std::pow(10.0, db * 0.05);
}

// ============================================================================
// 1. 64-Bit Double-Precision Transposed Direct Form II Stereo Biquad
//    Exact Orfanidis (1997) Nyquist-matched Peaking + RBJ Shelves/LP/HP/AP
// ============================================================================
struct Biquad64 {
    double b0 = 1.0, b1 = 0.0, b2 = 0.0;
    double a1 = 0.0, a2 = 0.0;
    double z1L = 0.0, z2L = 0.0;
    double z1R = 0.0, z2R = 0.0;
    bool active = false;

    void reset() noexcept {
        z1L = z2L = z1R = z2R = 0.0;
    }

    void setPassthrough() noexcept {
        b0 = 1.0; b1 = b2 = a1 = a2 = 0.0;
        active = false;
    }

    bool validateAndSet(double nb0, double nb1, double nb2, double na1, double na2, bool act) noexcept {
        // Schur-Cohn stability criterion for 2nd-order denominator 1 + a1 z^-1 + a2 z^-2
        if (!std::isfinite(nb0) || !std::isfinite(nb1) || !std::isfinite(nb2) ||
            !std::isfinite(na1) || !std::isfinite(na2) ||
            std::fabs(na2) >= 0.999999 || std::fabs(na1) >= (1.0 + na2 - 1e-9)) {
            setPassthrough();
            return false;
        }
        b0 = nb0; b1 = nb1; b2 = nb2; a1 = na1; a2 = na2;
        active = act;
        return true;
    }

    // Exact Orfanidis (1997) Nyquist-matched peaking filter
    void setPeakingOrfanidis(double sr, double freqHz, double q, double gainDb) noexcept {
        if (std::fabs(gainDb) < 0.015) {
            setPassthrough();
            return;
        }
        const double safeSr = std::clamp(sr, 8000.0, 384000.0);
        const double fc = std::clamp(freqHz, 15.0, safeSr * 0.495);
        const double safeQ = std::clamp(q, 0.1, 18.0);
        const double w0 = kTwoPi * fc / safeSr;
        const double dw = w0 / safeQ;

        const double G = dbToLinear(std::clamp(gainDb, -24.0, 24.0));
        const double G0 = 1.0;
        const double GB = std::sqrt(G); // 3 dB / half-gain bandwidth definition

        // Analog prototype gain evaluated at Nyquist frequency (w = pi)
        const double nyqRatio = (kPi * kPi - w0 * w0) / (kPi * dw);
        const double G1 = std::sqrt((G * G + nyqRatio * nyqRatio) / (1.0 + nyqRatio * nyqRatio));

        const double G2  = G * G;
        const double G02 = G0 * G0;
        const double G12 = G1 * G1;
        const double GB2 = GB * GB;

        const double F   = std::fabs(G2 - GB2);
        const double G00 = std::fabs(G2 - G02);
        const double F00 = std::fabs(GB2 - G02);
        const double G01 = std::fabs(G2 - G0 * G1);
        const double G11 = std::fabs(G2 - G12);
        const double F01 = std::fabs(GB2 - G0 * G1);
        const double F11 = std::fabs(GB2 - G12);

        if (F < 1e-15 || G11 < 1e-15 || F11 < 1e-15) {
            setPassthrough();
            return;
        }

        const double tanHalfW0 = std::tan(0.5 * w0);
        const double W2 = std::sqrt(G11 / G00) * (tanHalfW0 * tanHalfW0);
        const double tanHalfDw = std::tan(0.5 * std::clamp(dw, 1e-5, kPi * 0.95));
        const double DW = (1.0 + std::sqrt(F00 / F11) * W2) * tanHalfDw;

        const double C = F11 * DW * DW - 2.0 * W2 * (F01 - std::sqrt(F00 * F11));
        const double D = 2.0 * W2 * (G01 - std::sqrt(G00 * G11));
        const double A = std::sqrt(std::max(0.0, (C + D) / F));
        const double B = std::sqrt(std::max(0.0, (G2 * C + GB2 * D) / F));

        const double denom = 1.0 + W2 + A;
        if (std::fabs(denom) < 1e-15) {
            setPassthrough();
            return;
        }
        const double inv = 1.0 / denom;
        validateAndSet(
            (G1 + G0 * W2 + B) * inv,
            -2.0 * (G1 - G0 * W2) * inv,
            (G1 + G0 * W2 - B) * inv,
            -2.0 * (1.0 - W2) * inv,
            (1.0 + W2 - A) * inv,
            true);
    }

    void setLowShelf(double sr, double freqHz, double gainDb, double q = 0.70710678) noexcept {
        if (std::fabs(gainDb) < 0.015) {
            setPassthrough();
            return;
        }
        const double safeSr = std::clamp(sr, 8000.0, 384000.0);
        const double fc = std::clamp(freqHz, 15.0, safeSr * 0.495);
        const double A = std::pow(10.0, std::clamp(gainDb, -24.0, 24.0) / 40.0);
        const double w0 = kTwoPi * fc / safeSr;
        const double cosW0 = std::cos(w0);
        const double sinW0 = std::sin(w0);
        const double alpha = sinW0 / (2.0 * std::clamp(q, 0.1, 18.0));
        const double twoSqrtAAlpha = 2.0 * std::sqrt(A) * alpha;
        const double invA0 = 1.0 / ((A + 1.0) + (A - 1.0) * cosW0 + twoSqrtAAlpha);
        validateAndSet(
            A * ((A + 1.0) - (A - 1.0) * cosW0 + twoSqrtAAlpha) * invA0,
            2.0 * A * ((A - 1.0) - (A + 1.0) * cosW0) * invA0,
            A * ((A + 1.0) - (A - 1.0) * cosW0 - twoSqrtAAlpha) * invA0,
            -2.0 * ((A - 1.0) + (A + 1.0) * cosW0) * invA0,
            ((A + 1.0) + (A - 1.0) * cosW0 - twoSqrtAAlpha) * invA0,
            true);
    }

    void setHighShelf(double sr, double freqHz, double gainDb, double q = 0.70710678) noexcept {
        if (std::fabs(gainDb) < 0.015) {
            setPassthrough();
            return;
        }
        const double safeSr = std::clamp(sr, 8000.0, 384000.0);
        const double fc = std::clamp(freqHz, 15.0, safeSr * 0.495);
        const double A = std::pow(10.0, std::clamp(gainDb, -24.0, 24.0) / 40.0);
        const double w0 = kTwoPi * fc / safeSr;
        const double cosW0 = std::cos(w0);
        const double sinW0 = std::sin(w0);
        const double alpha = sinW0 / (2.0 * std::clamp(q, 0.1, 18.0));
        const double twoSqrtAAlpha = 2.0 * std::sqrt(A) * alpha;
        const double invA0 = 1.0 / ((A + 1.0) - (A - 1.0) * cosW0 + twoSqrtAAlpha);
        validateAndSet(
            A * ((A + 1.0) + (A - 1.0) * cosW0 + twoSqrtAAlpha) * invA0,
            -2.0 * A * ((A - 1.0) + (A + 1.0) * cosW0) * invA0,
            A * ((A + 1.0) + (A - 1.0) * cosW0 - twoSqrtAAlpha) * invA0,
            2.0 * ((A - 1.0) - (A + 1.0) * cosW0) * invA0,
            ((A + 1.0) - (A - 1.0) * cosW0 - twoSqrtAAlpha) * invA0,
            true);
    }

    void setLowPass(double sr, double freqHz, double q = 0.70710678) noexcept {
        const double safeSr = std::clamp(sr, 8000.0, 384000.0);
        const double fc = std::clamp(freqHz, 15.0, safeSr * 0.49);
        const double w0 = kTwoPi * fc / safeSr;
        const double cosW0 = std::cos(w0);
        const double alpha = std::sin(w0) / (2.0 * std::clamp(q, 0.1, 18.0));
        const double invA0 = 1.0 / (1.0 + alpha);
        validateAndSet(
            0.5 * (1.0 - cosW0) * invA0,
            (1.0 - cosW0) * invA0,
            0.5 * (1.0 - cosW0) * invA0,
            -2.0 * cosW0 * invA0,
            (1.0 - alpha) * invA0,
            true);
    }

    void setHighPass(double sr, double freqHz, double q = 0.70710678) noexcept {
        const double safeSr = std::clamp(sr, 8000.0, 384000.0);
        const double fc = std::clamp(freqHz, 10.0, safeSr * 0.49);
        const double w0 = kTwoPi * fc / safeSr;
        const double cosW0 = std::cos(w0);
        const double alpha = std::sin(w0) / (2.0 * std::clamp(q, 0.1, 18.0));
        const double invA0 = 1.0 / (1.0 + alpha);
        validateAndSet(
            0.5 * (1.0 + cosW0) * invA0,
            -(1.0 + cosW0) * invA0,
            0.5 * (1.0 + cosW0) * invA0,
            -2.0 * cosW0 * invA0,
            (1.0 - alpha) * invA0,
            true);
    }

    inline double processMono(double x) noexcept {
        if (!active) return x;
        const double y = b0 * x + z1L;
        z1L = flushDenorm64(b1 * x - a1 * y + z2L);
        z2L = flushDenorm64(b2 * x - a2 * y);
        return y;
    }

    inline void processStereo(double& l, double& r) noexcept {
        if (!active) return;
        const double yL = b0 * l + z1L;
        z1L = flushDenorm64(b1 * l - a1 * yL + z2L);
        z2L = flushDenorm64(b2 * l - a2 * yL);
        l = yL;

        const double yR = b0 * r + z1R;
        z1R = flushDenorm64(b1 * r - a1 * yR + z2R);
        z2R = flushDenorm64(b2 * r - a2 * yR);
        r = yR;
    }
};

// Linkwitz-Riley 4th-order (24 dB/oct, phase-aligned sum = allpass unity magnitude)
struct Lr4Crossover64 {
    Biquad64 lp1, lp2;
    Biquad64 hp1, hp2;

    void configure(double sr, double freqHz) noexcept {
        // Two cascaded 2nd-order Butterworth (Q = 1/sqrt(2)) sections = exact LR4
        constexpr double kButterQ = 0.7071067811865476;
        lp1.setLowPass(sr, freqHz, kButterQ);
        lp2.setLowPass(sr, freqHz, kButterQ);
        hp1.setHighPass(sr, freqHz, kButterQ);
        hp2.setHighPass(sr, freqHz, kButterQ);
    }

    void reset() noexcept {
        lp1.reset(); lp2.reset();
        hp1.reset(); hp2.reset();
    }

    inline void splitStereo(
        double inL, double inR,
        double& lowL, double& lowR,
        double& hiL, double& hiR) noexcept {
        lowL = inL; lowR = inR;
        lp1.processStereo(lowL, lowR);
        lp2.processStereo(lowL, lowR);
        hiL = inL; hiR = inR;
        hp1.processStereo(hiL, hiR);
        hp2.processStereo(hiL, hiR);
    }
};

// ============================================================================
// 2. Zero-Allocation Radix-2 Cooley-Tukey FFT (float32 / double64)
// ============================================================================
struct ComplexF {
    float re = 0.0f;
    float im = 0.0f;
};

struct ComplexD {
    double re = 0.0;
    double im = 0.0;
};

class Radix2FftF {
public:
    static constexpr int kMaxN = 4096;

    void init(int n) {
        n_ = n;
        bitRev_.resize(n);
        twiddles_.resize(n / 2);
        int bits = 0;
        while ((1 << bits) < n) ++bits;
        for (int i = 0; i < n; ++i) {
            int r = 0;
            for (int b = 0; b < bits; ++b) {
                r = (r << 1) | ((i >> b) & 1);
            }
            bitRev_[i] = r;
        }
        for (int k = 0; k < n / 2; ++k) {
            const double ang = -kTwoPi * static_cast<double>(k) / static_cast<double>(n);
            twiddles_[k] = { static_cast<float>(std::cos(ang)), static_cast<float>(std::sin(ang)) };
        }
    }

    int size() const noexcept { return n_; }

    void transform(ComplexF* data, bool inverse) const noexcept {
        const int n = n_;
        for (int i = 0; i < n; ++i) {
            const int j = bitRev_[i];
            if (i < j) std::swap(data[i], data[j]);
        }
        for (int len = 2; len <= n; len <<= 1) {
            const int half = len >> 1;
            const int step = n / len;
            for (int i = 0; i < n; i += len) {
                for (int j = 0; j < half; ++j) {
                    const ComplexF wRaw = twiddles_[j * step];
                    const float wr = wRaw.re;
                    const float wi = inverse ? -wRaw.im : wRaw.im;
                    const ComplexF u = data[i + j];
                    const ComplexF v = data[i + j + half];
                    const float tr = v.re * wr - v.im * wi;
                    const float ti = v.re * wi + v.im * wr;
                    data[i + j]        = { u.re + tr, u.im + ti };
                    data[i + j + half] = { u.re - tr, u.im - ti };
                }
            }
        }
        if (inverse) {
            const float invN = 1.0f / static_cast<float>(n);
            for (int i = 0; i < n; ++i) {
                data[i].re *= invN;
                data[i].im *= invN;
            }
        }
    }

private:
    int n_ = 0;
    std::vector<int> bitRev_;
    std::vector<ComplexF> twiddles_;
};

inline void fftDoubleInPlace(std::vector<ComplexD>& data, bool inverse) {
    const int n = static_cast<int>(data.size());
    int bits = 0;
    while ((1 << bits) < n) ++bits;
    for (int i = 0; i < n; ++i) {
        int j = 0;
        for (int b = 0; b < bits; ++b) j = (j << 1) | ((i >> b) & 1);
        if (i < j) std::swap(data[i], data[j]);
    }
    for (int len = 2; len <= n; len <<= 1) {
        const int half = len >> 1;
        const double angStep = (inverse ? kTwoPi : -kTwoPi) / static_cast<double>(len);
        const double wStepRe = std::cos(angStep);
        const double wStepIm = std::sin(angStep);
        for (int i = 0; i < n; i += len) {
            double wr = 1.0, wi = 0.0;
            for (int j = 0; j < half; ++j) {
                const ComplexD u = data[i + j];
                const ComplexD v = data[i + j + half];
                const double tr = v.re * wr - v.im * wi;
                const double ti = v.re * wi + v.im * wr;
                data[i + j]        = { u.re + tr, u.im + ti };
                data[i + j + half] = { u.re - tr, u.im - ti };
                const double nextWr = wr * wStepRe - wi * wStepIm;
                wi = wr * wStepIm + wi * wStepRe;
                wr = nextWr;
            }
        }
    }
    if (inverse) {
        const double invN = 1.0 / static_cast<double>(n);
        for (int i = 0; i < n; ++i) {
            data[i].re *= invN;
            data[i].im *= invN;
        }
    }
}

// ============================================================================
// 3. Uniform Partitioned Overlap-Save True-Stereo FFT Convolver (2x2 Matrix)
//    B = 256 samples, N = 512 FFT, up to 16 partitions (4096 taps = 85ms @ 48k)
//    Zero allocations inside process(). Double-buffered IR banks for lock-free swap.
// ============================================================================
class TrueStereoPartitionedConvolver {
public:
    static constexpr int kBlockSize      = 256;
    static constexpr int kFftSize        = 512;
    static constexpr int kMaxPartitions  = 16;
    static constexpr int kMaxIrTaps      = kBlockSize * kMaxPartitions;

    struct IrBank {
        int numPartitions = 0;
        int tapCount = 0;
        bool hasCrossTerms = false; // true for true-stereo 4-ch (LL, LR, RL, RR)
        // [partition][bin]
        std::array<std::array<ComplexF, kFftSize>, kMaxPartitions> Hll{};
        std::array<std::array<ComplexF, kFftSize>, kMaxPartitions> Hlr{};
        std::array<std::array<ComplexF, kFftSize>, kMaxPartitions> Hrl{};
        std::array<std::array<ComplexF, kFftSize>, kMaxPartitions> Hrr{};
    };

    TrueStereoPartitionedConvolver() {
        fft_.init(kFftSize);
        resetState();
    }

    void resetState() noexcept {
        inPos_ = 0;
        fdlPos_ = 0;
        std::memset(inBufL_.data(), 0, sizeof(inBufL_));
        std::memset(inBufR_.data(), 0, sizeof(inBufR_));
        std::memset(outBufL_.data(), 0, sizeof(outBufL_));
        std::memset(outBufR_.data(), 0, sizeof(outBufR_));
        for (int p = 0; p < kMaxPartitions; ++p) {
            std::memset(fdlL_[p].data(), 0, sizeof(fdlL_[p]));
            std::memset(fdlR_[p].data(), 0, sizeof(fdlR_[p]));
        }
    }

    // Builds partitioned spectra offline (call from control/configure thread only).
    void buildBank(
        IrBank& bank,
        const float* hLL, const float* hLR,
        const float* hRL, const float* hRR,
        int tapCount) const {
        const int clampedTaps = std::clamp(tapCount, 1, kMaxIrTaps);
        const int parts = std::clamp((clampedTaps + kBlockSize - 1) / kBlockSize, 1, kMaxPartitions);
        bank.numPartitions = parts;
        bank.tapCount = clampedTaps;
        bank.hasCrossTerms = (hLR != nullptr && hRL != nullptr);

        auto encodeChannel = [&](const float* ir, std::array<std::array<ComplexF, kFftSize>, kMaxPartitions>& dst) {
            for (int p = 0; p < parts; ++p) {
                auto& spectrum = dst[p];
                for (int i = 0; i < kFftSize; ++i) spectrum[i] = { 0.0f, 0.0f };
                if (ir != nullptr) {
                    const int start = p * kBlockSize;
                    const int len = std::min(kBlockSize, clampedTaps - start);
                    for (int i = 0; i < len; ++i) {
                        spectrum[i].re = ir[start + i];
                    }
                    fft_.transform(spectrum.data(), false);
                }
            }
        };

        encodeChannel(hLL, bank.Hll);
        encodeChannel(hRR ? hRR : hLL, bank.Hrr);
        if (bank.hasCrossTerms) {
            encodeChannel(hLR, bank.Hlr);
            encodeChannel(hRL, bank.Hrl);
        }
    }

    // Real-time sample-by-sample stereo processing (ZERO allocations, ZERO locks).
    inline void processSample(const IrBank& bank, float inL, float inR, float& outL, float& outR) noexcept {
        if (bank.numPartitions <= 0) {
            outL = inL;
            outR = inR;
            return;
        }
        // Output from previously computed overlap-save block
        outL = outBufL_[inPos_];
        outR = outBufR_[inPos_];

        // Shift into second half of 512-sample overlap-save input window
        inBufL_[kBlockSize + inPos_] = inL;
        inBufR_[kBlockSize + inPos_] = inR;

        if (++inPos_ >= kBlockSize) {
            processBlock(bank);
            inPos_ = 0;
        }
    }

private:
    void processBlock(const IrBank& bank) noexcept {
        // 1. Transform 512-sample overlap-save input [prevBlock | curBlock] into FDL slot
        auto& xL = fdlL_[fdlPos_];
        auto& xR = fdlR_[fdlPos_];
        for (int i = 0; i < kFftSize; ++i) {
            xL[i] = { inBufL_[i], 0.0f };
            xR[i] = { inBufR_[i], 0.0f };
        }
        fft_.transform(xL.data(), false);
        fft_.transform(xR.data(), false);

        // Slide second half -> first half for next block's overlap
        std::memcpy(inBufL_.data(), inBufL_.data() + kBlockSize, kBlockSize * sizeof(float));
        std::memcpy(inBufR_.data(), inBufR_.data() + kBlockSize, kBlockSize * sizeof(float));

        // 2. Frequency-domain complex MAC across all partitions
        for (int k = 0; k < kFftSize; ++k) {
            accL_[k] = { 0.0f, 0.0f };
            accR_[k] = { 0.0f, 0.0f };
        }

        const int parts = bank.numPartitions;
        const bool cross = bank.hasCrossTerms;
        for (int p = 0; p < parts; ++p) {
            int slot = fdlPos_ - p;
            if (slot < 0) slot += kMaxPartitions;
            const auto& xl = fdlL_[slot];
            const auto& xr = fdlR_[slot];
            const auto& hll = bank.Hll[p];
            const auto& hrr = bank.Hrr[p];

            if (!cross) {
                for (int k = 0; k < kFftSize; ++k) {
                    accL_[k].re += xl[k].re * hll[k].re - xl[k].im * hll[k].im;
                    accL_[k].im += xl[k].re * hll[k].im + xl[k].im * hll[k].re;
                    accR_[k].re += xr[k].re * hrr[k].re - xr[k].im * hrr[k].im;
                    accR_[k].im += xr[k].re * hrr[k].im + xr[k].im * hrr[k].re;
                }
            } else {
                const auto& hlr = bank.Hlr[p];
                const auto& hrl = bank.Hrl[p];
                for (int k = 0; k < kFftSize; ++k) {
                    // outL = L*Hll + R*Hrl; outR = L*Hlr + R*Hrr
                    accL_[k].re += (xl[k].re * hll[k].re - xl[k].im * hll[k].im)
                                 + (xr[k].re * hrl[k].re - xr[k].im * hrl[k].im);
                    accL_[k].im += (xl[k].re * hll[k].im + xl[k].im * hll[k].re)
                                 + (xr[k].re * hrl[k].im + xr[k].im * hrl[k].re);
                    accR_[k].re += (xl[k].re * hlr[k].re - xl[k].im * hlr[k].im)
                                 + (xr[k].re * hrr[k].re - xr[k].im * hrr[k].im);
                    accR_[k].im += (xl[k].re * hlr[k].im + xl[k].im * hlr[k].re)
                                 + (xr[k].re * hrr[k].im + xr[k].im * hrr[k].re);
                }
            }
        }

        // 3. Inverse FFT and take valid second half (overlap-save)
        fft_.transform(accL_.data(), true);
        fft_.transform(accR_.data(), true);
        for (int i = 0; i < kBlockSize; ++i) {
            outBufL_[i] = flushDenorm(accL_[kBlockSize + i].re);
            outBufR_[i] = flushDenorm(accR_[kBlockSize + i].re);
        }

        if (++fdlPos_ >= kMaxPartitions) fdlPos_ = 0;
    }

    Radix2FftF fft_;
    int inPos_ = 0;
    int fdlPos_ = 0;
    std::array<float, kFftSize> inBufL_{};
    std::array<float, kFftSize> inBufR_{};
    std::array<float, kBlockSize> outBufL_{};
    std::array<float, kBlockSize> outBufR_{};
    std::array<std::array<ComplexF, kFftSize>, kMaxPartitions> fdlL_{};
    std::array<std::array<ComplexF, kFftSize>, kMaxPartitions> fdlR_{};
    std::array<ComplexF, kFftSize> accL_{};
    std::array<ComplexF, kFftSize> accR_{};
};

// ============================================================================
// 4. Analytical Brown-Duda Spherical-Head + CIPIC Pinna 3D HRIR Synthesizer
//    Synthesizes physical 128-tap binaural impulse responses (hL, hR) for any
//    3D azimuth (deg: 0=front, +left, -right) and elevation (deg: -40..+90).
// ============================================================================
struct BinauralHrir {
    static constexpr int kTaps = 128;
    std::array<float, kTaps> left{};
    std::array<float, kTaps> right{};
};

inline BinauralHrir synthesize3dHrir(
    double sampleRate,
    double azimuthDeg,     // +left, -right, 0=front, +-180=back
    double elevationDeg,   // 0=ear level, +90=directly overhead (Voice of God)
    double distanceM = 2.0) {
    BinauralHrir out{};
    const double sr = std::clamp(sampleRate, 8000.0, 192000.0);
    const double azRad = azimuthDeg * (kPi / 180.0);
    const double elRad = std::clamp(elevationDeg, -45.0, 90.0) * (kPi / 180.0);

    // 3D unit vector to sound source (x = right, y = front, z = up)
    const double cosEl = std::cos(elRad);
    const double sx = -std::sin(azRad) * cosEl; // +right, -left
    const double sy =  std::cos(azRad) * cosEl; // +front, -back
    const double sz =  std::sin(elRad);         // +up

    // Ear unit vectors: left ear = (-1, 0, 0), right ear = (+1, 0, 0)
    // Angle of incidence relative to each ear axis: cos(theta_ear) = dot(s, ear)
    const double cosThetaL = std::clamp(-sx, -1.0, 1.0);
    const double cosThetaR = std::clamp( sx, -1.0, 1.0);
    const double thetaL = std::acos(cosThetaL); // 0 = directly at left ear, pi = far side
    const double thetaR = std::acos(cosThetaR);

    // Woodworth-Schlosberg spherical-head ITD (head radius a = 0.0875 m, c = 343 m/s)
    constexpr double kHeadRadius = 0.0875;
    constexpr double kSpeedOfSound = 343.0;
    const double sinAzEff = std::clamp(std::fabs(sx), 0.0, 1.0);
    const double azEff = std::asin(sinAzEff);
    const double itdSec = (kHeadRadius / kSpeedOfSound) * (azEff + sinAzEff);
    const double itdSamples = itdSec * sr;

    // Base alignment delay so fractional-delay sinc never truncates causal edge
    const double baseDelay = 18.0;
    const double delayL = baseDelay + (sx > 0.0 ? itdSamples : 0.0);
    const double delayR = baseDelay + (sx < 0.0 ? itdSamples : 0.0);

    // Distance attenuation (normalized to 1.0 at 2.0m)
    const double distGain = std::clamp(2.0 / std::max(0.6, distanceM), 0.35, 1.45);

    auto renderEar = [&](double thetaEar, double delaySamp, std::array<float, BinauralHrir::kTaps>& dst) {
        // 1. Generate windowed-sinc fractional impulse at exact ITD
        std::array<double, BinauralHrir::kTaps> imp{};
        const int center = static_cast<int>(std::round(delaySamp));
        for (int n = 0; n < BinauralHrir::kTaps; ++n) {
            const double d = static_cast<double>(n) - delaySamp;
            if (std::fabs(d) < 1e-9) {
                imp[n] = 1.0;
            } else if (std::fabs(d) <= 12.0) {
                const double win = 0.54 + 0.46 * std::cos(kPi * d / 12.0); // Hamming
                imp[n] = (std::sin(kPi * d) / (kPi * d)) * win;
            }
        }
        (void)center;

        // 2. Brown & Duda (1998) Spherical Head Shadow 1st-order pole-zero filter:
        //    alpha(theta) = (1 + alpha_min/2) + (1 - alpha_min/2)*cos(theta / theta_min * pi)
        //    H_hs(s) = (alpha*s + w0) / (s + w0), w0 = c / a (~3920 rad/s)
        constexpr double alphaMin = 0.12;
        constexpr double thetaMin = 150.0 * (kPi / 180.0);
        const double alpha = (1.0 + 0.5 * alphaMin)
                           + (1.0 - 0.5 * alphaMin) * std::cos(std::min(thetaEar, thetaMin) * (kPi / thetaMin));
        const double w0 = (kSpeedOfSound / kHeadRadius) / sr; // rad/sample
        // Bilinear transform of (alpha*s + w0)/(s + w0)
        const double k = 2.0;
        const double invDen = 1.0 / (k + w0);
        const double hsB0 = (alpha * k + w0) * invDen;
        const double hsB1 = (w0 - alpha * k) * invDen;
        const double hsA1 = (w0 - k) * invDen;

        double prevX = 0.0, prevY = 0.0;
        for (int n = 0; n < BinauralHrir::kTaps; ++n) {
            const double x = imp[n];
            const double y = hsB0 * x + hsB1 * prevX - hsA1 * prevY;
            prevX = x; prevY = y;
            imp[n] = y;
        }

        // 3. Shaw / CIPIC Elevation- & Front/Back-Dependent Pinna Cues:
        //    - Pinna primary notch shifts UP with elevation: ~6.2 kHz (el=0) -> ~9.8 kHz (el=+60) -> vanishes near +90
        //    - Overhead (+elevation) Blauert boosted band around 7.5..9.0 kHz
        //    - Front vs Rear: front has slight 3.2 kHz concha gain, rear has 4.2 kHz / 10 kHz shadowing
        const double elNorm = std::clamp((elevationDeg + 30.0) / 120.0, 0.0, 1.0);
        const double pinnaNotchHz = 5800.0 + elNorm * 4400.0;
        const double notchDepthDb = -4.2 * (1.0 - 0.65 * std::max(0.0, sz)); // shallower directly overhead
        const double overheadBoostDb = 3.2 * std::max(0.0, sz); // Blauert overhead cue at ~8.2 kHz
        const double frontBackDb = sy * 1.4; // +front / -rear @ 3.2 kHz

        Biquad64 concha, pinnaNotch, blauertUp, rearShadow;
        concha.setPeakingOrfanidis(sr, 3100.0, 1.8, 1.2 + frontBackDb);
        pinnaNotch.setPeakingOrfanidis(sr, pinnaNotchHz, 3.6, notchDepthDb);
        blauertUp.setPeakingOrfanidis(sr, 8200.0, 2.2, overheadBoostDb);
        if (sy < 0.0) {
            rearShadow.setHighShelf(sr, 6800.0, sy * 2.2, 0.72);
        }

        for (int n = 0; n < BinauralHrir::kTaps; ++n) {
            double v = imp[n];
            v = concha.processMono(v);
            v = pinnaNotch.processMono(v);
            v = blauertUp.processMono(v);
            v = rearShadow.processMono(v);
            // Smooth Hann tail taper on final 16 taps
            if (n >= BinauralHrir::kTaps - 16) {
                const double t = static_cast<double>(n - (BinauralHrir::kTaps - 16)) / 16.0;
                v *= 0.5 * (1.0 + std::cos(kPi * t));
            }
            dst[n] = static_cast<float>(v * distGain);
        }

        // 4. Subtle Torso/Shoulder Reflection (~0.85 ms for elevated sources)
        if (elevationDeg > 10.0) {
            const double torsoDelay = delaySamp + (0.00085 * sr);
            const int idx0 = static_cast<int>(torsoDelay);
            const float torsoGain = static_cast<float>(0.08 * sz * distGain);
            if (idx0 >= 0 && idx0 + 1 < BinauralHrir::kTaps) {
                const float frac = static_cast<float>(torsoDelay - idx0);
                dst[idx0]     += torsoGain * (1.0f - frac);
                dst[idx0 + 1] += torsoGain * frac;
            }
        }
    };

    renderEar(thetaL, delayL, out.left);
    renderEar(thetaR, delayR, out.right);
    return out;
}

// ============================================================================
// 5. Oppenheim-Schafer Real-Cepstrum Minimum-Phase Apodizing FIR Designer
//    Builds a true minimum-phase apodizing filter (ZERO pre-ringing!) with
//    steep attenuation near Nyquist to eliminate digital Gibbs pre-ringing.
// ============================================================================
inline void designApodizingMinPhaseFir(
    double sampleRate,
    std::vector<float>& outIr,
    int outTaps = 256,
    double cutoffFraction = 0.435) {
    // 1. Design high-resolution zero-phase prototype (Kaiser-windowed sinc, beta=8.5)
    constexpr int kFftN = 2048;
    const int protoOrder = 191; // odd length = 191
    const int half = protoOrder / 2;
    const double fc = std::clamp(cutoffFraction, 0.30, 0.475);
    (void)sampleRate;

    // Modified Bessel I0 for Kaiser window
    auto besselI0 = [](double x) -> double {
        double sum = 1.0, term = 1.0;
        const double halfX = 0.5 * x;
        for (int k = 1; k <= 20; ++k) {
            term *= (halfX / k) * (halfX / k);
            sum += term;
        }
        return sum;
    };
    constexpr double beta = 8.5;
    const double invI0Beta = 1.0 / besselI0(beta);

    std::vector<ComplexD> H(kFftN, { 0.0, 0.0 });
    double dcSum = 0.0;
    for (int n = -half; n <= half; ++n) {
        const double sinc = (n == 0) ? (2.0 * fc) : (std::sin(kTwoPi * fc * n) / (kPi * n));
        const double r = static_cast<double>(n) / static_cast<double>(half);
        const double w = besselI0(beta * std::sqrt(std::max(0.0, 1.0 - r * r))) * invI0Beta;
        const double val = sinc * w;
        dcSum += val;
        // Circularly shift zero-phase center to index 0
        const int idx = (n < 0) ? (kFftN + n) : n;
        H[idx].re = val;
    }
    if (std::fabs(dcSum) > 1e-12) {
        for (auto& c : H) c.re /= dcSum;
    }

    // 2. Spectrum -> log(|H| + floor) -> Real Cepstrum -> Causal Lifter -> Minimum-Phase IR
    fftDoubleInPlace(H, false);
    for (int k = 0; k < kFftN; ++k) {
        const double mag = std::max(1e-7, std::hypot(H[k].re, H[k].im));
        H[k] = { std::log(mag), 0.0 };
    }
    fftDoubleInPlace(H, true); // Real cepstrum c[n]

    // Causal minimum-phase window: w[0]=1, w[1..N/2-1]=2, w[N/2]=1, w[N/2+1..N-1]=0
    for (int n = 1; n < kFftN / 2; ++n) {
        H[n].re *= 2.0;
        H[n].im = 0.0;
    }
    H[kFftN / 2].im = 0.0;
    for (int n = kFftN / 2 + 1; n < kFftN; ++n) {
        H[n] = { 0.0, 0.0 };
    }

    fftDoubleInPlace(H, false);
    for (int k = 0; k < kFftN; ++k) {
        const double expRe = std::exp(H[k].re);
        H[k] = { expRe * std::cos(H[k].im), expRe * std::sin(H[k].im) };
    }
    fftDoubleInPlace(H, true);

    outIr.resize(outTaps);
    double sum = 0.0;
    for (int n = 0; n < outTaps; ++n) {
        double v = H[n].re;
        if (n >= outTaps - 16) {
            const double t = static_cast<double>(n - (outTaps - 16)) / 16.0;
            v *= 0.5 * (1.0 + std::cos(kPi * t));
        }
        outIr[n] = static_cast<float>(v);
        sum += v;
    }
    if (std::fabs(sum) > 1e-6) {
        const float invSum = static_cast<float>(1.0 / sum);
        for (float& x : outIr) x *= invSum;
    }
}

// ============================================================================
// 6. Real-Time MQA 36-Bit Magic Sync Word Inspector (Local FLAC/PCM Streams)
//    MQA encodes a 36-bit sync word (0xBE0498C88) XOR-embedded into LSBs of
//    L^R across bit planes 15..23 in 16/24-bit PCM streams.
// ============================================================================
class MqaSyncDetector {
public:
    static constexpr uint64_t kMqaMagic36 = 0xBE0498C88ULL;
    static constexpr uint64_t kMask36     = (1ULL << 36) - 1ULL;

    void reset() noexcept {
        for (auto& s : shiftReg_) s = 0;
        detectedCount_ = 0;
        detected_ = false;
    }

    // Inspects float32 samples quantized to 24-bit integer representation.
    inline void inspectStereo(float l, float r) noexcept {
        if (detected_) return;
        const int32_t li = static_cast<int32_t>(std::lrintf(std::clamp(l, -1.0f, 1.0f) * 8388607.0f));
        const int32_t ri = static_cast<int32_t>(std::lrintf(std::clamp(r, -1.0f, 1.0f) * 8388607.0f));
        const uint32_t xored = static_cast<uint32_t>(li ^ ri);
        // Check bit planes 0..8 (16-bit LSB = bit 8 in 24-bit, 24-bit LSB = bit 0)
        for (int p = 0; p < 9; ++p) {
            const uint64_t bit = (xored >> p) & 1ULL;
            shiftReg_[p] = ((shiftReg_[p] << 1) | bit) & kMask36;
            if (shiftReg_[p] == kMqaMagic36) {
                if (++detectedCount_ >= 2) {
                    detected_ = true;
                    return;
                }
            }
        }
    }

    bool isDetected() const noexcept { return detected_; }

private:
    std::array<uint64_t, 9> shiftReg_{};
    int detectedCount_ = 0;
    bool detected_ = false;
};

// ============================================================================
// 7. Off-Audio-Thread WAV FIR Loader + Kaiser-Sinc Resampler (Dirac Live / BRIR)
// ============================================================================
struct LoadedWavIr {
    int sampleRate = 0;
    int channels = 0; // 1 (mono), 2 (stereo), or 4 (true-stereo LL, LR, RL, RR)
    std::vector<float> ch0;
    std::vector<float> ch1;
    std::vector<float> ch2;
    std::vector<float> ch3;
};

inline std::vector<float> resampleIrKaiserSinc(
    const std::vector<float>& src, int srcSr, int dstSr, int maxTaps) {
    if (src.empty() || srcSr <= 0 || dstSr <= 0) return {};
    if (srcSr == dstSr) {
        const int n = std::min(static_cast<int>(src.size()), maxTaps);
        return std::vector<float>(src.begin(), src.begin() + n);
    }
    const double ratio = static_cast<double>(dstSr) / static_cast<double>(srcSr);
    const int dstLen = std::clamp(static_cast<int>(std::llround(src.size() * ratio)), 1, maxTaps);
    const double cutoff = std::min(1.0, ratio) * 0.96;
    constexpr int kHalfWin = 16;

    std::vector<float> dst(dstLen, 0.0f);
    for (int i = 0; i < dstLen; ++i) {
        const double srcPos = static_cast<double>(i) / ratio;
        const int center = static_cast<int>(std::floor(srcPos));
        double acc = 0.0;
        for (int k = -kHalfWin; k <= kHalfWin; ++k) {
            const int idx = center + k;
            if (idx < 0 || idx >= static_cast<int>(src.size())) continue;
            const double d = srcPos - static_cast<double>(idx);
            const double x = d * cutoff;
            const double sinc = (std::fabs(x) < 1e-9) ? 1.0 : (std::sin(kPi * x) / (kPi * x));
            const double r = d / static_cast<double>(kHalfWin);
            const double win = (std::fabs(r) < 1.0) ? (0.5 * (1.0 + std::cos(kPi * r))) : 0.0;
            acc += static_cast<double>(src[idx]) * sinc * cutoff * win;
        }
        dst[i] = static_cast<float>(acc);
    }
    return dst;
}

} // namespace skift::spatial
