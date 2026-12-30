import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:material_ui/material_ui.dart';

/// Discrete samples of a nine-second cycle. Keep fractional time across stops.
class HorizonAmbientClock {
  static const fps = 15;
  static const samples = fps * 9;
  int _heldUs = 0;
  int _timeUs = 0;
  int _sample = 0;

  void hold() => _heldUs = _timeUs;

  double? advance(Duration elapsed) {
    _timeUs = (_heldUs + elapsed.inMicroseconds) % 9000000;
    final next = ((_timeUs * fps + fps ~/ 2) ~/ 1000000) % samples;
    if (next == _sample) return null;
    _sample = next;
    return next / samples;
  }
}

typedef HorizonCurveFrame = ({Path clip, Path rim, List<Offset> controls});

/// Only the current viewport is retained. Populate the cycle lazily so a
/// resize never builds all 135 paths on a single frame.
class HorizonCurveCache {
  (Size, double, double, bool)? _key;
  final _frames = <int, HorizonCurveFrame>{};
  _RimMesh? _mesh;
  (Rect, Color)? _rimKey;
  late List<Paint> _strokes;

  void _releaseStrokes() {
    if (_rimKey == null) return;
    for (final shader in _strokes.map((p) => p.shader!).toSet()) {
      shader.dispose();
    }
    _rimKey = null;
  }

  void dispose() {
    _frames.clear();
    _mesh?.dispose();
    _mesh = null;
    _releaseStrokes();
  }

  HorizonCurveFrame frame(
    Size size,
    double bottomFraction,
    double topClearY,
    double progress, {
    bool landscape = false,
  }) {
    final key = (size, bottomFraction, topClearY, landscape);
    if (key != _key) {
      _key = key;
      _frames.clear();
      _mesh?.dispose();
      _mesh = null;
    }
    const count = HorizonAmbientClock.samples;
    final index = (progress * count).round() % count;
    return _frames.putIfAbsent(index, () {
      final phase = index * 2 * math.pi / count;
      if (landscape) {
        final path = _landscape(size, phase);
        return (clip: path, rim: path, controls: const <Offset>[]);
      }
      final controls = _horizonControls(
        size,
        bottomFraction: bottomFraction,
        topClearY: topClearY,
        wavePhase: phase,
      );
      final rim = Path()..moveTo(controls.first.dx, controls.first.dy);
      for (var i = 1; i < controls.length; i += 3) {
        rim.cubicTo(
          controls[i].dx,
          controls[i].dy,
          controls[i + 1].dx,
          controls[i + 1].dy,
          controls[i + 2].dx,
          controls[i + 2].dy,
        );
      }
      final clip = Path.from(rim)
        ..lineTo(0, 0)
        ..lineTo(size.width, 0)
        ..close();
      return (clip: clip, rim: rim, controls: controls);
    });
  }

  List<Paint> strokes(Rect bounds, Color accentColor) {
    final key = (bounds, accentColor);
    if (_rimKey == key) return _strokes;
    _releaseStrokes();
    final hotCore = Color.lerp(accentColor, Colors.white, 0.72)!;
    final bloomShader = LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      stops: const [0.0, 0.12, 0.34, 0.72, 0.88, 0.96, 1.0],
      colors: [
        accentColor.withAlpha(0),
        accentColor.withAlpha(104),
        accentColor.withAlpha(132),
        accentColor.withAlpha(112),
        accentColor.withAlpha(56),
        accentColor.withAlpha(12),
        accentColor.withAlpha(0),
      ],
    ).createShader(bounds);
    final midShader = LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      stops: const [0.0, 0.10, 0.28, 0.70, 0.86, 0.95, 1.0],
      colors: [
        accentColor.withAlpha(0),
        accentColor.withAlpha(180),
        accentColor.withAlpha(215),
        accentColor.withAlpha(180),
        accentColor.withAlpha(78),
        accentColor.withAlpha(18),
        accentColor.withAlpha(0),
      ],
    ).createShader(bounds);
    // 3. Razor-thin specular pearl-tinted rim highlight tapering out at bottom
    final coreShader = LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      stops: const [0.0, 0.10, 0.24, 0.50, 0.74, 0.88, 0.96, 1.0],
      colors: [
        hotCore.withAlpha(0),
        accentColor.withAlpha(185),
        hotCore.withAlpha(235),
        accentColor.withAlpha(210),
        accentColor.withAlpha(155),
        accentColor.withAlpha(54),
        accentColor.withAlpha(12),
        hotCore.withAlpha(0),
      ],
    ).createShader(bounds);
    // Match the original spill and narrow highlight, with continuous
    // coverage across each instead of constant-alpha stroke bands.
    _strokes = [
      Paint()..shader = bloomShader,
      Paint()..shader = midShader,
      Paint()
        ..shader = coreShader
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = 1.45,
    ];
    _rimKey = key;
    return _strokes;
  }

  void _paintRim(
    Canvas canvas,
    HorizonCurveFrame curve,
    Rect bounds,
    Color accent,
  ) {
    final paints = strokes(bounds, accent);
    final mesh = _mesh ??= _RimMesh();
    mesh.update(curve.controls);
    canvas.drawVertices(mesh.bloom!, BlendMode.modulate, paints[0]);
    canvas.drawVertices(mesh.halo!, BlendMode.modulate, paints[1]);
    canvas.drawPath(curve.rim, paints[2]);
  }
}

/// Follow the same cubic Béziers as the paper clip. Interpolate coverage
/// across their normals, so the glow is equally wide on steep and flat parts.
/// Only the current frame owns native vertices. The topology is constant.
class _RimMesh {
  static const _steps = 32;
  static const _rows = 3 * _steps + 1;
  static const _half = 10;
  static const _width = 2 * _half + 1;
  static final _indices = _triangles();
  static final _bloomAlpha = _falloff(144);
  static final _haloAlpha = _falloff(116);
  final _wide = Float32List(_rows * _width * 2);
  final _narrow = Float32List(_rows * _width * 2);
  List<Offset>? _last;
  ui.Vertices? bloom, halo;

  static Uint16List _triangles() {
    final indices = Uint16List((_rows - 1) * (_width - 1) * 6);
    var k = 0;
    for (var row = 0; row < _rows - 1; row++) {
      for (var j = 0; j < _width - 1; j++) {
        final i = row * _width + j;
        indices[k++] = i;
        indices[k++] = i + 1;
        indices[k++] = i + _width;
        indices[k++] = i + _width;
        indices[k++] = i + 1;
        indices[k++] = i + _width + 1;
      }
    }
    return indices;
  }

  static Int32List _falloff(int peak) {
    final colors = Int32List(_rows * _width);
    // Truncate and renormalize the Gaussian to reach zero at the outside.
    final edge = math.exp(-3.125);
    for (var j = 0; j < _width; j++) {
      final x = (j - _half) / _half;
      final a = (math.exp(-3.125 * x * x) - edge) / (1 - edge);
      final argb = ((peak * a).round() << 24) | 0xffffff;
      for (var i = j; i < colors.length; i += _width) {
        colors[i] = argb;
      }
    }
    return colors;
  }

  void update(List<Offset> controls) {
    if (identical(_last, controls)) return;
    var k = 0;
    for (var i = 0; i < 9; i += 3) {
      final a = controls[i], b = controls[i + 1];
      final c = controls[i + 2], d = controls[i + 3];
      for (var j = i == 0 ? 0 : 1; j <= _steps; j++) {
        final t = j / _steps, u = 1 - t;
        // De Casteljau's last segment gives both position and tangent.
        final aa = u * u, bb = 2 * u * t, cc = t * t;
        final x0 = aa * a.dx + bb * b.dx + cc * c.dx;
        final y0 = aa * a.dy + bb * b.dy + cc * c.dy;
        final dx = aa * b.dx + bb * c.dx + cc * d.dx - x0;
        final dy = aa * b.dy + bb * c.dy + cc * d.dy - y0;
        final x = x0 + t * dx, y = y0 + t * dy;
        final length = math.sqrt(dx * dx + dy * dy);
        final scale = length > 0 ? 1 / (length * _half) : 0.0;
        final nx = -dy * scale, ny = dx * scale;
        for (var n = -_half; n <= _half; n++) {
          final ox = n * nx, oy = n * ny;
          _wide[k] = x + 30 * ox;
          _narrow[k++] = x + 8 * ox;
          _wide[k] = y + 30 * oy;
          _narrow[k++] = y + 8 * oy;
        }
      }
    }
    dispose();
    bloom = ui.Vertices.raw(
      ui.VertexMode.triangles,
      _wide,
      colors: _bloomAlpha,
      indices: _indices,
    );
    halo = ui.Vertices.raw(
      ui.VertexMode.triangles,
      _narrow,
      colors: _haloAlpha,
      indices: _indices,
    );
    _last = controls;
  }

  void dispose() {
    bloom?.dispose();
    halo?.dispose();
    bloom = halo = null;
    _last = null;
  }
}

List<Offset> _horizonControls(
  Size size, {
  required double bottomFraction,
  required double topClearY,
  double wavePhase = 0.0,
}) {
  final w = size.width;
  final h = size.height;
  final bf = bottomFraction;
  final yTop = topClearY.clamp(h * 0.04, h * 0.09);
  final yBot = h * bf;
  final sin1 = math.sin(wavePhase);
  final sin2 = math.sin(wavePhase * 2.0);
  final upperWaveX = sin1 * w * 0.011;
  final lowerWaveX = sin2 * w * 0.009;
  final yUpperJoin = yTop + h * 0.165 + sin1 * h * 0.0055;
  final yLowerJoin = yBot - h * 0.26 + sin2 * h * 0.0065;

  return [
    Offset(w, yTop),
    Offset(w * 0.86, yTop + h * 0.012),
    Offset(w * 0.74 + upperWaveX, yTop + h * 0.065),
    Offset(w * 0.70 + upperWaveX, yUpperJoin),
    Offset(w * 0.67 + upperWaveX * 0.7, yUpperJoin + h * 0.075),
    Offset(w * 0.655 + lowerWaveX * 0.8, yLowerJoin - h * 0.075),
    Offset(w * 0.63 + lowerWaveX, yLowerJoin),
    Offset(w * 0.585 + lowerWaveX * 0.7, yBot - h * 0.125),
    Offset(w * 0.34, yBot),
    Offset(0, yBot),
  ];
}

Path _landscape(Size size, double wavePhase) {
  final w = size.width;
  final h = size.height;
  final sin1 = math.sin(wavePhase) * w * 0.011;
  final sin2 = math.sin(wavePhase * 2.0) * w * 0.009;
  return Path()
    ..moveTo(0, 0)
    ..lineTo(w * 0.93, 0)
    ..cubicTo(
      w * 0.90 + sin1,
      h * 0.22,
      w * 0.895 + sin1,
      h * 0.38,
      w * 0.915 + sin2,
      h * 0.52,
    )
    ..cubicTo(
      w * 0.935 + sin2,
      h * 0.66,
      w * 0.93 + sin1 * 0.5,
      h * 0.82,
      w * 0.90,
      h,
    )
    ..lineTo(0, h)
    ..close();
}

class HorizonPaperClipper extends CustomClipper<Path> {
  HorizonPaperClipper({
    required this.cache,
    this.bottomFraction = 0,
    this.topClearY = 0,
    this.waveAnimation,
    this.landscape = false,
  }) : super(reclip: waveAnimation);
  final HorizonCurveCache cache;
  final double bottomFraction, topClearY;
  final Animation<double>? waveAnimation;
  final bool landscape;
  @override
  Path getClip(Size size) => cache
      .frame(
        size,
        bottomFraction,
        topClearY,
        waveAnimation?.value ?? 0,
        landscape: landscape,
      )
      .clip;
  @override
  bool shouldReclip(HorizonPaperClipper old) =>
      old.bottomFraction != bottomFraction ||
      old.topClearY != topClearY ||
      old.waveAnimation != waveAnimation ||
      old.landscape != landscape ||
      old.cache != cache;
}

class HorizonSCurveRimPainter extends CustomPainter {
  HorizonSCurveRimPainter({
    required this.cache,
    required this.bottomFraction,
    required this.topClearY,
    required this.accentColor,
    this.waveAnimation,
  }) : super(repaint: waveAnimation);

  final double bottomFraction;
  final double topClearY;
  final HorizonCurveCache cache;
  final Color accentColor;
  final Animation<double>? waveAnimation;

  @override
  void paint(Canvas canvas, Size size) {
    final curve = cache.frame(
      size,
      bottomFraction,
      topClearY,
      waveAnimation?.value ?? 0,
    );
    final bounds = Rect.fromLTRB(
      0,
      topClearY.clamp(size.height * 0.04, size.height * 0.09),
      size.width,
      size.height * bottomFraction,
    );
    cache._paintRim(canvas, curve, bounds, accentColor);
  }

  @override
  bool shouldRepaint(covariant HorizonSCurveRimPainter oldDelegate) =>
      oldDelegate.cache != cache ||
      oldDelegate.bottomFraction != bottomFraction ||
      oldDelegate.topClearY != topClearY ||
      oldDelegate.accentColor != accentColor ||
      oldDelegate.waveAnimation != waveAnimation;
}

class HorizonSheenCache {
  (Size, Color, Color)? _key;
  late Paint first, second, sheen;

  void dispose() {
    if (_key == null) return;
    first.shader!.dispose();
    second.shader!.dispose();
    sheen.shader!.dispose();
    _key = null;
  }

  void prepare(Size size, Color tint, Color glaze) {
    final key = (size, tint, glaze);
    if (_key == key) return;
    dispose();
    Paint orb(Color color) => Paint()
      ..shader = ui.Gradient.radial(
        Offset.zero,
        size.shortestSide,
        [color.withAlpha(255), Colors.transparent],
      );
    first = orb(Color.lerp(tint, Colors.white, 0.22)!);
    second = orb(Color.lerp(tint, glaze, 0.25)!);
    sheen = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        stops: const [
          0.24,
          0.50,
          0.76,
        ],
        colors: [
          Colors.transparent,
          Colors.white.withAlpha(15),
          Colors.transparent,
        ],
      ).createShader(Offset.zero & size);
    _key = key;
  }
}

class HorizonBokehSheenPainter extends CustomPainter {
  HorizonBokehSheenPainter({
    required this.cache,
    required this.waveAnimation,
    required this.glowTint,
    required this.topGlaze,
    required this.hasExtracted,
  }) : super(repaint: waveAnimation);

  final Animation<double>? waveAnimation;
  final Color glowTint;
  final Color topGlaze;
  final bool hasExtracted;
  final HorizonSheenCache cache;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final t = waveAnimation?.value ?? 0.0;
    final theta = t * 2.0 * math.pi;
    final sin1 = math.sin(theta);
    final cos1 = math.cos(theta);
    final sin2 = math.sin(theta * 2.0);
    final pulse = 0.5 + 0.5 * sin1;
    final orb1Alpha = ((hasExtracted ? 62 : 42) + 14 * pulse).round();
    final orb2Alpha = ((hasExtracted ? 52 : 34) + 12 * (1 - pulse)).round();
    cache.prepare(size, glowTint, topGlaze);
    // Move the shader coordinate system while keeping coverage fixed.
    void layer(Paint paint, Offset center, double scale) {
      canvas.save();
      canvas.translate(center.dx, center.dy);
      canvas.scale(scale);
      canvas.drawRect(
        Rect.fromLTWH(
          -center.dx / scale,
          -center.dy / scale,
          rect.width / scale,
          rect.height / scale,
        ),
        paint,
      );
      canvas.restore();
    }

    layer(
      cache.first..color = Colors.white.withAlpha(orb1Alpha),
      Alignment(-0.46 + 0.18 * sin1, -0.18 + 0.14 * sin2).withinRect(rect),
      0.98 + 0.08 * pulse,
    );
    layer(
      cache.second..color = Colors.white.withAlpha(orb2Alpha),
      Alignment(0.52 - 0.16 * sin1, 0.34 + 0.07 * (cos1 - 1)).withinRect(rect),
      0.94,
    );
    final delta = 0.44 * (pulse - 0.5);
    layer(cache.sheen, Offset(size.width * delta, size.height * delta), 1);
  }

  @override
  bool shouldRepaint(covariant HorizonBokehSheenPainter oldDelegate) =>
      oldDelegate.waveAnimation != waveAnimation ||
      oldDelegate.glowTint != glowTint ||
      oldDelegate.topGlaze != topGlaze ||
      oldDelegate.hasExtracted != hasExtracted;
}
