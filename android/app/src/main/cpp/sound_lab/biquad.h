#pragma once
#include "parameters.h"
#include <cmath>
#include <complex>

namespace soundlab {
using Complex = std::complex<double>;
inline double linear(double db) { return std::pow(10.0, db / 20.0); }
inline double clean(double x) noexcept {
    return std::isfinite(x) && std::abs(x) > 1e-100 ? x : 0.0;
}

struct Coeff {
    double b0 = 1.0, b1 = 0.0, b2 = 0.0, a1 = 0.0, a2 = 0.0;
    Complex at(Complex z) const {
        return (b0 + z * (b1 + z * b2)) / (1.0 + z * (a1 + z * a2));
    }
};

// Skift EQ equ5_calc_coefs_w_gain: exact 64-bit RBJ/APO biquad designer.
bool design(Filter type, int rate, double freqHz, double q, double gainDb, Coeff& out);

// Skift EQ parallel band scaling: b' = b * (10^(gainDb/20) - 1) via exp2.
inline Coeff scaleParallel(const Coeff& base, double gainDb) noexcept {
    const double k = std::exp2(gainDb * log2_10_div_20) - 1.0;
    return {base.b0 * k, base.b1 * k, base.b2 * k, base.a1, base.a2};
}

struct History {
    double z1 = 0.0, z2 = 0.0;
    double x1 = 0.0, x2 = 0.0, y1 = 0.0, y2 = 0.0;

    // Stage 1: Parallel symmetric TDF-II (b2 == b0; LP Bass & HP Treble)
    double tickParallelSym(double x, const Coeff& c) noexcept {
        const double t = c.b0 * x;
        const double y = z1 + t;
        z1 = z2 + c.b1 * x - c.a1 * y;
        z2 = t - c.a2 * y;
        x2 = x1; x1 = x; y2 = y1; y1 = y;
        return y;
    }

    // Stage 2: Parallel anti-symmetric TDF-II (b1 == 0, b2 == -b0; Graphic EQ BP)
    double tickParallelBp(double x, const Coeff& c) noexcept {
        const double t = c.b2 * x; // -b0 * x
        const double y = z1 - t;   // z1 + b0 * x
        z1 = z2 - c.a1 * y;
        z2 = t - c.a2 * y;
        x2 = x1; x1 = x; y2 = y1; y1 = y;
        return y;
    }

    // Stage 3: Cascaded general TDF-II (Parametric PK/LS/HS/BP_APO/LP/HP/BP/Notch)
    double tickCascade(double x, const Coeff& c) noexcept {
        const double y = z1 + c.b0 * x;
        z1 = z2 + c.b1 * x - c.a1 * y;
        z2 = c.b2 * x - c.a2 * y;
        x2 = x1; x1 = x; y2 = y1; y1 = y;
        return y;
    }

    void sanitize() noexcept {
        z1 = clean(z1); z2 = clean(z2);
        x1 = clean(x1); x2 = clean(x2); y1 = clean(y1); y2 = clean(y2);
    }
};

struct Section {
    Filter type = Filter::PK;
    double hz = 1000.0;
    double q = 1.5;
    double gainDb = 0.0;
    Route route = Route::Stereo;
    Coeff coeff{};
    uint64_t key = 0;
    History state[2]{};

    void inherit(const Section& old) noexcept;

    Stereo tickParallelSym(Stereo x) noexcept {
        return {
            route != Route::Right ? state[0].tickParallelSym(x.left, coeff) : 0.0,
            route != Route::Left  ? state[1].tickParallelSym(x.right, coeff) : 0.0,
        };
    }

    Stereo tickParallelBp(Stereo x) noexcept {
        return {
            route != Route::Right ? state[0].tickParallelBp(x.left, coeff) : 0.0,
            route != Route::Left  ? state[1].tickParallelBp(x.right, coeff) : 0.0,
        };
    }

    Stereo tickCascade(Stereo s) noexcept {
        if (route != Route::Right) s.left = state[0].tickCascade(s.left, coeff);
        if (route != Route::Left)  s.right = state[1].tickCascade(s.right, coeff);
        return s;
    }
};
} // namespace soundlab
