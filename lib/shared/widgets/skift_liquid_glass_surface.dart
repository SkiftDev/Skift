import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

/// Shared cached GPU blur filter for the Skift Liquid Glass Blur skill
/// (`docs/LIQUID_GLASS_BLUR_SKILL.md`).
final ui.ImageFilter kSkiftLiquidGlassBlur =
    ui.ImageFilter.blur(sigmaX: 27, sigmaY: 27);

/// Soft dark-mode text contrast halo so white labels stay razor-sharp over
/// bright artwork behind Liquid Glass.
const List<Shadow> kSkiftLiquidGlassTextShadows = [
  Shadow(
    color: Color(0x88000000),
    blurRadius: 7,
    offset: Offset(0, 0.8),
  ),
];

/// Optical density preset for [SkiftLiquidGlassSurface].
enum SkiftLiquidGlassVariant {
  /// Crystal-clear refractive glass tuned for floating controls, docks, pills,
  /// and mini-players so ambient backdrops & scrolling art visibly glow and
  /// refract through the surface with crisp directional bevel highlights.
  control,

  /// Slightly denser balanced glass tuned for full floating modals over sharp
  /// text/artwork (Audio Quality modal).
  modal,
}

/// Inner frosted platter tokens matching `docs/LIQUID_GLASS_BLUR_SKILL.md`.
class SkiftLiquidGlassTokens {
  const SkiftLiquidGlassTokens._();

  /// Translucent fill for inner segments inside an enclosing Liquid Glass dock.
  /// Inactive segments stay ultra-clear so the parent glass shines seamlessly;
  /// active segments lift with a luminous tinted glass pill.
  static Color innerFill({
    required bool isDark,
    bool active = false,
    Color? accent,
  }) {
    if (active && accent != null) {
      return accent.withAlpha(isDark ? 60 : 38);
    }
    if (active) {
      return isDark ? Colors.white.withAlpha(42) : Colors.black.withAlpha(14);
    }
    return isDark ? Colors.white.withAlpha(8) : Colors.white.withAlpha(120);
  }

  static Color innerBorder({
    required bool isDark,
    bool active = false,
    Color? accent,
  }) {
    if (active && accent != null) {
      return accent.withAlpha(isDark ? 168 : 148);
    }
    if (active) {
      return isDark ? Colors.white.withAlpha(124) : Colors.black.withAlpha(34);
    }
    return Colors.transparent;
  }

  static Color innerDivider({required bool isDark}) =>
      isDark ? Colors.white.withAlpha(24) : Colors.black.withAlpha(14);
}

/// Directional specular liquid-glass rim painter: bright silver-white glint on
/// top-left and bottom-right bevels, fading softly along the diagonal edges
/// like real curved Apple iOS 26 Liquid Glass.
class _LiquidGlassSpecularRimPainter extends CustomPainter {
  const _LiquidGlassSpecularRimPainter({
    required this.borderRadius,
    required this.isDark,
    this.tintColor,
    this.strokeWidth = 1.05,
  });

  final BorderRadius borderRadius;
  final bool isDark;
  final Color? tintColor;
  final double strokeWidth;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final rect = Offset.zero & size;
    final inset = strokeWidth * 0.5;
    final rrect = borderRadius.toRRect(rect).deflate(inset);

    final hi = tintColor != null
        ? Color.lerp(Colors.white, tintColor, 0.35)!
        : Colors.white;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..isAntiAlias = true
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        stops: const [0.0, 0.28, 0.52, 0.78, 1.0],
        colors: isDark
            ? [
                hi.withAlpha(92),
                hi.withAlpha(28),
                hi.withAlpha(10),
                hi.withAlpha(24),
                hi.withAlpha(58),
              ]
            : [
                Colors.white.withAlpha(215),
                Colors.white.withAlpha(128),
                Colors.black.withAlpha(14),
                Colors.white.withAlpha(118),
                Colors.white.withAlpha(200),
              ],
      ).createShader(rect);

    canvas.drawRRect(rrect, paint);
  }

  @override
  bool shouldRepaint(_LiquidGlassSpecularRimPainter oldDelegate) {
    return oldDelegate.borderRadius != borderRadius ||
        oldDelegate.isDark != isDark ||
        oldDelegate.tintColor != tintColor ||
        oldDelegate.strokeWidth != strokeWidth;
  }
}

/// Pure optical backdrop stack (BackdropFilter + translucent body gradient +
/// curved lens gloss + directional specular rim).
class SkiftLiquidGlassBackdrop extends StatelessWidget {
  const SkiftLiquidGlassBackdrop({
    required this.isDark,
    this.blurBackground = true,
    this.borderRadius = const BorderRadius.all(Radius.circular(28)),
    this.borderColor,
    this.accentTint,
    this.topBorderOnly = false,
    this.showBorder = true,
    this.variant = SkiftLiquidGlassVariant.control,
    super.key,
  });

  final bool isDark;
  final bool blurBackground;
  final BorderRadius borderRadius;
  final Color? borderColor;
  final Color? accentTint;
  final bool topBorderOnly;
  final bool showBorder;
  final SkiftLiquidGlassVariant variant;

  @override
  Widget build(BuildContext context) {
    final isControl = variant == SkiftLiquidGlassVariant.control;

    Color tintDark(Color base) {
      if (accentTint == null) return base;
      return Color.lerp(base, accentTint, isControl ? 0.26 : 0.18)!;
    }

    Color tintLight(Color base) {
      if (accentTint == null) return base;
      return Color.lerp(base, accentTint, 0.12)!;
    }

    final bodyColors = isControl
        ? (isDark
            ? [
                tintDark(const Color(0xFF1A1E28)).withAlpha(64),
                tintDark(const Color(0xFF12151E)).withAlpha(76),
                tintDark(const Color(0xFF0A0C12)).withAlpha(88),
              ]
            : [
                tintLight(Colors.white).withAlpha(182),
                tintLight(const Color(0xFFF6F7FC)).withAlpha(156),
                tintLight(Colors.white).withAlpha(196),
              ])
        : (isDark
            ? [
                tintDark(const Color(0xFF232733)).withAlpha(96),
                tintDark(const Color(0xFF1A1E29)).withAlpha(110),
                tintDark(const Color(0xFF10131C)).withAlpha(124),
              ]
            : [
                tintLight(Colors.white).withAlpha(188),
                tintLight(const Color(0xFFF6F7FC)).withAlpha(174),
                tintLight(Colors.white).withAlpha(198),
              ]);

    final topBorder = !showBorder
        ? null
        : (topBorderOnly
            ? Border(
                top: BorderSide(
                  color: borderColor ??
                      (isDark
                          ? Colors.white.withAlpha(72)
                          : Colors.white.withAlpha(215)),
                  width: 0.65,
                ),
              )
            : (!isControl
                ? Border.all(
                    color: borderColor ??
                        Colors.white.withAlpha(isDark ? 64 : 216),
                    width: 0.65,
                  )
                : null));

    return BackdropFilter(
      enabled: blurBackground,
      filter: kSkiftLiquidGlassBlur,
      child: Stack(
        fit: StackFit.expand,
        children: [
          // 1. Translucent liquid-glass body letting background glow shine through
          DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: topBorderOnly ? null : borderRadius,
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                stops: const [0.0, 0.45, 1.0],
                colors: bodyColors,
              ),
              border: topBorder,
            ),
          ),
          // 2. Tight top & bottom meniscus rim glint (zero milky interior haze)
          IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: topBorderOnly ? null : borderRadius,
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  stops: isControl
                      ? const [0.0, 0.10, 0.94, 1.0]
                      : const [0.0, 0.05, 0.96, 1.0],
                  colors: isControl
                      ? [
                          Colors.white.withAlpha(isDark ? 12 : 76),
                          Colors.transparent,
                          Colors.transparent,
                          Colors.white.withAlpha(isDark ? 4 : 24),
                        ]
                      : [
                          Colors.white.withAlpha(isDark ? 18 : 88),
                          Colors.transparent,
                          Colors.transparent,
                          Colors.white.withAlpha(isDark ? 4 : 24),
                        ],
                ),
              ),
            ),
          ),
          // 3. Whisper-subtle diagonal wet-glass refraction sweep
          IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: topBorderOnly ? null : borderRadius,
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  stops: const [0.0, 0.16, 0.86, 1.0],
                  colors: isControl
                      ? [
                          Colors.white.withAlpha(isDark ? 10 : 68),
                          Colors.white.withAlpha(isDark ? 3 : 18),
                          Colors.transparent,
                          Colors.white.withAlpha(isDark ? 4 : 22),
                        ]
                      : [
                          Colors.white.withAlpha(isDark ? 20 : 96),
                          Colors.white.withAlpha(isDark ? 5 : 28),
                          Colors.transparent,
                          Colors.white.withAlpha(isDark ? 4 : 26),
                        ],
                ),
              ),
            ),
          ),
          // 4. Directional liquid-glass specular bevel rim (iOS 26 signature)
          if (showBorder && isControl && !topBorderOnly)
            IgnorePointer(
              child: CustomPaint(
                painter: _LiquidGlassSpecularRimPainter(
                  borderRadius: borderRadius,
                  isDark: isDark,
                  tintColor: borderColor ?? accentTint,
                  strokeWidth: 0.65,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Reusable Liquid Glass surface implementing `docs/LIQUID_GLASS_BLUR_SKILL.md`
/// with cached `sigma 27` blur, crystal-clear refractive optics, directional
/// specular bevel rim, and `RepaintBoundary` isolation.
class SkiftLiquidGlassSurface extends StatelessWidget {
  const SkiftLiquidGlassSurface({
    required this.child,
    this.blurBackground = true,
    this.borderRadius = const BorderRadius.all(Radius.circular(20)),
    this.forceDark = false,
    this.borderColor,
    this.accentTint,
    this.padding,
    this.width,
    this.height,
    this.showShadow = true,
    this.compactShadow = false,
    this.topBorderOnly = false,
    this.showBorder = true,
    this.variant = SkiftLiquidGlassVariant.control,
    this.extraShadows,
    super.key,
  });

  final Widget child;
  /// Skip the second blur on a prefiltered cover, keeping the glass optics.
  final bool blurBackground;
  final BorderRadius borderRadius;
  final bool forceDark;
  final Color? borderColor;
  final Color? accentTint;
  final EdgeInsetsGeometry? padding;
  final double? width;
  final double? height;
  final bool showShadow;
  final bool compactShadow;
  final bool topBorderOnly;
  final bool showBorder;
  final SkiftLiquidGlassVariant variant;
  final List<BoxShadow>? extraShadows;

  @override
  Widget build(BuildContext context) {
    final isDark =
        forceDark || Theme.of(context).brightness == Brightness.dark;
    final content =
        padding != null ? Padding(padding: padding!, child: child) : child;

    final shadows = <BoxShadow>[
      if (showShadow)
        BoxShadow(
          color: Colors.black.withAlpha(
            isDark ? (compactShadow ? 60 : 76) : (compactShadow ? 16 : 24),
          ),
          blurRadius: compactShadow ? 18 : 36,
          spreadRadius: -2,
          offset: Offset(0, compactShadow ? 6 : 14),
        ),
      if (extraShadows != null) ...extraShadows!,
    ];

    final clipped = ClipRRect(
      borderRadius: topBorderOnly ? BorderRadius.zero : borderRadius,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned.fill(
            child: SkiftLiquidGlassBackdrop(
              isDark: isDark,
              blurBackground: blurBackground,
              borderRadius: borderRadius,
              borderColor: borderColor,
              accentTint: accentTint,
              topBorderOnly: topBorderOnly,
              showBorder: showBorder,
              variant: variant,
            ),
          ),
          content,
        ],
      ),
    );

    return RepaintBoundary(
      child: Container(
        width: width,
        height: height,
        decoration: BoxDecoration(
          borderRadius: topBorderOnly ? null : borderRadius,
          boxShadow: shadows.isEmpty ? null : shadows,
        ),
        child: clipped,
      ),
    );
  }
}
