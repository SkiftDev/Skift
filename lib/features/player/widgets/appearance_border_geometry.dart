import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter/foundation.dart' show visibleForTesting;

typedef AppearanceBorderShape = ({
  Size size,
  Size? viewport,
  double radius,
  double amplitude,
  double strokeWidth,
  double wavelength,
  bool glow,
});

/// One entry per mounted selection, shared across painter replacements.
/// Never retain the old card's samples after a layout or style change.
class AppearanceBorderGeometry {
  AppearanceBorderShape? _shape;
  Float64List _samples = Float64List(0);
  int _length = 0;
  final _path = Path();
  double? _phase;

  @visibleForTesting
  int sampleBuilds = 0;

  /// The returned path is reused. Draw it before requesting another phase.
  Path pathFor(AppearanceBorderShape shape, double phase) {
    if (_shape != shape) {
      _shape = shape;
      _phase = null;
      _sample(shape);
    }
    if (_phase == phase) return _path;
    _phase = phase;
    _path.reset();
    if (_length == 0) return _path;

    final shift = phase * 2 * math.pi;
    final sin = math.sin(shift);
    final cos = math.cos(shift);
    for (var i = 0; i < _length; i += 6) {
      final x = _samples[i] + _samples[i + 2] * cos - _samples[i + 4] * sin;
      final y = _samples[i + 1] + _samples[i + 3] * cos - _samples[i + 5] * sin;
      if (i == 0) {
        _path.moveTo(x, y);
      } else {
        _path.lineTo(x, y);
      }
    }
    _path.close();
    return _path;
  }

  static const glowExtraWidth = 3.0;

  void _sample(AppearanceBorderShape shape) {
    assert(() {
      sampleBuilds++;
      return true;
    }());
    _length = 0;
    final inset = shape.amplitude +
        shape.strokeWidth / 2 +
        (shape.glow ? glowExtraWidth / 2 : 0.5);
    final rect = (Offset.zero & shape.size).deflate(inset);
    if (rect.shortestSide <= 2 || rect.isEmpty) return;
    final radius =
        math.min(rect.shortestSide / 2, math.max(4.0, shape.radius - inset));
    final base = Path()
      ..addRRect(RRect.fromRectAndRadius(rect, Radius.circular(radius)));
    final metrics = base.computeMetrics().iterator;
    if (!metrics.moveNext()) return;
    final metric = metrics.current;
    final length = metric.length;
    if (length <= 0) return;
    final cycles = math.max(8, (length / shape.wavelength).round());
    final steps = cycles * 10;
    if (_samples.length != steps * 6) _samples = Float64List(steps * 6);
    for (var step = 0; step < steps; step++) {
      final tangent = metric.getTangentForOffset(step / steps * length);
      if (tangent == null) continue;
      // Precompute the normal times both coefficients of sin(angle - shift).
      final angle = (step % 10) * 2 * math.pi / 10;
      final sin = math.sin(angle) * shape.amplitude;
      final cos = math.cos(angle) * shape.amplitude;
      final nx = -tangent.vector.dy;
      final ny = tangent.vector.dx;
      _samples[_length++] = tangent.position.dx;
      _samples[_length++] = tangent.position.dy;
      _samples[_length++] = nx * sin;
      _samples[_length++] = ny * sin;
      _samples[_length++] = nx * cos;
      _samples[_length++] = ny * cos;
    }
  }
}
