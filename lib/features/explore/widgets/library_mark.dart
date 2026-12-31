import 'dart:math' as math;
import 'package:material_ui/material_ui.dart';
import 'library_icon.dart';

extension LibrarySwatch on LibraryGlyph {
  Color get swatch => Color(switch (this) {
        LibraryGlyph.liked => 0xffffcadc,
        LibraryGlyph.downloads => 0xffb9e8d9,
        LibraryGlyph.device => 0xffffd2a0,
        LibraryGlyph.playlists => 0xffd1c3ff,
        LibraryGlyph.smartPlaylists => 0xffffad79,
        LibraryGlyph.journal => 0xffbca9ff,
        LibraryGlyph.sessions => 0xff66dfc6,
        LibraryGlyph.radio => 0xffff8eac,
        LibraryGlyph.ytmusic => 0xffff6272,
        LibraryGlyph.soundcloud => 0xffff943f,
        LibraryGlyph.recent => 0xff83c8ff,
      });
}

/// The hub and the moving title use the same artwork. Only the hub plays
/// the entrance so the destination never restarts the icon mid-flight.
class LibraryMark extends StatelessWidget {
  const LibraryMark(this.glyph,
      {super.key, required this.size, this.progress = 1, this.onTint = false});
  final LibraryGlyph glyph;
  final double size, progress;
  final bool onTint;

  @override
  Widget build(BuildContext context) {
    final light = Theme.of(context).brightness == Brightness.light;
    final ink = onTint
        ? const Color(0xff271f28)
        : light
            ? Color.lerp(glyph.swatch, Colors.black, .34)!
            : glyph.swatch;
    return ExcludeSemantics(
        child: SizedBox.square(
            dimension: size,
            child: switch (glyph) {
              LibraryGlyph.ytmusic ||
              LibraryGlyph.soundcloud ||
              LibraryGlyph.recent =>
                Transform.scale(
                    scale: progress,
                    child: LibraryIcon(glyph, size: size, color: ink)),
              _ =>
                CustomPaint(painter: _LibraryMarkPainter(glyph, progress, ink)),
            }));
  }
}

class _LibraryMarkPainter extends CustomPainter {
  const _LibraryMarkPainter(this.glyph, this.t, this.ink);
  final LibraryGlyph glyph;
  final double t;
  final Color ink;
  @override
  void paint(Canvas c, Size size) {
    c.scale(size.width / 48);
    c.translate(24, 24);
    c.scale(.38 + .62 * t);
    const area = Rect.fromLTWH(-21, -21, 42, 42);
    Paint fill(int a, int b) => Paint()
      ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(a), Color(b)]).createShader(area);
    Paint solid(Color color) => Paint()..color = color;
    Paint stroke(Color color, double width) => solid(color)
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    void box(double x, double y, double w, double h, double r, Paint p) =>
        c.drawRRect(
            RRect.fromRectAndRadius(
                Rect.fromCenter(center: Offset(x, y), width: w, height: h),
                Radius.circular(r)),
            p);
    void line(double x, double y, double x2, double y2, Paint p) =>
        c.drawLine(Offset(x, y), Offset(x2, y2), p);
    switch (glyph) {
      case LibraryGlyph.liked:
        final heart = Path()
          ..moveTo(0, 18)
          ..cubicTo(-5, 14, -21, 4, -21, -7)
          ..cubicTo(-21, -20, -6, -23, 0, -13)
          ..cubicTo(6, -23, 21, -20, 21, -7)
          ..cubicTo(21, 4, 5, 14, 0, 18)
          ..close();
        c.rotate(-.20 * t);
        c.drawPath(
            heart.shift(Offset(2 * t, 4 * t)), solid(const Color(0xff9d235f)));
        c.drawPath(heart, fill(0xffff8296, 0xffe32168));
        c.drawArc(const Rect.fromLTWH(-16, -13, 12, 12), 3.24, 1.27 * t, false,
            stroke(Colors.white70, 3));
      case LibraryGlyph.downloads:
        c.drawCircle(Offset.zero, 21, fill(0xff1fa995, 0xff00544d));
        final arrow = stroke(const Color(0xffdbfff1), 4);
        c.translate(0, -10 * (1 - t));
        line(0, -11, 0, 5, arrow);
        c.drawPath(
            Path()
              ..moveTo(-7, -1)
              ..lineTo(0, 6)
              ..lineTo(7, -1),
            arrow);
        line(-8 * t, 12, 8 * t, 12, stroke(Colors.white, 3));
      case LibraryGlyph.device:
        c.rotate(-.1 * t);
        box(-10, -12, 22, 13, 5, solid(const Color(0xff97411d)));
        box(0, 1, 42, 30, 6, solid(const Color(0xffb64d1d)));
        box(0, 0, 34, 17, 4, solid(const Color(0xfffff0cf)));
        box(0, 6 * t, 44, 23, 6, fill(0xffffc65a, 0xfff16a20));
        line(7, 10 * t, 15, 10 * t, stroke(const Color(0xff763017), 3));
      case LibraryGlyph.playlists:
        c.rotate(.25 * t);
        box(1, -3, 34, 38, 6, solid(const Color(0xff5233ab)));
        c.rotate(-.42 * t);
        box(-2, 1, 34, 37, 6, fill(0xffab89ff, 0xff6737cd));
        final note = stroke(Colors.white, 3.2);
        line(0, -8, 0, 7, note);
        line(0, -8, 7, -9, note);
        c.drawOval(const Rect.fromLTWH(-10, 3, 11.5, 9), solid(Colors.white));
      case LibraryGlyph.smartPlaylists:
        for (int i = 0; i < 3; i++) {
          c.save();
          c.translate(-7.0 + 7 * i, 0);
          c.rotate((i - 1) * .43 * t);
          box(0, 0, 19, 31, 5,
              solid(Color.lerp(ink, const Color(0xffb04c38), i * .34)!));
          c.restore();
        }
      case LibraryGlyph.journal:
        c.rotate(-.13 * t);
        box(2, 0, 31, 38, 6, solid(ink));
        for (final y in [-10.0, 0.0, 10.0])
          line(-19, y, -10, y, stroke(const Color(0xff7f66d0), 4.5));
        line(-3, -7, 10, -7, stroke(Colors.white, 3));
        line(-3, 0, 6, 0, stroke(Colors.white, 3));
      case LibraryGlyph.sessions:
        for (int i = 0; i < 5; i++) {
          box((i - 2) * 8.5, 0, 5.6, 5 + t * [9, 23, 35, 18, 8][i], 3,
              solid(ink));
        }
      case LibraryGlyph.radio:
        final p = stroke(ink, 3.6);
        c.drawCircle(const Offset(0, -3), 4.6, solid(ink));
        line(0, 0, 0, 18, p);
        for (final r in [11.0, 19.0]) {
          for (final a in [0.0, math.pi]) {
            c.drawArc(Rect.fromCircle(center: const Offset(0, -3), radius: r),
                a - .77 * t, 1.54 * t, false, p);
          }
        }
      default:
        break;
    }
  }

  @override
  bool shouldRepaint(_LibraryMarkPainter old) =>
      old.t != t || old.glyph != glyph || old.ink != ink;
}
