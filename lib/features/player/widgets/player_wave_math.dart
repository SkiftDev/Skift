import 'dart:math' as math;
import 'dart:ui';

/// A unit vector for angle addition. Store fixed phase offsets once, then
/// rotate them with the same sine/cosine pair for a whole frame.
class WavePhase {
  WavePhase(double angle)
      : sine = math.sin(angle),
        cosine = math.cos(angle);
  const WavePhase._(this.sine, this.cosine);

  final double sine, cosine;

  double sinPlus(WavePhase other) => sine * other.cosine + cosine * other.sine;
  double cosPlus(WavePhase other) => cosine * other.cosine - sine * other.sine;

  WavePhase plus(WavePhase other) =>
      WavePhase._(sinPlus(other), cosPlus(other));
}

/// The last point lies exactly at the playhead even for a partial sample.
/// Both ends have zero amplitude. Interior samples use the angle addition
/// recurrence, keeping the original spacing, wavelength and smoothstep.
class TaperedWave {
  TaperedWave({required this.step, required double wavelength})
      : _rotation = WavePhase(step * (2 * math.pi / wavelength));

  final double step;
  final WavePhase _rotation;

  void trace(
    Path path, {
    required double start,
    required double end,
    required double centerY,
    required double phase,
    required double amplitude,
    required double taper,
  }) {
    path
      ..reset()
      ..moveTo(start, centerY);
    var sine = -math.sin(phase);
    var cosine = math.cos(phase);
    for (var x = start + step; x < end; x += step) {
      final next = sine * _rotation.cosine + cosine * _rotation.sine;
      cosine = cosine * _rotation.cosine - sine * _rotation.sine;
      sine = next;
      final edge = math.min(x - start, end - x);
      final u = math.min(1.0, edge / taper);
      final envelope = u * u * (3 - 2 * u);
      path.lineTo(x, centerY + sine * amplitude * envelope);
    }
    path.lineTo(end, centerY);
  }
}
