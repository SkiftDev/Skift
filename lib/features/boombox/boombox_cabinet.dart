part of 'boombox_deck.dart';

class _CabinetFinish {
  _CabinetFinish(this.index, this.blackout);
  final int index;
  final bool blackout;
  Color get metal => blackout
      ? const Color(0xff25232a)
      : DeckLook.tints[index] ?? const Color(0xffd9a989);
  Color get bright => Color.lerp(metal, Colors.white, blackout ? .09 : .68)!;
  Color get dark => Color.lerp(metal, _black, .62)!;
  Color get shell =>
      Color.lerp(const Color(0xff26252b), metal, blackout ? 0 : .10)!;
}

void _band(
  Canvas c,
  Rect rect,
  double radius,
  List<Color> colors, {
  bool across = false,
}) {
  c.drawRRect(
    RRect.fromRectAndRadius(rect, Radius.circular(radius)),
    Paint()
      ..shader = LinearGradient(
        begin: across ? Alignment.centerLeft : Alignment.topCenter,
        end: across ? Alignment.centerRight : Alignment.bottomCenter,
        colors: colors,
      ).createShader(rect),
  );
}

void _fastener(Canvas c, Offset point, double radius) {
  _disc(c, point, radius, const [0xff050408, 0xff9a9190]);
  _steel(c, point, radius * .74);
  final path = Path()
    ..addPolygon(
      [
        for (var i = 0; i < 6; i++)
          point + Offset.fromDirection(math.pi * i / 3 + .28, radius * .43),
      ],
      true,
    );
  c.drawPath(path, Paint()..color = _black);
}

/// The top, handle, and feet bridge the two broad faces. The bar and posts
/// have round sections, so they keep their thickness even when seen end-on.
class _CabinetFrame extends CustomPainter {
  const _CabinetFrame(this.v, this.f);
  final _CabinetView v;
  final _CabinetFinish f;

  @override
  void paint(Canvas c, Size size) {
    final turn = math.sin(v.yaw).abs();
    final brush = Paint();
    Offset point(double x, double y, double z) => MatrixUtils.transformPoint(
          v.camera.clone()..translateByDouble(0, 0, z, 1),
          Offset(x, y),
        );
    c.save();
    c.translate(180, 309 - 9 * turn);
    c.scale(174 - 95 * turn * turn, 9);
    c.drawOval(
      const Rect.fromLTRB(-1, -1, 1, 1),
      Paint()
        ..shader = ui.Gradient.radial(
          Offset.zero,
          1,
          [
            Colors.black.withValues(alpha: .55 * turn),
            Colors.transparent,
          ],
        ),
    );
    c.restore();
    for (final x in [-136.0, 136.0]) {
      for (final z in [-36.0, if (!v.front) 36.0]) {
        final foot = point(x, 152, z);
        _band(
          c,
          Rect.fromCenter(center: foot, width: 42 - 25 * turn, height: 12),
          4,
          const [Color(0xff403941), _black, Color(0xff211d21)],
        );
      }
    }
    // Inset backing behind the rounded corners and panel joints.
    for (final matrix in [if (v.front) v.face, if (v.back) v.rear]) {
      c.save();
      c.transform(matrix.storage);
      c.drawRRect(
        RRect.fromLTRBR(3, 42, 357, 309, const Radius.circular(8)),
        brush..color = f.dark,
      );
      c.restore();
    }
    if (v.top) {
      final lid = v.camera.clone()
        ..translateByDouble(-178, -119, -51, 1)
        ..rotateX(math.pi / 2);
      c.save();
      c.transform(lid.storage);
      _band(
        c,
        const Rect.fromLTWH(0, 0, 356, 102),
        3,
        [f.dark, f.metal, f.bright, f.metal, f.dark],
      );
      _band(
        c,
        const Rect.fromLTWH(5, 7, 346, 88),
        4,
        [f.shell, _black, f.shell],
      );
      for (var i = 0; i < 28; i++) {
        final r = Rect.fromLTWH(82 + i * 7, 21, 4, 57);
        _band(
          c,
          r,
          2,
          const [Colors.black, Color(0xff16141a), Colors.white24],
          across: true,
        );
      }
      c.restore();
    }
    if (v.front && turn < .65) return;
    final steel = [f.bright, f.metal, f.dark, _black, f.metal];
    void rod(Offset a, Offset b, double radius, List<Color> colors) {
      final d = b - a;
      c.save();
      c.translate(a.dx, a.dy);
      c.rotate(d.direction);
      _band(
        c,
        Rect.fromLTRB(-radius, -radius, d.distance + radius, radius),
        radius,
        colors,
      );
      c.restore();
    }

    for (final x in [-142.0, 142.0]) {
      rod(point(x, -139, 0), point(x, -119, 0), 6.5, steel);
      rod(point(x, -123, -5), point(x, -123, 5), 5, [f.dark, _black]);
    }
    rod(point(-142, -140, 0), point(142, -140, 0), 6.4, steel);
    rod(point(-97, -140, 0), point(97, -140, 0), 12, [
      const Color(0xff50484a),
      const Color(0xff201e24),
      _black,
      const Color(0xff332c30),
    ]);
    if (v.back) {
      for (var i = -15; i <= 15; i++) {
        final x = i * 6.0;
        rod(
          point(x, -149, -10),
          point(x, -131, -10),
          .8,
          const [Colors.black87, Colors.white24],
        );
      }
      for (final x in [-102.0, 102.0]) {
        rod(point(x, -149, -9), point(x, -131, -9), 2.2, steel);
      }
    }
  }

  @override
  bool shouldRepaint(_CabinetFrame old) => old.v.yaw != v.yaw || old.f != f;
}

class _SidePanel extends CustomPainter {
  const _SidePanel(this.f, this.side);
  final _CabinetFinish f;
  final double side;

  @override
  void paint(Canvas c, Size size) {
    if (side < 0) {
      c.translate(102, 0);
      c.scale(-1, 1);
    }
    _band(
      c,
      Offset.zero & size,
      4,
      [f.bright, f.metal, f.dark, f.metal, f.dark, f.bright],
      across: true,
    );
    _band(
      c,
      const Rect.fromLTRB(9, 1, 96, 268),
      4,
      [f.dark, f.shell, _black, f.shell, _black],
      across: true,
    );
    _band(
      c,
      const Rect.fromLTRB(13, 6, 92, 263),
      5,
      [f.shell, _black, f.shell],
    );
    for (final y in [16.0, 252.0]) {
      for (final x in [22.0, 83.0]) {
        _fastener(c, Offset(x, y), 3.4);
      }
    }
    // Recessed handhold under the shoulder of the case.
    _band(
      c,
      const Rect.fromLTRB(21, 31, 84, 82),
      10,
      [_black, f.dark, f.metal],
    );
    _band(
      c,
      const Rect.fromLTRB(23, 32, 82, 80),
      9,
      [Colors.black, _black, f.shell],
    );
    _band(c, const Rect.fromLTRB(23, 33, 82, 49), 5, [f.metal, f.dark, _black]);
    for (var i = 0; i < 17; i++) {
      final r = Rect.fromLTWH(24, 103 + i * 8, 57, 5);
      _band(c, r, 2, [Colors.black, _black, f.dark, Colors.white24]);
    }
    for (final y in [64.0, 191.0]) {
      c.drawLine(Offset(0, y), Offset(9, y), Paint()..color = _black);
    }
  }

  @override
  bool shouldRepaint(_SidePanel old) =>
      old.side != side ||
      old.f.index != f.index ||
      old.f.blackout != f.blackout;
}

class _CabinetReflection extends CustomPainter {
  const _CabinetReflection(this.view, this.finish);
  final _CabinetView view;
  final _CabinetFinish finish;
  @override
  void paint(Canvas c, Size size) {
    if (finish.blackout) return;
    final s = math.sin(view.yaw);
    if (view.front || view.back) {
      c.save();
      c.transform((view.front ? view.face : view.rear).storage);
      final x = 180 + 310 * s * (view.front ? 1 : -1);
      c.drawRRect(
        RRect.fromLTRBR(3, 42, 357, 309, const Radius.circular(8)),
        Paint()
          ..shader = ui.Gradient.linear(
            Offset(x - 76, 90),
            Offset(x + 108, 132),
            [
              Colors.transparent,
              Colors.white.withValues(alpha: .18 * s.abs()),
              Colors.transparent,
            ],
            const [0, .5, 1],
          ),
      );
      c.restore();
    }
    if (view.side != 0) {
      c.save();
      c.transform(view.flank.storage);
      c.drawRRect(
        RRect.fromLTRBR(0, 0, 102, 269, const Radius.circular(4)),
        Paint()..color = Colors.black.withValues(alpha: .44 - .4 * s.abs()),
      );
      c.restore();
    }
  }

  @override
  bool shouldRepaint(_CabinetReflection old) =>
      view.yaw != old.view.yaw || finish.blackout != old.finish.blackout;
}

class _RearPanel extends StatelessWidget {
  const _RearPanel(this.finish, this.signal, this.batteries, this.toggleBattery,
      {required this.reduced, required this.haptics,});
  final BoomBoxBatteries batteries;
  final ValueChanged<int>? toggleBattery;
  final bool reduced, haptics;
  final _CabinetFinish finish;
  final _Signal signal;

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: finish.blackout && batteries.powered ? .52 : 1,
      child: Stack(
        key: const Key('boombox_rear'),
        fit: StackFit.expand,
        children: [
          RepaintBoundary(
            child: CustomPaint(painter: _RearShell(finish, batteries.powered)),
          ),
          Positioned(
            left: 151,
            top: 56,
            width: 58,
            height: 19,
            child: SvgPicture.asset(
              'assets/brand/skift_header_white.svg',
              colorFilter: ColorFilter.mode(finish.bright, BlendMode.srcIn),
            ),
          ),
          for (var i = 0; i < 2; i++)
            Positioned(
              left: 37 + i * 182,
              top: 96,
              width: 104,
              height: 104,
              child: RepaintBoundary(
                child: CustomPaint(
                  painter: _PassiveRadiator(signal, i, finish),
                ),
              ),
            ),
          Positioned(
            left: 25,
            top: 157,
            width: 185,
            height: 130,
            child: _BatteryBay(
              finish: finish,
              batteries: batteries,
              toggle: toggleBattery,
              haptics: haptics,
              reduced: reduced,
            ),
          ),
        ],
      ),
    );
  }
}

class _RearShell extends CustomPainter {
  const _RearShell(this.f, this.powered);
  final bool powered;
  final _CabinetFinish f;

  @override
  void paint(Canvas c, Size size) {
    void label(String text, double x, double y, double height, Color color) {
      final tp = TextPainter(
        text: TextSpan(
          text: text,
          style: TextStyle(
            fontFamily: 'Urbanist',
            fontSize: height,
            fontWeight: FontWeight.w800,
            letterSpacing: .8,
            color: color,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(c, Offset(x - tp.width / 2, y - tp.height / 2));
      tp.dispose();
    }

    final p = Paint();
    final rim = [f.bright, f.dark, f.metal, f.bright, f.dark];
    _band(c, const Rect.fromLTRB(2, 41, 358, 310), 9, rim);
    _band(
      c,
      const Rect.fromLTRB(5, 44, 355, 307),
      7,
      [f.bright, f.metal, f.dark, f.metal, f.dark],
      across: true,
    );
    _band(
      c,
      const Rect.fromLTRB(9, 48, 351, 303),
      6,
      [_black, f.dark, f.bright],
    );
    _band(c, const Rect.fromLTRB(10, 49, 350, 301), 6, [
      const Color(0xff524e50),
      f.shell,
      const Color(0xff18171b),
      f.shell,
      _black,
    ]);
    // Slotted convection outlets flanking the maker's badge.
    for (final x in [32.0, 220.0]) {
      for (var i = 0; i < 20; i++) {
        _band(
          c,
          Rect.fromLTWH(x + i * 5.5, 57, 3, 17),
          1.5,
          const [Colors.black, _black, Colors.white24],
          across: true,
        );
      }
    }
    for (final x in [19.0, 341.0]) {
      for (final y in [59.0, 148.0, 291.0]) {
        _fastener(c, Offset(x, y), 3.5);
      }
    }
    for (final x in [89.0, 271.0]) {
      final o = Offset(x, 148);
      _disc(c, o, 65, const [0xff0a090b, 0xff777177]);
      _steel(c, o, 63.5);
      _disc(c, o, 62.3, const [0xff454146, 0xff111015, 0xff28262b]);
      _ring(c, o, 55.5, Colors.black87, 2);
      _ring(c, o, 53.5, f.metal, 1.2);
      for (var i = 0; i < 8; i++) {
        _fastener(
          c,
          o + Offset.fromDirection(i * math.pi / 4 + math.pi / 8, 59),
          2.6,
        );
      }
    }
    // Embossed model plaque between the passive radiators.
    _band(c, const Rect.fromLTRB(159, 92, 201, 206), 5, [Colors.black, f.dark]);
    _band(
      c,
      const Rect.fromLTRB(160, 93, 200, 205),
      4,
      [f.shell, _black, f.shell],
    );
    for (final y in [100.0, 198.0]) {
      _fastener(c, Offset(180, y), 2.6);
    }
    label('BB', 180, 119, 12, f.bright);
    label('01', 180, 134, 15, f.bright);
    for (var i = 0; i < 7; i++) {
      _band(
        c,
        Rect.fromLTWH(167, 150 + i * 5, 26, 3),
        1.5,
        const [Colors.black, _black, Colors.white24],
      );
    }
    const wells = [
      Rect.fromLTRB(25, 222, 210, 287),
      Rect.fromLTRB(218, 222, 335, 287),
    ];
    for (final well in wells) {
      _band(c, well, 5, [Colors.black, f.dark, const Color(0xff706c70)]);
      _band(c, well.deflate(1), 4, [Colors.black, _black]);
    }
    // Deep sockets and contacts are machined into a separate I/O plate.
    label('AUX IN', 241, 238, 6.5, _ivory);
    label('OUT', 273, 238, 6.5, _ivory);
    label('USB-C', 310, 238, 6.5, _ivory);
    for (final x in [241.0, 273.0]) {
      final o = Offset(x, 257);
      _steel(c, o, 10);
      _ring(c, o, 8, f.dark, 1.4);
      c.drawCircle(o, 5.5, p..color = Colors.black);
      _ring(c, o, 5.4, f.bright, .7);
    }
    _band(c, const Rect.fromLTRB(298, 251, 322, 263), 6, rim);
    _band(
      c,
      const Rect.fromLTRB(299, 252, 321, 262),
      5,
      const [Colors.black, _black],
    );
    _band(c, const Rect.fromLTRB(303, 256, 317, 258), 1, [f.bright, f.dark]);
    for (final x in [226.0, 327.0]) {
      _fastener(c, Offset(x, 278), 2.5);
    }
    label('POWER', 281, 276, 6.5, Colors.white60);
    const led = Offset(260, 276);
    if (powered && !f.blackout) _light(c, led, 6, _acid, .45);
    c.drawCircle(led, 2, p..color = powered && !f.blackout ? _acid : _black);
    label(
      'SKIFT   /   BOOMBOX     •     STEREO',
      180,
      294,
      6.5,
      Colors.white54,
    );
  }

  @override
  bool shouldRepaint(_RearShell old) =>
      old.powered != powered ||
      old.f.index != f.index ||
      old.f.blackout != f.blackout;
}

class _PassiveRadiator extends CustomPainter {
  _PassiveRadiator(this.signal, this.channel, this.finish)
      : super(repaint: signal);
  final _Signal signal;
  final int channel;
  final _CabinetFinish finish;

  @override
  void paint(Canvas c, Size size) {
    final o = size.center(Offset.zero);
    final motion = signal.drivers[channel];
    final radius = 36 + 3.2 * motion.travel;
    // A rolled rubber surround and a rigid, spun aluminium diaphragm.
    _disc(c, o, 52, const [0xff09090b, 0xff37353a]);
    _disc(c, o, 50, const [0xff666167, 0xff232227, 0xff0b0a0d, 0xff464348]);
    _ring(c, o, radius + 1, Colors.black87, 3);
    c.drawCircle(
      o,
      radius,
      Paint()
        ..shader = const SweepGradient(
          colors: [
            Color(0xff343238),
            Color(0xff17171b),
            Color(0xff48474b),
            Color(0xff232126),
            Color(0xff121216),
            Color(0xff555357),
            Color(0xff343238),
          ],
        ).createShader(Rect.fromCircle(center: o, radius: radius)),
    );
    for (var i = 0; i < 16; i++) {
      _ring(c, o, radius - i * 1.3, Colors.black26, .45);
    }
    _ring(c, o, radius, Colors.white24, .8);
    _light(c, o, radius, finish.metal, motion.light * .24);
    _disc(c, o, radius * .4, const [0xff59575a, 0xff1c1b20, 0xff0d0c10]);
    _ring(c, o, radius * .4, finish.metal, .75);
  }

  @override
  bool shouldRepaint(_PassiveRadiator old) =>
      old.signal != signal ||
      old.channel != channel ||
      old.finish.index != finish.index ||
      old.finish.blackout != finish.blackout;
}
