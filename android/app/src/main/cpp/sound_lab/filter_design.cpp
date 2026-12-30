#include "biquad.h"
#include <algorithm>
#include <limits>

namespace soundlab {
static_assert(std::numeric_limits<double>::is_iec559 && sizeof(double) == 8);

bool design(Filter type, int rate, double freqHz, double q, double gainDb, Coeff& out) {
    if (rate < 8000 || !(q > 0.0) || !std::isfinite(freqHz) ||
        !std::isfinite(q) || !std::isfinite(gainDb)) {
        return false;
    }
    // Exact Skift EQ frequency clamp: [0, rate/2 - 1]
    const double maxFreq = std::max(0.0, double(rate / 2 - 1));
    const double f = std::clamp(freqHz, 0.0, maxFreq);
    const double w0 = 2.0 * pi * f / double(rate);
    const double sinW0 = std::sin(w0);
    const double cosW0 = std::cos(w0);
    // Skift EQ uses alpha = sin(w0) / (2 * Q) directly for all 7 filter types.
    const double alpha = sinW0 / (2.0 * q);

    double b0 = 0.0, b1 = 0.0, b2 = 0.0;
    double a0 = 1.0 + alpha, a1 = -2.0 * cosW0, a2 = 1.0 - alpha;

    switch (type) {
        case Filter::LP:
            b0 = (1.0 - cosW0) * 0.5;
            b1 = 1.0 - cosW0;
            b2 = b0;
            break;
        case Filter::HP:
            b0 = (1.0 + cosW0) * 0.5;
            b1 = -(1.0 + cosW0);
            b2 = b0;
            break;
        case Filter::BP:
            b0 = alpha;
            b1 = 0.0;
            b2 = -alpha;
            break;
        case Filter::BP_APO: {
            const double g = std::pow(10.0, gainDb * 0.05);
            b0 = alpha * g;
            b1 = 0.0;
            b2 = -alpha * g;
            break;
        }
        case Filter::PK: {
            const double A = std::pow(10.0, gainDb * 0.025);
            b0 = 1.0 + alpha * A;
            b1 = -2.0 * cosW0;
            b2 = 1.0 - alpha * A;
            a0 = 1.0 + alpha / A;
            a1 = -2.0 * cosW0;
            a2 = 1.0 - alpha / A;
            break;
        }
        case Filter::LS: {
            const double A = std::pow(10.0, gainDb * 0.025);
            const double twoSqrtAAlpha = 2.0 * std::sqrt(A) * alpha;
            const double Ap1 = A + 1.0;
            const double Am1 = A - 1.0;
            b0 = A * (Ap1 - Am1 * cosW0 + twoSqrtAAlpha);
            b1 = 2.0 * A * (Am1 - Ap1 * cosW0);
            b2 = A * (Ap1 - Am1 * cosW0 - twoSqrtAAlpha);
            a0 = Ap1 + Am1 * cosW0 + twoSqrtAAlpha;
            a1 = -2.0 * (Am1 + Ap1 * cosW0);
            a2 = Ap1 + Am1 * cosW0 - twoSqrtAAlpha;
            break;
        }
        case Filter::HS: {
            const double A = std::pow(10.0, gainDb * 0.025);
            const double twoSqrtAAlpha = 2.0 * std::sqrt(A) * alpha;
            const double Ap1 = A + 1.0;
            const double Am1 = A - 1.0;
            b0 = A * (Ap1 + Am1 * cosW0 + twoSqrtAAlpha);
            b1 = -2.0 * A * (Am1 + Ap1 * cosW0);
            b2 = A * (Ap1 + Am1 * cosW0 - twoSqrtAAlpha);
            a0 = Ap1 - Am1 * cosW0 + twoSqrtAAlpha;
            a1 = 2.0 * (Am1 - Ap1 * cosW0);
            a2 = Ap1 - Am1 * cosW0 - twoSqrtAAlpha;
            break;
        }
        case Filter::Notch:
            b0 = 1.0;
            b1 = -2.0 * cosW0;
            b2 = 1.0;
            break;
        default:
            return false;
    }

    if (!(a0 != 0.0 && std::isfinite(a0))) return false;
    const double invA0 = 1.0 / a0;
    out = {b0 * invA0, b1 * invA0, b2 * invA0, a1 * invA0, a2 * invA0};
    return std::isfinite(out.b0) && std::isfinite(out.b1) && std::isfinite(out.b2) &&
           std::isfinite(out.a1) && std::isfinite(out.a2) &&
           std::abs(out.a2) < 1.0 && std::abs(out.a1) < 1.0 + out.a2;
}

void Section::inherit(const Section& old) noexcept {
    if (type != old.type || hz > old.hz * 1.25 || old.hz > hz * 1.25 ||
        std::abs(gainDb - old.gainDb) > 3.0 || q > old.q * 1.5 || old.q > q * 1.5) {
        return;
    }
    for (int ch = 0; ch < 2; ++ch) {
        if (!(unsigned(route) & unsigned(old.route) & (1u << ch))) continue;
        History& h = state[ch];
        h = old.state[ch];
        if (hz == old.hz && gainDb == old.gainDb && q == old.q) continue;
        h.z2 = coeff.b2 * h.x1 - coeff.a2 * h.y1;
        h.z1 = coeff.b1 * h.x1 - coeff.a1 * h.y1 + coeff.b2 * h.x2 - coeff.a2 * h.y2;
    }
}
} // namespace soundlab
