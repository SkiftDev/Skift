import 'package:material_ui/material_ui.dart';

/// Screen-space geometry snapshot of the active mini-player cover artwork.
class MiniPlayerCoverSnapshot {
  const MiniPlayerCoverSnapshot({
    required this.rect,
    required this.borderRadius,
    this.surface,
  });

  final Rect rect;
  final Rect? surface;
  final double borderRadius;
}

/// Marks the actual painted bar, excluding safe areas and outer margins.
class MiniPlayerSurface extends InheritedWidget {
  const MiniPlayerSurface({super.key, required super.child});

  static Rect? boundsOf(BuildContext context) {
    final element =
        context.getElementForInheritedWidgetOfExactType<MiniPlayerSurface>();
    final box = element?.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize) return null;
    final bounds = MatrixUtils.transformRect(
        box.getTransformTo(null), Offset.zero & box.size);
    return bounds.isFinite && !bounds.isEmpty ? bounds : null;
  }

  @override
  bool updateShouldNotify(MiniPlayerSurface oldWidget) => false;
}

/// Tracks mounted mini-player cover thumbnails so the Classic player route
/// can animate a GPU-composited shared-element cover directly from/to the
/// visible mini player without rebuilding the shell or duplicating thumbnails.
class MiniPlayerCoverAnchor {
  const MiniPlayerCoverAnchor._();

  static final List<_MiniPlayerCoverSlotState> _slots =
      <_MiniPlayerCoverSlotState>[];

  /// True strictly while a Classic shared-element cover flight is animating
  /// (`forward` or `reverse`). Only [MiniPlayerCoverSlot] listens to this.
  static final ValueNotifier<bool> flightActive = ValueNotifier<bool>(false);

  static void _register(_MiniPlayerCoverSlotState slot) {
    _slots.remove(slot);
    _slots.add(slot);
  }

  static void _unregister(_MiniPlayerCoverSlotState slot) {
    _slots.remove(slot);
  }

  /// Captures the global [Rect] and [borderRadius] of the topmost visible
  /// mini-player thumbnail, or `null` if no mini player is currently laid out.
  static MiniPlayerCoverSnapshot? capture() {
    for (var i = _slots.length - 1; i >= 0; i--) {
      final slot = _slots[i];
      if (!slot.mounted) continue;
      final renderObj = slot.context.findRenderObject();
      if (renderObj is! RenderBox ||
          !renderObj.attached ||
          !renderObj.hasSize) {
        continue;
      }
      final size = renderObj.size;
      if (size.width <= 1.0 || size.height <= 1.0) continue;
      final topLeft = renderObj.localToGlobal(Offset.zero);
      if (!topLeft.dx.isFinite || !topLeft.dy.isFinite) continue;
      final rect = topLeft & size;
      final view = WidgetsBinding.instance.platformDispatcher.implicitView;
      if (view != null) {
        final logical = view.physicalSize / view.devicePixelRatio;
        if (rect.right <= 0 ||
            rect.bottom <= 0 ||
            rect.left >= logical.width ||
            rect.top >= logical.height) {
          continue;
        }
      }
      return MiniPlayerCoverSnapshot(
        rect: rect,
        surface: MiniPlayerSurface.boundsOf(slot.context),
        borderRadius: slot.widget.borderRadius,
      );
    }
    return null;
  }
}

/// Wraps a mini-player cover widget to publish its live global [Rect] for
/// Mixify's shared-element cover zoom/shrink flight and hide cleanly while the
/// flying cover occupies its slot.
class MiniPlayerCoverSlot extends StatefulWidget {
  const MiniPlayerCoverSlot({
    super.key,
    required this.borderRadius,
    required this.child,
  });

  final double borderRadius;
  final Widget child;

  @override
  State<MiniPlayerCoverSlot> createState() => _MiniPlayerCoverSlotState();
}

class _MiniPlayerCoverSlotState extends State<MiniPlayerCoverSlot> {
  @override
  void initState() {
    super.initState();
    MiniPlayerCoverAnchor._register(this);
  }

  @override
  void dispose() {
    MiniPlayerCoverAnchor._unregister(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: MiniPlayerCoverAnchor.flightActive,
      child: widget.child,
      builder: (_, flying, child) {
        return Visibility(
          visible: !flying,
          maintainSize: true,
          maintainAnimation: true,
          maintainState: true,
          child: child!,
        );
      },
    );
  }
}

/// Tracks the mounted Classic Default full-player cover card so the shared
/// cover flight lands on (and lifts off from) its exact screen-space [Rect]
/// including any active swipe-down dismiss offset.
class FullPlayerCoverAnchor {
  const FullPlayerCoverAnchor._();

  static final List<_FullPlayerCoverSlotState> _slots =
      <_FullPlayerCoverSlotState>[];

  /// True strictly while the Classic Default shared-element cover is flying so
  /// the underlying cover card stays hidden until exact handoff.
  static final ValueNotifier<bool> flightActive = ValueNotifier<bool>(false);

  static void _register(_FullPlayerCoverSlotState slot) {
    _slots.remove(slot);
    _slots.add(slot);
  }

  static void _unregister(_FullPlayerCoverSlotState slot) {
    _slots.remove(slot);
  }

  static MiniPlayerCoverSnapshot? capture() {
    for (var i = _slots.length - 1; i >= 0; i--) {
      final slot = _slots[i];
      if (!slot.mounted) continue;
      final renderObj = slot.context.findRenderObject();
      if (renderObj is! RenderBox ||
          !renderObj.attached ||
          !renderObj.hasSize) {
        continue;
      }
      final size = renderObj.size;
      if (size.width <= 1.0 || size.height <= 1.0) continue;
      final topLeft = renderObj.localToGlobal(Offset.zero);
      if (!topLeft.dx.isFinite || !topLeft.dy.isFinite) continue;
      return MiniPlayerCoverSnapshot(
        rect: topLeft & size,
        borderRadius: slot.widget.borderRadius,
      );
    }
    return null;
  }
}

class FullPlayerCoverSlot extends StatefulWidget {
  const FullPlayerCoverSlot({
    super.key,
    required this.borderRadius,
    required this.child,
  });

  final double borderRadius;
  final Widget child;

  @override
  State<FullPlayerCoverSlot> createState() => _FullPlayerCoverSlotState();
}

class _FullPlayerCoverSlotState extends State<FullPlayerCoverSlot> {
  @override
  void initState() {
    super.initState();
    FullPlayerCoverAnchor._register(this);
  }

  @override
  void dispose() {
    FullPlayerCoverAnchor._unregister(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: FullPlayerCoverAnchor.flightActive,
      child: widget.child,
      builder: (_, flying, child) {
        return Visibility(
          visible: !flying,
          maintainSize: true,
          maintainAnimation: true,
          maintainState: true,
          child: child!,
        );
      },
    );
  }
}
