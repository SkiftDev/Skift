import 'package:flutter_test/flutter_test.dart';
import 'package:skift_app/features/boombox/boombox_woofer.dart';

void main() {
  test('post-gain quiet and loud kicks have the same timing at 150 BPM', () {
    for (final gain in [1.0, 8.0]) {
      final detector = BassDropDetector();
      final hits = <int>[];
      for (var i = 0; i < 80; i++) {
        final kick = i % 8 == 0;
        final hit = detector.sample(
          i / 20,
          (kick ? .026 : .0055) * gain,
          kick ? .037 * gain : 0,
          level: .035 * gain,
        );
        if (hit > 0) hits.add(i);
      }
      expect(hits, [for (var i = 1; i < 10; i++) i * 8]);
    }
  });

  test('rapid heavy kicks move the deck once per kick at 150 BPM', () {
    for (final fps in [15, 30, 60, 90]) {
      final detector = BassDropDetector();
      final hits = <int>[];
      final period = fps * 2 ~/ 5;
      for (var i = 0; i < 4 * fps; i++) {
        final phase = (i % period) / fps;
        final pressure = phase < .08 ? .26 : (phase < .18 ? .21 : .055);
        if (detector.sample(i / fps, pressure, phase < .08 ? .35 : 0) > 0) {
          hits.add(i);
        }
      }
      expect(hits, [for (var i = 1; i < 10; i++) i * period]);
    }
  });

  test('a gradual bass swell and a gap in playback do not kick the deck', () {
    final detector = BassDropDetector();
    for (var i = 0; i < 100; i++) {
      expect(detector.sample(i / 20, .004 * i, 0), 0);
    }
    expect(detector.sample(8, .6, .6), 0);
  });

  test('a drop breaks through an ordinary kick pattern only once', () {
    for (final fps in [30, 60, 90]) {
      final detector = BassDropDetector();
      final hits = <int>[];
      for (int frame = 0; frame < 9 * fps; frame++) {
        final kick = frame % (fps ~/ 2) == 0;
        final drop = frame == 3 * fps || frame == 7 * fps;
        final amount = detector.sample(
          frame / fps,
          drop
              ? .32
              : kick
                  ? .14
                  : .018,
          kick ? .35 : 0,
        );
        if (amount > 0) hits.add(frame);
      }
      expect(hits, [3 * fps, 7 * fps]);
    }
  });

  test('silence, steady bass, weak hits and a cold start stay quiet', () {
    final detector = BassDropDetector();
    for (int i = 0; i < 300; i++) {
      expect(detector.sample(i / 60, i < 90 ? .28 : .01, .6), 0);
    }
    expect(detector.sample(5, .23, 0), greaterThan(0));
    expect(detector.sample(5.02, .7, 1), 0);
    detector.reset();
    expect(detector.sample(6, .6, 1), 0);
  });

  test('a second peak inside the same kick is ignored', () {
    final detector = BassDropDetector();
    detector.sample(0, .04, 0);
    expect(detector.sample(.3, .25, .32), greaterThan(0));
    detector.sample(.37, .08, 0);
    expect(detector.sample(.42, .26, .3), 0);
  });

  test('a kick pushes the cap out quickly, rebounds and returns to rest', () {
    final cone = WooferResponse();
    for (int i = 0; i < 60; i++) {
      cone.sample(0, 0);
      cone.advance(1 / 60);
    }
    expect(cone.travel, 0);
    cone.sample(.22, .46);
    cone.advance(1 / 60);
    expect(cone.travel, greaterThan(.38));
    cone.advance(1 / 60);
    expect(cone.travel, greaterThan(.70));
    expect(cone.light, greaterThan(.85));
    // Stale samples must not leave the driver hanging at its last peak.
    for (int i = 0; i < 30; i++) {
      cone.advance(1 / 60);
    }
    expect(cone.travel, 0);
    expect(cone.light, 0);
  });

  test(
      'steady bass settles without a synthetic beat, then the next kick moves it',
      () {
    final cone = WooferResponse();
    for (int i = 0; i < 120; i++) {
      cone.sample(.12, 0);
      cone.advance(1 / 60);
      if (i > 60) expect(cone.travel, closeTo(.43, .02));
    }
    final before = cone.travel;
    cone.sample(.26, .5);
    cone.advance(1 / 60);
    expect(cone.travel, greaterThan(before + .25));
    cone.reset();
    expect(cone.travel, 0);
    expect(cone.light, 0);
  });

  test('quiet bass is visible and a high-frequency-only FFT stays at rest', () {
    final cone = WooferResponse();
    final bands = List<double>.filled(36, 0)..[21] = 1;
    cone.spectrum(bands);
    cone.advance(.03);
    expect(cone.travel, 0);
    bands[6] = .65;
    cone.spectrum(bands);
    cone.advance(.03);
    expect(cone.travel, greaterThan(.12));
    cone.reset();
    cone.sample(.035, .1);
    cone.advance(.03);
    expect(cone.travel, greaterThan(.25));
  });
}
