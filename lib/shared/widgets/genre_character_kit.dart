import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/skift_theme.dart';
import 'genre_character_svgs.dart';
import 'tyfs_icons.dart';

/// Curated metadata and hand-matched color system for each bundled editorial
/// vector illustration in `assets/illustrations/genre_characters/`.
class GenreCharacterSpec {
  const GenreCharacterSpec({
    required this.id,
    required this.indexLabel,
    required this.label,
    required this.tagline,
    required this.personaTitle,
    required this.searchQuery,
    required this.assetPath,
    required this.gradientStart,
    required this.gradientEnd,
    required this.glowColor,
    required this.keywords,
    this.characterRightOffset = -8,
    this.characterTopOverflow = -18,
    this.characterScale = 1.0,
  });

  final String id;
  final String indexLabel;
  final String label;
  final String tagline;
  final String personaTitle;
  final String searchQuery;
  final String assetPath;
  final Color gradientStart;
  final Color gradientEnd;
  final Color glowColor;
  final List<String> keywords;
  final double characterRightOffset;
  final double characterTopOverflow;
  final double characterScale;
}

/// Wide 2x1 editorial pairing of two complementary genre character SVGs.
class GenreCharacterDuoSpec {
  const GenreCharacterDuoSpec({
    required this.id,
    required this.eyebrow,
    required this.title,
    required this.subtitle,
    required this.searchQuery,
    required this.primary,
    required this.secondary,
    required this.gradientStart,
    required this.gradientEnd,
    required this.glowColor,
  });

  final String id;
  final String eyebrow;
  final String title;
  final String subtitle;
  final String searchQuery;
  final GenreCharacterSpec primary;
  final GenreCharacterSpec secondary;
  final Color gradientStart;
  final Color gradientEnd;
  final Color glowColor;
}

/// Central catalog of all 10 genre character illustrations + smart matching
/// against genres, YouTube Music mood chips, and `UserTasteProfile` signals.
class GenreCharacterCatalog {
  const GenreCharacterCatalog._();

  static const GenreCharacterSpec hipHop = GenreCharacterSpec(
    id: 'hiphop',
    indexLabel: '01',
    label: 'Hip-Hop',
    tagline: 'Beats, rap & hip-hop',
    personaTitle: 'Hip-Hop Head',
    searchQuery: 'hip hop rap hits',
    assetPath: 'assets/illustrations/genre_characters/01_hiphop.svg',
    gradientStart: Color(0xFF28206B),
    gradientEnd: Color(0xFF0E6B53),
    glowColor: Color(0xFF7B6FFF),
    keywords: [
      'hip-hop',
      'hip hop',
      'hiphop',
      'rap',
      'trap',
      'drill',
      'boom bap',
      'r&b',
      'rnb',
      'phonk',
      'workout',
    ],
    characterRightOffset: -10,
    characterTopOverflow: -20,
    characterScale: 1.04,
  );

  static const GenreCharacterSpec forroAccordion = GenreCharacterSpec(
    id: 'forro_accordion',
    indexLabel: '02',
    label: 'Forró',
    tagline: 'Accordion & warm dance',
    personaTitle: 'Forró Fan',
    searchQuery: 'forro brasil classics',
    assetPath: 'assets/illustrations/genre_characters/02_forro_accordion.svg',
    gradientStart: Color(0xFF1A2980),
    gradientEnd: Color(0xFFB55D06),
    glowColor: Color(0xFFFFB703),
    keywords: ['forro', 'forró', 'accordion', 'sanfona', 'sertanejo', 'latin'],
    characterRightOffset: -8,
    characterTopOverflow: -18,
  );

  static const GenreCharacterSpec forroTriangle = GenreCharacterSpec(
    id: 'forro_triangle',
    indexLabel: '03',
    label: 'Rhythm',
    tagline: 'Upbeat Latin percussion',
    personaTitle: 'Rhythm Lover',
    searchQuery: 'forro pe de serra',
    assetPath: 'assets/illustrations/genre_characters/03_forro_triangle.svg',
    gradientStart: Color(0xFF7D1119),
    gradientEnd: Color(0xFF27389E),
    glowColor: Color(0xFFFFD166),
    keywords: ['triangle', 'percussion', 'samba', 'pagode', 'mpb', 'bossa'],
    characterRightOffset: -8,
    characterTopOverflow: -18,
  );

  static const GenreCharacterSpec classicalViolin = GenreCharacterSpec(
    id: 'classical',
    indexLabel: '04',
    label: 'Classical',
    tagline: 'Strings, piano & focus',
    personaTitle: 'Classical Listener',
    searchQuery: 'classical violin orchestral',
    assetPath: 'assets/illustrations/genre_characters/04_classical_violin.svg',
    gradientStart: Color(0xFF5D111B),
    gradientEnd: Color(0xFF0A4F3C),
    glowColor: Color(0xFF34F59E),
    keywords: [
      'classical',
      'violin',
      'orchestra',
      'piano',
      'ambient',
      'focus',
      'study',
      'sleep',
      'instrumental',
      'soundtrack',
      'ost',
    ],
    characterRightOffset: -8,
    characterTopOverflow: -18,
  );

  static const GenreCharacterSpec edmDj = GenreCharacterSpec(
    id: 'edm',
    indexLabel: '05',
    label: 'EDM & Club',
    tagline: 'Dance, house & electronic',
    personaTitle: 'Electronic Listener',
    searchQuery: 'electronic edm dance hits',
    assetPath: 'assets/illustrations/genre_characters/05_edm_dj.svg',
    gradientStart: Color(0xFF15258E),
    gradientEnd: Color(0xFF8C1427),
    glowColor: Color(0xFF3BF5D6),
    keywords: [
      'edm',
      'electronic',
      'house',
      'techno',
      'trance',
      'dubstep',
      'dnb',
      'drum and bass',
      'synth',
      'dance',
      'club',
      'energize',
      'party',
      'hyperpop',
      'nightcore',
    ],
    characterRightOffset: -10,
    characterTopOverflow: -18,
    characterScale: 1.02,
  );

  static const GenreCharacterSpec bluesBass = GenreCharacterSpec(
    id: 'blues_bass',
    indexLabel: '06',
    label: 'Soul Bass',
    tagline: 'Warm soul & smooth bass',
    personaTitle: 'Soul & Blues Fan',
    searchQuery: 'blues soul bass groove',
    assetPath: 'assets/illustrations/genre_characters/06_blues_bass.svg',
    gradientStart: Color(0xFF161D6F),
    gradientEnd: Color(0xFF8C255A),
    glowColor: Color(0xFFFF8AC2),
    keywords: ['blues', 'bass', 'soul', 'neo-soul', 'groove', 'motown'],
    characterRightOffset: -8,
    characterTopOverflow: -18,
  );

  static const GenreCharacterSpec bluesSax = GenreCharacterSpec(
    id: 'blues_sax',
    indexLabel: '07',
    label: 'Jazz & Sax',
    tagline: 'Smooth jazz & chill vibes',
    personaTitle: 'Late-Night Jazz Fan',
    searchQuery: 'modern jazz blues sax chill',
    assetPath: 'assets/illustrations/genre_characters/07_blues_sax.svg',
    gradientStart: Color(0xFF10196B),
    gradientEnd: Color(0xFF146356),
    glowColor: Color(0xFFFFE873),
    keywords: [
      'jazz',
      'sax',
      'lofi',
      'lo-fi',
      'chill',
      'relax',
      'sad',
      'romance',
      'late night',
      'commute',
      'acoustic',
    ],
    characterRightOffset: -8,
    characterTopOverflow: -18,
  );

  static const GenreCharacterSpec popSinger = GenreCharacterSpec(
    id: 'pop',
    indexLabel: '08',
    label: 'Pop',
    tagline: 'Chart hits & vocals',
    personaTitle: 'Pop Enthusiast',
    searchQuery: 'top pop hits 2026',
    assetPath: 'assets/illustrations/genre_characters/08_pop_singer.svg',
    gradientStart: Color(0xFF1C30A8),
    gradientEnd: Color(0xFF107B66),
    glowColor: Color(0xFF9EF7D2),
    keywords: [
      'pop',
      'k-pop',
      'kpop',
      'j-pop',
      'jpop',
      'city pop',
      'opm',
      'indie',
      'feel good',
      'hits',
      'chart',
      'vocal',
    ],
    characterRightOffset: -8,
    characterTopOverflow: -19,
    characterScale: 1.02,
  );

  static const GenreCharacterSpec brazilianFunk = GenreCharacterSpec(
    id: 'brazilian_funk',
    indexLabel: '09',
    label: 'Baile Funk',
    tagline: 'Brazilian funk & bass',
    personaTitle: 'Funk & Dance Fan',
    searchQuery: 'brazilian funk phonk hits',
    assetPath: 'assets/illustrations/genre_characters/09_brazilian_funk.svg',
    gradientStart: Color(0xFF0E6C5E),
    gradientEnd: Color(0xFFB36B06),
    glowColor: Color(0xFFFFE473),
    keywords: [
      'funk',
      'brazilian funk',
      'baile',
      'carioca',
      'afrobeats',
      'reggaeton',
      'dancehall',
    ],
    characterRightOffset: -8,
    characterTopOverflow: -18,
  );

  static const GenreCharacterSpec metalGuitar = GenreCharacterSpec(
    id: 'metal',
    indexLabel: '10',
    label: 'Rock & Metal',
    tagline: 'Guitars, rock & heavy riffs',
    personaTitle: 'Rock & Metal Fan',
    searchQuery: 'rock metal guitar hits',
    assetPath: 'assets/illustrations/genre_characters/10_metal_guitar.svg',
    gradientStart: Color(0xFF7A0D14),
    gradientEnd: Color(0xFF115E4E),
    glowColor: Color(0xFFFF47A3),
    keywords: [
      'metal',
      'rock',
      'punk',
      'grunge',
      'alt',
      'alternative',
      'guitar',
      'emo',
      'hardcore',
    ],
    characterRightOffset: -10,
    characterTopOverflow: -18,
    characterScale: 1.03,
  );

  static const List<GenreCharacterSpec> all = <GenreCharacterSpec>[
    hipHop,
    forroAccordion,
    forroTriangle,
    classicalViolin,
    edmDj,
    bluesBass,
    bluesSax,
    popSinger,
    brazilianFunk,
    metalGuitar,
  ];

  /// 6 headline solo characters for 2-column poster grids.
  static const List<GenreCharacterSpec> soloShowcase = <GenreCharacterSpec>[
    hipHop,
    edmDj,
    popSinger,
    brazilianFunk,
    metalGuitar,
    classicalViolin,
  ];

  /// 2 paired duo sessions showcasing the remaining 4 complementary characters.
  static const GenreCharacterDuoSpec forroSession = GenreCharacterDuoSpec(
    id: 'forro_session',
    eyebrow: 'DUO SESSION',
    title: 'Forró & Rhythm',
    subtitle: 'Classic accordion & upbeat percussion',
    searchQuery: 'forro brasil accordion groove',
    primary: forroAccordion,
    secondary: forroTriangle,
    gradientStart: Color(0xFF1D2C87),
    gradientEnd: Color(0xFF9F3E0D),
    glowColor: Color(0xFFFFC845),
  );

  static const GenreCharacterDuoSpec midnightBlues = GenreCharacterDuoSpec(
    id: 'midnight_blues',
    eyebrow: 'DUO SESSION',
    title: 'Midnight Blues & Jazz',
    subtitle: 'Smooth upright bass & late-night sax',
    searchQuery: 'midnight blues jazz sax bass',
    primary: bluesBass,
    secondary: bluesSax,
    gradientStart: Color(0xFF141B66),
    gradientEnd: Color(0xFF6B1E54),
    glowColor: Color(0xFFFF96C8),
  );

  /// Smartly resolves any genre label, mood chip, or taste tag to a character.
  static GenreCharacterSpec match(
    String? primaryText, {
    List<String> fallbacks = const <String>[],
  }) {
    final candidates = <String>[
      if (primaryText != null && primaryText.trim().isNotEmpty) primaryText,
      ...fallbacks,
    ];
    for (final raw in candidates) {
      final lower = raw.trim().toLowerCase();
      if (lower.isEmpty) continue;
      for (final spec in all) {
        if (spec.id == lower || spec.label.toLowerCase() == lower) {
          return spec;
        }
      }
      for (final spec in all) {
        for (final kw in spec.keywords) {
          if (lower.contains(kw) || kw.contains(lower)) {
            return spec;
          }
        }
      }
    }
    // Deterministic hash fallback if a niche label doesn't hit keywords.
    if (candidates.isNotEmpty) {
      final seed = candidates.first.codeUnits.fold<int>(0, (a, b) => a + b);
      return all[seed % all.length];
    }
    return edmDj;
  }
}

/// Tactile editorial poster card with pop-out (`Clip.none`) SVG character art,
/// radial dark-contrast halo, subtle rim sheen, and spring press feedback.
class GenreCharacterPosterCard extends StatefulWidget {
  const GenreCharacterPosterCard({
    super.key,
    required this.spec,
    required this.onTap,
    this.height = 132,
    this.reduceMotion = false,
    this.hapticsEnabled = true,
    this.characterReveal = 1.0,
    this.entranceTilt = 0.07,
    this.badgeNumber,
  });

  final GenreCharacterSpec spec;
  final VoidCallback onTap;
  final double height;
  final bool reduceMotion;
  final bool hapticsEnabled;
  final double characterReveal;
  final double entranceTilt;
  final String? badgeNumber;

  @override
  State<GenreCharacterPosterCard> createState() =>
      _GenreCharacterPosterCardState();
}

class _GenreCharacterPosterCardState extends State<GenreCharacterPosterCard> {
  bool _pressed = false;

  void _setPressed(bool next) {
    if (_pressed == next) return;
    setState(() => _pressed = next);
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final spec = widget.spec;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final badgeNum =
        widget.badgeNumber ?? spec.indexLabel.replaceFirst(RegExp(r'^0+'), '');
    final animDuration =
        widget.reduceMotion ? Duration.zero : const Duration(milliseconds: 150);

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        key: Key('genre_poster_${spec.id}'),
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => _setPressed(true),
        onTapCancel: () => _setPressed(false),
        onTapUp: (_) => _setPressed(false),
        onTap: () {
          if (widget.hapticsEnabled) HapticFeedback.lightImpact();
          widget.onTap();
        },
        child: AnimatedScale(
          scale: _pressed ? 0.965 : 1.0,
          duration: animDuration,
          curve: Curves.easeOutCubic,
          child: SizedBox(
            height: widget.height,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                // Base Liquid Glass translucent card blending with background
                Positioned.fill(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(20),
                      boxShadow: [
                        BoxShadow(
                          color: spec.gradientStart.withAlpha(
                            isDark ? 48 : 26,
                          ),
                          blurRadius: 14,
                          offset: const Offset(0, 6),
                          spreadRadius: -4,
                        ),
                      ],
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(20),
                      child: Stack(
                        children: [
                          Positioned.fill(
                            child: _LiquidGlassMeshBackdrop(
                              startColor: spec.gradientStart,
                              endColor: spec.gradientEnd,
                              glowColor: spec.glowColor,
                              borderRadius: 20,
                              isDark: isDark,
                              seed: spec.id.hashCode,
                              grainOpacity: isDark ? 0.11 : 0.08,
                            ),
                          ),
                          // Subtle oversized 3D hashtag + number watermark
                          Positioned(
                            left: 6,
                            bottom: -8,
                            child: Opacity(
                              opacity: isDark ? 0.17 : 0.11,
                              child: _HashtagNumberBadge(
                                number: badgeNum,
                                size: 52,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),

                // Pop-out SVG character overflowing the top-right edge
                Positioned(
                  right: spec.characterRightOffset,
                  top: spec.characterTopOverflow,
                  bottom: 2,
                  width: 98 * spec.characterScale,
                  child: IgnorePointer(
                    child: _CharacterEntranceStage(
                      progress: widget.reduceMotion
                          ? 1.0
                          : widget.characterReveal,
                      tiltRadians: widget.entranceTilt,
                      child: AnimatedSlide(
                        offset: _pressed ? const Offset(0, -0.04) : Offset.zero,
                        duration: animDuration,
                        curve: Curves.easeOutCubic,
                        child: RepaintBoundary(
                          child: SvgPicture.string(
                            GenreCharacterSvgs.forId(spec.id),
                            fit: BoxFit.contain,
                            alignment: Alignment.bottomRight,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),

                // Left-aligned editorial typography column
                Positioned(
                  left: 13,
                  top: 12,
                  bottom: 12,
                  right: 78,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _HashtagNumberBadge(number: badgeNum, size: 21),
                      const Spacer(),
                      Text(
                        spec.label,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: SkiftTheme.display(
                          color: isDark ? Colors.white : tokens.ink,
                          size: 16.5,
                          weight: FontWeight.w800,
                          height: 1.05,
                          letterSpacing: -0.45,
                          fontFamily: tokens.fontFamily,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        spec.tagline,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: context.text.bodySmall?.copyWith(
                          color: isDark
                              ? Colors.white.withAlpha(196)
                              : tokens.ink.withAlpha(178),
                          fontSize: 10.5,
                          fontWeight: FontWeight.w600,
                          height: 1.15,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Wide 2x1 editorial showcase pairing two complementary genre characters
/// (`Forró & Rhythm` or `Midnight Blues & Jazz`) with overlapping pop-out art.
class GenreCharacterDuoCard extends StatefulWidget {
  const GenreCharacterDuoCard({
    super.key,
    required this.duo,
    required this.onTap,
    this.reduceMotion = false,
    this.hapticsEnabled = true,
    this.primaryReveal = 1.0,
    this.secondaryReveal = 1.0,
    this.badgeNumber,
  });

  final GenreCharacterDuoSpec duo;
  final VoidCallback onTap;
  final bool reduceMotion;
  final bool hapticsEnabled;
  final double primaryReveal;
  final double secondaryReveal;
  final String? badgeNumber;

  @override
  State<GenreCharacterDuoCard> createState() => _GenreCharacterDuoCardState();
}

class _GenreCharacterDuoCardState extends State<GenreCharacterDuoCard> {
  bool _pressed = false;

  void _setPressed(bool next) {
    if (_pressed == next) return;
    setState(() => _pressed = next);
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final duo = widget.duo;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final animDuration =
        widget.reduceMotion ? Duration.zero : const Duration(milliseconds: 160);

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        key: Key('genre_duo_${duo.id}'),
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => _setPressed(true),
        onTapCancel: () => _setPressed(false),
        onTapUp: (_) => _setPressed(false),
        onTap: () {
          if (widget.hapticsEnabled) HapticFeedback.lightImpact();
          widget.onTap();
        },
        child: AnimatedScale(
          scale: _pressed ? 0.975 : 1.0,
          duration: animDuration,
          curve: Curves.easeOutCubic,
          child: SizedBox(
            height: 124,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned.fill(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(22),
                      boxShadow: [
                        BoxShadow(
                          color: duo.gradientStart.withAlpha(isDark ? 48 : 26),
                          blurRadius: 14,
                          offset: const Offset(0, 6),
                          spreadRadius: -4,
                        ),
                      ],
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(22),
                      child: _LiquidGlassMeshBackdrop(
                        startColor: duo.gradientStart,
                        endColor: duo.gradientEnd,
                        glowColor: duo.glowColor,
                        borderRadius: 22,
                        isDark: isDark,
                        seed: duo.id.hashCode,
                        grainOpacity: isDark ? 0.11 : 0.08,
                        wideLayout: true,
                      ),
                    ),
                  ),
                ),

                // Back duo character (slightly recessed & offset left)
                Positioned(
                  right: 54,
                  top: -16,
                  bottom: 4,
                  width: 96,
                  child: IgnorePointer(
                    child: _CharacterEntranceStage(
                      progress: widget.reduceMotion
                          ? 1.0
                          : widget.secondaryReveal,
                      tiltRadians: -0.075,
                      startOffset: const Offset(-10, 26),
                      child: AnimatedSlide(
                        offset: _pressed
                            ? const Offset(-0.03, -0.03)
                            : Offset.zero,
                        duration: animDuration,
                        curve: Curves.easeOutCubic,
                        child: RepaintBoundary(
                          child: SvgPicture.string(
                            GenreCharacterSvgs.forId(duo.secondary.id),
                            fit: BoxFit.contain,
                            alignment: Alignment.bottomCenter,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),

                // Front duo character (popping out foreground right)
                Positioned(
                  right: -4,
                  top: -22,
                  bottom: 0,
                  width: 102,
                  child: IgnorePointer(
                    child: _CharacterEntranceStage(
                      progress: widget.reduceMotion
                          ? 1.0
                          : widget.primaryReveal,
                      tiltRadians: 0.08,
                      startOffset: const Offset(16, 28),
                      child: AnimatedSlide(
                        offset: _pressed
                            ? const Offset(0.02, -0.05)
                            : Offset.zero,
                        duration: animDuration,
                        curve: Curves.easeOutCubic,
                        child: RepaintBoundary(
                          child: SvgPicture.string(
                            GenreCharacterSvgs.forId(duo.primary.id),
                            fit: BoxFit.contain,
                            alignment: Alignment.bottomRight,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),

                // Left editorial copy
                Positioned(
                  left: 16,
                  top: 14,
                  bottom: 14,
                  right: 144,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: isDark
                              ? Colors.white.withAlpha(22)
                              : Colors.white.withAlpha(150),
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                            color: isDark
                                ? Colors.white.withAlpha(46)
                                : Colors.white.withAlpha(205),
                            width: 0.8,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            _HashtagNumberBadge(
                              number: widget.badgeNumber ?? '',
                              size: 13,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              duo.eyebrow,
                              style: SkiftTheme.mono(
                                color:
                                    isDark ? duo.glowColor : duo.gradientStart,
                                size: 8.3,
                                weight: FontWeight.w700,
                                letterSpacing: 0.7,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const Spacer(),
                      Text(
                        duo.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: SkiftTheme.display(
                          color: isDark ? Colors.white : tokens.ink,
                          size: 18.5,
                          weight: FontWeight.w800,
                          height: 1.05,
                          letterSpacing: -0.5,
                          fontFamily: tokens.fontFamily,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        duo.subtitle,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: context.text.bodySmall?.copyWith(
                          color: isDark
                              ? Colors.white.withAlpha(202)
                              : tokens.ink.withAlpha(180),
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          height: 1.2,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Full editorial "Browse by Sound" showcase for Search's idle screen,
/// presenting all 10 genre characters across 6 solo posters + 2 duo sessions
/// with a one-shot (non-looping) staggered spring entrance on open.
class GenreCharacterSearchShowcase extends StatefulWidget {
  const GenreCharacterSearchShowcase({
    super.key,
    required this.onSelectQuery,
    this.reduceMotion = false,
    this.hapticsEnabled = true,
  });

  final ValueChanged<String> onSelectQuery;
  final bool reduceMotion;
  final bool hapticsEnabled;

  /// Builds lazy slivers for [CustomScrollView] so off-screen genre cards
  /// (including all cards hidden behind the soft keyboard) are never mounted
  /// or painted until scrolled near the viewport.
  static List<Widget> buildSlivers({
    required SkiftThemeTokens tokens,
    required ValueChanged<String> onSelectQuery,
    required bool reduceMotion,
    required bool hapticsEnabled,
  }) {
    const solos = GenreCharacterCatalog.soloShowcase;
    return <Widget>[
      SliverToBoxAdapter(
        child: Padding(
          key: const Key('search_genre_character_showcase'),
          padding: const EdgeInsets.only(bottom: 22),
          child: Row(
            children: [
              Text(
                'BROWSE BY SOUND',
                style: SkiftTheme.mono(
                  color: tokens.inkMuted,
                  size: 10.5,
                  weight: FontWeight.w700,
                  letterSpacing: 0.7,
                ),
              ),
              const Spacer(),
              Text(
                '10 CURATED VIBES',
                style: SkiftTheme.mono(
                  color: tokens.inkMuted.withAlpha(175),
                  size: 9.2,
                  weight: FontWeight.w700,
                  letterSpacing: 0.6,
                ),
              ),
            ],
          ),
        ),
      ),
      SliverList(
        delegate: SliverChildBuilderDelegate(
          (context, index) {
            final Widget row = switch (index) {
              0 => _buildStaticPairRow(
                  solos[0],
                  solos[1],
                  leftNumber: '1',
                  rightNumber: '2',
                  reduceMotion: reduceMotion,
                  hapticsEnabled: hapticsEnabled,
                  onSelectQuery: onSelectQuery,
                ),
              1 => GenreCharacterDuoCard(
                  duo: GenreCharacterCatalog.forroSession,
                  badgeNumber: '3',
                  reduceMotion: reduceMotion,
                  hapticsEnabled: hapticsEnabled,
                  onTap: () => onSelectQuery(
                    GenreCharacterCatalog.forroSession.searchQuery,
                  ),
                ),
              2 => _buildStaticPairRow(
                  solos[2],
                  solos[3],
                  leftNumber: '4',
                  rightNumber: '5',
                  reduceMotion: reduceMotion,
                  hapticsEnabled: hapticsEnabled,
                  onSelectQuery: onSelectQuery,
                ),
              3 => GenreCharacterDuoCard(
                  duo: GenreCharacterCatalog.midnightBlues,
                  badgeNumber: '6',
                  reduceMotion: reduceMotion,
                  hapticsEnabled: hapticsEnabled,
                  onTap: () => onSelectQuery(
                    GenreCharacterCatalog.midnightBlues.searchQuery,
                  ),
                ),
              _ => _buildStaticPairRow(
                  solos[4],
                  solos[5],
                  leftNumber: '7',
                  rightNumber: '8',
                  reduceMotion: reduceMotion,
                  hapticsEnabled: hapticsEnabled,
                  onSelectQuery: onSelectQuery,
                ),
            };
            return Padding(
              padding: EdgeInsets.only(bottom: index == 4 ? 0 : 22),
              child: RepaintBoundary(child: row),
            );
          },
          childCount: 5,
        ),
      ),
    ];
  }

  static Widget _buildStaticPairRow(
    GenreCharacterSpec left,
    GenreCharacterSpec right, {
    required String leftNumber,
    required String rightNumber,
    required bool reduceMotion,
    required bool hapticsEnabled,
    required ValueChanged<String> onSelectQuery,
  }) {
    return Row(
      children: [
        Expanded(
          child: GenreCharacterPosterCard(
            spec: left,
            badgeNumber: leftNumber,
            reduceMotion: reduceMotion,
            hapticsEnabled: hapticsEnabled,
            onTap: () => onSelectQuery(left.searchQuery),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: GenreCharacterPosterCard(
            spec: right,
            badgeNumber: rightNumber,
            reduceMotion: reduceMotion,
            hapticsEnabled: hapticsEnabled,
            onTap: () => onSelectQuery(right.searchQuery),
          ),
        ),
      ],
    );
  }

  @override
  State<GenreCharacterSearchShowcase> createState() =>
      _GenreCharacterSearchShowcaseState();
}

class _GenreCharacterSearchShowcaseState
    extends State<GenreCharacterSearchShowcase>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 980),
      value: widget.reduceMotion ? 1.0 : 0.0,
    );
    if (!widget.reduceMotion) {
      _ctrl.forward();
    }
  }

  @override
  void didUpdateWidget(covariant GenreCharacterSearchShowcase oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.reduceMotion && _ctrl.value != 1.0) {
      _ctrl.value = 1.0;
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  double _seg(double t, double start, double end) {
    if (t <= start) return 0.0;
    if (t >= end) return 1.0;
    return ((t - start) / (end - start)).clamp(0.0, 1.0);
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    const solos = GenreCharacterCatalog.soloShowcase;

    return AnimatedBuilder(
      animation: _ctrl,
      builder: (context, _) {
        final t = widget.reduceMotion ? 1.0 : _ctrl.value;
        return Column(
          key: const Key('search_genre_character_showcase'),
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  'BROWSE BY SOUND',
                  style: SkiftTheme.mono(
                    color: tokens.inkMuted,
                    size: 10.5,
                    weight: FontWeight.w700,
                    letterSpacing: 0.7,
                  ),
                ),
                const Spacer(),
                Text(
                  '10 CURATED VIBES',
                  style: SkiftTheme.mono(
                    color: tokens.inkMuted.withAlpha(175),
                    size: 9.2,
                    weight: FontWeight.w700,
                    letterSpacing: 0.6,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 22),

            // Row 1: #1 Hip-Hop + #2 EDM & Club
            _buildPairRow(
              solos[0],
              solos[1],
              leftNumber: '1',
              rightNumber: '2',
              leftReveal: _seg(t, 0.00, 0.42),
              rightReveal: _seg(t, 0.07, 0.49),
            ),
            const SizedBox(height: 22),

            // Duo 1: #3 Forró & Rhythm
            GenreCharacterDuoCard(
              duo: GenreCharacterCatalog.forroSession,
              badgeNumber: '3',
              reduceMotion: widget.reduceMotion,
              hapticsEnabled: widget.hapticsEnabled,
              primaryReveal: _seg(t, 0.15, 0.58),
              secondaryReveal: _seg(t, 0.21, 0.64),
              onTap: () => widget.onSelectQuery(
                GenreCharacterCatalog.forroSession.searchQuery,
              ),
            ),
            const SizedBox(height: 22),

            // Row 2: #4 Pop + #5 Baile Funk
            _buildPairRow(
              solos[2],
              solos[3],
              leftNumber: '4',
              rightNumber: '5',
              leftReveal: _seg(t, 0.24, 0.68),
              rightReveal: _seg(t, 0.31, 0.75),
            ),
            const SizedBox(height: 22),

            // Duo 2: #6 Midnight Blues & Jazz
            GenreCharacterDuoCard(
              duo: GenreCharacterCatalog.midnightBlues,
              badgeNumber: '6',
              reduceMotion: widget.reduceMotion,
              hapticsEnabled: widget.hapticsEnabled,
              primaryReveal: _seg(t, 0.39, 0.83),
              secondaryReveal: _seg(t, 0.45, 0.89),
              onTap: () => widget.onSelectQuery(
                GenreCharacterCatalog.midnightBlues.searchQuery,
              ),
            ),
            const SizedBox(height: 22),

            // Row 3: #7 Rock & Metal + #8 Classical
            _buildPairRow(
              solos[4],
              solos[5],
              leftNumber: '7',
              rightNumber: '8',
              leftReveal: _seg(t, 0.48, 0.93),
              rightReveal: _seg(t, 0.54, 1.00),
            ),
          ],
        );
      },
    );
  }

  Widget _buildPairRow(
    GenreCharacterSpec left,
    GenreCharacterSpec right, {
    required String leftNumber,
    required String rightNumber,
    required double leftReveal,
    required double rightReveal,
  }) {
    return Row(
      children: [
        Expanded(
          child: GenreCharacterPosterCard(
            spec: left,
            badgeNumber: leftNumber,
            reduceMotion: widget.reduceMotion,
            hapticsEnabled: widget.hapticsEnabled,
            characterReveal: leftReveal,
            entranceTilt: -0.07,
            onTap: () => widget.onSelectQuery(left.searchQuery),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: GenreCharacterPosterCard(
            spec: right,
            badgeNumber: rightNumber,
            reduceMotion: widget.reduceMotion,
            hapticsEnabled: widget.hapticsEnabled,
            characterReveal: rightReveal,
            entranceTilt: 0.07,
            onTap: () => widget.onSelectQuery(right.searchQuery),
          ),
        ),
      ],
    );
  }
}

/// One-shot spring entrance transform (rise + overshoot scale + micro-tilt)
/// applied to each genre character illustration when Search opens.
class _CharacterEntranceStage extends StatelessWidget {
  const _CharacterEntranceStage({
    required this.progress,
    required this.child,
    this.tiltRadians = 0.07,
    this.startOffset = const Offset(12, 26),
  });

  final double progress;
  final Widget child;
  final double tiltRadians;
  final Offset startOffset;

  @override
  Widget build(BuildContext context) {
    final t = progress.clamp(0.0, 1.0);
    if (t >= 0.999) return child;

    final moveT = Curves.easeOutCubic.transform(t);
    final springT = Curves.easeOutBack.transform(t);
    final opacity = (t / 0.42).clamp(0.0, 1.0);
    final scale = 0.80 + (0.20 * springT);
    final dx = startOffset.dx * (1.0 - moveT);
    final dy = startOffset.dy * (1.0 - moveT);
    final angle = tiltRadians * (1.0 - moveT);

    return Opacity(
      opacity: opacity,
      child: Transform.translate(
        offset: Offset(dx, dy),
        child: Transform.rotate(
          angle: angle,
          alignment: Alignment.bottomCenter,
          child: Transform.scale(
            scale: scale,
            alignment: Alignment.bottomCenter,
            child: child,
          ),
        ),
      ),
    );
  }
}

/// Reactive Home (`PulseScreen`) stage banner that springs into view beneath
/// `SuggestedGenresBar` whenever a genre tab or YTM mood chip is active.
class HomeGenreStageBanner extends StatelessWidget {
  const HomeGenreStageBanner({
    super.key,
    required this.activeLabel,
    required this.sourceTag,
    required this.onClear,
    this.reduceMotion = false,
    this.hapticsEnabled = true,
  });

  /// Null when "All" is selected (banner collapses cleanly to zero height).
  final String? activeLabel;
  final String sourceTag;
  final VoidCallback onClear;
  final bool reduceMotion;
  final bool hapticsEnabled;

  @override
  Widget build(BuildContext context) {
    final hasSelection = activeLabel != null && activeLabel!.trim().isNotEmpty;
    final duration =
        reduceMotion ? Duration.zero : const Duration(milliseconds: 280);

    return AnimatedSize(
      duration: duration,
      curve: Curves.easeOutCubic,
      alignment: Alignment.topCenter,
      child: hasSelection
          ? _buildBanner(context, activeLabel!.trim())
          : const SizedBox.shrink(),
    );
  }

  Widget _buildBanner(BuildContext context, String label) {
    final tokens = context.tokens;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final spec = GenreCharacterCatalog.match(label);
    final duration =
        reduceMotion ? Duration.zero : const Duration(milliseconds: 260);

    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 10),
      child: AnimatedSwitcher(
        duration: duration,
        switchInCurve: Curves.easeOutCubic,
        switchOutCurve: Curves.easeInCubic,
        transitionBuilder: (child, anim) {
          if (reduceMotion) return child;
          return FadeTransition(
            opacity: anim,
            child: SlideTransition(
              position: Tween<Offset>(
                begin: const Offset(0, 0.08),
                end: Offset.zero,
              ).animate(anim),
              child: child,
            ),
          );
        },
        child: SizedBox(
          key: ValueKey('home_genre_stage_${spec.id}_$label'),
          height: 92,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(20),
                    boxShadow: [
                      BoxShadow(
                        color: spec.gradientStart.withAlpha(isDark ? 60 : 30),
                        blurRadius: 22,
                        offset: const Offset(0, 8),
                        spreadRadius: -8,
                      ),
                    ],
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(20),
                    child: _LiquidGlassMeshBackdrop(
                      startColor: spec.gradientStart,
                      endColor: spec.gradientEnd,
                      glowColor: spec.glowColor,
                      borderRadius: 20,
                      isDark: isDark,
                      seed: spec.id.hashCode ^ label.hashCode,
                      grainOpacity: isDark ? 0.10 : 0.08,
                      wideLayout: true,
                    ),
                  ),
                ),
              ),

              // Character peeking over the top-right rim
              Positioned(
                right: 6,
                top: -20,
                bottom: 0,
                width: 96,
                child: IgnorePointer(
                  child: SvgPicture.string(
                    GenreCharacterSvgs.forId(spec.id),
                    fit: BoxFit.contain,
                    alignment: Alignment.bottomRight,
                  ),
                ),
              ),

              // Copy + Clear pill
              Positioned(
                left: 15,
                top: 12,
                bottom: 12,
                right: 104,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: SkiftTheme.display(
                              color: isDark ? Colors.white : tokens.ink,
                              size: 20,
                              weight: FontWeight.w800,
                              height: 1.02,
                              letterSpacing: -0.5,
                              fontFamily: tokens.fontFamily,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        GestureDetector(
                          key: const Key('home_genre_stage_clear_btn'),
                          onTap: () {
                            if (hapticsEnabled) {
                              HapticFeedback.selectionClick();
                            }
                            onClear();
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3.5,
                            ),
                            decoration: BoxDecoration(
                              color: isDark
                                  ? Colors.white.withAlpha(24)
                                  : const Color(0xFFF8F6F3),
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(
                                color: isDark
                                    ? Colors.white.withAlpha(52)
                                    : const Color(0xFFD4CFC6),
                                width: 0.9,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  'All',
                                  style: context.text.bodySmall?.copyWith(
                                    color: isDark
                                        ? Colors.white
                                        : const Color(0xFF2B2824),
                                    fontSize: 10.2,
                                    fontWeight: FontWeight.w700,
                                    height: 1.0,
                                  ),
                                ),
                                const SizedBox(width: 3),
                                TyfsIcon(
                                  TyfsIconGlyph.close,
                                  size: 10,
                                  color: isDark
                                      ? Colors.white
                                      : const Color(0xFF2B2824),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      spec.tagline,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.text.bodySmall?.copyWith(
                        color: isDark
                            ? Colors.white.withAlpha(192)
                            : tokens.ink.withAlpha(178),
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Editorial "Sound Persona" card embedded inside `ListeningStatsBentoSheet`,
/// mapping the listener's inferred taste profile to their matching character.
class ListeningSoundPersonaCard extends StatelessWidget {
  const ListeningSoundPersonaCard({
    super.key,
    required this.spec,
    required this.subtitle,
    required this.revealProgress,
    required this.innerTileBg,
    required this.onTap,
  });

  final GenreCharacterSpec spec;
  final String subtitle;
  final double revealProgress;
  final Color innerTileBg;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final t = revealProgress.clamp(0.0, 1.0);
    final slideX = (1.0 - t) * 18.0;

    return GestureDetector(
      key: const Key('listening_stats_persona_card'),
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.only(top: 16),
        child: SizedBox(
          height: 92,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              // Soft borderless radial aura behind the floating character
              Positioned(
                right: -6,
                top: -14,
                bottom: -14,
                width: 120,
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: RadialGradient(
                        colors: [
                          spec.glowColor.withAlpha(isDark ? 68 : 54),
                          spec.glowColor.withAlpha(0),
                        ],
                      ),
                    ),
                  ),
                ),
              ),

              // Floating character gliding in with the stats deck reveal
              Positioned(
                right: 2,
                top: -14,
                bottom: -2,
                width: 92,
                child: IgnorePointer(
                  child: Opacity(
                    opacity: math.min(1.0, 0.25 + 0.75 * t),
                    child: Transform.translate(
                      offset: Offset(slideX, (1.0 - t) * 6.0),
                      child: SvgPicture.string(
                        GenreCharacterSvgs.forId(spec.id),
                        fit: BoxFit.contain,
                        alignment: Alignment.bottomRight,
                      ),
                    ),
                  ),
                ),
              ),

              // Clean borderless editorial typography (no card, no bullet)
              Positioned(
                left: 4,
                top: 6,
                bottom: 6,
                right: 98,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      'LISTENING PROFILE · ${spec.label.toUpperCase()}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: SkiftTheme.mono(
                        color: tokens.inkMuted,
                        size: 8.4,
                        letterSpacing: 0.75,
                        weight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      spec.personaTitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: SkiftTheme.display(
                        color: tokens.ink,
                        size: 18.5,
                        weight: FontWeight.w800,
                        height: 1.05,
                        letterSpacing: -0.45,
                        fontFamily: tokens.fontFamily,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.text.bodySmall?.copyWith(
                        color: tokens.inkMuted,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Lightweight GPU-friendly mesh gradient backdrop (`RepaintBoundary`)
/// replicating frosted glass depth with analytical `RadialGradient` blooms,
/// top meniscus sheen, and specular rim — zero live `BackdropFilter` or
/// `MaskFilter.blur` offscreen passes and zero per-frame grain point loops.
class _LiquidGlassMeshBackdrop extends StatelessWidget {
  const _LiquidGlassMeshBackdrop({
    required this.startColor,
    required this.endColor,
    required this.glowColor,
    required this.borderRadius,
    required this.isDark,
    required this.seed,
    this.grainOpacity = 0.10,
    this.wideLayout = false,
  });

  final Color startColor;
  final Color endColor;
  final Color glowColor;
  final double borderRadius;
  final bool isDark;
  final int seed;
  final double grainOpacity;
  final bool wideLayout;

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: CustomPaint(
        isComplex: true,
        willChange: false,
        painter: _LiquidGlassMeshPainter(
          startColor: startColor,
          endColor: endColor,
          glowColor: glowColor,
          borderRadius: borderRadius,
          isDark: isDark,
          seed: seed,
          grainOpacity: grainOpacity,
          glowIntensity: 0.46,
          wideLayout: wideLayout,
        ),
      ),
    );
  }
}

class _LiquidGlassMeshPainter extends CustomPainter {
  const _LiquidGlassMeshPainter({
    required this.startColor,
    required this.endColor,
    required this.glowColor,
    required this.borderRadius,
    required this.isDark,
    required this.seed,
    required this.grainOpacity,
    required this.glowIntensity,
    required this.wideLayout,
  });

  final Color startColor;
  final Color endColor;
  final Color glowColor;
  final double borderRadius;
  final bool isDark;
  final int seed;
  final double grainOpacity;
  final double glowIntensity;
  final bool wideLayout;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final rect = Offset.zero & size;
    final minDim = math.min(size.width, size.height);

    // 1. Rich frosted base wash (opaque enough to look luminous without BackdropFilter)
    final basePaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: isDark
            ? [
                Color.lerp(const Color(0xFF141620), startColor, 0.52)!,
                Color.lerp(const Color(0xFF11131B), endColor, 0.42)!,
                const Color(0xFF0E1016),
              ]
            : [
                Color.lerp(Colors.white, startColor, 0.18)!,
                Color.lerp(const Color(0xFFF6F7FB), startColor, 0.24)!,
                Color.lerp(const Color(0xFFF3F4F9), endColor, 0.24)!,
              ],
        stops: const [0.0, 0.56, 1.0],
      ).createShader(rect);
    canvas.drawRect(rect, basePaint);

    // 2. Analytical radial-gradient color blooms (zero MaskFilter.blur GPU cost)
    void drawOrb(Offset center, double radius, Color color, double alpha) {
      final orbRect = Rect.fromCircle(center: center, radius: radius);
      final clampedAlpha = (alpha.clamp(0.0, 1.0) * 255).round();
      final midAlpha = (clampedAlpha * 0.42).round();
      final paint = Paint()
        ..shader = RadialGradient(
          colors: [
            color.withAlpha(clampedAlpha),
            color.withAlpha(midAlpha),
            color.withAlpha(0),
          ],
          stops: const [0.0, 0.52, 1.0],
        ).createShader(orbRect);
      canvas.drawCircle(center, radius, paint);
    }

    drawOrb(
      Offset(size.width * 0.14, size.height * 0.18),
      minDim * (wideLayout ? 1.15 : 0.96),
      startColor,
      isDark ? 0.52 : 0.26,
    );

    drawOrb(
      Offset(size.width * 0.46, size.height * 0.94),
      minDim * (wideLayout ? 1.24 : 1.04),
      endColor,
      isDark ? 0.48 : 0.24,
    );

    drawOrb(
      Offset(
        size.width * (wideLayout ? 0.84 : 0.86),
        size.height * 0.72,
      ),
      minDim * (wideLayout ? 1.08 : 0.90),
      glowColor,
      isDark ? glowIntensity : glowIntensity * 0.66,
    );

    // 3. Liquid specular meniscus sheen along top curve
    final meniscusRect = Rect.fromLTWH(
      0,
      0,
      size.width,
      size.height * 0.52,
    );
    final meniscusPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: isDark
            ? [
                Colors.white.withAlpha(38),
                Colors.white.withAlpha(10),
                Colors.white.withAlpha(0),
              ]
            : [
                Colors.white.withAlpha(148),
                Colors.white.withAlpha(42),
                Colors.white.withAlpha(0),
              ],
        stops: const [0.0, 0.34, 1.0],
      ).createShader(meniscusRect);
    canvas.drawRect(meniscusRect, meniscusPaint);

    // 4. Refractive Liquid Glass caustic rim border (dark mode only; light mode
    // stays clean and borderless on the warm stone-paper canvas)
    if (isDark) {
      final rrect = RRect.fromRectAndRadius(
        rect.deflate(0.6),
        Radius.circular(math.max(0, borderRadius - 0.6)),
      );
      final rimPaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.15
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Colors.white.withAlpha(118),
            glowColor.withAlpha(78),
            Colors.white.withAlpha(24),
            Colors.white.withAlpha(64),
          ],
          stops: const [0.0, 0.38, 0.72, 1.0],
        ).createShader(rect);
      canvas.drawRRect(rrect, rimPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _LiquidGlassMeshPainter oldDelegate) {
    return oldDelegate.startColor != startColor ||
        oldDelegate.endColor != endColor ||
        oldDelegate.glowColor != glowColor ||
        oldDelegate.borderRadius != borderRadius ||
        oldDelegate.isDark != isDark ||
        oldDelegate.seed != seed ||
        oldDelegate.grainOpacity != grainOpacity ||
        oldDelegate.glowIntensity != glowIntensity ||
        oldDelegate.wideLayout != wideLayout;
  }
}

/// Bold slanted 3D-extruded white-and-black `#` emblem used in place of numeric
/// indices on genre poster and duo cards, matching the editorial pop-art mark.
class _Hashtag3dGlyph extends StatelessWidget {
  const _Hashtag3dGlyph({this.size = 22});

  final double size;

  static const String _svg = r'''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 124 124">
  <path transform="translate(8,8)" fill="#0C0E14" stroke="#0C0E14" stroke-width="5.2" stroke-linejoin="round" fill-rule="evenodd" d="M39 14 H56 L51 34 H70 L75 14 H92 L87 34 H103 L99 51 H82 L78 67 H94 L90 84 H73 L68 102 H51 L56 84 H37 L32 102 H15 L20 84 H6 L10 67 H25 L29 51 H14 L18 34 H34 Z M46 51 L42 67 H61 L65 51 Z"/>
  <path fill="#FFFFFF" stroke="#0C0E14" stroke-width="4.4" stroke-linejoin="round" fill-rule="evenodd" d="M39 14 H56 L51 34 H70 L75 14 H92 L87 34 H103 L99 51 H82 L78 67 H94 L90 84 H73 L68 102 H51 L56 84 H37 L32 102 H15 L20 84 H6 L10 67 H25 L29 51 H14 L18 34 H34 Z M46 51 L42 67 H61 L65 51 Z"/>
</svg>
''';

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: SvgPicture.string(
        _svg,
        width: size,
        height: size,
        fit: BoxFit.contain,
      ),
    );
  }
}

/// Combines `_Hashtag3dGlyph` with a matching slanted, 3D-extruded white-and-
/// black numeral (`#1`, `#2`, `#3`, ...) so the mark reads as one cohesive
/// pop-art emblem at both badge and watermark sizes.
class _HashtagNumberBadge extends StatelessWidget {
  const _HashtagNumberBadge({
    required this.number,
    this.size = 21,
  });

  final String number;
  final double size;

  @override
  Widget build(BuildContext context) {
    final trimmed = number.trim();
    if (trimmed.isEmpty) {
      return _Hashtag3dGlyph(size: size);
    }

    final fontSize = size * 0.96;
    final strokeW = (size * 0.11).clamp(1.5, 4.4);
    final depth = (size * 0.11).clamp(1.6, 5.4);
    final baseStyle = TextStyle(
      fontFamily: 'Urbanist',
      fontSize: fontSize,
      fontWeight: FontWeight.w900,
      height: 0.92,
      letterSpacing: -0.6,
    );

    return RepaintBoundary(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          _Hashtag3dGlyph(size: size),
          SizedBox(width: (size * 0.04).clamp(0.5, 2.5)),
          Transform(
            transform: Matrix4.skewX(-0.18),
            alignment: Alignment.center,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                // Lightweight 3D shadow extrusion matching `#`
                Transform.translate(
                  offset: Offset(depth, depth),
                  child: Text(
                    trimmed,
                    style: baseStyle.copyWith(
                      foreground: Paint()
                        ..style = PaintingStyle.stroke
                        ..strokeWidth = strokeW * 1.15
                        ..strokeJoin = StrokeJoin.round
                        ..color = const Color(0xFF0C0E14),
                    ),
                  ),
                ),
                // Crisp outer black outline on front face
                Text(
                  trimmed,
                  style: baseStyle.copyWith(
                    foreground: Paint()
                      ..style = PaintingStyle.stroke
                      ..strokeWidth = strokeW
                      ..strokeJoin = StrokeJoin.round
                      ..color = const Color(0xFF0C0E14),
                  ),
                ),
                // Pure white front face
                Text(
                  trimmed,
                  style: baseStyle.copyWith(color: Colors.white),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
