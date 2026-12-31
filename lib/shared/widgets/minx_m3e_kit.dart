import 'dart:ui' show ImageFilter;

import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/models/music_style.dart';
import '../../core/models/media_track.dart';
import '../../core/theme/skift_theme.dart';
import 'animated_playing_bars.dart';
import 'pill_glide_indicator.dart';
import 'track_artwork.dart';

/// Design tokens blending **MinX-M3E**'s iOS grouped surfaces, typography, and
/// inset list rhythm with **MinX-M3E**'s Apple Music-inspired monochrome +
/// Liquid Glass (Haze) chrome and fidelity badges.
class MinxPalette {
  const MinxPalette._();

  static const Color accentRedDark = Color(0xFFFF453A);
  static const Color accentRedLight = Color(0xFFCC2E33);
  static const Color accentGreenDark = Color(0xFF30D158);
  static const Color accentGreenLight = Color(0xFF4F8A68);
  static const Color accentBlueDark = Color(0xFF0A84FF);
  static const Color accentBlueLight = Color(0xFF0071E3);
  static const Color accentOrangeDark = Color(0xFFFF9F0A);
  static const Color accentOrangeLight = Color(0xFFD97706);
  static const Color accentTealDark = Color(0xFF64D2FF);
  static const Color accentTealLight = Color(0xFF0284C7);
  static const Color accentPinkDark = Color(0xFFFF375F);
  static const Color accentPinkLight = Color(0xFFE11D48);

  static bool isDark(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark;

  static bool isExpressive(BuildContext context) =>
      context.tokens.isMaterial3Expressive;

  /// True when Material 3 Expressive icons should be used (always true in
  /// Material 3 Expressive, or opt-in inside MinimalX).
  static bool useExpressiveIcons(BuildContext context) =>
      context.tokens.useExpressiveIcons;

  /// Expressive Material 3 calm primary from the active [MinxM3eColorScheme].
  static Color expressivePrimary(BuildContext context) {
    final s = context.tokens.minxM3eColorScheme;
    return Color(isDark(context) ? s.darkAccent : s.lightAccent);
  }

  /// Expressive Material 3 soft tonal container from the active [MinxM3eColorScheme].
  static Color expressiveLavender(BuildContext context) {
    final s = context.tokens.minxM3eColorScheme;
    return Color(
      isDark(context) ? s.darkSecondaryContainer : s.lightSecondaryContainer,
    );
  }

  /// Expressive Material 3 muted tertiary container.
  static Color expressiveOrchid(BuildContext context) =>
      isDark(context) ? const Color(0xFF452E3E) : const Color(0xFFF4E1EE);

  /// Root canvas: pure obsidian black (MinimalX) or active Expressive canvas.
  static Color canvas(BuildContext context) {
    if (isExpressive(context)) {
      final s = context.tokens.minxM3eColorScheme;
      return Color(isDark(context) ? s.darkCanvas : s.lightCanvas);
    }
    return isDark(context) ? const Color(0xFF000000) : const Color(0xFFEAE7E1);
  }

  /// Grouped inset card surface.
  static Color groupedSurface(BuildContext context) {
    final dark = isDark(context);
    if (isExpressive(context)) {
      final s = context.tokens.minxM3eColorScheme;
      return Color(dark ? s.darkSurface : s.lightSurface);
    }
    return dark ? const Color(0xFF1C1C1E) : const Color(0xFFF3F1EC);
  }

  /// Elevated control / secondary tile fill.
  static Color elevatedFill(BuildContext context) {
    final dark = isDark(context);
    if (isExpressive(context)) {
      final s = context.tokens.minxM3eColorScheme;
      return Color(dark ? s.darkSurfaceHigh : s.lightSurfaceHigh);
    }
    return dark ? const Color(0xFF2C2C2E) : const Color(0xFFE2DFD8);
  }

  /// Translucent glass fill for MinX-M3E Haze floating chrome & pills.
  static Color glassFill(BuildContext context, {bool strong = false}) {
    final dark = isDark(context);
    if (isExpressive(context)) {
      final s = context.tokens.minxM3eColorScheme;
      return Color(dark ? s.darkSurfaceHigh : s.lightSurface)
          .withAlpha(dark ? (strong ? 228 : 196) : (strong ? 242 : 216));
    }
    if (dark) {
      return Colors.white.withAlpha(strong ? 34 : 18);
    }
    return const Color(0xFFF3F1EC).withAlpha(strong ? 242 : 216);
  }

  /// Hairline divider matching MinX-M3E separators.
  static Color separator(BuildContext context) {
    if (isExpressive(context)) {
      final s = context.tokens.minxM3eColorScheme;
      return Color(isDark(context) ? s.darkBorder : s.lightBorder);
    }
    return isDark(context)
        ? const Color(0xFF38383A)
        : const Color(0xFFCEC9BF).withAlpha(180);
  }

  /// Subtle specular glass border rim.
  static Color glassBorder(BuildContext context, {bool active = false}) {
    final dark = isDark(context);
    if (isExpressive(context)) {
      final accent = expressivePrimary(context);
      if (active) {
        return accent.withAlpha(dark ? 115 : 105);
      }
      return dark ? Colors.white.withAlpha(22) : accent.withAlpha(22);
    }
    if (active) {
      return dark
          ? Colors.white.withAlpha(135)
          : const Color(0xFF262421).withAlpha(130);
    }
    return dark
        ? Colors.white.withAlpha(34)
        : const Color(0xFFCEC9BF);
  }

  /// Primary high-contrast ink.
  static Color label(BuildContext context) {
    if (isExpressive(context)) {
      return isDark(context)
          ? const Color(0xFFE7E6EC)
          : const Color(0xFF1E1B26);
    }
    return isDark(context) ? const Color(0xFFFFFFFF) : const Color(0xFF262421);
  }

  /// Secondary muted metadata ink.
  static Color secondaryLabel(BuildContext context) {
    if (isExpressive(context)) {
      return isDark(context)
          ? const Color(0xFFBFBDC7)
          : const Color(0xFF645E72);
    }
    return isDark(context) ? const Color(0xFF98989F) : const Color(0xFF6C6C70);
  }

  /// Tertiary subtle ink for counts & hints.
  static Color tertiaryLabel(BuildContext context) {
    if (isExpressive(context)) {
      return isDark(context)
          ? const Color(0xFF7B748A)
          : const Color(0xFF8C859B);
    }
    return isDark(context) ? const Color(0xFF636366) : const Color(0xFF8E8E93);
  }

  /// Primary pill background (monochrome in MinimalX, active Expressive scheme in M3E).
  static Color monoPillBg(BuildContext context) {
    if (isExpressive(context)) {
      final s = context.tokens.minxM3eColorScheme;
      return Color(isDark(context) ? s.darkPillBg : s.lightPillBg);
    }
    return isDark(context) ? const Color(0xFFFFFFFF) : const Color(0xFF111114);
  }

  /// Text/icon color inside [monoPillBg].
  static Color monoPillFg(BuildContext context) {
    if (isExpressive(context)) {
      final s = context.tokens.minxM3eColorScheme;
      return Color(isDark(context) ? s.darkPillFg : s.lightPillFg);
    }
    return isDark(context) ? const Color(0xFF0B0B0F) : const Color(0xFFFFFFFF);
  }

  /// Live / active indicator accent.
  static Color liveAccent(BuildContext context) {
    if (isExpressive(context)) {
      return expressivePrimary(context);
    }
    return isDark(context) ? accentRedDark : accentRedLight;
  }

  /// Calm, eye-friendly accent for currently selected / playing track titles
  /// and active media borders (sage-mint in MinimalX, active scheme in Expressive).
  static Color activeTrackInk(BuildContext context) {
    if (isExpressive(context)) {
      return expressivePrimary(context);
    }
    return isDark(context)
        ? const Color(0xFF7CC997)
        : const Color(0xFF3D7A52);
  }

  /// Active DSP / lossless badge accent.
  static Color signalGreen(BuildContext context) {
    if (isExpressive(context)) {
      return isDark(context)
          ? const Color(0xFF8FD19E)
          : const Color(0xFF3D7A52);
    }
    return isDark(context) ? accentGreenDark : accentGreenLight;
  }

  /// Crisp neutral / soft tonal chip fill for audio fidelity / source tags.
  static Color badgeFill(BuildContext context) {
    if (isExpressive(context)) {
      final s = context.tokens.minxM3eColorScheme;
      return Color(isDark(context) ? s.darkSurfaceHigh : s.lightSurfaceHigh);
    }
    return isDark(context)
        ? Colors.white.withAlpha(20)
        : Colors.black.withAlpha(14);
  }

  /// Material 3 tonal surface container helpers mapped onto MR palette.
  static Color surfaceContainerLow(BuildContext context) =>
      Theme.of(context).colorScheme.surfaceContainerLow;

  static Color surfaceContainer(BuildContext context) =>
      Theme.of(context).colorScheme.surfaceContainer;

  static Color surfaceContainerHigh(BuildContext context) =>
      Theme.of(context).colorScheme.surfaceContainerHigh;

  static Color surfaceContainerHighest(BuildContext context) =>
      Theme.of(context).colorScheme.surfaceContainerHighest;

  static Color outlineVariant(BuildContext context) =>
      Theme.of(context).colorScheme.outlineVariant;

  /// Border radius tokens anchored to MinX-M3E's `app_tokens.dart`, MinX-M3E
  /// glass, and Material 3 container geometry.
  static const double radiusBadge = 6;
  static const double radiusThumb = 8;
  static const double radiusCover = 12;
  static const double radiusControl = 12;
  static const double radiusCard = 16;
  static const double radiusSheet = 28;

  /// Generous bottom scroll clearance above the Navigation Bar + Mini-Player
  /// overlay so scrollable content never collides with the mini-player.
  static double bottomScrollClearance(BuildContext context) {
    final sysBottom = MediaQuery.paddingOf(context).bottom;
    return (sysBottom > 12 ? sysBottom : 12.0) + 186.0;
  }
}

/// Shared Material 3 motion curves & durations for smooth MinX-M3E UI
/// transitions across the whole app.
class MinxMotion {
  const MinxMotion._();

  static const Duration fast = Duration(milliseconds: 160);
  static const Duration medium = Duration(milliseconds: 240);
  static const Duration emphasized = Duration(milliseconds: 340);

  static const Curve standard = Curves.easeOutCubic;
  static const Curve emphasizedDecelerate = Curves.easeOutQuart;
  static const Curve emphasizedAccelerate = Curves.easeInCubic;
}

/// MinX-M3E-inspired Liquid Glass (Haze) container with optional backdrop blur
/// and crisp specular hairline border. Automatically skips blur when
/// [reduceMotion] is true for smooth low-overhead rendering.
class MinxGlassSurface extends StatelessWidget {
  const MinxGlassSurface({
    required this.child,
    super.key,
    this.borderRadius = MinxPalette.radiusCard,
    this.padding,
    this.blurSigma = 18,
    this.reduceMotion = false,
    this.strong = false,
    this.activeBorder = false,
    this.tint,
    this.borderColor,
  });

  final Widget child;
  final double borderRadius;
  final EdgeInsetsGeometry? padding;
  final double blurSigma;
  final bool reduceMotion;
  final bool strong;
  final bool activeBorder;
  final Color? tint;
  final Color? borderColor;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(borderRadius);
    final fill = tint ?? MinxPalette.glassFill(context, strong: strong);
    final border = borderColor ??
        MinxPalette.glassBorder(context, active: activeBorder);
    final dark = MinxPalette.isDark(context);

    final inner = Container(
      padding: padding,
      decoration: BoxDecoration(
        color: fill,
        borderRadius: radius,
        gradient: tint == null
            ? LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: dark
                    ? [
                        Colors.white.withAlpha(strong ? 38 : 22),
                        Colors.white.withAlpha(strong ? 16 : 9),
                      ]
                    : [
                        Colors.white.withAlpha(strong ? 242 : 216),
                        Colors.white.withAlpha(strong ? 210 : 182),
                      ],
              )
            : null,
        border: Border.all(color: border, width: activeBorder ? 1.15 : 0.75),
      ),
      child: child,
    );

    if (reduceMotion || blurSigma <= 0) {
      return ClipRRect(borderRadius: radius, child: inner);
    }

    return ClipRRect(
      borderRadius: radius,
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: blurSigma, sigmaY: blurSigma),
        child: inner,
      ),
    );
  }
}

/// MinX-M3E-style large iOS header (`34px` bold tight-tracked title) paired with
/// MinX-M3E monochrome circular glass action buttons on the right.
class MinxGlassHeader extends StatelessWidget {
  const MinxGlassHeader({
    super.key,
    this.title = '',
    this.eyebrow,
    this.leading,
    this.actions = const <Widget>[],
    this.badge,
    this.padding = const EdgeInsets.fromLTRB(20, 12, 16, 10),
  });

  final String title;
  final String? eyebrow;
  final Widget? leading;
  final List<Widget> actions;
  final Widget? badge;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final fg = MinxPalette.label(context);
    final muted = MinxPalette.secondaryLabel(context);

    final compactBar = title.isEmpty && eyebrow == null && badge == null;

    return Padding(
      padding: padding,
      child: Row(
        crossAxisAlignment:
            compactBar ? CrossAxisAlignment.center : CrossAxisAlignment.end,
        children: [
          if (leading != null) ...[
            leading!,
            const SizedBox(width: 10),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (eyebrow != null) ...[
                  Text(
                    eyebrow!.toUpperCase(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1.0,
                      color: muted,
                    ),
                  ),
                  const SizedBox(height: 2),
                ],
                if (title.isNotEmpty || badge != null)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (title.isNotEmpty)
                        Flexible(
                          child: Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 32,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.9,
                              height: 1.06,
                              color: fg,
                            ),
                          ),
                        ),
                      if (badge != null) ...[
                        if (title.isNotEmpty) const SizedBox(width: 8),
                        badge!,
                      ],
                    ],
                  ),
              ],
            ),
          ),
          if (actions.isNotEmpty) ...[
            const SizedBox(width: 8),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (var i = 0; i < actions.length; i++) ...[
                  if (i > 0) const SizedBox(width: 8),
                  actions[i],
                ],
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// Circular translucent glass icon button used across MR headers and heroes.
class MinxGlassIconButton extends StatelessWidget {
  const MinxGlassIconButton({
    required this.icon,
    required this.onTap,
    super.key,
    this.iconWidget,
    this.tooltip,
    this.size = 38,
    this.iconSize = 19,
    this.active = false,
    this.accentColor,
    this.badgeDot = false,
    this.transparent = false,
  });

  final IconData icon;
  final Widget? iconWidget;
  final VoidCallback onTap;
  final String? tooltip;
  final double size;
  final double iconSize;
  final bool active;
  final Color? accentColor;
  final bool badgeDot;
  final bool transparent;

  @override
  Widget build(BuildContext context) {
    final expressive = MinxPalette.isExpressive(context);
    final fg = active
        ? (accentColor ?? MinxPalette.monoPillFg(context))
        : MinxPalette.label(context);
    final bg = transparent
        ? Colors.transparent
        : (active
            ? (accentColor != null
                ? accentColor!.withAlpha(expressive ? 38 : 32)
                : (expressive
                    ? MinxPalette.monoPillBg(context)
                    : MinxPalette.monoPillBg(context)))
            : (expressive
                ? MinxPalette.elevatedFill(context)
                : MinxPalette.glassFill(context, strong: true)));
    final effectiveFg = active && expressive && accentColor == null
        ? MinxPalette.monoPillFg(context)
        : fg;
    final ShapeBorder buttonShape = transparent
        ? const CircleBorder()
        : (expressive
            ? RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(
                  active ? size * 0.34 : size * 0.42,
                ),
                side: BorderSide(
                  color: active && accentColor != null
                      ? accentColor!.withAlpha(90)
                      : MinxPalette.glassBorder(context, active: active),
                  width: 0.75,
                ),
              )
            : CircleBorder(
                side: BorderSide(
                  color: active && accentColor != null
                      ? accentColor!.withAlpha(110)
                      : MinxPalette.glassBorder(context, active: active),
                  width: 0.85,
                ),
              ));

    final button = Semantics(
      button: true,
      label: tooltip,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Material(
            color: bg,
            shape: buttonShape,
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              customBorder: buttonShape,
              onTap: () {
                HapticFeedback.selectionClick();
                onTap();
              },
              splashColor: effectiveFg.withAlpha(28),
              highlightColor: effectiveFg.withAlpha(16),
              child: SizedBox(
                width: size,
                height: size,
                child: iconWidget != null
                    ? Center(child: iconWidget)
                    : Icon(
                        icon,
                        size: expressive ? iconSize + 1.5 : iconSize,
                        color: effectiveFg,
                      ),
              ),
            ),
          ),
          if (badgeDot)
            Positioned(
              top: 1,
              right: 1,
              child: IgnorePointer(
                child: Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: MinxPalette.liveAccent(context),
                    border: Border.all(
                      color: MinxPalette.canvas(context),
                      width: 1.4,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
    return tooltip == null ? button : Tooltip(message: tooltip!, child: button);
  }
}

/// Crisp section heading with optional subtitle and trailing glass action pill.
class MinxSectionHeader extends StatelessWidget {
  const MinxSectionHeader({
    required this.title,
    super.key,
    this.subtitle,
    this.actionLabel,
    this.onAction,
    this.uppercase = false,
    this.padding = const EdgeInsets.fromLTRB(20, 18, 20, 8),
  });

  final String title;
  final String? subtitle;
  final String? actionLabel;
  final VoidCallback? onAction;
  final bool uppercase;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final expressive = MinxPalette.isExpressive(context);
    final fg = uppercase
        ? MinxPalette.secondaryLabel(context)
        : MinxPalette.label(context);
    final muted = MinxPalette.secondaryLabel(context);

    return Padding(
      padding: padding,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  uppercase ? title.toUpperCase() : title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: uppercase
                      ? TextStyle(
                          fontSize: 12,
                          fontWeight:
                              expressive ? FontWeight.w700 : FontWeight.w600,
                          letterSpacing: expressive ? 0.8 : 0.65,
                          color: fg,
                        )
                      : TextStyle(
                          fontSize: expressive ? 21 : 20,
                          fontWeight:
                              expressive ? FontWeight.w800 : FontWeight.w700,
                          letterSpacing: expressive ? -0.55 : -0.45,
                          color: fg,
                        ),
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: 1),
                  Text(
                    subtitle!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12.5, color: muted),
                  ),
                ],
              ],
            ),
          ),
          if (actionLabel != null && onAction != null)
            Material(
              color: expressive
                  ? MinxPalette.expressiveLavender(context)
                  : (MinxPalette.isDark(context)
                      ? MinxPalette.elevatedFill(context)
                      : const Color(0xFFF8F6F3)),
              shape: StadiumBorder(
                side: BorderSide(
                  color: !expressive && !MinxPalette.isDark(context)
                      ? const Color(0xFFD4CFC6)
                      : MinxPalette.glassBorder(context),
                  width: 0.7,
                ),
              ),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                customBorder: const StadiumBorder(),
                onTap: () {
                  HapticFeedback.selectionClick();
                  onAction!();
                },
                child: Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: expressive ? 12 : 10,
                    vertical: expressive ? 6 : 5,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        actionLabel!,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight:
                              expressive ? FontWeight.w700 : FontWeight.w600,
                          color: expressive
                              ? Color(
                                  MinxPalette.isDark(context)
                                      ? context.tokens.minxM3eColorScheme
                                          .darkOnSecondaryContainer
                                      : context.tokens.minxM3eColorScheme
                                          .lightOnSecondaryContainer,
                                )
                              : MinxPalette.label(context),
                        ),
                      ),
                      if (expressive) ...[
                        const SizedBox(width: 3),
                        Icon(
                          Icons.arrow_forward_rounded,
                          size: 13,
                          color: MinxPalette.expressivePrimary(context),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// MinX-M3E iOS inset grouped container with optional hairline dividers indented
/// to align cleanly past leading icon tiles.
class MinxGroupedCard extends StatelessWidget {
  const MinxGroupedCard({
    required this.children,
    super.key,
    this.dividerIndent = 58,
    this.showDividers = true,
    this.borderRadius = MinxPalette.radiusCard,
    this.margin = EdgeInsets.zero,
    this.padding = EdgeInsets.zero,
    this.color,
  });

  final List<Widget> children;
  final double dividerIndent;
  final bool showDividers;
  final double borderRadius;
  final EdgeInsetsGeometry margin;
  final EdgeInsetsGeometry padding;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final expressive = MinxPalette.isExpressive(context);
    final effectiveRadius =
        expressive ? (borderRadius + 4).clamp(16.0, 28.0) : borderRadius;
    final sep = MinxPalette.separator(context);
    final bg = color ?? MinxPalette.groupedSurface(context);

    return Container(
      margin: margin,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(effectiveRadius),
        border: Border.all(
          color: MinxPalette.glassBorder(context),
          width: expressive ? 0.85 : 0.7,
        ),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(effectiveRadius),
        child: Padding(
          padding: padding,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < children.length; i++) ...[
                if (showDividers && i > 0)
                  Padding(
                    padding: EdgeInsets.only(left: dividerIndent),
                    child: Container(height: 0.6, color: sep),
                  ),
                children[i],
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Leading rounded-square icon tile used in MinX-M3E inset grouped rows.
class MinxIconTile extends StatelessWidget {
  const MinxIconTile({
    required this.icon,
    super.key,
    this.color,
    this.size = 30,
    this.iconSize = 16.5,
    this.monochrome = false,
  });

  final IconData icon;
  final Color? color;
  final double size;
  final double iconSize;
  final bool monochrome;

  @override
  Widget build(BuildContext context) {
    final dark = MinxPalette.isDark(context);
    final expressiveIcons = MinxPalette.useExpressiveIcons(context);
    if (expressiveIcons) {
      final tonalAccent = color ?? MinxPalette.expressivePrimary(context);
      final bg = monochrome
          ? MinxPalette.elevatedFill(context)
          : tonalAccent.withAlpha(dark ? 36 : 26);
      final fg = monochrome
          ? MinxPalette.label(context)
          : Color.lerp(
              tonalAccent,
              MinxPalette.label(context),
              dark ? 0.16 : 0.10,
            )!;
      final tileSize = size + 4;
      return Container(
        width: tileSize,
        height: tileSize,
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(11),
        ),
        child: Center(
          child: Icon(icon, size: iconSize + 1.5, color: fg),
        ),
      );
    }

    // Original MinimalX icon tile: compact 30x30 rounded square
    final bg = monochrome
        ? (dark ? Colors.white.withAlpha(24) : Colors.black.withAlpha(14))
        : (color ?? MinxPalette.accentBlueDark);
    final fg = monochrome ? MinxPalette.label(context) : Colors.white;

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(8),
        border: monochrome
            ? Border.all(color: MinxPalette.glassBorder(context), width: 0.7)
            : null,
      ),
      child: Center(
        child: Icon(icon, size: iconSize, color: fg),
      ),
    );
  }
}

/// MinX-M3E inset grouped row with optional icon tile, title, subtitle,
/// trailing fidelity badge or custom control, and iOS chevron.
class MinxGroupedRow extends StatelessWidget {
  const MinxGroupedRow({
    required this.title,
    super.key,
    this.subtitle,
    this.leading,
    this.icon,
    this.iconColor,
    this.monochromeIcon = false,
    this.badgeText,
    this.badgeColor,
    this.trailing,
    this.showChevron = true,
    this.onTap,
    this.padding = const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
  });

  final String title;
  final String? subtitle;
  final Widget? leading;
  final IconData? icon;
  final Color? iconColor;
  final bool monochromeIcon;
  final String? badgeText;
  final Color? badgeColor;
  final Widget? trailing;
  final bool showChevron;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final fg = MinxPalette.label(context);
    final muted = MinxPalette.secondaryLabel(context);
    final leadWidget = leading ??
        (icon != null
            ? MinxIconTile(
                icon: icon!,
                color: iconColor,
                monochrome: monochromeIcon,
              )
            : null);

    final row = Padding(
      padding: padding,
      child: Row(
        children: [
          if (leadWidget != null) ...[
            leadWidget,
            const SizedBox(width: 13),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w500,
                    letterSpacing: -0.2,
                    color: fg,
                  ),
                ),
                if (subtitle != null && subtitle!.isNotEmpty) ...[
                  const SizedBox(height: 1.5),
                  Text(
                    subtitle!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12.5,
                      color: muted,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (badgeText != null && badgeText!.isNotEmpty) ...[
            const SizedBox(width: 8),
            MinxFidelityBadge(label: badgeText!, accent: badgeColor),
          ],
          if (trailing != null) ...[
            const SizedBox(width: 8),
            trailing!,
          ] else if (showChevron && onTap != null) ...[
            const SizedBox(width: 6),
            Icon(
              Icons.chevron_right_rounded,
              size: 19,
              color: MinxPalette.tertiaryLabel(context),
            ),
          ],
        ],
      ),
    );

    if (onTap == null) return row;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () {
          HapticFeedback.selectionClick();
          onTap!();
        },
        splashColor: fg.withAlpha(14),
        highlightColor: fg.withAlpha(10),
        child: row,
      ),
    );
  }
}

/// MinX-M3E-inspired crisp micro pill badge for audio fidelity / source / live status.
class MinxFidelityBadge extends StatelessWidget {
  const MinxFidelityBadge({
    required this.label,
    super.key,
    this.accent,
    this.icon,
    this.filled = false,
  });

  final String label;
  final Color? accent;
  final IconData? icon;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    final dark = MinxPalette.isDark(context);
    final expressive = MinxPalette.isExpressive(context);
    final color = accent ?? MinxPalette.secondaryLabel(context);
    final bg = filled
        ? color.withAlpha(dark ? 46 : 38)
        : (accent != null
            ? color.withAlpha(dark ? 32 : 28)
            : MinxPalette.badgeFill(context));

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: expressive ? 8 : 6.5,
        vertical: expressive ? 3 : 2.5,
      ),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(
          expressive ? 999 : MinxPalette.radiusBadge,
        ),
        border: Border.all(
          color: accent != null
              ? color.withAlpha(dark ? 78 : 112)
              : MinxPalette.glassBorder(context),
          width: dark ? 0.65 : 0.8,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 10.5, color: color),
            const SizedBox(width: 3),
          ],
          Text(
            label,
            maxLines: 1,
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.35,
              color: accent != null ? color : MinxPalette.label(context),
            ),
          ),
        ],
      ),
    );
  }
}

/// MinX-M3E monochrome glass pill chip used in horizontal filter bars.
class MinxGlassPill extends StatelessWidget {
  const MinxGlassPill({
    required this.label,
    required this.selected,
    required this.onTap,
    super.key,
    this.icon,
    this.count,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final IconData? icon;
  final int? count;

  @override
  Widget build(BuildContext context) {
    final expressive = MinxPalette.isExpressive(context);
    final bg = selected
        ? MinxPalette.monoPillBg(context)
        : MinxPalette.groupedSurface(context);
    final fg = selected
        ? MinxPalette.monoPillFg(context)
        : MinxPalette.label(context);
    final radius = BorderRadius.circular(
      expressive ? (selected ? 16 : 24) : 999,
    );

    return AnimatedContainer(
      duration: expressive ? const Duration(milliseconds: 250) : MinxMotion.fast,
      curve: expressive ? MinxMotion.emphasizedDecelerate : MinxMotion.standard,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: radius,
        border: Border.all(
          color: selected
              ? Colors.transparent
              : MinxPalette.glassBorder(context),
          width: 0.75,
        ),
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: radius,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          borderRadius: radius,
          onTap: () {
            HapticFeedback.selectionClick();
            onTap();
          },
          splashColor: fg.withAlpha(24),
          highlightColor: fg.withAlpha(14),
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: expressive ? 15 : 13,
              vertical: expressive ? 8.5 : 7.5,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (icon != null) ...[
                  Icon(icon, size: expressive ? 15.5 : 14, color: fg),
                  const SizedBox(width: 5.5),
                ] else if (expressive && selected) ...[
                  Icon(Icons.check_rounded, size: 15, color: fg),
                  const SizedBox(width: 5),
                ],
                Text(
                  label,
                  maxLines: 1,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    letterSpacing: -0.15,
                    color: fg,
                  ),
                ),
                if (count != null) ...[
                  const SizedBox(width: 5),
                  Text(
                    '$count',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: fg.withAlpha(selected ? 185 : 140),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// MinX-M3E / Material 3 Expressive capsule segmented control.
class MinxCapsuleTabs<T> extends StatelessWidget {
  const MinxCapsuleTabs({
    required this.items,
    required this.selected,
    required this.onSelected,
    this.accents,
    super.key,
  });

  final List<({T value, String label, IconData? icon})> items;
  final T selected;
  final ValueChanged<T> onSelected;
  final List<Color>? accents;

  @override
  Widget build(BuildContext context) {
    final dark = MinxPalette.isDark(context);
    final expressive = MinxPalette.isExpressive(context);
    final bg = expressive
        ? MinxPalette.groupedSurface(context)
        : MinxPalette.elevatedFill(context);
    final defaultActiveBg = MinxPalette.monoPillBg(context);
    final defaultActiveFg = MinxPalette.monoPillFg(context);
    final inactiveFg = expressive
        ? MinxPalette.label(context).withAlpha(205)
        : MinxPalette.secondaryLabel(context);
    final outerRadius = expressive ? 999.0 : 12.0;
    final innerRadius = expressive ? 999.0 : 9.0;

    final selectedIdx = items.indexWhere((item) => item.value == selected);
    final activeIdx = selectedIdx >= 0 ? selectedIdx : 0;
    final activeTabAccent =
        accents != null && activeIdx < accents!.length ? accents![activeIdx] : null;
    final activePillBg = expressive && activeTabAccent != null
        ? (dark
            ? Color.lerp(
                const Color(0xFF2E2A3B),
                activeTabAccent,
                0.28,
              )!
            : activeTabAccent)
        : defaultActiveBg;

    return Container(
      padding: EdgeInsets.all(expressive ? 4 : 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(outerRadius),
        border: Border.all(
          color: MinxPalette.glassBorder(context),
          width: expressive ? 0.85 : 0.65,
        ),
      ),
      child: PillGlideTrack(
        count: items.length,
        selectedIndex: activeIdx,
        pillDecoration: BoxDecoration(
          color: activePillBg,
          borderRadius: BorderRadius.circular(innerRadius),
        ),
        child: Row(
          children: [
            for (var i = 0; i < items.length; i++)
              Expanded(
                child: Builder(
                  builder: (_) {
                    final item = items[i];
                    final isSelected = item.value == selected;
                    final tabAccent =
                        accents != null && i < accents!.length ? accents![i] : null;
                    final activeFg = expressive && tabAccent != null
                        ? (dark ? const Color(0xFFF3EFFB) : Colors.white)
                        : defaultActiveFg;
                    final inactiveIconColor = expressive && tabAccent != null
                        ? Color.lerp(inactiveFg, tabAccent, 0.45)!
                        : inactiveFg;

                    return Material(
                      color: Colors.transparent,
                      borderRadius: BorderRadius.circular(innerRadius),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(innerRadius),
                        onTap: () {
                          HapticFeedback.selectionClick();
                          onSelected(item.value);
                        },
                        child: Padding(
                          padding: EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: expressive ? 9 : 8,
                          ),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (item.icon != null) ...[
                                  AnimatedScale(
                                    scale: expressive && isSelected ? 1.08 : 1.0,
                                    duration: MinxMotion.fast,
                                    curve: Curves.easeOutCubic,
                                    child: Icon(
                                      item.icon,
                                      size: expressive ? 15.5 : 14,
                                      color: isSelected
                                          ? activeFg
                                          : inactiveIconColor,
                                    ),
                                  ),
                                  const SizedBox(width: 4.5),
                                ] else if (expressive && isSelected) ...[
                                  Icon(
                                    Icons.check_rounded,
                                    size: 14.5,
                                    color: activeFg,
                                  ),
                                  const SizedBox(width: 4.5),
                                ],
                                Text(
                                  item.label,
                                  maxLines: 1,
                                  softWrap: false,
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: isSelected
                                        ? FontWeight.w700
                                        : FontWeight.w500,
                                    color: isSelected ? activeFg : inactiveFg,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }
}

bool _isTrueLosslessTrack(MediaTrack track) {
  final lowerPath = track.localFilePath.trim().toLowerCase();
  if (lowerPath.endsWith('.flac') ||
      lowerPath.endsWith('.wav') ||
      lowerPath.endsWith('.alac') ||
      lowerPath.endsWith('.aiff') ||
      lowerPath.endsWith('.aif') ||
      lowerPath.endsWith('.dsf') ||
      lowerPath.endsWith('.dff') ||
      lowerPath.endsWith('.wv') ||
      lowerPath.endsWith('.ape')) {
    return true;
  }
  if ((track.isLocal || track.isLocalOrigin) && track.isLosslessAvailable) {
    return true;
  }
  if (track.provider == TrackProvider.server && track.isLosslessAvailable) {
    return true;
  }
  return false;
}

/// Appealing icon + label + color spec for a track's source or audio quality.
({IconData icon, String label, Color? accent}) minxTrackBadgeSpec(
  MediaTrack track,
  BuildContext context,
) {
  final dark = MinxPalette.isDark(context);
  if (track.isLive || track.provider == TrackProvider.radio) {
    return (
      icon: Icons.podcasts_rounded,
      label: 'Live',
      accent: dark ? const Color(0xFFE598AC) : const Color(0xFFB8546E),
    );
  }
  if (_isTrueLosslessTrack(track)) {
    return (
      icon: Icons.hd_rounded,
      label: 'Lossless',
      accent: dark ? const Color(0xFF8FD1A4) : const Color(0xFF1E6B3B),
    );
  }
  if (track.isLocal || track.isLocalOrigin) {
    return (
      icon: Icons.audio_file_rounded,
      label: 'Device',
      accent: dark ? const Color(0xFF8BB8E8) : const Color(0xFF4A78A8),
    );
  }
  if (track.provider == TrackProvider.soundcloud) {
    return (
      icon: Icons.cloud_queue_rounded,
      label: 'Cloud',
      accent: dark ? const Color(0xFFDFB885) : const Color(0xFF9E753E),
    );
  }
  return (
    icon: Icons.music_note_rounded,
    label: 'Stream',
    accent: null,
  );
}

/// Compact source/fidelity badge helper derived cleanly from [MediaTrack].
String minxTrackBadgeLabel(MediaTrack track) {
  if (track.isLive || track.provider == TrackProvider.radio) return 'Live';
  if (_isTrueLosslessTrack(track)) return 'Lossless';
  if (track.isLocal || track.isLocalOrigin) return 'Device';
  if (track.provider == TrackProvider.soundcloud) return 'Cloud';
  return 'Stream';
}

typedef MinxCoverBuilder = Widget Function(Widget cover, VoidCallback onTap);

/// Clean MinX-M3E media list row with rounded artwork, live playing
/// indicator, fidelity micro-badge, and overflow menu button.
class MinxMediaRow extends StatelessWidget {
  const MinxMediaRow({
    required this.track,
    required this.onTap,
    this.coverBuilder,
    super.key,
    this.isActive = false,
    this.isPlaying = false,
    this.onMore,
    this.onLongPress,
    this.trailing,
    this.showBadge = true,
    this.hideGenericStreamBadge = false,
    this.coverSize = 48,
  });

  final MediaTrack track;
  final VoidCallback onTap;
  final MinxCoverBuilder? coverBuilder;
  final bool isActive;
  final bool isPlaying;
  final VoidCallback? onMore;
  final VoidCallback? onLongPress;
  final Widget? trailing;
  final bool showBadge;
  final bool hideGenericStreamBadge;
  final double coverSize;

  Widget _wrapCover(Widget cover) => coverBuilder?.call(cover, onTap) ?? cover;

  @override
  Widget build(BuildContext context) {
    final expressive = MinxPalette.isExpressive(context);
    final thumbRadius = expressive ? 10.0 : MinxPalette.radiusThumb;
    final fg = MinxPalette.label(context);
    final muted = MinxPalette.secondaryLabel(context);
    final badgeSpec = minxTrackBadgeSpec(track, context);

    return Material(
      color: isActive
          ? (expressive
              ? MinxPalette.expressivePrimary(context).withAlpha(
                  MinxPalette.isDark(context) ? 28 : 20,
                )
              : fg.withAlpha(12))
          : Colors.transparent,
      borderRadius: expressive ? BorderRadius.circular(18) : BorderRadius.zero,
      clipBehavior: expressive ? Clip.antiAlias : Clip.none,
      child: InkWell(
        onLongPress: onLongPress,
        borderRadius:
            expressive ? BorderRadius.circular(18) : BorderRadius.zero,
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        splashColor: fg.withAlpha(16),
        highlightColor: fg.withAlpha(10),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
          child: Row(
            children: [
              _wrapCover(
                SizedBox(
                  width: coverSize,
                  height: coverSize,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(thumbRadius),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        TrackArtwork(
                          imageUrl: track.effectiveArtwork,
                          localPath: track.localCoverPath,
                          seed: track.accentSeed,
                          size: coverSize,
                          radius: thumbRadius,
                          isLive: track.isLive,
                          fallbackVideoId: track.videoId ?? '',
                        ),
                        if (isActive)
                          ColoredBox(
                            color: Colors.black.withAlpha(125),
                            child: Center(
                              child: isPlaying
                                  ? const AnimatedPlayingBars(
                                      color: Colors.white,
                                      width: 15,
                                      height: 12,
                                    )
                                  : const Icon(
                                      Icons.play_arrow_rounded,
                                      size: 20,
                                      color: Colors.white,
                                    ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      context.musicTitle(track.title),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: isActive ? FontWeight.w700 : FontWeight.w600,
                        letterSpacing: -0.2,
                        color:
                            isActive ? MinxPalette.activeTrackInk(context) : fg,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        if (showBadge &&
                            (!hideGenericStreamBadge ||
                                badgeSpec.label != 'Stream')) ...[
                          MinxFidelityBadge(
                            label: badgeSpec.label,
                            icon: badgeSpec.icon,
                            accent: badgeSpec.accent,
                          ),
                          const SizedBox(width: 6),
                        ],
                        Expanded(
                          child: Text(
                            track.artist.isNotEmpty ? context.musicArtist(track.artist) : 'Unknown artist',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 12.5, color: muted),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              if (trailing != null) ...[
                const SizedBox(width: 6),
                trailing!,
              ],
              if (onMore != null)
                IconButton(
                  onPressed: onMore,
                  icon: Icon(
                    Icons.more_horiz_rounded,
                    size: 19,
                    color: muted,
                  ),
                  visualDensity: VisualDensity.compact,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
                  tooltip: 'More options',
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Square artwork card for MinX-M3E horizontal shelves & grids.
class MinxMediaCard extends StatelessWidget {
  const MinxMediaCard({
    required this.title,
    required this.subtitle,
    required this.artwork,
    required this.onTap,
    this.coverBuilder,
    super.key,
    this.width = 148,
    this.badgeText,
    this.badgeIcon,
    this.badgeAccent,
    this.isActive = false,
    this.isPlaying = false,
    this.onLongPress,
  });

  final String title;
  final String subtitle;
  final Widget artwork;
  final VoidCallback onTap;
  final MinxCoverBuilder? coverBuilder;
  final VoidCallback? onLongPress;
  final double width;
  final String? badgeText;
  final IconData? badgeIcon;
  final Color? badgeAccent;
  final bool isActive;
  final bool isPlaying;

  Widget _wrapCover(Widget cover) => coverBuilder?.call(cover, onTap) ?? cover;

  @override
  Widget build(BuildContext context) {
    final expressive = MinxPalette.isExpressive(context);
    final coverRadius = expressive ? 16.0 : MinxPalette.radiusCover;
    final fg = MinxPalette.label(context);
    final muted = MinxPalette.secondaryLabel(context);

    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(coverRadius),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        borderRadius: BorderRadius.circular(coverRadius),
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        onLongPress: onLongPress,
        splashColor: fg.withAlpha(18),
        highlightColor: fg.withAlpha(10),
        child: SizedBox(
          width: width,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            _wrapCover(
              AspectRatio(
                aspectRatio: 1,
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(coverRadius),
                    border: Border.all(
                      color: isActive
                          ? MinxPalette.activeTrackInk(context).withAlpha(88)
                          : MinxPalette.glassBorder(context),
                      width: isActive ? 1.0 : 0.7,
                    ),
                    boxShadow: isActive
                        ? [
                            BoxShadow(
                              color: MinxPalette.activeTrackInk(context)
                                  .withAlpha(28),
                              blurRadius: 10,
                              spreadRadius: -2,
                            ),
                          ]
                        : null,
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(coverRadius - 0.5),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        artwork,
                        if (badgeText != null && badgeText!.isNotEmpty)
                          Positioned(
                            left: 7,
                            top: 7,
                            child: Builder(
                              builder: (_) {
                                final overlayFg = badgeAccent == null
                                    ? Colors.white
                                    : (badgeAccent!.computeLuminance() < 0.32
                                        ? Color.lerp(
                                            badgeAccent!,
                                            Colors.white,
                                            0.58,
                                          )!
                                        : badgeAccent!);
                                return Container(
                                  padding: EdgeInsets.symmetric(
                                    horizontal: badgeIcon != null ? 7 : 7.5,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: const Color(0xDE121116),
                                    borderRadius: BorderRadius.circular(999),
                                    border: Border.all(
                                      color: overlayFg.withAlpha(115),
                                      width: 0.7,
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      if (badgeIcon != null) ...[
                                        Icon(
                                          badgeIcon,
                                          size: 11,
                                          color: overlayFg,
                                        ),
                                        const SizedBox(width: 3.5),
                                      ],
                                      Text(
                                        badgeText!,
                                        style: TextStyle(
                                          fontSize: 9.5,
                                          fontWeight: FontWeight.w700,
                                          letterSpacing: 0.15,
                                          color: overlayFg,
                                        ),
                                      ),
                                    ],
                                  ),
                                );
                              },
                            ),
                          ),
                        if (isActive)
                          Positioned(
                            right: 7,
                            bottom: 7,
                            child: Container(
                              width: expressive ? 32 : 28,
                              height: expressive ? 32 : 28,
                              decoration: BoxDecoration(
                                shape: expressive
                                    ? BoxShape.rectangle
                                    : BoxShape.circle,
                                borderRadius: expressive
                                    ? BorderRadius.circular(11)
                                    : null,
                                color: expressive
                                    ? MinxPalette.monoPillBg(context)
                                    : Colors.black.withAlpha(185),
                                border: Border.all(
                                  color: Colors.white.withAlpha(80),
                                  width: 0.7,
                                ),
                              ),
                              child: Center(
                                child: isPlaying
                                    ? AnimatedPlayingBars(
                                        color: expressive
                                            ? MinxPalette.monoPillFg(context)
                                            : Colors.white,
                                        width: 13,
                                        height: 10.5,
                                      )
                                    : Icon(
                                        Icons.play_arrow_rounded,
                                        size: expressive ? 18 : 16,
                                        color: expressive
                                            ? MinxPalette.monoPillFg(context)
                                            : Colors.white,
                                      ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 7),
            Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: isActive ? FontWeight.w700 : FontWeight.w600,
                letterSpacing: -0.2,
                color: isActive ? MinxPalette.activeTrackInk(context) : fg,
              ),
            ),
            const SizedBox(height: 1),
            Text(
              subtitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 12, color: muted),
            ),
          ],
        ),
      ),
      ),
    );
  }
}

/// Branded streaming provider identifiers rendered by [MinxProviderIcon].
enum MinxProviderBrand {
  ytMusic,
  soundCloud,
}

/// Renders the exact YouTube Music or SoundCloud logo in two distinct styles:
/// - **MinimalX**: authentic official circular brand logo (`#FF0000` / `#FF5500`).
/// - **Material 3 Expressive**: bespoke duotone rounded-squircle badge with
///   softly rounded M3 Expressive logo geometry and calm eye-friendly tones.
class MinxProviderIcon extends StatelessWidget {
  const MinxProviderIcon({
    required this.brand,
    this.size = 34,
    this.forceExpressive,
    super.key,
  });

  final MinxProviderBrand brand;
  final double size;
  final bool? forceExpressive;

  static const String _ytMusicClassicSvg = '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 48 48" width="48" height="48" fill="none">
  <circle cx="24" cy="24" r="23" fill="#FF0000" />
  <circle cx="24" cy="24" r="13.5" stroke="#FFFFFF" stroke-width="2.2" />
  <path d="M 20.4 17.6 L 31.2 24 L 20.4 30.4 Z" fill="#FFFFFF" />
</svg>
''';

  static const String _soundCloudClassicSvg = '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 48 48" width="48" height="48" fill="none">
  <circle cx="24" cy="24" r="23" fill="#FF5500" />
  <rect x="10" y="25" width="2.5" height="6.5" rx="1.25" fill="#FFFFFF" />
  <rect x="14" y="22" width="2.5" height="9.5" rx="1.25" fill="#FFFFFF" />
  <rect x="18" y="19.5" width="2.5" height="12" rx="1.25" fill="#FFFFFF" />
  <rect x="22" y="21" width="2.5" height="10.5" rx="1.25" fill="#FFFFFF" />
  <path d="M 26 31.5 L 34.8 31.5 A 4.4 4.4 0 0 0 35.1 22.8 A 6.6 6.6 0 0 0 26 17.6 Z" fill="#FFFFFF" />
</svg>
''';

  static String _ytMusicExpressiveSvg({required bool isDark}) {
    final container = isDark ? '#3F2631' : '#F6DCE4';
    final innerDisc = isDark ? '#543240' : '#EFC3D0';
    final glyph = isDark ? '#F0A4B8' : '#B83D5B';
    return '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 48 48" width="48" height="48" fill="none">
  <rect x="2" y="2" width="44" height="44" rx="15" fill="$container" />
  <circle cx="24" cy="24" r="14.2" fill="$innerDisc" opacity="0.55" />
  <circle cx="24" cy="24" r="13.2" stroke="$glyph" stroke-width="2.6" stroke-linecap="round" />
  <path d="M 21.2 18.2 C 20.1 17.55 19.2 18.08 19.2 19.35 L 19.2 28.65 C 19.2 29.92 20.1 30.45 21.2 29.8 L 29.4 25.15 C 30.5 24.52 30.5 23.48 29.4 22.85 Z" fill="$glyph" />
</svg>
''';
  }

  static String _soundCloudExpressiveSvg({required bool isDark}) {
    final container = isDark ? '#3D2E22' : '#F7E5D6';
    final glyph = isDark ? '#E8AE7F' : '#B86228';
    return '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 48 48" width="48" height="48" fill="none">
  <rect x="2" y="2" width="44" height="44" rx="15" fill="$container" />
  <rect x="9.2" y="24.8" width="2.9" height="7.4" rx="1.45" fill="$glyph" opacity="0.68" />
  <rect x="13.5" y="21.6" width="2.9" height="10.6" rx="1.45" fill="$glyph" opacity="0.82" />
  <rect x="17.8" y="19.0" width="2.9" height="13.2" rx="1.45" fill="$glyph" opacity="0.93" />
  <rect x="22.1" y="20.4" width="2.9" height="11.8" rx="1.45" fill="$glyph" />
  <path d="M 27.6 32.2 L 34.4 32.2 A 4.7 4.7 0 0 0 34.9 22.85 A 6.9 6.9 0 0 0 26.2 17.55 C 25.95 17.68 25.8 17.95 25.8 18.25 L 25.8 30.4 C 25.8 31.4 26.6 32.2 27.6 32.2 Z" fill="$glyph" />
</svg>
''';
  }

  @override
  Widget build(BuildContext context) {
    final dark = MinxPalette.isDark(context);
    final expressive = forceExpressive ?? MinxPalette.useExpressiveIcons(context);
    final svg = switch (brand) {
      MinxProviderBrand.ytMusic => expressive
          ? _ytMusicExpressiveSvg(isDark: dark)
          : _ytMusicClassicSvg,
      MinxProviderBrand.soundCloud => expressive
          ? _soundCloudExpressiveSvg(isDark: dark)
          : _soundCloudClassicSvg,
    };
    return SvgPicture.string(
      svg,
      width: size,
      height: size,
      semanticsLabel: brand == MinxProviderBrand.ytMusic
          ? 'YouTube Music'
          : 'SoundCloud',
    );
  }
}
