/// Supported full-screen Now Playing music player visual appearances.
enum MusicPlayerAppearance {
  classic(
    id: 'classic',
    label: 'Classic',
    shortLabel: 'Classic',
    subtitle: 'Signature stage, adaptive pills & pull-up lyrics',
  ),
  immersiveGlass(
    id: 'immersive_glass',
    label: 'Immersive',
    shortLabel: 'Immersive',
    subtitle: 'Full-bleed artwork aura & frosted glass deck',
  ),
  vinylDeck(
    id: 'vinyl_deck',
    label: 'Vinyl Deck',
    shortLabel: 'Vinyl',
    subtitle: 'Edge-cropped vinyl, tonearm glow & floating sidebar',
  ),
  horizonNoir(
    id: 'horizon_noir',
    label: 'Horizon',
    shortLabel: 'Horizon',
    subtitle: 'Split-tone ink canvas, flash lyrics & bit-perfect dock',
  ),
  cardStack(
    id: 'card_stack',
    label: 'Stack',
    shortLabel: 'Stack',
    subtitle: 'Fanned cover carousel, flash lyrics & glowing scrubber',
  ),
  lumaAura(
    id: 'luma_aura',
    label: 'Luma Aura',
    shortLabel: 'Luma',
    subtitle: 'Bioluminescent aura platter, dot-matrix scrubber & obsidian deck',
  ),
  aurelia(
    id: 'aurelia',
    label: 'Aurelia',
    shortLabel: 'Aurelia',
    subtitle: 'Full-bleed frosted aura, pearl medallion & floating glass dock',
  );

  const MusicPlayerAppearance({
    required this.id,
    required this.label,
    required this.shortLabel,
    required this.subtitle,
  });

  final String id;
  final String label;
  final String shortLabel;
  final String subtitle;

  static MusicPlayerAppearance fromId(String? raw) {
    for (final appearance in MusicPlayerAppearance.values) {
      if (appearance.id == raw) return appearance;
    }
    return MusicPlayerAppearance.classic;
  }
}

/// Visual layout styles available inside the Classic Now Playing player.
enum ClassicPlayerStyle {
  defaultStyle(
    id: 'default',
    label: 'Default',
    subtitle: 'Basic UI',
  ),
  mixify(
    id: 'mixify',
    label: 'Mixify',
    subtitle: 'Immersive borderless deck',
  );

  const ClassicPlayerStyle({
    required this.id,
    required this.label,
    required this.subtitle,
  });

  final String id;
  final String label;
  final String subtitle;

  static ClassicPlayerStyle fromId(String? raw) {
    for (final style in ClassicPlayerStyle.values) {
      if (style.id == raw) return style;
    }
    return ClassicPlayerStyle.defaultStyle;
  }
}

/// Rotation speed presets for the Vinyl Deck turntable.
/// Defaults to [VinylDeckSpeed.drift] (6 RPM) for a calm, legible spin.
enum VinylDeckSpeed {
  drift(
    id: 'drift',
    shortLabel: '6',
    rpmLabel: '6 RPM',
    caption: 'Drift',
    rpm: 6.0,
  ),
  slow(
    id: 'slow',
    shortLabel: '10',
    rpmLabel: '10 RPM',
    caption: 'Slow',
    rpm: 10.0,
  ),
  classic(
    id: 'classic',
    shortLabel: '18',
    rpmLabel: '18 RPM',
    caption: 'Medium',
    rpm: 18.0,
  ),
  lp33(
    id: 'lp33',
    shortLabel: '33⅓',
    rpmLabel: '33⅓ RPM',
    caption: 'LP',
    rpm: 33.333,
  ),
  fast45(
    id: 'fast45',
    shortLabel: '45',
    rpmLabel: '45 RPM',
    caption: 'Single',
    rpm: 45.0,
  );

  const VinylDeckSpeed({
    required this.id,
    required this.shortLabel,
    required this.rpmLabel,
    required this.caption,
    required this.rpm,
  });

  final String id;
  final String shortLabel;
  final String rpmLabel;
  final String caption;
  final double rpm;

  double get revolutionsPerSecond => rpm / 60.0;

  VinylDeckSpeed get next {
    const all = VinylDeckSpeed.values;
    return all[(index + 1) % all.length];
  }

  static VinylDeckSpeed fromId(String? raw) {
    for (final speed in VinylDeckSpeed.values) {
      if (speed.id == raw) return speed;
    }
    return VinylDeckSpeed.drift;
  }
}

/// Selectable audiophile tonearm hardware finish & geometry for Vinyl Deck.
enum VinylTonearmStyle {
  brushedS(
    id: 'brushed_s',
    label: 'Silver S-Arm',
    caption: 'Brushed Chrome',
  ),
  carbonStraight(
    id: 'carbon_straight',
    label: 'Carbon Blade',
    caption: 'Matte Carbon',
  ),
  champagneStudio(
    id: 'champagne_studio',
    label: 'Gold J-Arm',
    caption: 'Vintage Brass',
  );

  const VinylTonearmStyle({
    required this.id,
    required this.label,
    required this.caption,
  });

  final String id;
  final String label;
  final String caption;

  static VinylTonearmStyle fromId(String? raw) {
    for (final style in VinylTonearmStyle.values) {
      if (style.id == raw) return style;
    }
    return VinylTonearmStyle.brushedS;
  }
}

/// Selectable 12" vinyl disc pressing designs for [MusicPlayerAppearance.vinylDeck].
///
/// Curated 6-edition collection: 180g Obsidian, Liquid Marble, 24K Gold,
/// Sunset Dream (Aesthetic), Deep Cosmos (Astrophile), and Sakura Twilight
/// (Anime picture-disc WebP).
enum VinylDiscDesign {
  obsidianMaster(
    id: 'obsidian_master',
    label: '180g Obsidian',
    shortLabel: 'Obsidian',
    caption: 'Virgin Black Wax',
    category: 'Classic',
  ),
  pearlWhite(
    id: 'pearl_white',
    label: 'Pure White',
    shortLabel: 'White',
    caption: '180g Ivory Pressing',
    category: 'Classic',
  ),
  liquidNebula(
    id: 'liquid_nebula',
    label: 'Liquid Marble',
    shortLabel: 'Marble',
    caption: 'Swirled Aura Wax',
    category: 'Collector',
  ),
  gold24k(
    id: 'gold_24k',
    label: '24K Master',
    shortLabel: '24K Gold',
    caption: 'Spun Gold Pressing',
    category: 'Collector',
  ),
  aestheticDream(
    id: 'aesthetic_dream',
    label: 'Sunset Dream',
    shortLabel: 'Aesthetic',
    caption: 'Pastel Celestial',
    category: 'Aesthetic',
  ),
  astrophileCosmos(
    id: 'astrophile_cosmos',
    label: 'Deep Cosmos',
    shortLabel: 'Astrophile',
    caption: 'Nebula & Orbits',
    category: 'Astrophile',
  ),
  animeSakura(
    id: 'anime_sakura',
    label: 'Sakura Twilight',
    shortLabel: 'Anime',
    caption: 'Kyoto Sakura Art',
    category: 'Anime',
    artworkAssetPath:
        'assets/illustrations/vinyl_designs/vinyl_anime_sakura.webp',
  ),
  neonGrooves(
    id: 'neon_grooves',
    label: 'Neon',
    shortLabel: 'Neon',
    caption: 'Crimson & Cyan Trails',
    category: 'Live',
  );

  const VinylDiscDesign({
    required this.id,
    required this.label,
    required this.shortLabel,
    required this.caption,
    required this.category,
    this.artworkAssetPath,
  });

  final String id;
  final String label;
  final String shortLabel;
  final String caption;
  final String category;
  final String? artworkAssetPath;

  bool get hasArtworkAsset => artworkAssetPath != null;

  static VinylDiscDesign fromId(String? raw) {
    for (final design in VinylDiscDesign.values) {
      if (design.id == raw) return design;
    }
    return VinylDiscDesign.obsidianMaster;
  }
}

/// Type of user-supplied custom media applied strictly to the outer vinyl ring
/// (never replacing the center album cover label).
enum VinylCustomMediaKind {
  none(id: 'none', label: 'None'),
  image(id: 'image', label: 'Image'),
  video(id: 'video', label: 'Video');

  const VinylCustomMediaKind({
    required this.id,
    required this.label,
  });

  final String id;
  final String label;

  static VinylCustomMediaKind fromId(String? raw) {
    for (final kind in VinylCustomMediaKind.values) {
      if (kind.id == raw) return kind;
    }
    return VinylCustomMediaKind.none;
  }
}

const List<String> kVinylCustomImageExtensions = <String>[
  'png',
  'jpg',
  'jpeg',
  'webp',
  'gif',
  'bmp',
];

const List<String> kVinylCustomVideoExtensions = <String>[
  'mp4',
  'mov',
  'm4v',
  'webm',
  'mkv',
];

/// Classifies a local file path or filename into a [VinylCustomMediaKind].
VinylCustomMediaKind classifyVinylCustomMediaKind(String filePath) {
  final trimmed = filePath.trim();
  if (trimmed.isEmpty) return VinylCustomMediaKind.none;
  final match = RegExp(r'\.([a-zA-Z0-9]+)$').firstMatch(trimmed);
  if (match == null) return VinylCustomMediaKind.none;
  final ext = match.group(1)!.toLowerCase();
  if (kVinylCustomImageExtensions.contains(ext)) {
    return VinylCustomMediaKind.image;
  }
  if (kVinylCustomVideoExtensions.contains(ext)) {
    return VinylCustomMediaKind.video;
  }
  return VinylCustomMediaKind.none;
}

/// Organic backlit silhouette forms for the Luma Aura music player appearance.
enum LumaAuraShape {
  lotus(
    id: 'lotus',
    label: 'Lotus',
    caption: 'Deep Focus',
  ),
  wave(
    id: 'wave',
    label: 'Wave',
    caption: 'Morning Flow',
  ),
  prism(
    id: 'prism',
    label: 'Prism',
    caption: 'Peak Release',
  ),
  auto(
    id: 'auto',
    label: 'Auto',
    caption: 'Shaped by track',
  );

  const LumaAuraShape({
    required this.id,
    required this.label,
    required this.caption,
  });

  final String id;
  final String label;
  final String caption;

  LumaAuraShape get next {
    const all = LumaAuraShape.values;
    return all[(index + 1) % all.length];
  }

  /// Resolves `auto` deterministically from a track seed into one of the three
  /// sculptural silhouettes (`lotus`, `wave`, or `prism`).
  LumaAuraShape resolveForSeed(String seed) {
    if (this != LumaAuraShape.auto) return this;
    const concrete = <LumaAuraShape>[
      LumaAuraShape.lotus,
      LumaAuraShape.wave,
      LumaAuraShape.prism,
    ];
    final hash = seed.codeUnits.fold<int>(0, (acc, code) => acc * 31 + code);
    return concrete[hash.abs() % concrete.length];
  }

  static LumaAuraShape fromId(String? raw) {
    for (final shape in LumaAuraShape.values) {
      if (shape.id == raw) return shape;
    }
    return LumaAuraShape.lotus;
  }
}

/// Surface polarity presets for the Luma Aura music player appearance.
enum LumaAuraPolarity {
  obsidian(
    id: 'obsidian',
    label: 'Obsidian',
    caption: 'Pure OLED dark aura',
  ),
  daylightSplit(
    id: 'daylight_split',
    label: 'Chroma Split',
    caption: 'Adaptive cover glass & obsidian dock',
  );

  const LumaAuraPolarity({
    required this.id,
    required this.label,
    required this.caption,
  });

  final String id;
  final String label;
  final String caption;

  LumaAuraPolarity get next => this == LumaAuraPolarity.obsidian
      ? LumaAuraPolarity.daylightSplit
      : LumaAuraPolarity.obsidian;

  static LumaAuraPolarity fromId(String? raw) {
    if (raw == 'chroma_split') return LumaAuraPolarity.daylightSplit;
    for (final polarity in LumaAuraPolarity.values) {
      if (polarity.id == raw) return polarity;
    }
    return LumaAuraPolarity.obsidian;
  }
}

/// Visual motion styles for Horizon's live Flash Lyrics stage.
enum HorizonFlashLyricsStyle {
  editorial(
    id: 'editorial',
    label: 'Editorial',
    caption: 'Ink wipe & flourish',
  ),
  nightcoreKinetic(
    id: 'nightcore_kinetic',
    label: 'Kinetic Pop',
    caption: 'Bold two-tier motion',
  );

  const HorizonFlashLyricsStyle({
    required this.id,
    required this.label,
    required this.caption,
  });

  final String id;
  final String label;
  final String caption;

  static HorizonFlashLyricsStyle fromId(String? raw) {
    for (final style in HorizonFlashLyricsStyle.values) {
      if (style.id == raw) return style;
    }
    return HorizonFlashLyricsStyle.editorial;
  }
}

/// Cover and background fade transition styles for the Horizon music player.
enum HorizonCoverTransitionStyle {
  normalFade(
    id: 'normal_fade',
    label: 'Normal Fade',
    caption: 'Classic paper & ink mist',
  ),
  liquidGlass(
    id: 'liquid_glass',
    label: 'Liquid Glass',
    caption: 'Refractive frosted dissolve',
  );

  const HorizonCoverTransitionStyle({
    required this.id,
    required this.label,
    required this.caption,
  });

  final String id;
  final String label;
  final String caption;

  HorizonCoverTransitionStyle get next =>
      this == HorizonCoverTransitionStyle.normalFade
          ? HorizonCoverTransitionStyle.liquidGlass
          : HorizonCoverTransitionStyle.normalFade;

  static HorizonCoverTransitionStyle fromId(String? raw) {
    for (final style in HorizonCoverTransitionStyle.values) {
      if (style.id == raw) return style;
    }
    return HorizonCoverTransitionStyle.liquidGlass;
  }
}

/// Standalone background canvas presets for [MusicPlayerAppearance.vinylDeck].
enum VinylDeckBackgroundStyle {
  darkroom(
    id: 'darkroom',
    label: 'Darkroom',
    caption: 'Deep obsidian darkroom canvas',
    blurSigma: 0,
    topAlpha: 0,
    bodyAlpha: 0,
    bottomAlpha: 0,
    borderAlpha: 0,
    specularAlpha: 0,
    borderWidth: 0,
    canvasScrimAlpha: 0,
  ),
  clearGlass(
    id: 'clear_glass',
    label: 'Clear',
    caption: 'Crisp sheer glass over living cover',
    blurSigma: 3.0,
    topAlpha: 16,
    bodyAlpha: 20,
    bottomAlpha: 6,
    borderAlpha: 56,
    specularAlpha: 18,
    borderWidth: 0.95,
    canvasScrimAlpha: 118,
  ),
  frostedGlass(
    id: 'frosted_glass',
    label: 'Frosted',
    caption: 'Lush blurred glass over living cover',
    blurSigma: 28.0,
    topAlpha: 44,
    bodyAlpha: 96,
    bottomAlpha: 24,
    borderAlpha: 84,
    specularAlpha: 38,
    borderWidth: 1.1,
    canvasScrimAlpha: 88,
  );

  const VinylDeckBackgroundStyle({
    required this.id,
    required this.label,
    required this.caption,
    required this.blurSigma,
    required this.topAlpha,
    required this.bodyAlpha,
    required this.bottomAlpha,
    required this.borderAlpha,
    required this.specularAlpha,
    required this.borderWidth,
    required this.canvasScrimAlpha,
  });

  final String id;
  final String label;
  final String caption;
  final double blurSigma;
  final int topAlpha;
  final int bodyAlpha;
  final int bottomAlpha;
  final int borderAlpha;
  final int specularAlpha;
  final double borderWidth;
  final int canvasScrimAlpha;

  bool get isGlass => blurSigma > 0;

  static VinylDeckBackgroundStyle fromId(String? raw) {
    for (final style in VinylDeckBackgroundStyle.values) {
      if (style.id == raw) return style;
    }
    return VinylDeckBackgroundStyle.frostedGlass;
  }
}

/// Liquid glass backdrop finish for the Card Stack music player.
enum CardStackGlassStyle {
  clear(
    id: 'clear',
    label: 'Clear',
    caption: 'Crisp sheer glass over cover art',
  ),
  frosted(
    id: 'frosted',
    label: 'Frosted',
    caption: 'Lush blurred glass over cover art',
  ),
  mesh(
    id: 'mesh',
    label: 'Mesh',
    caption: 'Living cover color mesh gradient',
  );

  const CardStackGlassStyle({
    required this.id,
    required this.label,
    required this.caption,
  });

  final String id;
  final String label;
  final String caption;

  static CardStackGlassStyle fromId(String? raw) {
    for (final style in CardStackGlassStyle.values) {
      if (style.id == raw) return style;
    }
    return CardStackGlassStyle.frosted;
  }
}

/// Selectable cover motion choreography for the Card Stack music player.
enum CardStackCoverAnimation {
  off(
    id: 'off',
    label: 'Off',
    caption: 'Still framed cover',
  ),
  breathe(
    id: 'breathe',
    label: 'Breathe',
    caption: 'Rhythmic scale pulse',
  ),
  float(
    id: 'float',
    label: 'Float',
    caption: 'Gentle vertical drift',
  ),
  tilt(
    id: 'tilt',
    label: 'Tilt',
    caption: 'Subtle 3D perspective sway',
  );

  const CardStackCoverAnimation({
    required this.id,
    required this.label,
    required this.caption,
  });

  final String id;
  final String label;
  final String caption;

  static CardStackCoverAnimation fromId(String? raw) {
    for (final anim in CardStackCoverAnimation.values) {
      if (anim.id == raw) return anim;
    }
    return CardStackCoverAnimation.breathe;
  }
}
