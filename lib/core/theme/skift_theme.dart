import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

import '../models/app_ui_style.dart';

/// User-selectable typography families applied live across the Skift UI.
enum AppFontFamily {
  urbanist(
    id: 'urbanist',
    label: 'Urbanist',
    shortLabel: 'Urbanist',
    caption: 'Default · Geometric',
    sampleLine: 'Smooth modern flow',
  ),
  bricolageGrotesque(
    id: 'bricolage_grotesque',
    label: 'Bricolage Grotesque',
    shortLabel: 'Bricolage',
    caption: 'Editorial · Display',
    sampleLine: 'Expressive character',
  ),
  plusJakartaSans(
    id: 'plus_jakarta_sans',
    label: 'Plus Jakarta Sans',
    shortLabel: 'Jakarta',
    caption: 'Geometric · Sans',
    sampleLine: 'Crisp studio clarity',
  );

  const AppFontFamily({
    required this.id,
    required this.label,
    required this.shortLabel,
    required this.caption,
    required this.sampleLine,
  });

  final String id;
  final String label;
  final String shortLabel;
  final String caption;
  final String sampleLine;

  static AppFontFamily fromId(String? raw) {
    for (final family in AppFontFamily.values) {
      if (family.id == raw) return family;
    }
    return AppFontFamily.urbanist;
  }

  TextStyle textStyle({
    Color? color,
    double? fontSize,
    FontWeight? fontWeight,
    double? height,
    double? letterSpacing,
  }) {
    return TextStyle(
      fontFamily: switch (this) {
        AppFontFamily.plusJakartaSans => 'PlusJakartaSans',
        AppFontFamily.bricolageGrotesque => 'BricolageGrotesque',
        AppFontFamily.urbanist => 'Urbanist',
      },
      color: color,
      fontSize: fontSize,
      fontWeight: fontWeight,
      height: height,
      letterSpacing: letterSpacing,
    );
  }
}

/// User-selectable UI icon families applied live across navigation, player,
/// library, and settings surfaces.
enum AppIconFamily {
  aether(
    id: 'aether',
    label: 'Aether',
    shortLabel: 'Aether',
    caption: 'Default · iOS 28',
  ),
  groove(
    id: 'groove',
    label: 'Groove',
    shortLabel: 'Groove',
    caption: 'Soft Geo',
  ),
  classic(
    id: 'classic',
    label: 'Classic',
    shortLabel: 'Classic',
    caption: 'Fine Line',
  ),
  studio(
    id: 'studio',
    label: 'Studio',
    shortLabel: 'Studio',
    caption: 'Crisp Mono',
  ),
  lumino(
    id: 'lumino',
    label: 'Lumino',
    shortLabel: 'Lumino',
    caption: 'Plump Gloss',
  ),
  chroma(
    id: 'chroma',
    label: 'Chroma',
    shortLabel: 'Chroma',
    caption: 'Iso 3D Pop',
  ),
  prism(
    id: 'prism',
    label: 'Prism',
    shortLabel: 'Prism',
    caption: 'Spectral Neon',
  ),
  frosted(
    id: 'frosted',
    label: 'Frosted',
    shortLabel: 'Frosted',
    caption: 'B&W Glass',
  );

  const AppIconFamily({
    required this.id,
    required this.label,
    required this.shortLabel,
    required this.caption,
  });

  final String id;
  final String label;
  final String shortLabel;
  final String caption;

  static AppIconFamily fromId(String? raw) {
    for (final family in AppIconFamily.values) {
      if (family.id == raw) return family;
    }
    return AppIconFamily.aether;
  }
}

/// User-selectable color schemes applied live across surfaces, switches, icons,
/// navigation chrome, and header brand banners.
enum AppColorScheme {
  sunsetPeach(
    id: 'sunset_peach',
    label: 'Sunset Peach',
    shortLabel: 'Default',
    caption: 'Default · Warm Peach',
    swatchDark: SkiftPalette.sunsetPeach,
    swatchLight: SkiftPalette.sunsetPeachDark,
  ),
  orchidLilac(
    id: 'orchid_lilac',
    label: 'Orchid Lilac',
    shortLabel: 'Purple',
    caption: 'Classic · Soft Lilac',
    swatchDark: SkiftPalette.wordmarkLilac,
    swatchLight: SkiftPalette.orchidMagentaDark,
  ),
  emeraldGreen(
    id: 'emerald_green',
    label: 'Emerald Green',
    shortLabel: 'Emerald',
    caption: 'Vivid · Spotify Green',
    swatchDark: SkiftPalette.emeraldGreen,
    swatchLight: SkiftPalette.emeraldGreenDark,
  );

  const AppColorScheme({
    required this.id,
    required this.label,
    required this.shortLabel,
    required this.caption,
    required this.swatchDark,
    required this.swatchLight,
  });

  final String id;
  final String label;
  final String shortLabel;
  final String caption;
  final Color swatchDark;
  final Color swatchLight;

  static AppColorScheme fromId(String? raw) {
    for (final scheme in AppColorScheme.values) {
      if (scheme.id == raw) return scheme;
    }
    return AppColorScheme.sunsetPeach;
  }
}

/// User-selectable accent highlights for individual Minimal Theme features
/// (e.g. toggle switches and mini-player / player audio output indicators).
///
/// Warm switches and neutral audio indicators are the Classic defaults.
enum MinimalFeatureColor {
  emeraldGreen(
    id: 'emerald_green',
    label: 'Emerald',
    darkColor: SkiftPalette.emeraldGreen,
    lightColor: SkiftPalette.emeraldGreenDark,
  ),
  emberOrange(
    id: 'ember_orange',
    label: 'Ember',
    darkColor: Color(0xFFFF6B2B),
    lightColor: Color(0xFFE04A10),
  ),
  sunsetPeach(
    id: 'sunset_peach',
    label: 'Peach',
    darkColor: SkiftPalette.sunsetPeach,
    lightColor: SkiftPalette.sunsetPeachDark,
  ),
  skyBlue(
    id: 'sky_blue',
    label: 'Sky',
    darkColor: Color(0xFF38BDF8),
    lightColor: Color(0xFF0284C7),
  ),
  orchidLilac(
    id: 'orchid_lilac',
    label: 'Lilac',
    darkColor: Color(0xFFC084FC),
    lightColor: Color(0xFF8B3DFF),
  ),
  monochrome(
    id: 'monochrome',
    label: 'Mono',
    darkColor: Color(0xFFFFFFFF),
    lightColor: Color(0xFF111114),
  );

  static const defaultToggle = MinimalFeatureColor.sunsetPeach;
  static const defaultAudioOutput = MinimalFeatureColor.monochrome;

  const MinimalFeatureColor({
    required this.id,
    required this.label,
    required this.darkColor,
    required this.lightColor,
  });

  final String id;
  final String label;
  final Color darkColor;
  final Color lightColor;

  Color resolve(Brightness brightness) =>
      brightness == Brightness.dark ? darkColor : lightColor;

  static MinimalFeatureColor fromId(String? raw) {
    for (final option in MinimalFeatureColor.values) {
      if (option.id == raw) return option;
    }
    return MinimalFeatureColor.emeraldGreen;
  }
}

/// Award-winning fusion visual system for Skift Mobile:
/// - Visual Language & Iconography: "Tell Your Financial Story" (TYFS) — calm
///   charcoal-obsidian canvas, curved dark sheets, crisp thin-stroke circular
///   icon buttons, frosted-glass floating dock, diagonal hatched textures, and
///   soft pastel lavender-pink accents.
/// - Spatial Architecture: Redesigned YouTube Music mobile layout (Speed Dial
///   3x3 grid, Quick Picks, mood pills, featured shelves, persistent glass
///   mini-player, full-stage Now Playing).
class SkiftPalette {
  const SkiftPalette._();

  /// Signature cream from the Skift wordmark and orca.
  static const Color brandCream = Color(0xFFFFE9C8);

  // Soft pastel lavender-pink palette
  static const Color wordmarkLilac = Color(0xFFDDB7F9);
  static const Color neonMagenta = wordmarkLilac;
  static const Color orchidGlow = Color(0xFFEBD7F7);
  static const Color softLavender = Color(0xFFE3C7F8);
  static const Color pearlLilac = Color(0xFFF4E9F7);
  static const Color dustyOrchid = Color(0xFFB48FD1);
  static const Color deepPlum = Color(0xFF261E2E);
  static const Color deepPlumInk = Color(0xFF1A1520);
  static const Color orchidMagentaDark = Color(0xFF824F9E);

  // Warm Sunset Peach default palette (#FF9A5C)
  static const Color sunsetPeach = Color(0xFFFF9A5C);
  static const Color sunsetPeachSecondary = Color(0xFFFF7A3D);
  static const Color sunsetPeachDark = Color(0xFFD96528);
  static const Color sunsetPeachDeep = Color(0xFF211108);

  // Vivid Emerald Green palette matching Floating Pill Emerald (#25E066)
  static const Color emeraldGreen = Color(0xFF25E066);
  static const Color emeraldGreenSecondary = Color(0xFF1DB954);
  static const Color emeraldGreenDark = Color(0xFF4F8A68);
  static const Color emeraldGreenDeep = Color(0xFF071A0E);

  // Softened editorial secondary accents (calm pastel contrast, zero green)
  static const Color electricViolet = Color(0xFFB398E8);
  static const Color sunnyYellow = Color(0xFFF0D48A);
  static const Color tangerine = Color(0xFFEB9B7A);
  static const Color coralRed = Color(0xFFE57A96);

  // Backwards-compatible semantic aliases (remapped to soft wordmark lilac)
  static const Color acidLime = wordmarkLilac;
  static const Color voltLime = wordmarkLilac;
  static const Color voltLimeDeep = deepPlum;
  static const Color iceCyan = Color(0xFF8ECAE6);
  static const Color signalAmber = sunnyYellow;
  static const Color coralAlert = coralRed;
  static const Color studioTeal = dustyOrchid;

  // Dark surface ladder (Calm Charcoal Obsidian with subtle lilac whisper)
  static const Color darkCanvas = Color(0xFF0B0A0E);
  static const Color graphite = Color(0xFF161618);
  static const Color darkSheet = Color(0xFF131217);
  static const Color darkSurface = Color(0xFF18171D);
  static const Color darkSurfaceHigh = Color(0xFF211F27);
  static const Color darkBorder = Color(0xFF2A2732);
  static const Color darkInk = Color(0xFFF4EFF7);
  static const Color darkInkMuted = Color(0xFF9C94A6);

  // Light surface ladder (Soft Warm Stone-Paper — gentle glare-free daytime)
  static const Color lightCanvas = Color(0xFFF2F0EC);
  static const Color lightSheet = Color(0xFFECEAE5);
  static const Color lightSurface = Color(0xFFF8F6F3);
  static const Color lightSurfaceHigh = Color(0xFFEAE7E2);
  static const Color lightBorder = Color(0xFFDAD6CE);
  static const Color lightInk = Color(0xFF24221F);
  static const Color lightInkMuted = Color(0xFF66625B);
}

class SkiftThemeTokens extends ThemeExtension<SkiftThemeTokens> {
  const SkiftThemeTokens({
    required this.canvas,
    required this.sheet,
    required this.surface,
    required this.surfaceHigh,
    required this.border,
    required this.ink,
    required this.inkMuted,
    required this.accent,
    required this.onAccent,
    required this.secondaryAccent,
    required this.amber,
    required this.danger,
    required this.violet,
    required this.sunnyYellow,
    required this.tangerine,
    required this.coral,
    required this.pureControl,
    required this.onPureControl,
    this.isMinimal = false,
    this.isMinxM3e = false,
    this.isAppleX = false,
    this.isMaterial3Expressive = false,
    this.useExpressiveIcons = false,
    this.minxM3eColorScheme = MinxM3eColorScheme.iris,
    this.colorScheme = AppColorScheme.sunsetPeach,
    this.minimalToggleColor = MinimalFeatureColor.defaultToggle,
    this.minimalAudioOutputColor = MinimalFeatureColor.defaultAudioOutput,
    this.fontFamily = AppFontFamily.urbanist,
    this.iconFamily = AppIconFamily.aether,
  });

  final Color canvas;
  final Color sheet;
  final Color surface;
  final Color surfaceHigh;
  final Color border;
  final Color ink;
  final Color inkMuted;
  final Color accent;
  final Color onAccent;
  final Color secondaryAccent;
  final Color amber;
  final Color danger;
  final Color violet;
  final Color sunnyYellow;
  final Color tangerine;
  final Color coral;
  final Color pureControl;
  final Color onPureControl;
  final bool isMinimal;
  final bool isMinxM3e;
  final bool isAppleX;
  bool get isClassic => !isAppleX && !isMinxM3e;
  bool get useClassicPeach => isClassic && !isMinimal;
  bool get isClassicMinimal => isClassic && isMinimal;
  /// Classic retains the original colors of illustrations and source marks.
  bool get monochromeArt => isMinimal && !isClassic;
  Color get navigationFill => isClassicMinimal ? Colors.white : isClassic ? SkiftPalette.sunsetPeach : accent;
  Color get navigationInk => isClassicMinimal ? const Color(0xff211c19) : isClassic ? SkiftPalette.sunsetPeachDeep : onAccent;

  Color get classicControl => isClassicMinimal
      ? (canvas.computeLuminance() < .5 ? const Color(0xff493123) : const Color(0xffffdfca))
      : isMinimal ? pureControl : SkiftPalette.sunsetPeach;
  Color get onClassicControl =>
      isClassicMinimal
      ? (canvas.computeLuminance() < .5 ? const Color(0xffffd0ae) : const Color(0xff75340e))
      : isMinimal ? onPureControl : SkiftPalette.sunsetPeachDeep;
  final bool isMaterial3Expressive;
  final bool useExpressiveIcons;
  final MinxM3eColorScheme minxM3eColorScheme;
  final AppColorScheme colorScheme;
  final MinimalFeatureColor minimalToggleColor;
  final MinimalFeatureColor minimalAudioOutputColor;
  final AppFontFamily fontFamily;
  final AppIconFamily iconFamily;

  /// Resolved toggle active track color when [isMinimal] is active.
  Color resolvedMinimalToggleColor(Brightness brightness) =>
      minimalToggleColor.resolve(brightness);

  /// Resolved mini-player & player audio output highlight color when
  /// [isMinimal] is active.
  Color resolvedMinimalAudioOutputColor(Brightness brightness) =>
      minimalAudioOutputColor.resolve(brightness);

  /// Canonical light-mode (black ink) and dark-mode (white ink) monoline
  /// Skift wordmark header SVG assets.
  static const String headerLogoBlackAsset =
      'assets/brand/skift_header_black.svg';
  static const String headerLogoWhiteAsset =
      'assets/brand/skift_header_white.svg';

  /// Resolves the adaptive monochrome SVG brand header logo matching the active
  /// [brightness]: cream wordmark on dark mode, black wordmark on light mode.
  String headerBannerAsset(Brightness brightness) {
    return brightness == Brightness.dark
        ? headerLogoWhiteAsset
        : headerLogoBlackAsset;
  }

  /// Remaps hardcoded default lilac/violet accent colors to the active theme
  /// [accent] (e.g. Emerald Green) so icons and decorative badges stay cohesive.
  Color remapLegacyAccent(Color color) {
    if (isMinimal || colorScheme == AppColorScheme.orchidLilac) {
      return color;
    }
    final argb = color.toARGB32();
    if (argb == SkiftPalette.wordmarkLilac.toARGB32() ||
        argb == SkiftPalette.orchidGlow.toARGB32() ||
        argb == SkiftPalette.softLavender.toARGB32() ||
        argb == SkiftPalette.dustyOrchid.toARGB32() ||
        argb == SkiftPalette.orchidMagentaDark.toARGB32() ||
        argb == 0xFF9B5BF2) {
      return accent;
    }
    if (argb == SkiftPalette.electricViolet.toARGB32()) {
      return secondaryAccent;
    }
    return color;
  }

  static const SkiftThemeTokens dark = SkiftThemeTokens(
    canvas: SkiftPalette.darkCanvas,
    sheet: SkiftPalette.darkSheet,
    surface: SkiftPalette.darkSurface,
    surfaceHigh: SkiftPalette.darkSurfaceHigh,
    border: SkiftPalette.darkBorder,
    ink: SkiftPalette.darkInk,
    inkMuted: SkiftPalette.darkInkMuted,
    accent: SkiftPalette.wordmarkLilac,
    onAccent: SkiftPalette.deepPlumInk,
    secondaryAccent: SkiftPalette.electricViolet,
    amber: SkiftPalette.sunnyYellow,
    danger: SkiftPalette.coralRed,
    violet: SkiftPalette.electricViolet,
    sunnyYellow: SkiftPalette.sunnyYellow,
    tangerine: SkiftPalette.tangerine,
    coral: SkiftPalette.coralRed,
    pureControl: SkiftPalette.darkInk,
    onPureControl: Color(0xFF17141C),
    isMinimal: false,
    colorScheme: AppColorScheme.orchidLilac,
  );

  /// Pure monochrome dark & crisp white palette (zero pink/lilac tint).
  static const SkiftThemeTokens darkMinimal = SkiftThemeTokens(
    canvas: Color(0xFF08080A),
    sheet: Color(0xFF101013),
    surface: Color(0xFF16161A),
    surfaceHigh: Color(0xFF202026),
    border: Color(0xFF2B2B33),
    ink: Color(0xFFF8F8FA),
    inkMuted: Color(0xFF9898A2),
    accent: Color(0xFFFFFFFF),
    onAccent: Color(0xFF09090B),
    secondaryAccent: Color(0xFFD4D4DC),
    amber: Color(0xFFE4E4EC),
    danger: Color(0xFFE06C75),
    violet: Color(0xFFC8C8D2),
    sunnyYellow: Color(0xFFEAEAF0),
    tangerine: Color(0xFFD6D6DE),
    coral: Color(0xFFE06C75),
    pureControl: Color(0xFFFFFFFF),
    onPureControl: Color(0xFF09090B),
    isMinimal: true,
  );

  static const SkiftThemeTokens light = SkiftThemeTokens(
    canvas: SkiftPalette.lightCanvas,
    sheet: SkiftPalette.lightSheet,
    surface: SkiftPalette.lightSurface,
    surfaceHigh: SkiftPalette.lightSurfaceHigh,
    border: SkiftPalette.lightBorder,
    ink: SkiftPalette.lightInk,
    inkMuted: SkiftPalette.lightInkMuted,
    accent: SkiftPalette.orchidMagentaDark,
    onAccent: Color(0xFFFAF7FC),
    secondaryAccent: Color(0xFF7D66B8),
    amber: Color(0xFF9E7018),
    danger: Color(0xFFC25272),
    violet: Color(0xFF7D66B8),
    sunnyYellow: Color(0xFF9E7018),
    tangerine: SkiftPalette.tangerine,
    coral: SkiftPalette.coralRed,
    pureControl: SkiftPalette.lightInk,
    onPureControl: Color(0xFFFAF7FC),
    isMinimal: false,
    colorScheme: AppColorScheme.orchidLilac,
  );

  /// Warm Sunset Peach dark palette (#FF9A5C default).
  static const SkiftThemeTokens darkSunsetPeach = SkiftThemeTokens(
    canvas: Color(0xFF0E0B09),
    sheet: Color(0xFF161210),
    surface: Color(0xFF1C1714),
    surfaceHigh: Color(0xFF26201C),
    border: Color(0xFF332A24),
    ink: Color(0xFFFAF3EE),
    inkMuted: Color(0xFFA8988E),
    accent: SkiftPalette.sunsetPeach,
    onAccent: SkiftPalette.sunsetPeachDeep,
    secondaryAccent: SkiftPalette.sunsetPeachSecondary,
    amber: SkiftPalette.sunnyYellow,
    danger: SkiftPalette.coralRed,
    violet: SkiftPalette.sunsetPeachSecondary,
    sunnyYellow: SkiftPalette.sunnyYellow,
    tangerine: SkiftPalette.sunsetPeach,
    coral: SkiftPalette.coralRed,
    pureControl: Color(0xFFFAF3EE),
    onPureControl: Color(0xFF1A120D),
    isMinimal: false,
    colorScheme: AppColorScheme.sunsetPeach,
  );

  /// Warm alabaster light palette with Sunset Peach (#FF9A5C / #D96528) accents.
  static const SkiftThemeTokens lightSunsetPeach = SkiftThemeTokens(
    canvas: Color(0xFFF3EFEA),
    sheet: Color(0xFFECE6DF),
    surface: Color(0xFFF9F6F2),
    surfaceHigh: Color(0xFFEBE4DC),
    border: Color(0xFFDDD3C9),
    ink: Color(0xFF241C17),
    inkMuted: Color(0xFF6E6056),
    accent: SkiftPalette.sunsetPeachDark,
    onAccent: Color(0xFFFFFBF8),
    secondaryAccent: SkiftPalette.sunsetPeach,
    amber: Color(0xFF9E7018),
    danger: Color(0xFFC25272),
    violet: SkiftPalette.sunsetPeachDark,
    sunnyYellow: Color(0xFF9E7018),
    tangerine: SkiftPalette.sunsetPeach,
    coral: SkiftPalette.coralRed,
    pureControl: Color(0xFF211610),
    onPureControl: Color(0xFFFFFBF8),
    isMinimal: false,
    colorScheme: AppColorScheme.sunsetPeach,
  );

  /// Vivid Emerald Green dark palette matching Floating Pill Emerald (#25E066).
  static const SkiftThemeTokens darkEmerald = SkiftThemeTokens(
    canvas: Color(0xFF090C0A),
    sheet: Color(0xFF101512),
    surface: Color(0xFF151B17),
    surfaceHigh: Color(0xFF1D2520),
    border: Color(0xFF26312A),
    ink: Color(0xFFF0F7F2),
    inkMuted: Color(0xFF90A397),
    accent: SkiftPalette.emeraldGreen,
    onAccent: SkiftPalette.emeraldGreenDeep,
    secondaryAccent: SkiftPalette.emeraldGreenSecondary,
    amber: SkiftPalette.sunnyYellow,
    danger: SkiftPalette.coralRed,
    violet: SkiftPalette.emeraldGreenSecondary,
    sunnyYellow: SkiftPalette.sunnyYellow,
    tangerine: SkiftPalette.tangerine,
    coral: SkiftPalette.coralRed,
    pureControl: Color(0xFFF0F7F2),
    onPureControl: Color(0xFF08140C),
    isMinimal: false,
    colorScheme: AppColorScheme.emeraldGreen,
  );

  /// Calm sage-stone light palette with Emerald Green accents.
  static const SkiftThemeTokens lightEmerald = SkiftThemeTokens(
    canvas: Color(0xFFF0F2EE),
    sheet: Color(0xFFE8ECE6),
    surface: Color(0xFFF6F8F5),
    surfaceHigh: Color(0xFFE3E8E2),
    border: Color(0xFFD0D8CF),
    ink: Color(0xFF1A221D),
    inkMuted: Color(0xFF5B6860),
    accent: SkiftPalette.emeraldGreenDark,
    onAccent: Color(0xFFF6FCF8),
    secondaryAccent: SkiftPalette.emeraldGreenSecondary,
    amber: Color(0xFF9E7018),
    danger: Color(0xFFC25272),
    violet: SkiftPalette.emeraldGreenSecondary,
    sunnyYellow: Color(0xFF9E7018),
    tangerine: SkiftPalette.tangerine,
    coral: SkiftPalette.coralRed,
    pureControl: Color(0xFF111D16),
    onPureControl: Color(0xFFF6FCF8),
    isMinimal: false,
    colorScheme: AppColorScheme.emeraldGreen,
  );

  /// Soft warm matte monochrome light palette (zero blinding pure white).
  static const SkiftThemeTokens lightMinimal = SkiftThemeTokens(
    canvas: Color(0xFFF2F0EC),
    sheet: Color(0xFFECEAE5),
    surface: Color(0xFFF8F6F3),
    surfaceHigh: Color(0xFFEAE7E2),
    border: Color(0xFFDAD6CE),
    ink: Color(0xFF24221F),
    inkMuted: Color(0xFF66625B),
    accent: Color(0xFF111114),
    onAccent: Color(0xFFFFFFFF),
    secondaryAccent: Color(0xFF45454E),
    amber: Color(0xFF3E3E46),
    danger: Color(0xFFC25272),
    violet: Color(0xFF4A4A54),
    sunnyYellow: Color(0xFF3E3E46),
    tangerine: Color(0xFF52525C),
    coral: Color(0xFFC25272),
    pureControl: Color(0xFF111114),
    onPureControl: Color(0xFFFFFFFF),
    isMinimal: true,
  );

  /// MinX-M3E **Dark** tokens blended with Material 3 tonal surface
  /// elevation (`#000000` canvas, `#141416` sheet, `#1C1C1E` card, `#2C2C2E`
  /// elevated container, `#38383A` hairline, high-contrast monochrome ink).
  static const SkiftThemeTokens darkMinxM3e = SkiftThemeTokens(
    canvas: Color(0xFF000000),
    sheet: Color(0xFF141416),
    surface: Color(0xFF1C1C1E),
    surfaceHigh: Color(0xFF2C2C2E),
    border: Color(0xFF38383A),
    ink: Color(0xFFFFFFFF),
    inkMuted: Color(0xFF98989F),
    accent: Color(0xFFFFFFFF),
    onAccent: Color(0xFF0B0B0F),
    secondaryAccent: Color(0xFFD1D1D6),
    amber: Color(0xFFFF9F0A),
    danger: Color(0xFFFF453A),
    violet: Color(0xFF64D2FF),
    sunnyYellow: Color(0xFFFF9F0A),
    tangerine: Color(0xFFFF9F0A),
    coral: Color(0xFFFF375F),
    pureControl: Color(0xFFFFFFFF),
    onPureControl: Color(0xFF0B0B0F),
    isMinimal: true,
    isMinxM3e: true,
  );

  /// MinX-M3E **Light** tokens blended with Material 3 tonal surface
  /// elevation (`#F2F2F7` canvas, `#E9E9EE` sheet, `#FFFFFF` card, `#E5E5EA`
  /// elevated container, `#C6C6C8` hairline, crisp dark monochrome ink).
  static const SkiftThemeTokens lightMinxM3e = SkiftThemeTokens(
    canvas: Color(0xFFF2F2F7),
    sheet: Color(0xFFE9E9EE),
    surface: Color(0xFFFFFFFF),
    surfaceHigh: Color(0xFFE5E5EA),
    border: Color(0xFFC6C6C8),
    ink: Color(0xFF0B0B0F),
    inkMuted: Color(0xFF6C6C70),
    accent: Color(0xFF111114),
    onAccent: Color(0xFFFFFFFF),
    secondaryAccent: Color(0xFF48484A),
    amber: Color(0xFFD97706),
    danger: Color(0xFFCC2E33),
    violet: Color(0xFF0284C7),
    sunnyYellow: Color(0xFFD97706),
    tangerine: Color(0xFFD97706),
    coral: Color(0xFFE11D48),
    pureControl: Color(0xFF111114),
    onPureControl: Color(0xFFFFFFFF),
    isMinimal: true,
    isMinxM3e: true,
  );

  /// MinX-M3E **Material 3 Expressive Dark** tokens — calm, low-glare
  /// obsidian-plum tonal surfaces (`#121116` canvas, `#1F1D26` card, `#2A2734`
  /// elevated well, `#BFA8EC` dusty-lavender primary, `#D9A7C7` muted mauve).
  static const SkiftThemeTokens darkMinxM3eExpressive = SkiftThemeTokens(
    canvas: Color(0xFF121116),
    sheet: Color(0xFF19171E),
    surface: Color(0xFF1F1D26),
    surfaceHigh: Color(0xFF2A2734),
    border: Color(0xFF343040),
    ink: Color(0xFFECE8F4),
    inkMuted: Color(0xFFA29BB0),
    accent: Color(0xFFBFA8EC),
    onAccent: Color(0xFF23163B),
    secondaryAccent: Color(0xFF9A84C8),
    amber: Color(0xFFD6B87A),
    danger: Color(0xFFE07A8C),
    violet: Color(0xFFBFA8EC),
    sunnyYellow: Color(0xFFD6B87A),
    tangerine: Color(0xFFDCA67A),
    coral: Color(0xFFD9A7C7),
    pureControl: Color(0xFFBFA8EC),
    onPureControl: Color(0xFF23163B),
    isMinimal: false,
    isMinxM3e: true,
    isMaterial3Expressive: true,
    useExpressiveIcons: true,
  );

  /// MinX-M3E **Material 3 Expressive Light** tokens — soft warm
  /// paper-lavender neutrals (`#F5F3F8` canvas, `#FFFFFF` card, `#ECE8F4`
  /// tonal well, `#65509E` muted plum-violet primary, `#9E5A8A` dusty rose).
  static const SkiftThemeTokens lightMinxM3eExpressive =
      SkiftThemeTokens(
    canvas: Color(0xFFF7F6F9),
    sheet: Color(0xFFFBFAFC),
    surface: Color(0xFFFFFFFF),
    surfaceHigh: Color(0xFFECEAF2),
    border: Color(0xFFDFDCE7),
    ink: Color(0xFF1E1B26),
    inkMuted: Color(0xFF645E72),
    accent: Color(0xFF726296),
    onAccent: Color(0xFFFFFFFF),
    secondaryAccent: Color(0xFF8C7DB0),
    amber: Color(0xFF9A7732),
    danger: Color(0xFFB84A62),
    violet: Color(0xFF726296),
    sunnyYellow: Color(0xFF9A7732),
    tangerine: Color(0xFFB56C35),
    coral: Color(0xFF946478),
    pureControl: Color(0xFF726296),
    onPureControl: Color(0xFFFFFFFF),
    isMinimal: false,
    isMinxM3e: true,
    isMaterial3Expressive: true,
    useExpressiveIcons: true,
  );

  @override
  SkiftThemeTokens copyWith({
    Color? canvas,
    Color? sheet,
    Color? surface,
    Color? surfaceHigh,
    Color? border,
    Color? ink,
    Color? inkMuted,
    Color? accent,
    Color? onAccent,
    Color? secondaryAccent,
    Color? amber,
    Color? danger,
    Color? violet,
    Color? sunnyYellow,
    Color? tangerine,
    Color? coral,
    Color? pureControl,
    Color? onPureControl,
    bool? isMinimal,
    bool? isMinxM3e,
    bool? isAppleX,
    bool? isMaterial3Expressive,
    bool? useExpressiveIcons,
    MinxM3eColorScheme? minxM3eColorScheme,
    AppColorScheme? colorScheme,
    MinimalFeatureColor? minimalToggleColor,
    MinimalFeatureColor? minimalAudioOutputColor,
    AppFontFamily? fontFamily,
    AppIconFamily? iconFamily,
  }) {
    return SkiftThemeTokens(
      canvas: canvas ?? this.canvas,
      sheet: sheet ?? this.sheet,
      surface: surface ?? this.surface,
      surfaceHigh: surfaceHigh ?? this.surfaceHigh,
      border: border ?? this.border,
      ink: ink ?? this.ink,
      inkMuted: inkMuted ?? this.inkMuted,
      accent: accent ?? this.accent,
      onAccent: onAccent ?? this.onAccent,
      secondaryAccent: secondaryAccent ?? this.secondaryAccent,
      amber: amber ?? this.amber,
      danger: danger ?? this.danger,
      violet: violet ?? this.violet,
      sunnyYellow: sunnyYellow ?? this.sunnyYellow,
      tangerine: tangerine ?? this.tangerine,
      coral: coral ?? this.coral,
      pureControl: pureControl ?? this.pureControl,
      onPureControl: onPureControl ?? this.onPureControl,
      isMinimal: isMinimal ?? this.isMinimal,
      isMinxM3e: isMinxM3e ?? this.isMinxM3e,
      isAppleX: isAppleX ?? this.isAppleX,
      isMaterial3Expressive:
          isMaterial3Expressive ?? this.isMaterial3Expressive,
      useExpressiveIcons: useExpressiveIcons ?? this.useExpressiveIcons,
      minxM3eColorScheme: minxM3eColorScheme ?? this.minxM3eColorScheme,
      colorScheme: colorScheme ?? this.colorScheme,
      minimalToggleColor: minimalToggleColor ?? this.minimalToggleColor,
      minimalAudioOutputColor:
          minimalAudioOutputColor ?? this.minimalAudioOutputColor,
      fontFamily: fontFamily ?? this.fontFamily,
      iconFamily: iconFamily ?? this.iconFamily,
    );
  }

  @override
  SkiftThemeTokens lerp(ThemeExtension<SkiftThemeTokens>? other, double t) {
    if (other is! SkiftThemeTokens) return this;
    return SkiftThemeTokens(
      canvas: Color.lerp(canvas, other.canvas, t) ?? canvas,
      sheet: Color.lerp(sheet, other.sheet, t) ?? sheet,
      surface: Color.lerp(surface, other.surface, t) ?? surface,
      surfaceHigh: Color.lerp(surfaceHigh, other.surfaceHigh, t) ?? surfaceHigh,
      border: Color.lerp(border, other.border, t) ?? border,
      ink: Color.lerp(ink, other.ink, t) ?? ink,
      inkMuted: Color.lerp(inkMuted, other.inkMuted, t) ?? inkMuted,
      accent: Color.lerp(accent, other.accent, t) ?? accent,
      onAccent: Color.lerp(onAccent, other.onAccent, t) ?? onAccent,
      secondaryAccent:
          Color.lerp(secondaryAccent, other.secondaryAccent, t) ??
              secondaryAccent,
      amber: Color.lerp(amber, other.amber, t) ?? amber,
      danger: Color.lerp(danger, other.danger, t) ?? danger,
      violet: Color.lerp(violet, other.violet, t) ?? violet,
      sunnyYellow: Color.lerp(sunnyYellow, other.sunnyYellow, t) ?? sunnyYellow,
      tangerine: Color.lerp(tangerine, other.tangerine, t) ?? tangerine,
      coral: Color.lerp(coral, other.coral, t) ?? coral,
      pureControl: Color.lerp(pureControl, other.pureControl, t) ?? pureControl,
      onPureControl:
          Color.lerp(onPureControl, other.onPureControl, t) ?? onPureControl,
      isMinimal: t < 0.5 ? isMinimal : other.isMinimal,
      isMinxM3e: t < 0.5 ? isMinxM3e : other.isMinxM3e,
      isAppleX: t < 0.5 ? isAppleX : other.isAppleX,
      isMaterial3Expressive:
          t < 0.5 ? isMaterial3Expressive : other.isMaterial3Expressive,
      useExpressiveIcons:
          t < 0.5 ? useExpressiveIcons : other.useExpressiveIcons,
      minxM3eColorScheme:
          t < 0.5 ? minxM3eColorScheme : other.minxM3eColorScheme,
      colorScheme: t < 0.5 ? colorScheme : other.colorScheme,
      minimalToggleColor:
          t < 0.5 ? minimalToggleColor : other.minimalToggleColor,
      minimalAudioOutputColor:
          t < 0.5 ? minimalAudioOutputColor : other.minimalAudioOutputColor,
      fontFamily: t < 0.5 ? fontFamily : other.fontFamily,
      iconFamily: t < 0.5 ? iconFamily : other.iconFamily,
    );
  }
}

extension SkiftContextTheme on BuildContext {
  SkiftThemeTokens get tokens =>
      Theme.of(this).extension<SkiftThemeTokens>() ?? SkiftThemeTokens.dark;

  TextTheme get text => Theme.of(this).textTheme;

  /// Keep settings legible against the dark canvas.
  Color get settingsCardColor =>
      Theme.of(this).brightness == Brightness.dark && !tokens.isMinxM3e
          ? SkiftPalette.graphite
          : tokens.surface;

  Color get settingsDividerColor => Theme.of(this).brightness == Brightness.dark
      ? const Color(0x20FFFFFF)
      : tokens.border;

  Color get modalSheetColor => Theme.of(this).brightness == Brightness.dark
      ? SkiftPalette.graphite
      : tokens.sheet;
}

class SkiftTheme {
  const SkiftTheme._();

  static SkiftThemeTokens _expressiveDarkTokens(MinxM3eColorScheme scheme) =>
      SkiftThemeTokens.darkMinxM3eExpressive.copyWith(
        canvas: Color(scheme.darkCanvas),
        sheet: Color(scheme.darkSheet),
        surface: Color(scheme.darkSurface),
        surfaceHigh: Color(scheme.darkSurfaceHigh),
        border: Color(scheme.darkBorder),
        accent: Color(scheme.darkAccent),
        onAccent: Color(scheme.darkOnAccent),
        violet: Color(scheme.darkAccent),
        pureControl: Color(scheme.darkAccent),
        onPureControl: Color(scheme.darkOnAccent),
        minxM3eColorScheme: scheme,
      );

  static SkiftThemeTokens _expressiveLightTokens(MinxM3eColorScheme scheme) =>
      SkiftThemeTokens.lightMinxM3eExpressive.copyWith(
        canvas: Color(scheme.lightCanvas),
        sheet: Color(scheme.lightSheet),
        surface: Color(scheme.lightSurface),
        surfaceHigh: Color(scheme.lightSurfaceHigh),
        border: Color(scheme.lightBorder),
        accent: Color(scheme.lightAccent),
        onAccent: Color(scheme.lightOnAccent),
        violet: Color(scheme.lightAccent),
        pureControl: Color(scheme.lightAccent),
        onPureControl: Color(scheme.lightOnAccent),
        minxM3eColorScheme: scheme,
      );

  static ThemeData dark({
    bool minimal = false,
    AppUiStyle uiStyle = AppUiStyle.classic,
    MinxM3eVariant minxM3eVariant = MinxM3eVariant.minimalX,
    MinxM3eColorScheme minxM3eColorScheme = MinxM3eColorScheme.iris,
    bool minxMinimalXExpressiveIcons = false,
    AppColorScheme colorScheme = AppColorScheme.sunsetPeach,
    MinimalFeatureColor minimalToggleColor = MinimalFeatureColor.defaultToggle,
    MinimalFeatureColor minimalAudioOutputColor =
        MinimalFeatureColor.defaultAudioOutput,
    AppFontFamily fontFamily = AppFontFamily.urbanist,
    AppIconFamily iconFamily = AppIconFamily.aether,
  }) {
    final baseTokens = uiStyle.isMinxM3e
        ? (minxM3eVariant.isExpressive
            ? _expressiveDarkTokens(minxM3eColorScheme)
            : SkiftThemeTokens.darkMinxM3e.copyWith(
                useExpressiveIcons: minxMinimalXExpressiveIcons,
              ))
        : switch ((minimal, colorScheme)) {
            (true, _) when !uiStyle.isAppleX =>
              SkiftThemeTokens.darkMinimal.copyWith(
                canvas: SkiftThemeTokens.darkSunsetPeach.canvas,
                surface: SkiftThemeTokens.darkSunsetPeach.surface,
                sheet: SkiftThemeTokens.darkSunsetPeach.sheet,
                surfaceHigh: SkiftThemeTokens.darkSunsetPeach.surfaceHigh,
                border: SkiftThemeTokens.darkSunsetPeach.border,
                ink: SkiftThemeTokens.darkSunsetPeach.ink,
                inkMuted: SkiftThemeTokens.darkSunsetPeach.inkMuted,
                sunnyYellow: SkiftThemeTokens.darkSunsetPeach.sunnyYellow,
              ),
            (true, _) => SkiftThemeTokens.darkMinimal,
            (false, AppColorScheme.sunsetPeach) =>
              SkiftThemeTokens.darkSunsetPeach,
            (false, AppColorScheme.emeraldGreen) =>
              SkiftThemeTokens.darkEmerald,
            (false, AppColorScheme.orchidLilac) => SkiftThemeTokens.dark,
          };
    final styledTokens = baseTokens.copyWith(
      isAppleX: uiStyle.isAppleX,
      colorScheme: colorScheme,
      minimalToggleColor: minimalToggleColor,
      minimalAudioOutputColor: minimalAudioOutputColor,
      fontFamily: fontFamily,
      iconFamily: iconFamily,
    );
    return _build(
      brightness: Brightness.dark,
      tokens: styledTokens,
    );
  }

  static ThemeData light({
    bool minimal = false,
    AppUiStyle uiStyle = AppUiStyle.classic,
    MinxM3eVariant minxM3eVariant = MinxM3eVariant.minimalX,
    MinxM3eColorScheme minxM3eColorScheme = MinxM3eColorScheme.iris,
    bool minxMinimalXExpressiveIcons = false,
    AppColorScheme colorScheme = AppColorScheme.sunsetPeach,
    MinimalFeatureColor minimalToggleColor = MinimalFeatureColor.defaultToggle,
    MinimalFeatureColor minimalAudioOutputColor =
        MinimalFeatureColor.defaultAudioOutput,
    AppFontFamily fontFamily = AppFontFamily.urbanist,
    AppIconFamily iconFamily = AppIconFamily.aether,
  }) {
    final baseTokens = uiStyle.isMinxM3e
        ? (minxM3eVariant.isExpressive
            ? _expressiveLightTokens(minxM3eColorScheme)
            : SkiftThemeTokens.lightMinxM3e.copyWith(
                useExpressiveIcons: minxMinimalXExpressiveIcons,
              ))
        : switch ((minimal, colorScheme)) {
            (true, _) when !uiStyle.isAppleX =>
              SkiftThemeTokens.lightMinimal.copyWith(
                canvas: SkiftThemeTokens.lightSunsetPeach.canvas,
                surface: SkiftThemeTokens.lightSunsetPeach.surface,
                sheet: SkiftThemeTokens.lightSunsetPeach.sheet,
                surfaceHigh: SkiftThemeTokens.lightSunsetPeach.surfaceHigh,
                border: SkiftThemeTokens.lightSunsetPeach.border,
                ink: SkiftThemeTokens.lightSunsetPeach.ink,
                inkMuted: SkiftThemeTokens.lightSunsetPeach.inkMuted,
                sunnyYellow: SkiftThemeTokens.lightSunsetPeach.sunnyYellow,
              ),
            (true, _) => SkiftThemeTokens.lightMinimal,
            (false, AppColorScheme.sunsetPeach) =>
              SkiftThemeTokens.lightSunsetPeach,
            (false, AppColorScheme.emeraldGreen) =>
              SkiftThemeTokens.lightEmerald,
            (false, AppColorScheme.orchidLilac) => SkiftThemeTokens.light,
          };
    final styledTokens = baseTokens.copyWith(
      isAppleX: uiStyle.isAppleX,
      colorScheme: colorScheme,
      minimalToggleColor: minimalToggleColor,
      minimalAudioOutputColor: minimalAudioOutputColor,
      fontFamily: fontFamily,
      iconFamily: iconFamily,
    );
    return _build(
      brightness: Brightness.light,
      tokens: styledTokens,
    );
  }

  static TextStyle brandWordmark({
    required Color color,
    double size = 23,
    double letterSpacing = -0.7,
  }) {
    return AppFontFamily.bricolageGrotesque.textStyle(
      color: color,
      fontSize: size,
      fontWeight: FontWeight.w800,
      height: 1.0,
      letterSpacing: letterSpacing,
    );
  }

  static TextStyle editorial({
    required Color color,
    double size = 58,
    FontWeight weight = FontWeight.w800,
    double height = 0.88,
    double letterSpacing = -2.8,
  }) {
    return AppFontFamily.bricolageGrotesque.textStyle(
      color: color,
      fontSize: size,
      fontWeight: weight,
      height: height,
      letterSpacing: letterSpacing,
    );
  }

  static TextStyle display({
    required Color color,
    double size = 48,
    FontWeight weight = FontWeight.w700,
    double height = 0.94,
    double letterSpacing = -2.0,
    AppFontFamily fontFamily = AppFontFamily.urbanist,
  }) {
    return fontFamily.textStyle(
      color: color,
      fontSize: size,
      fontWeight: weight,
      height: height,
      letterSpacing: letterSpacing,
    );
  }

  static TextStyle mono({
    required Color color,
    double size = 11,
    FontWeight weight = FontWeight.w600,
    double letterSpacing = 0.5,
  }) {
    return GoogleFonts.jetBrainsMono(
      color: color,
      fontSize: size,
      fontWeight: weight,
      letterSpacing: letterSpacing,
    );
  }

  static ThemeData _build({
    required Brightness brightness,
    required SkiftThemeTokens tokens,
  }) {
    final isDark = brightness == Brightness.dark;
    final isMR = tokens.isMinxM3e;
    final isExpressive = tokens.isMaterial3Expressive;
    final expScheme = tokens.minxM3eColorScheme;
    final baseColorScheme = isExpressive
        ? ColorScheme(
            brightness: brightness,
            primary: tokens.accent,
            onPrimary: tokens.onAccent,
            primaryContainer: Color(
              isDark
                  ? expScheme.darkSecondaryContainer
                  : expScheme.lightSecondaryContainer,
            ),
            onPrimaryContainer: Color(
              isDark
                  ? expScheme.darkOnSecondaryContainer
                  : expScheme.lightOnSecondaryContainer,
            ),
            secondary: tokens.secondaryAccent,
            onSecondary: isDark
                ? const Color(0xFF1E1530)
                : const Color(0xFFFFFFFF),
            secondaryContainer: Color(
              isDark
                  ? expScheme.darkSecondaryContainer
                  : expScheme.lightSecondaryContainer,
            ),
            onSecondaryContainer: Color(
              isDark
                  ? expScheme.darkOnSecondaryContainer
                  : expScheme.lightOnSecondaryContainer,
            ),
            tertiary: isDark
                ? const Color(0xFFD9A7C7)
                : const Color(0xFF9E5A8A),
            onTertiary: isDark
                ? const Color(0xFF2F1828)
                : const Color(0xFFFFFFFF),
            tertiaryContainer: isDark
                ? const Color(0xFF452E3E)
                : const Color(0xFFF4E1EE),
            onTertiaryContainer: isDark
                ? const Color(0xFFF2DCEB)
                : const Color(0xFF3B1A31),
            error: tokens.danger,
            onError: Colors.white,
            surface: tokens.surface,
            onSurface: tokens.ink,
            onSurfaceVariant: tokens.inkMuted,
            surfaceContainerLowest: isDark
                ? const Color(0xFF0E0D12)
                : const Color(0xFFFFFFFF),
            surfaceContainerLow: isDark
                ? const Color(0xFF17151C)
                : const Color(0xFFF8F7FB),
            surfaceContainer: tokens.surface,
            surfaceContainerHigh: tokens.surfaceHigh,
            surfaceContainerHighest: isDark
                ? const Color(0xFF332F3F)
                : const Color(0xFFE4DFF0),
            outline: tokens.border,
            outlineVariant: isDark
                ? const Color(0xFF343040)
                : const Color(0xFFDDD7E8),
            surfaceTint: Colors.transparent,
          )
        : isMR
        ? ColorScheme(
            brightness: brightness,
            primary: tokens.accent,
            onPrimary: tokens.onAccent,
            primaryContainer: isDark
                ? const Color(0xFF2C2C2E)
                : const Color(0xFFE5E5EA),
            onPrimaryContainer: tokens.ink,
            secondary: tokens.secondaryAccent,
            onSecondary: isDark
                ? const Color(0xFF0B0B0F)
                : const Color(0xFFFFFFFF),
            secondaryContainer: isDark
                ? const Color(0xFF242426)
                : const Color(0xFFEAEAEF),
            onSecondaryContainer: tokens.ink,
            tertiary: isDark
                ? const Color(0xFF30D158)
                : const Color(0xFF24863D),
            onTertiary: isDark ? const Color(0xFF041409) : Colors.white,
            error: tokens.danger,
            onError: Colors.white,
            surface: tokens.surface,
            onSurface: tokens.ink,
            onSurfaceVariant: tokens.inkMuted,
            surfaceContainerLowest: isDark
                ? const Color(0xFF000000)
                : const Color(0xFFFFFFFF),
            surfaceContainerLow: isDark
                ? const Color(0xFF141416)
                : const Color(0xFFF7F7FA),
            surfaceContainer: tokens.surface,
            surfaceContainerHigh: tokens.surfaceHigh,
            surfaceContainerHighest: isDark
                ? const Color(0xFF3A3A3C)
                : const Color(0xFFDADAE0),
            outline: tokens.border,
            outlineVariant: isDark
                ? Colors.white.withAlpha(24)
                : Colors.black.withAlpha(18),
            surfaceTint: Colors.transparent,
          )
        : ColorScheme(
            brightness: brightness,
            primary: tokens.accent,
            onPrimary: tokens.onAccent,
            secondary: tokens.secondaryAccent,
            onSecondary: Colors.white,
            error: tokens.danger,
            onError: Colors.white,
            surface: tokens.surface,
            onSurface: tokens.ink,
          );

    final base = ThemeData(
      useMaterial3: true,
      brightness: brightness,
      scaffoldBackgroundColor: tokens.canvas,
      colorScheme: baseColorScheme,
      splashFactory: isMR ? InkSparkle.splashFactory : null,
      pageTransitionsTheme: isMR
          ? const PageTransitionsTheme(
              builders: {
                TargetPlatform.android: FadeForwardsPageTransitionsBuilder(),
                TargetPlatform.iOS: FadeForwardsPageTransitionsBuilder(),
                TargetPlatform.macOS: FadeForwardsPageTransitionsBuilder(),
                TargetPlatform.windows: FadeForwardsPageTransitionsBuilder(),
                TargetPlatform.linux: FadeForwardsPageTransitionsBuilder(),
              },
            )
          : null,
      extensions: [tokens],
    );

    final bodyFont = tokens.fontFamily.textStyle();
    final bodyText = base.textTheme.apply(
      fontFamily: bodyFont.fontFamily,
      fontFamilyFallback: bodyFont.fontFamilyFallback,
      bodyColor: tokens.ink,
      displayColor: tokens.ink,
    );

    final displayStyle = tokens.fontFamily.textStyle(
      color: tokens.ink,
      fontWeight: FontWeight.w700,
      letterSpacing: -0.9,
    );

    return base.copyWith(
      textTheme: bodyText.copyWith(
        displaySmall: displayStyle.copyWith(
          fontSize: 38,
          height: 1.02,
          letterSpacing: -1.4,
        ),
        headlineLarge: displayStyle.copyWith(
          fontSize: 32,
          height: 1.08,
          letterSpacing: -1.1,
        ),
        headlineMedium: displayStyle.copyWith(
          fontSize: 25,
          height: 1.12,
          letterSpacing: -0.7,
        ),
        headlineSmall: displayStyle.copyWith(
          fontSize: 21,
          height: 1.18,
          letterSpacing: -0.5,
        ),
        titleLarge: displayStyle.copyWith(
          fontSize: 18,
          height: 1.22,
          letterSpacing: -0.35,
        ),
        titleMedium: bodyText.titleMedium?.copyWith(
          fontWeight: FontWeight.w700,
          letterSpacing: -0.2,
        ),
        titleSmall: bodyText.titleSmall?.copyWith(
          fontWeight: FontWeight.w600,
          letterSpacing: -0.1,
        ),
        bodySmall: bodyText.bodySmall?.copyWith(color: tokens.inkMuted),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.transparent,
        foregroundColor: tokens.ink,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
      ),
      dividerColor: tokens.border,
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: tokens.surface,
        hintStyle: TextStyle(color: tokens.inkMuted),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 18,
          vertical: 15,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(999),
          borderSide: BorderSide(color: tokens.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(999),
          borderSide: BorderSide(color: tokens.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(999),
          borderSide: BorderSide(color: tokens.pureControl, width: 1.4),
        ),
      ),
      sliderTheme: SliderThemeData(
        activeTrackColor: tokens.accent,
        inactiveTrackColor: isExpressive
            ? baseColorScheme.secondaryContainer
            : tokens.border,
        thumbColor: tokens.pureControl,
        overlayColor: tokens.accent.withAlpha(isExpressive ? 52 : 42),
        trackHeight: isExpressive ? 7 : 4,
        valueIndicatorColor: tokens.accent,
        valueIndicatorTextStyle: TextStyle(
          color: tokens.onAccent,
          fontWeight: FontWeight.w700,
          fontSize: 12,
        ),
        valueIndicatorShape: isExpressive
            ? const DropSliderValueIndicatorShape()
            : null,
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            if (isExpressive) {
              return Colors.white;
            }
            if (tokens.isMinimal) {
              return brightness == Brightness.dark
                  ? const Color(0xFF0E0E12)
                  : Colors.white;
            }
            return Colors.white;
          }
          return isExpressive
              ? (isDark ? const Color(0xFFB5ACC4) : const Color(0xFFFFFFFF))
              : (brightness == Brightness.dark
                  ? const Color(0xFFE8E4F0)
                  : Colors.white);
        }),
        trackColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            if (isExpressive) {
              return isDark
                  ? const Color(0xFF68B984)
                  : const Color(0xFF5E9674);
            }
            if (tokens.isMinimal) {
              return brightness == Brightness.dark
                  ? Colors.white
                  : const Color(0xFF111114);
            }
            if (tokens.colorScheme == AppColorScheme.emeraldGreen) {
              return brightness == Brightness.dark
                  ? SkiftPalette.emeraldGreen
                  : SkiftPalette.emeraldGreenDark;
            }
            return brightness == Brightness.dark
                ? const Color(0xFF9B5BF2)
                : SkiftPalette.orchidMagentaDark;
          }
          if (isExpressive) {
            return isDark
                ? const Color(0xFF3A2F4F)
                : const Color(0xFFDDD3F0);
          }
          return brightness == Brightness.dark
              ? (tokens.isMinimal
                  ? const Color(0xFF25252C)
                  : const Color(0xFF2A2735))
              : (tokens.isMinimal
                  ? const Color(0xFFDCDCE3)
                  : const Color(0xFFDDD7E6));
        }),
        trackOutlineColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return Colors.transparent;
          }
          if (isExpressive) {
            return isDark
                ? const Color(0xFF62557A)
                : const Color(0xFFB7A6D9);
          }
          return brightness == Brightness.dark
              ? Colors.white.withAlpha(24)
              : Colors.black.withAlpha(18);
        }),
      ),
      elevatedButtonTheme: isExpressive
          ? ElevatedButtonThemeData(
              style: ElevatedButton.styleFrom(
                shape: const StadiumBorder(),
                backgroundColor: baseColorScheme.primaryContainer,
                foregroundColor: baseColorScheme.onPrimaryContainer,
                elevation: 0,
                padding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 11,
                ),
              ),
            )
          : null,
      floatingActionButtonTheme: isExpressive
          ? FloatingActionButtonThemeData(
              backgroundColor: baseColorScheme.tertiaryContainer,
              foregroundColor: baseColorScheme.onTertiaryContainer,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
              ),
            )
          : null,
      cardTheme: isMR
          ? CardThemeData(
              color: tokens.surface,
              surfaceTintColor: Colors.transparent,
              elevation: 0,
              margin: EdgeInsets.zero,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(isExpressive ? 24 : 18),
                side: BorderSide(
                  color: isExpressive
                      ? baseColorScheme.outlineVariant
                      : (isDark
                          ? Colors.white.withAlpha(20)
                          : Colors.black.withAlpha(14)),
                  width: isExpressive ? 0.85 : 0.7,
                ),
              ),
            )
          : null,
      dialogTheme: isMR
          ? DialogThemeData(
              backgroundColor:
                  isDark ? const Color(0xFF1C1C1E) : const Color(0xFFFFFFFF),
              surfaceTintColor: Colors.transparent,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(28),
                side: BorderSide(
                  color: isDark
                      ? Colors.white.withAlpha(26)
                      : Colors.black.withAlpha(16),
                  width: 0.8,
                ),
              ),
            )
          : tokens.isClassic
              ? DialogThemeData(
                  backgroundColor: tokens.surface,
                  surfaceTintColor: Colors.transparent,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(28),
                    side: BorderSide(color: tokens.border),
                  ),
                  titleTextStyle: base.textTheme.headlineSmall?.copyWith(
                    color: tokens.ink, fontWeight: FontWeight.w800,
                    letterSpacing: -.7,
                  ),
                )
              : null,
      bottomSheetTheme: isMR
          ? BottomSheetThemeData(
              backgroundColor:
                  isDark ? const Color(0xFF1C1C1E) : const Color(0xFFFFFFFF),
              modalBackgroundColor:
                  isDark ? SkiftPalette.graphite : const Color(0xFFFFFFFF),
              surfaceTintColor: Colors.transparent,
              elevation: 0,
              showDragHandle: false,
              shape: const RoundedRectangleBorder(
                borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
              ),
            )
          : BottomSheetThemeData(
              shape: tokens.isClassic
                  ? const RoundedRectangleBorder(
                      borderRadius: BorderRadius.vertical(top: Radius.circular(30)),
                    )
                  : null,
              modalBackgroundColor: isDark ? SkiftPalette.graphite : tokens.sheet,
              surfaceTintColor: Colors.transparent,
              showDragHandle: false,
            ),
      snackBarTheme: isMR
          ? SnackBarThemeData(
              behavior: SnackBarBehavior.floating,
              backgroundColor:
                  isDark ? const Color(0xFF2C2C2E) : const Color(0xFF1C1C1E),
              contentTextStyle: bodyText.bodyMedium?.copyWith(
                color: Colors.white,
                fontWeight: FontWeight.w500,
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
              elevation: 0,
            )
          : null,
      listTileTheme: isMR
          ? ListTileThemeData(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
              iconColor: tokens.ink,
              textColor: tokens.ink,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 4,
              ),
            )
          : null,
      dividerTheme: isMR
          ? DividerThemeData(
              color: isExpressive
                  ? baseColorScheme.outlineVariant
                  : (isDark
                      ? const Color(0xFF38383A)
                      : const Color(0xFFC6C6C8).withAlpha(170)),
              thickness: 0.55,
              space: 0.55,
            )
          : null,
      filledButtonTheme: isMR
          ? FilledButtonThemeData(
              style: FilledButton.styleFrom(
                backgroundColor: tokens.pureControl,
                foregroundColor: tokens.onPureControl,
                elevation: 0,
                minimumSize: const Size(0, 46),
                padding:
                    const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                shape: const StadiumBorder(),
                textStyle: bodyText.labelLarge?.copyWith(
                  fontWeight: FontWeight.w600,
                  letterSpacing: -0.1,
                ),
              ),
            )
          : null,
      outlinedButtonTheme: isMR
          ? OutlinedButtonThemeData(
              style: OutlinedButton.styleFrom(
                foregroundColor: tokens.ink,
                minimumSize: const Size(0, 46),
                padding:
                    const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                side: BorderSide(
                  color: isExpressive
                      ? baseColorScheme.outlineVariant
                      : (isDark
                          ? Colors.white.withAlpha(36)
                          : Colors.black.withAlpha(24)),
                  width: 0.9,
                ),
                shape: const StadiumBorder(),
                textStyle: bodyText.labelLarge?.copyWith(
                  fontWeight: FontWeight.w600,
                  letterSpacing: -0.1,
                ),
              ),
            )
          : null,
      textButtonTheme: isMR
          ? TextButtonThemeData(
              style: TextButton.styleFrom(
                foregroundColor: tokens.ink,
                shape: const StadiumBorder(),
                textStyle: bodyText.labelLarge?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
            )
          : null,
      chipTheme: isMR
          ? ChipThemeData(
              backgroundColor:
                  isDark ? Colors.white.withAlpha(16) : Colors.black.withAlpha(10),
              selectedColor: tokens.pureControl,
              checkmarkColor: tokens.onPureControl,
              side: BorderSide(
                color: isDark
                    ? Colors.white.withAlpha(26)
                    : Colors.black.withAlpha(16),
                width: 0.7,
              ),
              shape: const StadiumBorder(),
              labelStyle: bodyText.labelMedium?.copyWith(
                fontWeight: FontWeight.w600,
                color: tokens.ink,
              ),
              secondaryLabelStyle: bodyText.labelMedium?.copyWith(
                fontWeight: FontWeight.w700,
                color: tokens.onPureControl,
              ),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            )
          : null,
      segmentedButtonTheme: isMR
          ? SegmentedButtonThemeData(
              style: ButtonStyle(
                backgroundColor: WidgetStateProperty.resolveWith((states) {
                  if (states.contains(WidgetState.selected)) {
                    return tokens.pureControl;
                  }
                  return Colors.transparent;
                }),
                foregroundColor: WidgetStateProperty.resolveWith((states) {
                  if (states.contains(WidgetState.selected)) {
                    return tokens.onPureControl;
                  }
                  return tokens.inkMuted;
                }),
                side: WidgetStatePropertyAll(
                  BorderSide(
                    color: isDark
                        ? Colors.white.withAlpha(28)
                        : Colors.black.withAlpha(18),
                    width: 0.7,
                  ),
                ),
                shape: const WidgetStatePropertyAll(StadiumBorder()),
              ),
            )
          : null,
      popupMenuTheme: isMR
          ? PopupMenuThemeData(
              color: isDark ? const Color(0xFF242426) : const Color(0xFFFFFFFF),
              surfaceTintColor: Colors.transparent,
              elevation: 4,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
                side: BorderSide(
                  color: isDark
                      ? Colors.white.withAlpha(26)
                      : Colors.black.withAlpha(16),
                  width: 0.7,
                ),
              ),
            )
          : null,
      progressIndicatorTheme: isMR
          ? ProgressIndicatorThemeData(
              color: tokens.pureControl,
              linearTrackColor: isDark
                  ? Colors.white.withAlpha(24)
                  : Colors.black.withAlpha(16),
              circularTrackColor: Colors.transparent,
            )
          : null,
      navigationRailTheme: isMR
          ? NavigationRailThemeData(
              backgroundColor: Colors.transparent,
              useIndicator: true,
              indicatorColor: isDark
                  ? Colors.white.withAlpha(26)
                  : Colors.black.withAlpha(18),
              selectedIconTheme: IconThemeData(color: tokens.ink),
              unselectedIconTheme: IconThemeData(color: tokens.inkMuted),
            )
          : null,
      tabBarTheme: isMR
          ? TabBarThemeData(
              indicatorColor: tokens.pureControl,
              labelColor: tokens.ink,
              unselectedLabelColor: tokens.inkMuted,
              dividerColor: Colors.transparent,
            )
          : null,
    );
  }
}
