#include "render_plan.h"

namespace soundlab {
// Skift EQ Stage 1: Parallel symmetric Low-Pass (Bass) and High-Pass (Treble).
//   Bass:   default 90 Hz [20..250],   Q 0.8 [0.1..2.0], norm [0..1] -> 0..bassMaxDb
//   Treble: default 10kHz [5k..15k],   Q 0.6 [0.1..2.0], norm [0..1] -> 0..bandMaxDb
bool Plan::tone(const Parameters& p) {
    const Tone& t = p.tone;
    if (!(t.bassHz >= 20.0 && t.bassHz <= 250.0 &&
          t.trebleHz >= 5000.0 && t.trebleHz <= 15000.0 &&
          t.bassQ >= 0.1 && t.bassQ <= 2.0 &&
          t.trebleQ >= 0.1 && t.trebleQ <= 2.0 &&
          t.bassNorm >= 0.0 && t.bassNorm <= 1.0 &&
          t.trebleNorm >= 0.0 && t.trebleNorm <= 1.0 &&
          effects.thresholdDb >= -24.0 && effects.thresholdDb <= 0.0)) {
        return false;
    }
    if (!t.enabled) return true;

    const double bassDb = t.bassNorm * info.bassMaxDb;
    const double trebleDb = t.trebleNorm * info.bandMaxDb;

    if (bassDb > 0.0) {
        if (!appendStage1(Filter::LP, t.bassHz, t.bassQ, bassDb, uint64_t(4) << 32)) {
            return false;
        }
    }
    if (trebleDb > 0.0 && t.trebleHz < info.sampleRate * 0.5) {
        if (!appendStage1(Filter::HP, t.trebleHz, t.trebleQ, trebleDb, uint64_t(5) << 32)) {
            return false;
        }
    }
    return true;
}
} // namespace soundlab
