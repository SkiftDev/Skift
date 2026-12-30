import 'dart:math' as math;

import 'package:flutter/gestures.dart' show HitTestResult;
import 'package:lottie/lottie.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/skift_theme.dart';

part 'orca_dive.dart';

const orcaDiveAsset = 'assets/animations/orca-dive.json';
const _contactMs = 900;
const _totalMs = _contactMs + 540;

/// Local to one Home feed. Inactive pages and covers behind other UI are
/// excluded by hit testing the same point where the orca will land.
class OrcaHome extends StatefulWidget {
  const OrcaHome({super.key, required this.child, required this.reduceMotion});
  final Widget child;
  final bool reduceMotion;

  @override
  State<OrcaHome> createState() => _OrcaHomeState();
}

class _OrcaHomeState extends State<OrcaHome>
    with SingleTickerProviderStateMixin {
  final _cards = <_OrcaSongState>{};
  final _random = math.Random();
  late final _clock = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: _totalMs),
  )..addListener(_tick);

  Future<LottieComposition?>? _composition;
  _OrcaDive? _dive;
  BuildContext? _source;
  _OrcaSongState? _target;
  String? _trackId;
  String? _previous;
  bool _loading = false;
  bool _hit = false;

  RenderBox get _stage => context.findRenderObject()! as RenderBox;
  bool get _reduced =>
      widget.reduceMotion || MediaQuery.disableAnimationsOf(context);

  Future<LottieComposition?> _load() async {
    try {
      return await AssetLottie(orcaDiveAsset).load();
    } catch (error) {
      _composition = null;
      debugPrint('Unable to load orca dive: $error');
      return null;
    }
  }

  // Decode on first touch, while the gesture recognizer waits for tap two.
  void _prepare() {
    if (!_reduced) _composition ??= _load();
  }

  Future<void> launch(BuildContext logo) async {
    if (_loading || _target != null) return;
    _loading = true;
    final orca = _reduced ? null : await (_composition ??= _load());
    _loading = false;
    if (!mounted || !logo.mounted || !TickerMode.valuesOf(context).enabled) {
      return;
    }
    final choices = <String, _OrcaSongState>{};
    for (final card in _cards) {
      if (card.visible(_stage)) choices[card.widget.id] = card;
    }
    if (choices.length > 1) choices.remove(_previous);
    if (choices.isEmpty) return;
    final card = choices.values.elementAt(_random.nextInt(choices.length));
    if (_reduced || orca == null) {
      _previous = card.widget.id;
      card.widget.play();
      return;
    }

    final mark = logo.findRenderObject()! as RenderBox;
    final dot = mark.localToGlobal(_dotCenter(mark.size), ancestor: _stage);
    _source = logo;
    _target = card;
    _trackId = card.widget.id;
    _hit = false;
    _dive = _OrcaDive(
      clock: _clock,
      orca: LottieDrawable(orca, frameRate: FrameRate.max),
      origin: dot,
      light: Theme.of(logo).brightness == Brightness.light,
    );
    setState(() {
      _clock.forward(from: 0);
    });
  }

  void _tick() {
    final card = _target;
    if (card == null) return;
    if (!_cards.contains(card) || card.widget.id != _trackId || _reduced) {
      _finish();
      return;
    }
    final dive = _dive!;
    dive.aim(_stage.size, card.bounds(_stage));
    if (!_hit && dive.ms >= _contactMs) {
      if (!card.visible(_stage)) {
        _finish();
        return;
      }
      setState(() => _hit = true);
      _previous = _trackId;
      card.widget.play();
    }
    if (_hit) {
      final u = (dive.ms - _contactMs) / (_totalMs - _contactMs);
      final strength = 1.65 * math.sin(3.6 * math.pi * u) * math.pow(1 - u, 3);
      card.press(dive.course.heading * strength);
    }
    if (_clock.isCompleted) _finish();
  }

  void _finish() {
    if (_target?.mounted == true) _target!.press(Offset.zero);
    _target = null;
    _source = null;
    _clock.reset();
    setState(() => _dive = null);
  }

  @override
  void dispose() {
    _clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        widget.child,
        if (_dive != null)
          IgnorePointer(
            child: RepaintBoundary(
              child: CustomPaint(
                key: _hit
                    ? const Key('home_orca_splash')
                    : const Key('home_orca_dive'),
                painter: _dive,
                willChange: true,
              ),
            ),
          ),
      ],
    );
  }
}

// Center of the play-shaped dot in the 2160 x 740 header SVG.
Offset _dotCenter(Size size) => Offset(size.width * .565, size.height * .176);

class OrcaWordmark extends StatelessWidget {
  const OrcaWordmark({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final home = context.findAncestorStateOfType<_OrcaHomeState>();
    void launch() => home?.launch(context);
    return Semantics(
      label: 'Skift. Play a random visible song',
      button: true,
      onTap: launch,
      excludeSemantics: true,
      child: Listener(
        onPointerDown: (_) => home?._prepare(),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onDoubleTap: launch,
          child: home == null
              ? child
              : AnimatedBuilder(
                  animation: home._clock,
                  builder: (_, mark) {
                    final ms = home._clock.value * _totalMs;
                    final active = home._source == context && ms < 410;
                    final squeeze = active ? _squeeze(ms) : 0.0;
                    return Transform(
                      alignment: Alignment.bottomCenter,
                      transform: Matrix4.diagonal3Values(
                        1 + .045 * squeeze,
                        1 - .14 * squeeze,
                        1,
                      ),
                      child: ClipPath(
                        clipBehavior: active ? Clip.antiAlias : Clip.none,
                        clipper: active ? _LiftDot(ms) : null,
                        child: mark,
                      ),
                    );
                  },
                  child: child,
                ),
        ),
      ),
    );
  }
}

// Let the animated dot take the place of the printed one, then uncover it
// from the stem of the i as the orca clears the header.
class _LiftDot extends CustomClipper<Path> {
  const _LiftDot(this.ms);
  final double ms;

  @override
  Path getClip(Size size) {
    final dot = _dotCenter(size);
    final h = size.height * .22 * (1 - _smooth(ms, 235, 380));
    return Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(Offset.zero & size)
      ..addRect(
        Rect.fromLTWH(
          dot.dx - size.width * .057,
          size.height * .058,
          size.width * .114,
          h,
        ),
      );
  }

  @override
  bool shouldReclip(_LiftDot oldClipper) => ms != oldClipper.ms;
}

extension OrcaTarget on Widget {
  Widget orcaSong(String? id, VoidCallback play) =>
      id == null ? this : _OrcaSong(id: id, play: play, child: this);
}

class _OrcaSong extends StatefulWidget {
  const _OrcaSong({required this.id, required this.play, required this.child});
  final String id;
  final VoidCallback play;
  final Widget child;

  @override
  State<_OrcaSong> createState() => _OrcaSongState();
}

class _OrcaSongState extends State<_OrcaSong> {
  _OrcaHomeState? _home;
  Offset _push = Offset.zero;

  @override
  void initState() {
    super.initState();
    _register();
  }

  @override
  void activate() {
    super.activate();
    _register();
  }

  void _register() {
    _home = context.findAncestorStateOfType<_OrcaHomeState>();
    _home?._cards.add(this);
  }

  @override
  void deactivate() {
    _home?._cards.remove(this);
    super.deactivate();
  }

  RenderBox get _box => context.findRenderObject()! as RenderBox;

  Rect bounds(RenderBox stage) => Rect.fromCenter(
        center:
            _box.localToGlobal(_box.size.center(Offset.zero), ancestor: stage),
        width: _box.size.width,
        height: _box.size.height,
      );

  bool visible(RenderBox stage) {
    final box = _box;
    if (!box.attached || !box.hasSize || box.size.isEmpty) return false;
    final point = bounds(stage).center;
    if (!(Offset.zero & stage.size).contains(point)) return false;
    final result = HitTestResult();
    WidgetsBinding.instance.hitTestInView(
      result,
      stage.localToGlobal(point),
      View.of(context).viewId,
    );
    return result.path.any((entry) => entry.target == box);
  }

  void press(Offset push) {
    if (_push != push) setState(() => _push = push);
  }

  @override
  Widget build(BuildContext context) => Listener(
        behavior: HitTestBehavior.translucent,
        child: Transform(
          alignment: Alignment.center,
          transform: Matrix4.translationValues(_push.dx * 9, _push.dy * 8, 0)
            ..rotateZ(_push.dx * .08)
            ..scaleByDouble(1 - .12 * _push.dy, 1 - .21 * _push.dy, 1, 1),
          child: widget.child,
        ),
      );
}
