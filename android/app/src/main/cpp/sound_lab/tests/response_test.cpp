#include "reference.h"
#include "fft.h"

namespace verify {
namespace {
void sweepParametric(int rate) {
    Parameters p;
    p.mode = Mode::Parametric;
    p.dspBorderGain = false;
    p.user.count = 5;
    p.user.bands[0] = {Filter::LS, 30, 6.0 / 15.0, 6.0, 0.7071, Route::Stereo, true, false, 1};
    p.user.bands[1] = {Filter::PK, 125, -4.0 / 15.0, -4.0, 1.0, Route::Stereo, true, false, 2};
    p.user.bands[2] = {Filter::PK, 1000, 3.0 / 15.0, 3.0, 1.4, Route::Stereo, true, false, 3};
    p.user.bands[3] = {Filter::PK, 12000, 6.0 / 15.0, 6.0, 1.0, Route::Stereo, true, false, 4};
    p.user.bands[4] = {Filter::HS, 18000, -5.0 / 15.0, -5.0, 0.7071, Route::Stereo, true, false, 5};
    Engine e(rate, p);
    CHECK(e.status().processingRate == rate);
    CHECK(e.latency() == 0);
    constexpr int n = 65536;
    auto h = impulse(e, n);
    auto bins = fft(h);
    double maxRef = 0, maxCurve = 0;
    for (int i = 1; i <= n / 2; ++i) {
        const double f = double(i) * rate / n;
        if (f >= 20 && f <= 20000) {
            maxRef = std::max(maxRef, std::abs(db(bins[i]) - referenceDb(p, f, rate)));
            maxCurve = std::max(maxCurve, std::abs(db(bins[i]) - db(e.response(f))));
        }
    }
    CHECK(maxRef < 1e-4 && maxCurve < 1e-6);
}

void graphicParallel() {
    // Verify Stage 2 parallel BP graphic EQ: exact Q interpolation + parallel dry summing
    CHECK(std::abs(graphicQForCount(5) - 1.084095) < 1e-9);
    CHECK(std::abs(graphicQForCount(32) - 3.33) < 1e-9);

    Parameters p;
    p.mode = Mode::Graphic;
    p.dspBorderGain = false;
    p.graphic.count = 10;
    p.graphic.gains.fill(0.0);
    p.graphic.gains[5] = 6.0 / 15.0; // +6 dB at 10-band slot 5
    Engine e(48000, p);
    auto h = impulse(e, 32768);
    const double hz5 = std::round(std::pow(10.0, std::log10(31.0) + (std::log10(16000.0) - std::log10(31.0)) * (5.0 / 9.0)));
    const double measured = db(direct(h, hz5, 48000));
    CHECK(std::abs(measured - 6.0) < 0.05);
    CHECK(std::abs(measured - db(e.response(hz5))) < 1e-6);

    // Skift EQ qi.java 31-band preset starts at round(15.87401) = 16 Hz, ends at 20000 Hz
    Parameters p31;
    p31.mode = Mode::Graphic;
    p31.dspBorderGain = false;
    p31.graphic.count = 31;
    p31.graphic.gains.fill(0.0);
    p31.graphic.gains[0] = 6.0 / 15.0;
    Engine e31(48000, p31);
    CHECK(std::abs(db(e31.response(16.0)) - 6.0) < 0.05);
}

void borderGainTaper() {
    Parameters p;
    p.dspBorderGain = true;
    p.dvcEnabled = false;
    p.preampMb = 0.0;
    p.noDvcHeadroomMb = 0.0;
    p.masterMb = 0.0; // vol_mb = 0 -> bassMax = 15.0, bandMax = 12.5
    CHECK(std::abs(p.bassMaxDb() - 15.0) < 1e-9);
    CHECK(std::abs(p.bandMaxDb() - 12.5) < 1e-9);

    p.masterMb = -300.0; // vol_mb = -300 -> bandMax = 15.0, bassMax = 15 + 2.25 = 17.25
    CHECK(std::abs(p.bandMaxDb() - 15.0) < 1e-9);
    CHECK(std::abs(p.bassMaxDb() - 17.25) < 1e-9);

    p.masterMb = -800.0; // vol_mb = -800 -> bassMax = 22.5
    CHECK(std::abs(p.bassMaxDb() - 22.5) < 1e-9);

    p.masterMb = 0.0;
    p.noDvcHeadroomMb = -600.0; // vol_mb = -600 when DVC off -> bassMax = 19.5
    CHECK(std::abs(p.volMb() - (-600.0)) < 1e-9);
    CHECK(std::abs(p.bassMaxDb() - 19.5) < 1e-9);
    p.dvcEnabled = true; // forces noDvcHeadroomMb = 0 -> vol_mb = 0 -> bassMax = 15.0
    CHECK(std::abs(p.volMb() - 0.0) < 1e-9);
    CHECK(std::abs(p.bassMaxDb() - 15.0) < 1e-9);

    // High positive preamp/master must clamp at 0 dB instead of inverting band gains
    p.preampMb = 2400.0;
    CHECK(p.bassMaxDb() == 0.0 && p.bandMaxDb() == 0.0);
}
} // namespace

void responses() {
    for (int rate : {44100, 48000, 96000}) sweepParametric(rate);
    graphicParallel();
    borderGainTaper();

    // Verify BP_APO (type 6) gain scaling
    Parameters apo;
    apo.mode = Mode::Parametric;
    apo.dspBorderGain = false;
    apo.user.count = 1;
    apo.user.bands[0] = {Filter::BP_APO, 1000, 6.0 / 15.0, 6.0, 2.0, Route::Stereo, true, false, 1};
    Engine e(48000, apo);
    CHECK(std::abs(db(e.response(1000)) - 6.0) < 1e-6);

    // Verify per-channel L/R isolation
    Parameters lr;
    lr.mode = Mode::Parametric;
    lr.dspBorderGain = false;
    lr.preampMb = -600.0;
    lr.user.count = 1;
    lr.user.bands[0] = {Filter::PK, 1000, 6.0 / 15.0, 6.0, 1.5, Route::Right, true, false, 1};
    Engine eLr(48000, lr);
    CHECK(std::abs(db(eLr.response(1000, 0)) + 6.0) < 1e-6);
    CHECK(std::abs(db(eLr.response(1000, 1)) - 0.0) < 1e-6);
}
} // namespace verify
