#include "limiter.h"
#include <algorithm>
#include <cmath>

namespace soundlab {
BassHeadroom::BassHeadroom(int rate)
    : filter((rate + 500) / 1000), delay((rate * 2 + 500) / 1000),
      decay(std::exp(-1.0 / (0.035 * rate))) {}

void BassHeadroom::reset() noexcept {
    std::fill(filter.begin(), filter.end(), Tap{});
    std::fill(delay.begin(), delay.end(), Frame{});
    tap = index = 0;
    first = second = {};
    bass = full = {};
}

double BassHeadroom::Envelope::advance(double needed, double previous,
                                       int length, double decay) noexcept {
    // Hold each request until its sample exits. The average across that
    // window is then at least the requested reduction, with a smooth attack.
    const double applied = std::clamp(sum / length, 0.0, 1.0);
    // Over the 2 ms lookahead the 35 ms release cannot decay below
    // 94% of the current reduction. Renew the hold for close peaks too.
    constexpr double minimumRetained = 0.94;
    if (needed > 0.0 && needed >= minimumRetained * reduction) {
        reduction = std::max(reduction, needed);
        hold = length;
    } else if (hold > 0) {
        --hold;
    } else {
        reduction *= decay;
        if (reduction < 1e-14) reduction = 0;
    }
    sum += reduction - previous;
    return applied;
}

Stereo BassHeadroom::process(Stereo input, bool active, double& divisor) noexcept {
    // Two one-millisecond box filters form a symmetric triangular kernel.
    // The centre sample is delayed by exactly window-1 frames.
    auto& old = filter[tap];
    const double width = double(filter.size());
    first.left += input.left - old.sample.audio.left;
    first.right += input.right - old.sample.audio.right;
    const Stereo average{first.left / width, first.right / width};
    second.left += average.left - old.average.left;
    second.right += average.right - old.average.right;
    old = {{input, divisor, active}, average};
    if (++tap == int(filter.size())) tap = 0;
    const Sample center = filter[tap].sample;
    const Stereo low{second.left / width, second.right / width};
    const Stereo x = center.audio;
    constexpr double ceiling = 0.975;
    const auto required = [](double sample, double band) {
        const double excess = std::abs(sample) - ceiling;
        if (excess <= 0 || sample * band <= 0) return 0.0;
        return std::min(1.0, excess / std::abs(band));
    };
    double cut = 0, residual = 0;
    if (center.active) {
        cut = std::max(required(x.left, low.left), required(x.right, low.right));
        // A previous peak can still be holding a larger bass reduction.
        // Bound both endpoints of that interval for each channel. Only
        // transients the low band cannot absorb need broadband reduction.
        const double bound = std::max({std::abs(x.left - cut * low.left),
                                       std::abs(x.right - cut * low.right),
                                       std::abs(x.left - low.left), std::abs(x.right - low.right)});
        if (bound > ceiling) residual = 1.0 - ceiling / bound;
    }
    auto& slot = delay[index];
    const double r = bass.advance(cut, slot.bass, int(delay.size()), decay);
    const double g = 1.0 - full.advance(residual, slot.full, int(delay.size()), decay);
    Stereo out = slot.sample.audio;
    if (slot.sample.active) {
        out.left = (out.left - r * slot.low.left) * g;
        out.right = (out.right - r * slot.low.right) * g;
    }
    divisor = slot.sample.divisor;
    slot = {center, low, bass.reduction, full.reduction};
    if (++index == int(delay.size())) index = 0;
    return out;
}

PcmGuard::PcmGuard(int rate)
    : delay(std::max(1, (rate * 3 + 500) / 1000)), release(10.0 / rate) {}

void PcmGuard::reset() noexcept {
    std::fill(delay.begin(), delay.end(), Frame{});
    index = hold = 0;
    reduction = sum = 0.0;
}

Stereo PcmGuard::process(Stereo input, double limiterGain, double divisor) noexcept {
    const double peak = std::max(std::abs(input.left), std::abs(input.right));
    const double required = peak > 1.0 ? 1.0 - 0.9999 / peak : 0.0;
    // Also hold for a quieter peak if the release could reach it while
    // it is still in the delay line.
    if (required > 0.0 && required > reduction - release * latency()) {
        reduction = std::max(required, reduction);
        hold = latency();
    } else if (hold > 0) {
        --hold;
    } else {
        reduction = std::max(0.0, reduction - release);
    }

    // Each peak's reduction is held for the whole averaging window. When
    // that sample leaves the delay, every term protects it, even if a
    // decoder buffer ended in the middle of the attack.
    auto& slot = delay[index];
    const Stereo output = slot.audio;
    const double gain = std::clamp(1.0 - sum / latency(), 0.0, 1.0);
    // Smooth one gain envelope. Multiplying two separate reductions would
    // duck the signal twice as the regular limiter catches up.
    const double next = std::max(reduction, 1.0 - limiterGain);
    sum += next - slot.reduction;
    slot = {{input.left / divisor, input.right / divisor}, next};
    if (++index == latency()) index = 0;
    return {output.left * gain, output.right * gain};
}

Limiter::Limiter(int rate) {
    const int safeRate = std::max(8000, rate);
    const double scale = 48000.0 / double(safeRate);
    release1 = (1.0 / 16384.0) * scale;
    attack1  = (1.0 / 256.0)   * scale;
    release4 = (1.0 / 4096.0)  * scale;
    attack4  = (1.0 / 64.0)    * scale;
}

void Limiter::configure(const Effects& p, double masterLinear) noexcept {
    enabled = p.limiter;
    const double baseCeiling = linear(std::clamp(p.thresholdDb, -24.0, 0.0));
    if (p.scaledLimiterThreshold) {
        threshold = baseCeiling / std::max(masterLinear, 0.001);
    } else {
        threshold = baseCeiling;
    }
    if (!enabled) {
        target = 1.0;
        gain = 1.0;
        applied = 1.0;
        overload = false;
    }
}

void Limiter::reset() noexcept {
    target = 1.0;
    gain = 1.0;
    applied = 1.0;
    overload = false;
}

inline void Limiter::stepGain(double peak, double dAtk, double dRel) noexcept {
    overload = peak > threshold;
    if (overload) {
        const double req = threshold / peak;
        if (req < target) target = req;
    } else if (target < 1.0) {
        target = std::min(target + dRel, 1.0);
    }

    if (target < gain) {
        gain = std::max(gain - dAtk, target);
    } else if (gain < target) {
        gain = std::min(gain + dRel, target);
    }
    applied = gain;
}

double Limiter::frameGain(double peak, MeterHistory* meter) noexcept {
    if (enabled) stepGain(peak, attack1, release1);
    if (meter) meter->record(gain, overload, peak * gain > 1.0);
    return gain;
}

void Limiter::processBlock(double* left, double* right, int frames,
                           MeterHistory* meter) noexcept {
    if (!left || !right || frames <= 0) return;

    if (!enabled) {
        applied = 1.0;
        overload = false;
        if (meter) {
            for (int i = 0; i < frames; ++i) {
                meter->record(1.0, false, std::max(std::abs(left[i]), std::abs(right[i])) > 1.0);
            }
        }
        return;
    }

    int i = 0;
    // Main 4-frame stereo-linked in-place block loop (Skift EQ 0x00310ee0 / 0x00313120):
    // uniform gain across all 4 stereo frames, 1/64 attack and 1/4096 release @ 48 kHz.
    for (; i + 4 <= frames; i += 4) {
        double peak = 0.0;
        for (int k = 0; k < 4; ++k) {
            peak = std::max(peak, std::max(std::abs(left[i + k]), std::abs(right[i + k])));
        }
        stepGain(peak, attack4, release4);
        if (gain != 1.0) {
            for (int k = 0; k < 4; ++k) {
                left[i + k] *= gain;
                right[i + k] *= gain;
            }
        }
        if (meter) {
            for (int k = 0; k < 4; ++k) meter->record(gain, overload, peak * gain > 1.0);
        }
    }

    // Tail 1-frame in-place loop (Skift EQ 0x00310cb0 / 0x00310db8):
    // 1/256 attack and 1/16384 release @ 48 kHz.
    for (; i < frames; ++i) {
        const double peak = std::max(std::abs(left[i]), std::abs(right[i]));
        frameGain(peak, meter);
        if (gain != 1.0) {
            left[i] *= gain;
            right[i] *= gain;
        }
    }
}

void MeterHistory::reset() noexcept {
    for (auto& v : data) v.store(0, std::memory_order_relaxed);
    published.store(0, std::memory_order_release);
    count = index = 0;
    minGain = 1.0;
    clipped = false;
    overFullScale = false;
}

void MeterHistory::record(double gain, bool overload, bool overshoot) noexcept {
    minGain = std::min(gain, minGain);
    clipped |= overload;
    overFullScale |= overshoot;
    if (++count == bin) {
        const double db = minGain < 1.0 ? -20.0 * std::log10(std::max(1e-12, minGain)) : 0.0;
        data[index % capacity].store(
            uint32_t(db * 10000.0 + 0.5) | (clipped ? 0x80000000u : 0u) |
                (overFullScale ? 0x40000000u : 0u),
            std::memory_order_relaxed);
        published.store(++index, std::memory_order_release);
        count = 0;
        minGain = 1.0;
        clipped = false;
        overFullScale = false;
    }
}

Meter MeterHistory::read(unsigned frames) const noexcept {
    const unsigned end = published.load(std::memory_order_acquire);
    const unsigned lag = std::min(capacity - 151, frames / bin);
    uint32_t gr = 0, flags = 0;
    for (unsigned i = 0; i < 150; ++i) {
        const uint32_t v = data[(end - lag - i - 1) % capacity].load(std::memory_order_relaxed);
        gr = std::max(gr, v & 0x3fffffffu);
        flags |= v;
    }
    return {gr / 10000.0, (flags >> 31) != 0, (flags & 0x40000000u) != 0};
}
} // namespace soundlab
