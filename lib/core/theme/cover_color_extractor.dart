import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart';
import 'package:material_color_utilities/material_color_utilities.dart';
import 'package:material_ui/material_ui.dart';

import '../models/artwork_url_resolver.dart';
import '../models/media_track.dart';

/// Calibrated dark & light atmospheric backdrop colors extracted from album art.
/// Lightness and saturation are bounded so pearl-white typography and the
/// `#DDB7F9` Soft Wordmark Lilac CTA retain calm, crisp contrast across covers.
class CoverAtmosphere {
  const CoverAtmosphere({
    required this.darkTop,
    required this.darkMid,
    required this.darkBottom,
    required this.glowColor,
    required this.lightTop,
    required this.lightBottom,
    this.isDefault = false,
  });

  /// Default calm charcoal-obsidian fallback matching the Skift wordmark theme.
  static const CoverAtmosphere defaultObsidian = CoverAtmosphere(
    darkTop: Color(0xFF1E1B24),
    darkMid: Color(0xFF141219),
    darkBottom: Color(0xFF0C0B0F),
    glowColor: Color(0xFF2C2636),
    lightTop: Color(0xFFEFEBF4),
    lightBottom: Color(0xFFF7F5F9),
    isDefault: true,
  );

  final Color darkTop;
  final Color darkMid;
  final Color darkBottom;
  final Color glowColor;
  final Color lightTop;
  final Color lightBottom;
  final bool isDefault;

  /// Worst-case HCT background tone behind Mixify controls after the
  /// contrast-clamped bottom scrim is applied (even over a 100% white cover).
  static const double _kWorstCaseScrimTone = 22.0;

  /// Computes WCAG 2.1 contrast ratio between two opaque colors (always >= 1.0).
  static double wcagContrastRatio(Color a, Color b) {
    final la = a.computeLuminance();
    final lb = b.computeLuminance();
    final lighter = math.max(la, lb);
    final darker = math.min(la, lb);
    return (lighter + 0.05) / (darker + 0.05);
  }

  /// Derives the HCT/Material You (`SchemeTonalSpot`) high-contrast button,
  /// metadata, and scrim palette for this cover atmosphere.
  CoverButtonPalette toButtonPalette() {
    final rawHct = Hct.fromInt(glowColor.toARGB32());
    final isNearGray = rawHct.chroma < 10.0;
    final sourceHct =
        isNearGray ? rawHct : DislikeAnalyzer.fixIfDisliked(rawHct);
    final scheme = SchemeTonalSpot(
      sourceColorHct: sourceHct,
      isDark: true,
      contrastLevel: 0.25,
    );

    final baseHue = scheme.primaryPalette.hue;
    // Gently moderate harsh chartreuse/yellow-green (~90°..135° in HCT) so it
    // stays rich and refined without neon glare.
    final ygWeight = (1.0 - (baseHue - 108.0).abs() / 32.0).clamp(0.0, 1.0);
    final accentHue = (baseHue + 10.0 * ygWeight) % 360.0;

    final accentChroma = isNearGray
        ? 4.0
        : (sourceHct.chroma.clamp(40.0, 60.0) - 12.0 * ygWeight)
            .clamp(34.0, 58.0);

    // Clamp accent & hero ink luminance against worst-case scrim tone so
    // warm orange/tan/gold controls never disappear into a tan background.
    final minAccentTone = Contrast.lighterUnsafe(
      tone: _kWorstCaseScrimTone,
      ratio: 5.2,
    );
    final accentTone = isNearGray
        ? 84.0
        : math.max(minAccentTone, ygWeight > 0.2 ? 73.0 : 75.0);
    final accent = Color(Hct.from(accentHue, accentChroma, accentTone).toInt());

    final minInkTone = Contrast.lighterUnsafe(
      tone: _kWorstCaseScrimTone,
      ratio: 6.2,
    );
    final inkTone = isNearGray
        ? 90.0
        : math.max(minInkTone, ygWeight > 0.2 ? 77.0 : 79.0);
    final ink = Color(
      Hct.from(
        accentHue,
        isNearGray ? 4.0 : (accentChroma * 0.92).clamp(32.0, 54.0),
        inkTone,
      ).toInt(),
    );

    // Light-surface variant for light-mode Classic Default.
    final accentLight = Color(
      Hct.from(
        accentHue,
        isNearGray ? 4.0 : accentChroma.clamp(36.0, 54.0),
        isNearGray ? 30.0 : 38.0,
      ).toInt(),
    );

    final onAccent = Color(
      Hct.from(accentHue, isNearGray ? 4.0 : 18.0, 10.0).toInt(),
    );
    const onAccentLight = Color(0xFFF7F8FA);

    // Crisp high-contrast onSurface primary text (song title) — Tone 96.
    final primaryText = Color(scheme.neutralPalette.get(96));

    // Guaranteed >= 5.8:1 secondary metadata (artist, 3:33 duration, audio badge).
    final minSecTone = Contrast.lighterUnsafe(
      tone: _kWorstCaseScrimTone,
      ratio: 5.8,
    );
    final secondaryText = Color(
      Hct.from(
        accentHue,
        isNearGray ? 3.0 : 14.0,
        math.max(minSecTone, 85.0),
      ).toInt(),
    );

    // High-contrast cover-harmonized bottom bar & inactive control icons.
    final mutedInk = Color(
      Hct.from(
        accentHue,
        isNearGray ? 4.0 : 22.0,
        math.max(minSecTone, 82.0),
      ).toInt(),
    );

    // Grounded dark-mid cover surface for quality badge, queue pill, and tracks.
    final surface = Color(
      Hct.from(accentHue, isNearGray ? 4.0 : 26.0, 38.0).toInt(),
    );

    // Rich deep atmospheric background scrim (never washed-out grey or white).
    final scrimBottom =
        Color.lerp(darkBottom, const Color(0xFF09090D), 0.30)!;

    return CoverButtonPalette(
      accent: accent,
      accentLight: accentLight,
      onAccent: onAccent,
      onAccentLight: onAccentLight,
      ink: ink,
      mutedInk: mutedInk,
      surface: surface,
      primaryText: primaryText,
      secondaryText: secondaryText,
      scrimBottom: scrimBottom,
    );
  }

  Color get calmButtonAccent => toButtonPalette().accent;
  Color get calmButtonAccentLight => toButtonPalette().accentLight;
  Color get calmOnButtonAccent => toButtonPalette().onAccent;
  Color get calmOnButtonAccentLight => toButtonPalette().onAccentLight;
  Color get calmButtonInk => toButtonPalette().ink;
  Color get calmButtonMutedInk => toButtonPalette().mutedInk;
  Color get calmButtonSurface => toButtonPalette().surface;

  /// Derives a rich HCT / `SchemeTonalSpot` atmospheric palette from [seedColor].
  factory CoverAtmosphere.fromSeedColor(Color seedColor) {
    final rawHct = Hct.fromInt(seedColor.toARGB32());
    final isNearGray = rawHct.chroma < 10.0;
    final sourceHct =
        isNearGray ? rawHct : DislikeAnalyzer.fixIfDisliked(rawHct);
    final scheme = SchemeTonalSpot(
      sourceColorHct: sourceHct,
      isDark: true,
      contrastLevel: 0.25,
    );
    final hue = scheme.primaryPalette.hue;

    final darkTop = Color(
      Hct.from(
        hue,
        isNearGray ? 5.0 : rawHct.chroma.clamp(18.0, 34.0),
        isNearGray ? 14.0 : 18.0,
      ).toInt(),
    );
    final darkMid = Color(
      Hct.from(
        hue,
        isNearGray ? 4.0 : rawHct.chroma.clamp(16.0, 30.0),
        11.0,
      ).toInt(),
    );
    final deepDominant = Color(
      Hct.from(
        hue,
        isNearGray ? 4.0 : rawHct.chroma.clamp(18.0, 34.0),
        10.0,
      ).toInt(),
    );
    final darkBottom =
        Color.lerp(deepDominant, const Color(0xFF08080C), 0.28)!;
    final glowColor = Color(
      Hct.from(
        hue,
        isNearGray ? 6.0 : rawHct.chroma.clamp(32.0, 58.0),
        isNearGray ? 24.0 : 38.0,
      ).toInt(),
    );
    final lightTop = Color(
      Hct.from(hue, isNearGray ? 4.0 : rawHct.chroma.clamp(10.0, 22.0), 87.0)
          .toInt(),
    );
    final lightBottom = Color(
      Hct.from(hue, isNearGray ? 3.0 : rawHct.chroma.clamp(6.0, 14.0), 95.0)
          .toInt(),
    );

    return CoverAtmosphere(
      darkTop: darkTop,
      darkMid: darkMid,
      darkBottom: darkBottom,
      glowColor: glowColor,
      lightTop: lightTop,
      lightBottom: lightBottom,
    );
  }

  /// Smart HCT pixel extractor using Material Color Utilities [Score.score]:
  /// rejects raw white/bright edge pixels, dead blacks, and washed-out greys
  /// so album artwork always yields a rich dominant seed color.
  static CoverAtmosphere fromRgbaBytes(Uint8List rgba) {
    if (rgba.length < 4) return defaultObsidian;

    final colorCounts = <int, int>{};
    var neutralWeight = 0;
    var neutralR = 0;
    var neutralG = 0;
    var neutralB = 0;

    for (var i = 0; i + 3 < rgba.length; i += 4) {
      final a = rgba[i + 3];
      if (a < 180) continue;

      final r = rgba[i];
      final g = rgba[i + 1];
      final b = rgba[i + 2];

      // Never sample blown-out white/bright edge pixels or dead black borders.
      final maxC = math.max(r, math.max(g, b));
      final minC = math.min(r, math.min(g, b));
      if (minC > 228 || maxC < 16) continue;

      neutralWeight++;
      neutralR += r;
      neutralG += g;
      neutralB += b;

      // Quantize to 5-bit per channel buckets for fast synchronous HCT scoring.
      final qr = (r & 0xF8) | 0x04;
      final qg = (g & 0xF8) | 0x04;
      final qb = (b & 0xF8) | 0x04;
      final argb = 0xFF000000 | (qr << 16) | (qg << 8) | qb;
      colorCounts[argb] = (colorCounts[argb] ?? 0) + 1;
    }

    if (colorCounts.isNotEmpty) {
      const sentinelFallback = 0xFF1E1B24;
      final ranked = Score.score(
        colorCounts,
        desired: 4,
        fallbackColorARGB: sentinelFallback,
        filter: true,
      );
      if (ranked.isNotEmpty && ranked.first != sentinelFallback) {
        return CoverAtmosphere.fromSeedColor(Color(ranked.first));
      }
    }

    if (neutralWeight > 0) {
      final avg = Color.fromARGB(
        255,
        (neutralR ~/ neutralWeight).clamp(0, 255),
        (neutralG ~/ neutralWeight).clamp(0, 255),
        (neutralB ~/ neutralWeight).clamp(0, 255),
      );
      return CoverAtmosphere.fromSeedColor(avg);
    }

    return defaultObsidian;
  }

  /// Extracts up to [maxCount] distinct [CoverAtmosphere] candidates ranked by
  /// visual weight in [rgba] so users can pick an alternate cover hue when
  /// album art contains multiple strong colors.
  static List<CoverAtmosphere> paletteCandidatesFromRgbaBytes(
    Uint8List rgba, {
    int maxCount = 5,
  }) {
    if (rgba.length < 4 || maxCount <= 0) return const [];

    const hueBins = 12;
    final binWeight = List<double>.filled(hueBins, 0);
    final binR = List<double>.filled(hueBins, 0);
    final binG = List<double>.filled(hueBins, 0);
    final binB = List<double>.filled(hueBins, 0);

    var fallbackWeight = 0.0;
    var fallbackR = 0.0;
    var fallbackG = 0.0;
    var fallbackB = 0.0;

    for (var i = 0; i + 3 < rgba.length; i += 4) {
      final a = rgba[i + 3];
      if (a < 180) continue;

      final r = rgba[i];
      final g = rgba[i + 1];
      final b = rgba[i + 2];

      final rf = r / 255.0;
      final gf = g / 255.0;
      final bf = b / 255.0;

      final maxC = math.max(rf, math.max(gf, bf));
      final minC = math.min(rf, math.min(gf, bf));
      final delta = maxC - minC;
      final lightness = (maxC + minC) * 0.5;
      final sat = delta == 0
          ? 0.0
          : delta / (1.0 - (2.0 * lightness - 1.0).abs()).clamp(0.001, 1.0);

      if (lightness > 0.06 && lightness < 0.92) {
        fallbackWeight += 1.0;
        fallbackR += r;
        fallbackG += g;
        fallbackB += b;
      }

      if (lightness < 0.09 || lightness > 0.90 || sat < 0.12) continue;

      double hue;
      if (delta == 0) {
        hue = 0;
      } else if (maxC == rf) {
        hue = 60.0 * (((gf - bf) / delta) % 6.0);
      } else if (maxC == gf) {
        hue = 60.0 * (((bf - rf) / delta) + 2.0);
      } else {
        hue = 60.0 * (((rf - gf) / delta) + 4.0);
      }
      if (hue < 0) hue += 360.0;

      final bin = ((hue / 30.0).floor()) % hueBins;
      final midToneBonus =
          1.0 - ((lightness - 0.46).abs() * 1.15).clamp(0.0, 0.7);
      final w = (0.25 + math.pow(sat, 1.35)) * midToneBonus;

      binWeight[bin] += w;
      binR[bin] += r * w;
      binG[bin] += g * w;
      binB[bin] += b * w;
    }

    final ranked = <int>[
      for (var b = 0; b < hueBins; b++)
        if (binWeight[b] > 0.5) b,
    ]..sort((a, b) => binWeight[b].compareTo(binWeight[a]));

    final picked = <CoverAtmosphere>[];
    final pickedHues = <double>[];

    for (final bin in ranked) {
      final w = binWeight[bin];
      final color = Color.fromARGB(
        255,
        (binR[bin] / w).round().clamp(0, 255),
        (binG[bin] / w).round().clamp(0, 255),
        (binB[bin] / w).round().clamp(0, 255),
      );
      final hue = HSLColor.fromColor(color).hue;
      final tooClose = pickedHues.any((prev) {
        final diff = (prev - hue).abs();
        return math.min(diff, 360.0 - diff) < 26.0;
      });
      if (tooClose) continue;
      pickedHues.add(hue);
      picked.add(CoverAtmosphere.fromSeedColor(color));
      if (picked.length >= maxCount) break;
    }

    if (picked.isEmpty && fallbackWeight > 0) {
      final color = Color.fromARGB(
        255,
        (fallbackR / fallbackWeight).round().clamp(0, 255),
        (fallbackG / fallbackWeight).round().clamp(0, 255),
        (fallbackB / fallbackWeight).round().clamp(0, 255),
      );
      picked.add(CoverAtmosphere.fromSeedColor(color));
    }

    return picked;
  }
}

/// Immutable snapshot of calibrated calm button & scrim colors for a track,
/// designed for direct frame-by-frame `Color.lerp` along `morphProgress`.
class CoverButtonPalette {
  const CoverButtonPalette({
    required this.accent,
    required this.accentLight,
    required this.onAccent,
    required this.onAccentLight,
    required this.ink,
    required this.mutedInk,
    required this.surface,
    required this.primaryText,
    required this.secondaryText,
    required this.scrimBottom,
  });

  static final CoverButtonPalette defaultObsidian =
      CoverAtmosphere.defaultObsidian.toButtonPalette();

  final Color accent;
  final Color accentLight;
  final Color onAccent;
  final Color onAccentLight;
  final Color ink;
  final Color mutedInk;
  final Color surface;
  final Color primaryText;
  final Color secondaryText;
  final Color scrimBottom;

  static CoverButtonPalette lerp(
    CoverButtonPalette a,
    CoverButtonPalette b,
    double t,
  ) {
    final clamped = t.clamp(0.0, 1.0);
    if (clamped <= 0.0) return a;
    if (clamped >= 1.0) return b;
    return CoverButtonPalette(
      accent: Color.lerp(a.accent, b.accent, clamped)!,
      accentLight: Color.lerp(a.accentLight, b.accentLight, clamped)!,
      onAccent: Color.lerp(a.onAccent, b.onAccent, clamped)!,
      onAccentLight: Color.lerp(a.onAccentLight, b.onAccentLight, clamped)!,
      ink: Color.lerp(a.ink, b.ink, clamped)!,
      mutedInk: Color.lerp(a.mutedInk, b.mutedInk, clamped)!,
      surface: Color.lerp(a.surface, b.surface, clamped)!,
      primaryText: Color.lerp(a.primaryText, b.primaryText, clamped)!,
      secondaryText: Color.lerp(a.secondaryText, b.secondaryText, clamped)!,
      scrimBottom: Color.lerp(a.scrimBottom, b.scrimBottom, clamped)!,
    );
  }
}

/// Decodes and caches adaptive [CoverAtmosphere] palettes from local cover files
/// or remote album artwork URLs via a tiny 24x24 thumbnail read.
class CoverColorExtractor {
  CoverColorExtractor._();

  static const int _maxCacheEntries = 64;
  static final Map<String, CoverAtmosphere> _cache = {};
  static final Map<String, List<CoverAtmosphere>> _paletteCache = {};

  static String cacheKeyFor(MediaTrack track) {
    final local = track.localCoverPath.trim();
    if (local.isNotEmpty) return 'file:$local';
    final url = track.artworkUrl.trim();
    if (url.isNotEmpty) return 'url:$url';
    return '';
  }

  static CoverAtmosphere? peekCached(MediaTrack track) {
    final key = cacheKeyFor(track);
    if (key.isEmpty) return null;
    return _cache[key];
  }

  @visibleForTesting
  static void debugSeedCache(MediaTrack track, CoverAtmosphere atmosphere) {
    final key = cacheKeyFor(track);
    if (key.isNotEmpty) _cache[key] = atmosphere;
  }

  static List<CoverAtmosphere>? peekPaletteCandidates(MediaTrack track) {
    final key = cacheKeyFor(track);
    if (key.isEmpty) return null;
    return _paletteCache[key];
  }

  static Future<List<CoverAtmosphere>> resolvePaletteCandidates(
    MediaTrack track, {
    int maxCount = 5,
  }) async {
    final key = cacheKeyFor(track);
    if (key.isEmpty) return const [];

    final cached = _paletteCache[key];
    if (cached != null) return cached;

    final providers = _providersFor(track);
    if (providers.isEmpty) return const [];

    for (final provider in providers) {
      try {
        final resized = ResizeImage(provider, width: 32, height: 32);
        final rgba = await _extractRgba(resized);
        if (rgba == null || rgba.isEmpty) continue;
        final candidates = CoverAtmosphere.paletteCandidatesFromRgbaBytes(
          rgba,
          maxCount: maxCount,
        );
        if (candidates.isEmpty) continue;
        if (_paletteCache.length >= _maxCacheEntries) {
          _paletteCache.remove(_paletteCache.keys.first);
        }
        _paletteCache[key] = candidates;
        if (!_cache.containsKey(key)) {
          if (_cache.length >= _maxCacheEntries) {
            _cache.remove(_cache.keys.first);
          }
          _cache[key] = candidates.first;
        }
        return candidates;
      } catch (_) {
        continue;
      }
    }
    return const [];
  }

  static Future<CoverAtmosphere> resolve(MediaTrack track) async {
    final key = cacheKeyFor(track);
    if (key.isEmpty) return CoverAtmosphere.defaultObsidian;

    final cached = _cache[key];
    if (cached != null) return cached;

    final providers = _providersFor(track);
    if (providers.isEmpty) return CoverAtmosphere.defaultObsidian;

    for (final provider in providers) {
      try {
        final resized = ResizeImage(provider, width: 24, height: 24);
        final rgba = await _extractRgba(resized);
        if (rgba == null || rgba.isEmpty) continue;
        final result = CoverAtmosphere.fromRgbaBytes(rgba);
        if (_cache.length >= _maxCacheEntries) {
          _cache.remove(_cache.keys.first);
        }
        _cache[key] = result;
        return result;
      } catch (_) {
        continue;
      }
    }
    return CoverAtmosphere.defaultObsidian;
  }

  static List<ImageProvider> _providersFor(MediaTrack track) {
    final providers = <ImageProvider>[];
    if (!kIsWeb) {
      final candidate = track.localCoverPath.trim().isNotEmpty
          ? track.localCoverPath.trim()
          : track.artworkUrl.trim();
      if (candidate.isNotEmpty &&
          !candidate.startsWith('http://') &&
          !candidate.startsWith('https://')) {
        var path = candidate;
        if (path.startsWith('file://')) {
          try {
            path = Uri.parse(path).toFilePath();
          } catch (_) {
            path = path.replaceFirst('file://', '');
          }
        }
        final file = File(path);
        if (file.existsSync()) providers.add(FileImage(file));
      }
    }

    final url = track.artworkUrl.trim();
    if (url.startsWith('http://') ||
        url.startsWith('https://') ||
        url.startsWith('//')) {
      for (final candidateUrl in ArtworkUrlResolver.candidatesFor(url)) {
        providers.add(CachedNetworkImageProvider(candidateUrl));
      }
    }
    return providers;
  }

  /// Resolves the same local/remote artwork as the palette, preserving aspect
  /// ratio for a background image. The caller owns the returned frame.
  static Future<ImageInfo?> loadCoverFrame(MediaTrack track, int size) async {
    for (final provider in _providersFor(track)) {
      final frame = await _firstFrame(ResizeImage(
        provider,
        width: size,
        height: size,
        policy: ResizeImagePolicy.fit,
      ));
      if (frame != null) return frame;
    }
    return null;
  }

  static Future<ImageInfo?> _firstFrame(ImageProvider provider) {
    final completer = Completer<ImageInfo?>();
    final stream = provider.resolve(const ImageConfiguration(size: Size(24, 24)));
    late final ImageStreamListener listener;

    listener = ImageStreamListener(
      (ImageInfo info, bool _) {
        if (!completer.isCompleted) {
          completer.complete(info);
        } else {
          info.dispose();
        }
        stream.removeListener(listener);
      },
      onError: (_, __) {
        if (!completer.isCompleted) {
          completer.complete(null);
        }
        stream.removeListener(listener);
      },
    );

    stream.addListener(listener);

    return completer.future.timeout(
      const Duration(seconds: 4),
      onTimeout: () {
        stream.removeListener(listener);
        return null;
      },
    );
  }

  static Future<Uint8List?> _extractRgba(ImageProvider provider) async {
    final info = await _firstFrame(provider);
    if (info == null) return null;
    try {
      final byteData = await info.image.toByteData(
        format: ui.ImageByteFormat.rawRgba,
      );
      return byteData?.buffer.asUint8List();
    } finally {
      info.dispose();
    }
  }
}
