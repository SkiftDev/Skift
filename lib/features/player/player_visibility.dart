import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

/// Includes popup routes (dialogs and bottom sheets) as well as full pages.
class PlayerRouteObserver extends RouteObserver<ModalRoute<dynamic>> {}

/// Keep the stage mounted while a drawer or another route covers it. Only the
/// top layer receives live position samples. Audio always keeps its own clock.
class PlayerVisibility extends StatefulWidget {
  const PlayerVisibility({
    required this.position,
    required this.trackId,
    required this.drawerOpen,
    required this.stage,
    required this.drawers,
    super.key,
  });

  final ValueListenable<Duration> position;
  final String trackId;
  final bool drawerOpen;
  final Widget stage;
  final Widget drawers;

  static ValueListenable<Duration> positionOf(
    BuildContext context,
    ValueListenable<Duration> fallback,
  ) =>
      context.dependOnInheritedWidgetOfExactType<_StagePosition>()?.position ??
      fallback;

  @override
  State<PlayerVisibility> createState() => _PlayerVisibilityState();
}

class _PlayerVisibilityState extends State<PlayerVisibility> with RouteAware {
  PlayerRouteObserver? _observer;
  ModalRoute<dynamic>? _route;
  bool _current = true;
  // The inherited position keeps its identity while an overlay is up. Swapping
  // the listenable would rebuild the entire layout just to pause its clocks.
  late final _position = ValueNotifier<Duration>(widget.position.value);
  ValueListenable<Duration>? _live;

  void _sample() => _position.value = widget.position.value;

  void _follow(bool visible) {
    final next = visible ? widget.position : null;
    if (identical(_live, next)) return;
    _live?.removeListener(_sample);
    _live = next;
    _live?.addListener(_sample);
    _sample();
  }
  ValueListenable<Duration>? _drawerSnapshot;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // ModalRoute also reports replacements/removals and works in standalone
    // player hosts without the app's observer.
    final route = ModalRoute.of(context);
    final observer = route?.navigator?.widget.observers
        .whereType<PlayerRouteObserver>()
        .firstOrNull;
    if (_route != route || _observer != observer) {
      _observer?.unsubscribe(this);
      _observer = observer;
      _route = route;
      if (route != null) observer?.subscribe(this, route);
    }
    _current = route?.isCurrent ?? true;
  }

  @override
  void didPushNext() => _updateCurrent(false);

  @override
  void didPopNext() => _updateCurrent(_route?.isCurrent ?? true);

  void _updateCurrent(bool current) {
    if (mounted && _current != current) setState(() => _current = current);
  }

  @override
  void didUpdateWidget(PlayerVisibility oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.trackId != widget.trackId ||
        oldWidget.position != widget.position) {
      _drawerSnapshot = null;
      _sample();
    }
  }

  @override
  void dispose() {
    _observer?.unsubscribe(this);
    _live?.removeListener(_sample);
    _position.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final routeVisible = _current && TickerMode.valuesOf(context).enabled;
    final stageVisible = routeVisible && !widget.drawerOpen;
    _follow(stageVisible);
    if (routeVisible) {
      _drawerSnapshot = null;
    } else {
      _drawerSnapshot ??= AlwaysStoppedAnimation(widget.position.value);
    }
    return Stack(
      fit: StackFit.expand,
      children: [
        RepaintBoundary(
          child: TickerMode(
            enabled: stageVisible,
            child: _StagePosition(
              position: _position,
              child: widget.stage,
            ),
          ),
        ),
        TickerMode(
          enabled: routeVisible,
          child: _StagePosition(
            position: _drawerSnapshot ?? widget.position,
            child: widget.drawers,
          ),
        ),
      ],
    );
  }
}

class _StagePosition extends InheritedWidget {
  const _StagePosition({required this.position, required super.child});

  final ValueListenable<Duration> position;

  @override
  bool updateShouldNotify(_StagePosition oldWidget) =>
      position != oldWidget.position;
}

/// Remember the physical orientation (including scratches) when covered.
/// Audio position already includes playback speed, pauses and seeks.
class DiscPlaybackAnchor {
  ({String id, Duration position, double angle})? _hidden;

  double? update({
    required bool visible,
    required String trackId,
    required Duration position,
    required double angle,
    required double radiansPerSecond,
  }) {
    if (!visible) {
      _hidden ??= (id: trackId, position: position, angle: angle);
      return null;
    }
    final anchor = _hidden;
    if (anchor == null) return null;
    _hidden = null;
    final sameTrack = anchor.id == trackId;
    final delta = sameTrack ? position - anchor.position : position;
    final initial = sameTrack ? anchor.angle : 0.0;
    return (initial + delta.inMicroseconds / 1e6 * radiansPerSecond) %
        (2 * math.pi);
  }
}
