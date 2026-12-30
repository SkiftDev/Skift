#include "test.h"
#include <chrono>

namespace verify {
void stability() {
    constexpr int rate = 192000, block = 512, count = 60 * rate / block;
    Parameters p;
    p.mode = Mode::Parametric;
    p.dspBorderGain = false;
    p.user.count = 1;
    p.user.bands[0] = {Filter::PK, 30, 1.0, 15.0, 10.0, Route::Stereo, true, false, 1};
    Engine test(rate, p), baseline(rate, p);
    double l[block], r[block], z1[block]{}, z2[block]{};
    double energy = 0, peak = 0;
    uint32_t seed = 1234567;
    int nonfinite = 0, subnormal = 0;
    for (int i = 0; i < count; ++i) {
        for (int j = 0; j < block; ++j) {
            seed ^= seed << 13; seed ^= seed >> 17; seed ^= seed << 5;
            l[j] = r[j] = i < count / 2 ? double(seed) / 4294967296.0 - 0.5 : 0.0;
        }
        render(test, l, r, block);
        if (i >= count / 2) render(baseline, z1, z2, block);
        for (int j = 0; j < block; ++j) {
            for (double v : {l[j], r[j]}) {
                if (!std::isfinite(v)) ++nonfinite;
                if (std::fpclassify(v) == FP_SUBNORMAL) ++subnormal;
                if (i * block + j >= 59 * rate) energy += v * v;
                peak = std::max(peak, std::abs(v));
            }
        }
    }
    const double rms = std::sqrt(energy / (2 * rate));
    CHECK(!test.nonFiniteBlocks() && !nonfinite && !subnormal && rms < std::pow(10.0, -130.0 / 20.0));
}
} // namespace verify
