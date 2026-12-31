import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/skift_theme.dart';
import '../../features/player/widgets/vinyl_player_svg_icons.dart';
import 'skift_liquid_glass_surface.dart';
import 'minx_m3e_kit.dart';

/// Shared Material 3 Expressive motion curves, timings, and cached blur filters
/// tuned for silky 120fps playback controls across all Skift music players.
class MinxM3ePlayerMotion {
  const MinxM3ePlayerMotion._();

  static const Duration press = Duration(milliseconds: 105);
  static const Duration morph = Duration(milliseconds: 220);
  static const Duration fast = Duration(milliseconds: 150);
  static const Duration drawer = Duration(milliseconds: 230);
  static const Duration routeOpen = Duration(milliseconds: 260);
  static const Duration routeClose = Duration(milliseconds: 200);

  /// Material 3 Expressive spatial spring-decelerate curve (subtle overshoot).
  static const Curve expressiveSpring = Cubic(0.22, 1.12, 0.34, 1.0);

  /// Material 3 Emphasized Decelerate curve for sheets and morphs.
  static const Curve emphasizedDecelerate = Cubic(0.05, 0.7, 0.1, 1.0);

  /// Material 3 Emphasized Accelerate curve for dismiss transitions.
  static const Curve emphasizedAccelerate = Cubic(0.3, 0.0, 0.8, 0.15);

  static const glassDuration = Duration(milliseconds: 320);
  static final _glassScale = CurveTween(curve: const Cubic(.16, .66, .32, 1));

  // A fade around a BackdropFilter isolates it from the screen it must blur.
  // Keep the panel on the live backdrop and animate only its geometry.
  static Widget glassDialogTransition(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) => glassPanel(child, animation);

  static Widget glassPanel(
    Widget child,
    Animation<double> animation, {
    Alignment alignment = Alignment.center,
  }) {
    return ScaleTransition(
      alignment: alignment,
      scale: animation.drive(_glassScale),
      child: child,
    );
  }

  // Cached GPU blur filters — zero per-frame ImageFilter allocations.
  static final ui.ImageFilter blurSubtle =
      ui.ImageFilter.blur(sigmaX: 8, sigmaY: 8);
  static final ui.ImageFilter blurMedium =
      ui.ImageFilter.blur(sigmaX: 16, sigmaY: 16);
  static final ui.ImageFilter blurRich =
      ui.ImageFilter.blur(sigmaX: 22, sigmaY: 22);
}

/// Position of a button inside a Material 3 Expressive Connected Button Group.
enum MinxM3eConnectedPos {
  solo,
  first,
  middle,
  last,
}

/// Transport modes share the play button's accent and the skip buttons' tint.
class MinxTransportColors {
  const MinxTransportColors(this.accent, this.onAccent)
      : _foreground = null, _surface = null;

  // Mixify draws directly over the continuously blurred artwork. Its controls
  // need just one transparent layer, without a second blur or a dark bevel.
  const MinxTransportColors.glass(this.accent, this.onAccent,
      Color foreground, Color surface)
      : _foreground = foreground, _surface = surface;

  final Color? _foreground;
  final Color? _surface;
  Color get quietFill => (_foreground ?? accent).withValues(alpha: .08);

  final Color accent;
  final Color onAccent;

  Color fill(bool selected) {
    final ink = _foreground;
    if (ink == null) return selected ? accent : accent.withAlpha(38);
    return selected ? accent.withValues(alpha: .4) : ink.withValues(alpha: .16);
  }

  Color icon(bool selected) {
    final ink = _foreground;
    if (ink == null) return selected ? onAccent : accent;
    if (!selected) return ink;
    final background = Color.alphaBlend(fill(true), _surface!);
    final luminance = background.computeLuminance() + .05;
    double contrast(Color color) {
      final value = color.computeLuminance() + .05;
      return math.max(value, luminance) / math.min(value, luminance);
    }
    return contrast(ink) >= contrast(onAccent) ? ink : onAccent;
  }

  Color get outline => _foreground == null ? accent.withAlpha(66) : Colors.transparent;
}

/// Material 3 Expressive color & tonal surface resolver for full-screen music
/// players and their sub-sheets when `AppUiStyle.minxM3e` is active.
class MinxM3ePlayerPalette {
  const MinxM3ePlayerPalette._();

  static bool isEnabled(BuildContext context) => context.tokens.isMinxM3e;

  static bool _effectiveDark(BuildContext context, bool forceDark) =>
      forceDark || Theme.of(context).brightness == Brightness.dark;

  /// Primary hero fill for the Play/Pause morphing button.
  static Color playFill(
    BuildContext context, {
    Color? accent,
    bool forceDark = false,
  }) {
    final dark = _effectiveDark(context, forceDark);
    if (accent != null && accent.a > 0.05) {
      return accent;
    }
    if (MinxPalette.isExpressive(context)) {
      final s = context.tokens.minxM3eColorScheme;
      return Color(dark ? s.darkAccent : s.lightAccent);
    }
    return dark ? const Color(0xFFFFFFFF) : const Color(0xFF34312C);
  }

  /// High-contrast foreground icon color inside [playFill].
  static Color playIcon(
    BuildContext context, {
    Color? fillColor,
    bool forceDark = false,
  }) {
    if (fillColor != null) {
      return fillColor.computeLuminance() > 0.48
          ? const Color(0xFF2B2825)
          : const Color(0xFFF8F6F3);
    }
    final dark = _effectiveDark(context, forceDark);
    if (MinxPalette.isExpressive(context)) {
      final s = context.tokens.minxM3eColorScheme;
      return Color(dark ? s.darkOnAccent : s.lightOnAccent);
    }
    return dark ? const Color(0xFF0E0E12) : const Color(0xFFF8F6F3);
  }

  /// Soft secondary tonal pill fill for Previous / Next expressive capsules.
  static Color skipTonalFill(
    BuildContext context, {
    Color? accent,
    bool forceDark = false,
    bool translucent = true,
  }) {
    final dark = _effectiveDark(context, forceDark);
    if (accent != null && accent.a > 0.05) {
      return dark
          ? Color.lerp(const Color(0xFF25232E), accent, 0.24)!
              .withAlpha(translucent ? 196 : 242)
          : Color.lerp(const Color(0xFFEAE7E2), accent, 0.08)!
              .withAlpha(translucent ? 236 : 252);
    }
    if (MinxPalette.isExpressive(context)) {
      final s = context.tokens.minxM3eColorScheme;
      final base = Color(
        dark ? s.darkSecondaryContainer : s.lightSecondaryContainer,
      );
      return translucent ? base.withAlpha(dark ? 205 : 228) : base;
    }
    return dark
        ? Colors.white.withAlpha(translucent ? 28 : 42)
        : const Color(0xFFEAE7E2).withAlpha(translucent ? 236 : 252);
  }

  /// Crisp foreground icon color inside [skipTonalFill].
  static Color skipTonalIcon(
    BuildContext context, {
    Color? accent,
    bool forceDark = false,
  }) {
    final dark = _effectiveDark(context, forceDark);
    if (MinxPalette.isExpressive(context)) {
      final s = context.tokens.minxM3eColorScheme;
      return Color(
        dark ? s.darkOnSecondaryContainer : s.lightOnSecondaryContainer,
      );
    }
    if (accent != null && !dark) {
      return Color.lerp(const Color(0xFF34312C), accent, 0.35)!;
    }
    return dark ? Colors.white.withAlpha(240) : const Color(0xFF34312C);
  }

  /// Tonal fill for top-bar, sidebar, and dock buttons.
  static Color tonalButtonFill(
    BuildContext context, {
    required bool active,
    Color? accent,
    bool forceDark = false,
  }) {
    final dark = _effectiveDark(context, forceDark);
    if (active) {
      if (accent != null && accent.a > 0.05) {
        return dark ? accent.withAlpha(54) : const Color(0xFFE2DFD8);
      }
      if (MinxPalette.isExpressive(context)) {
        final s = context.tokens.minxM3eColorScheme;
        return Color(dark ? s.darkPillBg : s.lightPillBg);
      }
      return dark ? const Color(0xFFFFFFFF) : const Color(0xFF34312C);
    }
    if (MinxPalette.isExpressive(context)) {
      final s = context.tokens.minxM3eColorScheme;
      return Color(dark ? s.darkSurfaceHigh : s.lightSurface)
          .withAlpha(dark ? 188 : 220);
    }
    return dark
        ? Colors.white.withAlpha(24)
        : const Color(0xFFF8F6F3);
  }

  /// Foreground color inside [tonalButtonFill].
  static Color tonalButtonIcon(
    BuildContext context, {
    required bool active,
    Color? accent,
    bool forceDark = false,
  }) {
    final dark = _effectiveDark(context, forceDark);
    if (active) {
      if (accent != null && accent.a > 0.05) {
        return accent;
      }
      if (MinxPalette.isExpressive(context)) {
        final s = context.tokens.minxM3eColorScheme;
        return Color(dark ? s.darkPillFg : s.lightPillFg);
      }
      return dark ? const Color(0xFF0E0E12) : const Color(0xFFF8F6F3);
    }
    return dark ? Colors.white.withAlpha(232) : const Color(0xFF34312C);
  }

  /// Subtle hairline rim for M3E player controls.
  static Color border(
    BuildContext context, {
    bool active = false,
    Color? accent,
    bool forceDark = false,
  }) {
    final dark = _effectiveDark(context, forceDark);
    if (active && accent != null && accent.a > 0.05) {
      return accent.withAlpha(dark ? 128 : 112);
    }
    if (MinxPalette.isExpressive(context)) {
      final s = context.tokens.minxM3eColorScheme;
      return active
          ? Color(dark ? s.darkAccent : s.lightAccent).withAlpha(115)
          : Color(dark ? s.darkBorder : s.lightBorder)
              .withAlpha(dark ? 155 : 190);
    }
    return dark
        ? Colors.white.withAlpha(active ? 110 : 34)
        : (active
            ? const Color(0xFF34312C).withAlpha(90)
            : const Color(0xFFDAD6CE));
  }

  /// Outer floating capsule fill for connected secondary action docks.
  static Color dockShellFill(BuildContext context, {bool forceDark = false}) {
    final dark = _effectiveDark(context, forceDark);
    if (MinxPalette.isExpressive(context)) {
      final s = context.tokens.minxM3eColorScheme;
      return Color(dark ? s.darkSurface : s.lightSurface)
          .withAlpha(dark ? 185 : 226);
    }
    return dark
        ? Colors.white.withAlpha(18)
        : const Color(0xFFF8F6F3);
  }

  /// Inner connected segment fill inside [dockShellFill].
  static Color dockSegmentFill(
    BuildContext context, {
    required bool active,
    Color? accent,
    bool forceDark = false,
  }) {
    final dark = _effectiveDark(context, forceDark);
    if (active) {
      return playFill(context, accent: accent, forceDark: forceDark)
          .withAlpha(dark ? 56 : 38);
    }
    if (MinxPalette.isExpressive(context)) {
      final s = context.tokens.minxM3eColorScheme;
      return Color(dark ? s.darkSurfaceHigh : s.lightSurfaceHigh)
          .withAlpha(dark ? 175 : 200);
    }
    return dark
        ? Colors.white.withAlpha(14)
        : Colors.black.withAlpha(10);
  }

  /// Grouped M3 Expressive card fill for player sheets (More, Queue, Lyrics,
  /// Appearance, FX Lab, Audio Quality).
  static Color sheetCardFill(BuildContext context, {bool elevated = false}) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    if (MinxPalette.isExpressive(context)) {
      final s = context.tokens.minxM3eColorScheme;
      return Color(
        elevated
            ? (dark ? s.darkSurfaceHigh : s.lightSurfaceHigh)
            : (dark ? s.darkSurface : s.lightSurface),
      ).withAlpha(dark ? 220 : 242);
    }
    return elevated
        ? MinxPalette.elevatedFill(context).withAlpha(dark ? 215 : 242)
        : MinxPalette.groupedSurface(context).withAlpha(dark ? 218 : 244);
  }
}

/// Complete Material 3 Expressive rounded icon mapping for all player glyphs.
class MinxM3ePlayerIcons {
  const MinxM3ePlayerIcons._();

  static IconData forVinylGlyph(VinylPlayerGlyph glyph) {
    return switch (glyph) {
      VinylPlayerGlyph.appearance => Icons.style_rounded,
      VinylPlayerGlyph.moreVert => Icons.more_vert_rounded,
      VinylPlayerGlyph.moreHoriz => Icons.more_horiz_rounded,
      VinylPlayerGlyph.spinActive => Icons.album_rounded,
      VinylPlayerGlyph.spinLocked => Icons.motion_photos_paused_rounded,
      VinylPlayerGlyph.heartOutline => Icons.favorite_outline_rounded,
      VinylPlayerGlyph.heartFilled => Icons.favorite_rounded,
      VinylPlayerGlyph.rewind10 => Icons.replay_10_rounded,
      VinylPlayerGlyph.forward10 => Icons.forward_10_rounded,
      VinylPlayerGlyph.play => Icons.play_arrow_rounded,
      VinylPlayerGlyph.pause => Icons.pause_rounded,
      VinylPlayerGlyph.shuffle => Icons.shuffle_rounded,
      VinylPlayerGlyph.skipPrevious => Icons.skip_previous_rounded,
      VinylPlayerGlyph.skipNext => Icons.skip_next_rounded,
      VinylPlayerGlyph.repeat => Icons.repeat_rounded,
      VinylPlayerGlyph.repeatOne => Icons.repeat_one_rounded,
      VinylPlayerGlyph.lyrics => Icons.lyrics_rounded,
      VinylPlayerGlyph.soundFx => Icons.equalizer_rounded,
      VinylPlayerGlyph.queue => Icons.queue_music_rounded,
      VinylPlayerGlyph.audioPulse => Icons.graphic_eq_rounded,
      VinylPlayerGlyph.volume => Icons.volume_up_rounded,
      VinylPlayerGlyph.volumeLow => Icons.volume_down_rounded,
      VinylPlayerGlyph.volumeMute => Icons.volume_off_rounded,
      VinylPlayerGlyph.lock => Icons.lock_rounded,
      VinylPlayerGlyph.usbDac => Icons.memory_rounded,
      VinylPlayerGlyph.streams => Icons.high_quality_rounded,
      VinylPlayerGlyph.bitPerfect => Icons.verified_rounded,
    };
  }
}

/// Zero-rebuild tactile GPU spring press wrapper.
///
/// Tracks press state in a local [ValueNotifier] so pressing a button only
/// transforms its own composited layer without triggering `setState` on
/// enclosing player trees or `BackdropFilter` ancestors.
class MinxM3eSpringTap extends StatefulWidget {
  const MinxM3eSpringTap({
    required this.child,
    required this.onTap,
    this.onLongPress,
    this.pressedScale = 0.92,
    this.semanticLabel,
    this.enabled = true,
    super.key,
  });

  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final double pressedScale;
  final String? semanticLabel;
  final bool enabled;

  @override
  State<MinxM3eSpringTap> createState() => _MinxM3eSpringTapState();
}

class _MinxM3eSpringTapState extends State<MinxM3eSpringTap> {
  final ValueNotifier<bool> _pressed = ValueNotifier<bool>(false);

  @override
  void dispose() {
    _pressed.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final core = GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: widget.enabled ? (_) => _pressed.value = true : null,
      onTapUp: widget.enabled ? (_) => _pressed.value = false : null,
      onTapCancel: widget.enabled ? () => _pressed.value = false : null,
      onTap: widget.enabled ? widget.onTap : null,
      onLongPress: widget.enabled ? widget.onLongPress : null,
      child: ValueListenableBuilder<bool>(
        valueListenable: _pressed,
        child: widget.child,
        builder: (context, isPressed, child) {
          return AnimatedScale(
            duration: MinxM3ePlayerMotion.press,
            curve: Curves.easeOutCubic,
            scale: isPressed ? widget.pressedScale : 1.0,
            child: child,
          );
        },
      ),
    );
    if (widget.semanticLabel == null) return core;
    return Semantics(
      button: true,
      enabled: widget.enabled,
      label: widget.semanticLabel,
      child: core,
    );
  }
}

/// Signature Material 3 Expressive Play/Pause shape-morphing hero button.
///
/// - **Playing (`Pause`)**: Expressive rounded-square squircle (`radius ~28%`).
/// - **Paused (`Play`)**: Full organic stadium/circle (`radius = 50%`).
/// - Morphs smoothly with M3 Expressive spring physics and zero parent rebuilds.
class MinxM3eExpressivePlayButton extends StatefulWidget {
  const MinxM3eExpressivePlayButton({
    required this.isPlaying,
    required this.isBuffering,
    required this.onTap,
    this.width,
    this.height = 64,
    this.fillColor,
    this.iconColor,
    this.iconSize,
    this.forceDark = false,
    this.borderColor,
    this.elevationShadow = true,
    super.key,
  });

  final bool isPlaying;
  final bool isBuffering;
  final VoidCallback onTap;
  final double? width;
  final double height;
  final Color? fillColor;
  final Color? iconColor;
  final double? iconSize;
  final bool forceDark;
  final Color? borderColor;
  final bool elevationShadow;

  @override
  State<MinxM3eExpressivePlayButton> createState() =>
      _MinxM3eExpressivePlayButtonState();
}

class _MinxM3eExpressivePlayButtonState
    extends State<MinxM3eExpressivePlayButton> {
  final ValueNotifier<bool> _pressed = ValueNotifier<bool>(false);

  @override
  void dispose() {
    _pressed.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final fill = widget.fillColor ??
        MinxM3ePlayerPalette.playFill(context, forceDark: widget.forceDark);
    final fg = widget.iconColor ??
        MinxM3ePlayerPalette.playIcon(
          context,
          fillColor: fill,
          forceDark: widget.forceDark,
        );
    final effectiveHeight = widget.height;
    final effectiveWidth = widget.width ?? (effectiveHeight * 1.18);
    final effectiveIconSize = widget.iconSize ?? (effectiveHeight * 0.48);

    return RepaintBoundary(
      child: Semantics(
        button: true,
        label: widget.isPlaying ? 'Pause' : 'Play',
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (_) => _pressed.value = true,
          onTapUp: (_) => _pressed.value = false,
          onTapCancel: () => _pressed.value = false,
          onTap: widget.onTap,
          child: ValueListenableBuilder<bool>(
            valueListenable: _pressed,
            builder: (context, isPressed, _) {
              // M3 Expressive shape morph: squircle when playing, circle/pill
              // when paused, and slightly tighter squircle on tactile press.
              final targetRadius = isPressed
                  ? effectiveHeight * 0.24
                  : (widget.isPlaying
                      ? effectiveHeight * 0.30
                      : effectiveHeight * 0.50);
              return AnimatedScale(
                duration: MinxM3ePlayerMotion.press,
                curve: Curves.easeOutCubic,
                scale: isPressed ? 0.91 : 1.0,
                child: AnimatedContainer(
                  duration: MinxM3ePlayerMotion.morph,
                  curve: MinxM3ePlayerMotion.expressiveSpring,
                  width: effectiveWidth,
                  height: effectiveHeight,
                  decoration: BoxDecoration(
                    color: fill,
                    borderRadius: BorderRadius.circular(targetRadius),
                    border: widget.borderColor != null
                        ? Border.all(color: widget.borderColor!, width: 1.0)
                        : null,
                    boxShadow: widget.elevationShadow
                        ? [
                            BoxShadow(
                              color: fill.withAlpha(56),
                              blurRadius: 18,
                              offset: const Offset(0, 6),
                            ),
                          ]
                        : null,
                  ),
                  child: Center(
                    child: widget.isBuffering
                        ? SizedBox(
                            width: effectiveIconSize * 0.78,
                            height: effectiveIconSize * 0.78,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.5,
                              color: fg,
                            ),
                          )
                        : AnimatedSwitcher(
                            duration: MinxM3ePlayerMotion.fast,
                            switchInCurve:
                                MinxM3ePlayerMotion.expressiveSpring,
                            switchOutCurve: Curves.easeIn,
                            transitionBuilder: (child, anim) => FadeTransition(
                              opacity: anim,
                              child: ScaleTransition(
                                scale: Tween<double>(begin: 0.78, end: 1.0)
                                    .animate(anim),
                                child: child,
                              ),
                            ),
                            child: Icon(
                              widget.isPlaying
                                  ? Icons.pause_rounded
                                  : Icons.play_arrow_rounded,
                              key: ValueKey<bool>(widget.isPlaying),
                              size: effectiveIconSize,
                              color: fg,
                            ),
                          ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

/// Material 3 Expressive wide tonal stadium pill button for Skip Previous /
/// Skip Next transport controls (morphs corner radius gently on press).
class MinxM3eExpressiveSkipButton extends StatefulWidget {
  const MinxM3eExpressiveSkipButton({
    required this.icon,
    required this.onTap,
    required this.semanticLabel,
    this.width,
    this.height = 56,
    this.iconSize,
    this.fillColor,
    this.iconColor,
    this.borderColor,
    this.accent,
    this.forceDark = false,
    this.liquidGlass = false,
    super.key,
  });

  final IconData icon;
  final VoidCallback onTap;
  final String semanticLabel;
  final double? width;
  final double height;
  final double? iconSize;
  final Color? fillColor;
  final Color? iconColor;
  final Color? borderColor;
  final Color? accent;
  final bool forceDark;
  final bool liquidGlass;

  @override
  State<MinxM3eExpressiveSkipButton> createState() =>
      _MinxM3eExpressiveSkipButtonState();
}

class _MinxM3eExpressiveSkipButtonState
    extends State<MinxM3eExpressiveSkipButton> {
  final ValueNotifier<bool> _pressed = ValueNotifier<bool>(false);

  @override
  void dispose() {
    _pressed.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark =
        widget.forceDark || Theme.of(context).brightness == Brightness.dark;
    final fill = widget.fillColor ??
        MinxM3ePlayerPalette.skipTonalFill(
          context,
          accent: widget.accent,
          forceDark: widget.forceDark,
        );
    final fg = widget.iconColor ??
        (widget.liquidGlass
            ? (isDark ? Colors.white : const Color(0xFF0B0C10))
            : MinxM3ePlayerPalette.skipTonalIcon(
                context,
                accent: widget.accent,
                forceDark: widget.forceDark,
              ));
    final border = widget.borderColor ??
        MinxM3ePlayerPalette.border(
          context,
          forceDark: widget.forceDark,
        );
    final w = widget.width ?? (widget.height * 1.24);
    final h = widget.height;
    final iSize = widget.iconSize ?? (h * 0.48);

    return RepaintBoundary(
      child: Semantics(
        button: true,
        label: widget.semanticLabel,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (_) => _pressed.value = true,
          onTapUp: (_) => _pressed.value = false,
          onTapCancel: () => _pressed.value = false,
          onTap: widget.onTap,
          child: ValueListenableBuilder<bool>(
            valueListenable: _pressed,
            builder: (context, isPressed, _) {
              final radius = BorderRadius.circular(
                isPressed ? h * 0.28 : h * (MinxPalette.isExpressive(context) ? 0.36 : 0.50),
              );
              return AnimatedScale(
                duration: MinxM3ePlayerMotion.press,
                curve: Curves.easeOutCubic,
                scale: isPressed ? 0.92 : 1.0,
                child: widget.liquidGlass
                    ? SkiftLiquidGlassSurface(
                        width: w,
                        height: h,
                        borderRadius: radius,
                        forceDark: widget.forceDark,
                        borderColor: widget.borderColor,
                        compactShadow: true,
                        child: Center(
                          child: Icon(
                            widget.icon,
                            size: iSize,
                            color: fg,
                            shadows:
                                isDark ? kSkiftLiquidGlassTextShadows : null,
                          ),
                        ),
                      )
                    : AnimatedContainer(
                        duration: MinxM3ePlayerMotion.fast,
                        curve: MinxM3ePlayerMotion.emphasizedDecelerate,
                        width: w,
                        height: h,
                        decoration: BoxDecoration(
                          color: fill,
                          borderRadius: radius,
                          border: Border.all(color: border, width: 0.75),
                        ),
                        child: Center(
                          child: Icon(widget.icon, size: iSize, color: fg),
                        ),
                      ),
              );
            },
          ),
        ),
      ),
    );
  }
}

/// Computes Material 3 Expressive connected button corner radii:
/// - Outer edges of a group get full pill rounding (`outerRadius`).
/// - Inner touching edges get tight expressive rounding (`innerRadius`).
/// - Active buttons morph smoothly to full pill rounding (`outerRadius`).
BorderRadius minxM3eConnectedRadius(
  MinxM3eConnectedPos pos, {
  required bool active,
  double outerRadius = 999,
  double innerRadius = 8,
}) {
  if (active || pos == MinxM3eConnectedPos.solo) {
    return BorderRadius.circular(outerRadius);
  }
  return switch (pos) {
    MinxM3eConnectedPos.first => BorderRadius.horizontal(
        left: Radius.circular(outerRadius),
        right: Radius.circular(innerRadius),
      ),
    MinxM3eConnectedPos.middle => BorderRadius.circular(innerRadius),
    MinxM3eConnectedPos.last => BorderRadius.horizontal(
        left: Radius.circular(innerRadius),
        right: Radius.circular(outerRadius),
      ),
    MinxM3eConnectedPos.solo => BorderRadius.circular(outerRadius),
  };
}

/// Material 3 Expressive tonal icon button supporting standalone morphing
/// circles/squircles AND connected split-pill button groups (like the top-right
/// Lyrics | Queue or bottom Shuffle | Repeat | Favorite groups).
class MinxM3eTonalIconButton extends StatefulWidget {
  const MinxM3eTonalIconButton({
    required this.onTap,
    required this.semanticLabel,
    this.icon,
    this.child,
    this.onLongPress,
    this.size = 40,
    this.width,
    this.height,
    this.iconSize = 20,
    this.active = false,
    this.accent,
    this.fillColor,
    this.iconColor,
    this.borderColor,
    this.connectedPos = MinxM3eConnectedPos.solo,
    this.badge,
    this.badgeIsOne = false,
    this.forceDark = false,
    this.liquidGlass = false,
    this.glassSegment = false,
    super.key,
  }) : assert(icon != null || child != null);

  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  final String semanticLabel;
  final IconData? icon;
  final Widget? child;
  final double size;
  final double? width;
  final double? height;
  final double iconSize;
  final bool active;
  final Color? accent;
  final Color? fillColor;
  final Color? iconColor;
  final Color? borderColor;
  final MinxM3eConnectedPos connectedPos;
  final String? badge;
  final bool badgeIsOne;
  final bool forceDark;
  final bool liquidGlass;
  final bool glassSegment;

  @override
  State<MinxM3eTonalIconButton> createState() => _MinxM3eTonalIconButtonState();
}

class _MinxM3eTonalIconButtonState extends State<MinxM3eTonalIconButton> {
  final ValueNotifier<bool> _pressed = ValueNotifier<bool>(false);

  @override
  void dispose() {
    _pressed.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark =
        widget.forceDark || Theme.of(context).brightness == Brightness.dark;
    final useGlassStyle = widget.liquidGlass || widget.glassSegment;
    final w = widget.width ?? widget.size;
    final h = widget.height ?? widget.size;
    final fill = widget.fillColor ??
        (widget.glassSegment
            ? SkiftLiquidGlassTokens.innerFill(
                isDark: isDark,
                active: widget.active,
                accent: widget.accent,
              )
            : MinxM3ePlayerPalette.tonalButtonFill(
                context,
                active: widget.active,
                accent: widget.accent,
                forceDark: widget.forceDark,
              ));
    final fg = widget.iconColor ??
        (useGlassStyle
            ? (widget.active && widget.accent != null
                ? widget.accent!
                : (isDark ? Colors.white : const Color(0xFF0B0C10)))
            : MinxM3ePlayerPalette.tonalButtonIcon(
                context,
                active: widget.active,
                accent: widget.accent,
                forceDark: widget.forceDark,
              ));
    final border = widget.borderColor ??
        (widget.glassSegment
            ? SkiftLiquidGlassTokens.innerBorder(
                isDark: isDark,
                active: widget.active,
                accent: widget.accent,
              )
            : MinxM3ePlayerPalette.border(
                context,
                active: widget.active,
                accent: widget.accent,
                forceDark: widget.forceDark,
              ));

    final baseRadius = widget.connectedPos == MinxM3eConnectedPos.solo
        ? BorderRadius.circular(widget.active ? h * 0.32 : h * 0.50)
        : minxM3eConnectedRadius(
            widget.connectedPos,
            active: widget.active,
            outerRadius: h * 0.50,
            innerRadius: 7.5,
          );
    final iconWidget = widget.child ??
        Icon(
          widget.icon,
          size: widget.iconSize,
          color: fg,
          shadows: useGlassStyle && isDark ? kSkiftLiquidGlassTextShadows : null,
        );

    return RepaintBoundary(
      child: Semantics(
        button: true,
        label: widget.semanticLabel,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (_) => _pressed.value = true,
          onTapUp: (_) => _pressed.value = false,
          onTapCancel: () => _pressed.value = false,
          onTap: () {
            HapticFeedback.selectionClick();
            widget.onTap();
          },
          onLongPress: widget.onLongPress,
          child: ValueListenableBuilder<bool>(
            valueListenable: _pressed,
            builder: (context, isPressed, _) {
              final radius = isPressed
                  ? BorderRadius.circular(h * 0.28)
                  : baseRadius;
              return AnimatedScale(
                duration: MinxM3ePlayerMotion.press,
                curve: Curves.easeOutCubic,
                scale: isPressed ? 0.90 : 1.0,
                child: Stack(
                  clipBehavior: Clip.none,
                  alignment: Alignment.center,
                  children: [
                    if (widget.liquidGlass)
                      SkiftLiquidGlassSurface(
                        width: w,
                        height: h,
                        borderRadius: radius,
                        forceDark: widget.forceDark,
                        accentTint: widget.active ? widget.accent : null,
                        borderColor: widget.borderColor ??
                            (widget.active && widget.accent != null
                                ? widget.accent!.withAlpha(isDark ? 148 : 132)
                                : null),
                        compactShadow: true,
                        child: Center(child: iconWidget),
                      )
                    else
                      AnimatedContainer(
                        duration: MinxM3ePlayerMotion.morph,
                        curve: MinxM3ePlayerMotion.emphasizedDecelerate,
                        width: w,
                        height: h,
                        decoration: BoxDecoration(
                          color: fill,
                          borderRadius: radius,
                          border: Border.all(
                            color: border,
                            width: widget.glassSegment ? 0.55 : 0.75,
                          ),
                        ),
                        child: Center(child: iconWidget),
                      ),
                    if (widget.badge != null)
                      Positioned(
                        top: -3,
                        right: -3,
                        child: IgnorePointer(
                          child: Container(
                            constraints: BoxConstraints(
                              minWidth: widget.badgeIsOne ? 15 : 22,
                              minHeight: 14,
                            ),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 4,
                              vertical: 1,
                            ),
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: widget.accent ??
                                  MinxM3ePlayerPalette.playFill(
                                    context,
                                    forceDark: widget.forceDark,
                                  ),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              widget.badge!,
                              style: TextStyle(
                                fontSize: widget.badgeIsOne ? 8.5 : 7.5,
                                fontWeight: FontWeight.w800,
                                height: 1.0,
                                color: MinxM3ePlayerPalette.playIcon(
                                  context,
                                  fillColor: widget.accent,
                                  forceDark: widget.forceDark,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

/// Material 3 Expressive tonal pill badge for Audio Quality, Sleep Timer,
/// Bit-Perfect, Signal Path, and Drawer Header actions.
class MinxM3eExpressivePill extends StatelessWidget {
  const MinxM3eExpressivePill({
    required this.label,
    required this.onTap,
    this.onLongPress,
    this.icon,
    this.leading,
    this.active = false,
    this.accent,
    this.height = 32,
    this.horizontalPadding = 12,
    this.fontSize = 11.5,
    this.forceDark = false,
    this.semanticLabel,
    super.key,
  });

  final String label;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  final IconData? icon;
  final Widget? leading;
  final bool active;
  final Color? accent;
  final double height;
  final double horizontalPadding;
  final double fontSize;
  final bool forceDark;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final fill = MinxM3ePlayerPalette.tonalButtonFill(
      context,
      active: active,
      accent: accent,
      forceDark: forceDark,
    );
    final fg = MinxM3ePlayerPalette.tonalButtonIcon(
      context,
      active: active,
      accent: accent,
      forceDark: forceDark,
    );
    final border = MinxM3ePlayerPalette.border(
      context,
      active: active,
      accent: accent,
      forceDark: forceDark,
    );

    return RepaintBoundary(
      child: MinxM3eSpringTap(
        semanticLabel: semanticLabel ?? label,
        onTap: onTap,
        onLongPress: onLongPress,
        child: AnimatedContainer(
          duration: MinxM3ePlayerMotion.fast,
          curve: MinxM3ePlayerMotion.emphasizedDecelerate,
          height: height,
          padding: EdgeInsets.symmetric(horizontal: horizontalPadding),
          decoration: BoxDecoration(
            color: fill,
            borderRadius: BorderRadius.circular(active ? 999 : height * 0.42),
            border: Border.all(color: border, width: 0.75),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (leading != null) ...[
                leading!,
                const SizedBox(width: 5.5),
              ] else if (icon != null) ...[
                Icon(icon, size: fontSize + 3.5, color: fg),
                const SizedBox(width: 5.5),
              ],
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: fontSize,
                    fontWeight: active ? FontWeight.w700 : FontWeight.w600,
                    letterSpacing: 0.1,
                    color: fg,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Floating Material 3 Expressive connected pill container matching the
/// rounded-capsule secondary action dock (e.g. Shuffle | Repeat | Favorite).
class MinxM3eConnectedPillDock extends StatelessWidget {
  const MinxM3eConnectedPillDock({
    required this.children,
    this.height = 50,
    this.padding = const EdgeInsets.all(4),
    this.gap = 4,
    this.forceDark = false,
    this.liquidGlass = false,
    this.backgroundColor,
    this.borderColor,
    super.key,
  });

  final List<Widget> children;
  final double height;
  final EdgeInsetsGeometry padding;
  final double gap;
  final bool forceDark;
  final bool liquidGlass;
  final Color? backgroundColor;
  final Color? borderColor;

  @override
  Widget build(BuildContext context) {
    final row = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < children.length; i++) ...[
          if (i > 0) SizedBox(width: gap),
          children[i],
        ],
      ],
    );

    if (liquidGlass) {
      final isDark =
          forceDark || Theme.of(context).brightness == Brightness.dark;
      final glassRow = Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0)
              Container(
                width: 0.65,
                height: height * 0.44,
                margin: EdgeInsets.symmetric(horizontal: gap * 0.5),
                color: SkiftLiquidGlassTokens.innerDivider(isDark: isDark),
              ),
            children[i],
          ],
        ],
      );
      return SkiftLiquidGlassSurface(
        height: height,
        padding: padding,
        borderRadius: BorderRadius.circular(999),
        forceDark: forceDark,
        borderColor: borderColor,
        compactShadow: true,
        child: glassRow,
      );
    }

    final bg = backgroundColor ??
        MinxM3ePlayerPalette.dockShellFill(context, forceDark: forceDark);
    final rim = borderColor ??
        MinxM3ePlayerPalette.border(context, forceDark: forceDark);

    return RepaintBoundary(
      child: Container(
        height: height,
        padding: padding,
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: rim, width: 0.75),
        ),
        child: row,
      ),
    );
  }
}

/// Shared Material 3 Expressive wavy duration scrubber visual tokens.
class MinxM3eWavyStyle {
  const MinxM3eWavyStyle._();

  static const double wavelength = 22.0;
  static const double waveAmplitude = 3.0;
  static const double dragAmplitudeScale = 0.55;
  static const double activeStrokeWidth = 3.4;
  static const double dragStrokeWidth = 3.8;
  static const double inactiveTrackHeight = 3.0;
  static const double handleWidth = 4.0;
  static const double dragHandleWidth = 3.4;
  static const double handleHeight = 18.0;
  static const double dragHandleHeight = 22.0;
  static const double handleGap = 6.0;
}

/// Unified Material 3 Expressive wavy progress/duration scrubber for all
/// MinX-M3E music player appearances.
///
/// - **Elapsed**: clean, solid sinusoidal wave in the active M3E accent color.
/// - **Thumb**: crisp solid circular dot matching the active wave color.
/// - **Remaining**: quiet straight rounded horizontal track.
/// - Smoothly flows while playing and flattens gently when paused or live.
class MinxM3eWavyScrubber extends StatefulWidget {
  const MinxM3eWavyScrubber({
    required this.progress,
    required this.isPlaying,
    required this.isLive,
    required this.onSeekFraction,
    this.enabled = true,
    this.reduceMotion = false,
    this.activeColor,
    this.trackColor,
    this.thumbColor,
    this.accent,
    this.forceDark = false,
    this.height = 26.0,
    this.onDragFractionChanged,
    super.key,
  });

  final double progress;
  final bool isPlaying;
  final bool isLive;
  final bool enabled;
  final bool reduceMotion;
  final Color? activeColor;
  final Color? trackColor;
  final Color? thumbColor;
  final Color? accent;
  final bool forceDark;
  final double height;
  final ValueChanged<double> onSeekFraction;
  final ValueChanged<double?>? onDragFractionChanged;

  @override
  State<MinxM3eWavyScrubber> createState() => _MinxM3eWavyScrubberState();
}

class _MinxM3eWavyScrubberState extends State<MinxM3eWavyScrubber>
    with TickerProviderStateMixin {
  double? _dragFraction;
  late final AnimationController _waveCtrl;
  late final AnimationController _ampCtrl;
  final ValueNotifier<double> _throttledWaveNotifier = ValueNotifier<double>(0);
  late final Animation<double> _throttledWaveAnim =
      Animation<double>.fromValueListenable(_throttledWaveNotifier);
  late final Listenable _repaintListenable;
  int _lastWaveEmitUs = 0;

  bool get _effectiveReduceMotion => widget.reduceMotion;

  @override
  void initState() {
    super.initState();
    _waveCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
    )..addListener(_onWaveTick);
    _ampCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 220),
      value: !widget.isLive ? 1.0 : 0.0,
    );
    _repaintListenable = Listenable.merge([_throttledWaveNotifier, _ampCtrl]);
    _syncWaveAnim(immediate: _effectiveReduceMotion);
  }

  void _onWaveTick() {
    final nowUs = DateTime.now().microsecondsSinceEpoch;
    if (nowUs - _lastWaveEmitUs < 41000) return; // ~24fps cap
    _lastWaveEmitUs = nowUs;
    _throttledWaveNotifier.value = _waveCtrl.value;
  }

  void _syncWaveAnim({bool immediate = false}) {
    final shouldShowWave = !widget.isLive;
    final shouldFlow =
        widget.isPlaying && !widget.isLive && !_effectiveReduceMotion;
    final targetAmp = shouldShowWave
        ? (_dragFraction != null ? MinxM3eWavyStyle.dragAmplitudeScale : 1.0)
        : 0.0;

    if (shouldFlow) {
      if (!_waveCtrl.isAnimating) {
        _waveCtrl.repeat();
      }
    } else if (_waveCtrl.isAnimating) {
      _waveCtrl.stop(canceled: false);
    }

    if (immediate || _effectiveReduceMotion) {
      _ampCtrl.value = targetAmp;
    } else {
      _ampCtrl.animateTo(
        targetAmp,
        curve: MinxM3ePlayerMotion.emphasizedDecelerate,
      );
    }
  }

  @override
  void didUpdateWidget(covariant MinxM3eWavyScrubber oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isPlaying != widget.isPlaying ||
        oldWidget.isLive != widget.isLive ||
        oldWidget.reduceMotion != widget.reduceMotion) {
      _syncWaveAnim();
    }
  }

  @override
  void dispose() {
    _waveCtrl.removeListener(_onWaveTick);
    _waveCtrl.dispose();
    _ampCtrl.dispose();
    _throttledWaveNotifier.dispose();
    super.dispose();
  }

  void _updateDrag(double dx, double width) {
    if (!widget.enabled || widget.isLive || width <= 0) return;
    final frac = (dx / width).clamp(0.0, 1.0);
    setState(() => _dragFraction = frac);
    widget.onDragFractionChanged?.call(frac);
  }

  void _clearDrag() {
    if (_dragFraction != null) {
      setState(() => _dragFraction = null);
      widget.onDragFractionChanged?.call(null);
    }
    _syncWaveAnim();
  }

  @override
  Widget build(BuildContext context) {
    final dark =
        widget.forceDark || Theme.of(context).brightness == Brightness.dark;
    final active = widget.activeColor ??
        MinxM3ePlayerPalette.playFill(
          context,
          accent: widget.accent,
          forceDark: widget.forceDark,
        );
    final track = widget.trackColor ??
        (dark
            ? Color.lerp(Colors.white, active, 0.25)!.withAlpha(56)
            : Color.lerp(Colors.black, active, 0.25)!.withAlpha(38));
    final thumb = widget.thumbColor ?? active;

    final pct =
        widget.isLive ? 1.0 : (_dragFraction ?? widget.progress).clamp(0.0, 1.0);
    final isDragging =
        _dragFraction != null && widget.enabled && !widget.isLive;

    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (d) {
            if (!widget.enabled || widget.isLive || width <= 0) return;
            HapticFeedback.selectionClick();
            widget.onSeekFraction((d.localPosition.dx / width).clamp(0.0, 1.0));
          },
          onHorizontalDragStart: (d) {
            if (!widget.enabled || widget.isLive) return;
            HapticFeedback.selectionClick();
            _updateDrag(d.localPosition.dx, width);
            _syncWaveAnim();
          },
          onHorizontalDragUpdate: (d) => _updateDrag(d.localPosition.dx, width),
          onHorizontalDragEnd: (_) {
            final target = _dragFraction;
            _clearDrag();
            if (target != null && widget.enabled && !widget.isLive) {
              widget.onSeekFraction(target);
            }
          },
          onHorizontalDragCancel: _clearDrag,
          child: RepaintBoundary(
            child: SizedBox(
              height: widget.height,
              width: double.infinity,
              child: CustomPaint(
                isComplex: false,
                willChange: widget.isPlaying &&
                    !widget.isLive &&
                    !_effectiveReduceMotion,
                painter: _MinxM3eWavyScrubberPainter(
                  progress: pct,
                  waveAnimation: _throttledWaveAnim,
                  amplitudeAnimation: _ampCtrl,
                  repaintListenable: _repaintListenable,
                  activeColor: active,
                  trackColor: track,
                  thumbColor: thumb,
                  isDragging: isDragging,
                  isLive: widget.isLive,
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _MinxM3eWavyScrubberPainter extends CustomPainter {
  _MinxM3eWavyScrubberPainter({
    required this.progress,
    required this.waveAnimation,
    required this.amplitudeAnimation,
    required Listenable repaintListenable,
    required this.activeColor,
    required this.trackColor,
    required this.thumbColor,
    required this.isDragging,
    required this.isLive,
  }) : super(repaint: repaintListenable);

  final double progress;
  final Animation<double> waveAnimation;
  final Animation<double> amplitudeAnimation;
  final Color activeColor;
  final Color trackColor;
  final Color thumbColor;
  final bool isDragging;
  final bool isLive;

  final Path _wavePath = Path();
  final Paint _railPaint = Paint()
    ..style = PaintingStyle.fill
    ..isAntiAlias = true;
  final Paint _wavePaint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..isAntiAlias = true;
  final Paint _thumbPaint = Paint()
    ..style = PaintingStyle.fill
    ..isAntiAlias = true;

  @override
  void paint(Canvas canvas, Size size) {
    final cy = size.height * 0.5;
    final handleW = isDragging
        ? MinxM3eWavyStyle.dragHandleWidth
        : MinxM3eWavyStyle.handleWidth;
    final handleH = math.min(
      isDragging
          ? MinxM3eWavyStyle.dragHandleHeight
          : MinxM3eWavyStyle.handleHeight,
      math.max(10.0, size.height - 2.0),
    );
    final padX = isLive ? 2.0 : (handleW * 0.5 + 1.5);
    final usableW = math.max(1.0, size.width - padX * 2.0);
    final fillX = padX + usableW * progress;
    final endX = padX + usableW;
    final gap = isLive ? 0.0 : (handleW * 0.5 + MinxM3eWavyStyle.handleGap);

    // 1. Clean straight horizontal rail for the unplayed remainder after the handle gap.
    final railStartX = fillX + gap;
    if (railStartX < endX - 0.5) {
      const trackH = MinxM3eWavyStyle.inactiveTrackHeight;
      _railPaint.color = trackColor;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTRB(
            railStartX,
            cy - trackH * 0.5,
            endX,
            cy + trackH * 0.5,
          ),
          const Radius.circular(999),
        ),
        _railPaint,
      );
      // Subtle M3E end-stop dot at the trailing tip of the inactive rail.
      if (!isLive && endX - railStartX > 8.0) {
        _thumbPaint.color = activeColor.withAlpha(190);
        canvas.drawCircle(Offset(endX - 1.5, cy), 1.5, _thumbPaint);
      }
    }

    // 2. Clean solid Material 3 Expressive sinusoidal wave for elapsed duration.
    final waveEndX = isLive ? endX : math.max(padX, fillX - gap);
    final activeLen = waveEndX - padX;
    if (activeLen > 1.0) {
      const k = (math.pi * 2.0) / MinxM3eWavyStyle.wavelength;
      final phase = waveAnimation.value * math.pi * 2.0;
      final maxAmp = math.min(
        MinxM3eWavyStyle.waveAmplitude,
        math.max(1.4, (size.height - 6.0) * 0.25),
      );
      final amp = maxAmp * amplitudeAnimation.value;
      final taperSpan = math.min(10.0, activeLen * 0.35);

      _wavePath.reset();
      const stepPx = 2.0;
      var x = padX;
      var started = false;
      while (true) {
        final cx = x > waveEndX ? waveEndX : x;
        final distStart = cx - padX;
        final distEnd = waveEndX - cx;
        final edgeDist = math.min(distStart, distEnd);
        final env = taperSpan > 0.01
            ? (edgeDist / taperSpan).clamp(0.0, 1.0)
            : 1.0;
        final smoothEnv = env * env * (3.0 - 2.0 * env);
        final y = amp > 0.01
            ? cy + math.sin((distStart * k) - phase) * amp * smoothEnv
            : cy;

        if (!started) {
          _wavePath.moveTo(cx, y);
          started = true;
        } else {
          _wavePath.lineTo(cx, y);
        }

        if (cx >= waveEndX) break;
        x += stepPx;
      }

      _wavePaint
        ..color = activeColor
        ..strokeWidth = isDragging
            ? MinxM3eWavyStyle.dragStrokeWidth
            : MinxM3eWavyStyle.activeStrokeWidth;
      canvas.drawPath(_wavePath, _wavePaint);
    }

    // 3. Crisp Material 3 Expressive vertical pill handle at the progress position.
    if (!isLive) {
      final cx = fillX
          .clamp(handleW * 0.5, math.max(handleW * 0.5, size.width - handleW * 0.5))
          .toDouble();
      final barRect = Rect.fromCenter(
        center: Offset(cx, cy),
        width: handleW,
        height: handleH,
      );
      if (isDragging) {
        _thumbPaint.color = thumbColor.withAlpha(42);
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            barRect.inflate(3.0),
            const Radius.circular(999),
          ),
          _thumbPaint,
        );
      }
      _thumbPaint.color = thumbColor;
      canvas.drawRRect(
        RRect.fromRectAndRadius(barRect, const Radius.circular(999)),
        _thumbPaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _MinxM3eWavyScrubberPainter old) =>
      old.progress != progress ||
      old.activeColor != activeColor ||
      old.trackColor != trackColor ||
      old.thumbColor != thumbColor ||
      old.isDragging != isDragging ||
      old.isLive != isLive;
}
