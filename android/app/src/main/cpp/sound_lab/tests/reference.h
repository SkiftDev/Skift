#pragma once
#include "test.h"

namespace verify {
inline Complex referenceFilter(Filter type, double hz, double q, double gainDb, double f, int rate) {
    const double maxF = std::max(0.0, double(rate / 2 - 1));
    const double fc = std::clamp(hz, 0.0, maxF);
    const double w0 = 2.0 * pi * fc / double(rate);
    const double s = std::sin(w0), c = std::cos(w0);
    const double alpha = s / (2.0 * q);
    const double w = 2.0 * pi * f / double(rate);
    const Complex z = std::polar(1.0, -w);
    double b0 = 0, b1 = 0, b2 = 0, a0 = 1 + alpha, a1 = -2 * c, a2 = 1 - alpha;
    switch (type) {
        case Filter::LP: b0 = b2 = (1 - c) * 0.5; b1 = 1 - c; break;
        case Filter::HP: b0 = b2 = (1 + c) * 0.5; b1 = -(1 + c); break;
        case Filter::BP: b0 = alpha; b1 = 0; b2 = -alpha; break;
        case Filter::BP_APO: {
            const double g = std::pow(10.0, gainDb / 20.0);
            b0 = alpha * g; b1 = 0; b2 = -alpha * g; break;
        }
        case Filter::PK: {
            const double A = std::pow(10.0, gainDb / 40.0);
            b0 = 1 + alpha * A; b1 = -2 * c; b2 = 1 - alpha * A;
            a0 = 1 + alpha / A; a1 = -2 * c; a2 = 1 - alpha / A;
            break;
        }
        case Filter::LS: {
            const double A = std::pow(10.0, gainDb / 40.0);
            const double t = 2 * std::sqrt(A) * alpha;
            b0 = A * ((A + 1) - (A - 1) * c + t);
            b1 = 2 * A * ((A - 1) - (A + 1) * c);
            b2 = A * ((A + 1) - (A - 1) * c - t);
            a0 = (A + 1) + (A - 1) * c + t;
            a1 = -2 * ((A - 1) + (A + 1) * c);
            a2 = (A + 1) + (A - 1) * c - t;
            break;
        }
        case Filter::HS: {
            const double A = std::pow(10.0, gainDb / 40.0);
            const double t = 2 * std::sqrt(A) * alpha;
            b0 = A * ((A + 1) + (A - 1) * c + t);
            b1 = -2 * A * ((A - 1) + (A + 1) * c);
            b2 = A * ((A + 1) + (A - 1) * c - t);
            a0 = (A + 1) - (A - 1) * c + t;
            a1 = 2 * ((A - 1) - (A + 1) * c);
            a2 = (A + 1) - (A - 1) * c - t;
            break;
        }
        case Filter::Notch: b0 = 1; b1 = -2 * c; b2 = 1; break;
    }
    return ((b0 + z * (b1 + z * b2)) / a0) / (1.0 + z * (a1 / a0 + z * (a2 / a0)));
}

inline double referenceDb(const Parameters& p, double f, int rate) {
    const double preDb = p.preGainDb(p.preampMb);
    const double bandMax = p.bandMaxDb();
    Complex parallel{1.0, 0.0};
    if (p.tone.enabled) {
        if (p.tone.bassNorm > 0.0) {
            const double k = std::pow(10.0, (p.tone.bassNorm * p.bassMaxDb()) / 20.0) - 1.0;
            parallel += k * referenceFilter(Filter::LP, p.tone.bassHz, p.tone.bassQ, 0.0, f, rate);
        }
        if (p.tone.trebleNorm > 0.0) {
            const double k = std::pow(10.0, (p.tone.trebleNorm * bandMax) / 20.0) - 1.0;
            parallel += k * referenceFilter(Filter::HP, p.tone.trebleHz, p.tone.trebleQ, 0.0, f, rate);
        }
    }
    Complex total = std::pow(10.0, preDb / 20.0) * parallel;
    if (p.eqEnabled && p.mode == Mode::Parametric) {
        for (int i = 0; i < p.user.count; ++i) {
            const auto& b = p.user.bands[i];
            if (!b.enabled) continue;
            const double gDb = b.useRawGainDb ? b.gainDb : b.gainNorm * bandMax;
            total *= referenceFilter(b.type, b.hz, b.q, gDb, f, rate);
        }
    }
    return db(total);
}
} // namespace verify
