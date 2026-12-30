/// User-selectable UI experience adapting the whole app (Home, Library, Radio,
/// Sound Lab, Settings, Search, Shell, Sheets, Dialogs, Auth, and Onboarding)
/// with Material 3 ergonomics. Music player views remain independent.
enum AppUiStyle {
  classic(
    id: 'classic',
    label: 'Classic',
    shortLabel: 'Classic',
    caption: 'Original Skift UI',
    subtitle: 'Signature Skift editorial & studio layout',
  ),
  minxM3e(
    id: 'minx_m3e',
    label: 'MinX-M3E',
    shortLabel: 'Glass',
    caption: 'Material 3 glass & fidelity',
    subtitle: 'Whole-app M3 grouped cards & monochrome glass (player kept as-is)',
  ),
  appleX(
    id: 'apple_x',
    label: 'AppleX',
    shortLabel: 'AppleX',
    caption: 'Apple Music liquid glass',
    subtitle: 'Full-bleed editorial playlists, glass mini player & floating pill dock',
  );

  const AppUiStyle({
    required this.id,
    required this.label,
    required this.shortLabel,
    required this.caption,
    required this.subtitle,
  });

  final String id;
  final String label;
  final String shortLabel;
  final String caption;
  final String subtitle;

  bool get isMinxM3e => this == AppUiStyle.minxM3e;
  bool get isAppleX => this == AppUiStyle.appleX;

  static AppUiStyle fromId(String? raw) {
    for (final style in AppUiStyle.values) {
      if (style.id == raw) return style;
    }
    return AppUiStyle.classic;
  }
}

/// Visual & icon sub-preset active when [AppUiStyle.minxM3e] is selected.
enum MinxM3eVariant {
  minimalX(
    id: 'minimal_x',
    label: 'MinimalX',
    shortLabel: 'MinimalX',
    caption: 'Monochrome glass',
    subtitle: 'Signature monochrome obsidian & frosted glass',
  ),
  material3Expressive(
    id: 'material3_expressive',
    label: 'Material 3 Expressive',
    shortLabel: 'Expressive',
    caption: 'Violet & expressive icons',
    subtitle: 'Playful violet-lavender palette & bold rounded M3 icons',
  );

  const MinxM3eVariant({
    required this.id,
    required this.label,
    required this.shortLabel,
    required this.caption,
    required this.subtitle,
  });

  final String id;
  final String label;
  final String shortLabel;
  final String caption;
  final String subtitle;

  bool get isExpressive => this == MinxM3eVariant.material3Expressive;

  static MinxM3eVariant fromId(String? raw) {
    for (final variant in MinxM3eVariant.values) {
      if (variant.id == raw) return variant;
    }
    return MinxM3eVariant.minimalX;
  }
}

/// Curated, eye-friendly Material 3 Expressive color schemes selectable when
/// [AppUiStyle.minxM3e] + [MinxM3eVariant.material3Expressive] are active.
enum MinxM3eColorScheme {
  iris(
    id: 'iris',
    label: 'Iris',
    caption: 'Calm plum & lavender',
    darkCanvas: 0xFF121116,
    darkSheet: 0xFF19171E,
    darkSurface: 0xFF1F1D26,
    darkSurfaceHigh: 0xFF2A2734,
    darkBorder: 0xFF343040,
    darkAccent: 0xFFBFA8EC,
    darkOnAccent: 0xFF23163B,
    darkSecondaryContainer: 0xFF362E4A,
    darkOnSecondaryContainer: 0xFFE5DCF7,
    darkPillBg: 0xFF3E3456,
    darkPillFg: 0xFFEBE4FA,
    lightCanvas: 0xFFF7F6F9,
    lightSheet: 0xFFFBFAFC,
    lightSurface: 0xFFFFFFFF,
    lightSurfaceHigh: 0xFFECEAF2,
    lightBorder: 0xFFDFDCE7,
    lightAccent: 0xFF726296,
    lightOnAccent: 0xFFFFFFFF,
    lightSecondaryContainer: 0xFFE9E6F2,
    lightOnSecondaryContainer: 0xFF2D2542,
    lightPillBg: 0xFF726296,
    lightPillFg: 0xFFFFFFFF,
  ),
  sage(
    id: 'sage',
    label: 'Sage',
    caption: 'Soft botanical green',
    darkCanvas: 0xFF101513,
    darkSheet: 0xFF161C19,
    darkSurface: 0xFF1C231F,
    darkSurfaceHigh: 0xFF252F2A,
    darkBorder: 0xFF303C36,
    darkAccent: 0xFF8FD1A4,
    darkOnAccent: 0xFF102A1B,
    darkSecondaryContainer: 0xFF273E31,
    darkOnSecondaryContainer: 0xFFD9F2E1,
    darkPillBg: 0xFF2D4738,
    darkPillFg: 0xFFE3F7EA,
    lightCanvas: 0xFFF5F7F5,
    lightSheet: 0xFFFAFBFA,
    lightSurface: 0xFFFFFFFF,
    lightSurfaceHigh: 0xFFEAEEEB,
    lightBorder: 0xFFDCE3DE,
    lightAccent: 0xFF5A7F69,
    lightOnAccent: 0xFFFFFFFF,
    lightSecondaryContainer: 0xFFE4ECE7,
    lightOnSecondaryContainer: 0xFF23382B,
    lightPillBg: 0xFF5A7F69,
    lightPillFg: 0xFFFFFFFF,
  ),
  ocean(
    id: 'ocean',
    label: 'Ocean',
    caption: 'Serene slate blue',
    darkCanvas: 0xFF101318,
    darkSheet: 0xFF161A21,
    darkSurface: 0xFF1C212A,
    darkSurfaceHigh: 0xFF262D39,
    darkBorder: 0xFF313A49,
    darkAccent: 0xFF8BB8E8,
    darkOnAccent: 0xFF102338,
    darkSecondaryContainer: 0xFF26384E,
    darkOnSecondaryContainer: 0xFFDCEBF9,
    darkPillBg: 0xFF2C415A,
    darkPillFg: 0xFFE5F1FC,
    lightCanvas: 0xFFF5F7F9,
    lightSheet: 0xFFFAFBFC,
    lightSurface: 0xFFFFFFFF,
    lightSurfaceHigh: 0xFFE9EEF3,
    lightBorder: 0xFFDBE2E9,
    lightAccent: 0xFF567594,
    lightOnAccent: 0xFFFFFFFF,
    lightSecondaryContainer: 0xFFE5ECF3,
    lightOnSecondaryContainer: 0xFF203245,
    lightPillBg: 0xFF567594,
    lightPillFg: 0xFFFFFFFF,
  ),
  rose(
    id: 'rose',
    label: 'Rose',
    caption: 'Dusty mauve & blush',
    darkCanvas: 0xFF161114,
    darkSheet: 0xFF1E171B,
    darkSurface: 0xFF251D22,
    darkSurfaceHigh: 0xFF32272E,
    darkBorder: 0xFF40323B,
    darkAccent: 0xFFDDA0B8,
    darkOnAccent: 0xFF331422,
    darkSecondaryContainer: 0xFF472D39,
    darkOnSecondaryContainer: 0xFFF6DFEA,
    darkPillBg: 0xFF523442,
    darkPillFg: 0xFFF9E8F0,
    lightCanvas: 0xFFF9F6F7,
    lightSheet: 0xFFFCFAFA,
    lightSurface: 0xFFFFFFFF,
    lightSurfaceHigh: 0xFFF2EBEE,
    lightBorder: 0xFFE6DCE0,
    lightAccent: 0xFF946478,
    lightOnAccent: 0xFFFFFFFF,
    lightSecondaryContainer: 0xFFF2E6EB,
    lightOnSecondaryContainer: 0xFF3D232E,
    lightPillBg: 0xFF946478,
    lightPillFg: 0xFFFFFFFF,
  );

  const MinxM3eColorScheme({
    required this.id,
    required this.label,
    required this.caption,
    required this.darkCanvas,
    required this.darkSheet,
    required this.darkSurface,
    required this.darkSurfaceHigh,
    required this.darkBorder,
    required this.darkAccent,
    required this.darkOnAccent,
    required this.darkSecondaryContainer,
    required this.darkOnSecondaryContainer,
    required this.darkPillBg,
    required this.darkPillFg,
    required this.lightCanvas,
    required this.lightSheet,
    required this.lightSurface,
    required this.lightSurfaceHigh,
    required this.lightBorder,
    required this.lightAccent,
    required this.lightOnAccent,
    required this.lightSecondaryContainer,
    required this.lightOnSecondaryContainer,
    required this.lightPillBg,
    required this.lightPillFg,
  });

  final String id;
  final String label;
  final String caption;
  final int darkCanvas;
  final int darkSheet;
  final int darkSurface;
  final int darkSurfaceHigh;
  final int darkBorder;
  final int darkAccent;
  final int darkOnAccent;
  final int darkSecondaryContainer;
  final int darkOnSecondaryContainer;
  final int darkPillBg;
  final int darkPillFg;
  final int lightCanvas;
  final int lightSheet;
  final int lightSurface;
  final int lightSurfaceHigh;
  final int lightBorder;
  final int lightAccent;
  final int lightOnAccent;
  final int lightSecondaryContainer;
  final int lightOnSecondaryContainer;
  final int lightPillBg;
  final int lightPillFg;

  static MinxM3eColorScheme fromId(String? raw) {
    for (final scheme in MinxM3eColorScheme.values) {
      if (scheme.id == raw) return scheme;
    }
    return MinxM3eColorScheme.iris;
  }
}
