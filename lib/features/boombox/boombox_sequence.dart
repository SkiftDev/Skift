part of 'boombox_deck.dart';

const _length = 7.9;
const _keys = [_Unit.previous, _Unit.play, _Unit.next];

Widget _labels(Widget child) => MediaQuery.withNoTextScaling(
      child: DefaultTextStyle(
        style: const TextStyle(
          color: _ivory,
          fontWeight: FontWeight.w800,
          fontSize: 9,
          fontFamily: 'Urbanist',
          decoration: TextDecoration.none,
        ),
        child: child,
      ),
    );

double _interval(double t, double start, double end) {
  final u = ((t - start) / (end - start)).clamp(0.0, 1.0);
  return u * u * (3 - 2 * u);
}

/// One coordinate system for the playable deck and its moving parts. The
/// return timings are independent of release so the locks close in order.
enum _Unit {
  board(11, 96, 338, 160, 147, -58, 1.48, 1.1, 5.85, .82, 10),
  plate(2, 103, 356, 139, -26, -30, 1.85, 1.12, 5.70, .88, 14),
  meter(2, 41, 356, 66, -136, 3, 1.24, 1.15, 5.94, .9, 24),
  handle(26, 1, 308, 42, -204, 12, .82, 1.04, 6.26, .74, 6),
  rack(2, 232, 356, 86, 537, -4, .95, 1.32, 5.88, 1.11, 30),
  left(6, 109, 118, 118, 299, 63, 1.05, 1.36, 5.84, .90, 32),
  right(236, 109, 118, 118, 299, 63, 1.19, 1.36, 5.72, .93, 32),
  tape(127, 111, 106, 78, 300, 85, 1.53, 1.15, 5.8, .98, 25),
  tray(126, 190, 108, 38, 410, 12, 1.30, 1.31, 5.65, 1.04, 9),
  previous(127, 191, 35.33, 36, 416, 58, 1.47, .96, 5.79, 1.02, 12),
  play(162.33, 191, 35.34, 36, 416, 58, 1.56, .96, 5.88, .99, 12),
  next(197.67, 191, 35.33, 36, 416, 58, 1.65, .96, 5.97, .97, 12),
  leftMesh(6, 109, 118, 118, 428, 65, .65, 1.33, 6.03, 1.0, 5),
  rightMesh(236, 109, 118, 118, 428, 65, .77, 1.35, 6.14, .95, 5);

  const _Unit(
    this.x,
    this.y,
    this.w,
    this.h,
    this.rail,
    this.depth,
    this.out,
    this.release,
    this.back,
    this.seat,
    this.thickness,
  );
  final double x, y, w, h;
  Rect get home => Rect.fromLTWH(x, y, w, h);
  final double rail, depth, out, release, back, seat, thickness;
  bool get driver => this == left || this == right;
  bool get grille => this == leftMesh || this == rightMesh;
  double get side => home.center.dx < 180 ? -1 : 1;
  double phase(double t) =>
      _interval(t, out, out + release) * (1 - _interval(t, back, back + seat));
}

/// Evaluate the lens and all local poses at absolute time. No accumulation
/// of per-frame offsets, including after a delayed frame or orientation change.
class _Shot {
  _Shot(
    this.t,
    this.screen,
    Rect source, {
    required this.reduced,
    required EdgeInsets safe,
  }) {
    final inView = _interval(t, 0, .60) * (1 - _interval(t, 7.12, _length));
    dark = inView;
    final swivel = _interval(t, .32, 1.61);
    final orbit = _interval(t, 1.67, 3.47);
    final retreat = _interval(t, 3.45, 4.61);
    final display = _interval(t, 4.15, 5.93);
    final close = _interval(t, 5.76, 6.92);
    final seat = _interval(t, 6.76, 7.38);
    final snap = math.sin(_interval(t, 6.90, 7.27) * math.pi);
    final yaw = reduced
        ? 0.0
        : -.52 * swivel +
            .92 * orbit -
            .64 * retreat +
            .44 * display -
            .49 * close +
            .29 * seat;
    final pitch = reduced
        ? 0.0
        : -.17 * swivel +
            .41 * orbit -
            .34 * retreat +
            .17 * display -
            .30 * close +
            .23 * seat;
    final roll = reduced
        ? 0.0
        : -.093 * swivel +
            .165 * orbit -
            .095 * retreat +
            .047 * display -
            .072 * close +
            .048 * seat;
    final view = Matrix4.identity()
      ..setEntry(3, 2, -1 / 1230)
      ..rotateZ(roll)
      ..rotateX(pitch)
      ..rotateY(yaw);
    final local = {
      for (final unit in _Unit.values)
        unit: view.clone()..multiply(_pose(unit)),
    };
    Offset focus(_Unit unit, Offset point) =>
        MatrixUtils.transformPoint(local[unit]!, point);

    // Dolly through the two close-ups, then pull far enough back to see
    // the whole mechanism. The lens tracks moving parts in world space.
    final driver = _interval(t, .41, 1.39) * (1 - _interval(t, 1.77, 2.76));
    final circuit = _interval(t, 1.77, 2.76) * (1 - retreat);
    final wide = retreat * (1 - _interval(t, 5.68, 6.67));
    final land = _interval(t, 5.65, 6.72) * (1 - seat);
    final short = math.min(screen.width, screen.height);
    final tracking = focus(_Unit.left, const Offset(101, 60)) * driver +
        focus(_Unit.board, Offset(76 + 176 * _interval(t, 2.42, 3.84), 77)) *
            circuit +
        focus(_Unit.tape, const Offset(53, 34)) * land;
    final assembled =
        math.min((screen.width - 26) / 360, (screen.height - 54) / 320);
    final full = landscape
        ? math.min(
            (screen.width - 36) / 852,
            (screen.height - 70 - safe.vertical) / 430,
          )
        : math.min(
            (screen.width - 28) / 410,
            (screen.height - 115 - safe.vertical) / 836,
          );
    var zoom = ui.lerpDouble(source.width / 360, assembled, inView)!;
    zoom = ui.lerpDouble(zoom, short / 160, driver)!;
    zoom = ui.lerpDouble(zoom, short / 213, circuit)!;
    zoom = ui.lerpDouble(zoom, full, wide)!;
    zoom = ui.lerpDouble(zoom, short / 298, land)!;
    zoom *= 1 + .038 * snap;
    final target = Offset.lerp(
          source.center,
          screen.center(Offset(0, wide * ((safe.top - safe.bottom) * .5 - 10))),
          inView,
        )! -
        tracking * zoom;
    final projection = Matrix4.identity()
      ..translateByDouble(target.dx, target.dy, 0, 1)
      ..scaleByDouble(zoom, zoom, 1, 1);
    for (final entry in local.entries) {
      matrices[entry.key] = projection.clone()..multiply(entry.value);
    }
  }
  final double t;
  final Size screen;
  final bool reduced;
  bool get landscape => screen.width > screen.height * 1.18;
  late final double dark;
  final matrices = <_Unit, Matrix4>{};
  double get reveal => _interval(t, 1.33, 1.94) * (1 - _interval(t, 6.1, 6.66));
  bool get inspect => reduced || t >= 4.4 && t <= 5.78;
  Offset at(_Unit part, Offset p, [double z = 0]) {
    final pose = matrices[part]!;
    return MatrixUtils.transformPoint(
      z == 0 ? pose : (pose.clone()..translateByDouble(0, 0, z, 1)),
      p,
    );
  }

  Matrix4 _pose(_Unit unit) {
    final home = unit.home;
    final d = unit.phase(t);
    final sweep = math.sin(d * math.pi);
    final s = unit.side;
    var x = home.center.dx - 180;
    var y = home.center.dy - 160;
    var z = unit.depth * d;
    var rx = 0.0, ry = 0.0, rz = 0.0, scale = 1.0;
    final rail = unit.rail - 160;
    if (landscape) {
      final rear = unit.rail < 240;
      x += (rear ? -205 : 205) * d;
      y = ui.lerpDouble(y, rail + (rear ? 161 : -243), d)!;
    } else {
      y = ui.lerpDouble(y, rail, d)!;
    }
    if (unit.grille) {
      z += 108 * sweep;
      x += s * (52 * sweep - 5 * d);
      scale -= .18 * d;
      ry = s * (1.2 * sweep + .34 * d);
      rx = -.36 * d;
      rz = s * d * math.pi * .75;
    } else if (unit.driver) {
      z += 49 * sweep;
      x += s * (16 * sweep - 6 * d);
      // Turn the rear basket toward the camera on the driver close-up.
      ry = s * (.27 * d + .43 * sweep);
      if (unit == _Unit.left) {
        ry -= .24 * _interval(t, 1.04, 1.54) * (1 - _interval(t, 1.7, 2.35));
      }
      rx = -.16 * d;
      scale -= .07 * d;
    } else if (unit == _Unit.tape) {
      z += 72 * sweep;
      rx = .23 * d;
      ry = -.42 * sweep;
      scale -= .075 * d;
    } else if (unit == _Unit.plate) {
      rx = .48 * d + .54 * sweep;
      z -= 63 * sweep;
    } else if (unit == _Unit.rack) {
      rx = -.25 * d - .43 * sweep;
    } else if (unit == _Unit.meter || unit == _Unit.handle) {
      rx = .2 * d + .35 * sweep;
    } else if (_keys.contains(unit)) {
      z += 72 * sweep;
      rx = -.26 * d + .56 * sweep;
      rz = (unit.index - _Unit.play.index) * .13 * d;
      x *= 1 + .07 * d;
    }
    return Matrix4.identity()
      ..translateByDouble(x, y, z, 1)
      ..rotateX(rx)
      ..rotateY(ry)
      ..rotateZ(rz)
      ..scaleByDouble(scale, scale, scale, 1)
      ..translateByDouble(-home.width / 2, -home.height / 2, 0, 1);
  }
}

/// The screen-space portal leaves the scroll view and the rest of the player
/// at their existing size. Only the hardware changes coordinate systems.
class _Theatre extends StatelessWidget {
  const _Theatre({
    required this.timeline,
    required this.home,
    required this.panels,
    required this.signal,
    required this.reduce,
    required this.finish,
    required this.onProbe,
    required this.probe,
  });
  final Animation<double> timeline;
  final GlobalKey home;
  final Map<_Unit, Widget> panels;
  final _Signal signal;
  final bool reduce;
  final VoidCallback finish;
  final ValueChanged<int> onProbe;
  final int? probe;

  @override
  Widget build(BuildContext context) {
    final faces = <_Unit, Widget>{
      for (final entry in panels.entries)
        entry.key: RepaintBoundary(
          child: entry.key == _Unit.plate
              ? ClipPath(clipper: const _Holes(), child: entry.value)
              : entry.value,
        ),
    };
    final safe = MediaQuery.paddingOf(context);
    return BlockSemantics(
      child: _labels(
        LayoutBuilder(
          builder: (context, box) {
            final screen = box.biggest;
            final source =
                home.currentContext?.findRenderObject() as RenderBox?;
            final bounds = source != null && source.hasSize
                ? MatrixUtils.transformRect(
                    source.getTransformTo(null),
                    Offset.zero & source.size,
                  )
                : Rect.fromCenter(
                    center: screen.center(Offset.zero),
                    width: 360,
                    height: 320,
                  );
            return AnimatedBuilder(
              animation: timeline,
              builder: (context, _) {
                final shot = _Shot(
                  reduce ? 5.08 : timeline.value * _length,
                  screen,
                  bounds,
                  reduced: reduce,
                  safe: safe,
                );
                final rig = <_Unit>[
                  _Unit.board,
                  _Unit.plate,
                  _Unit.meter,
                  _Unit.handle,
                  _Unit.rack,
                  _Unit.left,
                  _Unit.right,
                  _Unit.tray,
                  _Unit.tape,
                  ..._keys,
                  _Unit.leftMesh,
                  _Unit.rightMesh,
                ];
                return Stack(
                  key: const Key('boombox_sequence'),
                  fit: StackFit.expand,
                  children: [
                    GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: finish,
                      excludeFromSemantics: true,
                      child: CustomPaint(painter: _Studio(shot)),
                    ),
                    ExcludeSemantics(
                      child: IgnorePointer(
                        child: Stack(
                          clipBehavior: Clip.none,
                          children: [
                            for (final u in rig) ...[
                              Positioned.fill(
                                child: CustomPaint(painter: _Edges(shot, u)),
                              ),
                              Positioned(
                                left: 0,
                                top: 0,
                                width: u.home.width,
                                height: u.home.height,
                                child: Transform(
                                  transform: shot.matrices[u]!,
                                  child: u == _Unit.board
                                      ? Opacity(
                                          opacity: shot.reveal,
                                          child: faces[u],
                                        )
                                      : faces[u],
                                ),
                              ),
                              if (u == _Unit.board)
                                Positioned.fill(
                                  child: CustomPaint(
                                    painter: _Traces(shot, signal),
                                  ),
                                ),
                            ],
                            Positioned.fill(
                              child: CustomPaint(painter: _Locks(shot)),
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (shot.inspect)
                      for (int i = 0; i < 3; i++) _hotspot(shot, i),
                    if (shot.dark > .01) ...[
                      Positioned(
                        left: 22,
                        bottom: safe.bottom + 10,
                        right: 22,
                        height: 36,
                        child: IgnorePointer(
                          child: CustomPaint(
                            painter: _Caption(shot, timeline.value, signal),
                          ),
                        ),
                      ),
                      Positioned(
                        right: 8,
                        top: safe.top + 3,
                        child: Opacity(
                          opacity: shot.dark,
                          child: Semantics(
                            button: true,
                            label: 'Return to BoomBox',
                            child: GestureDetector(
                              key: const Key('boombox_skip'),
                              behavior: HitTestBehavior.opaque,
                              onTap: finish,
                              child: const SizedBox.square(
                                dimension: 48,
                                child: Icon(
                                  Icons.close_rounded,
                                  color: _ivory,
                                  size: 22,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                );
              },
            );
          },
        ),
      ),
    );
  }

  Widget _hotspot(_Shot shot, int index) {
    final part = [_Unit.board, _Unit.left, _Unit.right][index];
    final center = shot.at(
      part,
      index == 0 ? const Offset(218, 80) : Offset(index == 1 ? 93 : 25, 89),
    );
    final active = probe == index;
    final name = ['DSP sample rate', 'Left channel', 'Right channel'][index];
    return Positioned(
      left: center.dx - 47,
      top: center.dy - 22,
      width: 94,
      height: 44,
      child: Semantics(
        label: name,
        button: true,
        child: GestureDetector(
          key: Key('boombox_probe_$index'),
          onTap: () => onProbe(index),
          behavior: HitTestBehavior.opaque,
          child: Center(
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: const Color(0xf00b0a11),
                border: Border.all(color: _acid, width: 1),
                borderRadius: BorderRadius.circular(14),
              ),
              child: active
                  ? CustomPaint(
                      size: const Size(86, 26),
                      painter: _Reading(signal, index),
                    )
                  : const Padding(
                      padding: EdgeInsets.all(3),
                      child: Icon(Icons.add, color: _acid, size: 15),
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Holes extends CustomClipper<Path> {
  const _Holes();
  @override
  Path getClip(Size size) => Path()
    ..fillType = PathFillType.evenOdd
    ..addRect(Offset.zero & size)
    ..addOval(Rect.fromCircle(center: const Offset(63, 65), radius: 51))
    ..addOval(Rect.fromCircle(center: const Offset(293, 65), radius: 51))
    ..addRRect(RRect.fromLTRBR(132, 16, 224, 75, const Radius.circular(5)))
    ..addRRect(RRect.fromLTRBR(131, 93, 225, 116, const Radius.circular(4)));
  @override
  bool shouldReclip(_Holes oldClipper) => false;
}
