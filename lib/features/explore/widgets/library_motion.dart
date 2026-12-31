import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/providers/skift_providers.dart' show LibraryTab;

/// Lets the shell freeze its glass dock for exactly the same frames as the
/// Library pages, without rebuilding the shell on animation ticks.
class LibraryDockScope extends InheritedWidget {
  const LibraryDockScope({
    required this.controller,
    required super.child,
    super.key,
  });

  final SnapshotController? controller;

  @override
  bool updateShouldNotify(LibraryDockScope oldWidget) =>
      controller != oldWidget.controller;
}

/// The hub stays mounted so Back can return to the same visible collection.
class LibraryStage extends StatefulWidget {
  const LibraryStage({
    super.key,
    required this.hub,
    required this.detail,
    this.preview,
    required this.section,
    required this.reduceMotion,
  });

  static const openDuration = Duration(milliseconds: 350);
  static const closeDuration = Duration(milliseconds: 325);

  final Widget hub;
  final Widget? detail;

  /// Mounted outside the viewport while a collection row is pressed.
  final Widget? preview;
  final LibraryTab? section;
  final bool reduceMotion;

  @override
  State<LibraryStage> createState() => _LibraryStageState();
}

class _LibraryStageState extends State<LibraryStage>
    with SingleTickerProviderStateMixin {
  final _source = GlobalKey();
  final _target = GlobalKey();
  final _pages = SnapshotController();
  final _incoming = SnapshotController();
  SnapshotController? _dock;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final next = context
        .dependOnInheritedWidgetOfExactType<LibraryDockScope>()
        ?.controller;
    if (next == _dock) return;
    _dock?.allowSnapshotting = false;
    _dock = next;
    _dock?.allowSnapshotting = _incoming.allowSnapshotting;
  }

  void _freeze(bool value) {
    _pages.allowSnapshotting = value;
    _incoming.allowSnapshotting = value;
    _dock?.allowSnapshotting = value;
  }

  late Widget? _detail = widget.detail;
  late LibraryTab? _section = widget.section;
  _CardPath? _path;
  late final _progress = AnimationController(
    vsync: this,
    value: _detail == null ? 0 : 1,
    duration: LibraryStage.openDuration,
    reverseDuration: LibraryStage.closeDuration,
  )..addStatusListener(_settle);
  void _settle(AnimationStatus status) {
    if (status != AnimationStatus.dismissed &&
        status != AnimationStatus.completed) {
      return;
    }
    _freeze(false);
    setState(() {
      _path = null;
      _detail = widget.detail;
      _section = widget.section;
    });
  }

  Rect? _bounds(GlobalKey key) {
    final box = key.currentContext?.findRenderObject();
    final stage = context.findRenderObject();
    if (box is! RenderBox || !box.hasSize || stage is! RenderBox) return null;
    final rect = MatrixUtils.transformRect(
      box.getTransformTo(stage),
      Offset.zero & box.size,
    );
    return rect.isFinite &&
            !rect.isEmpty &&
            (Offset.zero & stage.size).contains(rect.center)
        ? rect
        : null;
  }

  @override
  void didUpdateWidget(LibraryStage oldWidget) {
    super.didUpdateWidget(oldWidget);
    final opening = widget.detail != null;
    if (!_progress.isAnimating && !widget.reduceMotion) {
      // Stop sampling the changing background before the measurement frame.
      // A cancelled press immediately restores the live dock.
      _dock?.allowSnapshotting =
          widget.preview != null || opening != (oldWidget.detail != null);
      if (widget.preview != null) {
        if (oldWidget.preview?.key != widget.preview?.key) _incoming.clear();
        _incoming.allowSnapshotting = true;
      } else if (!opening || oldWidget.preview?.key != widget.detail?.key) {
        _incoming.allowSnapshotting = false;
      }
    }
    if (opening || widget.reduceMotion) {
      _detail = widget.detail;
      _section = widget.section;
    }
    if (widget.reduceMotion) {
      _freeze(false);
      _path = null;
      _progress.value = opening ? 1 : 0;
      return;
    }
    if (opening == (oldWidget.detail != null)) return;
    if (!_progress.isAnimating) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !_progress.isAnimating) return;
        // Take both snapshots after layout, once the flying label can be
        // hidden in the source and destination. Reuse them on reversal.
        _freeze(true);
        // A preview omits the travelling title. If either endpoint isn't
        // visible, recapture the whole header for the ordinary dissolve.
        if (opening && oldWidget.preview != null) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted && _path == null) _incoming.clear();
          });
        }
        final from = _bounds(_source);
        final to = _bounds(_target);
        final landing = _target.currentWidget;
        if (from == null || to == null || landing is! _CardAnchor) return;
        // A partially scrolled title would pop out over the navigation bar.
        final viewport = _target.currentContext
            ?.findAncestorRenderObjectOfType<RenderViewport>();
        final stage = context.findRenderObject();
        if (viewport != null && stage != null) {
          final visible = MatrixUtils.transformRect(
            viewport.getTransformTo(stage),
            viewport.paintBounds,
          );
          if (!visible.inflate(.5).contains(to.topCenter) ||
              !visible.inflate(.5).contains(to.bottomCenter)) {
            return;
          }
        }
        setState(
          () => _path = _CardPath(from, to, landing.child),
        );
      });
    }
    if (opening) {
      _progress.forward();
    } else {
      _progress.reverse();
    }
  }

  @override
  void dispose() {
    _dock?.allowSnapshotting = false;
    _pages.dispose();
    _incoming.dispose();
    _progress.dispose();
    super.dispose();
  }

  Widget _page(SnapshotController controller, Widget child) {
    // Limit the two temporary fade textures on high-density displays. The
    // live subtree, travelling text and dock retain the actual display DPR.
    final media = MediaQuery.of(context);
    final ratio = media.devicePixelRatio.clamp(0.0, 2.0);
    return MediaQuery(
      data: media.copyWith(devicePixelRatio: ratio),
      child: SnapshotWidget(
        controller: controller,
        mode: SnapshotMode.permissive,
        autoresize: true,
        child: MediaQuery(data: media, child: child),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final path = _path;
    final moving = _progress.isAnimating;
    final hidden = !moving && widget.detail != null;
    final previewing = !moving &&
        !widget.reduceMotion &&
        _detail == null &&
        widget.preview != null;
    // As soon as the incoming page is visible it can accept the next
    // gesture. Finish the flight on contact so a drag never scrolls a snapshot.
    final opening = widget.detail != null;
    return AnimatedBuilder(
      animation: _progress,
      builder: (_, child) => IgnorePointer(
        ignoring:
            moving && (opening ? _progress.value < .42 : _progress.value > .58),
        child: Listener(
          onPointerDown: moving
              ? (_) {
                  if (_progress.isAnimating) _progress.value = opening ? 1 : 0;
                }
              : null,
          child: child,
        ),
      ),
      child: Flow(
        delegate: _LibraryLayers(_progress, path, previewing),
        children: [
          _page(
            _pages,
            Offstage(
              offstage: hidden,
              child: TickerMode(
                enabled: !hidden && !moving,
                child: ExcludeFocus(
                  excluding: widget.detail != null,
                  child: _RowScope(
                    section: _section,
                    anchor: _source,
                    hide: path != null,
                    child: IgnorePointer(ignoring: opening, child: widget.hub),
                  ),
                ),
              ),
            ),
          ),
          if (_detail != null || previewing)
            _page(
              _incoming,
              ExcludeSemantics(
                excluding: previewing,
                child: ExcludeFocus(
                  excluding: previewing,
                  child: TickerMode(
                    enabled: !moving && !previewing,
                    child: _CardScope(
                      anchor: _target,
                      hide: previewing || path != null,
                      child: IgnorePointer(
                        ignoring: !opening,
                        child: _detail ?? widget.preview!,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          if (path != null)
            ExcludeSemantics(
              child: RepaintBoundary(
                key: const Key('library_moving_card'),
                child: IgnorePointer(child: path.card),
              ),
            ),
        ],
      ),
    );
  }
}

double _ease(double t) => t * t * (3 - 2 * t);

double _phase(double t, double start, double end) =>
    _ease(((t - start) / (end - start)).clamp(0.0, 1.0));

class _CardPath {
  const _CardPath(this.from, this.to, this.card);
  final Rect from;
  final Rect to;
  final Widget card;

  Rect at(double progress) => Rect.lerp(from, to, _ease(progress))!;
}

/// Flow caches each child in a repaint boundary. The ticker changes the
/// composited transforms and opacity without rebuilding or laying out the list.
class _LibraryLayers extends FlowDelegate {
  _LibraryLayers(this.progress, this.path, this.previewing)
      : super(repaint: progress);
  final bool previewing;
  final Animation<double> progress;
  final _CardPath? path;

  @override
  BoxConstraints getConstraintsForChild(int i, BoxConstraints constraints) =>
      i == 2 ? BoxConstraints.tight(path!.to.size) : constraints;

  @override
  void paintChildren(FlowPaintingContext context) {
    final t = progress.value;
    // Keep both endpoints fixed, including on the measurement frame. Only
    // the shared element moves. The two pages dissolve behind it.
    // Overlap the dissolves so there is no blank frame between pages.
    final fade = _phase(t, 0, .76);
    final entry = _phase(t, .24, 1);
    context.paintChild(0, opacity: 1 - fade);
    if (context.childCount < 2) return;
    if (previewing) {
      // Zero opacity skips painting entirely. Place the page outside Flow's
      // hard clip so its snapshot is ready before the first visible frame.
      context.paintChild(
        1,
        transform: Matrix4.translationValues(context.size.width, 0, 0),
      );
      return;
    }
    context.paintChild(1, opacity: entry);
    final card = path;
    if (card == null) return;
    final rect = card.at(t);
    final scale = rect.width / card.to.width;
    context.paintChild(
      2,
      transform: Matrix4.identity()
        ..translateByDouble(rect.left, rect.top, 0, 1)
        ..scaleByDouble(scale, scale, 1, 1),
    );
  }

  @override
  bool shouldRelayout(_LibraryLayers oldDelegate) =>
      path?.to.size != oldDelegate.path?.to.size;

  @override
  bool shouldRepaint(_LibraryLayers oldDelegate) =>
      previewing != oldDelegate.previewing ||
      progress != oldDelegate.progress ||
      path != oldDelegate.path;
}

/// Marks the exact hub element that should travel to the detail header.
class LibrarySource extends StatelessWidget {
  const LibrarySource({super.key, required this.section, required this.child});
  final LibraryTab section;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<_RowScope>();
    if (scope == null || scope.section != section) return child;
    return Opacity(
      key: scope.anchor,
      opacity: scope.hide ? 0 : 1,
      child: child,
    );
  }
}

class _RowScope extends InheritedWidget {
  const _RowScope({
    required this.section,
    required this.anchor,
    required this.hide,
    required super.child,
  });
  final bool hide;
  final LibraryTab? section;
  final GlobalKey anchor;

  @override
  bool updateShouldNotify(_RowScope oldWidget) =>
      section != oldWidget.section ||
      anchor != oldWidget.anchor ||
      hide != oldWidget.hide;
}

class LibraryLanding extends StatelessWidget {
  const LibraryLanding({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<_CardScope>();
    return _CardAnchor(
      key: scope?.anchor,
      hide: scope?.hide ?? false,
      child: child,
    );
  }
}

class _CardScope extends InheritedWidget {
  const _CardScope({
    required this.anchor,
    required this.hide,
    required super.child,
  });
  final GlobalKey anchor;
  final bool hide;

  @override
  bool updateShouldNotify(_CardScope oldWidget) =>
      hide != oldWidget.hide || anchor != oldWidget.anchor;
}

class _CardAnchor extends StatelessWidget {
  const _CardAnchor({
    super.key,
    required this.hide,
    required this.child,
  });
  final bool hide;
  final Widget child;

  @override
  Widget build(BuildContext context) =>
      Opacity(opacity: hide ? 0 : 1, child: child);
}
