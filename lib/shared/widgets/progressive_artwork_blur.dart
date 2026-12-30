import 'dart:ui' as ui;
import 'package:material_ui/material_ui.dart';

/// Shared by playlist covers and AppleX listening portraits.
abstract final class ProgressiveArtworkBlur {
  static const int _kGlueCurveStops = 24;

  static final ui.ImageFilter soft = ui.ImageFilter.blur(
    sigmaX: 10,
    sigmaY: 10,
    tileMode: ui.TileMode.clamp,
  );

  static final ui.ImageFilter mid = ui.ImageFilter.blur(
    sigmaX: 28,
    sigmaY: 28,
    tileMode: ui.TileMode.clamp,
  );

  static final ui.ImageFilter deep = ui.ImageFilter.blur(
    sigmaX: 68,
    sigmaY: 68,
    tileMode: ui.TileMode.clamp,
  );

  static double smootherStep(double t) {
    final x = t.clamp(0.0, 1.0);
    return x * x * x * (x * (x * 6.0 - 15.0) + 10.0);
  }

  static final List<Color> _fadeMaskColors = <Color>[
    Colors.black,
    for (var i = 0; i <= _kGlueCurveStops; i++)
      Colors.black.withAlpha(
        ((1.0 - smootherStep(i / _kGlueCurveStops)) * 255).round(),
      ),
    Colors.transparent,
  ];

  static List<double> _buildStops(double start, double end) {
    return <double>[
      0.0,
      for (var i = 0; i <= _kGlueCurveStops; i++)
        start + (i / _kGlueCurveStops) * (end - start),
      1.0,
    ];
  }

  static LinearGradient fade(
    double start,
    double end, {
    Alignment from = Alignment.topCenter,
  }) =>
      LinearGradient(
        begin: from,
        end: -from,
        colors: _fadeMaskColors,
        stops: _buildStops(start, end),
      );
}
