import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/providers/skift_providers.dart' show LibraryTab;

/// The hub stays mounted so Back can return to the same visible collection.
class LibraryStage extends StatefulWidget {
  const LibraryStage({
    super.key,
    required this.hub,
    required this.detail,
    required this.section,
    required this.reduceMotion,
  });

  final Widget hub;
  final Widget? detail;
  final LibraryTab? section;
  final bool reduceMotion;

  @override
  State<LibraryStage> createState() => _LibraryStageState();
}

class _LibraryStageState extends State<LibraryStage>
    with SingleTickerProviderStateMixin {
  final _source = GlobalKey();
  final _target = GlobalKey();
  late Widget? _detail = widget.detail;
  late LibraryTab? _section = widget.section;
  _CardPath? _path;
  late final _progress = AnimationController(
    vsync: this,
    value: _detail == null ? 0 : 1,
    duration: const Duration(milliseconds: 400),
    reverseDuration: const Duration(milliseconds: 350),
  )..addStatusListener(_settle);
  void _settle(AnimationStatus status) {
    if (status != AnimationStatus.dismissed &&
        status != AnimationStatus.completed) {
      return;
    }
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
    if (opening || widget.reduceMotion) {
      _detail = widget.detail;
      _section = widget.section;
    }
    if (widget.reduceMotion) {
      _path = null;
      _progress.value = opening ? 1 : 0;
      return;
    }
    if (opening == (oldWidget.detail != null)) return;
    if (!_progress.isAnimating) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !_progress.isAnimating) return;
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
    _progress.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final path = _path;
    final moving = _progress.isAnimating;
    final hidden = !moving && widget.detail != null;
    return IgnorePointer(
      ignoring: moving,
      child: Flow(
        delegate: _LibraryLayers(_progress, path),
        children: [
          Offstage(
            offstage: hidden,
            child: TickerMode(
              enabled: !hidden,
              child: ExcludeFocus(
                excluding: widget.detail != null,
                child: _RowScope(
                  section: _section,
                  anchor: _source,
                  hide: path != null,
                  child: widget.hub,
                ),
              ),
            ),
          ),
          if (_detail != null)
            _CardScope(
              anchor: _target,
              hide: path != null,
              child: _detail!,
            ),
          if (path != null)
            ExcludeSemantics(
              child: RepaintBoundary(
                key: const Key('library_moving_card'),
                child: path.card,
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
  _LibraryLayers(this.progress, this.path) : super(repaint: progress);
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
    final flying = path != null;
    final fade = _phase(t, 0, flying ? .60 : .72);
    final entry = _phase(t, flying ? .33 : .28, 1);
    context.paintChild(0, opacity: 1 - fade);
    if (context.childCount < 2) return;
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
      progress != oldDelegate.progress || path != oldDelegate.path;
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
