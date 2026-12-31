import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'classic_lab_style.dart';

import '../../../core/models/audio_fx_state.dart';
import '../../../core/theme/skift_scroll_behavior.dart';
import '../../../core/theme/skift_theme.dart';
import '../../../shared/widgets/skift_luxury_switch.dart';
import 'studio_module_svg_icons.dart';

/// Coordinates parent scroll locking while any Sound Lab adjuster (EQ meter,
/// rotary knob, precision fader, or XY pad) holds active focus.
class StudioScrollLockController {
  int _lockCount = 0;
  final ValueNotifier<bool> locked = ValueNotifier<bool>(false);

  bool get isLocked => _lockCount > 0;

  void acquire() {
    _lockCount++;
    if (_lockCount == 1) {
      locked.value = true;
    }
  }

  void release() {
    if (_lockCount <= 0) return;
    _lockCount--;
    if (_lockCount == 0) {
      locked.value = false;
    }
  }

  void dispose() {
    locked.dispose();
  }
}

/// Exposes [StudioScrollLockController] down the Sound Lab subtree so adjusters
/// can freeze vertical scrolling while focused.
class StudioScrollLockScope extends InheritedWidget {
  const StudioScrollLockScope({
    required this.controller,
    required super.child,
    super.key,
  });

  final StudioScrollLockController controller;

  static StudioScrollLockController? maybeOf(BuildContext context) {
    return context
        .getInheritedWidgetOfExactType<StudioScrollLockScope>()
        ?.controller;
  }

  @override
  bool updateShouldNotify(StudioScrollLockScope oldWidget) =>
      controller != oldWidget.controller;
}

/// Scroll physics wrapper that synchronously blocks scroll offsets whenever
/// [controller] is locked by an active EQ meter, knob, fader, or XY pad.
class StudioLockableScrollPhysics extends ScrollPhysics {
  const StudioLockableScrollPhysics({
    required this.controller,
    super.parent,
  });

  final StudioScrollLockController controller;

  @override
  StudioLockableScrollPhysics applyTo(ScrollPhysics? ancestor) {
    return StudioLockableScrollPhysics(
      controller: controller,
      parent: buildParent(ancestor),
    );
  }

  @override
  bool shouldAcceptUserOffset(ScrollMetrics position) {
    if (controller.isLocked) return false;
    return super.shouldAcceptUserOffset(position);
  }

  @override
  double applyPhysicsToUserOffset(ScrollMetrics position, double offset) {
    if (controller.isLocked) return 0.0;
    return super.applyPhysicsToUserOffset(position, offset);
  }

  @override
  bool get allowImplicitScrolling => !controller.isLocked;
}

/// Claims pointer focus synchronously on pointer down so vertical meters (10-band
/// EQ) and 2D pads (Filter XY) never surrender vertical drags to parent scroll
/// views, giving Skift EQ-like immediate meter focus.
class StudioImmediateTouchRecognizer extends OneSequenceGestureRecognizer {
  StudioImmediateTouchRecognizer({
    super.debugOwner,
    this.onDown,
    this.onMove,
    this.onUp,
    this.onCancel,
  });

  void Function(PointerDownEvent event)? onDown;
  void Function(PointerMoveEvent event)? onMove;
  void Function(PointerUpEvent event)? onUp;
  VoidCallback? onCancel;

  int? _activePointer;

  @override
  String get debugDescription => 'studio immediate touch';

  @override
  void addAllowedPointer(PointerDownEvent event) {
    if (_activePointer != null) return;
    _activePointer = event.pointer;
    startTrackingPointer(event.pointer, event.transform);
    resolve(GestureDisposition.accepted);
    onDown?.call(event);
  }

  @override
  void handleEvent(PointerEvent event) {
    if (event.pointer != _activePointer) return;
    if (event is PointerMoveEvent) {
      onMove?.call(event);
    } else if (event is PointerUpEvent) {
      _activePointer = null;
      stopTrackingPointer(event.pointer);
      onUp?.call(event);
    } else if (event is PointerCancelEvent) {
      _activePointer = null;
      stopTrackingPointer(event.pointer);
      onCancel?.call();
    }
  }

  @override
  void didStopTrackingLastPointer(int pointer) {
    if (_activePointer == pointer) {
      _activePointer = null;
    }
  }

  @override
  void dispose() {
    _activePointer = null;
    super.dispose();
  }
}

/// Miniature CNC countersunk TORX/cross screw head for studio rack faceplates.
class StudioChassisScrew extends StatelessWidget {
  const StudioChassisScrew({
    super.key,
    this.size = 7.5,
  });

  final double size;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _ChassisScrewPainter(isDark: isDark),
      ),
    );
  }
}

class _ChassisScrewPainter extends CustomPainter {
  const _ChassisScrewPainter({required this.isDark});

  final bool isDark;

  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width / 2, size.height / 2);
    final r = size.width / 2;
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: isDark
              ? [const Color(0xFF343140), const Color(0xFF100F15)]
              : [const Color(0xFFD6D0E0), const Color(0xFFF6F3FA)],
        ).createShader(Offset.zero & size),
    );
    canvas.drawCircle(
      c,
      r - 0.5,
      Paint()
        ..color = isDark
            ? Colors.white.withAlpha(28)
            : Colors.black.withAlpha(26)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.6,
    );
    final slotPaint = Paint()
      ..color = isDark ? Colors.black.withAlpha(175) : Colors.black38
      ..strokeWidth = 0.9
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(
      Offset(c.dx - r * 0.45, c.dy),
      Offset(c.dx + r * 0.45, c.dy),
      slotPaint,
    );
    canvas.drawLine(
      Offset(c.dx, c.dy - r * 0.45),
      Offset(c.dx, c.dy + r * 0.45),
      slotPaint,
    );
  }

  @override
  bool shouldRepaint(covariant _ChassisScrewPainter oldDelegate) =>
      oldDelegate.isDark != isDark;
}

/// Machined 500-series Studio FX rack module chassis with an illuminated
/// light-pipe rail, slot index engraving, 1-tap module reset, and 1U fold.
class StudioModuleCard extends StatelessWidget {
  const StudioModuleCard({
    required this.title,
    required this.accent,
    required this.active,
    required this.child,
    super.key,
    this.slotCode,
    this.icon,
    this.summaryText,
    this.trailing,
    this.onReset,
    this.collapsed = false,
    this.onToggleCollapse,
    this.bypassed = false,
  });

  final String title;
  final Color accent;
  final bool active;
  final Widget child;
  final String? slotCode;
  final StudioModuleGlyph? icon;
  final String? summaryText;
  final Widget? trailing;
  final VoidCallback? onReset;
  final bool collapsed;
  final VoidCallback? onToggleCollapse;
  final bool bypassed;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final ledLit = active && !bypassed;
    final readableAccent = isDark
        ? accent
        : HSLColor.fromColor(accent)
            .withLightness(
              (HSLColor.fromColor(accent).lightness * 0.60).clamp(0.24, 0.44),
            )
            .toColor();

    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOutCubic,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: isDark
              ? [
                  ledLit
                      ? Color.alphaBlend(
                          accent.withAlpha(16),
                          const Color(0xFF181720),
                        )
                      : const Color(0xFF15141B),
                  const Color(0xFF0C0B10),
                ]
              : [
                  tokens.surface,
                  tokens.surfaceHigh,
                ],
        ),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: ledLit
              ? readableAccent.withAlpha(isDark ? 135 : 150)
              : tokens.border.withAlpha(isDark ? 175 : 215),
          width: ledLit ? 0.95 : 0.7,
        ),
        boxShadow: isDark
            ? [
                BoxShadow(
                  color: Colors.black.withAlpha(110),
                  blurRadius: 16,
                  offset: const Offset(0, 6),
                ),
                if (ledLit)
                  BoxShadow(
                    color: accent.withAlpha(22),
                    blurRadius: 18,
                    spreadRadius: -3,
                  ),
              ]
            : [
                BoxShadow(
                  color: Colors.black.withAlpha(10),
                  blurRadius: 10,
                  offset: const Offset(0, 3),
                ),
              ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(13.5),
        child: Stack(
          children: [
            // Left vertical anodized light-pipe indicator bar
            Positioned(
              left: 0,
              top: 0,
              bottom: 0,
              width: 3,
              child: ColoredBox(
                color: ledLit
                    ? readableAccent
                    : (isDark
                        ? Colors.white.withAlpha(12)
                        : Colors.black.withAlpha(10)),
              ),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(
                13,
                10,
                12,
                collapsed ? 10 : 11,
              ),
              child: AnimatedOpacity(
                duration: const Duration(milliseconds: 180),
                opacity: bypassed ? 0.48 : 1.0,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        if (slotCode != null) ...[
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 5,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: isDark
                                  ? Colors.black.withAlpha(115)
                                  : tokens.canvas,
                              borderRadius: BorderRadius.circular(4),
                              border: Border.all(
                                color: ledLit
                                    ? readableAccent.withAlpha(120)
                                    : tokens.border.withAlpha(150),
                                width: 0.55,
                              ),
                            ),
                            child: Text(
                              slotCode!,
                              style: SkiftTheme.mono(
                                color: ledLit
                                    ? readableAccent
                                    : tokens.inkMuted,
                                size: 8.0,
                                weight: FontWeight.w800,
                              ),
                            ),
                          ),
                          const SizedBox(width: 7),
                        ],
                        AnimatedContainer(
                          duration: const Duration(milliseconds: 200),
                          width: 24,
                          height: 24,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(7),
                            color: ledLit
                                ? readableAccent.withAlpha(isDark ? 34 : 26)
                                : (isDark
                                    ? Colors.white.withAlpha(11)
                                    : tokens.canvas),
                            border: Border.all(
                              color: ledLit
                                  ? readableAccent.withAlpha(isDark ? 150 : 165)
                                  : tokens.border.withAlpha(isDark ? 125 : 175),
                              width: 0.7,
                            ),
                            boxShadow: ledLit
                                ? [
                                    BoxShadow(
                                      color: accent.withAlpha(90),
                                      blurRadius: 8,
                                      spreadRadius: -1,
                                    ),
                                  ]
                                : null,
                          ),
                          child: Center(
                            child: StudioModuleSvgIcon(
                              icon ??
                                  StudioModuleGlyph.resolveForTitle(
                                    title,
                                    slotCode: slotCode,
                                  ),
                              size: 14.5,
                              color: ledLit
                                  ? readableAccent
                                  : (isDark
                                      ? Colors.white.withAlpha(185)
                                      : tokens.inkMuted),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: onToggleCollapse == null
                                ? null
                                : () {
                                    HapticFeedback.selectionClick();
                                    onToggleCollapse!();
                                  },
                            child: Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: context.text.titleSmall?.copyWith(
                                      fontSize: 12.6,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: -0.2,
                                    ),
                                  ),
                                ),
                                if (summaryText != null &&
                                    summaryText!.isNotEmpty) ...[
                                  const SizedBox(width: 6),
                                  Flexible(
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 5.5,
                                        vertical: 1.8,
                                      ),
                                      decoration: BoxDecoration(
                                        color: isDark
                                            ? Colors.white.withAlpha(9)
                                            : tokens.canvas,
                                        borderRadius:
                                            BorderRadius.circular(4.5),
                                        border: Border.all(
                                          color: tokens.border.withAlpha(135),
                                          width: 0.5,
                                        ),
                                      ),
                                      child: Text(
                                        summaryText!,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: SkiftTheme.mono(
                                          color: ledLit
                                              ? readableAccent
                                              : tokens.inkMuted,
                                          size: 7.8,
                                          weight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                        if (active && onReset != null) ...[
                          const SizedBox(width: 6),
                          GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () {
                              HapticFeedback.lightImpact();
                              onReset!();
                            },
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6.5,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: isDark
                                    ? Colors.white.withAlpha(9)
                                    : tokens.surface,
                                borderRadius: BorderRadius.circular(5.5),
                                border: Border.all(
                                  color: readableAccent.withAlpha(115),
                                  width: 0.6,
                                ),
                              ),
                              child: Text(
                                'RST',
                                style: SkiftTheme.mono(
                                  color: readableAccent,
                                  size: 8.0,
                                  weight: FontWeight.w800,
                                ),
                              ),
                            ),
                          ),
                        ],
                        if (trailing != null) ...[
                          const SizedBox(width: 6),
                          trailing!,
                        ],
                        if (onToggleCollapse != null) ...[
                          const SizedBox(width: 5),
                          GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () {
                              HapticFeedback.selectionClick();
                              onToggleCollapse!();
                            },
                            child: Container(
                              width: 22,
                              height: 22,
                              decoration: BoxDecoration(
                                color: isDark
                                    ? Colors.white.withAlpha(8)
                                    : tokens.surface,
                                borderRadius: BorderRadius.circular(5.5),
                                border: Border.all(
                                  color: tokens.border.withAlpha(140),
                                  width: 0.55,
                                ),
                              ),
                              child: Center(
                                child: Text(
                                  collapsed ? '+' : '−',
                                  style: SkiftTheme.mono(
                                    color: tokens.inkMuted,
                                    size: 10.5,
                                    weight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    if (!collapsed) ...[
                      const SizedBox(height: 10),
                      child,
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Recessed hardware illuminated latching switch button (Tape Mode, Ping-Pong, 8D).
class StudioHardwareToggle extends StatelessWidget {
  const StudioHardwareToggle({
    required this.label,
    required this.value,
    required this.accent,
    required this.onChanged,
    super.key,
  });

  final String label;
  final bool value;
  final Color accent;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final readable = isDark
        ? accent
        : HSLColor.fromColor(accent)
            .withLightness(
              (HSLColor.fromColor(accent).lightness * 0.58).clamp(0.22, 0.42),
            )
            .toColor();

    return ToggleSquashWrap(
      value: value,
      onTap: () {
        HapticFeedback.selectionClick();
        onChanged(!value);
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 170),
        curve: Curves.easeOutCubic,
        padding: const EdgeInsets.symmetric(horizontal: 8.5, vertical: 4.5),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: value
                ? [
                    accent.withAlpha(isDark ? 46 : 36),
                    accent.withAlpha(isDark ? 22 : 18),
                  ]
                : (isDark
                    ? [const Color(0xFF211F2B), const Color(0xFF14131B)]
                    : [tokens.surface, tokens.surfaceHigh]),
          ),
          borderRadius: BorderRadius.circular(6.5),
          border: Border.all(
            color: value ? readable.withAlpha(195) : tokens.border,
            width: value ? 0.9 : 0.65,
          ),
          boxShadow: value && isDark
              ? [
                  BoxShadow(
                    color: accent.withAlpha(42),
                    blurRadius: 8,
                  ),
                ]
              : null,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 7,
              height: 3.5,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(1.5),
                color: value ? readable : tokens.inkMuted.withAlpha(75),
                boxShadow: value
                    ? [
                        BoxShadow(
                          color: accent.withAlpha(170),
                          blurRadius: 5,
                        ),
                      ]
                    : null,
              ),
            ),
            const SizedBox(width: 5.5),
            Text(
              label,
              style: SkiftTheme.mono(
                color: value ? readable : tokens.inkMuted,
                size: 8.8,
                weight: FontWeight.w800,
                letterSpacing: 0.35,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// CNC-machined anodized DAW rotary encoder with 21 laser-etched collar ticks,
/// conical brushed-metal cap, knurled outer rim, phosphor arc, XY fine drag,
/// center-detent haptics, and recessed OLED readout pill.
class StudioRotaryKnob extends StatefulWidget {
  const StudioRotaryKnob({
    required this.label,
    required this.valueText,
    required this.value,
    required this.min,
    required this.max,
    required this.defaultValue,
    required this.accent,
    required this.onChanged,
    super.key,
    this.bipolar = false,
    this.size = 54,
    this.faceBuilder,
    this.showPercent = true,
    this.percentText,
  });

  final String label;
  final String valueText;
  final double value;
  final double min;
  final double max;
  final double defaultValue;
  final Color accent;
  final ValueChanged<double> onChanged;
  /// Optional face for the Classic dashboard. Gestures stay on the same control.
  final Widget Function(double norm, double defaultNorm, bool dragging)? faceBuilder;
  final bool bipolar;
  final double size;
  final bool showPercent;
  final String? percentText;

  /// Formats any knob's live value as a Skift EQ-style percentage:
  /// signed `-100%..+100%` around [defaultValue] for [bipolar] knobs
  /// (e.g. Bass, Treble, Pitch), or `0%..100%` for unipolar knobs.
  static String formatPercent({
    required double value,
    required double min,
    required double max,
    required double defaultValue,
    required bool bipolar,
  }) {
    if (bipolar) {
      final delta = value - defaultValue;
      if (delta >= 0) {
        final posSpan = (max - defaultValue).abs();
        final pct = posSpan > 0
            ? ((delta / posSpan) * 100.0).round().clamp(0, 100)
            : 0;
        return pct == 0 ? '0%' : '+$pct%';
      } else {
        final negSpan = (defaultValue - min).abs();
        final pct = negSpan > 0
            ? ((delta.abs() / negSpan) * 100.0).round().clamp(0, 100)
            : 0;
        return pct == 0 ? '0%' : '-$pct%';
      }
    }
    final span = (max - min).abs();
    final norm = span > 0 ? ((value - min) / span).clamp(0.0, 1.0) : 0.0;
    return '${(norm * 100.0).round().clamp(0, 100)}%';
  }

  @override
  State<StudioRotaryKnob> createState() => _StudioRotaryKnobState();
}

class _StudioRotaryKnobState extends State<StudioRotaryKnob> {
  static const Duration _holdFocusDelay = Duration(milliseconds: 140);
  static const double _fullThrowPx = 136.0;

  double _lastDragX = 0;
  double _activeVal = 0;
  bool _isDragging = false;
  bool _isHoldFocused = false;
  StudioScrollLockController? _heldScrollLock;

  void _acquireScrollLock() {
    if (_heldScrollLock != null) return;
    final lock = StudioScrollLockScope.maybeOf(context);
    if (lock != null) {
      lock.acquire();
      _heldScrollLock = lock;
    }
  }

  void _releaseScrollLock() {
    _heldScrollLock?.release();
    _heldScrollLock = null;
  }

  void _beginDrag(double globalX, {required bool fromHold}) {
    _acquireScrollLock();
    _lastDragX = globalX;
    _activeVal = widget.value;
    HapticFeedback.selectionClick();
    if (!_isDragging || _isHoldFocused != fromHold) {
      setState(() {
        _isDragging = true;
        _isHoldFocused = fromHold;
      });
    }
  }

  void _applyDragX(double globalX) {
    final span = (widget.max - widget.min).abs();
    if (span <= 0) return;
    final dx = globalX - _lastDragX;
    if (dx == 0) return;
    _lastDragX = globalX;

    // Swiping left (dx < 0) decreases; swiping right (dx > 0) increases.
    final prev = _activeVal;
    var next = (prev + (dx / _fullThrowPx) * span).clamp(
      widget.min,
      widget.max,
    );

    // Gentle magnetic detent & haptic tick only when easing directly into
    // center/default so fast swipes across zero never snag at 0.
    if (widget.bipolar) {
      final detentBand = span * 0.016;
      if ((next - widget.defaultValue).abs() < detentBand &&
          (prev - widget.defaultValue).abs() >= detentBand) {
        HapticFeedback.selectionClick();
        next = widget.defaultValue;
      }
    }

    if ((next <= widget.min && prev > widget.min) ||
        (next >= widget.max && prev < widget.max)) {
      HapticFeedback.selectionClick();
    }

    _activeVal = next;
    widget.onChanged(next);
  }

  void _endDrag() {
    _releaseScrollLock();
    if (_isDragging || _isHoldFocused) {
      setState(() {
        _isDragging = false;
        _isHoldFocused = false;
      });
    }
  }

  @override
  void dispose() {
    _releaseScrollLock();
    super.dispose();
  }

  void _openNumericInput(Color readable) {
    HapticFeedback.selectionClick();
    showStudioParamInputDialog(
      context: context,
      label: widget.label,
      valueText: widget.valueText,
      value: widget.value,
      min: widget.min,
      max: widget.max,
      defaultValue: widget.defaultValue,
      accent: readable,
      onChanged: widget.onChanged,
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final span = (widget.max - widget.min).abs();
    final norm =
        span > 0 ? ((widget.value - widget.min) / span).clamp(0.0, 1.0) : 0.0;
    final defaultNorm = span > 0
        ? ((widget.defaultValue - widget.min) / span).clamp(0.0, 1.0)
        : 0.0;
    final active = (widget.value - widget.defaultValue).abs() > span * 0.008;
    final style = ClassicLabStyle.of(context);
    final readable = style?.accent ?? (isDark
        ? widget.accent
        : HSLColor.fromColor(widget.accent)
            .withLightness(
              (HSLColor.fromColor(widget.accent).lightness * 0.58)
                  .clamp(0.22, 0.42),
            )
            .toColor());

    final isPlainPercent = widget.valueText.trim().endsWith('%');
    final resolvedPercent = widget.percentText ??
        StudioRotaryKnob.formatPercent(
          value: widget.value,
          min: widget.min,
          max: widget.max,
          defaultValue: widget.defaultValue,
          bipolar: widget.bipolar,
        );
    final pillText = widget.showPercent
        ? (isPlainPercent ? widget.valueText : resolvedPercent)
        : widget.valueText;
    final showUnitSublabel = widget.showPercent && !isPlainPercent;

    return RawGestureDetector(
      behavior: HitTestBehavior.opaque,
      gestures: <Type, GestureRecognizerFactory>{
        TapGestureRecognizer:
            GestureRecognizerFactoryWithHandlers<TapGestureRecognizer>(
          () => TapGestureRecognizer(debugOwner: this),
          (instance) {
            instance.onTap = () => _openNumericInput(readable);
          },
        ),
        DoubleTapGestureRecognizer:
            GestureRecognizerFactoryWithHandlers<DoubleTapGestureRecognizer>(
          () => DoubleTapGestureRecognizer(debugOwner: this),
          (instance) {
            instance.onDoubleTap = () {
              HapticFeedback.lightImpact();
              widget.onChanged(widget.defaultValue);
            };
          },
        ),
        // Fast 140ms hold locks focus onto the knob and freezes page scrolling;
        // while held, swiping left decreases and swiping right increases.
        LongPressGestureRecognizer:
            GestureRecognizerFactoryWithHandlers<LongPressGestureRecognizer>(
          () => LongPressGestureRecognizer(
            duration: _holdFocusDelay,
            debugOwner: this,
          ),
          (instance) {
            instance.onLongPressStart =
                (d) => _beginDrag(d.globalPosition.dx, fromHold: true);
            instance.onLongPressMoveUpdate =
                (d) => _applyDragX(d.globalPosition.dx);
            instance.onLongPressEnd = (_) => _endDrag();
            instance.onLongPressCancel = _endDrag;
          },
        ),
        // Responsive horizontal swipe (6px slop vs vertical 3.5px) so deliberate
        // left/right drags engage smoothly while vertical scrolling stays safe.
        HorizontalDragGestureRecognizer: GestureRecognizerFactoryWithHandlers<
            HorizontalDragGestureRecognizer>(
          () => HorizontalDragGestureRecognizer(debugOwner: this)
            ..gestureSettings = const DeviceGestureSettings(touchSlop: 6.0),
          (instance) {
            instance.onStart =
                (d) => _beginDrag(d.globalPosition.dx, fromHold: false);
            instance.onUpdate = (d) => _applyDragX(d.globalPosition.dx);
            instance.onEnd = (_) => _endDrag();
            instance.onCancel = _endDrag;
          },
        ),
      },
      child: widget.faceBuilder?.call(norm, defaultNorm, _isDragging) ?? Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          RepaintBoundary(
            child: AnimatedScale(
              scale: _isDragging ? 1.09 : 1.0,
              duration: style?.still == true ? Duration.zero : const Duration(milliseconds: 105),
              curve: Curves.easeOutCubic,
              child: SizedBox(
                width: widget.size,
                height: widget.size,
                child: CustomPaint(
                  painter: _RotaryKnobPainter(
                    classic: style != null,
                    norm: norm,
                    defaultNorm: defaultNorm,
                    bipolar: widget.bipolar,
                    accent: readable,
                    active: active || _isDragging,
                    focused: _isDragging,
                    isDark: isDark,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            widget.label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: context.text.bodySmall?.copyWith(
              fontSize: style != null ? 12 : 9.8,
              fontWeight: FontWeight.w700,
              color: (active || _isDragging) ? tokens.ink : tokens.inkMuted,
              letterSpacing: -0.1,
            ),
          ),
          const SizedBox(height: 2),
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => _openNumericInput(readable),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 110),
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: _isDragging
                    ? readable.withAlpha(isDark ? 36 : 26)
                    : (style != null ? tokens.surfaceHigh : isDark ? const Color(0xFF07060B) : tokens.canvas),
                borderRadius: BorderRadius.circular(style != null ? 12 : 5),
                border: Border.all(
                  color: _isDragging
                      ? readable
                      : (active
                          ? readable.withAlpha(155)
                          : (isDark
                              ? Colors.white.withAlpha(24)
                              : tokens.border.withAlpha(185))),
                  width: _isDragging ? 1.0 : 0.65,
                ),
              ),
              child: Text(
                _isDragging ? '‹ $pillText ›' : pillText,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: SkiftTheme.mono(
                  color: (active || _isDragging) ? readable : tokens.inkMuted,
                  size: style != null ? 10.5 : 8.8,
                  weight: FontWeight.w800,
                ),
              ),
            ),
          ),
          if (showUnitSublabel) ...[
            const SizedBox(height: 1.5),
            Text(
              widget.valueText,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: SkiftTheme.mono(
                color: (active || _isDragging)
                    ? tokens.ink.withAlpha(185)
                    : tokens.inkMuted.withAlpha(160),
                size: style != null ? 9 : 7.6,
                weight: FontWeight.w600,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Converts between display-unit numbers (e.g. `35` for `35%` when normalized
/// 0..1) and raw model values so keyboard entry matches the visible readout.
class _StudioParamUnitCodec {
  const _StudioParamUnitCodec({
    required this.scale,
    required this.unitSuffix,
    required this.decimals,
  });

  final double scale;
  final String unitSuffix;
  final int decimals;

  static _StudioParamUnitCodec infer({
    required String valueText,
    required double min,
    required double max,
  }) {
    final trimmed = valueText.trim();
    final isNormalizedPercent =
        trimmed.endsWith('%') && min >= 0.0 && max <= 1.01;
    if (isNormalizedPercent) {
      return const _StudioParamUnitCodec(
        scale: 100.0,
        unitSuffix: '%',
        decimals: 0,
      );
    }
    if (trimmed.endsWith('st')) {
      return const _StudioParamUnitCodec(
        scale: 1.0,
        unitSuffix: 'st',
        decimals: 1,
      );
    }
    if (trimmed.endsWith('dB')) {
      return const _StudioParamUnitCodec(
        scale: 1.0,
        unitSuffix: 'dB',
        decimals: 1,
      );
    }
    if (trimmed.endsWith('Hz')) {
      return _StudioParamUnitCodec(
        scale: 1.0,
        unitSuffix: 'Hz',
        decimals: max <= 20 ? 2 : 0,
      );
    }
    if (trimmed.endsWith('ms')) {
      return const _StudioParamUnitCodec(
        scale: 1.0,
        unitSuffix: 'ms',
        decimals: 0,
      );
    }
    if (trimmed.endsWith('x')) {
      return const _StudioParamUnitCodec(
        scale: 1.0,
        unitSuffix: 'x',
        decimals: 2,
      );
    }
    if (trimmed.endsWith('%')) {
      return const _StudioParamUnitCodec(
        scale: 1.0,
        unitSuffix: '%',
        decimals: 0,
      );
    }
    if (trimmed.endsWith('s')) {
      return const _StudioParamUnitCodec(
        scale: 1.0,
        unitSuffix: 's',
        decimals: 2,
      );
    }
    return _StudioParamUnitCodec(
      scale: 1.0,
      unitSuffix: '',
      decimals: (max - min).abs() <= 5 ? 2 : 1,
    );
  }

  String formatRaw(double raw) => (raw * scale).toStringAsFixed(decimals);

  double? parseToRaw(String text) {
    final cleaned = text
        .trim()
        .replaceAll(',', '.')
        .replaceAll(RegExp(r'[^0-9.\-+]'), '');
    if (cleaned.isEmpty) return null;
    final parsed = double.tryParse(cleaned);
    if (parsed == null || !parsed.isFinite) return null;
    return parsed / scale;
  }
}

/// Opens a precision direct-input & slider dialog for any sound effect
/// parameter so users can type an exact numeric value or drag smoothly.
Future<void> showStudioParamInputDialog({
  required BuildContext context,
  required String label,
  required String valueText,
  required double value,
  required double min,
  required double max,
  required double defaultValue,
  required Color accent,
  required ValueChanged<double> onChanged,
  double? step,
}) async {
  await showDialog<void>(
    context: context,
    builder: (dialogContext) => _StudioParamInputDialog(
      label: label,
      valueText: valueText,
      value: value,
      min: min,
      max: max,
      defaultValue: defaultValue,
      accent: accent,
      onChanged: onChanged,
      step: step,
    ),
  );
}

class _StudioParamInputDialog extends StatefulWidget {
  const _StudioParamInputDialog({
    required this.label,
    required this.valueText,
    required this.value,
    required this.min,
    required this.max,
    required this.defaultValue,
    required this.accent,
    required this.onChanged,
    this.step,
  });

  final String label;
  final String valueText;
  final double value;
  final double min;
  final double max;
  final double defaultValue;
  final Color accent;
  final ValueChanged<double> onChanged;
  final double? step;

  @override
  State<_StudioParamInputDialog> createState() =>
      _StudioParamInputDialogState();
}

class _StudioParamInputDialogState extends State<_StudioParamInputDialog> {
  late final _StudioParamUnitCodec _codec = _StudioParamUnitCodec.infer(
    valueText: widget.valueText,
    min: widget.min,
    max: widget.max,
  );
  late double _draft = widget.value.clamp(widget.min, widget.max);
  late final TextEditingController _controller = TextEditingController(
    text: _codec.formatRaw(_draft),
  );

  double get _effectiveStep =>
      widget.step ?? ((widget.max - widget.min).abs() / 40.0);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _applyValue(double next, {bool updateText = true}) {
    final clamped = next.clamp(widget.min, widget.max);
    setState(() => _draft = clamped);
    if (updateText) {
      _controller.text = _codec.formatRaw(clamped);
      _controller.selection = TextSelection.fromPosition(
        TextPosition(offset: _controller.text.length),
      );
    }
    widget.onChanged(clamped);
  }

  void _submitTyped() {
    final parsed = _codec.parseToRaw(_controller.text);
    if (parsed != null) {
      _applyValue(parsed, updateText: false);
    }
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = widget.accent;
    final rangeText =
        '${_codec.formatRaw(widget.min)} – ${_codec.formatRaw(widget.max)}${_codec.unitSuffix.isNotEmpty ? ' ${_codec.unitSuffix}' : ''}';

    return AlertDialog(
      key: const Key('studio_param_input_dialog'),
      backgroundColor: isDark ? const Color(0xFF16141F) : tokens.sheet,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: accent.withAlpha(110), width: 0.9),
      ),
      titlePadding: const EdgeInsets.fromLTRB(20, 18, 20, 6),
      contentPadding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
      actionsPadding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
      title: Row(
        children: [
          Expanded(
            child: Text(
              widget.label,
              style: context.text.titleMedium?.copyWith(
                fontWeight: FontWeight.w800,
                color: tokens.ink,
              ),
            ),
          ),
          Text(
            rangeText,
            style: SkiftTheme.mono(
              color: tokens.inkMuted,
              size: 9.5,
              weight: FontWeight.w700,
            ),
          ),
        ],
      ),
      content: SizedBox(
        width: 280,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                _StepChipButton(
                  label: '−',
                  accent: accent,
                  onTap: () {
                    HapticFeedback.selectionClick();
                    _applyValue(_draft - _effectiveStep);
                  },
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    key: const Key('studio_param_input_field'),
                    controller: _controller,
                    autofocus: true,
                    textAlign: TextAlign.center,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                      signed: true,
                    ),
                    style: SkiftTheme.mono(
                      color: tokens.ink,
                      size: 16,
                      weight: FontWeight.w800,
                    ),
                    decoration: InputDecoration(
                      isDense: true,
                      suffixText: _codec.unitSuffix.isNotEmpty
                          ? _codec.unitSuffix
                          : null,
                      suffixStyle: SkiftTheme.mono(
                        color: accent,
                        size: 11,
                        weight: FontWeight.w800,
                      ),
                      filled: true,
                      fillColor:
                          isDark ? const Color(0xFF0B0A10) : tokens.surface,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(color: tokens.border),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(color: accent, width: 1.3),
                      ),
                    ),
                    onChanged: (rawText) {
                      final parsed = _codec.parseToRaw(rawText);
                      if (parsed != null) {
                        _applyValue(parsed, updateText: false);
                      }
                    },
                    onSubmitted: (_) => _submitTyped(),
                  ),
                ),
                const SizedBox(width: 8),
                _StepChipButton(
                  label: '+',
                  accent: accent,
                  onTap: () {
                    HapticFeedback.selectionClick();
                    _applyValue(_draft + _effectiveStep);
                  },
                ),
              ],
            ),
            const SizedBox(height: 12),
            SliderTheme(
              data: SliderTheme.of(context).copyWith(
                activeTrackColor: accent,
                inactiveTrackColor: tokens.border.withAlpha(150),
                thumbColor: accent,
                overlayColor: accent.withAlpha(36),
                trackHeight: 4,
              ),
              child: Slider(
                value: _draft.clamp(widget.min, widget.max),
                min: widget.min,
                max: widget.max,
                onChanged: (v) => _applyValue(v),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () {
            HapticFeedback.lightImpact();
            _applyValue(widget.defaultValue);
          },
          child: Text(
            'Reset',
            style: TextStyle(
              color: tokens.inkMuted,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        FilledButton(
          key: const Key('studio_param_input_apply'),
          style: FilledButton.styleFrom(
            backgroundColor: accent,
            foregroundColor: SkiftPalette.deepPlumInk,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
          ),
          onPressed: _submitTyped,
          child: const Text(
            'Apply',
            style: TextStyle(fontWeight: FontWeight.w800),
          ),
        ),
      ],
    );
  }
}

/// Easy-to-adjust horizontal FX control with precision slider, fine `−`/`+`
/// buttons, and a tappable direct numeric input pill (replaces hard-to-dial
/// small rotary knobs).
class StudioParamSliderControl extends StatelessWidget {
  const StudioParamSliderControl({
    required this.label,
    required this.valueText,
    required this.value,
    required this.min,
    required this.max,
    required this.defaultValue,
    required this.step,
    required this.accent,
    required this.onChanged,
    super.key,
  });

  final String label;
  final String valueText;
  final double value;
  final double min;
  final double max;
  final double defaultValue;
  final double step;
  final Color accent;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final span = (max - min).abs();
    final active = (value - defaultValue).abs() > span * 0.008;
    final readable = isDark
        ? accent
        : HSLColor.fromColor(accent)
            .withLightness(
              (HSLColor.fromColor(accent).lightness * 0.58).clamp(0.22, 0.42),
            )
            .toColor();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onDoubleTap: () {
                HapticFeedback.lightImpact();
                onChanged(defaultValue);
              },
              child: Text(
                label,
                style: context.text.bodySmall?.copyWith(
                  fontSize: 11.5,
                  fontWeight: active ? FontWeight.w800 : FontWeight.w700,
                  color: active ? tokens.ink : tokens.inkMuted,
                ),
              ),
            ),
            const Spacer(),
            _StepChipButton(
              label: '−',
              accent: readable,
              compact: true,
              onTap: () {
                HapticFeedback.selectionClick();
                onChanged((value - step).clamp(min, max));
              },
            ),
            const SizedBox(width: 5),
            GestureDetector(
              key: Key('fx_input_${label.toLowerCase()}'),
              behavior: HitTestBehavior.opaque,
              onTap: () {
                HapticFeedback.selectionClick();
                showStudioParamInputDialog(
                  context: context,
                  label: label,
                  valueText: valueText,
                  value: value,
                  min: min,
                  max: max,
                  defaultValue: defaultValue,
                  step: step,
                  accent: readable,
                  onChanged: onChanged,
                );
              },
              child: Container(
                constraints: const BoxConstraints(minWidth: 66),
                alignment: Alignment.center,
                padding: const EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF0A0910) : tokens.canvas,
                  borderRadius: BorderRadius.circular(7),
                  border: Border.all(
                    color: active
                        ? readable.withAlpha(165)
                        : tokens.border.withAlpha(190),
                    width: 0.8,
                  ),
                ),
                child: Text(
                  valueText,
                  maxLines: 1,
                  style: SkiftTheme.mono(
                    color: active ? readable : tokens.ink,
                    size: 10.2,
                    weight: FontWeight.w800,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 5),
            _StepChipButton(
              label: '+',
              accent: readable,
              compact: true,
              onTap: () {
                HapticFeedback.selectionClick();
                onChanged((value + step).clamp(min, max));
              },
            ),
          ],
        ),
        SizedBox(
          height: 28,
          child: SliderTheme(
            data: SliderTheme.of(context).copyWith(
              activeTrackColor: readable,
              inactiveTrackColor: tokens.border.withAlpha(isDark ? 120 : 170),
              thumbColor: readable,
              overlayColor: readable.withAlpha(32),
              trackHeight: 3.5,
              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
              overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
            ),
            child: Slider(
              key: Key('fx_slider_${label.toLowerCase()}'),
              value: value.clamp(min, max),
              min: min,
              max: max,
              onChanged: onChanged,
            ),
          ),
        ),
      ],
    );
  }
}

class _StepChipButton extends StatelessWidget {
  const _StepChipButton({
    required this.label,
    required this.accent,
    required this.onTap,
    this.compact = false,
  });

  final String label;
  final Color accent;
  final VoidCallback onTap;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final sz = compact ? 24.0 : 34.0;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        width: sz,
        height: sz,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: isDark ? Colors.white.withAlpha(10) : tokens.surfaceHigh,
          borderRadius: BorderRadius.circular(compact ? 7 : 10),
          border: Border.all(
            color: tokens.border.withAlpha(isDark ? 150 : 200),
            width: 0.7,
          ),
        ),
        child: Text(
          label,
          style: SkiftTheme.mono(
            color: tokens.ink,
            size: compact ? 12.5 : 16,
            weight: FontWeight.w800,
          ),
        ),
      ),
    );
  }
}

class _RotaryKnobPainter extends CustomPainter {
  const _RotaryKnobPainter({
    required this.classic,
    required this.norm,
    required this.defaultNorm,
    required this.bipolar,
    required this.accent,
    required this.active,
    required this.focused,
    required this.isDark,
  });

  final bool classic;
  final double norm;
  final double defaultNorm;
  final bool bipolar;
  final Color accent;
  final bool active;
  final bool focused;
  final bool isDark;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    if (classic) {
      final r = size.width / 2;
      const start = math.pi * .75, sweep = math.pi * 1.5;
      final ring = Rect.fromCircle(center: center, radius: r - 2);
      final paint = Paint()..strokeCap = StrokeCap.round..style = PaintingStyle.stroke..strokeWidth = 3.5..color = accent.withAlpha(60);
      canvas.drawArc(ring, start, sweep, false, paint);
      canvas.drawArc(ring, start + sweep * defaultNorm, sweep * (norm - defaultNorm), false, paint..color = accent);
      canvas.drawCircle(center, r * .70, paint..style = PaintingStyle.fill..color = accent.withAlpha(focused ? 255 : 215));
      final axis = Offset.fromDirection(start + sweep * norm);
      canvas.drawLine(center + axis * (r * .25), center + axis * (r * .53), paint..color = isDark ? Colors.black : Colors.white);
      return;
    }
    final tickOuterR = size.width * 0.485;
    final arcR = size.width * 0.41;
    final moatR = size.width * 0.355;
    final dialR = size.width * 0.315;
    const startAngle = math.pi * 0.75; // 135 deg
    const sweepTotal = math.pi * 1.50; // 270 deg

    // 0. Crisp focus halo ring while knob is held/dragged
    if (focused) {
      canvas.drawCircle(
        center,
        tickOuterR + 1.0,
        Paint()
          ..color = accent.withAlpha(isDark ? 44 : 34)
          ..style = PaintingStyle.fill,
      );
      canvas.drawCircle(
        center,
        tickOuterR + 1.0,
        Paint()
          ..color = accent.withAlpha(isDark ? 195 : 165)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.25,
      );
    }

    final valueAngle = startAngle + sweepTotal * norm;
    final originAngle =
        bipolar ? startAngle + sweepTotal * defaultNorm : startAngle;
    final minLitAngle = math.min(originAngle, valueAngle);
    final maxLitAngle = math.max(originAngle, valueAngle);

    // 1. 21 radial laser-etched collar ticks around 270° travel
    const tickCount = 20;
    for (var i = 0; i <= tickCount; i++) {
      final t = i / tickCount;
      final a = startAngle + sweepTotal * t;
      final isMajor = i == 0 || i == 10 || i == tickCount;
      final inSweep =
          active && a >= minLitAngle - 0.03 && a <= maxLitAngle + 0.03;
      final inner = tickOuterR - (isMajor ? 3.2 : 1.9);
      canvas.drawLine(
        Offset(
          center.dx + math.cos(a) * inner,
          center.dy + math.sin(a) * inner,
        ),
        Offset(
          center.dx + math.cos(a) * tickOuterR,
          center.dy + math.sin(a) * tickOuterR,
        ),
        Paint()
          ..color = inSweep
              ? accent.withAlpha(220)
              : (isDark
                  ? Colors.white.withAlpha(isMajor ? 58 : 24)
                  : Colors.black.withAlpha(isMajor ? 55 : 22))
          ..strokeWidth = isMajor ? 1.15 : 0.75
          ..strokeCap = StrokeCap.round,
      );
    }

    // 2. Recessed outer value groove
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: arcR),
      startAngle,
      sweepTotal,
      false,
      Paint()
        ..color = isDark
            ? Colors.white.withAlpha(20)
            : Colors.black.withAlpha(20)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4
        ..strokeCap = StrokeCap.round,
    );

    // 3. Illuminated phosphor value arc
    final sweep = valueAngle - originAngle;
    if (sweep.abs() > 0.01) {
      if (isDark) {
        canvas.drawArc(
          Rect.fromCircle(center: center, radius: arcR),
          originAngle,
          sweep,
          false,
          Paint()
            ..color = accent.withAlpha(75)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 5.4
            ..strokeCap = StrokeCap.round
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3.5),
        );
      }
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: arcR),
        originAngle,
        sweep,
        false,
        Paint()
          ..color = accent
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.6
          ..strokeCap = StrokeCap.round,
      );
    }

    // 4. Deep countersunk anodized moat shadow
    canvas.drawCircle(
      center,
      moatR,
      Paint()
        ..color = isDark
            ? const Color(0xFF060509)
            : Colors.black.withAlpha(26),
    );

    // 5. Knurled anodized outer skirt + conical brushed-metal cap
    final capRect = Rect.fromCircle(center: center, radius: dialR);
    canvas.drawCircle(
      center,
      dialR,
      Paint()
        ..shader = SweepGradient(
          colors: isDark
              ? const [
                  Color(0xFF1E1C27),
                  Color(0xFF343143),
                  Color(0xFF181620),
                  Color(0xFF302D3E),
                  Color(0xFF1E1C27),
                ]
              : const [
                  Color(0xFFE9E4F0),
                  Color(0xFFFFFFFF),
                  Color(0xFFDAD3E6),
                  Color(0xFFFAF8FD),
                  Color(0xFFE9E4F0),
                ],
        ).createShader(capRect),
    );

    // Subtle radial top-left lighting wash for 3D machined depth
    canvas.drawCircle(
      center,
      dialR,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: isDark
              ? [Colors.white.withAlpha(24), Colors.black.withAlpha(85)]
              : [Colors.white.withAlpha(110), Colors.black.withAlpha(16)],
        ).createShader(capRect),
    );

    // Knurl flutes around outer skirt
    const knurls = 24;
    for (var k = 0; k < knurls; k++) {
      final ka = (k / knurls) * math.pi * 2;
      canvas.drawLine(
        Offset(
          center.dx + math.cos(ka) * (dialR * 0.86),
          center.dy + math.sin(ka) * (dialR * 0.86),
        ),
        Offset(
          center.dx + math.cos(ka) * (dialR * 0.98),
          center.dy + math.sin(ka) * (dialR * 0.98),
        ),
        Paint()
          ..color = isDark
              ? Colors.white.withAlpha(18)
              : Colors.black.withAlpha(16)
          ..strokeWidth = 0.7,
      );
    }

    // Specular metallic rim + inner turned groove
    canvas.drawCircle(
      center,
      dialR,
      Paint()
        ..color = active
            ? accent.withAlpha(isDark ? 165 : 185)
            : (isDark ? Colors.white.withAlpha(42) : Colors.black.withAlpha(32))
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.95,
    );
    canvas.drawCircle(
      center,
      dialR * 0.62,
      Paint()
        ..color = isDark
            ? Colors.white.withAlpha(16)
            : Colors.black.withAlpha(14)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.6,
    );

    // 6. Laser-cut illuminated pointer needle & center jewel
    final p1 = Offset(
      center.dx + math.cos(valueAngle) * (dialR * 0.24),
      center.dy + math.sin(valueAngle) * (dialR * 0.24),
    );
    final p2 = Offset(
      center.dx + math.cos(valueAngle) * (dialR * 0.82),
      center.dy + math.sin(valueAngle) * (dialR * 0.82),
    );
    if (active && isDark) {
      canvas.drawLine(
        p1,
        p2,
        Paint()
          ..color = accent.withAlpha(130)
          ..strokeWidth = 3.8
          ..strokeCap = StrokeCap.round
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.5),
      );
    }
    canvas.drawLine(
      p1,
      p2,
      Paint()
        ..color = active ? accent : (isDark ? Colors.white : Colors.black87)
        ..strokeWidth = 2.0
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawCircle(
      center,
      2.1,
      Paint()
        ..color = active
            ? accent
            : (isDark ? Colors.white38 : Colors.black38),
    );
  }

  @override
  bool shouldRepaint(covariant _RotaryKnobPainter oldDelegate) {
    return oldDelegate.classic != classic ||
        oldDelegate.norm != norm ||
        oldDelegate.active != active ||
        oldDelegate.focused != focused ||
        oldDelegate.accent != accent ||
        oldDelegate.isDark != isDark;
  }
}

/// Motorized SSL/Neve-inspired horizontal console fader with recessed anodized
/// slot, 17 laser-etched scale ticks, plasma light-pipe fill, sculpted saddle
/// cap, hold-to-focus scroll lock, and double-tap reset to default.
class StudioPrecisionFader extends StatefulWidget {
  const StudioPrecisionFader({
    this.dragLabel,
    required this.label,
    required this.valueText,
    required this.value,
    required this.min,
    required this.max,
    required this.defaultValue,
    required this.accent,
    required this.onChanged,
    super.key,
    this.bipolar = false,
    this.compact = false,
  });

  final String Function(double)? dragLabel;
  final String label;
  final String valueText;
  final double value;
  final double min;
  final double max;
  final double defaultValue;
  final Color accent;
  final ValueChanged<double> onChanged;
  final bool bipolar;
  final bool compact;

  @override
  State<StudioPrecisionFader> createState() => _StudioPrecisionFaderState();
}

class _StudioPrecisionFaderState extends State<StudioPrecisionFader> {
  static const Duration _holdFocusDelay = Duration(milliseconds: 140);

  bool _isDragging = false;
  double _activeVal = 0;
  StudioScrollLockController? _heldScrollLock;

  void _acquireScrollLock() {
    if (_heldScrollLock != null) return;
    final lock = StudioScrollLockScope.maybeOf(context);
    if (lock != null) {
      lock.acquire();
      _heldScrollLock = lock;
    }
  }

  void _releaseScrollLock() {
    _heldScrollLock?.release();
    _heldScrollLock = null;
  }

  double _dragStartGlobalX = 0.0;
  double _dragStartValue = 0.0;

  void _beginFocus(double globalX) {
    _acquireScrollLock();
    _activeVal = widget.value;
    _dragStartGlobalX = globalX;
    _dragStartValue = widget.value;
    HapticFeedback.selectionClick();
    if (!_isDragging) {
      setState(() => _isDragging = true);
    }
  }

  void _endFocus() {
    _releaseScrollLock();
    if (_isDragging) {
      setState(() => _isDragging = false);
    }
  }

  void _updateFromHoldX(double globalX, double width) {
    if (!_isDragging || width <= 0) return;
    final span = (widget.max - widget.min).abs();
    if (span <= 0) return;
    final prev = _activeVal;
    final deltaX = globalX - _dragStartGlobalX;
    var next = (_dragStartValue + (deltaX / width) * span)
        .clamp(widget.min, widget.max);
    if (widget.bipolar) {
      final detentBand = span * 0.018;
      if ((next - widget.defaultValue).abs() < detentBand &&
          (prev - widget.defaultValue).abs() >= detentBand) {
        HapticFeedback.selectionClick();
        next = widget.defaultValue;
      }
    }
    if ((next - prev).abs() < 1e-6) return;
    setState(() => _activeVal = next);
    widget.onChanged(next);
  }

  @override
  void dispose() {
    _releaseScrollLock();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final span = (widget.max - widget.min).abs();
    final liveValue=_isDragging?_activeVal:widget.value;
    final liveLabel=_isDragging?(widget.dragLabel?.call(_activeVal)??_activeVal.toStringAsFixed(2)):widget.valueText;
    final norm =
        span > 0 ? ((liveValue - widget.min) / span).clamp(0.0, 1.0) : 0.0;
    final defNorm = span > 0
        ? ((widget.defaultValue - widget.min) / span).clamp(0.0, 1.0)
        : 0.0;
    final isModified = (widget.value - widget.defaultValue).abs() > span * 0.008;
    final style = ClassicLabStyle.of(context);
    final readable = style?.accent ?? (isDark
        ? widget.accent
        : HSLColor.fromColor(widget.accent)
            .withLightness(
              (HSLColor.fromColor(widget.accent).lightness * 0.58)
                  .clamp(0.22, 0.42),
            )
            .toColor());

    return Padding(
      padding: EdgeInsets.only(bottom: widget.compact ? 5 : 7),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  widget.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.bodySmall?.copyWith(
                    fontSize: style != null ? 14 : widget.compact ? 10.2 : 11.0,
                    fontWeight: FontWeight.w700,
                    color:
                        (isModified || _isDragging) ? tokens.ink : tokens.inkMuted,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  HapticFeedback.selectionClick();
                  showStudioParamInputDialog(
                    context: context,
                    label: widget.label,
                    valueText: liveLabel,
                    value: widget.value,
                    min: widget.min,
                    max: widget.max,
                    defaultValue: widget.defaultValue,
                    accent: readable,
                    onChanged: widget.onChanged,
                  );
                },
                onDoubleTap: () {
                  HapticFeedback.lightImpact();
                  widget.onChanged(widget.defaultValue);
                },
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 110),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6.5,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: _isDragging
                        ? readable.withAlpha(isDark ? 34 : 24)
                        : (style != null ? tokens.surfaceHigh : isDark ? const Color(0xFF07060B) : tokens.canvas),
                    borderRadius: BorderRadius.circular(style != null ? 12 : 5),
                    border: Border.all(
                      color: _isDragging
                          ? readable
                          : (isModified
                              ? readable.withAlpha(135)
                              : tokens.border.withAlpha(140)),
                      width: _isDragging ? 0.95 : 0.6,
                    ),
                  ),
                  child: Text(
                    liveLabel,
                    style: SkiftTheme.mono(
                      color: (isModified || _isDragging)
                          ? readable
                          : tokens.inkMuted,
                      size: style != null ? 11 : widget.compact ? 8.8 : 9.3,
                      weight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
            ],
          ),
          SizedBox(height: widget.compact ? 3 : 4),
          LayoutBuilder(
            builder: (context, constraints) {
              final width = constraints.maxWidth;
              return RawGestureDetector(
                behavior: HitTestBehavior.opaque,
                gestures: <Type, GestureRecognizerFactory>{
                  DoubleTapGestureRecognizer:
                      GestureRecognizerFactoryWithHandlers<
                          DoubleTapGestureRecognizer>(
                    () => DoubleTapGestureRecognizer(debugOwner: this),
                    (instance) {
                      instance.onDoubleTap = () {
                        HapticFeedback.lightImpact();
                        widget.onChanged(widget.defaultValue);
                      };
                    },
                  ),
                  // Focus only on hold (140 ms) so taps and instant slides
                  // never accidentally alter the slider while scrolling.
                  LongPressGestureRecognizer:
                      GestureRecognizerFactoryWithHandlers<
                          LongPressGestureRecognizer>(
                    () => LongPressGestureRecognizer(
                      duration: _holdFocusDelay,
                      debugOwner: this,
                    ),
                    (instance) {
                      instance.onLongPressStart =
                          (d) => _beginFocus(d.globalPosition.dx);
                      instance.onLongPressMoveUpdate =
                          (d) => _updateFromHoldX(d.globalPosition.dx, width);
                      instance.onLongPressEnd = (_) => _endFocus();
                      instance.onLongPressCancel = _endFocus;
                    },
                  ),
                },
                child: SizedBox(
                  height: style != null ? 40 : widget.compact ? 24 : 28,
                  width: width,
                  child: CustomPaint(
                    painter: _PrecisionFaderPainter(
                      classic: style != null,
                      norm: norm,
                      defaultNorm: defNorm,
                      bipolar: widget.bipolar,
                      accent: readable,
                      active: isModified || _isDragging,
                      focused: _isDragging,
                      isDark: isDark,
                    ),
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

class _PrecisionFaderPainter extends CustomPainter {
  const _PrecisionFaderPainter({
    required this.classic,
    required this.norm,
    required this.defaultNorm,
    required this.bipolar,
    required this.accent,
    required this.active,
    required this.focused,
    required this.isDark,
  });

  final bool classic;
  final double norm;
  final double defaultNorm;
  final bool bipolar;
  final Color accent;
  final bool active;
  final bool focused;
  final bool isDark;

  @override
  void paint(Canvas canvas, Size size) {
    final cy = size.height / 2;
    const pad = 8.5;
    final usableW = (size.width - pad * 2).clamp(1.0, double.infinity);

    if (classic) {
      final x = pad + usableW * norm;
      canvas.drawLine(Offset(pad, cy), Offset(size.width - pad, cy), Paint()..color = accent.withAlpha(50)..strokeCap = StrokeCap.round..strokeWidth = 10);
      canvas.drawLine(Offset(pad + usableW * (bipolar ? defaultNorm : 0), cy), Offset(x, cy), Paint()..color = accent..strokeCap = StrokeCap.round..strokeWidth = 10);
      canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: Offset(x, cy), width: focused ? 12 : 9, height: focused ? 36 : 30), const Radius.circular(6)), Paint()..color = accent);
      return;
    }
    // 17 precision dB-style scale ticks above & below the recessed slot
    for (var i = 0; i <= 16; i++) {
      final tx = pad + usableW * (i / 16.0);
      final isMajor = i % 4 == 0;
      final h = isMajor ? 6.2 : 4.0;
      final tickColor = isDark
          ? Colors.white.withAlpha(isMajor ? 42 : 20)
          : Colors.black.withAlpha(isMajor ? 38 : 18);
      canvas.drawLine(
        Offset(tx, cy - h),
        Offset(tx, cy - 2.6),
        Paint()
          ..color = tickColor
          ..strokeWidth = isMajor ? 1.0 : 0.75,
      );
      canvas.drawLine(
        Offset(tx, cy + 2.6),
        Offset(tx, cy + h),
        Paint()
          ..color = tickColor
          ..strokeWidth = isMajor ? 1.0 : 0.75,
      );
    }

    // Deep recessed anodized fader slot
    final railRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(pad, cy - 2.4, usableW, 4.8),
      const Radius.circular(2.4),
    );
    canvas.drawRRect(
      railRect,
      Paint()
        ..color = isDark
            ? const Color(0xFF060509)
            : Colors.black.withAlpha(28),
    );
    canvas.drawRRect(
      railRect,
      Paint()
        ..color = isDark
            ? Colors.white.withAlpha(22)
            : Colors.black.withAlpha(20)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.6,
    );

    // Default / center detent hairline tick
    final originX = bipolar ? pad + usableW * defaultNorm : pad;
    if (bipolar) {
      canvas.drawLine(
        Offset(originX, cy - 7.5),
        Offset(originX, cy + 7.5),
        Paint()
          ..color = isDark ? Colors.white38 : Colors.black38
          ..strokeWidth = 1.0,
      );
    }

    // Illuminated plasma active fill
    final thumbX = pad + usableW * norm;
    final left = math.min(originX, thumbX);
    final right = math.max(originX, thumbX);
    if (right - left > 1.0) {
      final fillRect = RRect.fromRectAndRadius(
        Rect.fromLTRB(left, cy - 2.1, right, cy + 2.1),
        const Radius.circular(2.1),
      );
      if (isDark) {
        canvas.drawRRect(
          fillRect,
          Paint()
            ..color = accent.withAlpha(95)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3.5),
        );
      }
      canvas.drawRRect(fillRect, Paint()..color = accent);
    }

    // 3D Sculpted Motorized Console Saddle Fader Cap
    final capRect = RRect.fromRectAndRadius(
      Rect.fromCenter(center: Offset(thumbX, cy), width: 16, height: 16.5),
      const Radius.circular(3.5),
    );
    if (isDark) {
      canvas.drawRRect(
        capRect.shift(const Offset(0, 1.5)),
        Paint()
          ..color = Colors.black.withAlpha(150)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.5),
      );
    }
    canvas.drawRRect(
      capRect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: isDark
              ? const [
                  Color(0xFF282534),
                  Color(0xFF433F54),
                  Color(0xFF17151F),
                  Color(0xFF3E3A4E),
                  Color(0xFF24222F),
                ]
              : const [
                  Color(0xFFE0DBE9),
                  Color(0xFFFFFFFF),
                  Color(0xFFCEC7DA),
                  Color(0xFFFAF8FD),
                  Color(0xFFE0DBE9),
                ],
        ).createShader(capRect.outerRect),
    );
    canvas.drawRRect(
      capRect,
      Paint()
        ..color = active
            ? accent.withAlpha(210)
            : (isDark ? Colors.white.withAlpha(80) : Colors.black.withAlpha(65))
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.95,
    );
    // Illuminated center hairline index on fader saddle
    if (focused) {
      canvas.drawRRect(
        capRect.inflate(2.2),
        Paint()
          ..color = accent.withAlpha(isDark ? 120 : 95)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6,
      );
    }
    canvas.drawLine(
      Offset(thumbX, cy - 5.2),
      Offset(thumbX, cy + 5.2),
      Paint()
        ..color = active ? accent : (isDark ? Colors.white70 : Colors.black54)
        ..strokeWidth = 1.5
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(covariant _PrecisionFaderPainter oldDelegate) {
    return oldDelegate.classic != classic ||
        oldDelegate.norm != norm ||
        oldDelegate.active != active ||
        oldDelegate.focused != focused ||
        oldDelegate.accent != accent ||
        oldDelegate.isDark != isDark;
  }
}

/// Recessed DAW Console segmented selector for rack buses, FX modes, and presets.
class StudioSegmentedSelector<T> extends StatelessWidget {
  const StudioSegmentedSelector({
    required this.items,
    required this.selected,
    required this.labelOf,
    required this.accent,
    required this.onSelected,
    super.key,
    this.activeDotOf,
  });

  final List<T> items;
  final T selected;
  final String Function(T) labelOf;
  final Color accent;
  final ValueChanged<T> onSelected;
  final bool Function(T)? activeDotOf;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final readable = isDark
        ? accent
        : HSLColor.fromColor(accent)
            .withLightness(
              (HSLColor.fromColor(accent).lightness * 0.58).clamp(0.22, 0.42),
            )
            .toColor();

    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF0A090E) : tokens.canvas,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: tokens.border.withAlpha(isDark ? 150 : 200),
          width: 0.65,
        ),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        physics: SkiftScrollPhysics.horizontal,
        child: Row(
          children: [
            for (var i = 0; i < items.length; i++) ...[
              if (i > 0) const SizedBox(width: 4),
              Builder(
                builder: (context) {
                  final item = items[i];
                  final isSel = item == selected;
                  final hasDot = activeDotOf?.call(item) ?? false;
                  return GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () {
                      HapticFeedback.selectionClick();
                      onSelected(item);
                    },
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 160),
                      curve: Curves.easeOutCubic,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9.5,
                        vertical: 5.5,
                      ),
                      decoration: BoxDecoration(
                        gradient: isSel
                            ? LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [
                                  accent.withAlpha(isDark ? 44 : 34),
                                  accent.withAlpha(isDark ? 20 : 18),
                                ],
                              )
                            : null,
                        color: isSel
                            ? null
                            : (isDark
                                ? Colors.white.withAlpha(5)
                                : tokens.surface),
                        borderRadius: BorderRadius.circular(7),
                        border: Border.all(
                          color: isSel
                              ? readable.withAlpha(190)
                              : Colors.transparent,
                          width: 0.75,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (hasDot) ...[
                            Container(
                              width: 5,
                              height: 5,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: readable,
                                boxShadow: isDark
                                    ? [
                                        BoxShadow(
                                          color: accent.withAlpha(160),
                                          blurRadius: 4,
                                        ),
                                      ]
                                    : null,
                              ),
                            ),
                            const SizedBox(width: 5),
                          ],
                          Text(
                            labelOf(item),
                            style: SkiftTheme.mono(
                              color: isSel ? readable : tokens.inkMuted,
                              size: 9.2,
                              weight:
                                  isSel ? FontWeight.w800 : FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Interactive FabFilter-grade 10-Band Graphic Equalizer with recessed OLED
/// FabFilter-style 10-band Graphic EQ canvas with Skift EQ-inspired vertical
/// meter focus (touching or holding a band locks page scrolling and focuses
/// that meter), miniature 3D fader caps, Bezier frequency response curve, and
/// live overlaid Resonant Sweep Filter curve.
class StudioGraphicEq10Band extends StatefulWidget {
  const StudioGraphicEq10Band({
    required this.bands,
    required this.accent,
    required this.onBandChanged,
    super.key,
    this.filterType = SweepFilterType.off,
    this.filterCutoffNorm = 1.0,
    this.filterResonanceQ = 1.0,
    this.filterAccent,
  });

  final List<double> bands;
  final Color accent;
  final void Function(int index, double gainDb) onBandChanged;
  final SweepFilterType filterType;
  final double filterCutoffNorm;
  final double filterResonanceQ;
  final Color? filterAccent;

  @override
  State<StudioGraphicEq10Band> createState() => _StudioGraphicEq10BandState();
}

class _StudioGraphicEq10BandState extends State<StudioGraphicEq10Band> {
  static const double _canvasHeight = 156.0;
  static const double _vPad = 13.0;

  int? _focusedBandIndex;
  bool _isInteracting = false;
  bool? _lockedSingleBand;
  bool _hasDragged = false;
  Offset _downPos = Offset.zero;
  Timer? _holdTimer;
  DateTime? _lastTapAt;
  int? _lastTapBand;
  StudioScrollLockController? _heldScrollLock;

  void _acquireScrollLock() {
    if (_heldScrollLock != null) return;
    final lock = StudioScrollLockScope.maybeOf(context);
    if (lock != null) {
      lock.acquire();
      _heldScrollLock = lock;
    }
  }

  void _releaseScrollLock() {
    _heldScrollLock?.release();
    _heldScrollLock = null;
  }

  int _bandIndexAt(double dx, double totalW) {
    if (totalW <= 0) return 0;
    final bandW = totalW / 10.0;
    return (dx / bandW).floor().clamp(0, 9);
  }

  double _dbAt(double dy, double totalH) {
    final usableH = (totalH - _vPad * 2).clamp(1.0, double.infinity);
    final norm = ((dy - _vPad) / usableH).clamp(0.0, 1.0);
    final db = (1.0 - norm) * 24.0 - 12.0;
    return ((db * 10.0).round() / 10.0).clamp(-12.0, 12.0);
  }

  void _applyBandDb(int idx, double nextDb) {
    final prevDb = idx < widget.bands.length ? widget.bands[idx] : 0.0;
    if ((nextDb - prevDb).abs() < 0.01) return;
    if ((prevDb < 0 && nextDb >= 0) || (prevDb > 0 && nextDb <= 0)) {
      HapticFeedback.selectionClick();
    }
    widget.onBandChanged(idx, nextDb);
  }

  void _handleDown(Offset localPos, double totalW) {
    _acquireScrollLock();
    _holdTimer?.cancel();
    final idx = _bandIndexAt(localPos.dx, totalW);
    _downPos = localPos;
    _hasDragged = false;
    _lockedSingleBand = null;
    HapticFeedback.selectionClick();
    setState(() {
      _isInteracting = true;
      _focusedBandIndex = idx;
    });
    // Short hold locks single-band vertical fader mode so sliding up/down
    // stays focused on this meter even with slight sideways thumb drift.
    _holdTimer = Timer(const Duration(milliseconds: 120), () {
      if (!mounted || !_isInteracting || _hasDragged) return;
      _lockedSingleBand = true;
      HapticFeedback.selectionClick();
    });
  }

  void _handleMove(Offset localPos, double totalW, double totalH) {
    if (!_isInteracting) return;
    final delta = localPos - _downPos;
    if (!_hasDragged && delta.distance >= 4.0) {
      _hasDragged = true;
      _holdTimer?.cancel();
      _lockedSingleBand ??= delta.dy.abs() >= delta.dx.abs() * 0.65;
    }
    if (!_hasDragged) return;

    final int targetIdx;
    if (_lockedSingleBand == true && _focusedBandIndex != null) {
      targetIdx = _focusedBandIndex!;
    } else {
      targetIdx = _bandIndexAt(localPos.dx, totalW);
      if (targetIdx != _focusedBandIndex) {
        HapticFeedback.selectionClick();
        setState(() => _focusedBandIndex = targetIdx);
      }
    }
    _applyBandDb(targetIdx, _dbAt(localPos.dy, totalH));
  }

  void _handleUp(Offset localPos, double totalW, double totalH) {
    _holdTimer?.cancel();
    final idx = _focusedBandIndex ?? _bandIndexAt(localPos.dx, totalW);
    if (!_hasDragged) {
      final now = DateTime.now();
      if (_lastTapBand == idx &&
          _lastTapAt != null &&
          now.difference(_lastTapAt!).inMilliseconds < 280) {
        _lastTapAt = null;
        _lastTapBand = null;
        HapticFeedback.lightImpact();
        widget.onBandChanged(idx, 0.0);
      } else {
        _lastTapAt = now;
        _lastTapBand = idx;
        _applyBandDb(idx, _dbAt(localPos.dy, totalH));
      }
    }
    _endInteraction();
  }

  void _endInteraction() {
    _holdTimer?.cancel();
    _releaseScrollLock();
    if (_isInteracting || _focusedBandIndex != null) {
      setState(() {
        _isInteracting = false;
        _focusedBandIndex = null;
        _lockedSingleBand = null;
        _hasDragged = false;
      });
    }
  }

  @override
  void dispose() {
    _holdTimer?.cancel();
    _releaseScrollLock();
    super.dispose();
  }

  String _formatBandDb(double db) {
    if (db.abs() < 0.05) return '0.0 dB';
    return '${db > 0 ? '+' : ''}${db.toStringAsFixed(1)} dB';
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final readable = isDark
        ? widget.accent
        : HSLColor.fromColor(widget.accent)
            .withLightness(
              (HSLColor.fromColor(widget.accent).lightness * 0.58)
                  .clamp(0.22, 0.42),
            )
            .toColor();
    final filterColor = widget.filterAccent ?? SkiftPalette.coralRed;
    final focusedIdx = _focusedBandIndex;
    final focusedDb = focusedIdx != null && focusedIdx < widget.bands.length
        ? widget.bands[focusedIdx]
        : 0.0;

    return RepaintBoundary(
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 120),
        padding: const EdgeInsets.fromLTRB(9, 10, 9, 8),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF07060B) : const Color(0xFFEAE5F2),
          borderRadius: BorderRadius.circular(11),
          border: Border.all(
            color: _isInteracting
                ? readable.withAlpha(isDark ? 215 : 190)
                : (isDark
                    ? Colors.white.withAlpha(22)
                    : tokens.border.withAlpha(205)),
            width: _isInteracting ? 1.15 : 0.75,
          ),
          boxShadow: _isInteracting && isDark
              ? [
                  BoxShadow(
                    color: readable.withAlpha(38),
                    blurRadius: 14,
                    spreadRadius: 0.5,
                  ),
                ]
              : null,
        ),
        child: Column(
          children: [
            SizedBox(
              height: _canvasHeight,
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final totalW = constraints.maxWidth;
                  final totalH = constraints.maxHeight;

                  return Stack(
                    children: [
                      Positioned.fill(
                        child: RawGestureDetector(
                          behavior: HitTestBehavior.opaque,
                          gestures: <Type, GestureRecognizerFactory>{
                            StudioImmediateTouchRecognizer:
                                GestureRecognizerFactoryWithHandlers<
                                    StudioImmediateTouchRecognizer>(
                              () => StudioImmediateTouchRecognizer(
                                debugOwner: this,
                              ),
                              (instance) {
                                instance.onDown =
                                    (e) => _handleDown(e.localPosition, totalW);
                                instance.onMove = (e) => _handleMove(
                                      e.localPosition,
                                      totalW,
                                      totalH,
                                    );
                                instance.onUp = (e) => _handleUp(
                                      e.localPosition,
                                      totalW,
                                      totalH,
                                    );
                                instance.onCancel = _endInteraction;
                              },
                            ),
                          },
                          child: CustomPaint(
                            size: Size(totalW, totalH),
                            painter: _GraphicEqCurvePainter(
                              bands: widget.bands,
                              accent: readable,
                              filterType: widget.filterType,
                              filterCutoffNorm: widget.filterCutoffNorm,
                              filterResonanceQ: widget.filterResonanceQ,
                              filterAccent: filterColor,
                              focusedBandIndex: focusedIdx,
                              isDark: isDark,
                            ),
                          ),
                        ),
                      ),
                      // Subtle etched dB margin ticks (+12 / 0 / -12)
                      Positioned(
                        left: 2,
                        top: 2,
                        bottom: 2,
                        child: IgnorePointer(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              for (final mark in const ['+12', '0', '-12'])
                                Text(
                                  mark,
                                  style: SkiftTheme.mono(
                                    color: tokens.inkMuted.withAlpha(125),
                                    size: 6.8,
                                    weight: FontWeight.w700,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                      // Live OLED band readout pill while focusing an EQ meter
                      if (focusedIdx != null)
                        Positioned(
                          top: 4,
                          right: focusedIdx < 5 ? 6 : null,
                          left: focusedIdx >= 5 ? 24 : null,
                          child: IgnorePointer(
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: isDark
                                    ? const Color(0xE60B0912)
                                    : tokens.surface.withAlpha(240),
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(
                                  color: readable.withAlpha(190),
                                  width: 0.85,
                                ),
                              ),
                              child: Text(
                                '${EqPreset.bandLabels[focusedIdx]}Hz  ${_formatBandDb(focusedDb)}',
                                style: SkiftTheme.mono(
                                  color: readable,
                                  size: 8.4,
                                  weight: FontWeight.w800,
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  );
                },
              ),
            ),
            const SizedBox(height: 5),
            Row(
              children: List.generate(10, (i) {
                final gain = i < widget.bands.length ? widget.bands[i] : 0.0;
                final modified = gain.abs() > 0.1;
                final isFocused = focusedIdx == i;
                return Expanded(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onDoubleTap: () {
                      HapticFeedback.lightImpact();
                      widget.onBandChanged(i, 0.0);
                    },
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 100),
                      padding: const EdgeInsets.symmetric(vertical: 1.5),
                      decoration: BoxDecoration(
                        color: isFocused
                            ? readable.withAlpha(isDark ? 36 : 26)
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Column(
                        children: [
                          Text(
                            EqPreset.bandLabels[i],
                            style: SkiftTheme.mono(
                              color: (isFocused || modified)
                                  ? readable
                                  : tokens.inkMuted,
                              size: 7.8,
                              weight: (isFocused || modified)
                                  ? FontWeight.w800
                                  : FontWeight.w600,
                            ),
                          ),
                          Text(
                            gain == 0
                                ? '0'
                                : '${gain > 0 ? '+' : ''}${gain.toStringAsFixed(gain % 1 == 0 ? 0 : 1)}',
                            style: SkiftTheme.mono(
                              color: isFocused
                                  ? readable
                                  : (modified
                                      ? tokens.ink
                                      : tokens.inkMuted.withAlpha(135)),
                              size: 7.2,
                              weight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              }),
            ),
          ],
        ),
      ),
    );
  }
}

class _GraphicEqCurvePainter extends CustomPainter {
  const _GraphicEqCurvePainter({
    required this.bands,
    required this.accent,
    required this.filterType,
    required this.filterCutoffNorm,
    required this.filterResonanceQ,
    required this.filterAccent,
    required this.focusedBandIndex,
    required this.isDark,
  });

  final List<double> bands;
  final Color accent;
  final SweepFilterType filterType;
  final double filterCutoffNorm;
  final double filterResonanceQ;
  final Color filterAccent;
  final int? focusedBandIndex;
  final bool isDark;

  double _filterResponseDb(double xNorm) {
    final fc = filterCutoffNorm.clamp(0.02, 0.98);
    final diff = xNorm - fc;
    final qBoost = ((filterResonanceQ - 1.0) / 17.0).clamp(0.0, 1.0) * 8.5;
    final resPeak = qBoost * math.exp(-(diff * diff) / 0.0022);

    return switch (filterType) {
      SweepFilterType.off => 0.0,
      SweepFilterType.lowpass => diff <= 0
          ? resPeak
          : (resPeak - (diff * 46.0)).clamp(-12.0, 12.0),
      SweepFilterType.highpass => diff >= 0
          ? resPeak
          : (resPeak + (diff * 46.0)).clamp(-12.0, 12.0),
      SweepFilterType.bandpass =>
        (resPeak - (diff.abs() * 34.0)).clamp(-12.0, 12.0),
      SweepFilterType.notch =>
        (-11.0 * math.exp(-(diff * diff) / (0.004 / (1.0 + qBoost * 0.2))))
            .clamp(-12.0, 12.0),
    };
  }

  @override
  void paint(Canvas canvas, Size size) {
    const vPad = 13.0;
    final usableH = size.height - vPad * 2;
    final zeroY = vPad + usableH * 0.5;
    final bandW = size.width / 10.0;

    // Focused band vertical spotlight column
    if (focusedBandIndex != null) {
      final colX = bandW * focusedBandIndex!;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(colX + 1.5, 3, bandW - 3.0, size.height - 6),
          const Radius.circular(6),
        ),
        Paint()..color = accent.withAlpha(isDark ? 24 : 20),
      );
    }

    // Horizontal reference gridlines (+12, +6, 0, -6, -12 dB)
    for (var g = 0; g <= 4; g++) {
      final y = vPad + usableH * (g / 4.0);
      final isCenter = g == 2;
      canvas.drawLine(
        Offset(0, y),
        Offset(size.width, y),
        Paint()
          ..color = isDark
              ? Colors.white.withAlpha(isCenter ? 42 : 14)
              : Colors.black.withAlpha(isCenter ? 38 : 14)
          ..strokeWidth = isCenter ? 1.0 : 0.65,
      );
    }

    // Compute 10 control points
    final pts = List<Offset>.generate(10, (i) {
      final db = (i < bands.length ? bands[i] : 0.0).clamp(-12.0, 12.0);
      final norm = (12.0 - db) / 24.0;
      return Offset(bandW * (i + 0.5), vPad + usableH * norm);
    });

    // Recessed vertical fader channels
    for (var i = 0; i < pts.length; i++) {
      final p = pts[i];
      final isFocused = focusedBandIndex == i;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: Offset(p.dx, size.height / 2),
            width: isFocused ? 4.4 : 3.0,
            height: usableH,
          ),
          Radius.circular(isFocused ? 2.2 : 1.5),
        ),
        Paint()
          ..color = isFocused
              ? accent.withAlpha(isDark ? 65 : 55)
              : (isDark
                  ? Colors.white.withAlpha(14)
                  : Colors.black.withAlpha(14)),
      );

      final db = i < bands.length ? bands[i] : 0.0;
      if (db.abs() > 0.1) {
        final top = math.min(zeroY, p.dy);
        final bot = math.max(zeroY, p.dy);
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTRB(
              p.dx - (isFocused ? 2.0 : 1.3),
              top,
              p.dx + (isFocused ? 2.0 : 1.3),
              bot,
            ),
            Radius.circular(isFocused ? 2.0 : 1.3),
          ),
          Paint()..color = accent.withAlpha(isFocused ? 235 : 170),
        );
      }
    }

    // Smooth cubic Bezier EQ response curve
    final curve = Path()..moveTo(pts.first.dx, pts.first.dy);
    for (var i = 0; i < pts.length - 1; i++) {
      final p0 = pts[i];
      final p1 = pts[i + 1];
      final midX = (p0.dx + p1.dx) / 2.0;
      curve.cubicTo(midX, p0.dy, midX, p1.dy, p1.dx, p1.dy);
    }

    // Translucent area fill between EQ curve and 0 dB centerline
    final fillPath = Path.from(curve)
      ..lineTo(pts.last.dx, zeroY)
      ..lineTo(pts.first.dx, zeroY)
      ..close();
    canvas.drawPath(
      fillPath,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            accent.withAlpha(isDark ? 68 : 54),
            accent.withAlpha(8),
            accent.withAlpha(isDark ? 48 : 38),
          ],
        ).createShader(Rect.fromLTWH(0, vPad, size.width, usableH)),
    );

    if (isDark) {
      canvas.drawPath(
        curve,
        Paint()
          ..color = accent.withAlpha(90)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 4.2
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3.5),
      );
    }
    canvas.drawPath(
      curve,
      Paint()
        ..color = accent
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.9
        ..strokeCap = StrokeCap.round,
    );

    // Live Overlaid Resonant Sweep Filter curve when active
    if (filterType != SweepFilterType.off) {
      final filterPath = Path();
      const samples = 64;
      for (var s = 0; s <= samples; s++) {
        final t = s / samples;
        final x = size.width * t;
        final db = _filterResponseDb(t);
        final y = vPad + usableH * ((12.0 - db) / 24.0);
        if (s == 0) {
          filterPath.moveTo(x, y);
        } else {
          filterPath.lineTo(x, y);
        }
      }
      if (isDark) {
        canvas.drawPath(
          filterPath,
          Paint()
            ..color = filterAccent.withAlpha(70)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 3.5
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3),
        );
      }
      canvas.drawPath(
        filterPath,
        Paint()
          ..color = filterAccent
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5,
      );
    }

    // Miniature machined fader caps on every band node
    for (var i = 0; i < pts.length; i++) {
      final p = pts[i];
      final isFocused = focusedBandIndex == i;
      final active = (i < bands.length ? bands[i] : 0.0).abs() > 0.1;
      final cap = RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: p,
          width: isFocused ? 14.5 : (active ? 11.0 : 9.0),
          height: isFocused ? 9.2 : (active ? 7.2 : 6.0),
        ),
        Radius.circular(isFocused ? 2.8 : 2.0),
      );
      if (isFocused) {
        canvas.drawRRect(
          cap.inflate(2.5),
          Paint()
            ..color = accent.withAlpha(isDark ? 95 : 75)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3.0),
        );
      }
      canvas.drawRRect(
        cap,
        Paint()..color = isDark ? const Color(0xFF252331) : Colors.white,
      );
      canvas.drawRRect(
        cap,
        Paint()
          ..color = (isFocused || active)
              ? accent
              : (isDark ? Colors.white54 : Colors.black38)
          ..style = PaintingStyle.stroke
          ..strokeWidth = isFocused ? 1.7 : (active ? 1.25 : 0.9),
      );
      if (isFocused) {
        canvas.drawLine(
          Offset(p.dx - 3.6, p.dy),
          Offset(p.dx + 3.6, p.dy),
          Paint()
            ..color = accent
            ..strokeWidth = 1.4
            ..strokeCap = StrokeCap.round,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _GraphicEqCurvePainter oldDelegate) {
    return oldDelegate.bands != bands ||
        oldDelegate.accent != accent ||
        oldDelegate.filterType != filterType ||
        oldDelegate.filterCutoffNorm != filterCutoffNorm ||
        oldDelegate.filterResonanceQ != filterResonanceQ ||
        oldDelegate.focusedBandIndex != focusedBandIndex ||
        oldDelegate.isDark != isDark;
  }
}

/// 20-segment precision LED Gain Reduction meter for Dynamics Compressor.
class StudioGrMeter extends StatelessWidget {
  const StudioGrMeter({
    required this.grDb,
    super.key,
  });

  final double grDb;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    const segments = 20;
    final litCount = ((grDb / 18.0) * segments).round().clamp(0, segments);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              'Gain Reduction (GR)',
              style: context.text.bodySmall?.copyWith(
                fontSize: 10.5,
                fontWeight: FontWeight.w700,
                color: tokens.inkMuted,
              ),
            ),
            const Spacer(),
            Text(
              grDb <= 0.05 ? '0.0 dB' : '-${grDb.toStringAsFixed(1)} dB',
              style: SkiftTheme.mono(
                color:
                    litCount > 0 ? SkiftPalette.sunnyYellow : tokens.inkMuted,
                size: 9.5,
                weight: FontWeight.w800,
              ),
            ),
          ],
        ),
        const SizedBox(height: 5),
        Row(
          children: List.generate(segments, (i) {
            final lit = i < litCount;
            final segColor = i >= 15
                ? SkiftPalette.coralRed
                : (i >= 9
                    ? SkiftPalette.sunnyYellow
                    : SkiftPalette.wordmarkLilac);
            return Expanded(
              child: Container(
                height: 7,
                margin: EdgeInsets.only(right: i == segments - 1 ? 0 : 2.0),
                decoration: BoxDecoration(
                  color: lit
                      ? segColor
                      : (isDark
                          ? Colors.white.withAlpha(16)
                          : Colors.black.withAlpha(16)),
                  borderRadius: BorderRadius.circular(1.6),
                ),
              ),
            );
          }),
        ),
      ],
    );
  }
}

/// Animated 360° Spatial & Binaural 8D Goniometer Radar visualizer showing
/// azimuth ticks, stereo dispersion cone, and live orbit trajectory.
class StudioSpatial8dRadar extends StatefulWidget {
  const StudioSpatial8dRadar({
    required this.enabled8d,
    required this.orbitHz,
    required this.pan,
    required this.stereoWidth,
    required this.accent,
    super.key,
    this.height = 108,
  });

  final bool enabled8d;
  final double orbitHz;
  final double pan;
  final double stereoWidth;
  final Color accent;
  final double height;

  @override
  State<StudioSpatial8dRadar> createState() => _StudioSpatial8dRadarState();
}

class _StudioSpatial8dRadarState extends State<StudioSpatial8dRadar>
    with SingleTickerProviderStateMixin {
  late final AnimationController _orbitCtrl;

  @override
  void initState() {
    super.initState();
    _orbitCtrl = AnimationController(
      vsync: this,
      duration: _durationFor(widget.orbitHz),
    );
    if (widget.enabled8d) _orbitCtrl.repeat();
  }

  Duration _durationFor(double hz) {
    final ms = (1000.0 / hz.clamp(0.05, 1.5)).round().clamp(650, 20000);
    return Duration(milliseconds: ms);
  }

  @override
  void didUpdateWidget(covariant StudioSpatial8dRadar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if ((oldWidget.orbitHz - widget.orbitHz).abs() > 0.002) {
      final preservedPhase = _orbitCtrl.value;
      _orbitCtrl.duration = _durationFor(widget.orbitHz);
      if (widget.enabled8d) {
        _orbitCtrl.value = preservedPhase;
        _orbitCtrl.repeat();
      }
    }
    if (oldWidget.enabled8d != widget.enabled8d) {
      if (widget.enabled8d) {
        _orbitCtrl.repeat();
      } else {
        _orbitCtrl.stop();
      }
    }
  }

  @override
  void dispose() {
    _orbitCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return RepaintBoundary(
      child: Container(
        height: widget.height,
        width: double.infinity,
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF07060B) : const Color(0xFFE7E2F0),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: widget.enabled8d
                ? widget.accent.withAlpha(140)
                : (isDark
                    ? Colors.white.withAlpha(20)
                    : tokens.border.withAlpha(200)),
            width: 0.7,
          ),
        ),
        child: Stack(
          children: [
            Positioned.fill(
              child: AnimatedBuilder(
                animation: _orbitCtrl,
                builder: (context, _) {
                  return CustomPaint(
                    painter: _SpatialRadarPainter(
                      phase: _orbitCtrl.value,
                      enabled8d: widget.enabled8d,
                      pan: widget.pan,
                      stereoWidth: widget.stereoWidth,
                      accent: widget.accent,
                      isDark: isDark,
                    ),
                  );
                },
              ),
            ),
            Positioned(
              left: 5,
              top: 4,
              child: Text(
                'L',
                style: SkiftTheme.mono(
                  color: tokens.inkMuted.withAlpha(150),
                  size: 7.2,
                  weight: FontWeight.w800,
                ),
              ),
            ),
            Positioned(
              right: 5,
              top: 4,
              child: Text(
                'R',
                style: SkiftTheme.mono(
                  color: tokens.inkMuted.withAlpha(150),
                  size: 7.2,
                  weight: FontWeight.w800,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SpatialRadarPainter extends CustomPainter {
  const _SpatialRadarPainter({
    required this.phase,
    required this.enabled8d,
    required this.pan,
    required this.stereoWidth,
    required this.accent,
    required this.isDark,
  });

  final double phase;
  final bool enabled8d;
  final double pan;
  final double stereoWidth;
  final Color accent;
  final bool isDark;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final r = math.min(size.width, size.height) * 0.40;

    final ringPaint = Paint()
      ..color = isDark
          ? Colors.white.withAlpha(22)
          : Colors.black.withAlpha(22)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.8;

    // 24 radial azimuth degree ticks around outer bezel
    for (var i = 0; i < 24; i++) {
      final a = (i / 24) * math.pi * 2;
      final isCard = i % 6 == 0;
      canvas.drawLine(
        Offset(
          center.dx + math.cos(a) * (r * (isCard ? 0.90 : 0.95)),
          center.dy + math.sin(a) * (r * (isCard ? 0.90 : 0.95)),
        ),
        Offset(
          center.dx + math.cos(a) * (r * 1.04),
          center.dy + math.sin(a) * (r * 1.04),
        ),
        Paint()
          ..color = isDark
              ? Colors.white.withAlpha(isCard ? 52 : 20)
              : Colors.black.withAlpha(isCard ? 46 : 18)
          ..strokeWidth = isCard ? 1.0 : 0.65,
      );
    }

    canvas.drawCircle(center, r, ringPaint);
    canvas.drawCircle(center, r * 0.56, ringPaint);
    canvas.drawLine(
      Offset(center.dx - r * 1.06, center.dy),
      Offset(center.dx + r * 1.06, center.dy),
      ringPaint,
    );
    canvas.drawLine(
      Offset(center.dx, center.dy - r * 1.06),
      Offset(center.dx, center.dy + r * 1.06),
      ringPaint,
    );

    // Stereo width dispersion ellipse
    final spreadRx = r * (0.28 + 0.72 * (stereoWidth / 2.0)).clamp(0.16, 1.04);
    canvas.drawOval(
      Rect.fromCenter(center: center, width: spreadRx * 2, height: r * 1.18),
      Paint()
        ..color = accent.withAlpha(enabled8d ? 44 : 26)
        ..style = PaintingStyle.fill,
    );
    canvas.drawOval(
      Rect.fromCenter(center: center, width: spreadRx * 2, height: r * 1.18),
      Paint()
        ..color = accent.withAlpha(enabled8d ? 130 : 75)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.8,
    );

    // Listener head reticle + L/R ear capsules
    canvas.drawCircle(
      center,
      4.2,
      Paint()..color = isDark ? Colors.white70 : Colors.black54,
    );
    canvas.drawLine(
      Offset(center.dx - 6.5, center.dy - 1.8),
      Offset(center.dx - 6.5, center.dy + 1.8),
      Paint()
        ..color = isDark ? Colors.white54 : Colors.black45
        ..strokeWidth = 1.6
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawLine(
      Offset(center.dx + 6.5, center.dy - 1.8),
      Offset(center.dx + 6.5, center.dy + 1.8),
      Paint()
        ..color = isDark ? Colors.white54 : Colors.black45
        ..strokeWidth = 1.6
        ..strokeCap = StrokeCap.round,
    );

    // Orbiting sound source + comet trail (8D ON) or static pan vector
    // Starts at Front (-pi/2) and sweeps clockwise Front -> Right -> Rear -> Left matching SkiftDspCore.
    final angle = enabled8d
        ? -math.pi / 2 + phase * math.pi * 2
        : -math.pi / 2 + pan * 1.15;
    if (enabled8d) {
      canvas.drawArc(
        Rect.fromCenter(center: center, width: r * 2, height: r * 1.56),
        angle - 0.95,
        0.95,
        false,
        Paint()
          ..color = accent.withAlpha(135)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.0
          ..strokeCap = StrokeCap.round,
      );
    }

    final src = Offset(
      center.dx + math.cos(angle) * r,
      center.dy + math.sin(angle) * (enabled8d ? r * 0.78 : r * 0.72),
    );
    canvas.drawLine(
      center,
      src,
      Paint()
        ..color = accent.withAlpha(90)
        ..strokeWidth = 1.0,
    );
    if (isDark) {
      canvas.drawCircle(
        src,
        8.5,
        Paint()
          ..color = accent.withAlpha(85)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4.5),
      );
    }
    canvas.drawCircle(src, 4.4, Paint()..color = accent);
    canvas.drawCircle(src, 1.7, Paint()..color = Colors.white);
  }

  @override
  bool shouldRepaint(covariant _SpatialRadarPainter oldDelegate) {
    return oldDelegate.phase != phase ||
        oldDelegate.enabled8d != enabled8d ||
        oldDelegate.pan != pan ||
        oldDelegate.stereoWidth != stereoWidth ||
        oldDelegate.accent != accent ||
        oldDelegate.isDark != isDark;
  }
}
