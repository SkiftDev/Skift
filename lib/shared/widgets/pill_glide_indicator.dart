import 'dart:math' as math;

import 'package:flutter/physics.dart';
import 'package:material_ui/material_ui.dart';

/// Shared spring physics & liquid-glide stretch curve for sliding pill tabs
/// and navigation bar indicators.
abstract final class PillGlidePhysics {
  /// Velvety spring (~2.2% soft overshoot, ~390ms settle) for smooth, tactile
  /// horizontal pill travel across tabs.
  static const SpringDescription glideSpring = SpringDescription(
    mass: 1.0,
    stiffness: 205.0,
    damping: 22.0,
  );

  static const Duration stretchDuration = Duration(milliseconds: 420);

  /// C-infinity smooth mid-glide elongation envelope over `u` in `[0, 1]`.
  static double glideStretch(double u) {
    if (u <= 0.0 || u >= 1.0) return 0.0;
    final env = math.pow(math.sin(u * math.pi), 1.2).toDouble();
    return env * math.exp(-1.2 * u) * 1.35;
  }
}

/// Renders a smooth, spring-gliding active pill indicator behind a `Row` of
/// equal-width tab buttons (e.g., Classic bottom nav bar, `MinxCapsuleTabs`,
/// segmented tab switchers, range pills, and Auth segmented tabs).
class PillGlideTrack extends StatefulWidget {
  const PillGlideTrack({
    required this.count,
    required this.selectedIndex,
    required this.pillDecoration,
    required this.child,
    this.gap = 0.0,
    this.pillWidth,
    this.pillHeight,
    this.pillTop,
    this.stretchFactor = 0.14,
    this.reduceMotion = false,
    super.key,
  });

  final int count;
  final int selectedIndex;
  final Decoration pillDecoration;
  final Widget child;
  final double gap;

  /// Fixed pill width centered within each slot, or `null` to fill the slot.
  final double? pillWidth;

  /// Fixed pill height, or `null` to fill the track height.
  final double? pillHeight;

  /// Optional top offset when [pillHeight] is specified.
  final double? pillTop;

  /// Horizontal stretch ratio during mid-glide (0.0 disables stretch).
  final double stretchFactor;

  final bool reduceMotion;

  @override
  State<PillGlideTrack> createState() => _PillGlideTrackState();
}

class _PillGlideTrackState extends State<PillGlideTrack>
    with TickerProviderStateMixin {
  late final AnimationController _indexCtrl;
  late final AnimationController _stretchCtrl;

  @override
  void initState() {
    super.initState();
    final clamped =
        widget.count > 0 ? widget.selectedIndex.clamp(0, widget.count - 1) : 0;
    _indexCtrl = AnimationController.unbounded(
      vsync: this,
      value: clamped.toDouble(),
    );
    _stretchCtrl = AnimationController(
      vsync: this,
      duration: PillGlidePhysics.stretchDuration,
      value: 1.0,
    );
  }

  @override
  void didUpdateWidget(covariant PillGlideTrack oldWidget) {
    super.didUpdateWidget(oldWidget);
    final clamped =
        widget.count > 0 ? widget.selectedIndex.clamp(0, widget.count - 1) : 0;
    if (oldWidget.selectedIndex != widget.selectedIndex) {
      if (widget.reduceMotion) {
        _indexCtrl.stop();
        _indexCtrl.value = clamped.toDouble();
        _stretchCtrl.value = 1.0;
      } else {
        _indexCtrl.animateWith(
          SpringSimulation(
            PillGlidePhysics.glideSpring,
            _indexCtrl.value,
            clamped.toDouble(),
            0.0,
          ),
        );
        _stretchCtrl.forward(from: 0.0);
      }
    } else if (oldWidget.count != widget.count) {
      _indexCtrl.value = clamped.toDouble();
    }
  }

  @override
  void dispose() {
    _indexCtrl.dispose();
    _stretchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.count <= 0) return widget.child;
    final isRtl = Directionality.of(context) == TextDirection.rtl;

    return LayoutBuilder(
      builder: (context, constraints) {
        final totalWidth = constraints.maxWidth;
        if (!totalWidth.isFinite || totalWidth <= 0) {
          return widget.child;
        }
        final totalGap = widget.gap * (widget.count - 1);
        final slotWidth = (totalWidth - totalGap) / widget.count;
        final basePillW = widget.pillWidth != null
            ? math.min(widget.pillWidth!, slotWidth)
            : slotWidth;

        return Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned.fill(
              child: IgnorePointer(
                child: AnimatedBuilder(
                  animation: Listenable.merge(
                    <Listenable>[_indexCtrl, _stretchCtrl],
                  ),
                  builder: (context, _) {
                    final rawIdx = _indexCtrl.value;
                    final visualIdx =
                        isRtl ? (widget.count - 1) - rawIdx : rawIdx;
                    final stretchWave = widget.reduceMotion
                        ? 0.0
                        : PillGlidePhysics.glideStretch(_stretchCtrl.value);
                    final stretchPx =
                        basePillW * widget.stretchFactor * stretchWave;
                    final pillW = (basePillW + stretchPx)
                        .clamp(basePillW, totalWidth);
                    final slotCenter =
                        visualIdx * (slotWidth + widget.gap) + (slotWidth / 2);
                    final pillLeft =
                        (slotCenter - pillW / 2).clamp(0.0, totalWidth - pillW);

                    final pillBox = AnimatedContainer(
                      duration: widget.reduceMotion
                          ? Duration.zero
                          : const Duration(milliseconds: 220),
                      curve: Curves.easeOutCubic,
                      decoration: widget.pillDecoration,
                    );

                    if (widget.pillHeight != null) {
                      return Stack(
                        children: [
                          Positioned(
                            left: pillLeft,
                            top: widget.pillTop ?? 0.0,
                            width: pillW,
                            height: widget.pillHeight,
                            child: pillBox,
                          ),
                        ],
                      );
                    }
                    return Stack(
                      children: [
                        Positioned(
                          left: pillLeft,
                          top: 0,
                          bottom: 0,
                          width: pillW,
                          child: pillBox,
                        ),
                      ],
                    );
                  },
                ),
              ),
            ),
            widget.child,
          ],
        );
      },
    );
  }
}

/// Horizontally scrollable variable-width tab/pill strip with the same
/// spring-gliding, mid-travel-stretching active indicator as [PillGlideTrack].
class ScrollablePillGlideTrack extends StatefulWidget {
  const ScrollablePillGlideTrack({
    required this.selectedIndex,
    required this.pillDecoration,
    required this.items,
    this.gap = 2.0,
    this.stretchFactor = 0.14,
    this.reduceMotion = false,
    this.physics = const BouncingScrollPhysics(),
    super.key,
  });

  /// Active item index, or `-1` to hide the gliding pill.
  final int selectedIndex;
  final Decoration pillDecoration;
  final List<Widget> items;
  final double gap;
  final double stretchFactor;
  final bool reduceMotion;
  final ScrollPhysics physics;

  @override
  State<ScrollablePillGlideTrack> createState() =>
      _ScrollablePillGlideTrackState();
}

class _ScrollablePillGlideTrackState extends State<ScrollablePillGlideTrack>
    with TickerProviderStateMixin {
  final GlobalKey _trackKey = GlobalKey();
  late List<GlobalKey> _itemKeys;
  late final AnimationController _leftCtrl;
  late final AnimationController _widthCtrl;
  late final AnimationController _stretchCtrl;

  bool _measured = false;
  double _trackWidth = 0.0;

  @override
  void initState() {
    super.initState();
    _itemKeys = List<GlobalKey>.generate(widget.items.length, (_) => GlobalKey());
    _leftCtrl = AnimationController.unbounded(vsync: this, value: 0.0);
    _widthCtrl = AnimationController.unbounded(vsync: this, value: 0.0);
    _stretchCtrl = AnimationController(
      vsync: this,
      duration: PillGlidePhysics.stretchDuration,
      value: 1.0,
    );
    _scheduleSync(animate: false, ensureVisible: false);
  }

  @override
  void didUpdateWidget(covariant ScrollablePillGlideTrack oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.items.length != widget.items.length) {
      _itemKeys =
          List<GlobalKey>.generate(widget.items.length, (_) => GlobalKey());
      _measured = false;
      _scheduleSync(animate: false, ensureVisible: false);
    } else if (oldWidget.selectedIndex != widget.selectedIndex) {
      _scheduleSync(
        animate: _measured && !widget.reduceMotion && oldWidget.selectedIndex >= 0,
        ensureVisible: true,
      );
    }
  }

  void _scheduleSync({
    required bool animate,
    required bool ensureVisible,
  }) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _syncToSelected(animate: animate, ensureVisible: ensureVisible);
    });
  }

  void _syncToSelected({
    required bool animate,
    required bool ensureVisible,
  }) {
    final idx = widget.selectedIndex;
    if (idx < 0 || idx >= _itemKeys.length) return;
    final trackBox =
        _trackKey.currentContext?.findRenderObject() as RenderBox?;
    final itemCtx = _itemKeys[idx].currentContext;
    final itemBox = itemCtx?.findRenderObject() as RenderBox?;
    if (trackBox == null ||
        itemBox == null ||
        !trackBox.hasSize ||
        !itemBox.hasSize) {
      return;
    }

    final offset = itemBox.localToGlobal(Offset.zero, ancestor: trackBox);
    final targetLeft = offset.dx;
    final targetWidth = itemBox.size.width;
    _trackWidth = trackBox.size.width;

    if (!animate || !_measured || widget.reduceMotion) {
      _leftCtrl.stop();
      _widthCtrl.stop();
      _leftCtrl.value = targetLeft;
      _widthCtrl.value = targetWidth;
      _stretchCtrl.value = 1.0;
      if (!_measured) {
        setState(() => _measured = true);
      }
    } else {
      _leftCtrl.animateWith(
        SpringSimulation(
          PillGlidePhysics.glideSpring,
          _leftCtrl.value,
          targetLeft,
          0.0,
        ),
      );
      _widthCtrl.animateWith(
        SpringSimulation(
          PillGlidePhysics.glideSpring,
          _widthCtrl.value,
          targetWidth,
          0.0,
        ),
      );
      _stretchCtrl.forward(from: 0.0);
    }

    if (ensureVisible && itemCtx != null) {
      Scrollable.ensureVisible(
        itemCtx,
        alignment: 0.5,
        duration: widget.reduceMotion
            ? Duration.zero
            : const Duration(milliseconds: 260),
        curve: Curves.easeOutCubic,
      );
    }
  }

  @override
  void dispose() {
    _leftCtrl.dispose();
    _widthCtrl.dispose();
    _stretchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.items.isEmpty) return const SizedBox.shrink();
    final hasSelection =
        widget.selectedIndex >= 0 && widget.selectedIndex < widget.items.length;

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      physics: widget.physics,
      child: Stack(
        key: _trackKey,
        clipBehavior: Clip.none,
        children: [
          if (_measured)
            Positioned.fill(
              child: IgnorePointer(
                child: AnimatedOpacity(
                  opacity: hasSelection ? 1.0 : 0.0,
                  duration: widget.reduceMotion
                      ? Duration.zero
                      : const Duration(milliseconds: 180),
                  curve: Curves.easeOutCubic,
                  child: AnimatedBuilder(
                    animation: Listenable.merge(
                      <Listenable>[_leftCtrl, _widthCtrl, _stretchCtrl],
                    ),
                    builder: (context, _) {
                      final baseW = math.max(0.0, _widthCtrl.value);
                      final stretchWave = widget.reduceMotion
                          ? 0.0
                          : PillGlidePhysics.glideStretch(_stretchCtrl.value);
                      final stretchPx =
                          baseW * widget.stretchFactor * stretchWave;
                      final maxW =
                          _trackWidth > 0 ? _trackWidth : baseW + stretchPx;
                      final pillW = (baseW + stretchPx).clamp(0.0, maxW);
                      final center = _leftCtrl.value + baseW / 2;
                      final maxLeft = math.max(0.0, maxW - pillW);
                      final pillLeft = (center - pillW / 2).clamp(0.0, maxLeft);

                      return Stack(
                        children: [
                          Positioned(
                            left: pillLeft,
                            top: 0,
                            bottom: 0,
                            width: pillW,
                            child: AnimatedContainer(
                              duration: widget.reduceMotion
                                  ? Duration.zero
                                  : const Duration(milliseconds: 220),
                              curve: Curves.easeOutCubic,
                              decoration: widget.pillDecoration,
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ),
              ),
            ),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var i = 0; i < widget.items.length; i++) ...[
                if (i > 0 && widget.gap > 0) SizedBox(width: widget.gap),
                KeyedSubtree(
                  key: _itemKeys[i],
                  child: widget.items[i],
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}
