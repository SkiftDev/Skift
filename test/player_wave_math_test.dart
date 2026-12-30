import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:skift_app/features/player/widgets/horizon_ambient.dart';
import 'package:skift_app/features/player/widgets/player_wave_math.dart';
import 'package:skift_app/features/player/widgets/vinyl_spectrum.dart';

void main() {
  test('Vinyl preserves all 28 original bands and wrapped peak samples', () {
    final heights = Float32List(28), peaks = Float32List(28);
    final expected = Float32List(28), delayed = Float32List(28);
    for (final seed in [-94, 0, 59137]) {
      final spectrum = VinylSpectrum(seed);
      final a = seed % 97 * 0.27, b = seed % 53 * 0.19;
      final rounded = Float32List(2);
      for (var j = 0; j <= 120; j++) {
        final t = j / 120;
        spectrum.sample(t, heights, peaks);
        for (var i = 0; i < 28; i++) {
          final dist = (i / 27 - 0.5).abs() * 2;
          rounded[0] = math.pow(1 - dist * 0.86, 1.55) *
              (0.72 +
                  0.28 *
                      ((math.sin((i + 1) * 1.7 + a) * 0.5 + 0.5) *
                          (math.cos((i + 3) * 2.9 + b) * 0.5 + 0.5)));
          rounded[1] = a + i * 0.43 + math.sin(i * 1.3 + b) * 0.9;
          final s = rounded[1];
          double energy(double time) {
            final theta = time * math.pi * 2;
            final kick = 0.5 + 0.5 * math.sin(2 * theta - dist * 2.4);
            final mid = 0.5 +
                0.5 *
                    math.sin(2 * theta - dist * 6.4 + s * 0.35) *
                    math.cos(theta + dist * 3.4 - s * 0.25);
            final high = 0.5 + 0.5 * math.sin(4 * theta + i * 0.92 + s);
            final sub = 0.5 + 0.5 * math.cos(3 * theta - dist * 5 + s * 0.5);
            final sum = (0.22 +
                    (1 - dist) * (1 - dist) * kick * kick * 0.58 +
                    mid * 0.44 +
                    sub * 0.22 +
                    dist * high * 0.36)
                .clamp(0.14, 1.08);
            return (rounded[0] * sum).clamp(0.05, 1.0);
          }

          final current = energy(t);
          expected[i] = current;
          delayed[i] = math.max(current, energy((t - 0.065) % 1) * 0.94);
        }
        expect(heights, orderedEquals(expected));
        expect(peaks, orderedEquals(delayed));
      }
    }
  });

  test('Horizon and Vinyl keep wave spacing and fractional endpoints', () {
    for (final (step, wavelength, taper) in [
      (2.5, 24.0, 12.0),
      (5.0, 40.0, 16.0),
    ]) {
      final wave = TaperedWave(step: step, wavelength: wavelength);
      for (final length in [1.01, 19.0, 425.625, 1130.0]) {
        final path = Path();
        const start = 4.1, phase = 2.33;
        final span = math.min(taper, length * 0.45);
        wave.trace(
          path,
          start: start,
          end: start + length,
          centerY: 11,
          phase: phase,
          amplitude: 1.7,
          taper: span,
        );
        final direct = Path()..moveTo(start, 11);
        for (double x = start + step; x < start + length; x += step) {
          final u =
              (math.min(x - start, start + length - x) / span).clamp(0.0, 1.0);
          direct.lineTo(
            x,
            11 +
                math.sin((x - start) * 2 * math.pi / wavelength - phase) *
                    1.7 *
                    u *
                    u *
                    (3 - 2 * u),
          );
        }
        direct.lineTo(start + length, 11);
        expect(path.getBounds(), direct.getBounds());
        expect(
          path.computeMetrics().first.length,
          direct.computeMetrics().first.length,
        );
      }
    }
  });

  test(
      'Horizon glows continuously across the rim, with transparent outer edges',
      () async {
    final cache = HorizonCurveCache();
    addTearDown(cache.dispose);
    const size = Size(390, 844);
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    final painter = HorizonSCurveRimPainter(
      cache: cache,
      bottomFraction: .7,
      topClearY: 44,
      accentColor: Colors.cyan,
    );
    painter.paint(canvas, size);
    final picture = recorder.endRecording();
    final image = await picture.toImage(390, 844);
    final bytes = (await image.toByteData())!;
    image.dispose();
    picture.dispose();
    final alpha =
        List.generate(390, (x) => bytes.getUint8((275 * 390 + x) * 4 + 3));
    final crest = alpha.indexOf(alpha.reduce(math.max));
    expect(crest, inInclusiveRange(241, 277));
    expect(alpha[crest], greaterThan(180));
    for (final sign in [-1, 1]) {
      final tail = [for (int d = 2; d <= 32; d++) alpha[crest + d * sign]];
      expect(tail.toSet().length, greaterThan(17));
      expect(tail.last, 0);
      for (var i = 1; i < tail.length; i++) {
        expect(tail[i], lessThanOrEqualTo(tail[i - 1] + 1));
      }
    }
  });
}
