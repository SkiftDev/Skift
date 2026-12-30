#pragma once
#include "biquad.h"
#include <array>
#include <atomic>
#include <vector>

namespace soundlab {
// Split the signal with a linear-phase low pass. The complementary band
// stays at unity on bass hits. A fixed delay keeps route and EQ changes
// sample aligned, even when this stage is transparent.
class BassHeadroom {
    struct Sample {
        Stereo audio{};
        double divisor = 1.0;
        bool active = false;
    };
    struct Tap {
        Sample sample{};
        Stereo average{};
    };
    struct Frame {
        Sample sample{};
        Stereo low{};
        double bass = 0, full = 0;
    };
    struct Envelope {
        double reduction = 0, sum = 0;
        int hold = 0;
        double advance(double needed, double previous, int length, double decay) noexcept;
    };
    std::vector<Tap> filter;
    std::vector<Frame> delay;
    Stereo first{}, second{};
    int tap = 0, index = 0;
    Envelope bass{}, full{};
    const double decay;
public:
    explicit BassHeadroom(int rate);
    int latency() const noexcept { return int(filter.size() + delay.size()) - 1; }
    void reset() noexcept;
    Stereo process(Stereo input, bool active, double& divisor) noexcept;
};

// Stereo-linked safety stage for PCM playback. Delay the audio by the
// attack time so a peak can be caught without a discontinuous gain change.
class PcmGuard {
    struct Frame {
        Stereo audio{};
        double reduction = 0.0;
    };
    std::vector<Frame> delay;
    int index = 0, hold = 0;
    double reduction = 0.0, sum = 0.0;
    const double release;
public:
    explicit PcmGuard(int rate);
    int latency() const noexcept { return int(delay.size()); }
    void reset() noexcept;
    Stereo process(Stereo input, double limiterGain, double divisor) noexcept;
};

struct Meter {
    double reductionDb = 0.0;
    bool overload = false;
    bool overFullScale = false;
};

// Skift EQ equ5 zero-lookahead 4-frame stereo-linked linear-slew Peak Limiter
// (verified against native DSP engine 0x00310c98–0x0031128c / 0x00312ec0–0x003133bc):
//   - Latency: 0 frames (in-place, no look-ahead delay line, no soft-clip waveshaper)
//   - Per-sample @ 48 kHz: attack = 1/256 (5.333 ms), release = 1/16384 (341.333 ms)
//   - Per 4-frame block @ 48 kHz: attack = 1/64, release = 1/4096
//   - Scaled by 48000.0 / sampleRate
//   - Threshold T = 10^(thresholdDb/20), or T / max(masterLinear, 0.001) in scaled mode
class Limiter {
    double attack1 = 0.0, release1 = 0.0;
    double attack4 = 0.0, release4 = 0.0;
    double threshold = 1.0;
    double target = 1.0;
    double gain = 1.0;
    bool enabled = false;

    void stepGain(double peak, double dAtk, double dRel) noexcept;
public:
    explicit Limiter(int rate);
    void configure(const Effects& p, double masterLinear) noexcept;
    void reset() noexcept;
    double frameGain(double peak, class MeterHistory* meter) noexcept;
    void processBlock(double* left, double* right, int frames,
                      class MeterHistory* meter = nullptr) noexcept;
    int latency() const noexcept { return 0; }
    double applied = 1.0;
    bool overload = false;
};

// 1 ms bins cover up to four seconds of queued AudioTrack data. Values
// are atomically packed after the double-precision DSP calculation.
class MeterHistory {
    static constexpr unsigned capacity = 4096;
    std::array<std::atomic<uint32_t>, capacity> data;
    std::atomic<uint32_t> published{0};
    unsigned index = 0, count = 0, bin;
    double minGain = 1.0;
    bool clipped = false;
    bool overFullScale = false;
public:
    explicit MeterHistory(int rate) : bin((rate + 500) / 1000) { reset(); }
    void reset() noexcept;
    void record(double gain, bool overload, bool overshoot = false) noexcept;
    Meter read(unsigned queuedFrames = 0) const noexcept;
};
} // namespace soundlab
