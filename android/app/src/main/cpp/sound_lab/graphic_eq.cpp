#include "render_plan.h"
#include <algorithm>
#include <cmath>

namespace soundlab {
namespace {
// Exact Skift EQ Lׅ/qi;.А preset frequency endpoints (log10-spaced across N bands):
void presetRange(int count, double& firstHz, double& lastHz) noexcept {
    if (count < 10) {
        firstHz = 60.0;
        lastHz = 14000.0;
    } else if (count < 12) {
        firstHz = 31.0;
        lastHz = 16000.0;
    } else if (count < 15) {
        firstHz = 29.5;
        lastHz = 16000.0;
    } else if (count < 24) {
        firstHz = 25.0;
        lastHz = 16000.0;
    } else if (count < 31) {
        firstHz = 25.0;
        lastHz = 20000.0;
    } else {
        firstHz = 15.87401;
        lastHz = 20000.0;
    }
}
} // namespace

// Exact Skift EQ Graphic EQ Q interpolation (Lׅ/qi;.А):
//   t = clamp((N - 5) / 27.0, 0.0, 1.0)
//   Q = 1.084095 + (3.33 - 1.084095) * t
double graphicQForCount(int count) noexcept {
    const double t = std::clamp((double(count) - 5.0) / 27.0, 0.0, 1.0);
    return 1.084095 + (3.33 - 1.084095) * t;
}

// Skift EQ Stage 2: Parallel anti-symmetric Band-Pass Graphic EQ (5..32 log-spaced bands).
bool Plan::graphic(const Graphic& g, double bandMaxDb) {
    if (g.count < 5 || g.count > 32) return false;

    double startHz = g.firstHz;
    double endHz = g.lastHz;
    if (!g.custom) {
        presetRange(g.count, startHz, endHz);
    } else if (!(startHz >= 15.0 && startHz < endHz && endHz <= 24000.0)) {
        return false;
    }

    const double logStart = std::log10(startHz);
    const double logEnd = std::log10(endHz);
    const double q = graphicQForCount(g.count);
    constexpr uint64_t baseKey = uint64_t(3) << 32;

    for (int i = 0; i < g.count; ++i) {
        const double norm = g.gains[i];
        if (!std::isfinite(norm) || std::abs(norm) > 1.0) return false;
        const double frac = g.count > 1 ? double(i) / double(g.count - 1) : 0.0;
        const double hz = std::round(std::pow(10.0, logStart + (logEnd - logStart) * frac));
        if (hz >= info.sampleRate * 0.5) {
            info.unavailableUser |= uint64_t(1) << i;
            continue;
        }
        const double gainDb = norm * bandMaxDb;
        if (gainDb == 0.0) continue;
        if (!appendStage2(hz, q, gainDb, baseKey + uint64_t(i))) return false;
    }
    return true;
}
} // namespace soundlab
