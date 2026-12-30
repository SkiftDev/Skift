part of 'boombox_deck.dart';

abstract class _RigPaint extends CustomPainter {
  const _RigPaint(this.shot);
  final _Shot shot;
  @override
  bool shouldRepaint(covariant _RigPaint oldDelegate) =>
      oldDelegate.shot != shot;
}

class _Studio extends _RigPaint {
  const _Studio(super.shot);
  @override
  void paint(Canvas c, Size size) {
    final t = shot.t;
    final a = shot.dark;
    final bounds = Offset.zero & size;
    c.drawRect(
      bounds,
      Paint()..color = const Color(0xff09070e).withValues(alpha: a),
    );
    final width = size.shortestSide;
    _light(
      c,
      Offset(size.width * (.4 + .29 * math.cos(.84 * t)), size.height * .42),
      width * 1.14,
      const Color(0xff922536),
      a * .6,
    );
    _light(
      c,
      Offset(size.width * .83, size.height * .67),
      width * .76,
      const Color(0xff5f3152),
      a * .42,
    );
    // Hard grazing strip lights reflected off the work surface.
    c.save();
    c.translate(size.width * .5, size.height * .5);
    c.rotate(-.31 + .08 * math.sin(t));
    for (final sign in [-1, 1]) {
      final r = Rect.fromCenter(
        center: Offset(sign * width * (.53 + .13 * math.cos(t)), 0),
        width: width * .54,
        height: size.longestSide * 1.5,
      );
      const red = Color(0xffed4523);
      c.drawRect(
        r,
        Paint()
          ..shader = LinearGradient(
            colors: [
              red.withAlpha(0),
              red.withValues(alpha: a * .16),
              red.withAlpha(0),
            ],
            stops: const [
              0,
              .66,
              1,
            ],
          ).createShader(r),
      );
    }
    c.restore();
    c.drawRect(
      bounds,
      Paint()
        ..shader = RadialGradient(
          radius: .99,
          colors: [
            Colors.transparent,
            Colors.black.withValues(alpha: a * .86),
          ],
        ).createShader(bounds),
    );
  }
}

/// Sidewalls are projected from each face's local coordinates. This keeps the
/// gold edge, gaskets and voice coils attached through both lens changes.
class _Edges extends _RigPaint {
  const _Edges(super.shot, this.unit);
  final _Unit unit;
  @override
  void paint(Canvas c, Size size) {
    final u = unit;
    final depth = u.thickness * shot.dark;
    if (depth < .1 ||
        u == _Unit.handle ||
        (u == _Unit.board && shot.reveal == 0)) {
      return;
    }
    final rect = Offset.zero & u.home.size;
    final front = shot.matrices[u]!;
    final paint = Paint();
    if (u.driver || u.grille) {
      void disc(double z, double radius, List<int> shades) {
        c.save();
        c.transform((front.clone()..translateByDouble(0, 0, -z, 1)).storage);
        _disc(c, rect.center, radius, shades);
        c.restore();
      }

      if (u.driver) {
        final d = u.phase(shot.t) +
            .84 *
                _interval(shot.t, 1.08, 1.61) *
                (1 - _interval(shot.t, 1.75, 2.39));
        // Ferrite block, vented basket, then winding and gasket.
        disc(depth + 40 * d, 32, const [0xffd3b8a7, 0xff3b3441, 0xff120f16]);
        disc(depth + 34 * d, 35, const [0xff786562, 0xff1b151b, 0xff79625c]);
        for (int i = 17; i >= 0; i--) {
          disc(
            depth + i * 1.8 * d,
            27,
            const [0xffffc17b, 0xffaf3614, 0xff753017],
          );
          disc(
            depth + (i * 1.8 - .95) * d,
            27,
            const [0xff893916, 0xffd46f32, 0xff391216],
          );
        }
        for (int i = 0; i < 12; i++) {
          final a = i * math.pi / 6;
          final p = shot.at(
            u,
            rect.center + Offset.fromDirection(a, 31),
            -depth - 34 * d,
          );
          final q = shot.at(
            u,
            rect.center + Offset.fromDirection(a, 53),
            -depth * .32,
          );
          c.drawLine(
            p,
            q,
            paint
              ..color = _black
              ..strokeWidth = 6,
          );
          c.drawLine(
            p,
            q,
            paint
              ..color = const Color(0xff725955)
              ..strokeWidth = 2,
          );
        }
        disc(depth * .57, 54, const [0xff75645c, 0xff292432, 0xff170e19]);
      }
      if (u.grille) {
        c.save();
        c.transform(
          (front.clone()..translateByDouble(0, 0, -depth, 1)).storage,
        );
        _ring(c, rect.center, 56, _black, 4);
        _ring(c, rect.center, 57.3, const Color(0xffbb8565), 1);
        c.restore();
      } else {
        disc(depth * .37, 57, const [0xffd49a77, 0xff66575c, 0xff372029]);
        disc(depth * .25, 58, const [0xff31292e, 0xff0b0810, 0xff463035]);
      }
      return;
    }
    if (u == _Unit.plate) {
      c.save();
      c.transform(front.storage);
      for (final x in [63.0, 293.0]) {
        final p = Offset(x, 65);
        _ring(c, p, 50.2, const Color(0xff231920), 5);
        _ring(c, p, 48.2, const Color(0xffbd8c6a), .9);
        _ring(c, p, 49.4, const Color(0xff946a50), .6);
        for (int i = 0; i < 8; i++) {
          final mount = p + Offset.fromDirection(math.pi * i / 4, 48);
          _steel(c, mount, 2.95);
          c.drawCircle(mount, 1.85, Paint()..color = _black);
        }
      }
      for (final r in [
        const Rect.fromLTRB(132, 16, 224, 75),
        const Rect.fromLTRB(131, 93, 225, 116),
      ]) {
        final bevel = RRect.fromRectAndRadius(r, const Radius.circular(5));
        c.drawRRect(
          bevel,
          Paint()
            ..color = _black
            ..style = PaintingStyle.stroke
            ..strokeWidth = 5,
        );
        c.drawRRect(
          bevel.deflate(1),
          Paint()
            ..color = const Color(0xffbb8f7a)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1,
        );
      }
      c.restore();
    }
    final corners = [
      rect.topLeft,
      rect.topRight,
      rect.bottomRight,
      rect.bottomLeft,
    ];
    final inset = u == _Unit.rack ? 5.0 : 2.0;
    final near = [
      for (final p in corners)
        shot.at(u, Offset.lerp(p, rect.center, inset / rect.height)!),
    ];
    final far = [
      for (final p in corners)
        shot.at(u, Offset.lerp(p, rect.center, inset / rect.height)!, -depth),
    ];
    final opacity = u == _Unit.board ? shot.reveal : 1.0;
    for (int i = 0; i < 4; i++) {
      final j = (i + 1) % 4;
      final a = near[i], b = near[j], d = far[i], e = far[j];
      final edge = b - a, offset = d - a;
      if (edge.dx * offset.dy - edge.dy * offset.dx >= 0) continue;
      final side = Path()..addPolygon([a, b, e, d], true);
      final warm = u == _Unit.plate || u == _Unit.meter;
      final base = warm ? const Color(0xffb38468) : const Color(0xff51404a);
      final highlight = warm ? _ivory : const Color(0xff957d73);
      c.drawPath(
        side,
        Paint()
          ..shader = ui.Gradient.linear(a, d, [
            highlight.withValues(alpha: opacity),
            base.withValues(alpha: opacity),
            const Color(0xff20151e).withValues(alpha: opacity),
            base.withValues(alpha: opacity * .85),
            _black.withValues(alpha: opacity),
          ], const [
            0,
            .09,
            .68,
            .81,
            1,
          ]),
      );
      if ((d - a).distance > 6 && edge.distance > 34 && u != _Unit.board) {
        final steps = math.min(44, (edge.distance / 6).floor());
        for (int k = 2; k < steps - 1; k++) {
          final p = Offset.lerp(a, b, k / steps)!;
          final q = Offset.lerp(d, e, k / steps)!;
          c.drawLine(
            Offset.lerp(p, q, .24)!,
            Offset.lerp(p, q, .65)!,
            paint
              ..color = Colors.black54
              ..strokeWidth = 1.65,
          );
        }
      }
    }
  }
}

class _Traces extends _RigPaint {
  const _Traces(super.shot, this.signal);
  final _Signal signal;
  @override
  void paint(Canvas c, Size size) {
    final a = shot.reveal;
    if (a <= 0) return;
    final t = shot.t;
    final brush = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    for (int side = 0; side < 2; side++) {
      final sign = side == 0 ? -1 : 1;
      final driver = side == 0 ? _Unit.left : _Unit.right;
      for (int i = 0; i < 3; i++) {
        final from =
            shot.at(_Unit.board, Offset(169 + sign * (132 + i * 5), 116));
        final to = shot.at(driver, Offset(59 + sign * (22 + i * 4), 44), -48);
        final mid = Offset.lerp(from, to, .5)!;
        final dx = sign * (27 + i * 7) * size.shortestSide / 390;
        final path = Path()
          ..moveTo(from.dx, from.dy)
          ..cubicTo(from.dx + dx, mid.dy, to.dx + dx, mid.dy, to.dx, to.dy);
        for (final stroke in [
          (5.0, _black),
          (3.5, const Color(0xffbd4620)),
          (1.2, const Color(0xffffbc70)),
        ]) {
          c.drawPath(
            path,
            brush
              ..strokeWidth = stroke.$1
              ..color = stroke.$2.withValues(alpha: a),
          );
        }
      }
    }
    c.save();
    c.transform(shot.matrices[_Unit.board]!.storage);
    for (int side = 0; side < 2; side++) {
      c.save();
      if (side == 1) {
        c.translate(338, 0);
        c.scale(-1, 1);
      }
      final pulse = _interval(t, 2.21, 2.78) * (1 - _interval(t, 5.64, 6.01));
      for (final x in [41.0, 74.0]) {
        _light(
          c,
          Offset(x, 77),
          54,
          _fire,
          a * (.17 + .37 * pulse + .13 * signal.bass),
        );
        _light(c, Offset(x, 78), 17, _ivory, a * pulse * .35);
      }
      // Charged traces follow physical PCB lanes, never crossing the tubes.
      for (int i = 0; i < 8; i++) {
        final q = ((t - 2.35) * 1.7 - i * .109).clamp(0.0, 1.0);
        final y = 14 + i * 2.1;
        final start = Offset(20 + i * 8, y);
        final end = Offset(143 + i * 2.5, y);
        c.drawLine(
          start,
          end,
          brush
            ..color = const Color(0xffa57947).withValues(alpha: a)
            ..strokeWidth = .75,
        );
        final p = Offset.lerp(start, end, q)!;
        c.drawLine(
          start,
          p,
          brush
            ..color = _acid.withValues(alpha: a * pulse * .88)
            ..strokeWidth = .85,
        );
        if (q > 0 && q < 1) _light(c, p, 6, _acid, a);
        _ring(c, start, 1.2, _ivory.withValues(alpha: a), .6);
      }
      c.restore();
    }
    final chip = RRect.fromLTRBR(135, 69, 203, 96, const Radius.circular(2));
    c.drawRRect(chip, Paint()..color = _black.withValues(alpha: a));
    if (a > .97) {
      signal.lettering(c, 'DSP   /   01', 169, 77, 7, _ivory);
      signal.lettering(
        c,
        signal.hz == 0 ? 'STANDBY' : '${signal.hz} Hz',
        169,
        88,
        6.5,
        _acid,
      );
    }
    c.restore();
  }
}

class _Locks extends _RigPaint {
  const _Locks(super.shot);
  @override
  void paint(Canvas c, Size size) {
    final t = shot.t;
    final short = size.shortestSide;
    for (final left in [true, false]) {
      final grille = left ? _Unit.leftMesh : _Unit.rightMesh;
      final s = left ? -1 : 1;
      for (int i = 0; i < 4; i++) {
        final lag = .041 * i + (left ? 0 : .08);
        final out = _interval(t, .35 + lag, .90 + lag);
        final back = _interval(t, 6.54 + lag, 7.09 + lag);
        final d = out * (1 - back);
        if (d <= 0) continue;
        final angle = math.pi * (.25 + i * .5);
        final base = const Offset(59, 59) + Offset.fromDirection(angle, 56);
        final apex = math.sin(d * math.pi);
        final p = shot.at(grille, base, 8 * d + 45 * apex);
        final spread = shot.at(
          grille,
          const Offset(59, 59) + Offset.fromDirection(angle, 56 + 17 * d),
          8 * d + 45 * apex,
        );
        final end = spread + Offset.fromDirection(angle, short * .13 * apex);
        final length =
            (shot.at(grille, base, 0) - p) * .36 + Offset(3.0 * s, 6) * d;
        final pen = Paint()..strokeCap = StrokeCap.round;
        c.drawLine(
          end + length,
          end,
          pen
            ..color = _black
            ..strokeWidth = 5 * d,
        );
        c.drawLine(
          end + length,
          end,
          pen
            ..color = const Color(0xffe5af88)
            ..strokeWidth = 3 * d,
        );
        for (int j = 0; j < 6; j++) {
          final point = end + length * (j / 6);
          c.drawLine(
            point - const Offset(1.6, 0),
            point + const Offset(1.6, 0),
            pen
              ..color = Colors.black54
              ..strokeWidth = .8 * d,
          );
        }
        c.save();
        c.translate(end.dx, end.dy);
        c.rotate(s * 12.56 * (out + back));
        final radius =
            math.min(8.0, short / 90) * (1 + .9 * math.sin(math.pi * d)) * d;
        _steel(c, Offset.zero, radius);
        c.drawPath(
          Path()
            ..addPolygon(
              [
                for (int j = 0; j < 6; j++)
                  Offset.fromDirection(math.pi * j / 3, radius * .54),
              ],
              true,
            ),
          Paint()..color = _black,
        );
        c.restore();
      }
    }
    // Two moving softbox reflections, on the metal only.
    if (shot.reduced) return;
    for (final u in [_Unit.meter, _Unit.plate, _Unit.rack]) {
      final progress =
          t < 4 ? _interval(t, .15, .98) : _interval(t, 6.60, 7.52);
      if (progress == 0 || progress == 1) continue;
      c.save();
      c.transform(shot.matrices[u]!.storage);
      final rect = Offset.zero & u.home.size;
      if (u == _Unit.plate) c.clipPath(const _Holes().getClip(rect.size));
      if (u == _Unit.rack || u == _Unit.meter) {
        c.clipPath(
          Path()
            ..addRect(rect)
            ..addRect(rect.deflate(8))
            ..fillType = PathFillType.evenOdd,
        );
      }
      final x = progress * 590 - 120;
      c.drawRect(
        rect,
        Paint()
          ..shader =
              ui.Gradient.linear(Offset(x - 70, 0), Offset(x + 40, 40), const [
            Colors.transparent,
            Colors.white38,
            Colors.white12,
            Colors.transparent,
          ], const [
            0,
            .45,
            .53,
            1,
          ]),
      );
      c.restore();
    }
  }
}

class _Caption extends _RigPaint {
  const _Caption(super.shot, this.progress, this.signal);
  final double progress;
  final _Signal signal;
  @override
  void paint(Canvas c, Size size) {
    if (shot.dark < .95) return;
    final t = shot.t;
    final index = t < 1.83
        ? 0
        : t < 3.86
            ? 1
            : t < 5.83
                ? 2
                : 3;
    final title = shot.reduced
        ? 'BOOMBOX  /  01'
        : const [
            'DRIVER ASSEMBLY',
            'SIGNAL PATH',
            'EXPLODED VIEW',
            'REASSEMBLY',
          ][index];
    final width = size.width;
    final shade = Rect.fromLTWH(-22, -24, width + 44, 110);
    c.drawRect(
      shade,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Colors.transparent,
            Color(0xe509070e),
            Color(0xff09070e),
          ],
        ).createShader(shade),
    );
    final paint = Paint()..strokeWidth = 1;
    final y = size.height - 6;
    c.drawLine(Offset(0, y), Offset(width, y), paint..color = Colors.white24);
    c.drawLine(
      Offset(0, y),
      Offset(progress * width, y),
      paint
        ..color = _acid
        ..strokeWidth = 1.65,
    );
    if (!shot.reduced) {
      signal.lettering(c, '0${index + 1}   /   04', 26, 12, 9, _acid);
      signal.lettering(
        c,
        '${((_length - t) * 10).ceil() / 10} s',
        width - 17,
        12,
        9,
        _ivory,
      );
    }
    signal.lettering(c, title, width / 2, 12, 10, _ivory);
  }
}
