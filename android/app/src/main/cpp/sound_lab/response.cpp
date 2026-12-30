#include "engine.h"
#include <algorithm>

namespace soundlab {
// Exact complex transfer function of Skift EQ equ5 3-stage architecture:
//   H(z) = preGain * (1 + sum(Stage 1) + sum(Stage 2)) * prod(Stage 3)
Complex Plan::response(double hz, int ch, double bassScale) const {
    const double w = 2.0 * pi * hz / double(info.sampleRate);
    const Complex z = std::polar(1.0, -w);

    Complex parallel{1.0, 0.0};
    for (int i = 0; i < stage1Count; ++i) {
        if (unsigned(stage1[i].route) & (1u << ch)) {
            const double scale = stage1[i].type == Filter::LP ? bassScale : 1.0;
            parallel += scale * stage1[i].coeff.at(z);
        }
    }
    for (int i = 0; i < stage2Count; ++i) {
        if (unsigned(stage2[i].route) & (1u << ch)) {
            parallel += stage2[i].coeff.at(z);
        }
    }

    Complex total = preGain * parallel;
    for (int i = 0; i < stage3Count; ++i) {
        if (unsigned(stage3[i].route) & (1u << ch)) {
            total *= stage3[i].coeff.at(z);
        }
    }
    return total;
}

double Plan::peakDb(double bassScale) const {
    double peak = 0.0;
    for (int ch = 0; ch < 2; ++ch) {
        const double hi = info.sampleRate * 0.5;
        auto level = [&](double hz) { return std::abs(response(hz, ch, bassScale)); };
        auto refine = [&](double a, double b) {
            for (int k = 0; k < 26; ++k) {
                const double x = (2.0 * a + b) / 3.0;
                const double y = (a + 2.0 * b) / 3.0;
                if (level(x) < level(y)) a = x; else b = y;
            }
            peak = std::max(peak, level((a + b) * 0.5));
        };
        double prevHz = 0.0, prev = level(0.0), before = prev, beforeHz = 0.0;
        peak = std::max(peak, prev);
        for (int i = 0; i <= 1024; ++i) {
            const double hz = std::pow(hi, i / 1024.0);
            const double y = level(hz);
            if (prev > before + 1e-11 && prev > y) refine(beforeHz, hz);
            peak = std::max(peak, y);
            before = prev; beforeHz = prevHz; prev = y; prevHz = hz;
        }
        for (int i = 0; i < stage1Count; ++i) peak = std::max(peak, level(stage1[i].hz));
        for (int i = 0; i < stage2Count; ++i) peak = std::max(peak, level(stage2[i].hz));
        for (int i = 0; i < stage3Count; ++i) peak = std::max(peak, level(stage3[i].hz));
    }
    return 20.0 * std::log10(std::max(peak, 1e-100));
}

Status Engine::status() const {
    const auto word = snapshot.load(std::memory_order_acquire);
    Status v = pool[word & 15]->info;
    v.latencyFrames = latency();
    const auto other = (word >> 4) & 15;
    if (other != none) {
        v.nextRevision = pool[other]->info.revision;
        v.nextRate = pool[other]->info.processingRate;
        v.fade = weights[word >> 8];
    }
    return v;
}

Complex Engine::response(double hz, int ch) const {
    if (!(hz >= 0.0 && hz <= rate * 0.5) || (ch != 0 && ch != 1)) return {};
    const auto word = snapshot.load(std::memory_order_acquire);
    auto v = pool[word & 15]->response(hz, ch);
    const auto other = (word >> 4) & 15;
    if (other != none) v += (pool[other]->response(hz, ch) - v) * weights[word >> 8];
    return v;
}

void Engine::curve(double* left, double* right, int points, Status* measured) const {
    if (!left || !right || points < 2) return;
    const auto word = snapshot.load(std::memory_order_acquire);
    const auto other = (word >> 4) & 15;
    const auto& a = *pool[word & 15];
    const auto& b = other == none ? a : *pool[other];
    if (measured) {
        *measured = a.info;
        measured->nextRate = other == none ? 0 : b.info.processingRate;
        measured->nextRevision = other == none ? 0 : b.info.revision;
        measured->fade = other == none ? 0.0 : weights[word >> 8];
    }
    for (int i = 0; i < points; ++i) {
        const double f = 20.0 * std::pow(1000.0, double(i) / (points - 1));
        if (f > rate * 0.5) {
            left[i] = right[i] = NAN;
            continue;
        }
        for (int ch = 0; ch < 2; ++ch) {
            auto v = a.response(f, ch);
            if (other != none) v += (b.response(f, ch) - v) * weights[word >> 8];
            (ch ? right : left)[i] = 20.0 * std::log10(std::max(std::abs(v), 1e-100));
        }
    }
}
} // namespace soundlab
