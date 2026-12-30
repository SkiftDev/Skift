part of 'boombox_deck.dart';

/// Carries the playback action and its current state to both banks of keys.
typedef DeckAction = ({
  String label,
  Color color,
  IconData icon,
  VoidCallback? tap,
  bool busy,
});
typedef DeckSwitch = ({String label, bool active, VoidCallback? tap});

class _Motion extends StatefulWidget {
  const _Motion(
    this.target,
    this.reduce,
    this.builder, {
    this.stiffness = 460,
    this.damping = 33,
  });
  final double target, stiffness, damping;
  final bool reduce;
  final Widget Function(double) builder;

  @override
  State<_Motion> createState() => _MotionState();
}

class _MotionState extends State<_Motion> with SingleTickerProviderStateMixin {
  late final _motion =
      AnimationController.unbounded(vsync: this, value: widget.target);

  @override
  void didUpdateWidget(_Motion oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.reduce) {
      _motion.value = widget.target;
    } else if (oldWidget.target != widget.target) {
      _motion.animateWith(
        SpringSimulation(
          SpringDescription(
            mass: 1,
            stiffness: widget.stiffness,
            damping: widget.damping,
          ),
          _motion.value,
          widget.target,
          _motion.velocity,
          snapToEnd: true,
        ),
      );
    }
  }

  @override
  void dispose() {
    _motion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _motion,
        builder: (_, __) => widget.builder(_motion.value),
      );
}

class TransportKey extends StatefulWidget {
  const TransportKey({
    required this.action,
    required this.reduce,
    required this.haptics,
    this.mini = false,
    this.primary = false,
    this.wind,
    super.key,
  });
  final DeckAction action;
  final VoidCallback? wind;
  final bool reduce, haptics, mini, primary;
  @override
  State<TransportKey> createState() => _TransportKeyState();
}

class _TransportKeyState extends State<TransportKey> {
  bool _down = false;
  Timer? _release, _wind;
  void _startWind() {
    if (widget.haptics) HapticFeedback.mediumImpact();
    SystemSound.play(SystemSoundType.click);
    widget.wind?.call();
    _wind?.cancel();
    _wind = Timer.periodic(const Duration(milliseconds: 320), (_) {
      if (widget.wind == null || !_down) {
        _wind?.cancel();
        return;
      }
      SystemSound.play(SystemSoundType.click);
      widget.wind!();
    });
  }

  void _set(bool down) {
    if (!down) _wind?.cancel();
    _release?.cancel();
    if (down) {
      setState(() => _down = true);
    } else {
      _release = Timer(const Duration(milliseconds: 74), () {
        if (mounted) setState(() => _down = false);
      });
    }
  }

  @override
  void dispose() {
    _wind?.cancel();
    _release?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final a = widget.action;
    final mini = widget.mini;
    final enabled = a.tap != null;
    final color = enabled ? a.color : Color.lerp(a.color, _black, .65)!;
    final radius = BorderRadius.circular(
      mini
          ? 4
          : widget.primary
              ? 19
              : 15,
    );
    return Tooltip(
      message: mini ? 'Deck ${a.label}' : a.label,
      child: Semantics(
        button: true,
        enabled: enabled,
        child: Listener(
          onPointerDown: enabled ? (_) => _set(true) : null,
          onPointerUp: enabled ? (_) => _set(false) : null,
          onPointerCancel: (_) => _set(false),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onLongPress:
                enabled ? (widget.wind == null ? null : _startWind) : null,
            onTap: !enabled
                ? null
                : () {
                    if (widget.haptics) HapticFeedback.lightImpact();
                    a.tap!();
                  },
            child: _Motion(
              _down ? 1 : 0,
              widget.reduce,
              (d) {
                final travel = (mini ? 2.6 : 4.4) * (1 - d.clamp(0, 1));
                return DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: radius,
                    color: const Color(0xff08080e),
                    border: Border.all(color: Colors.white24, width: .75),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black54,
                        blurRadius: mini ? 2 : 6,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(
                      2,
                      2 + (mini ? 2.6 : 4.4) - travel,
                      2,
                      2 + travel,
                    ),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: radius * .85,
                        border: Border.all(color: Colors.white38, width: .7),
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          stops: const [
                            0,
                            .09,
                            .46,
                            .96,
                            1,
                          ],
                          colors: [
                            Color.lerp(color, Colors.white, .72)!,
                            Color.lerp(color, Colors.white, .19)!,
                            color,
                            Color.lerp(color, Colors.black, .09)!,
                            Color.lerp(color, Colors.black, .3)!,
                          ],
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: Color.lerp(color, Colors.black, .55)!,
                            offset: Offset(0, travel),
                          ),
                        ],
                      ),
                      child: Center(
                        child: a.busy
                            ? SizedBox.square(
                                dimension: mini ? 13 : 22,
                                child: const CircularProgressIndicator(
                                  color: _black,
                                  strokeWidth: 2,
                                ),
                              )
                            : Icon(
                                a.icon,
                                size: mini
                                    ? 20
                                    : widget.primary
                                        ? 37
                                        : 27,
                                color: _black,
                              ),
                      ),
                    ),
                  ),
                );
              },
              stiffness: 1250,
              damping: 56,
            ),
          ),
        ),
      ),
    );
  }
}

class HardwareDial extends StatefulWidget {
  const HardwareDial({
    required this.label,
    required this.fraction,
    required this.readout,
    required this.color,
    required this.change,
    required this.reduce,
    required this.haptics,
    this.mini = false,
    super.key,
  });
  final String label, readout;
  final double fraction;
  final Color color;
  final ValueChanged<double>? change;
  final bool mini, reduce, haptics;
  @override
  State<HardwareDial> createState() => _HardwareDialState();
}

class _HardwareDialState extends State<HardwareDial> {
  int? _pointer;
  Offset _start = Offset.zero, _last = Offset.zero;
  double _value = 0;
  bool? _circular;
  void _change(double v) {
    final next = v.clamp(0.0, 1.0);
    if (widget.haptics && (_value * 10).round() != (next * 10).round()) {
      HapticFeedback.selectionClick();
    }
    _value = next;
    widget.change?.call(next);
  }

  void _down(PointerDownEvent event) {
    if (_pointer != null) return;
    _last = _start = event.localPosition;
    _value = widget.fraction;
    _circular = null;
    setState(() => _pointer = event.pointer);
  }

  void _move(PointerMoveEvent event) {
    if (event.pointer != _pointer) return;
    final center =
        (context.findRenderObject()! as RenderBox).size.center(Offset.zero);
    final p = event.localPosition;
    final delta = p - _start;
    if (_circular == null && delta.distance < 2) return;
    final rel = _start - center;
    // Straight swipes through the cap are linear. A tangential start on the
    // annulus selects rotation, including across the +/- pi discontinuity.
    _circular ??= rel.distance > center.dy * .52 &&
        (rel.dx * delta.dy - rel.dy * delta.dx).abs() >
            rel.distance * delta.distance * .75;
    if (_circular!) {
      final a = p - center, b = _last - center;
      if (math.min(a.distance, b.distance) > 6) {
        final turn =
            math.atan2(a.dy * b.dx - a.dx * b.dy, a.dx * b.dx + a.dy * b.dy);
        _change(_value + turn / (math.pi * 1.5));
      }
    } else {
      _change(_value - (p.dy - _last.dy) / 156);
    }
    _last = p;
  }

  void _end(PointerEvent event) {
    if (_pointer == event.pointer) setState(() => _pointer = null);
  }

  @override
  Widget build(BuildContext context) {
    final enabled = widget.change != null;
    final value = widget.fraction.clamp(0.0, 1.0);
    final active = _pointer != null && enabled;
    final label = widget.label;
    final color = enabled ? widget.color : Colors.white38;
    String adjusted(double delta) {
      final next = (value + delta).clamp(0.0, 1.0);
      if (label == 'Bass') return '+${(next * 15).toStringAsFixed(1)} dB';
      return '${(next * (label == 'Width' ? 200 : 100)).round()}%';
    }

    return Semantics(
      label: widget.mini ? 'Deck volume' : label,
      value: widget.readout,
      increasedValue: enabled ? adjusted(.02) : null,
      decreasedValue: enabled ? adjusted(-.02) : null,
      enabled: enabled,
      slider: true,
      hint: enabled ? 'Drag vertically or turn the ring' : null,
      onIncrease: enabled ? () => _change(value + .02) : null,
      onDecrease: enabled ? () => _change(value - .02) : null,
      child: RawGestureDetector(
        behavior: HitTestBehavior.opaque,
        gestures: !enabled
            ? {}
            : {
                EagerGestureRecognizer: GestureRecognizerFactoryWithHandlers<
                    EagerGestureRecognizer>(
                  EagerGestureRecognizer.new,
                  (_) {},
                ),
              },
        child: Listener(
          behavior: HitTestBehavior.opaque,
          onPointerDown: enabled ? _down : null,
          onPointerMove: enabled ? _move : null,
          onPointerCancel: _end,
          onPointerUp: _end,
          child: RepaintBoundary(
            child: _Motion(
              active ? 1 : 0,
              widget.reduce,
              (glow) => _Motion(
                value,
                widget.reduce,
                (v) => CustomPaint(
                  painter: _DialPaint(
                    v.clamp(0.0, 1.0),
                    color,
                    glow.clamp(0.0, 1.0),
                  ),
                  size: Size.square(widget.mini ? 54 : 72),
                ),
                stiffness: 1450,
                damping: 63,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DialPaint extends CustomPainter {
  const _DialPaint(this.v, this.color, this.glow);
  final double v, glow;
  final Color color;
  @override
  void paint(Canvas c, Size s) {
    c.translate(s.width / 2, s.height / 2);
    c.scale(s.shortestSide / 72);
    const o = Offset.zero;
    _disc(c, o, 27, const [0xff030308, 0xff09090c, 0xff58555c]);
    if (glow > .01) {
      _light(c, o, 43, color, glow * .68);
      _ring(c, o, 26.7, color.withValues(alpha: glow), 1.8);
    }
    final brush = Paint()..strokeCap = StrokeCap.round;
    for (int i = 0; i <= 30; i++) {
      final a = math.pi * (.75 + 1.5 * i / 30);
      final lit = i <= 30 * v;
      brush
        ..color = lit ? color : const Color(0xff76707a)
        ..strokeWidth = i % 5 == 0 ? 1.9 : 1.2;
      c.drawLine(
        Offset.fromDirection(a, 29),
        Offset.fromDirection(
          a,
          (i % 5 == 0 ? 34 : 32) + (lit ? 3 * glow : 0),
        ),
        brush,
      );
    }
    c.rotate(math.pi * (1.5 * v - .75));
    _steel(c, o, 24);
    for (int i = 0; i < 72; i++) {
      final a = i * math.pi / 36;
      c.drawLine(
        Offset.fromDirection(a, 20),
        Offset.fromDirection(a, 23.6),
        brush
          ..color = Colors.black87
          ..strokeWidth = 1,
      );
    }
    _disc(c, o, 21, const [0xff777780, 0xff1c1a23, 0xff09090d, 0xff45434c]);
    c.drawCircle(
      o,
      19.6,
      Paint()
        ..shader = const SweepGradient(
          colors: [
            Color(0xff25242a),
            Color(0xff55545a),
            Color(0xff19191d),
            Color(0xff34343b),
            Color(0xff16151c),
            Color(0xff49474b),
            Color(0xff25242a),
          ],
        ).createShader(const Rect.fromLTWH(-20, -20, 40, 40)),
    );
    for (int i = 1; i < 25; i++) {
      _ring(c, o, i * .77, Colors.black26, .36);
    }
    c.drawLine(
      const Offset(0, -10),
      const Offset(0, -21),
      brush
        ..strokeWidth = 5
        ..color = Colors.black87,
    );
    c.drawLine(
      const Offset(0, -10),
      const Offset(0, -21),
      brush
        ..strokeWidth = 3
        ..color = color,
    );
  }

  @override
  bool shouldRepaint(_DialPaint old) =>
      v != old.v || color != old.color || glow != old.glow;
}
