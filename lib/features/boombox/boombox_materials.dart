part of 'boombox_deck.dart';

void _ring(Canvas c, Offset p, double r, Color color, double width) {
  c.drawCircle(
    p,
    r,
    Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = width,
  );
}

void _disc(Canvas c, Offset p, double r, List<int> colors) {
  c.drawCircle(
    p,
    r,
    Paint()
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: colors.map(Color.new).toList(),
      ).createShader(Rect.fromCircle(center: p, radius: r)),
  );
}

void _steel(Canvas c, Offset p, double r) {
  c.drawCircle(
    p,
    r,
    Paint()
      ..shader = const SweepGradient(
        colors: [
          Color(0xff514850),
          Color(0xfff3cebc),
          Color(0xff897372),
          Color(0xff413e47),
          Color(0xffb3a4a0),
          Color(0xfffff4e7),
          Color(0xff97786e),
          Color(0xff3e3338),
          Color(0xfff6e7d8),
          Color(0xff5e5253),
          Color(0xffdfbfa5),
          Color(0xff514850),
        ],
      ).createShader(Rect.fromCircle(center: p, radius: r)),
  );
}

void _light(Canvas c, Offset p, double r, Color color, double intensity) {
  c.drawCircle(
    p,
    r,
    Paint()
      ..shader = RadialGradient(
        colors: [
          color.withValues(alpha: intensity.clamp(0.0, 1.0)),
          color.withAlpha(0),
        ],
      ).createShader(Rect.fromCircle(center: p, radius: r)),
  );
}

enum _Part { body, handle, top, lower, grille, door, board, contacts }

class _Hardware extends CustomPainter {
  const _Hardware(this.part, {this.grille = 0, this.door = 0, this.accent});
  final _Part part;
  final int grille, door;
  final Color? accent;
  static const _edge = [
    0xffffebce,
    0xff695456,
    0xffb79782,
    0xff423338,
    0xff21191e,
  ];
  static const _alloy = [
    0xffefd3b5,
    0xffa47e6e,
    0xffd5b497,
    0xff987467,
    0xffc39377,
  ];
  static const _dark = [
    0xff544e51,
    0xff27242a,
    0xff14141a,
    0xff26252b,
    0xff0a090d,
  ];
  @override
  void paint(Canvas c, Size s) {
    final w = s.width, h = s.height;
    final paint = Paint();
    final rng = math.Random(56);
    void line(
      double x,
      double y,
      double u,
      double v,
      Color color, [
      double stroke = 1,
    ]) {
      c.drawLine(
        Offset(x, y),
        Offset(u, v),
        paint
          ..color = color
          ..strokeWidth = stroke,
      );
    }

    void slab(
      double x,
      double y,
      double a,
      double b,
      double radius,
      List<int> colors, {
      bool brush = false,
      bool vertical = false,
    }) {
      final rect = Rect.fromLTWH(x, y, a, b);
      final face = RRect.fromRectAndRadius(rect, Radius.circular(radius));
      c.drawRRect(
        face,
        Paint()
          ..shader = LinearGradient(
            begin: vertical ? Alignment.centerLeft : Alignment.topCenter,
            end: vertical ? Alignment.centerRight : Alignment.bottomCenter,
            colors: colors.map(Color.new).toList(),
          ).createShader(rect),
      );
      if (brush) {
        c.save();
        c.clipRRect(face);
        for (double py = y; py < y + b; py += .42) {
          final start = x + a * rng.nextDouble();
          line(
            start - a * .55,
            py,
            start + a * .38,
            py,
            Color.fromARGB(rng.nextInt(34), 0, 0, 0),
            .32,
          );
          line(
            start,
            py + .2,
            start + .4 * a,
            py + .2,
            Color.fromARGB(rng.nextInt(42), 255, 255, 255),
            .34,
          );
        }
        c.restore();
      }
    }

    void bolt(double x, double y, [double r = 3.6]) {
      final p = Offset(x, y);
      _disc(c, p, r, [0xff170e13, 0xfffae5ce]);
      _steel(c, p, r * .75);
      final points = List<Offset>.generate(
        6,
        (i) => p + Offset.fromDirection(i * math.pi / 3 + .3, r * .43),
      );
      c.drawPath(Path()..addPolygon(points, true), paint..color = _black);
    }

    switch (part) {
      case _Part.handle:
        for (final x in [5.0, w - 18]) {
          slab(x, 16, 13, 26, 3, _edge, vertical: true);
          slab(x - 5, 34, 23, 8, 2, _dark);
        }
        slab(5, 13, w - 10, 12, 5, _edge);
        for (final x in [34.0, w - 51]) {
          slab(x, 11, 17, 17, 3, _dark);
          for (int i = 1; i < 5; i++) {
            line(x + 3 * i, 12, x + 3 * i, 27, Colors.white24, .7);
          }
        }
      case _Part.top:
      case _Part.body:
        slab(0, 0, w, h, 9, _dark);
        slab(2, 1, w - 4, h - 4, 8, _edge);
        slab(5, 3, w - 10, h - 8, 6, _alloy, brush: true);
        line(11, 3, w - 11, 3, _ivory, .65);
        for (final x in [9.0, w - 9]) {
          for (final y in [9.0, h - 11]) {
            bolt(x, y, 2.8);
          }
        }
        if (part == _Part.body) {
          for (final x in [63.0, w - 63]) {
            _disc(c, Offset(x, 65), 60, const [0xff21141c, 0xffead4bb]);
            _disc(c, Offset(x, 65), 58, const [0xff04040a, 0xff342632]);
          }
        }
      case _Part.lower:
        for (final x in [21.0, w - 63]) {
          slab(x, 73, 42, 12, 4, _dark);
        }
        slab(0, 0, w, h - 8, 6, _edge);
        slab(3, 2, w - 6, h - 13, 5, _alloy, brush: true);
        slab(7, 5, w - 14, h - 20, 4, _dark, brush: true);
        for (final x in [76.0, 144.0, 212.0, 280.0]) {
          line(x, 12, x, h - 24, Colors.black87);
          line(x + 1, 12, x + 1, h - 24, Colors.white24, .5);
        }
        for (final x in [12.0, w - 12]) {
          bolt(x, 11, 2.5);
          bolt(x, h - 22, 2.5);
        }
      case _Part.grille:
        final center = s.center(Offset.zero);
        _ring(c, center, 57, const Color(0xff100e12), 3.6);
        _ring(c, center, 55.6, const Color(0xffd9bfb0), 1.2);
        if (grille == 1) return;
        if (grille == 2) {
          for (final y in [-31.0, -24.0, 24.0, 31.0]) {
            final span = math.sqrt(54 * 54 - y * y);
            slab(center.dx - span, center.dy + y - 2, 2 * span, 4, 2, _dark);
            line(
              center.dx - span,
              center.dy + y - 1,
              center.dx + span,
              center.dy + y - 1,
              Colors.white38,
              .65,
            );
          }
          return;
        }
        // The dust cap and moving ribs remain visible through the guard.
        c.save();
        c.translate(59, 59);
        c.clipPath(
          Path()
            ..addOval(Rect.fromCircle(center: Offset.zero, radius: 51))
            ..addOval(Rect.fromCircle(center: Offset.zero, radius: 36))
            ..fillType = PathFillType.evenOdd,
        );
        for (final angle in [.64, -.64]) {
          c.save();
          c.rotate(angle);
          for (double y = -51; y <= 51; y += 3.6) {
            final x = math.sqrt(51 * 51 - y * y);
            line(-x, y, x, y, Colors.black38, .52);
            line(-x, y + .44, x, y + .44, Colors.white12, .34);
          }
          c.restore();
        }
        c.restore();
        _ring(c, center, 36, Colors.black45, .8);
        _ring(c, center, 36.6, Colors.white24, .4);
        for (int i = 0; i < 8; i++) {
          final p = center + Offset.fromDirection(math.pi * i / 4, 56);
          bolt(p.dx, p.dy, 2.4);
        }
      case _Part.door:
        final window =
            RRect.fromLTRBR(8, 32, w - 8, 60, const Radius.circular(4));
        final path = Path()
          ..addRRect(
            RRect.fromRectAndRadius(
              Offset.zero & s,
              const Radius.circular(5),
            ),
          )
          ..addRRect(window)
          ..fillType = PathFillType.evenOdd;
        final glass =
            RRect.fromLTRBR(4, 3, w - 4, 30, const Radius.circular(3));
        if (door != 0) path.addRRect(glass);
        c.save();
        c.clipPath(path);
        slab(0, 0, w, h, 5, _edge);
        slab(1, 1, w - 2, h - 2, 4, _dark, brush: true);
        slab(6, 30, w - 12, 32, 4, [0xff5f2a19, 0xffff6930, 0xff9a3118]);
        c.restore();
        if (door != 0) {
          c.drawRRect(
            glass,
            Paint()..color = door == 1 ? Colors.black54 : Colors.white10,
          );
        }
        if (accent != null) {
          c.drawRRect(
            window.inflate(1),
            Paint()
              ..color = accent!
              ..style = PaintingStyle.stroke
              ..strokeWidth = 2,
          );
        }
        c.drawRRect(
          window,
          Paint()
            ..shader = const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Colors.white24,
                Colors.transparent,
                Colors.white12,
                Colors.transparent,
              ],
              stops: [
                0,
                .38,
                .39,
                .8,
              ],
            ).createShader(window.outerRect),
        );
        for (final x in [7.0, w - 19]) {
          slab(x, h - 3, 12, 4, 1, _edge);
        }
        bolt(7, 7, 2.3);
        bolt(w - 7, 7, 2.3);
      case _Part.board:
        slab(0, 0, w, h, 8, [0xff997242, 0xfff3bc74, 0xff49301e]);
        slab(
          2,
          2,
          w - 4,
          h - 4,
          7,
          [0xff142120, 0xff2c413a, 0xff101d1c],
          brush: true,
        );
        for (int side = 0; side < 2; side++) {
          c.save();
          if (side == 1) {
            c.translate(w, 0);
            c.scale(-1, 1);
          }
          for (int i = 0; i < 13; i++) {
            final y = 40.0 + 6 * i;
            final via = 9.0 + 3 * (i % 4);
            final p = Path()
              ..moveTo(via, y)
              ..lineTo(89 + i * 2.0, y)
              ..relativeLineTo(16, -16)
              ..lineTo(165, y - 16);
            c.drawPath(
              p,
              Paint()
                ..color = const Color(0xffdba856)
                ..style = PaintingStyle.stroke
                ..strokeWidth = .85,
            );
            _ring(c, Offset(via, y), 1.3, const Color(0xffffda8a), 1);
          }
          for (int i = 0; i < 25; i++) {
            slab(
              108 + i * 5,
              126,
              3,
              16,
              1,
              [0xff875122, 0xffffdc74, 0xffb67939],
            );
          }
          for (final x in [41.0, 74.0]) {
            slab(
              x - 12,
              43,
              24,
              68,
              9,
              [0xff85817c, 0xff423026, 0xff251515, 0xffa48e70],
              vertical: true,
            );
            slab(x - 10, 46, 20, 54, 8, [0xff381b15, 0xff9b4022, 0xff1a1110]);
            for (int j = 0; j < 4; j++) {
              line(x - 6 + j * 4, 53, x - 6 + j * 4, 94, _fire, 1.4);
            }
            for (int j = 0; j < 7; j++) {
              line(x - 8, 59 + j * 4, x + 8, 59 + j * 4, Colors.black54, .9);
            }
            _light(c, Offset(x, 77), 33, const Color(0xffff6925), .93);
            line(x - 8, 53, x - 8, 94, Colors.white60, 1.5);
            slab(x - 14, 99, 28, 13, 2, _edge);
          }
          for (int j = 0; j < 3; j++) {
            final p = Offset(105, 57 + j * 23);
            _disc(c, p, 10, _dark);
            _steel(c, p, 7.5);
            line(100, p.dy, 110, p.dy, Colors.black54);
            line(105, p.dy - 5, 105, p.dy + 5, Colors.black54);
          }
          bolt(9, 48);
          c.restore();
        }
        for (int j = 0; j < 19; j++) {
          slab(127 + j * 4.5, 49, 2.6, 70, 0, _edge);
        }
        slab(122, 54, 94, 60, 3, _dark);
        for (int j = 0; j < 18; j++) {
          slab(126 + j * 4.8, 56, 2.4, 56, 1, _dark, vertical: true);
        }
      case _Part.contacts:
        for (int i = 0; i < 3; i++) {
          final x = 18.0 + 36 * i;
          slab(x - 13, 4, 26, 30, 3, _dark);
          _steel(c, Offset(x, 19), 9);
          _disc(c, Offset(x, 19), 7, _dark);
          _ring(c, Offset(x, 19), 5.6, const Color(0xffc4825b), 1.4);
          _disc(c, Offset(x, 19), 3.5, _edge);
          for (final y in [7.0, 31.0]) {
            bolt(x + 9, y, 1.6);
          }
        }
    }
  }

  @override
  bool shouldRepaint(_Hardware old) =>
      part != old.part ||
      grille != old.grille ||
      door != old.door ||
      accent != old.accent;
}

// The polished ring is fixed to the cabinet. Keep the sweep gradient out
// of the signal-driven painter without changing the cone's local coordinates.
class _DriverRim extends CustomPainter {
  const _DriverRim();

  @override
  void paint(Canvas canvas, Size size) =>
      _steel(canvas, size.center(Offset.zero), 58);

  @override
  bool shouldRepaint(_DriverRim oldDelegate) => false;
}

class _Speaker extends CustomPainter {
  _Speaker(
    this.signal,
    this.mark,
    this.shader,
    this.channel,
    this.show,
    this.accent,
    this.explosion,
  ) : super(repaint: Listenable.merge([signal, explosion]));
  final BassExplosion? explosion;
  final _Signal signal;
  final PictureInfo? mark;
  final ui.FragmentShader? shader;
  final int channel;
  final LightShow show;
  final Color accent;
  @override
  void paint(Canvas c, Size s) {
    final o = s.center(Offset.zero);
    final motion = signal.drivers[channel];
    final punch = explosion?.punch ?? 0;
    final travel = (motion.travel + punch * .85).clamp(-.16, 1.78);
    final glow = motion.light;
    final lamp = switch (show) {
      LightShow.neon => _neon(signal.seconds * .13 + channel * .5),
      LightShow.spectrum => channel == 0 ? _fire : _ice,
      _ => accent,
    };
    final surface = shader;
    if (surface != null) {
      surface
        ..setFloat(0, travel)
        ..setFloat(1, glow)
        ..setFloat(2, lamp.r)
        ..setFloat(3, lamp.g)
        ..setFloat(4, lamp.b);
      c.drawCircle(o, 54.8, Paint()..shader = surface);
    } else {
      _canvasCone(c, o, travel, glow, lamp);
    }

    final logo = mark;
    if (logo != null) {
      c.save();
      c.translate(o.dx, o.dy);
      final scale = (18.5 + 6.5 * travel) / logo.size.width;
      c.scale(scale);
      c.translate(-logo.size.width * .5, -logo.size.height * .5);
      c.drawPicture(logo.picture);
      c.restore();
    }
  }

  // The same suspension and cap radii are used by the fallback renderer.
  void _canvasCone(Canvas c, Offset o, double travel, double glow, Color lamp) {
    final cap = 15.2 + 5.2 * travel;
    final lip = 38.2 + 4.6 * travel;
    final hot = Color.lerp(lamp, _ivory, glow * .45)!;
    _disc(c, o, 54.8, const [0xff211e22, 0xff050306, 0xff392322]);
    _ring(c, o, 50.8, hot, 1.6 + glow);
    _disc(c, o, 48.5, const [0xff615755, 0xff17151d, 0xff07070a, 0xff483932]);
    _disc(c, o, lip, const [0xff121119, 0xff3c3339, 0xff1b171d, 0xff695046]);
    for (int i = 0; i < 8; i++) {
      final r = cap + (lip - cap) * (i + 1) / 8;
      _ring(c, o, r, Colors.black54, 1.1);
      _ring(c, o, r - .82, Colors.white24, .55);
    }
    _light(c, o, lip, lamp, .18 + glow * .53);
    _disc(c, o, cap, const [0xff695856, 0xff201e26, 0xff0b0910, 0xff43323a]);
    _ring(c, o, cap, hot, 1.5);
    _ring(c, o, cap - 1.7, _ivory, .48);
  }

  @override
  bool shouldRepaint(_Speaker old) =>
      old.signal != signal ||
      old.mark != mark ||
      old.shader != shader ||
      old.channel != channel ||
      old.explosion != explosion ||
      old.show != show ||
      old.accent != accent;
}

class _Reels extends CustomPainter {
  _Reels(
    this.signal,
    this.position,
    this.duration,
    this.scrub,
    this.elapsed,
    this.total,
  ) : super(repaint: Listenable.merge([signal, position]));
  final _Signal signal;
  final ValueListenable<Duration>? position;
  final Duration duration;
  final double? scrub;
  final int elapsed, total;
  @override
  void paint(Canvas c, Size s) {
    final o = s.center(Offset.zero);
    c.drawRRect(
      RRect.fromRectAndRadius(Offset.zero & s, const Radius.circular(3)),
      Paint()..color = _black,
    );
    final length = total > 0 ? total * 1000 : duration.inMilliseconds;
    final progress = length <= 0
        ? .5
        : ((elapsed * 1000 + (scrub ?? position?.value.inMilliseconds ?? 0)) /
                length)
            .clamp(0.0, 1.0);
    for (int i = 0; i < 2; i++) {
      final p = Offset(i == 0 ? 15 : s.width - 15, o.dy);
      final r = math.sqrt(49 + 107 * (i == 0 ? 1 - progress : progress));
      _steel(c, p, r);
      c.drawCircle(p, r - .65, Paint()..color = const Color(0xff573639));
      _disc(c, p, 6.5, const [0xfffbe6c5, 0xff9b8581]);
      for (int j = 0; j < 6; j++) {
        c.drawCircle(
          p +
              Offset.fromDirection(
                j * math.pi / 3 +
                    signal.seconds * (i == 0 ? 2.2 : 3.1) +
                    progress * math.pi * 2,
                4,
              ),
          1.55,
          Paint()..color = _black,
        );
      }
      c.drawCircle(p, 2, Paint()..color = _black);
    }
    for (int i = 0; i < 7; i++) {
      final x = o.dx - 11 + i * 3.7;
      c.drawLine(
        Offset(x, 9),
        Offset(x, 17),
        Paint()
          ..color = Color.lerp(_acid, _fire, i / 6)!
          ..strokeWidth = 2,
      );
    }
  }

  @override
  bool shouldRepaint(_Reels old) =>
      signal != old.signal ||
      position != old.position ||
      elapsed != old.elapsed ||
      total != old.total ||
      duration != old.duration ||
      scrub != old.scrub;
}

class _Plate extends CustomPainter {
  // The metal finish is static. Only the two small speaker layers animate.
  _Plate(this.shader);
  final ui.FragmentShader shader;
  @override
  void paint(Canvas c, Size size) {
    shader
      ..setFloat(0, size.width)
      ..setFloat(1, size.height)
      ..setFloat(2, .22)
      ..setFloat(3, 0);
    c.drawRRect(
      RRect.fromRectAndRadius(
        (Offset.zero & size).deflate(5),
        const Radius.circular(6),
      ),
      Paint()..shader = shader,
    );
  }

  @override
  bool shouldRepaint(_Plate old) => shader != old.shader;
}
