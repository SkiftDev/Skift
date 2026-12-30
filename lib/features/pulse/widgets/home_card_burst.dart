import 'package:flutter/physics.dart';
import 'package:material_ui/material_ui.dart';

/// One clock above the pager. Rebuilding a tile or revisiting a page must not
/// restart the entrance. Only a new feed or an explicit refresh starts it.
class HomeCardBurst extends StatefulWidget {
  const HomeCardBurst({
    required this.child,
    required this.reduceMotion,
    required this.load,
    super.key,
  });

  final Widget child;
  final bool reduceMotion;
  final int load;

  @override
  State<HomeCardBurst> createState() => _HomeCardBurstState();
}

class _HomeCardBurstState extends State<HomeCardBurst>
    with SingleTickerProviderStateMixin {
  late final _clock = AnimationController.unbounded(vsync: this);
  bool _pending = true;

  @override
  void didUpdateWidget(HomeCardBurst oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.load != widget.load) {
      _pending = true;
      _clock.value = 0;
    }
  }

  @override
  void dispose() {
    _clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final still =
        widget.reduceMotion || MediaQuery.disableAnimationsOf(context);
    final visible = TickerMode.of(context);
    return LayoutBuilder(builder: (context, bounds) {
      // The full diagonal bounds every tile's delay, including tablet layouts.
      final end = _settleMs +
          (bounds.biggest.bottomRight(Offset.zero).distance * 1.5).ceil();
      if (still) {
        _pending = false;
        if (_clock.isAnimating) _clock.stop();
      } else if (_pending && visible) {
        _pending = false;
        _clock.animateTo(end.toDouble(), duration: Duration(milliseconds: end));
      }
      return _BurstTime(
        clock: still || (!_pending && !_clock.isAnimating) ? null : _clock,
        child: widget.child,
      );
    });
  }
}

class _BurstTime extends InheritedWidget {
  const _BurstTime({required this.clock, required super.child});
  final Animation<double>? clock;

  @override
  bool updateShouldNotify(_BurstTime oldWidget) => clock != oldWidget.clock;
}

/// A small, fixed grid that shares one measurement for layout and animation.
/// Its parent supplies the height, so it never competes with the feed for drags.
class HomeCardGrid extends StatelessWidget {
  const HomeCardGrid({
    required this.columns,
    required this.gap,
    required this.children,
    this.firstTrackIndex = 0,
    super.key,
  })  : assert(columns > 0),
        assert(firstTrackIndex >= 0);

  final int columns;

  /// Skip any leading shortcut when choosing the animation origin.
  final int firstTrackIndex;
  final double gap;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final clock =
        context.dependOnInheritedWidgetOfExactType<_BurstTime>()?.clock;
    if (children.isEmpty) return const SizedBox.shrink();
    final rows = (children.length / columns).ceil();
    final origin = firstTrackIndex < children.length ? firstTrackIndex : 0;
    final rtl = Directionality.of(context) == TextDirection.rtl;
    return LayoutBuilder(builder: (context, bounds) {
      final strideX = (bounds.maxWidth + gap) / columns;
      final strideY = (bounds.maxHeight + gap) / rows;
      Widget cell(int row, int col) {
        final i = row * columns + col;
        if (i >= children.length) return const SizedBox.shrink();
        final delta = Offset(
          (col - origin % columns) * strideX * (rtl ? -1 : 1),
          (row - origin ~/ columns) * strideY,
        );
        return _BurstCard(clock: clock, delta: delta, child: children[i]);
      }

      return Column(children: [
        for (int row = 0; row < rows; row++) ...[
          if (row > 0) SizedBox(height: gap),
          Expanded(
              child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                for (int col = 0; col < columns; col++) ...[
                  if (col > 0) SizedBox(width: gap),
                  Expanded(child: cell(row, col)),
                ],
              ])),
        ],
      ]);
    });
  }
}

class _BurstCard extends StatefulWidget {
  const _BurstCard(
      {required this.clock, required this.delta, required this.child});
  final Animation<double>? clock;
  final Offset delta;
  final Widget child;

  @override
  State<_BurstCard> createState() => _BurstCardState();
}

class _BurstCardState extends State<_BurstCard> {
  // Keep artwork, gestures and playback indicators mounted when the
  // temporary filter and transform layers are removed.
  final _content = GlobalKey();

  @override
  Widget build(BuildContext context) {
    final delta = widget.delta;
    final delay = (delta.distance * 1.5).round();
    // Keep distant cards close to their slots so artwork never crosses
    // the labels of cards that have already appeared.
    final travel =
        delta.distance > 150 ? delta * (18 / delta.distance) : delta * .12;
    final time =
        widget.clock ?? const AlwaysStoppedAnimation<double>(double.infinity);
    return AnimatedBuilder(
      animation: time,
      child: RepaintBoundary(key: _content, child: widget.child),
      builder: (context, card) {
        final ms = time.value - delay;
        if (ms >= _settleMs) return card!;
        final remaining = ms <= 0 ? 1.0 : 1 - _cardEntranceSpring.x(ms / 1000);
        final fade = Curves.easeOutCubic.transform((ms / 260).clamp(0, 1));
        final scale = 1 - .22 * remaining;
        return Transform(
          alignment: Alignment.center,
          transform: Matrix4.translationValues(
            -travel.dx * remaining,
            -travel.dy * remaining,
            0,
          )..scaleByDouble(scale, scale, 1, 1),
          child: IgnorePointer(
            ignoring: fade == 0,
            child: Opacity(opacity: fade, child: card),
          ),
        );
      },
    );
  }
}

// Evaluate at frame time so high-refresh displays get continuous motion.
const _settleMs = 650;
final _cardEntranceSpring = SpringSimulation(
  const SpringDescription(mass: 1, stiffness: 210, damping: 21),
  0,
  1,
  0,
);
