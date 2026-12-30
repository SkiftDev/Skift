import 'dart:math' as math;

import 'package:flutter/physics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/providers/skift_providers.dart';
import '../../core/theme/skift_theme.dart';

/// Shared C-infinity smooth spring & squash-and-stretch physics used across
/// all Skift toggle switches and pill toggles.
abstract final class ToggleSquashPhysics {
  /// Velvety, slightly underdamped spring (~3.3% organic overshoot, ~440ms settle)
  /// so the slide and squash phases can be felt clearly without feeling sluggish.
  static const SpringDescription slideSpring = SpringDescription(
    mass: 1.0,
    stiffness: 195.0,
    damping: 20.5,
  );

  static const Duration squashDuration = Duration(milliseconds: 560);
  static const Duration pressDuration = Duration(milliseconds: 165);

  /// Single C-infinity smooth thumb morph curve over normalized time `u` in `[0, 1]`:
  /// - Positive (`> 0`): lush mid-flight horizontal stretch & vertical slim
  /// - Negative (`< 0`): cushioned landing impact compression & vertical bulge
  /// - Exact `0.0` with zero slope at both endpoints.
  static double thumbMorph(double u) {
    if (u <= 0.0 || u >= 1.0) return 0.0;
    final env = math.pow(math.sin(u * math.pi), 1.15).toDouble();
    final wave = math.sin(u * math.pi * 2.15) * math.exp(-1.85 * u);
    return env * wave * 1.55;
  }

  /// Smooth sympathetic capsule squash peaking gently as the thumb lands.
  static double capsuleImpact(double u) {
    if (u <= 0.0 || u >= 1.0) return 0.0;
    final u2 = u * u;
    final env = math.sin(u * math.pi) * u2 * (1.0 - u);
    return env * 5.2 * math.cos((u - 0.58) * math.pi * 1.15);
  }

  /// Volume-preserving tactile button squash curve for latching toggle buttons.
  static double buttonBounce(double u) {
    if (u <= 0.0 || u >= 1.0) return 0.0;
    final env = math.pow(math.sin(u * math.pi), 1.15).toDouble();
    return env * math.sin(u * math.pi * 2.1) * math.exp(-2.0 * u) * 1.6;
  }
}

/// Reusable tactile squash-and-stretch wrapper for non-slider toggle buttons
/// (hardware latching switches, sort direction pills, etc.).
class ToggleSquashWrap extends StatefulWidget {
  const ToggleSquashWrap({
    required this.value,
    required this.child,
    this.onTap,
    this.reduceMotion = false,
    super.key,
  });

  final bool value;
  final Widget child;
  final VoidCallback? onTap;
  final bool reduceMotion;

  @override
  State<ToggleSquashWrap> createState() => _ToggleSquashWrapState();
}

class _ToggleSquashWrapState extends State<ToggleSquashWrap>
    with TickerProviderStateMixin {
  late final AnimationController _pressCtrl;
  late final AnimationController _bounceCtrl;

  @override
  void initState() {
    super.initState();
    _pressCtrl = AnimationController(
      vsync: this,
      duration: ToggleSquashPhysics.pressDuration,
      value: 0.0,
    );
    _bounceCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 480),
      value: 1.0,
    );
  }

  @override
  void didUpdateWidget(covariant ToggleSquashWrap oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.value != widget.value && !widget.reduceMotion) {
      _bounceCtrl.forward(from: 0.0);
    }
  }

  @override
  void dispose() {
    _pressCtrl.dispose();
    _bounceCtrl.dispose();
    super.dispose();
  }

  void _setPressed(bool pressed) {
    if (widget.reduceMotion) {
      _pressCtrl.value = 0.0;
      return;
    }
    _pressCtrl.animateTo(
      pressed ? 1.0 : 0.0,
      duration: ToggleSquashPhysics.pressDuration,
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    final animated = AnimatedBuilder(
      animation: Listenable.merge(<Listenable>[_pressCtrl, _bounceCtrl]),
      builder: (context, child) {
        if (widget.reduceMotion) return child!;
        final pressT = _pressCtrl.value;
        final bounce = ToggleSquashPhysics.buttonBounce(_bounceCtrl.value);
        final scaleX = 1.0 + (pressT * 0.055) + (bounce * 0.09);
        final scaleY = 1.0 - (pressT * 0.082) - (bounce * 0.115);
        return Transform(
          alignment: Alignment.center,
          transform: Matrix4.diagonal3Values(scaleX, scaleY, 1.0),
          child: child,
        );
      },
      child: widget.child,
    );

    if (widget.onTap == null) return animated;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => _setPressed(true),
      onTapCancel: () => _setPressed(false),
      onTapUp: (_) {
        _setPressed(false);
        if (!widget.reduceMotion) {
          _bounceCtrl.forward(from: 0.0);
        }
        widget.onTap?.call();
      },
      child: animated,
    );
  }
}

/// iOS 26-styled elongated pill-thumb tactile toggle switch for Skift:
/// - Sleek 58x26 capsule track (48x22 in compact mode) with tight 2px inset
///   and a signature elongated horizontal stadium pill thumb (34x22 resting)
/// - Liquid Glass press, velocity-aware drag stretch, and multi-phase
///   spring squash-and-stretch on thumb and capsule
/// - Luminance-aware thumb contrast across dark, light, minimal monochrome,
///   and custom feature accent colors
/// - Live 1:1 horizontal drag tracking & spring snap motion
///   (respects `AppSettingsState.reduceMotion`)
class SkiftLuxurySwitch extends ConsumerStatefulWidget {
  const SkiftLuxurySwitch({
    required this.value,
    this.onChanged,
    this.activeColor,
    this.semanticsLabel,
    this.compact = false,
    super.key,
  });

  final bool value;
  final ValueChanged<bool>? onChanged;
  final Color? activeColor;
  final String? semanticsLabel;
  final bool compact;

  @override
  ConsumerState<SkiftLuxurySwitch> createState() => _SkiftLuxurySwitchState();
}

class _SkiftLuxurySwitchState extends ConsumerState<SkiftLuxurySwitch>
    with TickerProviderStateMixin {
  static const double _stdWidth = 58.0;
  static const double _stdHeight = 26.0;
  static const double _stdInset = 2.0;
  static const double _stdThumbWidth = 34.0;
  static const double _stdThumbHeight = 22.0;
  static const double _stdStretchDelta = 7.4;
  static const double _stdSquashDelta = 5.4;
  static const double _stdSlimHeightDelta = 3.8;
  static const double _stdBulgeHeightDelta = 2.6;

  static const double _cmpWidth = 48.0;
  static const double _cmpHeight = 22.0;
  static const double _cmpInset = 2.0;
  static const double _cmpThumbWidth = 28.0;
  static const double _cmpThumbHeight = 18.0;
  static const double _cmpStretchDelta = 5.8;
  static const double _cmpSquashDelta = 4.2;
  static const double _cmpSlimHeightDelta = 3.0;
  static const double _cmpBulgeHeightDelta = 2.0;

  double get _width => widget.compact ? _cmpWidth : _stdWidth;
  double get _height => widget.compact ? _cmpHeight : _stdHeight;
  double get _inset => widget.compact ? _cmpInset : _stdInset;
  double get _thumbWidth => widget.compact ? _cmpThumbWidth : _stdThumbWidth;
  double get _thumbHeight => widget.compact ? _cmpThumbHeight : _stdThumbHeight;
  double get _stretchDelta =>
      widget.compact ? _cmpStretchDelta : _stdStretchDelta;
  double get _squashDelta => widget.compact ? _cmpSquashDelta : _stdSquashDelta;
  double get _slimHeightDelta =>
      widget.compact ? _cmpSlimHeightDelta : _stdSlimHeightDelta;
  double get _bulgeHeightDelta =>
      widget.compact ? _cmpBulgeHeightDelta : _stdBulgeHeightDelta;
  double get _travelDistance => _width - (_inset * 2) - _thumbWidth;

  late final AnimationController _positionCtrl;
  late final AnimationController _pressCtrl;
  late final AnimationController _squashCtrl;

  bool _dragging = false;
  late bool _lastTarget;
  double _dragStretch = 0.0;

  @override
  void initState() {
    super.initState();
    _lastTarget = widget.value;
    _positionCtrl = AnimationController.unbounded(
      vsync: this,
      value: widget.value ? 1.0 : 0.0,
    );
    _pressCtrl = AnimationController(
      vsync: this,
      duration: ToggleSquashPhysics.pressDuration,
      value: 0.0,
    );
    _squashCtrl = AnimationController(
      vsync: this,
      duration: ToggleSquashPhysics.squashDuration,
      value: 1.0,
    );
  }

  @override
  void didUpdateWidget(covariant SkiftLuxurySwitch oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.value != widget.value && !_dragging) {
      if (widget.value != _lastTarget) {
        _animateTo(widget.value);
      }
    }
  }

  @override
  void dispose() {
    _positionCtrl.dispose();
    _pressCtrl.dispose();
    _squashCtrl.dispose();
    super.dispose();
  }

  bool get _reduceMotion => ref.read(appSettingsProvider).reduceMotion;

  void _animateTo(
    bool target, {
    double velocity = 0.0,
    bool triggerSquash = true,
  }) {
    _lastTarget = target;
    _dragStretch = 0.0;
    final end = target ? 1.0 : 0.0;
    if (_reduceMotion) {
      _positionCtrl.stop();
      _positionCtrl.value = end;
      _squashCtrl.value = 1.0;
      return;
    }
    final sim = SpringSimulation(
      ToggleSquashPhysics.slideSpring,
      _positionCtrl.value,
      end,
      velocity.clamp(-6.0, 6.0),
    );
    _positionCtrl.animateWith(sim);
    if (triggerSquash) {
      _squashCtrl.forward(from: 0.0);
    }
  }

  void _setPressed(bool pressed) {
    if (_reduceMotion) {
      _pressCtrl.value = pressed ? 1.0 : 0.0;
      return;
    }
    _pressCtrl.animateTo(
      pressed ? 1.0 : 0.0,
      duration: ToggleSquashPhysics.pressDuration,
      curve: Curves.easeOutCubic,
    );
  }

  void _syncToWidgetValueNextFrame() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _dragging) return;
      final expected = widget.value ? 1.0 : 0.0;
      if ((_positionCtrl.value - expected).abs() > 0.001 &&
          !_positionCtrl.isAnimating) {
        _animateTo(widget.value, triggerSquash: false);
      }
    });
  }

  void _handleToggle() {
    final cb = widget.onChanged;
    if (cb == null) return;
    final next = !widget.value;
    _animateTo(next);
    cb(next);
    _syncToWidgetValueNextFrame();
  }

  void _handleDragStart(DragStartDetails details) {
    if (widget.onChanged == null) return;
    _dragging = true;
    _dragStretch = 0.0;
    _positionCtrl.stop();
    _squashCtrl.value = 1.0;
    _setPressed(true);
  }

  void _handleDragUpdate(DragUpdateDetails details) {
    if (!_dragging || widget.onChanged == null) return;
    final delta = details.primaryDelta ?? 0.0;
    final isRtl = Directionality.of(context) == TextDirection.rtl;
    final signedDelta = isRtl ? -delta : delta;
    _positionCtrl.value =
        (_positionCtrl.value + signedDelta / _travelDistance).clamp(0.0, 1.0);
    final instantStretch = (delta.abs() / 12.0).clamp(0.0, 0.45);
    _dragStretch = _dragStretch * 0.65 + instantStretch * 0.35;
  }

  void _handleDragCancel() {
    if (!_dragging) return;
    _dragging = false;
    _dragStretch = 0.0;
    _setPressed(false);
    _animateTo(widget.value, triggerSquash: false);
  }

  void _handleDragEnd(DragEndDetails details) {
    if (!_dragging) return;
    _dragging = false;
    _dragStretch = 0.0;
    _setPressed(false);

    final cb = widget.onChanged;
    if (cb == null) {
      _animateTo(widget.value, triggerSquash: false);
      return;
    }

    final isRtl = Directionality.of(context) == TextDirection.rtl;
    final rawVx = details.primaryVelocity ?? 0.0;
    final vx = isRtl ? -rawVx : rawVx;

    final bool next;
    if (vx > 80.0) {
      next = true;
    } else if (vx < -80.0) {
      next = false;
    } else {
      next = _positionCtrl.value >= 0.5;
    }

    final normalizedVelocity =
        (_travelDistance > 0 ? vx / _travelDistance : 0.0).clamp(-6.0, 6.0);
    _animateTo(next, velocity: normalizedVelocity);
    if (next != widget.value) {
      cb(next);
      _syncToWidgetValueNextFrame();
    }
  }

  Color _resolveActiveTrackColor(
    bool isDark,
    bool isMinimal,
    SkiftThemeTokens tokens,
  ) {
    final custom = widget.activeColor;
    if (custom != null) return tokens.remapLegacyAccent(custom);
    if (tokens.isMaterial3Expressive) {
      return isDark ? const Color(0xFF68B984) : const Color(0xFF5E9674);
    }
    if (isMinimal) {
      return tokens.resolvedMinimalToggleColor(
        isDark ? Brightness.dark : Brightness.light,
      );
    }
    if (tokens.colorScheme == AppColorScheme.sunsetPeach) {
      return isDark
          ? SkiftPalette.sunsetPeach
          : SkiftPalette.sunsetPeachDark;
    }
    if (tokens.colorScheme == AppColorScheme.emeraldGreen) {
      return isDark
          ? SkiftPalette.emeraldGreen
          : SkiftPalette.emeraldGreenDark;
    }
    return isDark
        ? const Color(0xFF9B5BF2)
        : SkiftPalette.orchidMagentaDark;
  }

  Color _resolveInactiveTrackColor(
    bool isDark,
    bool isMinimal,
    bool isExpressive,
    AppColorScheme colorScheme,
  ) {
    if (isExpressive) {
      return isDark ? const Color(0xFF302C3D) : const Color(0xFFDFD9EC);
    }
    if (isMinimal) {
      return isDark ? const Color(0xFF2C2C34) : const Color(0xFFDDD9D1);
    }
    if (colorScheme == AppColorScheme.sunsetPeach) {
      return isDark ? const Color(0xFF332924) : const Color(0xFFEBDED6);
    }
    if (colorScheme == AppColorScheme.emeraldGreen) {
      return isDark ? const Color(0xFF233028) : const Color(0xFFD6E6DC);
    }
    return isDark ? const Color(0xFF2E2B3A) : const Color(0xFFE2DFEC);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final tokens = context.tokens;
    final isMinimal = tokens.isMinimal && widget.activeColor == null;
    final reduceMotion = ref.watch(
      appSettingsProvider.select((s) => s.reduceMotion),
    );
    final active = widget.value;
    final interactive = widget.onChanged != null;
    final isRtl = Directionality.of(context) == TextDirection.rtl;

    final activeTrack = _resolveActiveTrackColor(isDark, isMinimal, tokens);
    final inactiveTrack = _resolveInactiveTrackColor(
      isDark,
      isMinimal,
      tokens.isMaterial3Expressive,
      tokens.colorScheme,
    );

    final activeTrackIsLight = activeTrack.computeLuminance() > 0.78;
    final activeThumb = activeTrackIsLight
        ? const Color(0xFF0E0E12)
        : const Color(0xFFFFFFFF);
    const inactiveThumb = Color(0xFFFFFFFF);

    final inactiveBorder = isDark
        ? Colors.white.withAlpha(20)
        : Colors.black.withAlpha(12);
    final activeBorder = activeTrackIsLight
        ? Colors.black.withAlpha(isDark ? 0 : 14)
        : Colors.white.withAlpha(isDark ? 28 : 16);

    final switchBody = AnimatedBuilder(
      animation: Listenable.merge(
        <Listenable>[_positionCtrl, _pressCtrl, _squashCtrl],
      ),
      builder: (context, _) {
        final rawT = _positionCtrl.value;
        final t = rawT.clamp(0.0, 1.0);
        final pressT = reduceMotion ? 0.0 : _pressCtrl.value;
        final squashU = reduceMotion ? 1.0 : _squashCtrl.value;

        final morph = ToggleSquashPhysics.thumbMorph(squashU);
        final capsuleImpact = ToggleSquashPhysics.capsuleImpact(squashU);
        final netStretch = reduceMotion
            ? 0.0
            : (pressT * 0.72 + morph + _dragStretch).clamp(-0.75, 1.0);

        final trackColor = Color.lerp(inactiveTrack, activeTrack, t)!;
        final borderColor = Color.lerp(inactiveBorder, activeBorder, t)!;
        final baseThumbColor = Color.lerp(inactiveThumb, activeThumb, t)!;

        // iOS 26 Liquid Glass micro-translucency while pressed/dragged/stretching
        final liquidIntensity =
            (pressT + (morph > 0 ? morph * 0.45 : 0.0)).clamp(0.0, 1.0);
        final thumbAlpha =
            (255 - (liquidIntensity * 42)).round().clamp(190, 255);
        final thumbColor = baseThumbColor.withAlpha(thumbAlpha);

        final widthDelta = netStretch >= 0
            ? _stretchDelta * netStretch
            : _squashDelta * netStretch;
        final heightDelta = netStretch >= 0
            ? -_slimHeightDelta * netStretch
            : _bulgeHeightDelta * (-netStretch);

        final currentThumbWidth = (_thumbWidth + widthDelta)
            .clamp(_thumbHeight * 0.86, _width - (_inset * 1.2));
        final currentThumbHeight = (_thumbHeight + heightDelta)
            .clamp(_thumbHeight * 0.74, _height - 1.4);

        final availableTravel = _width - (_inset * 2) - currentThumbWidth;
        final visualT = isRtl ? (1.0 - rawT) : rawT;
        final minLeft = _inset * 0.45;
        final maxLeft = _width - (_inset * 0.45) - currentThumbWidth;
        final thumbLeft =
            (_inset + availableTravel * visualT).clamp(minLeft, maxLeft);
        final thumbTop = (_height - currentThumbHeight) / 2;

        final capsuleScaleX = reduceMotion
            ? 1.0
            : 1.0 + (pressT * 0.042) + (capsuleImpact * 0.055);
        final capsuleScaleY = reduceMotion
            ? 1.0
            : 1.0 - (pressT * 0.072) - (capsuleImpact * 0.082);

        final recessAlpha = ((1.0 - t) * (isDark ? 36 : 12)).round();
        final thumbIsDark = baseThumbColor.computeLuminance() < 0.25;

        return Transform(
          alignment: Alignment.center,
          transform: Matrix4.diagonal3Values(
            capsuleScaleX,
            capsuleScaleY,
            1.0,
          ),
          child: SizedBox(
            width: _width,
            height: _height,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(_height / 2),
              child: Stack(
                children: [
                  // Smooth calibrated iOS 26 capsule track
                  Positioned.fill(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: trackColor,
                        borderRadius: BorderRadius.circular(_height / 2),
                      ),
                    ),
                  ),

                  // Subtle top-edge inner depth while OFF
                  if (recessAlpha > 0)
                    Positioned(
                      top: 0,
                      left: 0,
                      right: 0,
                      height: 3.0,
                      child: IgnorePointer(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: <Color>[
                                Colors.black.withAlpha(recessAlpha),
                                Colors.black.withAlpha(0),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),

                  // Ultra-fine hairline perimeter border
                  Positioned.fill(
                    child: IgnorePointer(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(_height / 2),
                          border: Border.all(
                            color: borderColor,
                            width: 0.75,
                          ),
                        ),
                      ),
                    ),
                  ),

                  // Signature iOS 26 elongated horizontal stadium pill thumb
                  Positioned(
                    left: thumbLeft,
                    top: thumbTop,
                    width: currentThumbWidth,
                    height: currentThumbHeight,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: thumbColor,
                        borderRadius:
                            BorderRadius.circular(currentThumbHeight / 2),
                        border: Border.all(
                          color: liquidIntensity > 0.05
                              ? Colors.white.withAlpha(
                                  (175 * liquidIntensity).round().clamp(0, 220),
                                )
                              : (thumbIsDark
                                  ? Colors.white.withAlpha(22)
                                  : Colors.black.withAlpha(isDark ? 16 : 10)),
                          width: liquidIntensity > 0.05 ? 1.0 : 0.5,
                        ),
                        boxShadow: <BoxShadow>[
                          BoxShadow(
                            color: Colors.black.withAlpha(isDark ? 88 : 26),
                            blurRadius: 2.0 + liquidIntensity * 2.0,
                            offset: const Offset(0, 0.8),
                          ),
                          BoxShadow(
                            color: Colors.black.withAlpha(isDark ? 58 : 20),
                            blurRadius: 5.0 + liquidIntensity * 3.0,
                            offset: const Offset(0, 2.0),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );

    if (!interactive) {
      return Semantics(
        toggled: active,
        label: widget.semanticsLabel,
        child: switchBody,
      );
    }

    return Semantics(
      toggled: active,
      enabled: true,
      label: widget.semanticsLabel,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (_) => _setPressed(true),
          onTapCancel: () => _setPressed(false),
          onTapUp: (_) {
            _setPressed(false);
            _handleToggle();
          },
          onHorizontalDragStart: _handleDragStart,
          onHorizontalDragUpdate: _handleDragUpdate,
          onHorizontalDragCancel: _handleDragCancel,
          onHorizontalDragEnd: _handleDragEnd,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 2),
            child: switchBody,
          ),
        ),
      ),
    );
  }
}
