part of 'orca_shuffle.dart';

double _unit(double t) => t.clamp(0.0, 1.0);

double _smooth(double t, double start, double end) {
  final v = _unit((t - start) / (end - start));
  return v * v * (3 - 2 * v);
}

double _squeeze(double ms) =>
    _smooth(ms, 0, 75) -
    1.45 * _smooth(ms, 75, 165) +
    .56 * _smooth(ms, 165, 270) -
    .11 * _smooth(ms, 270, 410);

/// A horizontal breach that banks back for near-side covers. End the curve
/// short of the cover so the nose meets its center on frame 48.
class _Course {
  _Course(this.stage, this.start, this.cover) {
    final delta = cover.center - start;
    final side = start.dx < stage.width / 2 ? 1.0 : -1.0;
    final across = delta.dx * side;
    final depth = delta.dy;
    final reach = (112 + depth * .14 + across * .28).clamp(96.0, 235.0);
    final bend = (depth * .46 + 32).clamp(72.0, 166.0) - across * .62;
    double inside(double x) => x.clamp(stage.width * .08, stage.width * .92);
    a = Offset(
      inside(start.dx + side * reach),
      math.max(34 - depth * .048, start.dy - 12),
    );
    b = Offset(inside(cover.center.dx + side * bend), start.dy + depth * .32);
    heading = Offset.fromDirection((cover.center - b).direction);
    width = (82 + delta.distance * .15).clamp(96.0, 148.0);
    entryWidth = math.min(width * .84, 52 + cover.shortestSide * .48);
    end = cover.center - heading * (entryWidth * .436);
  }

  final Size stage;
  final Offset start;
  final Rect cover;
  late final Offset a, b, end, heading;
  late final double width, entryWidth;

  Offset point(double t) {
    final u = 1 - t;
    return start * (u * u * u) +
        a * (3 * u * u * t) +
        b * (3 * u * t * t) +
        end * (t * t * t);
  }

  Offset tangent(double t) {
    final u = 1 - t;
    return (a - start) * (u * u) + (b - a) * (2 * u * t) + (end - b) * (t * t);
  }
}

/// Paint the Lottie and the water on the same frame, without rebuilding the
/// feed or sampling the device refresh rate for the trail.
class _OrcaDive extends CustomPainter {
  _OrcaDive({
    required this.clock,
    required this.orca,
    required this.origin,
    required this.light,
  }) : super(repaint: clock);

  final Animation<double> clock;
  final LottieDrawable orca;
  final Offset origin;
  final bool light;
  _Course? _course;
  _Course get course => _course!;
  double get ms => clock.value * _totalMs;
  static const _cream = SkiftPalette.brandCream;
  static const _honey = Color(0xFFFFB663);
  static const _ink = Color(0xFF211812);
  Color get _foam => light ? _ink : _cream;
  final _paint = Paint()..strokeCap = StrokeCap.round;

  void aim(Size size, Rect cover) {
    if (_course?.cover != cover || _course?.stage != size) {
      _course = _Course(size, origin, cover);
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    final elapsed = ms;
    final impact = elapsed - _contactMs;
    final p = _unit((elapsed - 55) / (_contactMs - 55));
    // Build speed on release, hang briefly at the bank, then accelerate.
    const ramp = .15;
    final travel =
        (p < ramp ? .5 * p * p / ramp : p - ramp / 2) / (1 - ramp / 2);
    final bank = travel + .057 * math.sin(travel * 2 * math.pi);
    // Long vertical dives already gather speed along the curve.
    final depth = course.cover.center.dy - origin.dy;
    final t = bank - (bank - travel) * _smooth(depth, 300, 650) * travel;
    if (elapsed < 430) _launch(canvas, elapsed);
    if (elapsed > 165 && impact < 170) _wake(canvas, t, impact);
    if (impact > -185) _surface(canvas, impact);
    if (impact < 155) _body(canvas, t, p, impact);
    if (impact >= 0) _splash(canvas, impact);
  }

  void _body(Canvas canvas, double t, double p, double impact) {
    final elapsed = ms;
    final path = course;
    final emerge = _smooth(elapsed, 108, 360);
    final dive = _smooth(elapsed, 610, _contactMs.toDouble());
    final squeeze = _squeeze(elapsed);
    final width =
        68 + (path.width - 68) * emerge + (path.entryWidth - path.width) * dive;
    // Lift clear of the f and t before opening the fins.
    final lift =
        9 * _smooth(elapsed, 64, 132) * (1 - _smooth(elapsed, 132, 255));
    final pos =
        path.point(t) + Offset(0, (2.8 * squeeze - .55) * (1 - emerge) - lift);
    final angle = path.tangent(t).direction * _smooth(elapsed, 95, 250);
    // The last six frames are the final tail kick below the surface.
    final frame = impact < 0 ? 48 * p : 48 + 6 * _unit(impact / 155);
    orca.setProgress(frame / 54);

    canvas.save();
    canvas.translate(pos.dx, pos.dy);
    canvas.rotate(angle);
    if (impact >= 0) {
      final sink = impact / 155;
      canvas.clipRect(Rect.fromLTRB(-width, -width, width * .436, width));
      canvas.translate(width * sink, 0);
      canvas.scale(1, 1 - .4 * sink);
    }
    final rect = Rect.fromCenter(
      center: Offset.zero,
      width: width,
      height: width * .6,
    );
    // Match the black SVG dot on light headers before the mantle unfolds.
    if (light && frame < 10) {
      canvas.saveLayer(
        rect,
        Paint()
          ..colorFilter = ColorFilter.mode(
            Colors.black.withValues(alpha: 1 - _smooth(frame, 4, 10)),
            BlendMode.srcATop,
          ),
      );
    }
    orca.draw(canvas, rect, fit: BoxFit.contain);
    if (light && frame < 10) canvas.restore();
    canvas.restore();
  }

  void _launch(Canvas canvas, double elapsed) {
    final t = _unit((elapsed - 86) / 344);
    final lift = 1 - (1 - t) * (1 - t);
    final side = course.a.dx > origin.dx ? 1.0 : -1.0;
    final alpha = math.sin(t * math.pi);
    for (var i = 0; i < 5; i++) {
      final at = origin +
          Offset(
            side * (i * 11 - 9) * lift,
            -(i.isEven ? 16 : 23) * lift + 18 * t * t,
          );
      _paint.color = (i.isEven ? _foam : _honey).withValues(alpha: alpha);
      canvas.drawCircle(at, (i.isEven ? 1.35 : 2.1) * alpha, _paint);
    }
    _glint(
      canvas,
      origin.translate(0, -3),
      5 * _smooth(t, .36, .58) * (1 - _smooth(t, .58, 1)),
    );
  }

  void _wake(Canvas canvas, double t, double impact) {
    final fade = _smooth(ms, 165, 320) * (1 - _smooth(impact, 0, 170));
    final tail = math.max(0.0, t - .34 + .34 * _smooth(impact, 0, 180));
    final normal =
        Offset.fromDirection(course.tangent(t).direction + math.pi / 2);
    // Two tapered ribbons and suspended beads share the exact dive curve.
    for (final side in [-1.0, 1.0]) {
      final first = side > 0 ? tail : tail + (t - tail) * .27;
      final tip = course.point(t) + normal * (side * 4);
      final mid = (t + first) / 2;
      final drift = Offset.fromDirection(
        course.tangent(mid).direction + math.pi / 2,
        side,
      );
      final control = course.point(mid) * 2 - (course.point(first) + tip) * .5;
      final ribbon = Path()
        ..moveTo(tip.dx, tip.dy)
        ..quadraticBezierTo(
          control.dx + drift.dx * 17,
          control.dy + drift.dy * 17,
          course.point(first).dx,
          course.point(first).dy,
        )
        ..quadraticBezierTo(
          control.dx + drift.dx * 9,
          control.dy + drift.dy * 9,
          tip.dx,
          tip.dy,
        );
      _paint.color = (side > 0 ? _foam : _honey).withValues(alpha: fade * .63);
      canvas.drawPath(ribbon, _paint);
    }
    for (var i = 0; i < 15; i++) {
      final at = .055 + i * .061;
      final age = (t - at) / .43 + _unit(impact / 180);
      if (age <= 0 || age >= 1) continue;
      final k = math.sin(math.pi * age);
      final offset = Offset.fromDirection(
        course.tangent(at).direction + math.pi / 2,
        (i.isEven ? -1 : 1) * (6 + age * (17 + i % 4 * 6)),
      );
      final pos = course.point(at) + offset + Offset(0, 14 * age * age);
      if (i % 5 == 2) {
        _glint(canvas, pos, 5 * k * fade);
      } else {
        _paint.color =
            (i % 3 == 0 ? _honey : _foam).withValues(alpha: k * fade);
        canvas.drawCircle(pos, (1.4 + i % 3 * .6) * k, _paint);
      }
    }
  }

  void _surface(Canvas canvas, double impact) {
    final reach = course.entryWidth * .84;
    final charge = _smooth(impact, -185, 0);
    final flash = charge * (1 - _smooth(impact, 20, 300));
    final center = course.cover.center;
    if (flash > 0) {
      final bounds =
          Rect.fromCircle(center: center, radius: reach * (.5 + .5 * charge));
      canvas.drawOval(
        bounds,
        Paint()
          ..shader = RadialGradient(
            colors: [
              _cream.withValues(alpha: flash * .56),
              _honey.withValues(alpha: flash * .22),
              _honey.withValues(alpha: 0),
            ],
            stops: const [0, .45, 1],
          ).createShader(bounds),
      );
    }
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(-course.heading.dx * .42);
    _paint.style = PaintingStyle.stroke;
    for (var i = 0; i < 2; i++) {
      final t = _unit((impact - i * 82) / 410);
      if (t == 1 || (i == 1 && t == 0)) continue;
      final r =
          reach * ((1 - charge) * .26 + .14 + .9 * (1 - (1 - t) * (1 - t)));
      final oval =
          Rect.fromCenter(center: Offset.zero, width: 2 * r, height: r * .78);
      _paint
        ..strokeWidth = (i == 0 ? 3.6 : 2) * (1 - t)
        ..color =
            (i == 0 ? _cream : _honey).withValues(alpha: charge * (1 - t));
      canvas.drawArc(oval, -.1, math.pi * .94, false, _paint);
      canvas.drawArc(oval, math.pi + .1, math.pi * .79, false, _paint);
    }
    _paint.style = PaintingStyle.fill;
    canvas.restore();
  }

  void _splash(Canvas canvas, double impact) {
    final center = course.cover.center;
    final reach = course.entryWidth;
    final tilt = course.heading.dx;
    // Start as a single crown, then separate into ballistic droplets.
    for (var i = 0; i < 15; i++) {
      final t = _unit((impact - (i % 4) * 9) / (390 + i % 3 * 53));
      if (t == 0 || t == 1) continue;
      final angle = math.pi * (1.045 + i * .065);
      final v = Offset.fromDirection(angle, 1.53 + (i * 7 % 5) * .205);
      Offset at(double u) =>
          center +
          Offset(
                (v.dx - tilt * .45) * u * (1 - .46 * u),
                v.dy * u + 1.96 * u * u,
              ) *
              reach;
      final head = at(t);
      final tail = at(t * (.49 + .51 * _smooth(t, .08, .56)));
      final r = (i.isEven ? 3.9 : 2.35) * (1 - t * t);
      _paint
        ..color = (i % 3 == 1 ? _honey : _cream).withValues(alpha: 1 - t * t)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6 * r;
      canvas.drawLine(tail, head, _paint);
      _paint.style = PaintingStyle.fill;
      canvas.drawCircle(head, r, _paint);
      if (i % 4 == 1) {
        _glint(canvas, head + (head - center) * .28, 6 * math.sin(math.pi * t));
      }
    }
  }

  void _glint(Canvas canvas, Offset at, double r) {
    if (r < .25) return;
    final star = Path()..moveTo(0, -r);
    for (final tip in [
      Offset(.74 * r, 0),
      Offset(0, r),
      Offset(-.74 * r, 0),
      Offset(0, -r),
    ]) {
      star.quadraticBezierTo(0, 0, tip.dx, tip.dy);
    }
    _paint.color = _foam;
    canvas.drawPath(star.shift(at), _paint);
  }

  @override
  bool shouldRepaint(_OrcaDive oldDelegate) => this != oldDelegate;
}
