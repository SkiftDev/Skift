#pragma once
#include "biquad.h"
#include <array>

namespace soundlab {
double graphicQForCount(int count) noexcept;

// Skift EQ equ5 3-stage 64-bit TDF-II render plan:
//   Pre-EQ Gain -> Stage 1 (Parallel LP Bass & HP Treble)
//               -> Stage 2 (Parallel BP Graphic EQ)
//               -> Stage 3 (Cascaded Parametric EQ + AutoEQ + Sweep)
struct Plan {
    Status info{};
    Effects effects{};
    double preGain = 1.0;
    double masterGain = 1.0;

    // Only the added low-pass tone signal can be reduced. The dry signal,
    // graphic EQ and treble do not pass through this envelope.
    static constexpr double minBassMix = 0.40;
    double bassAttack = 0.0, bassRelease = 0.0, bassMix = 1.0, bassTarget = 1.0;
    int bassHold = 0;
    double bassWeight(const Section& low) noexcept;

    // Stage 1: Parallel symmetric (b2 == b0; Bass LP, Treble HP)
    std::array<Section, 2> stage1{};
    int stage1Count = 0;

    // Stage 2: Parallel anti-symmetric (b1 == 0, b2 == -b0; 5..32 Graphic EQ BP)
    std::array<Section, 32> stage2{};
    int stage2Count = 0;

    // Stage 3: Cascaded series general biquads (User Parametric + AutoEQ + Sweep)
    std::array<Section, 2 * maxBands + 2> stage3{};
    int stage3Count = 0;

    bool build(const Parameters& p, int rate, uint64_t revision);
    bool tone(const Parameters& p);
    bool graphic(const Graphic& g, double bandMaxDb);
    bool appendStage1(Filter type, double hz, double q, double gainDb, uint64_t key);
    bool appendStage2(double hz, double q, double gainDb, uint64_t key);
    bool appendStage3(Filter type, double hz, double q, double gainDb, Route route, uint64_t key);

    void inherit(const Plan& from) noexcept;
    void reset() noexcept;
    void sanitize() noexcept;
    Stereo tick(Stereo in) noexcept;
    Complex response(double hz, int channel, double bassScale = 1.0) const;
    double peakDb(double bassScale = 1.0) const;
};
} // namespace soundlab
