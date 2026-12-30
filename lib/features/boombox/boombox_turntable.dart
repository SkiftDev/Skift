part of 'boombox_deck.dart';

/// The turntable lives inside the 360 x 320 fitted deck. One gesture therefore
/// covers the same fraction of a revolution on the player and in the Garage.
class _Turntable extends StatefulWidget {
  const _Turntable({
    required this.front,
    required this.handle,
    required this.signal,
    required this.finish,
    required this.blackout,
    required this.reduced,
    required this.haptics,
    required this.lyrics,
    required this.batteries,
    required this.toggleBattery,
  });

  final Widget front, handle;
  final _Signal signal;
  final int finish;
  final bool blackout, reduced, haptics, lyrics;
  final BoomBoxBatteries batteries;
  final ValueChanged<int>? toggleBattery;

  @override
  State<_Turntable> createState() => _TurntableState();
}

class _TurntableState extends State<_Turntable>
    with SingleTickerProviderStateMixin {
  static const _turn = 2 * math.pi;
  static const _sensitivity = math.pi / 245;
  late final _yaw = AnimationController.unbounded(
    vsync: this,
    value: widget.batteries.powered ? 0 : math.pi,
  );
  bool _dragging = false;

  @override
  void didUpdateWidget(_Turntable oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Saved batteries may arrive after the first frame.
    if (oldWidget.batteries.powered &&
        !widget.batteries.powered &&
        _yaw.value == 0) {
      _yaw.value = math.pi;
    }
  }

  @override
  void dispose() {
    _yaw.dispose();
    super.dispose();
  }

  void _start(DragStartDetails d) {
    if (_yaw.value == 0 &&
        widget.lyrics &&
        _Unit.meter.home.contains(d.localPosition)) {
      return;
    }
    _yaw.stop();
    _dragging = true;
  }

  void _move(DragUpdateDetails d) {
    if (_dragging) _yaw.value += d.delta.dx * _sensitivity;
  }

  void _end([DragEndDetails? d]) {
    if (!_dragging) return;
    _dragging = false;
    final speed = (d?.primaryVelocity ?? 0) * _sensitivity;
    final coast = widget.reduced ? 0.0 : (speed * .095).clamp(-1.08, 1.08);
    var target = _yaw.value + coast;
    // Magnetic stops at the two wide faces. Slow releases elsewhere hold
    // their angle so the side panels can be inspected without holding a finger.
    final face = (target / math.pi).round() * math.pi;
    final crossesFace = (face - target) * (face - _yaw.value) <= 0;
    if (crossesFace ||
        (face - target).abs() < .38 ||
        (face - _yaw.value).abs() < .18) {
      target = face;
    }
    _settle(target);
  }

  void _settle(double target) {
    if (widget.haptics && target % math.pi == 0) {
      HapticFeedback.selectionClick();
    }
    final distance = (target - _yaw.value).abs();
    if (widget.reduced || distance < .001) {
      _yaw.value = target % _turn;
      return;
    }
    final animation = _yaw.animateTo(
      target,
      duration: Duration(milliseconds: 180 + (distance * 105).round()),
      curve: Curves.easeOutCubic,
    );
    animation.then((_) {
      if (mounted) _yaw.value = target % _turn;
    });
  }

  void _home() => _settle((_yaw.value / _turn).round() * _turn);

  @override
  Widget build(BuildContext context) {
    final finish = _CabinetFinish(widget.finish, widget.blackout);
    final front = RepaintBoundary(child: widget.front);
    final handle = Stack(
      children: [
        Positioned.fromRect(rect: _Unit.handle.home, child: widget.handle),
      ],
    );
    final rear = _RearPanel(
      finish,
      widget.signal,
      widget.batteries,
      widget.toggleBattery,
      reduced: widget.reduced,
      haptics: widget.haptics,
    );
    return AnimatedBuilder(
      animation: _yaw,
      builder: (_, __) {
        final angle = _yaw.value % _turn;
        final home = angle == 0;
        final view = _CabinetView(angle);
        final off = !widget.batteries.powered;
        final blocked = !view.back && (!home || off);
        final tap = !home
            ? _home
            : off
                ? () => _settle(math.pi)
                : null;
        return Semantics(
          container: true,
          label: home
              ? 'BoomBox'
              : view.back
                  ? 'BoomBox rear'
                  : 'BoomBox angled view',
          hint: !home
              ? 'Tap to return to the front'
              : off
                  ? 'Tap to view batteries'
                  : 'Drag sideways to rotate',
          onTap: tap,
          customSemanticsActions: home
              ? {
                  const CustomSemanticsAction(label: 'View back'): () =>
                      _settle(math.pi),
                }
              : null,
          child: GestureDetector(
            key: const Key('boombox_turntable'),
            behavior: HitTestBehavior.opaque,
            excludeFromSemantics: true,
            dragStartBehavior: DragStartBehavior.down,
            onHorizontalDragStart: _start,
            onHorizontalDragUpdate: _move,
            onHorizontalDragEnd: _end,
            onHorizontalDragCancel: _end,
            onTap: tap,
            child: IgnorePointer(
              ignoring: blocked,
              child: ExcludeSemantics(
                excluding: blocked,
                child: Stack(
                  fit: StackFit.expand,
                  clipBehavior: Clip.none,
                  children: [
                    if (!home) ...[
                      CustomPaint(painter: _CabinetFrame(view, finish)),
                      if (view.side != 0)
                        Positioned(
                          left: 0,
                          top: 0,
                          width: 102,
                          height: 269,
                          child: Transform(
                            transform: view.flank,
                            child: RepaintBoundary(
                              child: CustomPaint(
                                key: const Key('boombox_side'),
                                painter: _SidePanel(finish, view.side),
                              ),
                            ),
                          ),
                        ),
                      if (view.back)
                        Transform(transform: view.rear, child: rear),
                    ],
                    // Keep the live controls mounted across a revolution.
                    Offstage(
                      key: const ValueKey('front'),
                      offstage: !view.front,
                      child: Transform(transform: view.face, child: front),
                    ),
                    Offstage(
                      key: const ValueKey('handle'),
                      offstage: !view.front,
                      child: Transform(transform: view.grip, child: handle),
                    ),
                    if (!home)
                      IgnorePointer(
                        child: CustomPaint(
                          painter: _CabinetReflection(view, finish),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// All visible planes share a perspective camera. The front projects exactly
/// onto the existing control coordinates at rest, without a change in scale.
class _CabinetView {
  _CabinetView(this.yaw) {
    const lens = 1320.0;
    final turn = math.sin(yaw);
    final pitch = -.235 * turn * turn;
    final facing = math.cos(pitch) * lens;
    front = math.cos(yaw) * facing > 51;
    back = math.cos(yaw) * facing < -51;
    side = turn.abs() * facing > 178 ? -turn.sign : 0;
    top = -math.sin(pitch) * lens > 119;

    final view = Matrix4.identity()
      ..setEntry(3, 2, -1 / lens)
      ..rotateX(pitch)
      ..rotateY(yaw);
    // Fit the near corners into the same viewport as the flat player.
    var scale = 1 - 51 / lens;
    for (final z in [-51.0, 51.0]) {
      final plane = view.clone()..translateByDouble(0, 0, z, 1);
      final bounds = MatrixUtils.transformRect(
        plane,
        const Rect.fromLTRB(-178, -154, 178, 158),
      );
      scale = math.min(scale, 178 / math.max(-bounds.left, bounds.right));
      scale = math.min(scale, 158 / math.max(-bounds.top, bounds.bottom));
    }
    camera = Matrix4.identity()
      ..translateByDouble(180, 160, 0, 1)
      ..scaleByDouble(scale, scale, 1, 1)
      ..multiply(view);
    face = yaw == 0
        ? Matrix4.identity()
        : (camera.clone()..translateByDouble(-180, -160, 51, 1));
    rear = camera.clone()
      ..rotateY(math.pi)
      ..translateByDouble(-180, -160, 51, 1);
    flank = camera.clone()
      ..translateByDouble(side * 178, -119, 0, 1)
      ..rotateY(side * math.pi / 2)
      ..translateByDouble(-51, 0, 0, 1);
    final depth = 51 - 40 * (turn.abs() * 4).clamp(0.0, 1.0);
    grip = yaw == 0
        ? Matrix4.identity()
        : (camera.clone()..translateByDouble(-180, -160, depth, 1));
  }

  final double yaw;
  late final bool front, back, top;
  late final double side;
  late final Matrix4 camera, face, rear, flank, grip;
}
