import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/theme/skift_theme.dart';

const _ink = Color(0xFF171717);
const _paper = SkiftPalette.brandCream;
const _green = Color(0xFF00BA71);
const _pink = Color(0xFFF34ACF);
const _blue = Color(0xFF677FEA);
const _sky = Color(0xFFAFC6FF);
const _lime = Color(0xFFCDEB18);
const _red = Color(0xFFFF6032);
const _lemon = Color(0xFFECF68A);

/// A 133-frame cycle at the reference's 30 fps. Interpolate in seconds so
/// playback stays smooth on high refresh displays.
class IntroArtwork extends CustomPainter {
  IntroArtwork({required this.index, required this.clock, required this.still})
      : super(repaint: clock);

  final int index;
  final Animation<double> clock;
  final bool still;
  static const period = Duration(microseconds: 4433333);

  @override
  void paint(Canvas canvas, Size size) {
    final scale = math.min(size.width / 421, size.height / 304);
    canvas.save();
    canvas.translate(size.width / 2, size.height / 2 + 121 * scale);
    canvas.scale(scale);
    _Studio(canvas, still ? 3.16 : clock.value * 133 / 30).draw(index);
    canvas.restore();
  }

  @override
  bool shouldRepaint(IntroArtwork old) =>
      index != old.index || clock != old.clock || still != old.still;
}

class _Studio {
  _Studio(this.c, this.t);
  final Canvas c;
  final double t;
  Paint paint(Color color) => Paint()..color = color;
  void box(double x, double y, double w, double h, Color color,
      [double radius = 0]) {
    c.drawRRect(
        RRect.fromRectAndRadius(
            Rect.fromLTWH(x, y, w, h), Radius.circular(radius)),
        paint(color));
  }

  void dot(double x, double y, double r, Color color) =>
      c.drawCircle(Offset(x, y), r, paint(color));
  void stroke(Path path, Color color, double width) {
    c.drawPath(
        path,
        paint(color)
          ..style = PaintingStyle.stroke
          ..strokeWidth = width
          ..strokeJoin = StrokeJoin.round
          ..strokeCap = StrokeCap.round);
  }

  void segment(
      double x, double y, double x2, double y2, Color color, double w) {
    stroke(
        Path()
          ..moveTo(x, y)
          ..lineTo(x2, y2),
        color,
        w);
  }

  void at(double x, double y, double angle, VoidCallback draw) {
    c.save();
    c.translate(x, y);
    c.rotate(angle);
    draw();
    c.restore();
  }

  double ramp(double a, double b, [Curve curve = Curves.easeInOutCubic]) =>
      curve.transform(((t - a) / (b - a)).clamp(0.0, 1.0));

  // Whole turns keep the driven controls continuous across the loop seam.
  double get phase => t * 30 / 133 * math.pi * 2;

  void draw(int slide) {
    // Keep the bottom edge planted during anticipation, release and recoil.
    final press = ramp(.94, 1.24) - ramp(1.30, 1.56, Curves.easeOutCubic);
    final spring = ramp(1.32, 1.57) - ramp(1.57, 1.95, Curves.easeOutCubic);
    final rebound = ramp(1.76, 1.94) - ramp(1.94, 2.16);
    final sx = 1 + .12 * press - .07 * spring + .025 * rebound;
    final sy = 1 - .29 * press + .155 * spring - .042 * rebound;
    final open = ramp(1.29, 1.78, Curves.easeOutCubic) - ramp(1.95, 2.36);
    final twist = math.sin(open * math.pi) * .12;
    c.save();
    c.scale(sx, sy);
    switch (slide) {
      case 0:
        at(-28, -35, -.14 - twist, () {
          stroke(
              Path()
                ..moveTo(-60, -25)
                ..cubicTo(-70, -153, 66, -153, 60, -25),
              _pink,
              11);
          stroke(
              Path()
                ..moveTo(-56, -64)
                ..cubicTo(-40, -120, 41, -120, 55, -64),
              _ink,
              4);
          box(-69, -54, 26, 54, _pink, 12);
          box(43, -54, 26, 54, _pink, 12);
        });
      case 1:
        at(-32, -77, -.56 - open * .65, () {
          box(-3, -95, 6, 97, _sky, 3);
          dot(0, -95, 8, _red);
        });
        stroke(
            Path()
              ..moveTo(-48, -88)
              ..lineTo(-48, -127)
              ..quadraticBezierTo(-48, -134, -39, -134)
              ..lineTo(39, -134)
              ..quadraticBezierTo(48, -134, 48, -127)
              ..lineTo(48, -88),
            _lime,
            8);
      case 2:
        at(0, -66, .075 + twist, () {
          box(-51, -70, 102, 126, _green, 10);
          for (int i = -2; i <= 2; i++) {
            final h = 10 + math.sin(i * 2 + phase * 4) * 8 + open * 8;
            segment(i * 13, -36 - h / 2, i * 13, -36 + h / 2, _paper, 6);
          }
        });
    }
    c.restore();

    // The airborne pieces pass behind the front panel as they launch.
    final pieces = switch (slide) {
      0 => [_phone, _disc, _bolt, _buds],
      1 => [_note, _globe, _disc, _phone],
      _ => [_bolt, _speaker, _speaker, _note],
    };
    final floorOffsets = switch (slide) {
      0 => const [28.0, 38.0, 42.0, 24.0],
      1 => const [22.0, 37.0, 38.0, 28.0],
      _ => const [42.0, 38.0, 38.0, 22.0],
    };
    void fly(int i) => _throw(i, -floorOffsets[i], pieces[i]);
    fly(0);
    fly(3);
    fly(1);
    fly(2);
    c.save();
    c.scale(sx, sy);
    switch (slide) {
      case 0:
        at(-18, 0, -.055, () {
          box(-54, -99, 108, 97, _green, 6);
          dot(0, -50, 33, _ink);
          dot(0, -50, 13, _lime);
          dot(0, -50, 4, _ink);
        });
        at(25, -30, .04, () {
          box(-47, -30, 94, 58, _blue, 6);
          box(-40, -22, 80, 34, _sky, 5);
          box(-31, -15, 62, 19, _ink, 10);
          for (final x in [-21.0, 21.0]) {
            dot(x, -5.5, 7, _paper);
            dot(x, -5.5, 3, _ink);
          }
          box(-24, 18, 48, 8, _ink, 3);
          at(-46, -30, -open * 1.32, () => box(0, -7, 92, 9, _sky, 4));
        });
      case 1:
        box(-76, -100, 152, 100, _blue, 12);
        box(-68, -89, 136, 18, _sky, 4);
        for (int i = 0; i < 20; i++) {
          box(-61 + i * 6.3, -86, 1.4, i % 4 == 0 ? 10 : 5, _ink);
        }
        box(-37 + open * 67, -90, 4, 21, _red);
        dot(-31, -36, 28, _ink);
        for (int i = -3; i <= 3; i++) {
          final w = math.sqrt(22 * 22 - i * i * 36);
          segment(-31 - w, -36 + i * 6, -31 + w, -36 + i * 6, _sky, 2);
        }
        for (final x in [17.0, 50.0]) {
          dot(x, -40, 14, _lime);
          at(x, -40, open * 2 + x, () => box(-1.5, -12, 3, 10, _ink));
        }
        box(11, -17, 45, 5, _ink, 3);
      case 2:
        box(-62, -78, 124, 78, _pink, 9);
        for (int i = 0; i < 5; i++) {
          final x = -44.0 + i * 22;
          box(x - 2, -66, 4, 53, _ink, 2);
          final y = -40 + 17 * math.sin(i * 1.7 + phase * 2);
          box(x - 8, y - 6, 16, 12, _paper, 3);
          box(x - 6, y - 1, 12, 2, _ink);
        }
    }
    c.restore();
    _spark(71, -117, 31, 1.67, 3.91, _lemon);
    _spark(8, -176, 18, 1.84, 3.47, _lime);
  }

  void _spark(
      double x, double y, double r, double start, double end, Color color) {
    final amount =
        ramp(start, start + .47, Curves.easeOutBack) - ramp(end - .38, end);
    if (amount <= 0) return;
    at(x, y, (1 - amount) * .48, () {
      c.scale(amount);
      c.drawPath(
          Path()
            ..moveTo(0, -r)
            ..quadraticBezierTo(r * .24, -r * .24, r, 0)
            ..quadraticBezierTo(r * .24, r * .24, 0, r)
            ..quadraticBezierTo(-r * .24, r * .24, -r, 0)
            ..quadraticBezierTo(-r * .24, -r * .24, 0, -r),
          paint(color));
    });
  }

  // Each prop has its own takeoff, horizontal drag, spin and landing.
  void _throw(int i, double y, VoidCallback draw) {
    final (x, delay, turn) = const [
      (-154.0, .04, -1.0),
      (-103.0, 0.0, -2.6),
      (104.0, .08, 1.75),
      (158.0, .15, 2.4),
    ][i];
    final tuck = ramp(.78 + delay * .3, 1.02 + delay * .3);
    if (tuck >= 1 && t < 1.34 + delay) return;
    final start = 1.34 + delay;
    if (t < start) {
      at(x * (1 - tuck), y - tuck * 24, turn * tuck, () {
        c.scale(1 - tuck);
        draw();
      });
      return;
    }
    final u = ((t - start) / (.94 + delay)).clamp(0.0, 1.0);
    final land = start + .94 + delay;
    final spread = ramp(start, land + .58, Curves.easeInOut);
    final h = 4 * u * (1 - u) * (146 - i * 6);
    final b = ((t - land) / (.73 - delay)).clamp(0.0, 1.0);
    final bounce = 4 * b * (1 - b) * (i == 1 || i == 2 ? 75 : 25);
    final spin = turn * ((1 - spread) + math.sin(b * math.pi) * .22);
    final height = y - (1 - u) * 20 - h - bounce;
    final squash =
        math.pow(1 - ((t - land).abs() / .09).clamp(0, 1), 2).toDouble();
    at(x * (.17 + .83 * spread), height, spin, () {
      final scale = .58 + .42 * ramp(start, start + .24, Curves.easeOut);
      c.scale(scale * (1 + .14 * squash), scale * (1 - .22 * squash));
      draw();
    });
  }

  void _disc() {
    dot(0, 0, 38, _red);
    for (final r in [25.0, 30.0]) {
      stroke(
          Path()
            ..addArc(
                Rect.fromCircle(center: Offset.zero, radius: r), 3.37, 1.14),
          _ink,
          2.2);
      stroke(
          Path()
            ..addArc(
                Rect.fromCircle(center: Offset.zero, radius: r), .23, 1.14),
          _ink,
          2.2);
    }
    dot(0, 0, 15, _ink);
    dot(0, 0, 4, _paper);
  }

  void _phone() {
    at(0, 0, .13, () {
      box(-17, -26, 37, 52, _blue, 4);
      box(-20, -26, 36, 52, _paper, 4);
      box(-7, -23, 10, 3, _ink, 2);
      for (int i = -2; i <= 2; i++) {
        final h = 17.0 - i.abs() * 5;
        box(i * 5 - 3.5, -h / 2, 3, h, _ink, 2);
      }
    });
  }

  void _bolt() {
    final p = Path()
      ..moveTo(0, -40)
      ..lineTo(32, -40)
      ..lineTo(8, -6)
      ..lineTo(30, -6)
      ..lineTo(-25, 42)
      ..lineTo(-9, 7)
      ..lineTo(-34, 7)
      ..close();
    c.drawPath(p.shift(const Offset(7, 0)), paint(_pink));
    c.drawPath(p, paint(_lime));
  }

  void _buds() {
    box(-26, -6, 52, 30, _sky, 9);
    box(-26, -19, 52, 10, _blue, 5);
    box(-5, 5, 10, 4, _ink, 3);
  }

  void _note() {
    at(0, -4, .16, () {
      box(-3, -26, 8, 47, _pink);
      segment(2, -22, 22, -19, _pink, 10);
      c.drawOval(const Rect.fromLTWH(-21, 7, 26, 19), paint(_pink));
    });
  }

  void _globe() {
    dot(0, 0, 37, _green);
    stroke(Path()..addOval(const Rect.fromLTWH(-17, -36, 34, 72)), _ink, 2.8);
    for (int i = -1; i <= 1; i++) {
      final w = i == 0 ? 36.0 : 31.0;
      segment(-w, i * 18, w, i * 18, _ink, 2.6);
    }
  }

  void _speaker() {
    box(-32, -45, 64, 83, _blue, 7);
    dot(0, -26, 9, _ink);
    dot(0, 8, 24, _ink);
    dot(0, 8, 12 + 2 * math.sin(phase * 10), _lime);
  }
}
