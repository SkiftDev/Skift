import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../core/theme/skift_theme.dart';

/// Keeps the platform scroll physics and Flutter's refresh gesture arbitration.
class HomeRefreshIndicator extends StatefulWidget {
  const HomeRefreshIndicator({
    super.key,
    required this.onRefresh,
    required this.child,
    required this.reduceMotion,
    required this.offline,
  });

  final RefreshCallback onRefresh;
  final Widget child;
  final bool reduceMotion, offline;

  @override
  State<HomeRefreshIndicator> createState() => _HomeRefreshIndicatorState();
}

class _HomeRefreshIndicatorState extends State<HomeRefreshIndicator>
    with SingleTickerProviderStateMixin {
  static const _diameter = 32.0;
  late final _phase = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1600),
  );
  double _distance = 0;
  double _bounce = 0;
  double _pull = 0;
  bool _dragging = false;
  bool _busy = false;
  bool _exiting = false;
  bool _reduce = false;

  @override
  void dispose() {
    _phase.dispose();
    super.dispose();
  }

  void _status(RefreshIndicatorStatus? status) {
    if (!mounted) return;
    switch (status) {
      case RefreshIndicatorStatus.drag:
        _phase.reset();
        _distance = 0;
        _pull = 0;
        _busy = false;
        _exiting = false;
        _dragging = true;
      case RefreshIndicatorStatus.snap:
        _dragging = false;
        setState(() {
          _busy = true;
          _exiting = false;
          _pull = 1;
        });
        if (!_reduce) _phase.repeat();
      case RefreshIndicatorStatus.done:
      case RefreshIndicatorStatus.canceled:
        _dragging = false;
        _phase.stop();
        if (_pull > 0) {
          setState(() {
            _exiting = true;
            if (_reduce) _pull = 0;
          });
        }
      default:
        break;
    }
  }

  bool _trackPull(ScrollNotification event) {
    if (event.depth != 0 || event.metrics.axis != Axis.vertical) return false;
    final bounce =
        math.max(0.0, event.metrics.minScrollExtent - event.metrics.pixels);
    if (!_dragging) {
      if (_bounce != bounce && _pull > 0) setState(() => _bounce = bounce);
      return false;
    }
    final delta = switch (event) {
      OverscrollNotification() => event.overscroll,
      ScrollUpdateNotification() => event.scrollDelta ?? 0.0,
      _ => 0.0,
    };
    if (delta == 0) return false;
    _distance -= delta;
    // RefreshIndicator commits on release at a quarter of the viewport.
    final extent = math.max(1.0, event.metrics.viewportDimension * .25);
    final pull = (_distance / extent).clamp(0.0, 1.0);
    if (pull != _pull || bounce != _bounce) {
      setState(() {
        _bounce = bounce;
        _pull = pull;
        _busy = false;
        _exiting = false;
      });
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    _reduce = widget.reduceMotion || MediaQuery.disableAnimationsOf(context);
    final label = _busy
        ? (widget.offline ? 'Scanning library' : 'Refreshing')
        : _pull >= 1
            ? 'Release to refresh'
            : 'Pull to refresh';
    final amount = _exiting ? 0.0 : _pull;
    final ink = Theme.of(context).brightness == Brightness.dark
        ? SkiftPalette.brandCream
        : Colors.black;
    // Translate the viewport without changing its scroll metrics mid-gesture.
    // A bouncing viewport already makes space for the indicator on its own.
    return ClipRect(
      child: TweenAnimationBuilder<double>(
        tween: Tween(end: Curves.easeOutQuad.transform(amount)),
        curve: Curves.easeOutCubic,
        duration: _reduce || _dragging
            ? Duration.zero
            : const Duration(milliseconds: 220),
        child: NotificationListener<ScrollNotification>(
          onNotification: _trackPull,
          child: RefreshIndicator.noSpinner(
            onStatusChange: _status,
            onRefresh: widget.onRefresh,
            child: widget.child,
          ),
        ),
        builder: (context, reveal, feed) {
          final height = 54 * reveal;
          return Stack(
            alignment: Alignment.topCenter,
            children: [
              Transform.translate(
                offset: Offset(0, math.max(0.0, height - _bounce)),
                child: feed,
              ),
              if (reveal > 0)
                Positioned(
                  top: (height - _diameter) / 2,
                  child: IgnorePointer(
                    child: Semantics(
                      label: label,
                      liveRegion: _busy,
                      child: Opacity(
                        opacity: reveal,
                        child: SizedBox.square(
                          dimension: _diameter,
                          child: _busy
                              ? RepaintBoundary(
                                  child: CustomPaint(
                                    key: const Key('home_refresh_spokes'),
                                    painter:
                                        _RefreshSpokes(phase: _phase, ink: ink),
                                  ),
                                )
                              : Icon(
                                  _pull > .5
                                      ? Icons.arrow_upward_rounded
                                      : Icons.arrow_downward_rounded,
                                  size: 24,
                                  color: ink,
                                ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

/// The entire wheel turns, with no moving highlight or background plate.
class _RefreshSpokes extends CustomPainter {
  _RefreshSpokes({required this.phase, required this.ink})
      : super(repaint: phase);

  final Animation<double> phase;
  final Color ink;

  @override
  void paint(Canvas canvas, Size size) {
    const count = 13;
    const turn = 2 * math.pi;
    final diameter = size.shortestSide;
    final paint = Paint()
      ..strokeCap = StrokeCap.round
      ..strokeWidth = diameter * .025
      ..color = ink;
    final inner = Offset(0, -diameter * .275);
    final outer = Offset(0, -diameter * .38);
    canvas
      ..save()
      ..translate(size.width / 2, size.height / 2)
      ..rotate(turn * phase.value);
    for (var i = 0; i < count; i++) {
      canvas
        ..drawLine(inner, outer, paint)
        ..rotate(turn / count);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_RefreshSpokes oldDelegate) =>
      oldDelegate.ink != ink || oldDelegate.phase != phase;
}
