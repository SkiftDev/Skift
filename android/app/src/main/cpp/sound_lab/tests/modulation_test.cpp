#include "test.h"

namespace verify {
namespace {
double signal(int i) {
    return i < 0 ? 0.0 : 0.10 * std::sin(2 * pi * 440 * i / 48000) + 0.03 * std::sin(2 * pi * 790 * i / 48000);
}
} // namespace

void modulation() {
    Parameters sweep;
    sweep.mode = Mode::Parametric;
    sweep.dspBorderGain = false;
    sweep.user.count = 1;
    Engine broad(48000, sweep);
    double previous = 0, step = 0, peak = 0;
    double a[240], b[240];
    for (int j = 0; j < 400; ++j) {
        const double f = 30.0 * std::pow(600.0, 0.5 - 0.5 * std::cos(2 * pi * j / 400.0));
        sweep.user.bands[0] = {Filter::PK, f, std::sin(2 * pi * j / 185.0), 0.0, 8.0, Route::Stereo, true, false, 1};
        CHECK(broad.submit(sweep, j + 2) == Result::Accepted);
        for (int i = 0; i < 240; ++i) a[i] = b[i] = signal(j * 240 + i);
        render(broad, a, b, 240);
        for (double x : a) {
            CHECK(std::isfinite(x));
            peak = std::max(peak, std::abs(x));
            step = std::max(step, std::abs(x - previous));
            previous = x;
        }
    }
    CHECK(peak < 1.0 && step < 0.08);
}
} // namespace verify
