import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

enum AutomixStyle {
  adaptive('Adaptive', 'Match steady beats and shorten crowded transitions.'),
  smooth('Smooth', 'Use gradual fades at the original tempo.'),
  club('DJ Club', 'Align close tempos with a longer rhythmic blend.'),
  radio('Radio', 'Keep transitions short and leave room for vocals.'),
  extended('Extended Mix', 'Use up to 12 seconds when the tracks fit.');

  const AutomixStyle(this.label, this.detail);
  final String label;
  final String detail;

  static AutomixStyle parse(String? name) => values.firstWhere(
        (s) => s.name == name,
        orElse: () => adaptive,
      );
}

class MixWindow {
  const MixWindow({
    this.periodMs,
    this.phaseMs = 0,
    this.quietMs = 0,
    this.key,
    this.midForward = false,
    this.bassHeavy = false,
  });

  final double? periodMs;
  final double phaseMs;
  final int quietMs;
  // Pitch class of the relative major, grouping relative minor keys.
  final int? key;
  final bool midForward;
  final bool bassHeavy;
  double? get bpm => periodMs == null ? null : 60000 / periodMs!;
}

class MixPlan {
  const MixPlan(
    this.startBeforeEnd,
    this.fade, {
    this.speedRatio = 1,
    this.align = false,
    this.bassSwap = false,
    this.leadMs = 0,
  });

  final Duration startBeforeEnd;
  final Duration fade;
  final double speedRatio;
  final bool align;
  final bool bassSwap;
  final int leadMs;

  // Hold the outgoing gain through any quiet lead-in.
  double progress(int elapsedMs) =>
      ((elapsedMs - leadMs) / (fade.inMilliseconds - leadMs)).clamp(0.0, 1.0);

  static MixPlan? build({
    required MixWindow outro,
    required MixWindow intro,
    required int durationMs,
    required int nextMs,
    required int manualSeconds,
    required AutomixStyle style,
  }) {
    if (durationMs < 12000 || nextMs < 12000) return null;
    final cap = math.min(12000, math.min(durationMs, nextMs) ~/ 4);
    final keyDistance = ((outro.key ?? 0) - (intro.key ?? 0)) % 12;
    final clash = outro.key != null &&
        intro.key != null &&
        !const {0, 5, 7}.contains(keyDistance);
    final crowded = outro.midForward && intro.midForward;
    final period = outro.periodMs;
    final beat = intro.periodMs;
    final ratio = period == null || beat == null ? 1.0 : beat / period;
    final limit = style == AutomixStyle.club ? .055 : .035;
    final mismatch = (ratio - 1).abs() > limit;
    final sync = period != null &&
        beat != null &&
        !clash &&
        !mismatch &&
        !crowded &&
        style != AutomixStyle.smooth &&
        style != AutomixStyle.radio;
    var blend = switch (style) {
      AutomixStyle.adaptive =>
        manualSeconds == 0 ? (sync ? 8000 : 4500) : manualSeconds * 1000 + 1500,
      AutomixStyle.smooth => 6000,
      AutomixStyle.club => 9000,
      AutomixStyle.radio => 2200,
      AutomixStyle.extended => 12000,
    };
    if (mismatch || clash) blend = math.min(blend, 3000);
    if (crowded) blend = math.min(blend, 1800);
    final lead = math.min(2000, intro.quietMs);
    final tail = math.min(3000, outro.quietMs);
    if (lead + tail + 1000 > cap) return null;
    var before = math.min(cap, blend + lead + tail);
    if (sync) {
      // Place the incoming grid on the outgoing grid without skipping audio.
      final incomingPhase = intro.phaseMs / ratio;
      final ideal = durationMs - before;
      final n = ((ideal + incomingPhase - outro.phaseMs) / period).ceil();
      before =
          (durationMs - (outro.phaseMs + n * period - incomingPhase)).round();
    }
    if (before <= tail + lead + 500) return null;
    return MixPlan(
      Duration(milliseconds: before),
      Duration(milliseconds: before - tail),
      leadMs: lead,
      align: sync,
      speedRatio: sync ? ratio : 1.0,
      bassSwap: sync && outro.bassHeavy && intro.bassHeavy,
    );
  }
}

typedef WindowRequest = ({String path, int startMs, int lengthMs, bool outro});
typedef WindowReader = Future<MixWindow?> Function(WindowRequest);

Future<MixWindow?> readMixWindow(WindowRequest request) async {
  const channel = MethodChannel('com.skift.app/automix');
  final bytes = await channel.invokeMethod<Uint8List>('window', {
    'path': request.path,
    'startMs': request.startMs,
    'lengthMs': request.lengthMs,
  }).timeout(const Duration(seconds: 7));
  if (bytes == null || bytes.length != request.lengthMs * 32) return null;
  return compute(_analyzeBytes, (bytes, request.startMs, request.outro));
}

MixWindow? _analyzeBytes((Uint8List, int, bool) input) {
  final data = Uint8List.fromList(input.$1);
  return analyzeMixWindow(data.buffer.asFloat32List(), input.$2, input.$3);
}

/// 8 kHz mono. Five millisecond onset bins, then a periodicity search and
/// weighted phase fit. A sustained note or a handful of hits is not a grid.
MixWindow? analyzeMixWindow(Float32List pcm, int offsetMs, bool outro) {
  final bins = pcm.length ~/ 40;
  if (bins < 800) return null;
  final levels = Float64List(bins);
  final onset = Float64List(bins);
  var peak = 0.0, low = 0.0, mid = 0.0;
  var energy = 0.0, bass = 0.0, presence = 0.0, previous = 0.0;
  for (var i = 0; i < bins; i++) {
    var e = 0.0, b = 0.0, m = 0.0;
    for (var j = 0; j < 40; j++) {
      final v = pcm[i * 40 + j];
      if (!v.isFinite) return null;
      low += .115 * (v - low);
      mid += .67 * (v - mid);
      e += v * v;
      b += low * low;
      m += (mid - low) * (mid - low);
    }
    levels[i] = e;
    peak = math.max(peak, e);
    final strength = math.sqrt(e) + 1.6 * math.sqrt(b);
    onset[i] = math.max(0, strength - previous);
    previous = previous * .72 + strength * .28;
    if (outro ? i >= bins - 800 : i < 800) {
      energy += e;
      bass += b;
      presence += m;
    }
  }
  if (peak < .00001) return null;
  var quiet = 0;
  while (
      quiet < bins && levels[outro ? bins - 1 - quiet : quiet] < peak * .0005) {
    quiet++;
  }
  final grid = _grid(onset);
  return MixWindow(
    periodMs: grid?.$1, phaseMs: offsetMs + (grid?.$2 ?? 0),
    quietMs: quiet * 5,
    bassHeavy: bass > energy * .24,
    // A vocal-range energy heuristic, deliberately not a voice classifier.
    midForward: presence > energy * .39 && bass < energy * .20,
    key: _tonality(pcm),
  );
}

(double, double)? _grid(Float64List onset) {
  final peak = onset.reduce(math.max);
  if (peak < .001) return null;
  final pulses = <int>[];
  for (var i = 1; i < onset.length - 1; i++) {
    if (onset[i] < peak * .13 ||
        onset[i] < onset[i - 1] ||
        onset[i] <= onset[i + 1]) {
      continue;
    }
    if (pulses.isNotEmpty && i - pulses.last < 14) {
      if (onset[i] > onset[pulses.last]) pulses.last = i;
    } else {
      pulses.add(i);
    }
  }
  if (pulses.length < 9 || pulses.last - pulses.first < 750) return null;
  // Score candidate periods by circular concentration. Subdivisions with
  // empty beats lose to the fundamental.
  var best = .0, period = .0, phase = .0;
  for (var step = 533; step <= 1600; step++) {
    final lag = step / 10;
    final omega = 2 * math.pi / lag;
    var x = .0, y = .0, weight = .0;
    for (final p in pulses) {
      final w = onset[p];
      x += w * math.cos(omega * p);
      y += w * math.sin(omega * p);
      weight += w;
    }
    final density =
        math.min(1.0, pulses.length * lag / (pulses.last - pulses.first));
    final score = math.sqrt(x * x + y * y) / weight * density;
    if (score > best) {
      best = score;
      period = lag * 5;
      phase = (math.atan2(y, x) / omega % lag) * 5;
    }
  }
  if (best < .48) return null;
  // Require support near both ends to avoid extrapolating a short rhythm.
  final aligned = pulses.where(
    (p) => ((p * 5 - phase + period / 2) % period - period / 2).abs() < 45,
  );
  if (aligned.length < 8 ||
      aligned.first > 600 ||
      aligned.last < onset.length - 600) {
    return null;
  }
  return (period, phase);
}

/// MIDI 36..83 pitch-class energy via a bank of Hann-windowed Goertzel
/// filters. Keep only clearly separated major/minor template matches.
int? _tonality(Float32List pcm) {
  const n = 2048;
  final frame = Float64List(n);
  final hann = Float64List.fromList(
    List.generate(n, (i) => .5 - .5 * math.cos(2 * math.pi * i / (n - 1))),
  );
  final chroma = Float64List(12);
  final coefficients = List.generate(
    48,
    (i) => 2 * math.cos(2 * math.pi * 440 * math.pow(2, (i - 33) / 12) / 8000),
  );
  for (var start = 0; start + n <= pcm.length; start += 3200) {
    for (var i = 0; i < n; i++) {
      frame[i] = pcm[start + i] * hann[i];
    }
    for (var i = 0; i < coefficients.length; i++) {
      final c = coefficients[i];
      var a = .0, b = .0;
      for (final v in frame) {
        final s = v + c * a - b;
        b = a;
        a = s;
      }
      chroma[i % 12] += math.sqrt(math.max(0.0, a * a + b * b - c * a * b));
    }
  }
  final sum = chroma.reduce((a, b) => a + b);
  if (sum <= 0 || chroma.where((v) => v > sum * .12).length < 3) return null;
  final scores = List.generate(12, (k) {
    double pitch(int i) => chroma[(k + i) % 12] / sum;
    final fifth = pitch(0) + pitch(7);
    return math.max(
          fifth + .9 * pitch(4),
          pitch(9) + pitch(0) + .9 * pitch(4),
        ) +
        .18 * (pitch(2) + pitch(5) + pitch(9) + pitch(11));
  });
  final best = scores.reduce(math.max);
  if (best < .52 || scores.where((v) => best - v < .045).length > 1) {
    return null;
  }
  return scores.indexOf(best);
}
