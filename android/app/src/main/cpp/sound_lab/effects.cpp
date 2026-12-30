#include "effects.h"
#include <algorithm>

namespace soundlab {
namespace {
Stereo blend(Stereo a, Stereo b, double t) noexcept {
    return {a.left + (b.left - a.left) * t, a.right + (b.right - a.right) * t};
}
double lp(double hz, int fs) { return 1.0 - std::exp(-2.0 * pi * hz / fs); }
void advance(double& phase, double freq, int fs) noexcept {
    phase += freq / fs;
    if (phase >= 1.0) phase -= 1.0;
}
} // namespace

void EffectsRack::Bus::reset() noexcept {
    std::fill(ring.begin(), ring.end(), Stereo{});
    pos = 0;
}
Stereo EffectsRack::Bus::tap(double frames) const noexcept {
    const double n = std::clamp(frames, 1.0, double(ring.size() - 2));
    int i = pos - int(n);
    if (i < 0) i += int(ring.size());
    return blend(ring[i], ring[i == 0 ? int(ring.size()) - 1 : i - 1], n - int(n));
}
void EffectsRack::Bus::push(Stereo x) noexcept {
    ring[pos] = x;
    if (++pos == int(ring.size())) pos = 0;
}
void EffectsRack::Line::reset() noexcept {
    std::fill(values.begin(), values.end(), 0.0);
    pos = 0;
    low = 0;
}
double EffectsRack::Line::read(double damp, double slew) noexcept {
    length += std::clamp(goal - length, -0.04, 0.04);
    feedback += (feedbackGoal - feedback) * slew;
    int i = pos - int(length);
    if (i < 0) i += int(values.size());
    const double y = values[i] + (values[i == 0 ? int(values.size()) - 1 : i - 1] - values[i]) * (length - int(length));
    low = clean(low + damp * (y - low));
    return low;
}

EffectsRack::EffectsRack(int rate)
    : early(rate / 3 + 4),
      echo(rate + 4),
      mod(rate / 20 + 4),
      fs(rate),
      slew(1.0 - std::exp(-1.0 / (rate * 0.01))),
      limiter(rate),
      headroom(rate),
      guard(rate),
      meter(rate) {
    for (auto& line : lines) line.values.resize(rate / 7 + 4);
}

void EffectsRack::configure(const Effects& e, double masterLinear, bool immediate) noexcept {
    target = e;
    masterGoal = std::max(0.0, masterLinear);
    streamGoal = e.outputDivisor;
    limiter.configure(e, masterGoal);
    // Skift EQ L/R Balance (native DSP engine 0x00313b58–0x00314050):
    // -48 dB exponential taper exp2(-7.972627639770508 * |bal|) with hard mute at |bal| == 1.0
    constexpr double kBalanceLog2Slope = 7.972627639770508; // 48 / (20 * log10(2))
    if (e.constantPower) {
        goalL = std::cos((e.balance + 1.0) * pi / 4.0);
        goalR = std::sin((e.balance + 1.0) * pi / 4.0);
    } else if (e.balance > 0.0) {
        goalL = e.balance >= 1.0 ? 0.0 : std::exp2(-kBalanceLog2Slope * e.balance);
        goalR = 1.0;
    } else if (e.balance < 0.0) {
        goalL = 1.0;
        goalR = e.balance <= -1.0 ? 0.0 : std::exp2(kBalanceLog2Slope * e.balance);
    } else {
        goalL = 1.0;
        goalR = 1.0;
    }
    goalMid = linear(e.centerDb);
    monoTarget = e.mono ? 1.0 : 0.0;
    swapTarget = e.swap ? 1.0 : 0.0;
    bassTarget = e.monoBassHz > 0.0 ? lp(e.monoBassHz, fs) : 0.0;
    dampTarget = lp(e.dampingHz, fs);
    echoLp = lp(e.echoHz, fs);
    cfLp = lp(e.crossfeedHz, fs);
    attack = 1.0 - std::exp(-1000.0 / (fs * e.attackMs));
    release = 1.0 - std::exp(-1000.0 / (fs * e.releaseMs));
    constexpr double lengths[] = {0.02113, 0.02657, 0.03071, 0.03443, 0.03799, 0.04121, 0.04583, 0.05027};
    const double room = (e.room == Room::Studio ? 0.73 : e.room == Room::Hall ? 1.13 : 1.51) * e.roomSize;
    for (int i = 0; i < 8; ++i) {
        auto& line = lines[i];
        line.goal = std::clamp(fs * lengths[i] * room, 2.0, double(line.values.size() - 2));
        line.feedbackGoal = std::exp(-6.907755278982137 * line.goal / (fs * e.decaySec));
        if (immediate) {
            line.length = line.goal;
            line.feedback = line.feedbackGoal;
        }
    }
    if (immediate) {
        v = e;
        masterGain = masterGoal;
        streamGain = streamGoal;
        headroom.reset();
        guard.reset();
        damp = dampTarget;
        gainL = goalL;
        gainR = goalR;
        mid = goalMid;
        highpass = bassTarget;
        mono = monoTarget;
        swap = swapTarget;
    }
}

void EffectsRack::reset() noexcept {
    limiter.reset();
    meter.reset();
    early.reset();
    echo.reset();
    mod.reset();
    for (auto& line : lines) line.reset();
    echoState = cfState = {};
    side1 = side2 = compEnv = phase = gatePhase = panPhase = orbitPhase = 0.0;
    random = 31;
    configure(target, masterGoal, true);
}

// Skift EQ Pass 2 spatial order: StereoX (M/S width) -> Mono -> Balance
Stereo EffectsRack::spatial(Stereo x) noexcept {
    move(v.width, target.width);
    move(highpass, bassTarget);
    move(mid, goalMid);
    move(gainL, goalL);
    move(gainR, goalR);
    move(mono, monoTarget);
    move(swap, swapTarget);

    // 1. StereoX (M/S expansion)
    double m = (x.left + x.right) * 0.5 * mid;
    double s = (x.left - x.right) * 0.5;
    if (highpass > 1e-8) {
        side1 = clean(side1 + highpass * (s - side1));
        s -= side1;
        side2 = clean(side2 + highpass * (s - side2));
        s -= side2;
    } else {
        side1 = side2 = 0.0;
    }
    s *= v.width * (1.0 - 2.0 * swap);
    Stereo out{m + s, m - s};

    // 2. Mono downmix
    if (mono > 1e-8 || monoTarget > 0.0) {
        const double sum = target.monoSource == 1 ? out.left
            : target.monoSource == 2 ? out.right
            : target.monoSource == 3 ? (out.left - out.right) * 0.5
            : (out.left + out.right) * 0.5;
        out = blend(out, {sum, sum}, mono);
    }

    // 3. L/R Balance
    return {out.left * gainL, out.right * gainR};
}

Stereo EffectsRack::reverb(Stereo x) noexcept {
    move(v.wet, target.wet);
    move(v.reverbWidth, target.reverbWidth);
    move(v.preDelayMs, target.preDelayMs);
    move(damp, dampTarget);
    if (v.wet < 1e-10 && target.wet == 0.0) {
        v.wet = 0.0;
        return x;
    }
    early.push(x);
    const double offset = 1.0 + v.preDelayMs * 0.001 * fs;
    const auto dry = early.tap(offset);
    const auto a = early.tap(offset + lines[0].length * 0.33);
    const auto b = early.tap(offset + lines[2].length * 0.47);
    const auto c = early.tap(offset + lines[5].length * 0.69);
    double vals[8], sum = 0.0, l = 0.0, r = 0.0;
    for (int i = 0; i < 8; ++i) {
        vals[i] = lines[i].read(damp, slew);
        sum += vals[i];
        l += (i & 2) ? -vals[i] : vals[i];
        r += (i & 4) ? -vals[i] : vals[i];
    }
    for (int i = 0; i < 8; ++i) {
        auto& line = lines[i];
        const double injection = ((i & 1) ? dry.right : dry.left) * ((i & 4) ? -0.35 : 0.35);
        line.values[line.pos] = clean((v.wet > 0.0 ? injection : 0.0) + (vals[i] - sum * 0.25) * line.feedback);
        if (++line.pos == int(line.values.size())) line.pos = 0;
    }
    l = 0.29 * l + 0.42 * a.left + 0.22 * b.right - 0.14 * c.left;
    r = 0.29 * r + 0.42 * a.right + 0.22 * b.left + 0.14 * c.right;
    const double m = (l + r) * 0.5, s = (l - r) * v.reverbWidth * 0.5;
    return blend(x, {m + s, m - s}, v.wet);
}

Stereo EffectsRack::creative(Stereo x) noexcept {
    move(v.wobble, target.wobble);
    move(v.crackle, target.crackle);
    move(v.chorus, target.chorus);
    move(v.crush, target.crush);
    move(v.drive, target.drive);
    move(v.gate, target.gate);
    move(v.pan, target.pan);
    move(v.orbit, target.orbit);
    move(v.crossfeed, target.crossfeed);
    move(v.echo, target.echo);
    move(v.echoMs, target.echoMs);
    move(v.feedback, target.feedback);

    const bool anyCreative =
        v.wobble > 1e-8 || v.crackle > 1e-8 || v.chorus > 1e-8 || v.crush > 1e-8 ||
        v.drive > 1e-8 || v.gate > 1e-8 || v.pan > 1e-8 || v.orbit > 1e-8 ||
        v.crossfeed > 1e-8 || v.echo > 1e-8 || target.echo > 1e-8;
    if (!anyCreative) return x;

    mod.push(x);
    advance(phase, target.chorusHz, fs);
    advance(gatePhase, target.gateHz, fs);
    advance(panPhase, target.panHz, fs);
    advance(orbitPhase, target.orbit, fs);
    if (v.wobble > 1e-8 || v.chorus > 1e-8) {
        const double wave = std::sin(2.0 * pi * phase);
        x = blend(x, mod.tap(fs * (0.006 + wave * 0.0018)), v.wobble);
        x = blend(x, {mod.tap(fs * (0.015 + wave * 0.003)).left,
                      mod.tap(fs * (0.018 - wave * 0.003)).right}, 0.5 * v.chorus);
    }
    if (v.crackle > 1e-8) {
        random ^= random << 13;
        random ^= random >> 17;
        random ^= random << 5;
        const double crack = (double(random) / 4294967296.0 - 0.5) * v.crackle * ((random & 2047) == 0 ? 0.35 : 0.003);
        x.left += crack;
        x.right += crack;
    }
    if (v.drive > 1e-8 || v.crush > 1e-8) {
        auto shape = [&](double s) {
            if (v.drive > 1e-8) s += v.drive * (std::tanh(s * (1.0 + 9.0 * v.drive)) - s);
            if (v.crush > 1e-8) {
                const double k = std::exp2(15.0 - 12.0 * v.crush);
                s += v.crush * (std::round(s * k) / k - s);
            }
            return s;
        };
        x = {shape(x.left), shape(x.right)};
    }
    if (v.gate > 1e-8) {
        const double wave = std::cos(2.0 * pi * gatePhase);
        const double amp = target.gateShape == 0 ? std::clamp(0.5 + 8.0 * wave, 0.0, 1.0)
            : target.gateShape == 1 ? 0.5 + 0.5 * wave : std::abs(2.0 * gatePhase - 1.0);
        x = blend(x, {x.left * amp, x.right * amp}, v.gate);
    }
    if (v.pan > 1e-8 || v.orbit > 1e-8) {
        double pan = v.pan * std::sin(2.0 * pi * panPhase);
        if (v.orbit > 1e-8) {
            const double side = std::sin(2.0 * pi * orbitPhase);
            const double wet = std::min(1.0, v.orbit * 40.0);
            pan += wet * 0.78 * side;
            auto delayed = mod.tap(1.0 + fs * 0.0006 * std::abs(side));
            x = blend(x, side > 0.0 ? Stereo{delayed.left, x.right} : Stereo{x.left, delayed.right}, 0.6 * wet);
        }
        x.left *= std::sqrt(std::clamp(1.0 - pan, 0.0, 2.0));
        x.right *= std::sqrt(std::clamp(1.0 + pan, 0.0, 2.0));
    }
    if (v.crossfeed > 1e-8) {
        auto delayed = mod.tap(1.0 + fs * target.crossfeedDelay);
        cfState = blend(cfState, delayed, cfLp);
        x = blend(x, {cfState.right, cfState.left}, 0.32 * v.crossfeed);
    }
    auto tap = echo.tap(v.echoMs * fs * 0.001);
    echoState = blend(echoState, tap, echoLp);
    Stereo returns = target.pingPong ? Stereo{echoState.right, echoState.left} : echoState;
    echo.push({clean((v.echo > 1e-8 ? x.left : 0.0) + returns.left * v.feedback),
               clean((v.echo > 1e-8 ? x.right : 0.0) + returns.right * v.feedback)});
    return blend(x, echoState, v.echo);
}

Stereo EffectsRack::compress(Stereo x) noexcept {
    move(v.compressor, target.compressor);
    if (v.compressor < 1e-8) return x;
    const double peak = std::max(std::abs(x.left), std::abs(x.right));
    compEnv += (peak - compEnv) * (peak > compEnv ? attack : release);
    const double over = std::max(0.0, 20.0 * std::log10(std::max(1e-12, compEnv)) - target.compThreshold);
    const double gain = linear(target.makeup - over * (1.0 - 1.0 / target.ratio));
    return blend(x, {x.left * gain, x.right * gain}, v.compressor);
}

void EffectsRack::processBlock(double* left, double* right, int frames, GainTrace* trace, bool protectPcm) noexcept {
    if (!left || !right || frames <= 0) return;

    // 1. Skift EQ Pass 2 order (0x00310580 / 0x00312640):
    //    Plugin chain (Creative/Reverb/Comp) -> Master Volume (block-ramped)
    //    -> StereoX -> Mono -> Balance
    const double invFrames = 1.0 / double(frames);
    const double masterDelta = (masterGoal - masterGain) * invFrames;
    double curMaster = masterGain;
    for (int i = 0; i < frames; ++i) {
        curMaster += masterDelta;
        Stereo s{left[i], right[i]};
        s = compress(reverb(creative(s)));
        s.left *= curMaster;
        s.right *= curMaster;
        s = spatial(s);
        if (trace && !protectPcm) trace->pre = std::max({trace->pre, std::abs(s.left), std::abs(s.right)});
        left[i] = s.left;
        right[i] = s.right;
    }
    masterGain = masterGoal;

    if (trace) {
        trace->master = masterGain;
        trace->limiter = target.limiter;
    }
    if (!protectPcm) {
        limiter.processBlock(left, right, frames, &meter);
        if (trace) for (int i = 0; i < frames; ++i)
            trace->post = std::max({trace->post, std::abs(left[i]), std::abs(right[i])});
        return;
    }

    // Evaluate the limiter at its single-frame rate so the envelope is
    // independent of decoder boundaries. Detect peaks before the Android
    // transport pad and delay the pad with its own audio.
    const double delta = (streamGoal - streamGain) * invFrames;
    for (int i = 0; i < frames; ++i) {
        streamGain += delta;
        double divisor = std::max(1.0, streamGain);
        const auto balanced = headroom.process({left[i], right[i]}, target.bassHeadroom, divisor);
        const double peak = std::max(std::abs(balanced.left), std::abs(balanced.right));
        if (trace) trace->pre = std::max(trace->pre, peak);
        const double gain = limiter.frameGain(peak, &meter);
        if (trace) trace->post = std::max(trace->post, peak * gain);
        const auto y = guard.process(balanced, gain, divisor);
        left[i] = y.left;
        right[i] = y.right;
    }
    streamGain = streamGoal;
}
} // namespace soundlab
