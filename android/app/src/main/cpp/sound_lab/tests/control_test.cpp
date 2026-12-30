#include "test.h"
#include <limits>
#include <thread>

namespace verify {
void controls() {
    Parameters p;
    p.mode = Mode::Parametric;
    p.dspBorderGain = false;
    p.user.count = 1;
    p.user.bands[0] = {Filter::PK, 24000, 6.0 / 15.0, 6.0, 1.0, Route::Stereo, true, false, 1};
    Engine e(48000, p);
    CHECK(e.status().unavailableUser == 1);
    p.user.bands[0].hz = 4000;
    CHECK(e.submit(p, 1) == Result::Stale);
    p.user.bands[0].q = std::numeric_limits<double>::quiet_NaN();
    CHECK(e.submit(p, 2) == Result::Invalid);
    p.user.bands[0].q = 2.0;
    for (int i = 2; i <= 8; ++i) CHECK(e.submit(p, i) == Result::Accepted);
    CHECK(e.submit(p, 9) == Result::Busy);
    double l[512]{}, r[512]{};
    l[0] = 1.0;
    render(e, l, r, 240);
    CHECK(e.status().nextRevision == 8 && std::abs(e.status().fade - 0.5) < 1e-10);
    CHECK(e.submit(p, 9) == Result::Accepted);
    e.reset();
    CHECK(e.status().revision == 9);
    std::fill_n(l, 512, 0.0);
    render(e, l, r, 512);
    for (double v : l) CHECK(v == 0.0);

    std::atomic<bool> done{false};
    std::thread consumer([&] {
        double a[128]{}, b[128]{};
        while (!done.load(std::memory_order_acquire)) render(e, a, b, 128);
    });
    for (int i = 10; i <= 1010; ++i) {
        p.user.bands[0].gainNorm = double((i % 31) - 15) / 15.0;
        Result result;
        do {
            result = e.submit(p, i);
            if (result == Result::Busy) std::this_thread::yield();
        } while (result == Result::Busy);
        CHECK(result == Result::Accepted);
        CHECK(std::isfinite(db(e.response(4000))));
    }
    done.store(true, std::memory_order_release);
    consumer.join();
    for (int i = 0; i < 3; ++i) render(e, l, r, 512);
    CHECK(e.status().revision == 1010);

    Engine finite(96000, {});
    double bad = std::numeric_limits<double>::infinity(), good = 1.5;
    setRendering(true);
    finite.process(&bad, &good, 1);
    setRendering(false);
    CHECK(finite.nonFiniteBlocks() == 1 && bad == 0.0 && good == 1.5);
    std::puts("control: saturation, stale revision, reset and concurrent SPSC wrap passed");
}
} // namespace verify
