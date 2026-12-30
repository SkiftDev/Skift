#include "reference.h"
#include "fft.h"
#include "pcm.h"

namespace verify {
namespace {
constexpr int fs = 48000;

void toneParallel() {
    for (int rate : {44100, 48000, 96000}) {
        Parameters p;
        p.dspBorderGain = false;
        p.tone.enabled = true;
        p.tone.bassNorm = 12.0 / 22.5;   // +12 dB parallel LP bass
        p.tone.bassHz = 90.0;
        p.tone.bassQ = 0.8;
        p.tone.trebleNorm = 9.0 / 15.0;  // +9 dB parallel HP treble
        p.tone.trebleHz = 10000.0;
        p.tone.trebleQ = 0.6;
        Engine e(rate, p, 1, true);
        auto h = impulse(e, 65536);
        auto spectrum = fft(h);
        double worst = 0, curve = 0;
        for (int i = 1; i < 32768; ++i) {
            const double f = double(i) * rate / 65536;
            if (f < 20 || f > 20000) continue;
            const double ref = referenceDb(p, f, rate);
            worst = std::max(worst, std::abs(db(spectrum[i]) - ref));
            curve = std::max(curve, std::abs(db(spectrum[i]) - db(e.response(f))));
        }
        CHECK(worst < 1e-3 && curve < 1e-6);
    }
}

void monitorFullScale() {
    MeterHistory meter(fs);
    Limiter limiter(fs);
    Effects fx;
    fx.limiter = false;
    limiter.configure(fx, 1.0);
    double l[48]{}, r[48]{};
    r[47] = -1.1;
    limiter.processBlock(l, r, 48, &meter);
    CHECK(meter.read().overFullScale && !meter.read().overload);
    CHECK(meter.read().reductionDb == 0 && !meter.read(48).overFullScale);
    meter.reset();
    fx.limiter = true;
    fx.thresholdDb = -6.0;
    limiter.configure(fx, 1.0);
    r[47] = 0.8;
    limiter.processBlock(l, r, 48, &meter);
    CHECK(!meter.read().overFullScale && meter.read().overload);
    r[47] = 1.5;
    limiter.processBlock(l, r, 48, &meter);
    CHECK(meter.read().overFullScale && meter.read().overload);
    meter.reset();
    CHECK(!meter.read().overFullScale);
}

void limiterLinearSlew() {
    Parameters p;
    p.dspBorderGain = false;
    p.preampMb = 1200.0; // +12 dB -> amplitude ~4.0 (heavy kick transient)
    p.effects.limiter = true;
    p.effects.thresholdDb = 0.0; // T = 1.0
    Engine e(fs, p, 1, true);
    // Skift EQ equ5 Peak Limiter is zero-lookahead (0 frames latency)
    CHECK(e.latency() == 0);

    // Verify exact first-4-frame linear slew step: 1.0 - 1/64 @ 48 kHz
    double stepL[4] = {1.0, 1.0, 1.0, 1.0};
    double stepR[4] = {0.25, 0.25, 0.25, 0.25};
    render(e, stepL, stepR, 4);
    const double expectedGain = 1.0 - (1.0 / 64.0);
    const double preLin = std::pow(10.0, 12.0 / 20.0);
    CHECK(std::abs(stepL[0] - preLin * expectedGain) < 1e-9);
    CHECK(std::abs(stepR[0] - 0.25 * stepL[0]) < 1e-10);
    e.reset();

    std::vector<double> l(fs), r(fs);
    for (int i = 0; i < fs; ++i) {
        l[i] = std::sin(2.0 * pi * 60.0 * i / fs);
        r[i] = 0.25 * l[i];
    }
    render(e, l.data(), r.data(), fs);

    // Steady state held below 1.0 after 5.33 ms attack slew, with exact stereo link throughout
    double steadyPeak = 0.0, linkErr = 0.0;
    for (int i = 0; i < fs; ++i) {
        linkErr = std::max(linkErr, std::abs(0.25 * l[i] - r[i]));
        if (i >= fs / 4) steadyPeak = std::max(steadyPeak, std::abs(l[i]));
    }
    const auto m = e.meter();
    CHECK(steadyPeak <= 1.0001 && steadyPeak > 0.85);
    CHECK(linkErr < 1e-10);
    CHECK(m.overload && m.reductionDb > 10.0);

    // Silence -> linear release (~341 ms full scale at 48 kHz)
    std::fill(l.begin(), l.end(), 0.0);
    std::fill(r.begin(), r.end(), 0.0);
    render(e, l.data(), r.data(), fs);
    CHECK(e.meter().reductionDb < 0.05 && !e.meter().overload);
}

Parameters bassPreset() {
    Parameters p;
    p.tone.bassNorm = 12.0 / 15.0;
    p.tone.trebleNorm = 11.2 / 15.0;
    const double bands[] = {-2.9,4.3,7.8,4.2,-2.0,3.7,7.6,3.6,-1.3,3.3};
    for (int i = 0; i < 10; ++i) p.graphic.gains[i] = bands[i] / 15.0;
    p.effects.limiter = true;
    p.dvcEnabled = true;
    return p;
}

void bassPeakContinuity() {
    // A smooth bass swell must not acquire a step when protection starts
    // reducing gain. Render the same signal with different decoder buffers.
    for (int rate : {44100, 48000}) {
        auto p = bassPreset();
        p.tone.bassNorm = 9.7 / 15.0;
        for (double master : {-19.525, -6.0, 0.0}) {
            p.masterMb = 100.0 * master;
            std::vector<float> reference(rate);
            for (int block : {512, 127}) {
                Stream stream(rate, p);
                GainTrace trace;
                stream.trace = &trace;
                float in[1024], out[1024];
                double previous = 0, maxStep = 0;
                for (int i = 0; i < rate; i += block) {
                    const int count = std::min(block, rate - i);
                    for (int j = 0; j < count; ++j) {
                        const double time = double(i + j) / rate;
                        const double amp = 0.5 - 0.49 * std::cos(2 * pi * 8 * time);
                        in[2*j] = float(amp * std::sin(2 * pi * 55 * time));
                        in[2*j+1] = -0.25f * in[2*j];
                    }
                    setRendering(true);
                    stream.process(reinterpret_cast<const uint8_t*>(in), 5, 2,
                        reinterpret_cast<uint8_t*>(out), 5, count, Dither::Off);
                    setRendering(false);
                    for (int j = 0; j < count; ++j) {
                        CHECK(out[2*j+1] == -0.25f * out[2*j]);
                        if (block == 512) reference[i+j] = out[2*j];
                        else CHECK(out[2*j] == reference[i+j]);
                        maxStep = std::max(maxStep, std::abs(out[2*j] - previous));
                        previous = out[2*j];
                    }
                }
                std::printf("Bass+ rate=%d master=%.3f block=%d pre=%.4f pcm=%.4f maxStep=%.6f\n",
                    rate, master, block, trace.pre, trace.output, maxStep);
                CHECK(trace.over == 0);
                CHECK(trace.output > 0.5);
                CHECK(maxStep < 0.025);
            }
        }
    }
}

void bluetoothFallback() {
    auto p = bassPreset();
    p.tone.bassNorm = 9.7 / 15.0;
    p.masterMb = -1952.5;
    p.noDvcHeadroomMb = -600.0;
    Stream stream(fs, p);
    auto run = [&](int revision) {
        CHECK(stream.engine.submit(p, revision) == Result::Accepted);
        double left[480], right[480];
        GainTrace trace;
        for (int block = 0; block < 100; ++block) {
            for (int i = 0; i < 480; ++i)
                left[i] = right[i] = 0.99 * std::sin(2*pi*55*(block*480+i)/fs);
            stream.engine.process(left, right, 480, block >= 50 ? &trace : nullptr);
        }
        CHECK(trace.over == 0);
        std::printf("Bluetooth revision=%d preamp=%.2f preLimiter=%.4f overload=%d\n",
            revision, stream.engine.status().preampDb, trace.pre, stream.engine.meter().overload);
        return trace.pre;
    };
    const double paired = run(2);
    CHECK(paired < 1 && !stream.engine.meter().overload);
    p.dvcEnabled = p.softwareMasterVolume = false;
    CHECK(run(3) > 1 && stream.engine.meter().overload);
    p.protectDvcFallback = true;
    CHECK(run(4) < 1 && !stream.engine.meter().overload);
    p.preampMb = -1800;
    run(5);
    CHECK(std::abs(stream.engine.status().preampDb + 24) < 1e-8);
    p.preampMb = 0;
    p.protectDvcFallback = false;
    p.dvcEnabled = p.softwareMasterVolume = true;
    CHECK(std::abs(run(6) - paired) < 1e-7);
}

void peakDuringRelease() {
    for (bool enabled : {false, true}) {
        Parameters p;
        p.effects.limiter = enabled;
        Stream stream(fs, p);
        const int delay = stream.engine.latency();
        CHECK(delay == 144 + 47 + 96); // PCM guard + FIR centre + bass lookahead
        GainTrace trace;
        stream.trace = &trace;
        // The second transient falls in the recovery from the first.
        // Neither may clip, including when the user limiter is disabled.
        for (int i = 0; i < fs / 2; ++i) {
            const float peak = i == 512 ? 4.0f : i == 900 ? 3.2f : 0.25f;
            float in[] = {0.25f, -peak}, out[2];
            stream.process(reinterpret_cast<const uint8_t*>(in), 5, 2,
                reinterpret_cast<uint8_t*>(out), 5, 1, Dither::Off);
            if (i < delay) CHECK(out[0] == 0 && out[1] == 0);
            if (i == 512 + delay) CHECK(out[1] < -0.99f);
            if (i == 900 + delay) CHECK(out[1] < -0.75f);
            if (i == fs / 2 - 1) CHECK(out[0] == 0.25f && out[1] == -0.25f);
        }
        CHECK(trace.over == 0);
    }
}

void masterPath() {
    for (bool software : {false, true}) {
        auto p = bassPreset();
        p.softwareMasterVolume = software;
        Stream stream(fs, p);
        for (int mb : {-4800, -2150}) {
            p.masterMb = mb;
            const int revision = mb == -4800 ? 2 : 3;
            CHECK(stream.engine.submit(p, revision) == Result::Accepted);
            std::vector<float> in(fs * 2), out(fs * 2);
            auto run = [&](int n) {
                stream.process(reinterpret_cast<const uint8_t*>(in.data()), 5, 2,
                    reinterpret_cast<uint8_t*>(out.data()), 5, n, Dither::Off);
            };
            run(fs / 2); // settle crossfade and limiter
            for (int i = 0; i < fs; ++i) {
                double t = double(i % (fs / 4)) / fs;
                in[2*i] = in[2*i+1] = float(0.95 * std::sin(2*pi*55*t) * std::exp(-20*t));
            }
            GainTrace t;
            stream.trace = &t;
            run(fs);
            stream.trace = nullptr;
            std::printf("masterMb=%d software=%d rev=%llu master=%.6f eq=%.4f pre=%.4f post=%.4f pcmOver=%d\n",
                mb, software, (unsigned long long)t.revision, t.master, t.eq, t.pre, t.post, t.over);
            CHECK(t.revision == uint64_t(revision) && t.limiter);
            CHECK(std::abs(t.master - (software ? linear(mb / 100.0) : 1.0)) < 1e-9);
            CHECK(t.eq > 1 && std::abs(t.pre - t.eq * t.master) < 1e-8);
            CHECK(software ? t.pre < 1 : t.post > 1);
            CHECK(t.over == 0);
        }
    }
}

void localVolumeBass() {
    // Q45 AUX, 8/15. The mixer cuts 21 dB after the session effect.
    for (int rate : {44100, 48000}) {
        for (bool limiter : {false, true}) {
            auto p = bassPreset();
            p.masterMb = -2102.5;
            p.effects.outputDivisor = linear(3);
            p.effects.limiter = limiter;
            Stream stream(rate, p);
            CHECK(std::abs(stream.engine.status().preampDb) < 1e-5);
            float in[1024], out[1024];
            double peak = 0;
            for (int block = 0; block < 96; ++block) {
                for (int i = 0; i < 512; ++i) {
                    const double t = (block * 512 + i) / double(rate);
                    in[2*i] = in[2*i+1] = float(0.95 * std::sin(2*pi*55*t));
                }
                stream.process(reinterpret_cast<const uint8_t*>(in), 5, 2,
                    reinterpret_cast<uint8_t*>(out), 5, 512, Dither::Off);
                for (int i = 0; i < 512; ++i)
                    peak = std::max(peak, std::abs(out[2*i]) * linear(24-21));
            }
            std::printf("Q45 AUX rate=%d limiter=%d peak=%.5f\n", rate, limiter, peak);
            CHECK(peak > 0.4 && peak < 1.0 && !stream.engine.meter().overload);
        }
    }
}

void absoluteVolumeBass() {
    // W-KING X20 step 2/15: nominal -53 dB, actual mixer gain 0 dB.
    // Collect samples in memory. No test tones are played on the device.
    for (int rate : {44100, 48000}) {
        for (bool fixed : {false, true}) {
            auto p = bassPreset();
            p.masterMb = -1763.1578947368425;
            p.dvcMakeupDb = fixed ? 24 : 0;
            p.effects.outputDivisor = fixed ? linear(24) : 1;
            Stream stream(rate, p);
            float in[1024], out[1024];
            double peak = 0;
            int over = 0;
            for (int block = 0; block < 96; ++block) {
                for (int i = 0; i < 512; ++i) {
                    const double t = (block * 512 + i) / double(rate);
                    in[2*i] = in[2*i+1] = float(0.95 * std::sin(2*pi*55*t));
                }
                stream.process(reinterpret_cast<const uint8_t*>(in), 5, 2,
                    reinterpret_cast<uint8_t*>(out), 5, 512, Dither::Off);
                for (int i = 0; i < 512; ++i) {
                    const double afterDp = std::abs(out[2*i]) * linear(24);
                    peak = std::max(peak, afterDp);
                    if (afterDp > 1.000001) ++over;
                }
            }
            std::printf("X20 Bass+ rate=%d fixed=%d afterDp=%.5f over=%d/49152 preamp=%.2f\n",
                rate, fixed, peak, over, stream.engine.status().preampDb);
            CHECK(fixed ? (over == 0 && peak > 0.4) : over > 24000);
            if (fixed) {
                CHECK(peak < 0.99 && !stream.engine.meter().overload);
                // Switching off the optional limiter must preserve headroom.
                const auto preamp = stream.engine.status().preampDb;
                p.effects.limiter = false;
                CHECK(stream.engine.submit(p, 2) == Result::Accepted);
                for (int n = 0; n < 6; ++n) {
                    stream.process(reinterpret_cast<const uint8_t*>(in), 5, 2,
                        reinterpret_cast<uint8_t*>(out), 5, 512, Dither::Off);
                    for (float x : out) CHECK(std::abs(x) * linear(24) <= 1.000001);
                }
                CHECK(stream.engine.status().preampDb == preamp);
            }
        }
    }
}

void bluetoothBassDynamics() {
    // A steady 1 kHz signal in both channels, with bass added only to the
    // left. The right channel reveals any full-band gain reduction.
    for (int rate : {44100, 48000}) {
        for (double master : {-16.0, -19.0}) {
            std::vector<double> reference;
            for (bool limiter : {false, true}) {
                auto p = bassPreset();
                p.effects.limiter = limiter;
                p.effects.outputDivisor = linear(24);
                p.dvcMakeupDb = 24;
                p.masterMb = 100 * master; // X20 volume 3 and 6
                Stream stream(rate, p);
                const int block = rate / 100;
                double left[480], right[480];
                double baseline = 0, worst = 0, peak = 0, bassPower = 0;
                for (int b = 0; b < 120; ++b) {
                    for (int i = 0; i < block; ++i) {
                        const double t = (b*block+i)/double(rate);
                        const double envelope = std::clamp(100*std::min(t-.30, .70-t), 0.0, 1.0);
                        right[i] = 0.1*std::sin(2*pi*1000*t);
                        left[i] = right[i] + 0.7*envelope*std::sin(2*pi*55*t);
                    }
                    render(stream.engine, left, right, block);
                    double power = 0;
                    for (int i = 0; i < block; ++i) {
                        const double l = left[i]*linear(24), r = right[i]*linear(24);
                        peak = std::max({peak, std::abs(l), std::abs(r)});
                        power += r*r;
                        if (b >= 40 && b < 60) bassPower += (l-r)*(l-r);
                        if (!limiter) reference.push_back(l);
                        else CHECK(std::abs(reference[b*block+i]-l) < 1e-7);
                    }
                    if (b == 20) baseline = power;
                    if (b >= 30) worst = std::max(worst, std::abs(10*std::log10(power/baseline)));
                }
                const double mid = 10*std::log10(baseline/block);
                const double bass = 10*std::log10(bassPower/(20*block));
                std::printf("Bass dynamics rate=%d master=%.1f limiter=%d mid=%.3f bass=%.3f worst=%.4f peak=%.5f\n",
                    rate, master, limiter, mid, bass, worst, peak);
                CHECK(worst < 0.2 && peak < 1.0 && bass > -9.0);
                CHECK(mid > -32.0);
            }
        }
    }
}

void bluetoothHandoff() {
    // 8/15 with a unity mixer, first with DP and then with software only.
    // Include clipped input transients in both bands and exercise odd buffers.
    for (int rate : {44100, 48000}) {
        auto paired = bassPreset();
        paired.effects.outputDivisor = linear(24);
        paired.masterMb = -1952.5;
        paired.dvcMakeupDb = 24;
        auto software = paired;
        software.effects.outputDivisor = 1;
        software.protectDvcFallback = true;
        software.effects.limiter = false;
        Stream a(rate, paired), b(rate, software);
        CHECK(a.engine.latency() == b.engine.latency());
        float input[254], hw[254], sw[254];
        double peak = 0;
        for (int i = 0; i < rate; i += 127) {
            for (int j = 0; j < 127; ++j) {
                const double t = (i + j) / double(rate);
                const double low = .75 * std::sin(2*pi*55*t);
                const double high = .24 * std::sin(2*pi*6700*t);
                input[2*j] = float(low + high);
                input[2*j+1] = float(low - high);
            }
            a.process(reinterpret_cast<uint8_t*>(input), 5, 2,
                      reinterpret_cast<uint8_t*>(hw), 5, 127, Dither::Off);
            b.process(reinterpret_cast<uint8_t*>(input), 5, 2,
                      reinterpret_cast<uint8_t*>(sw), 5, 127, Dither::Off);
            for (int j = 0; j < 254; ++j) {
                CHECK(std::abs(hw[j] * linear(24) - sw[j]) < 1e-6);
                peak = std::max(peak, std::abs(double(sw[j])));
            }
            CHECK(!a.engine.meter().overload && !b.engine.meter().overFullScale);
        }
        CHECK(peak > .90 && peak < .976);
    }
}

void pairedGain() {
    constexpr double levels[] = {-96, -58.016666, -53, -48, -43.114285, -38.3, -33.5,
        -29.471428, -25.5, -21.5, -17.5, -14, -10.5, -7, -3.5, 0};
    for (int rate : {44100, 48000}) {
        Parameters p;
        p.dvcEnabled = true;
        p.effects.outputDivisor = linear(24);
        p.effects.limiter = true;
        Stream stream(rate, p);
        uint64_t revision = 1;
        for (double level : levels) {
            p.dvcMakeupDb = level <= -96 ? 0 : std::min(24.0, -level);
            p.masterMb = level <= -96 ? -9600 : 100 * std::max(-24.0, level);
            CHECK(stream.engine.submit(p, ++revision) == Result::Accepted);
            float in[2048], out[2048];
            std::fill_n(in, 2048, 0.25f);
            auto run = [&]() {
                stream.process(reinterpret_cast<const uint8_t*>(in), 5, 2,
                    reinterpret_cast<uint8_t*>(out), 5, 1024, Dither::Off);
            };
            run();
            const double expected = level <= -96 ? 0 : 0.25 * linear(level);
            CHECK(std::abs(out[2047] * linear(24 + level) - expected) < 1e-7);
            for (float sample : out) CHECK(std::abs(sample) <= 0.25 * linear(-24) + 1e-7);
        }
        p.bypass = true;
        CHECK(stream.engine.submit(p, ++revision) == Result::Accepted);
        stream.reset();
        float in[2] = {0.75f, -0.375f}, out[2];
        // Include the reported DSP latency and the 5 ms seek fade.
        for (int i = 0; i < stream.engine.latency() + rate / 200 + 1; ++i)
            stream.process(reinterpret_cast<const uint8_t*>(in), 5, 2,
                reinterpret_cast<uint8_t*>(out), 5, 1, Dither::Off);
        CHECK(std::abs(out[0] * linear(24) - 0.75) < 1e-6 && out[1] == -0.5 * out[0]);
    }
}

void pcmBypass() {
    Pcm pcm;
    uint8_t out[4]{};
    for (int f : {-2, 2, -3, 3, -4, 4, 5}) {
        for (double x : {-1.0, -0.5, 0.0, 0.125, 0.75}) {
            pcm.write(out, f, x, 0, Dither::Off);
            CHECK(Pcm::read(out, f) == x);
        }
        // Out-of-range samples must clamp strictly to [-1.0, +1.0] (including Float32)
        pcm.write(out, f, 2.5, 0, Dither::Off);
        CHECK(Pcm::read(out, f) <= 1.0 && Pcm::read(out, f) >= 0.9999);
        pcm.write(out, f, -2.5, 0, Dither::Off);
        CHECK(Pcm::read(out, f) >= -1.0 && Pcm::read(out, f) <= -0.9999);
        Parameters bypass;
        bypass.bypass = true;
        bypass.tone.bassNorm = 1.0;
        bypass.effects.limiter = true;
        Stream stream(fs, bypass);
        const int lat = stream.engine.latency();
        const int bytes = Pcm::bytes(f);
        std::vector<uint8_t> src(4096 * 2 * bytes), dst(src.size());
        for (int i = 0; i < 8192; ++i) {
            pcm.write(src.data() + i * bytes, f, std::sin(i * 0.073), i % 2, Dither::Off);
        }
        setRendering(true);
        stream.process(src.data(), f, 2, dst.data(), f, 4096, Dither::Off);
        setRendering(false);
        // Match the Android sink: skip startup padding, then drain exactly
        // the reported latency at end of stream, even on bypass.
        dst.resize(src.size() + lat * 2 * bytes);
        stream.process(nullptr, f, 2, dst.data() + src.size(), f, lat, Dither::Off);
        CHECK(std::equal(src.begin(), src.end(), dst.begin() + lat * 2 * bytes));
    }
}
} // namespace

void playback() {
    monitorFullScale();
    toneParallel();
    limiterLinearSlew();
    bassPeakContinuity();
    bluetoothFallback();
    peakDuringRelease();
    masterPath();
    localVolumeBass();
    absoluteVolumeBass();
    bluetoothBassDynamics();
    bluetoothHandoff();
    pairedGain();
    pcmBypass();
}
} // namespace verify
