import 'dart:math' as math;
import 'dart:typed_data';

import 'player_wave_math.dart';

/// All bands share four harmonics. Evaluate them once per time sample,
/// including the delayed sample used for peak hold.
class VinylSpectrum {
  VinylSpectrum(this.seed) {
    final seedA = (seed % 97) * 0.27;
    final seedB = (seed % 53) * 0.19;
    // Preserve the original single-precision seed and envelope rounding.
    final rounded = Float32List(2);
    for (var i = 0; i < count; i++) {
      final norm = i / (count - 1);
      final dist = (norm - 0.5).abs() * 2.0;
      final bell = math.pow(1.0 - dist * 0.86, 1.55).toDouble();
      final microTex = 0.72 +
          0.28 *
              ((math.sin((i + 1) * 1.7 + seedA) * 0.5 + 0.5) *
                  (math.cos((i + 3) * 2.9 + seedB) * 0.5 + 0.5));
      rounded[0] = bell * microTex;
      rounded[1] = seedA + i * 0.43 + math.sin(i * 1.3 + seedB) * 0.9;
      final s = rounded[1];
      _bands.add(
        _Band(
          dist,
          rounded[0],
          (1 - dist) * (1 - dist),
          WavePhase(-dist * 2.4),
          WavePhase(-dist * 6.4 + s * 0.35),
          WavePhase(dist * 3.4 - s * 0.25),
          WavePhase(i * 0.92 + s),
          WavePhase(-dist * 5.0 + s * 0.5),
        ),
      );
      ribbon[i] = math.sin(norm * math.pi);
      resting[i] =
          (rounded[0] * (0.20 + 0.08 * math.sin(i * 0.55))).clamp(0.04, 0.34);
    }
  }

  static const count = 28;
  final int seed;
  final _bands = <_Band>[];
  final ribbon = Float64List(count);
  final resting = Float32List(count);

  void sample(double t, Float32List heights, Float32List peaks) {
    final now = _Harmonics(t);
    final delayed = _Harmonics((t - 0.065) % 1.0);
    for (var i = 0; i < count; i++) {
      final band = _bands[i];
      final value = band.energy(now);
      heights[i] = value;
      peaks[i] = math.max(value, band.energy(delayed) * 0.94);
    }
  }
}

class _Harmonics {
  _Harmonics(double t) : first = WavePhase(t * math.pi * 2.0) {
    second = first.plus(first);
    third = second.plus(first);
    fourth = second.plus(second);
  }
  final WavePhase first;
  late final WavePhase second, third, fourth;
}

class _Band {
  const _Band(
    this.dist,
    this.envelope,
    this.bassWeight,
    this.kick,
    this.midSine,
    this.midCosine,
    this.treble,
    this.sub,
  );
  final double dist, envelope, bassWeight;
  final WavePhase kick, midSine, midCosine, treble, sub;

  double energy(_Harmonics h) {
    final raw = 0.5 + 0.5 * h.second.sinPlus(kick);
    final mid =
        0.5 + 0.5 * h.second.sinPlus(midSine) * h.first.cosPlus(midCosine);
    final high = 0.5 + 0.5 * h.fourth.sinPlus(treble);
    final low = 0.5 + 0.5 * h.third.cosPlus(sub);
    final energy = (0.22 +
            bassWeight * (raw * raw) * 0.58 +
            mid * 0.44 +
            low * 0.22 +
            dist * high * 0.36)
        .clamp(0.14, 1.08);
    return (envelope * energy).clamp(0.05, 1.0);
  }
}
