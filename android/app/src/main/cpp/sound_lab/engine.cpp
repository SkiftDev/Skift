#include "engine.h"
#include <algorithm>
#include <stdexcept>
#if defined(__SSE2__) || defined(_M_X64)
#include <xmmintrin.h>
#endif

namespace soundlab {
namespace {
struct FlushDenormals {
#if defined(__aarch64__)
    uint64_t saved;
    FlushDenormals() noexcept {
        asm volatile("mrs %0, fpcr" : "=r"(saved));
        asm volatile("msr fpcr, %0" :: "r"(saved | (uint64_t(1) << 24)) : "memory");
    }
    ~FlushDenormals() { asm volatile("msr fpcr, %0" :: "r"(saved) : "memory"); }
#elif defined(__SSE2__) || defined(_M_X64)
    unsigned saved = _mm_getcsr();
    FlushDenormals() noexcept { _mm_setcsr(saved | 0x8040); }
    ~FlushDenormals() { _mm_setcsr(saved); }
#else
    FlushDenormals() noexcept {}
#endif
};

bool validBand(const Band& b, bool isAutoEq) {
    const double maxQ = isAutoEq ? 30.0 : 12.0;
    const bool gainOk = b.useRawGainDb
        ? (std::isfinite(b.gainDb) && std::abs(b.gainDb) <= 36.0)
        : (std::isfinite(b.gainNorm) && std::abs(b.gainNorm) <= 1.0);
    return b.type >= Filter::LP && b.type <= Filter::Notch &&
           b.hz >= 20.0 && b.hz <= 24000.0 &&
           b.q >= 0.1 && b.q <= maxQ && gainOk &&
           unsigned(b.route) >= 1 && unsigned(b.route) <= 3;
}
} // namespace

bool Plan::appendStage1(Filter type, double hz, double q, double gainDb, uint64_t key) {
    if (stage1Count >= int(stage1.size())) return false;
    Coeff base;
    if (!design(type, info.sampleRate, hz, q, 0.0, base)) return false;
    auto& s = stage1[stage1Count++];
    s.type = type;
    s.hz = hz;
    s.q = q;
    s.gainDb = gainDb;
    s.route = Route::Stereo;
    s.key = key;
    s.coeff = scaleParallel(base, gainDb);
    return true;
}

bool Plan::appendStage2(double hz, double q, double gainDb, uint64_t key) {
    if (stage2Count >= int(stage2.size())) return false;
    Coeff base;
    if (!design(Filter::BP, info.sampleRate, hz, q, 0.0, base)) return false;
    auto& s = stage2[stage2Count++];
    s.type = Filter::BP;
    s.hz = hz;
    s.q = q;
    s.gainDb = gainDb;
    s.route = Route::Stereo;
    s.key = key;
    s.coeff = scaleParallel(base, gainDb);
    return true;
}

bool Plan::appendStage3(Filter type, double hz, double q, double gainDb, Route route, uint64_t key) {
    if ((type == Filter::PK || type == Filter::LS || type == Filter::HS) && gainDb == 0.0) {
        return true;
    }
    if (stage3Count >= int(stage3.size())) return false;
    auto& s = stage3[stage3Count++];
    s.type = type;
    s.hz = hz;
    s.q = q;
    s.gainDb = gainDb;
    s.route = route;
    s.key = key;
    return design(type, info.sampleRate, hz, q, gainDb, s.coeff);
}

bool Plan::build(const Parameters& p, int rate, uint64_t revision) {
    if (rate < 8000 || rate > 384000 ||
        !(std::isfinite(p.preampMb) && std::abs(p.preampMb) <= 2400.0 &&
          std::isfinite(p.noDvcHeadroomMb) && p.noDvcHeadroomMb >= -2400.0 && p.noDvcHeadroomMb <= 0.0 &&
          std::isfinite(p.masterMb) && p.masterMb >= -20000.0 && p.masterMb <= 1000.0 &&
          std::isfinite(p.dvcMakeupDb) && p.dvcMakeupDb >= 0.0 && p.dvcMakeupDb <= 24.0 &&
          std::isfinite(p.replayGainMb) && std::abs(p.replayGainMb) <= 4800.0 &&
          std::isfinite(p.autoEqMb) && std::abs(p.autoEqMb) <= 2400.0 &&
          std::isfinite(p.trackVolumeLinear) && p.trackVolumeLinear >= 0.0 && p.trackVolumeLinear <= 4.0) ||
        (p.mode != Mode::Parametric && p.mode != Mode::Graphic)) {
        return false;
    }

    info = {};
    info.sampleRate = rate;
    info.processingRate = rate;
    info.revision = revision;
    info.latencyFrames = 0;
    info.volMb = p.volMb();
    info.bassMaxDb = p.bassMaxDb();
    info.bandMaxDb = p.bandMaxDb();
    stage1Count = stage2Count = stage3Count = 0;
    preGain = 1.0;
    masterGain = 1.0;
    bassAttack = bassRelease = 0.0;
    bassMix = bassTarget = 1.0;
    bassHold = 0;

    // Bypass still passes through the same AudioTrack session.
    effects.outputDivisor = p.effects.outputDivisor;
    if (p.bypass) return true;

    effects = p.effects;
    masterGain = p.masterLinear();

    // Stage 1: Parallel symmetric LP (Bass) & HP (Treble)
    if (!tone(p)) return false;

    // Stage 2: Parallel anti-symmetric BP Graphic EQ (5..32 bands)
    if (p.eqEnabled && p.mode == Mode::Graphic) {
        if (!graphic(p.graphic, info.bandMaxDb)) return false;
    }

    // Stage 3: Cascaded series Parametric EQ (user) + AutoEQ (correction) + Sweep
    for (int source = 0; source < 2; ++source) {
        const bool isAutoEq = (source == 0);
        const Bank& bank = isAutoEq ? p.correction : p.user;
        if (!isAutoEq && (!p.eqEnabled || p.mode != Mode::Parametric)) continue;
        if (bank.count < 0 || bank.count > maxBands) return false;
        for (int i = 0; i < bank.count; ++i) {
            const Band& b = bank.bands[i];
            if (!validBand(b, isAutoEq)) return false;
            if (b.id) {
                for (int j = 0; j < i; ++j) {
                    if (b.id == bank.bands[j].id) return false;
                }
            }
            if (!b.enabled) continue;
            if (b.hz >= rate * 0.5) {
                (isAutoEq ? info.unavailableCorrection : info.unavailableUser) |= uint64_t(1) << i;
                continue;
            }
            const double effectiveGainDb = b.useRawGainDb ? b.gainDb : (b.gainNorm * info.bandMaxDb);
            const uint64_t key = (uint64_t(source + 1) << 32) |
                (b.id ? uint64_t(b.id) : ((uint64_t(1) << 40) | uint64_t(unsigned(i))));
            if (!appendStage3(b.type, b.hz, b.q, effectiveGainDb, b.route, key)) return false;
        }
    }

    if (p.sweep.enabled && p.sweep.hz >= 20.0 && p.sweep.hz < rate * 0.5) {
        if (!appendStage3(p.sweep.type, p.sweep.hz, std::clamp(p.sweep.q, 0.1, 18.0),
                          0.0, Route::Stereo, uint64_t(6) << 32)) {
            return false;
        }
    }

    // Pre-EQ Gain = 10^((preamp_mb + no_dvc_headroom_mb + track_rg_mb + auto_eq_mb) / 2000) * track_volume_linear
    double effectivePreampMb = p.preampMb;
    const bool pairedEq = p.dvcEnabled && (p.effects.outputDivisor > 1.0 || p.protectDvcFallback) &&
                          (stage1Count || stage2Count || stage3Count);
    if (p.autoPreamp || p.protectDvcFallback || pairedEq) {
        double curve = peakDb();
        const bool protectPair = pairedEq && curve > 1e-6;
        // A fully cancelled DP gain and a software-only handoff both
        // feed a potentially unity mixer. Leave local analog headroom alone.
        const bool unity = p.protectDvcFallback ||
            (pairedEq && (p.dvcMakeupDb > 0 || p.effects.outputDivisor >= linear(24.0)));
        effects.bassHeadroom = unity && curve > 1e-6 && !p.autoPreamp;
        // Budget the strongest remaining band when the bass boost yields.
        // Only reclaim gain if bass was the limiting band. Auto Preamp still
        // requests static headroom for the entire unmodified response.
        if (!unity && protectPair && !p.autoPreamp && stage1Count && stage1[0].type == Filter::LP) {
            const double reduced = peakDb(minBassMix);
            if (curve - reduced > 0.5) {
                curve = std::max(0.0, reduced);
                bassAttack = 1.0 - std::exp(-1.0 / (0.0007 * rate));
                bassRelease = 1.0 - std::exp(-1.0 / (0.120 * rate));
            }
        }
        const double peak = curve + (p.autoEqMb + p.replayGainMb + p.effectiveNoDvcHeadroomMb()) / 100.0;
        const double ceilingDb = p.autoPreamp ? 0.0 : p.preampMb / 100.0;
        // A local-volume route already cuts the signal before the limiter.
        // Count that cut once. Absolute-volume routes include the matching
        // makeup here and therefore retain their full peak protection.
        const double correction = (protectPair || unity) && p.softwareMasterVolume
            ? p.masterMb / 100.0 + p.dvcMakeupDb : 0.0;
        const double extraDb = (p.protectDvcFallback || protectPair) ? 1.5 : 0.0;
        // Keep a static working margin and let the lookahead stage absorb
        // peaks instead of attenuating the entire mix by the loudest band.
        // Very large boosts still pay for the part beyond the dynamic range.
        const double working = effects.bassHeadroom
            ? std::min(curve + extraDb, std::max(6.0, curve - 11.0)) : curve + extraDb;
        const double budget = p.autoPreamp ? std::max(peak, peak + correction + extraDb)
                                           : peak - curve + working + correction;
        const double effectiveDb = (p.autoPreamp || p.protectDvcFallback || protectPair)
            ? std::clamp(-budget, -24.0, ceilingDb) : ceilingDb;
        effectivePreampMb = effectiveDb * 100.0;
        info.headroomDeficitDb = std::max(0.0, peak + correction + effectiveDb);
    }
    info.preampDb = p.preGainDb(effectivePreampMb);
    preGain = linear(info.preampDb) * p.trackVolumeLinear;
    return true;
}

void Plan::inherit(const Plan& from) noexcept {
    if (info.sampleRate != from.info.sampleRate) return;
    if (bassAttack && from.bassAttack) {
        bassMix = from.bassMix;
        bassTarget = from.bassTarget;
        bassHold = from.bassHold;
    }
    auto inheritArray = [&](auto& dst, int dstCount, const auto& src, int srcCount, double scale) {
        for (int i = 0; i < dstCount; ++i) {
            for (int j = 0; j < srcCount; ++j) {
                if (dst[i].key == src[j].key) {
                    dst[i].inherit(src[j]);
                    if (scale != 1.0) {
                        for (auto& h : dst[i].state) {
                            h.x1 *= scale; h.x2 *= scale; h.y1 *= scale; h.y2 *= scale;
                            h.z1 *= scale; h.z2 *= scale;
                        }
                    }
                    break;
                }
            }
        }
    };
    const double scale = from.preGain > 1e-12 ? (preGain / from.preGain) : 1.0;
    inheritArray(stage1, stage1Count, from.stage1, from.stage1Count, scale);
    inheritArray(stage2, stage2Count, from.stage2, from.stage2Count, scale);
    inheritArray(stage3, stage3Count, from.stage3, from.stage3Count, scale);
}

void Plan::reset() noexcept {
    bassMix = bassTarget = 1.0;
    bassHold = 0;
    for (int i = 0; i < stage1Count; ++i) for (auto& h : stage1[i].state) h = {};
    for (int i = 0; i < stage2Count; ++i) for (auto& h : stage2[i].state) h = {};
    for (int i = 0; i < stage3Count; ++i) for (auto& h : stage3[i].state) h = {};
}

void Plan::sanitize() noexcept {
    for (int i = 0; i < stage1Count; ++i) for (auto& h : stage1[i].state) h.sanitize();
    for (int i = 0; i < stage2Count; ++i) for (auto& h : stage2[i].state) h.sanitize();
    for (int i = 0; i < stage3Count; ++i) for (auto& h : stage3[i].state) h.sanitize();
}

double Plan::bassWeight(const Section& low) noexcept {
    // Estimate the rising edge from the last two low-pass samples so the
    // smooth attack begins before a kick can trip the full-band guard.
    const auto predicted = [this](const History& h) {
        return std::max(std::abs(h.y1), std::abs(h.y1 + (h.y1 - h.y2) * (0.0015 * info.sampleRate)));
    };
    const double peak = masterGain * std::max(predicted(low.state[0]), predicted(low.state[1]));
    // Leave space for the dry signal and the other parallel EQ bands.
    const double target = peak > 0.60 ? std::max(minBassMix, 0.60 / peak) : 1.0;
    if (target <= bassTarget) {
        bassTarget = target;
        bassHold = info.sampleRate / 32; // Span a half-cycle down to 16 Hz.
    } else if (bassHold > 0) {
        --bassHold;
    } else {
        bassTarget += (target - bassTarget) * bassRelease;
    }
    bassMix += (bassTarget - bassMix) * bassAttack;
    return bassMix;
}

Stereo Plan::tick(Stereo in) noexcept {
    // 1. Pre-EQ Gain
    const Stereo x{in.left * preGain, in.right * preGain};

    // 2. Stage 1 (Parallel symmetric LP Bass & HP Treble) + Stage 2 (Parallel anti-symmetric BP Graphic EQ)
    Stereo acc = x;
    for (int i = 0; i < stage1Count; ++i) {
        const Stereo y = stage1[i].tickParallelSym(x);
        const double mix = bassAttack && stage1[i].type == Filter::LP ? bassWeight(stage1[i]) : 1.0;
        acc.left += mix * y.left;
        acc.right += mix * y.right;
    }
    for (int i = 0; i < stage2Count; ++i) {
        const Stereo y = stage2[i].tickParallelBp(x);
        acc.left += y.left;
        acc.right += y.right;
    }

    // 3. Stage 3 (Cascaded Parametric EQ + AutoEQ + Sweep)
    Stereo y = acc;
    for (int i = 0; i < stage3Count; ++i) {
        y = stage3[i].tickCascade(y);
    }
    return y;
}

Engine::Engine(int sampleRate, const Parameters& initial, uint64_t revision, bool playback)
    : latest(revision), rate(sampleRate), fadeLength(std::max(1, int(std::round(rate * 0.010)))) {
    pool[0] = std::make_unique<Plan>();
    if (!pool[0]->build(initial, rate, revision)) {
        throw std::invalid_argument("Sound Lab format or parameters");
    }
    if (playback) {
        rack = std::make_unique<EffectsRack>(rate);
        rack->configure(pool[0]->effects, pool[0]->masterGain, true);
    }
    for (unsigned i = 1; i < capacity; ++i) freeSlots[freeCount++] = i;
    weights.resize(fadeLength + 1);
    for (int i = 0; i <= fadeLength; ++i) weights[i] = 0.5 - 0.5 * std::cos(pi * i / fadeLength);
    publish();
}

Result Engine::submit(const Parameters& p, uint64_t rev) {
    if (rev <= latest) return Result::Stale;
    unsigned index;
    while (retired.pop(index)) freeSlots[freeCount++] = index;
    if (!freeCount) return Result::Busy;
    auto next = std::make_unique<Plan>();
    if (!next->build(p, rate, rev)) return Result::Invalid;
    index = freeSlots[--freeCount];
    pool[index] = std::move(next);
    latest = rev;
    ready.push(index);
    return Result::Accepted;
}

void Engine::receive() noexcept {
    unsigned index;
    for (unsigned i = 0; i < capacity && ready.pop(index); ++i) {
        if (pending != none) retired.push(pending);
        pending = index;
    }
}

void Engine::publish() noexcept {
    const auto word = current | (incoming << 4) | (unsigned(position) << 8);
    const bool changed = snapshot.load(std::memory_order_relaxed) != word;
    snapshot.store(word, std::memory_order_release);
    if (changed) curveGeneration.fetch_add(1, std::memory_order_release);
}

void Engine::process(double* left, double* right, int frames, GainTrace* trace) noexcept {
    if (!left || !right || frames <= 0) return;
    [[maybe_unused]] FlushDenormals fp;
    bool invalid = false;
    receive();

    // Pass 1: Pre-EQ Gain -> Stage 1 (Parallel LP/HP) -> Stage 2 (Parallel BP) -> Stage 3 (Cascaded Parametric)
    for (int i = 0; i < frames; ++i) {
        if (incoming == none && pending != none) {
            incoming = pending;
            if (rack) rack->configure(pool[incoming]->effects, pool[incoming]->masterGain, false);
            pending = none;
            pool[incoming]->inherit(*pool[current]);
            position = 0;
        }
        invalid |= !std::isfinite(left[i]) || !std::isfinite(right[i]);
        const Stereo x{clean(left[i]), clean(right[i])};
        if (trace) trace->input = std::max({trace->input, std::abs(x.left), std::abs(x.right)});
        Stereo y = pool[current]->tick(x);
        if (incoming != none) {
            const Stereo b = pool[incoming]->tick(x);
            const double w = weights[++position];
            y.left += (b.left - y.left) * w;
            y.right += (b.right - y.right) * w;
            if (position == fadeLength) {
                const unsigned old = current;
                current = incoming;
                incoming = none;
                position = 0;
                publish();
                retired.push(old);
            }
        }
        left[i] = y.left;
        right[i] = y.right;
        if (trace) trace->eq = std::max({trace->eq, std::abs(y.left), std::abs(y.right)});
    }

    // Pass 2: Creative/Reverb/Comp -> Master -> StereoX/Mono/Balance -> Peak Limiter
    if (rack) {
        rack->processBlock(left, right, frames, trace, protectPcm);
        if (fadeIn > 0) {
            const int n = std::max(1, rate / 200);
            for (int i = 0; i < frames && fadeIn > 0; ++i) {
                const double level = std::clamp(1.0 - double(--fadeIn) / n, 0.0, 1.0);
                left[i] *= level;
                right[i] *= level;
            }
        }
    }

    for (int i = 0; i < frames; ++i) {
        invalid |= !std::isfinite(left[i]) || !std::isfinite(right[i]);
        left[i] = clean(left[i]);
        right[i] = clean(right[i]);
    }
    if (trace) {
        const auto& plan = *pool[incoming == none ? current : incoming];
        trace->revision = plan.info.revision;
        trace->preGain = plan.preGain;
        trace->frames += frames;
        for (int i = 0; i < frames; ++i) {
            const double peak = std::max(std::abs(left[i]), std::abs(right[i]));
            trace->output = std::max(trace->output, peak);
            trace->over += peak > 1.0;
        }
    }
    if (invalid) invalidBlocks.fetch_add(1, std::memory_order_relaxed);
    pool[current]->sanitize();
    if (incoming != none) pool[incoming]->sanitize();
    publish();
}

void Engine::reset() noexcept {
    receive();
    const unsigned a = current, b = incoming;
    current = pending != none ? pending : (incoming != none ? incoming : current);
    pending = incoming = none;
    position = 0;
    pool[current]->reset();
    if (rack) {
        rack->configure(pool[current]->effects, pool[current]->masterGain, true);
        rack->reset();
        fadeIn = latency() + rate / 200;
    }
    publish();
    if (a != current) retired.push(a);
    if (b != none && b != current) retired.push(b);
}
} // namespace soundlab
