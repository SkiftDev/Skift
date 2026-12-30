#pragma once
#include "limiter.h"
#include <vector>

namespace soundlab {
// Optional render-side measurements. All peaks are linear, before PCM conversion.
struct GainTrace {
    uint64_t revision = 0;
    int frames = 0, over = 0;
    double input = 0, eq = 0, pre = 0, post = 0, output = 0;
    double preGain = 1, master = 1;
    bool limiter = false;
};

class EffectsRack {
    struct Bus {
        std::vector<Stereo> ring;
        int pos = 0;
        explicit Bus(int length) : ring(length) {}
        void reset() noexcept;
        Stereo tap(double frames) const noexcept;
        void push(Stereo s) noexcept;
    } early, echo, mod;

    struct Line {
        std::vector<double> values;
        int pos = 0;
        double low = 0, length = 0, goal = 0, feedback = 0, feedbackGoal = 0;
        void reset() noexcept;
        double read(double damp, double slew) noexcept;
    };

    Line lines[8];
    int fs;
    double slew, side1 = 0, side2 = 0, highpass = 0, bassTarget = 0;
    double phase = 0, gatePhase = 0, panPhase = 0, orbitPhase = 0;
    double masterGain = 1.0, masterGoal = 1.0;
    double streamGain = 1.0, streamGoal = 1.0;
    double gainL = 1, gainR = 1, mid = 1, mono = 0, swap = 0;
    double goalL = 1, goalR = 1, goalMid = 1, monoTarget = 0, swapTarget = 0;
    double damp = 0, dampTarget = 0, echoLp = 0, cfLp = 0, compEnv = 0, attack = 0, release = 0;
    uint32_t random = 31;
    Stereo echoState{}, cfState{};
    Effects target{}, v{};

    Stereo spatial(Stereo) noexcept;
    Stereo creative(Stereo) noexcept;
    Stereo reverb(Stereo) noexcept;
    Stereo compress(Stereo) noexcept;
    void move(double& x, double goal) const noexcept { x += (goal - x) * slew; }
public:
    Limiter limiter;
    BassHeadroom headroom;
    PcmGuard guard;
    MeterHistory meter;
    explicit EffectsRack(int rate);
    void configure(const Effects& e, double masterLinear, bool immediate) noexcept;
    void reset() noexcept;
    // Full Skift EQ Pass 2 order (verified against native DSP engine 0x00310580 / 0x00312640):
    //   Plugin chain (Creative/Reverb/Comp) -> Master Volume -> StereoX / Mono / Balance
    //   -> Stereo-linked limiter with lookahead protection on PCM streams
    void processBlock(double* left, double* right, int frames, GainTrace* trace = nullptr, bool protectPcm = false) noexcept;
};
} // namespace soundlab
