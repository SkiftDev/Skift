/// User-selectable bottom navigation bar styles applied live in [MobileShell].
enum NavigationBarStyle {
  classic(
    id: 'classic',
    label: 'Classic',
    shortLabel: 'Classic',
    caption: 'Full-width bar',
    subtitle: 'Edge-to-edge dock with icons & labels',
  ),
  floatingPill(
    id: 'floating_pill',
    label: 'Floating Pill',
    shortLabel: 'Pill',
    caption: 'Capsule & circles',
    subtitle: 'Expanding active pill & circular tab buttons',
  );

  const NavigationBarStyle({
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

  static NavigationBarStyle fromId(String? raw) {
    for (final style in NavigationBarStyle.values) {
      if (style.id == raw) return style;
    }
    return NavigationBarStyle.floatingPill;
  }
}

/// Surface material presets for [NavigationBarStyle.classic].
enum ClassicNavBarSurface {
  plain(
    id: 'plain',
    label: 'Plain',
    caption: 'Clean solid dock',
  ),
  liquidGlass(
    id: 'liquid_glass',
    label: 'Liquid Glass',
    caption: 'Translucent frosted blur',
  );

  const ClassicNavBarSurface({
    required this.id,
    required this.label,
    required this.caption,
  });

  final String id;
  final String label;
  final String caption;

  bool get isLiquidGlass => this == ClassicNavBarSurface.liquidGlass;

  static ClassicNavBarSurface fromId(String? raw) {
    for (final surface in ClassicNavBarSurface.values) {
      if (surface.id == raw) return surface;
    }
    return ClassicNavBarSurface.liquidGlass;
  }
}

/// Color tone presets for [NavigationBarStyle.classic] and its docked mini-player.
enum ClassicNavBarTone {
  gray(
    id: 'gray',
    label: 'Gray',
    caption: 'Soft charcoal dock',
  ),
  amoled(
    id: 'amoled',
    label: 'AMOLED',
    caption: 'True pure black',
  );

  const ClassicNavBarTone({
    required this.id,
    required this.label,
    required this.caption,
  });

  final String id;
  final String label;
  final String caption;

  bool get isAmoled => this == ClassicNavBarTone.amoled;

  static ClassicNavBarTone fromId(String? raw) {
    for (final tone in ClassicNavBarTone.values) {
      if (tone.id == raw) return tone;
    }
    return ClassicNavBarTone.gray;
  }
}

/// Active capsule accent presets for [NavigationBarStyle.floatingPill].
enum FloatingNavPillAccent {
  emerald(
    id: 'emerald',
    label: 'Emerald',
    caption: 'Signature green pill',
  ),
  theme(
    id: 'theme',
    label: 'App Theme',
    caption: 'Adapts to active palette',
  );

  const FloatingNavPillAccent({
    required this.id,
    required this.label,
    required this.caption,
  });

  final String id;
  final String label;
  final String caption;

  static FloatingNavPillAccent fromId(String? raw) {
    for (final accent in FloatingNavPillAccent.values) {
      if (accent.id == raw) return accent;
    }
    return FloatingNavPillAccent.theme;
  }
}

/// Surface material presets for [NavigationBarStyle.floatingPill].
enum FloatingNavPillSurface {
  plain(
    id: 'plain',
    label: 'Plain',
    caption: 'Clean solid capsule',
    blurSigma: 0,
    miniBlurSigma: 0,
    darkBodyAlpha: 242,
    darkTopAlpha: 0,
    darkBottomAlpha: 0,
    darkBorderAlpha: 24,
    darkSpecularAlpha: 0,
    darkCircleAlpha: 24,
    darkCircleBorderAlpha: 18,
    lightBodyAlpha: 250,
    lightTopAlpha: 248,
    lightBottomAlpha: 252,
    lightBorderAlpha: 210,
    lightSpecularAlpha: 0,
    lightCircleAlpha: 255,
    lightCircleBorderAlpha: 140,
    accentTintStrength: 0,
    borderWidth: 1.0,
  ),
  clearGlass(
    id: 'clear_glass',
    label: 'Clear',
    caption: 'Ultra-sheer water glass',
    blurSigma: 3.0,
    miniBlurSigma: 2.5,
    darkBodyAlpha: 20,
    darkTopAlpha: 16,
    darkBottomAlpha: 6,
    darkBorderAlpha: 56,
    darkSpecularAlpha: 18,
    darkCircleAlpha: 14,
    darkCircleBorderAlpha: 40,
    lightBodyAlpha: 32,
    lightTopAlpha: 72,
    lightBottomAlpha: 48,
    lightBorderAlpha: 165,
    lightSpecularAlpha: 54,
    lightCircleAlpha: 44,
    lightCircleBorderAlpha: 125,
    accentTintStrength: 0,
    borderWidth: 0.95,
  ),
  mistGlass(
    id: 'mist_glass',
    label: 'Soft Mist',
    caption: 'Airy translucent haze',
    blurSigma: 16,
    miniBlurSigma: 15,
    darkBodyAlpha: 84,
    darkTopAlpha: 32,
    darkBottomAlpha: 14,
    darkBorderAlpha: 68,
    darkSpecularAlpha: 26,
    darkCircleAlpha: 24,
    darkCircleBorderAlpha: 50,
    lightBodyAlpha: 104,
    lightTopAlpha: 158,
    lightBottomAlpha: 132,
    lightBorderAlpha: 200,
    lightSpecularAlpha: 82,
    lightCircleAlpha: 96,
    lightCircleBorderAlpha: 168,
    accentTintStrength: 0,
    borderWidth: 1.05,
  ),
  liquidGlass(
    id: 'liquid_glass',
    label: 'Liquid',
    caption: 'Balanced refractive glass',
    blurSigma: 24,
    miniBlurSigma: 22,
    darkBodyAlpha: 118,
    darkTopAlpha: 38,
    darkBottomAlpha: 16,
    darkBorderAlpha: 74,
    darkSpecularAlpha: 32,
    darkCircleAlpha: 30,
    darkCircleBorderAlpha: 58,
    lightBodyAlpha: 132,
    lightTopAlpha: 190,
    lightBottomAlpha: 165,
    lightBorderAlpha: 215,
    lightSpecularAlpha: 95,
    lightCircleAlpha: 118,
    lightCircleBorderAlpha: 185,
    accentTintStrength: 0,
    borderWidth: 1.1,
  ),
  frostedGlass(
    id: 'frosted_glass',
    label: 'Frosted',
    caption: 'Dense satin blur',
    blurSigma: 34,
    miniBlurSigma: 30,
    darkBodyAlpha: 174,
    darkTopAlpha: 52,
    darkBottomAlpha: 28,
    darkBorderAlpha: 92,
    darkSpecularAlpha: 44,
    darkCircleAlpha: 42,
    darkCircleBorderAlpha: 72,
    lightBodyAlpha: 196,
    lightTopAlpha: 228,
    lightBottomAlpha: 210,
    lightBorderAlpha: 235,
    lightSpecularAlpha: 120,
    lightCircleAlpha: 154,
    lightCircleBorderAlpha: 205,
    accentTintStrength: 0,
    borderWidth: 1.15,
  ),
  prismGlass(
    id: 'prism_glass',
    label: 'Prism',
    caption: 'Tinted specular crystal',
    blurSigma: 28,
    miniBlurSigma: 25,
    darkBodyAlpha: 126,
    darkTopAlpha: 56,
    darkBottomAlpha: 26,
    darkBorderAlpha: 112,
    darkSpecularAlpha: 54,
    darkCircleAlpha: 36,
    darkCircleBorderAlpha: 80,
    lightBodyAlpha: 142,
    lightTopAlpha: 204,
    lightBottomAlpha: 178,
    lightBorderAlpha: 230,
    lightSpecularAlpha: 118,
    lightCircleAlpha: 130,
    lightCircleBorderAlpha: 198,
    accentTintStrength: 0.24,
    borderWidth: 1.2,
  );

  const FloatingNavPillSurface({
    required this.id,
    required this.label,
    required this.caption,
    required this.blurSigma,
    required this.miniBlurSigma,
    required this.darkBodyAlpha,
    required this.darkTopAlpha,
    required this.darkBottomAlpha,
    required this.darkBorderAlpha,
    required this.darkSpecularAlpha,
    required this.darkCircleAlpha,
    required this.darkCircleBorderAlpha,
    required this.lightBodyAlpha,
    required this.lightTopAlpha,
    required this.lightBottomAlpha,
    required this.lightBorderAlpha,
    required this.lightSpecularAlpha,
    required this.lightCircleAlpha,
    required this.lightCircleBorderAlpha,
    required this.accentTintStrength,
    required this.borderWidth,
  });

  final String id;
  final String label;
  final String caption;
  final double blurSigma;
  final double miniBlurSigma;
  final int darkBodyAlpha;
  final int darkTopAlpha;
  final int darkBottomAlpha;
  final int darkBorderAlpha;
  final int darkSpecularAlpha;
  final int darkCircleAlpha;
  final int darkCircleBorderAlpha;
  final int lightBodyAlpha;
  final int lightTopAlpha;
  final int lightBottomAlpha;
  final int lightBorderAlpha;
  final int lightSpecularAlpha;
  final int lightCircleAlpha;
  final int lightCircleBorderAlpha;
  final double accentTintStrength;
  final double borderWidth;

  bool get isGlass => blurSigma > 0;

  static FloatingNavPillSurface fromId(String? raw) {
    for (final surface in FloatingNavPillSurface.values) {
      if (surface.id == raw) return surface;
    }
    return FloatingNavPillSurface.clearGlass;
  }
}
