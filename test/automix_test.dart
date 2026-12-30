import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:skift_app/core/audio/automix.dart';
import 'package:skift_app/core/providers/skift_providers.dart';
import 'package:shared_preferences/shared_preferences.dart';

Float32List _clicks(int period, int phase) {
  final samples = Float32List(128000);
  for (var i = phase * 8; i < samples.length - 600; i += period * 8) {
    for (var j = 0; j < 600; j++) {
      samples[i + j] = math.sin(j * math.pi * 120 / 8000) * math.exp(-j / 130);
    }
  }
  return samples;
}

MixPlan? _plan(
  MixWindow outro,
  MixWindow intro, {
  AutomixStyle style = AutomixStyle.adaptive,
  int next = 180000,
}) =>
    MixPlan.build(
      outro: outro,
      intro: intro,
      durationMs: 180000,
      nextMs: next,
      manualSeconds: 0,
      style: style,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('rhythmic windows preserve phase, align beats and move bass', () {
    final a = analyzeMixWindow(_clicks(500, 70), 164000, true)!;
    final b = analyzeMixWindow(_clicks(490, 135), 0, false)!;
    expect(a.bpm, closeTo(120, .2));
    expect(b.bpm, closeTo(60000 / 490, .2));
    expect(b.quietMs, closeTo(135, 10));
    final plan = _plan(a, b)!;
    expect(plan.align, isTrue);
    expect(plan.bassSwap, isTrue);
    expect(plan.speedRatio, closeTo(.98, .001));
    final first = 180000 -
        plan.startBeforeEnd.inMilliseconds +
        b.phaseMs / plan.speedRatio;
    final beats = (first - a.phaseMs) / a.periodMs!;
    expect(beats, closeTo(beats.round(), .002));
    expect(plan.progress(100), 0);
    expect(plan.progress(plan.fade.inMilliseconds), 1);
  });

  test('silence, corrupt data and continuous notes have no beat grid', () {
    final samples = Float32List(128000);
    expect(analyzeMixWindow(samples, 0, false), isNull);
    samples[2] = double.nan;
    expect(analyzeMixWindow(samples, 0, false), isNull);
    for (var i = 0; i < samples.length; i++) {
      samples[i] = math.sin(2 * math.pi * 440 * i / 8000);
    }
    final result = analyzeMixWindow(samples, 0, false)!;
    expect(result.periodMs, isNull);
    expect(result.midForward, isTrue);
  });

  test('a sustained major triad has a stable pitch class', () {
    final samples = Float32List(128000);
    for (var i = 0; i < samples.length; i++) {
      for (final f in [261.626, 329.628, 391.995]) {
        samples[i] += .2 * math.sin(2 * math.pi * f * i / 8000);
      }
    }
    expect(analyzeMixWindow(samples, 0, false)!.key, 0);
  });

  test('mismatched tempos, keys and competing midrange shorten blends', () {
    const a = MixWindow(periodMs: 500, key: 0, midForward: true);
    for (final b in const [
      MixWindow(periodMs: 600),
      MixWindow(periodMs: 500, key: 2),
      MixWindow(periodMs: 500, midForward: true),
    ]) {
      final plan = _plan(a, b)!;
      expect(plan.align, isFalse);
      expect(plan.speedRatio, 1);
      expect(plan.fade.inMilliseconds, lessThanOrEqualTo(3000));
    }
    expect(_plan(a, const MixWindow(periodMs: 500, key: 7))!.align, isTrue);
  });

  test('five styles, short-track safeguards and quiet-tail compensation', () {
    const a = MixWindow(periodMs: 500);
    const b = MixWindow(periodMs: 525);
    expect(_plan(a, b)!.align, isFalse);
    expect(_plan(a, b, style: AutomixStyle.club)!.align, isTrue);
    expect(_plan(a, a, style: AutomixStyle.smooth)!.align, isFalse);
    expect(_plan(a, a, style: AutomixStyle.radio)!.fade.inMilliseconds, 2200);
    expect(
      _plan(a, a, style: AutomixStyle.extended)!.fade.inMilliseconds,
      12000,
    );
    expect(_plan(a, a, next: 11000), isNull);
    expect(
      _plan(a, a, next: 16000)!.fade.inMilliseconds,
      lessThanOrEqualTo(4000),
    );
    final tail = _plan(const MixWindow(quietMs: 1200), a)!;
    expect(tail.startBeforeEnd - tail.fade, const Duration(milliseconds: 1200));
  });

  test('style survives disabling Automix and restarting settings', () async {
    SharedPreferences.setMockInitialValues({});
    final settings = AppSettingsNotifier();
    addTearDown(settings.dispose);
    await Future<void>.delayed(Duration.zero);
    await settings.setAutomixEnabled(true);
    await settings.setAutomixStyle(AutomixStyle.club);
    await settings.setAutomixEnabled(false);
    final reloaded = AppSettingsNotifier();
    addTearDown(reloaded.dispose);
    await Future<void>.delayed(Duration.zero);
    expect(reloaded.state.automixStyle, AutomixStyle.club);
    expect(reloaded.state.automixEnabled, isFalse);
    expect(AutomixStyle.parse('obsolete'), AutomixStyle.adaptive);
  });
}
