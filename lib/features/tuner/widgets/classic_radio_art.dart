import 'dart:math' as math;
import 'package:material_ui/material_ui.dart';

/// The cabinet rocks into place while the dial sweeps to the station.
class ClassicRadioArt extends StatelessWidget {
  const ClassicRadioArt({super.key, required this.reduceMotion});
  final bool reduceMotion;

  @override
  Widget build(BuildContext context) => RepaintBoundary(
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: reduceMotion ? 1 : 0, end: 1),
          duration:
              reduceMotion ? Duration.zero : const Duration(milliseconds: 1250),
          builder: (_, t, __) => CustomPaint(painter: _ReceiverPainter(t)),
        ),
      );
}

class _ReceiverPainter extends CustomPainter {
  const _ReceiverPainter(this.t);
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    const dark = Color(0xff2b1c41);
    const mint = Color(0xff8ae6d1);
    const cream = Color(0xffffefd2);
    const coral = Color(0xffff7656);
    final paint = Paint();
    void box(double x, double y, double w, double h, double r, Color c) =>
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(x, y, w, h),
            Radius.circular(r),
          ),
          paint..color = c,
        );
    void circle(double x, double y, double r, Color c) =>
        canvas.drawCircle(Offset(x, y), r, paint..color = c);
    void line(double x, double y, double u, double v, double w, Color c) =>
        canvas.drawLine(
          Offset(x, y),
          Offset(u, v),
          paint
            ..color = c
            ..strokeWidth = w
            ..strokeCap = StrokeCap.round,
        );

    final scale = math.min(size.width / 181, size.height / 184);
    final wave = math.sin(t * math.pi * 4) * (1 - t);
    canvas.translate(size.width * .55, size.height * .48);
    canvas.scale(scale);
    canvas.save();
    canvas.rotate(.16 + t * .24);
    for (var i = 0; i < 9; i++) {
      canvas.rotate(math.pi * 2 / 9);
      canvas.drawOval(
        const Rect.fromLTWH(-39, -103, 78, 121),
        paint..color = const Color(0xffc1a0fb),
      );
    }
    canvas.restore();
    canvas.translate(0, 8 * wave);
    canvas.rotate(.14 - .24 * wave);
    // Antenna and broadcast arcs
    line(38, -17, 14, -65, 4, dark);
    circle(14, -65, 6, dark);
    circle(14, -65, 4, coral);
    for (var i = 0; i < 3; i++) {
      final r = 12.0 + i * 9 + wave * 4;
      canvas.drawArc(
        Rect.fromCircle(center: const Offset(14, -65), radius: r),
        2.32,
        1.48,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeWidth = 4
          ..color = cream,
      );
    }
    box(-48, -32, 22, 12, 4, dark);
    box(-45, -30, 16, 7, 2, coral);
    box(-60, -24, 125, 89, 19, dark);
    box(-57, -21, 119, 83, 16, const Color(0xff329781));
    box(-64, -24, 120, 84, 17, dark);
    box(-61, -21, 114, 78, 14, mint);
    line(-47, -16, 34, -16, 2.5, const Color(0xffcefff0));
    circle(-23, 18, 31, dark);
    circle(-23, 18, 28, cream);
    circle(-23, 18, 25, dark);
    circle(-23, 18, 20, const Color(0xff594472));
    circle(-23, 18, 16, dark);
    circle(-23, 18, 10 + wave * 4, coral);
    circle(-26, 15, 3, cream);
    box(13, -9, 33, 20, 5, dark);
    box(16, -6, 27, 14, 2, cream);
    for (var i = 0; i < 6; i++) {
      line(19 + i * 4, -5, 19 + i * 4, i.isEven ? 0 : -2, 1.4, dark);
    }
    final dial = 19 + 18 * Curves.easeOutBack.transform(t);
    line(dial, -5, dial, 7, 2.5, coral);
    for (final x in [20.0, 39.0]) {
      circle(x, 24, 8, dark);
      circle(x, 24, 5.7, x == 20 ? coral : cream);
      line(x, 24, x + 3 * math.cos(t * 5), 24 + 3 * math.sin(t * 5), 2, dark);
    }
    for (var i = 0; i < 3; i++) {
      line(15, 38 + i * 4, 43, 38 + i * 4, 2, dark);
    }
  }

  @override
  bool shouldRepaint(_ReceiverPainter oldDelegate) => oldDelegate.t != t;
}
