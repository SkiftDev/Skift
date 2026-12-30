import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/auth/auth_models.dart';
import '../../../core/theme/skift_theme.dart';
import '../../deck/widgets/sound_lab_minimal_widgets.dart';

/// Complete theme-resolved color palette for the Skift authentication page,
/// sub-dialogs, and intro-style liquid motion hero.
///
/// Adapts seamlessly across all four app appearances:
/// - Standard Dark (charcoal-obsidian + pastel wordmark lilac/violet)
/// - Minimal Dark (pure monochrome obsidian + crisp studio white)
/// - Standard Light (pearl-alabaster + orchid-plum accents)
/// - Minimal Light (gallery white + jet-black monochrome accents)
///
/// The Skift wordmark uses its own light and dark theme assets.
class AuthSurfacePalette {
  const AuthSurfacePalette({
    required this.isDark,
    required this.isMinimal,
    required this.canvas,
    required this.panelSurface,
    required this.elevatedSurface,
    required this.inputFill,
    required this.footerBg,
    required this.border,
    required this.borderStrong,
    required this.inkPrimary,
    required this.inkSecondary,
    required this.inkTertiary,
    required this.accent,
    required this.accentSecondary,
    required this.accentGlow,
    required this.focusRing,
    required this.primaryCtaTop,
    required this.primaryCtaBottom,
    required this.primaryCtaHoverTop,
    required this.primaryCtaHoverBottom,
    required this.primaryCtaBorder,
    required this.primaryCtaFg,
    required this.primaryCtaShadow,
    required this.segmentedTrackBg,
    required this.segmentedTrackBorder,
    required this.segmentedActiveBg,
    required this.segmentedActiveBorder,
    required this.utilityBg,
    required this.utilityBorder,
    required this.utilityFg,
    required this.socialBg,
    required this.socialBorder,
    required this.socialFg,
    required this.heroSurface,
    required this.heroSurfaceBottom,
    required this.liquidTop,
    required this.liquidMid,
    required this.liquidBottom,
    required this.liquidWash,
    required this.liquidWashOuter,
    required this.sparkColors,
    required this.gridColor,
    required this.spotlightPrimary,
    required this.spotlightPrimaryMid,
    required this.spotlightSecondary,
    required this.errorAccent,
    required this.errorBg,
    required this.errorFg,
    required this.infoAccent,
    required this.infoBg,
    required this.infoFg,
  });

  final bool isDark;
  final bool isMinimal;

  final Color canvas;
  final Color panelSurface;
  final Color elevatedSurface;
  final Color inputFill;
  final Color footerBg;
  final Color border;
  final Color borderStrong;

  final Color inkPrimary;
  final Color inkSecondary;
  final Color inkTertiary;

  final Color accent;
  final Color accentSecondary;
  final Color accentGlow;
  final Color focusRing;

  final Color primaryCtaTop;
  final Color primaryCtaBottom;
  final Color primaryCtaHoverTop;
  final Color primaryCtaHoverBottom;
  final Color primaryCtaBorder;
  final Color primaryCtaFg;
  final Color primaryCtaShadow;

  final Color segmentedTrackBg;
  final Color segmentedTrackBorder;
  final Color segmentedActiveBg;
  final Color segmentedActiveBorder;

  final Color utilityBg;
  final Color utilityBorder;
  final Color utilityFg;

  final Color socialBg;
  final Color socialBorder;
  final Color socialFg;

  final Color heroSurface;
  final Color heroSurfaceBottom;

  // Intro-style organic liquid ribbon & floating spark palette
  final Color liquidTop;
  final Color liquidMid;
  final Color liquidBottom;
  final Color liquidWash;
  final Color liquidWashOuter;
  final List<Color> sparkColors;

  final Color gridColor;
  final Color spotlightPrimary;
  final Color spotlightPrimaryMid;
  final Color spotlightSecondary;

  final Color errorAccent;
  final Color errorBg;
  final Color errorFg;
  final Color infoAccent;
  final Color infoBg;
  final Color infoFg;

  /// Resolves the palette from the active [BuildContext] theme tokens and an
  /// optional [minimalOverride] (e.g. from `appSettingsProvider`).
  factory AuthSurfacePalette.resolve(
    BuildContext context, {
    bool minimalOverride = false,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final tokens = context.tokens;
    final isMinimal = tokens.isMinimal || minimalOverride;
    return AuthSurfacePalette.fromFlags(
      isDark: isDark,
      isMinimal: isMinimal,
      tokens: tokens,
    );
  }

  factory AuthSurfacePalette.fromFlags({
    required bool isDark,
    required bool isMinimal,
    SkiftThemeTokens? tokens,
  }) {
    if (isMinimal) {
      if (isDark) {
        final t = tokens ?? SkiftThemeTokens.darkMinimal;
        return AuthSurfacePalette(
          isDark: true,
          isMinimal: true,
          canvas: t.canvas,
          panelSurface: t.sheet,
          elevatedSurface: t.surface,
          inputFill: const Color(0xFF0C0C0F),
          footerBg: const Color(0xFF0B0B0E),
          border: t.border,
          borderStrong: const Color(0xFF3E3E48),
          inkPrimary: t.ink,
          inkSecondary: t.inkMuted,
          inkTertiary: const Color(0xFF6B6B76),
          accent: const Color(0xFFFFFFFF),
          accentSecondary: const Color(0xFFB4B4C0),
          accentGlow: const Color(0xFFD8D8E2),
          focusRing: const Color(0xFFFFFFFF),
          primaryCtaTop: const Color(0xFFFFFFFF),
          primaryCtaBottom: const Color(0xFFE7E7EE),
          primaryCtaHoverTop: const Color(0xFFFFFFFF),
          primaryCtaHoverBottom: const Color(0xFFF3F3F7),
          primaryCtaBorder: const Color(0xFFEAEAF0),
          primaryCtaFg: const Color(0xFF09090B),
          primaryCtaShadow: const Color(0xFFFFFFFF),
          segmentedTrackBg: const Color(0xFF0B0B0E),
          segmentedTrackBorder: const Color(0xFF23232A),
          segmentedActiveBg: const Color(0xFF1F1F25),
          segmentedActiveBorder: const Color(0xFF3B3B46),
          utilityBg: const Color(0xFF16161B),
          utilityBorder: const Color(0xFF2B2B33),
          utilityFg: const Color(0xFFE4E4EC),
          socialBg: const Color(0xFF141419),
          socialBorder: const Color(0xFF2B2B33),
          socialFg: const Color(0xFFF4F4F8),
          heroSurface: const Color(0xFF0E0E12),
          heroSurfaceBottom: const Color(0xFF08080A),
          liquidTop: const Color(0xFFE2E2EA),
          liquidMid: const Color(0xFF8C8C98),
          liquidBottom: const Color(0xFF2E2E36),
          liquidWash: const Color(0x22FFFFFF),
          liquidWashOuter: const Color(0x28282830),
          sparkColors: const [
            Color(0xFFFFFFFF),
            Color(0xFFD4D4DE),
            Color(0xFFAEAEC0),
            Color(0xFFEAEAF2),
            Color(0xFF9C9CA8),
          ],
          gridColor: const Color(0xFFFFFFFF),
          spotlightPrimary: const Color(0x24FFFFFF),
          spotlightPrimaryMid: const Color(0x0EB0B0BC),
          spotlightSecondary: const Color(0x14D4D4DC),
          errorAccent: const Color(0xFFE06C75),
          errorBg: const Color(0xFF1E1315),
          errorFg: const Color(0xFFF7C9CE),
          infoAccent: const Color(0xFFD6D6DE),
          infoBg: const Color(0xFF16161B),
          infoFg: const Color(0xFFF2F2F6),
        );
      } else {
        final t = tokens ?? SkiftThemeTokens.lightMinimal;
        final canvas =
            t.isMinxM3e ? SoundLabMinimalPalette.lightCanvas : t.canvas;
        final panel = t.isMinxM3e
            ? SoundLabMinimalPalette.lightCard
            : const Color(0xFFF8F6F3);
        final inputFill = t.isMinxM3e
            ? SoundLabMinimalPalette.lightCanvas
            : const Color(0xFFF1EEE8);
        return AuthSurfacePalette(
          isDark: false,
          isMinimal: true,
          canvas: canvas,
          panelSurface: panel,
          elevatedSurface: SoundLabMinimalPalette.lightWell,
          inputFill: inputFill,
          footerBg: SoundLabMinimalPalette.lightWell,
          border: SoundLabMinimalPalette.lightHairline,
          borderStrong: const Color(0xFFB8B2A6),
          inkPrimary: SoundLabMinimalPalette.lightInk,
          inkSecondary: SoundLabMinimalPalette.lightMuted,
          inkTertiary: const Color(0xFF837E75),
          accent: t.accent,
          accentSecondary: SoundLabMinimalPalette.lightMuted,
          accentGlow: const Color(0xFFA8A296),
          focusRing: const Color(0xFF34312C),
          primaryCtaTop: const Color(0xFF34312C),
          primaryCtaBottom: const Color(0xFF262421),
          primaryCtaHoverTop: const Color(0xFF423E38),
          primaryCtaHoverBottom: const Color(0xFF2E2B27),
          primaryCtaBorder: const Color(0xFF262421),
          primaryCtaFg: const Color(0xFFF8F6F3),
          primaryCtaShadow: const Color(0xFF262421),
          segmentedTrackBg: SoundLabMinimalPalette.lightWell,
          segmentedTrackBorder: SoundLabMinimalPalette.lightHairline,
          segmentedActiveBg: SoundLabMinimalPalette.lightActivePill,
          segmentedActiveBorder: const Color(0xFFC4BFB4),
          utilityBg: SoundLabMinimalPalette.lightCard,
          utilityBorder: SoundLabMinimalPalette.lightHairline,
          utilityFg: SoundLabMinimalPalette.lightInk,
          socialBg: SoundLabMinimalPalette.lightActivePill,
          socialBorder: SoundLabMinimalPalette.lightHairline,
          socialFg: SoundLabMinimalPalette.lightInk,
          heroSurface: const Color(0xFFE6E2DB),
          heroSurfaceBottom: canvas,
          liquidTop: const Color(0xFFDCD7CE),
          liquidMid: const Color(0xFFC8C2B6),
          liquidBottom: const Color(0xFFAFA89A),
          liquidWash: const Color(0x1E262421),
          liquidWashOuter: const Color(0x146E685E),
          sparkColors: const [
            Color(0xFF34312C),
            Color(0xFF6B655B),
            Color(0xFF8F887D),
            Color(0xFF4A453E),
            Color(0xFF7A7368),
          ],
          gridColor: const Color(0xFF262421),
          spotlightPrimary: const Color(0x1C34312C),
          spotlightPrimaryMid: const Color(0x0C7A7368),
          spotlightSecondary: const Color(0x125A544B),
          errorAccent: const Color(0xFFB84A62),
          errorBg: const Color(0xFFF3E7E8),
          errorFg: const Color(0xFF7A283A),
          infoAccent: SoundLabMinimalPalette.lightStudioGreen,
          infoBg: const Color(0xFFE6EFE8),
          infoFg: const Color(0xFF2B543D),
        );
      }
    }

    if (isDark) {
      return const AuthSurfacePalette(
        isDark: true,
        isMinimal: false,
        canvas: Color(0xFF0A0A0D),
        panelSurface: Color(0xFF131318),
        elevatedSurface: Color(0xFF1B1B22),
        inputFill: Color(0xFF0F0F14),
        footerBg: Color(0xFF0F0F14),
        border: Color(0xFF272730),
        borderStrong: Color(0xFF3A3A46),
        inkPrimary: Color(0xFFF5F5F8),
        inkSecondary: Color(0xFF9C9CA8),
        inkTertiary: Color(0xFF6B6B76),
        accent: Color(0xFFFFFFFF),
        accentSecondary: Color(0xFFB8B8C4),
        accentGlow: Color(0xFFD6D6E0),
        focusRing: Color(0xFFE4E4EE),
        primaryCtaTop: Color(0xFFFFFFFF),
        primaryCtaBottom: Color(0xFFF0F0F2),
        primaryCtaHoverTop: Color(0xFFFFFFFF),
        primaryCtaHoverBottom: Color(0xFFF7F7F9),
        primaryCtaBorder: Color(0xDCFFFFFF),
        primaryCtaFg: Color(0xFF111114),
        primaryCtaShadow: Color(0xFFFFFFFF),
        segmentedTrackBg: Color(0xFF0D0D11),
        segmentedTrackBorder: Color(0xFF23232B),
        segmentedActiveBg: Color(0xFF1F1F26),
        segmentedActiveBorder: Color(0xFF383844),
        utilityBg: Color(0xFF18181F),
        utilityBorder: Color(0xFF2B2B34),
        utilityFg: Color(0xFFE0E0E8),
        socialBg: Color(0xFF17171E),
        socialBorder: Color(0xFF2B2B35),
        socialFg: Color(0xFFF2F2F7),
        heroSurface: Color(0xFF121010),
        heroSurfaceBottom: Color(0xFF0A0A0D),
        liquidTop: Color(0xFFFFD8BD),
        liquidMid: SkiftPalette.sunsetPeach,
        liquidBottom: SkiftPalette.sunsetPeachDark,
        liquidWash: Color(0x2EFF9A5C),
        liquidWashOuter: Color(0x462B150A),
        sparkColors: [
          SkiftPalette.sunsetPeachSecondary,
          SkiftPalette.sunsetPeach,
          SkiftPalette.sunnyYellow,
          SkiftPalette.tangerine,
          Color(0xFFFFE4D1),
        ],
        gridColor: Color(0xFFFFFFFF),
        spotlightPrimary: Color(0x44C85A1E),
        spotlightPrimaryMid: Color(0x205A240B),
        spotlightSecondary: Color(0x26FF7A3D),
        errorAccent: Color(0xFFEF7E9C),
        errorBg: Color(0xFF26141F),
        errorFg: Color(0xFFFFD4E0),
        infoAccent: Color(0xFF7BE3C9),
        infoBg: Color(0xFF132523),
        infoFg: Color(0xFFC8F7EA),
      );
    }

    return const AuthSurfacePalette(
      isDark: false,
      isMinimal: false,
      canvas: SoundLabMinimalPalette.lightCanvas,
      panelSurface: SoundLabMinimalPalette.lightCard,
      elevatedSurface: SoundLabMinimalPalette.lightWell,
      inputFill: SoundLabMinimalPalette.lightCanvas,
      footerBg: SoundLabMinimalPalette.lightWell,
      border: SoundLabMinimalPalette.lightHairline,
      borderStrong: Color(0xFFB8B2A6),
      inkPrimary: SoundLabMinimalPalette.lightInk,
      inkSecondary: SoundLabMinimalPalette.lightMuted,
      inkTertiary: Color(0xFF837E75),
      accent: Color(0xFF34312C),
      accentSecondary: SoundLabMinimalPalette.lightMuted,
      accentGlow: Color(0xFFA8A296),
      focusRing: Color(0xFF34312C),
      primaryCtaTop: Color(0xFF34312C),
      primaryCtaBottom: Color(0xFF262421),
      primaryCtaHoverTop: Color(0xFF423E38),
      primaryCtaHoverBottom: Color(0xFF2E2B27),
      primaryCtaBorder: Color(0xFF262421),
      primaryCtaFg: Color(0xFFF8F6F3),
      primaryCtaShadow: Color(0xFF262421),
      segmentedTrackBg: SoundLabMinimalPalette.lightWell,
      segmentedTrackBorder: SoundLabMinimalPalette.lightHairline,
      segmentedActiveBg: SoundLabMinimalPalette.lightActivePill,
      segmentedActiveBorder: Color(0xFFC4BFB4),
      utilityBg: SoundLabMinimalPalette.lightCard,
      utilityBorder: SoundLabMinimalPalette.lightHairline,
      utilityFg: SoundLabMinimalPalette.lightInk,
      socialBg: SoundLabMinimalPalette.lightActivePill,
      socialBorder: SoundLabMinimalPalette.lightHairline,
      socialFg: SoundLabMinimalPalette.lightInk,
      heroSurface: Color(0xFFEBE6DE),
      heroSurfaceBottom: SoundLabMinimalPalette.lightCanvas,
      liquidTop: Color(0xFFE8CBB4),
      liquidMid: Color(0xFFDAA47D),
      liquidBottom: Color(0xFFC27B4E),
      liquidWash: Color(0x28D98652),
      liquidWashOuter: Color(0x18C49674),
      sparkColors: [
        Color(0xFFB86234),
        Color(0xFFD07B4A),
        Color(0xFFC28252),
        Color(0xFF9F5228),
        Color(0xFFD89D72),
      ],
      gridColor: Color(0xFF3E3A34),
      spotlightPrimary: Color(0x24D98652),
      spotlightPrimaryMid: Color(0x12E0B596),
      spotlightSecondary: Color(0x1AC97848),
      errorAccent: Color(0xFFB84A62),
      errorBg: Color(0xFFF3E7E8),
      errorFg: Color(0xFF7A283A),
      infoAccent: SoundLabMinimalPalette.lightStudioGreen,
      infoBg: Color(0xFFE6EFE8),
      infoFg: Color(0xFF2B543D),
    );
  }
}

/// Atmospheric grainy gradient blur backdrop for the full Skift authentication
/// section: soft drifting top mesh blur clouds overlaid with fine deterministic
/// film grain that dissolves smoothly into the canvas — adapting automatically
/// to Minimal (pure monochrome) and Standard themes.
class AuthRibbonBackdrop extends StatelessWidget {
  const AuthRibbonBackdrop({
    super.key,
    required this.phase,
    required this.isDark,
    this.isMinimal = false,
    this.palette,
  });

  final double phase;
  final bool isDark;
  final bool isMinimal;
  final AuthSurfacePalette? palette;

  @override
  Widget build(BuildContext context) {
    final resolved = palette ??
        AuthSurfacePalette.fromFlags(
          isDark: isDark,
          isMinimal: isMinimal || context.tokens.isMinimal,
          tokens: context.tokens,
        );
    return RepaintBoundary(
      child: CustomPaint(
        painter: _AuthStudioBackdropPainter(
          phase: phase,
          palette: resolved,
        ),
        size: Size.infinite,
      ),
    );
  }
}

class _AuthStudioBackdropPainter extends CustomPainter {
  const _AuthStudioBackdropPainter({
    required this.phase,
    required this.palette,
  });

  final double phase;
  final AuthSurfacePalette palette;

  /// Pre-computed deterministic normalized `(x, y)` film-grain coordinates
  /// concentrated in the upper blurred gradient zone (`y` in `0.0..0.58`) with
  /// natural quadratic density falloff toward the lower canvas.
  static final List<(double, double)> _lightGrainSeeds = _buildGrainSeeds(
    count: 1050,
    seed: 1337,
  );
  static final List<(double, double)> _darkGrainSeeds = _buildGrainSeeds(
    count: 850,
    seed: 7919,
  );

  static List<(double, double)> _buildGrainSeeds({
    required int count,
    required int seed,
  }) {
    final rng = math.Random(seed);
    return List<(double, double)>.generate(
      count,
      (_) {
        final u = rng.nextDouble();
        // Bias Y heavily toward top glow so grain dissolves organically downward.
        final rawV = rng.nextDouble();
        final v = math.pow(rawV, 1.72).toDouble() * 0.56;
        return (u, v);
      },
      growable: false,
    );
  }

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    if (w <= 0 || h <= 0) return;

    final driftX = math.sin(phase) * 22.0;
    final driftY = math.cos(phase * 0.7) * 11.0;
    final transparentCanvas = palette.canvas.withAlpha(0);

    // 1. Wide top ambient gradient wash
    final topWashRect = Rect.fromLTWH(0, 0, w, h * 0.54);
    final topWashPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          palette.spotlightPrimary.withAlpha(
            palette.isMinimal
                ? (palette.isDark ? 44 : 34)
                : (palette.isDark ? 64 : 52),
          ),
          palette.spotlightPrimaryMid.withAlpha(
            palette.isMinimal
                ? (palette.isDark ? 18 : 14)
                : (palette.isDark ? 28 : 22),
          ),
          transparentCanvas,
        ],
        stops: const [0.0, 0.45, 1.0],
      ).createShader(topWashRect);
    canvas.drawRect(topWashRect, topWashPaint);

    // 2. Soft drifting blurred mesh clouds across the upper studio horizon
    final blurPrimary = Paint()
      ..color = palette.spotlightPrimary.withAlpha(
        palette.isMinimal
            ? (palette.isDark ? 56 : 42)
            : (palette.isDark ? 88 : 74),
      )
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 54);
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(w * 0.46 + driftX, h * 0.05 + driftY),
        width: math.max(w * 1.15, 320.0),
        height: math.max(h * 0.28, 170.0),
      ),
      blurPrimary,
    );

    final blurRight = Paint()
      ..color = palette.spotlightSecondary.withAlpha(
        palette.isMinimal
            ? (palette.isDark ? 40 : 30)
            : (palette.isDark ? 72 : 62),
      )
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 58);
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(w * 0.84 - driftX * 0.7, h * 0.13 - driftY * 0.5),
        width: math.max(w * 0.78, 220.0),
        height: math.max(h * 0.24, 150.0),
      ),
      blurRight,
    );

    final blurLeft = Paint()
      ..color = palette.accentSecondary.withAlpha(
        palette.isMinimal
            ? (palette.isDark ? 26 : 22)
            : (palette.isDark ? 48 : 38),
      )
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 50);
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(w * 0.16 + driftX * 0.5, h * 0.14 + driftY * 0.5),
        width: math.max(w * 0.68, 200.0),
        height: math.max(h * 0.22, 130.0),
      ),
      blurLeft,
    );

    // 3. Fine analog film-grain overlay batched into two GPU point draws
    final lightOffsets = List<Offset>.generate(
      _lightGrainSeeds.length,
      (i) => Offset(_lightGrainSeeds[i].$1 * w, _lightGrainSeeds[i].$2 * h),
      growable: false,
    );
    final darkOffsets = List<Offset>.generate(
      _darkGrainSeeds.length,
      (i) => Offset(_darkGrainSeeds[i].$1 * w, _darkGrainSeeds[i].$2 * h),
      growable: false,
    );

    final lightGrainPaint = Paint()
      ..color = palette.isDark
          ? Colors.white.withAlpha(22)
          : SoundLabMinimalPalette.lightActivePill.withAlpha(26)
      ..strokeWidth = 1.25
      ..strokeCap = StrokeCap.square;
    canvas.drawPoints(ui.PointMode.points, lightOffsets, lightGrainPaint);

    final darkGrainPaint = Paint()
      ..color = palette.isDark
          ? Colors.black.withAlpha(34)
          : SoundLabMinimalPalette.lightInk.withAlpha(14)
      ..strokeWidth = 1.25
      ..strokeCap = StrokeCap.square;
    canvas.drawPoints(ui.PointMode.points, darkOffsets, darkGrainPaint);

    // 4. Smooth atmospheric dissolve into the pure lower canvas
    final vignette = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          transparentCanvas,
          palette.canvas.withAlpha(140),
          palette.canvas,
        ],
        stops: const [0.0, 0.48, 0.72],
      ).createShader(Offset.zero & size);
    canvas.drawRect(Offset.zero & size, vignette);
  }

  @override
  bool shouldRepaint(covariant _AuthStudioBackdropPainter oldDelegate) {
    return oldDelegate.phase != phase ||
        oldDelegate.palette.isDark != palette.isDark ||
        oldDelegate.palette.isMinimal != palette.isMinimal ||
        oldDelegate.palette.canvas != palette.canvas;
  }
}

/// Crisp filter-free inline SVG brand marks for Google, Facebook, and Spotify.
class SocialProviderGlyph extends StatelessWidget {
  const SocialProviderGlyph({
    super.key,
    required this.provider,
    this.size = 22,
  });

  final AuthProviderType provider;
  final double size;

  static const String _googleSvg = '''
<svg viewBox="0 0 24 24" xmlns="http://www.w3.org/2000/svg">
  <path fill="#4285F4" d="M23.49 12.27c0-.79-.07-1.55-.2-2.27H12v4.3h6.45c-.28 1.49-1.12 2.75-2.38 3.6v2.99h3.85c2.25-2.07 3.57-5.12 3.57-8.62z"/>
  <path fill="#34A853" d="M12 24c3.24 0 5.96-1.07 7.95-2.91l-3.85-2.99c-1.07.72-2.44 1.14-4.1 1.14-3.15 0-5.82-2.13-6.77-4.99H1.25v3.08C3.23 21.26 7.3 24 12 24z"/>
  <path fill="#FBBC05" d="M5.23 14.25A7.2 7.2 0 0 1 4.85 12c0-.78.14-1.54.38-2.25V6.67H1.25A11.98 11.98 0 0 0 0 12c0 1.94.46 3.77 1.25 5.33l3.98-3.08z"/>
  <path fill="#EA4335" d="M12 4.76c1.76 0 3.34.61 4.58 1.8l3.44-3.44C17.95 1.19 15.23 0 12 0 7.3 0 3.23 2.74 1.25 6.67l3.98 3.08C6.18 6.89 8.85 4.76 12 4.76z"/>
</svg>
''';

  static const String _facebookPath =
      'M15.68 13.18l.46-2.98h-2.86V8.27c0-.82.4-1.61 1.68-1.61h1.3V4.12s-1.18-.2-2.31-.2c-2.36 0-3.9 1.43-3.9 4.02v2.26H7.43v2.98h2.62V20.4h3.23v-7.22h2.4z';

  static const String _facebookSvg = '''
<svg viewBox="0 0 24 24" xmlns="http://www.w3.org/2000/svg">
  <rect width="24" height="24" rx="5.5" fill="#1877F2"/>
  <path fill="#FFFFFF" d="$_facebookPath"/>
</svg>
''';

  static const String _spotifyWaves = '''
  <path fill="none" stroke-width="2.15" stroke-linecap="round" d="M6.3 9.4c3.65-1.08 8.2-.88 11.5.96"/>
  <path fill="none" stroke-width="1.85" stroke-linecap="round" d="M7.25 12.85c2.95-.86 6.55-.66 9.4.82"/>
  <path fill="none" stroke-width="1.55" stroke-linecap="round" d="M8.15 16.05c2.35-.66 5.15-.5 7.45.66"/>
''';

  static const String _spotifySvg = '''
<svg viewBox="0 0 24 24" xmlns="http://www.w3.org/2000/svg">
  <rect width="24" height="24" rx="5.5" fill="#1DB954"/>
  <g stroke="#0B0A0F">$_spotifyWaves</g>
</svg>
''';

  @override
  Widget build(BuildContext context) {
    final svg = switch (provider) {
      AuthProviderType.google => _googleSvg,
      AuthProviderType.facebook => _facebookSvg,
      AuthProviderType.spotify => _spotifySvg,
      AuthProviderType.email => _googleSvg,
    };
    return SvgPicture.string(
      svg,
      width: size,
      height: size,
    );
  }
}

/// Standalone provider mark next to the listener's name.
class SocialProfileIcon extends StatelessWidget {
  const SocialProfileIcon({super.key, required this.provider});

  final AuthProviderType provider;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      image: true,
      label: 'Signed in with ${provider.displayName}',
      child: switch (provider) {
        AuthProviderType.facebook => SvgPicture.string(
            '<svg viewBox="6 3 11 18" xmlns="http://www.w3.org/2000/svg">'
            '<path fill="#3088FF" d="${SocialProviderGlyph._facebookPath}"/></svg>',
            width: 12,
            height: 17,
          ),
        AuthProviderType.spotify => SvgPicture.string(
            '<svg viewBox="5 5 14 14" xmlns="http://www.w3.org/2000/svg" stroke="#1DB954">'
            '${SocialProviderGlyph._spotifyWaves}</svg>',
            width: 18,
            height: 18,
          ),
        _ => SocialProviderGlyph(provider: provider, size: 16),
      },
    );
  }
}
