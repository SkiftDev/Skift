import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/models/lyrics_document.dart';
import '../../../core/theme/cover_color_extractor.dart';
import '../../../core/theme/skift_theme.dart';

/// Two-tier Nightcore kinetic lyric split:
/// - [leadWords]: bold italic glowing lead-in phrase (e.g. `"feels like I'm"`)
/// - [heroWords]: oversized ALL-CAPS glowing gradient impact words (e.g. `"FLOATING"`)
class NightcorePhraseSplit {
  const NightcorePhraseSplit({
    required this.leadWords,
    required this.heroWords,
  });

  final List<String> leadWords;
  final List<String> heroWords;

  bool get hasLead => leadWords.isNotEmpty;
  String get leadText => leadWords.join(' ');
  String get heroText => heroWords.join(' ').toUpperCase();
  String get fullPlainText => [...leadWords, ...heroWords].join(' ');
}

/// Per-word vocal onset timing used to drive silky 60/120fps beat motion.
class NightcoreWordTiming {
  const NightcoreWordTiming({
    required this.text,
    required this.startMs,
    required this.endMs,
    required this.isHero,
  });

  final String text;
  final double startMs;
  final double endMs;
  final bool isHero;
}

const Set<String> _kShortImpactStarters = <String>{
  'be',
  'no',
  'so',
  'oh',
  'go',
  'do',
  'my',
  'in',
  'on',
  'to',
  'of',
  'we',
  'it',
  'is',
  'at',
  'up',
  'by',
  'all',
};

const Set<String> _kTrailingHeroPartners = <String>{
  'you',
  'me',
  'it',
  'us',
  'him',
  'her',
  'them',
  'up',
  'out',
  'down',
  'in',
  'on',
  'off',
  'now',
  'away',
  'here',
  'all',
  'a',
  'to',
  'for',
  'back',
  'too',
  'one',
};

String _stripEdgePunct(String word) {
  return word.replaceAll(
    RegExp(r"^[^\p{L}\p{N}']+|[^\p{L}\p{N}']+$", unicode: true),
    '',
  );
}

/// Splits any lyric line into the two-tier Nightcore kinetic hierarchy:
/// - `"feels like I'm floating"` → lead: `["feels", "like", "I'm"]`, hero: `["floating"]`
/// - `"be afraid"` → lead: `[]`, hero: `["be", "afraid"]`
/// - `"they don't understand you"` → lead: `["they", "don't"]`, hero: `["understand", "you"]`
/// - `"futuristic lover"` → lead: `["futuristic"]`, hero: `["lover"]`
/// - `"magnetizing"` → lead: `[]`, hero: `["magnetizing"]`
NightcorePhraseSplit splitNightcoreKineticPhrase(String rawText) {
  final tokens = rawText
      .trim()
      .split(RegExp(r'\s+'))
      .where((w) => w.isNotEmpty)
      .toList(growable: false);

  if (tokens.isEmpty) {
    return const NightcorePhraseSplit(leadWords: [], heroWords: []);
  }
  if (tokens.length == 1) {
    return NightcorePhraseSplit(leadWords: const [], heroWords: tokens);
  }
  if (tokens.length == 2) {
    final firstClean = _stripEdgePunct(tokens[0]).toLowerCase();
    final combinedLen = tokens[0].length + tokens[1].length + 1;
    if (combinedLen <= 12 && _kShortImpactStarters.contains(firstClean)) {
      return NightcorePhraseSplit(leadWords: const [], heroWords: tokens);
    }
    return NightcorePhraseSplit(
      leadWords: [tokens[0]],
      heroWords: [tokens[1]],
    );
  }

  final lastClean = _stripEdgePunct(tokens.last).toLowerCase();
  final lastTwoLen = tokens[tokens.length - 2].length + tokens.last.length + 1;
  final takeTwoHero =
      _kTrailingHeroPartners.contains(lastClean) && lastTwoLen <= 17;
  final heroCount = takeTwoHero ? 2 : 1;
  final splitAt = tokens.length - heroCount;

  return NightcorePhraseSplit(
    leadWords: tokens.sublist(0, splitAt),
    heroWords: tokens.sublist(splitAt),
  );
}

/// Builds smooth per-word onset/end timings from either true word-synced tokens
/// (`line.words`) or proportional character-weighted pacing for line-synced LRC.
List<NightcoreWordTiming> buildNightcoreWordTimings({
  required LyricLine line,
  required int nextLineStartMs,
}) {
  final split = splitNightcoreKineticPhrase(line.text);
  final allWords = [...split.leadWords, ...split.heroWords];
  if (allWords.isEmpty) return const <NightcoreWordTiming>[];

  final leadCount = split.leadWords.length;
  final lineStartMs = line.timestamp.inMilliseconds.toDouble();
  final rawEndMs = (line.endTime?.inMilliseconds ?? nextLineStartMs).toDouble();
  final lineDurMs = (rawEndMs - lineStartMs).clamp(700.0, 5200.0);

  if (line.hasWords) {
    final grouped = <({String text, double startMs, double endMs})>[];
    final words = line.words;
    final hasEmbeddedSpace = words.any((w) => w.text.contains(RegExp(r'\s')));
    final rawConcat = words.map((w) => w.text).join();
    final normLine = line.text.replaceAll(RegExp(r'\s+'), ' ').trim();
    final treatEachAsWord = !hasEmbeddedSpace &&
        words.length > 1 &&
        rawConcat.trim().toLowerCase() != normLine.toLowerCase();

    final buf = StringBuffer();
    double? curStart;
    double? curEnd;

    void flush() {
      final t = buf.toString().trim();
      if (t.isNotEmpty && curStart != null) {
        grouped.add(
          (
            text: t,
            startMs: curStart!,
            endMs: math.max(curStart! + 140.0, curEnd ?? (curStart! + 260.0)),
          ),
        );
      }
      buf.clear();
      curStart = null;
      curEnd = null;
    }

    for (var i = 0; i < words.length; i++) {
      final w = words[i];
      final s = w.start.inMilliseconds.toDouble();
      final nextS = (i + 1 < words.length)
          ? words[i + 1].start.inMilliseconds.toDouble()
          : (lineStartMs + lineDurMs);
      final rawE = w.end.inMilliseconds.toDouble();
      final e = rawE > s + 40
          ? rawE
          : math.max(s + 160.0, nextS > s ? nextS : s + 300.0);
      final rawText = w.text.replaceAll(RegExp(r'\s+'), ' ');
      if (rawText.startsWith(' ')) flush();
      final clean = rawText.trim();
      if (clean.isEmpty) {
        flush();
        continue;
      }
      curStart ??= s;
      curEnd = e;
      buf.write(clean);
      if (treatEachAsWord || rawText.endsWith(' ')) flush();
    }
    flush();

    if (grouped.length == allWords.length) {
      return [
        for (var i = 0; i < grouped.length; i++)
          NightcoreWordTiming(
            text: grouped[i].text,
            startMs: grouped[i].startMs,
            endMs: grouped[i].endMs,
            isHero: i >= leadCount,
          ),
      ];
    }
  }

  final activeWindow = (lineDurMs * 0.72).clamp(480.0, 2900.0);
  final weights = <double>[
    for (var i = 0; i < allWords.length; i++)
      math.max(2.0, allWords[i].length.toDouble()) *
          (i >= leadCount ? 1.25 : 1.0),
  ];
  final totalWeight = weights.fold<double>(0.0, (a, b) => a + b);

  var cursor = lineStartMs;
  final out = <NightcoreWordTiming>[];
  for (var i = 0; i < allWords.length; i++) {
    final share = activeWindow * (weights[i] / math.max(1.0, totalWeight));
    final start = cursor;
    final end = start + math.max(180.0, share);
    out.add(
      NightcoreWordTiming(
        text: allWords[i],
        startMs: start,
        endMs: end,
        isHero: i >= leadCount,
      ),
    );
    cursor += share * 0.84;
  }
  return out;
}

/// Velvet critically-damped spring overshoot curve (`0.0 -> ~1.032 -> 1.000`)
/// tuned for fluid, dreamy After-Effects motion with zero snappy jerk.
double evalNightcoreImpactSpring(double t) {
  final x = t.clamp(0.0, 1.0);
  if (x <= 0.0) return 0.0;
  if (x >= 1.0) return 1.0;
  final decay = math.exp(-6.1 * x);
  final wave = math.cos(x * math.pi * 1.48);
  return (1.0 - decay * wave).clamp(0.0, 1.05);
}

/// Resolves the luminous Nightcore Hero gradient and glow palette tuned for
/// crisp contrast on either light paper or dark canvases without hard strokes.
({Color top, Color bottom, Color glow}) resolveNightcoreHeroGradient({
  required CoverAtmosphere atmosphere,
  required bool adaptiveColorEnabled,
  bool isLightSurface = true,
}) {
  if (!adaptiveColorEnabled || atmosphere.isDefault) {
    return isLightSurface
        ? (
            top: const Color(0xFF14C974),
            bottom: const Color(0xFF06693B),
            glow: const Color(0xFF28E086),
          )
        : (
            top: const Color(0xFF7BFFBE),
            bottom: const Color(0xFF12B565),
            glow: const Color(0xFF34EB91),
          );
  }
  final hsl = HSLColor.fromColor(atmosphere.glowColor);
  final isNearGray = hsl.saturation < 0.12;
  if (isNearGray) {
    return isLightSurface
        ? (
            top: const Color(0xFF14C974),
            bottom: const Color(0xFF06693B),
            glow: const Color(0xFF28E086),
          )
        : (
            top: const Color(0xFF7BFFBE),
            bottom: const Color(0xFF12B565),
            glow: const Color(0xFF34EB91),
          );
  }
  final sat = hsl.saturation.clamp(0.72, 0.96);
  final top = HSLColor.fromAHSL(
    1.0,
    hsl.hue,
    sat,
    isLightSurface ? 0.44 : 0.72,
  ).toColor();
  final bottom = HSLColor.fromAHSL(
    1.0,
    (hsl.hue + 10.0) % 360.0,
    (sat + 0.04).clamp(0.74, 1.0),
    isLightSurface ? 0.24 : 0.42,
  ).toColor();
  final glow = HSLColor.fromAHSL(
    1.0,
    hsl.hue,
    sat,
    isLightSurface ? 0.52 : 0.60,
  ).toColor();
  return (top: top, bottom: bottom, glow: glow);
}

/// Conditional Gaussian motion-blur wrapper that completely bypasses
/// [ImageFiltered] once [sigmaX] and [sigmaY] settle to zero, keeping steady-
/// state frames completely lag-free while giving transitions silky lens blur.
class _MaybeMotionBlur extends StatelessWidget {
  const _MaybeMotionBlur({
    required this.sigmaX,
    required this.sigmaY,
    required this.child,
  });

  final double sigmaX;
  final double sigmaY;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (sigmaX <= 0.12 && sigmaY <= 0.12) return child;
    return ImageFiltered(
      imageFilter: ImageFilter.blur(
        sigmaX: sigmaX,
        sigmaY: sigmaY,
        tileMode: TileMode.decal,
      ),
      child: child,
    );
  }
}

/// Smooth, lag-free Nightcore Kinetic Flash Lyrics stage featuring:
/// - Soft directional Gaussian blur-in on entrance & dreamy blur-out on exit
///   (bypassed completely once focused so steady playback stays 60/120fps)
/// - Multi-layered atmospheric neon glow with ZERO hard outlines/strokes
/// - Velvet quintic ease-out glide, subtle alternating tilt, and continuous
///   living camera push-in drift
class NightcoreKineticLyricsView extends StatelessWidget {
  const NightcoreKineticLyricsView({
    required this.lineIndex,
    required this.timings,
    required this.clock,
    required this.lineStartMs,
    required this.lineEndMs,
    required this.flashProgress,
    required this.atmosphere,
    required this.adaptiveColorEnabled,
    required this.paperColor,
    required this.reduceMotion,
    required this.compact,
    this.outgoingSplit,
    super.key,
  });

  final int lineIndex;
  final List<NightcoreWordTiming> timings;
  final ValueListenable<double> clock;
  final int lineStartMs;
  final int lineEndMs;
  final double flashProgress;
  final CoverAtmosphere atmosphere;
  final bool adaptiveColorEnabled;
  final Color paperColor;
  final bool reduceMotion;
  final bool compact;
  final NightcorePhraseSplit? outgoingSplit;

  @override
  Widget build(BuildContext context) {
    final isLightSurface = paperColor.computeLuminance() > 0.45;
    final palette = resolveNightcoreHeroGradient(
      atmosphere: atmosphere,
      adaptiveColorEnabled: adaptiveColorEnabled,
      isLightSurface: isLightSurface,
    );

    final leadTimings = <NightcoreWordTiming>[];
    final heroTimings = <NightcoreWordTiming>[];
    for (final w in timings) {
      if (w.isHero) {
        heroTimings.add(w);
      } else {
        leadTimings.add(w);
      }
    }

    final lineDurMs = math.max(950.0, (lineEndMs - lineStartMs).toDouble());

    // Silky quintic entrance + focus-pull blur (7.2 -> 0.0)
    final entranceT = reduceMotion
        ? 1.0
        : Curves.easeOutQuint.transform((flashProgress / 0.64).clamp(0.0, 1.0));
    final blurEase = reduceMotion
        ? 1.0
        : Curves.easeOutCubic.transform((flashProgress / 0.56).clamp(0.0, 1.0));
    final spring = reduceMotion
        ? 1.0
        : evalNightcoreImpactSpring((flashProgress / 0.72).clamp(0.0, 1.0));

    final enterBlurX = reduceMotion ? 0.0 : (1.0 - blurEase) * 7.2;
    final enterBlurY = reduceMotion ? 0.0 : (1.0 - blurEase) * 4.0;
    final enterDy = reduceMotion ? 0.0 : (1.0 - entranceT) * 14.0;
    final enterScale = reduceMotion ? 1.0 : (0.91 + 0.09 * spring);
    final tiltSign = lineIndex.isEven ? -1.0 : 1.0;
    final enterAngle =
        reduceMotion ? 0.0 : tiltSign * 0.022 * (1.0 - entranceT);
    final enterOpacity = reduceMotion
        ? 1.0
        : Curves.easeOut.transform((flashProgress / 0.30).clamp(0.0, 1.0));

    final leadSize = compact ? 13.0 : 14.8;
    final heroBaseSize = compact ? 21.0 : 25.5;
    final heroCombinedLen =
        heroTimings.fold<int>(0, (sum, w) => sum + w.text.length + 1);
    final heroSize = heroCombinedLen > 14
        ? heroBaseSize * 0.78
        : (heroCombinedLen > 10 ? heroBaseSize * 0.88 : heroBaseSize);

    final fullPlain = timings.map((t) => t.text).join(' ');

    return RepaintBoundary(
      child: Semantics(
        label: fullPlain,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            // Dreamy Gaussian blur-out dissolve for the outgoing lyric line
            if (outgoingSplit != null && !reduceMotion && flashProgress < 0.62)
              IgnorePointer(
                child: _buildOutgoingGhost(
                  context: context,
                  split: outgoingSplit!,
                  exitT: Curves.easeOutCubic.transform(
                    (flashProgress / 0.62).clamp(0.0, 1.0),
                  ),
                  leadSize: leadSize,
                  heroSize: heroSize * 0.94,
                  palette: palette,
                  isLightSurface: isLightSurface,
                ),
              ),

            // Active two-tier glowing kinetic lyric with smooth focus-pull blur
            _KineticMotion(
              clock: clock,
              motion: (ms) {
                final drift = reduceMotion
                    ? 0.0
                    : Curves.easeInOutSine.transform(
                        ((ms - lineStartMs) / lineDurMs).clamp(0.0, 1.0),
                      );
                return (
                  dy: enterDy - 2.6 * drift,
                  angle: enterAngle,
                  scale: enterScale * (1 + 0.044 * drift),
                  opacity: 1.0
                );
              },
              child: Opacity(
                opacity: enterOpacity,
                child: _MaybeMotionBlur(
                  sigmaX: enterBlurX,
                  sigmaY: enterBlurY,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // Tier 1: Smooth glowing bold italic lead-in words
                      if (leadTimings.isNotEmpty)
                        Wrap(
                          spacing: 4.5,
                          runSpacing: 1.5,
                          children: [
                            for (final word in leadTimings)
                              _NightcoreLeadWord(
                                word: word,
                                clock: clock,
                                fontSize: leadSize,
                                bottomColor: palette.bottom,
                                glowColor: palette.glow,
                                isLightSurface: isLightSurface,
                                reduceMotion: reduceMotion,
                              ),
                          ],
                        ),
                      if (leadTimings.isNotEmpty && heroTimings.isNotEmpty)
                        SizedBox(height: compact ? 1.5 : 2.5),

                      // Tier 2: Giant ALL-CAPS radiant glowing gradient hero words
                      if (heroTimings.isNotEmpty)
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.baseline,
                            textBaseline: TextBaseline.alphabetic,
                            children: [
                              for (var i = 0; i < heroTimings.length; i++) ...[
                                if (i > 0) const SizedBox(width: 6),
                                _NightcoreHeroWord(
                                  word: heroTimings[i],
                                  clock: clock,
                                  fontSize: heroSize,
                                  topColor: palette.top,
                                  bottomColor: palette.bottom,
                                  glowColor: palette.glow,
                                  isLightSurface: isLightSurface,
                                  reduceMotion: reduceMotion,
                                ),
                              ],
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildOutgoingGhost({
    required BuildContext context,
    required NightcorePhraseSplit split,
    required double exitT,
    required double leadSize,
    required double heroSize,
    required ({Color top, Color bottom, Color glow}) palette,
    required bool isLightSurface,
  }) {
    final opacity = ((1.0 - exitT) * 0.46).clamp(0.0, 1.0);
    final blurX = exitT * 9.0;
    final blurY = exitT * 5.2;
    return Transform(
      alignment: Alignment.centerLeft,
      transform: Matrix4.identity()
        ..translateByDouble(0.0, -16.0 * exitT, 0.0, 1.0)
        ..scaleByDouble(
          1.03 - 0.07 * exitT,
          1.03 - 0.07 * exitT,
          1.0,
          1.0,
        ),
      child: Opacity(
        opacity: opacity,
        child: _MaybeMotionBlur(
          sigmaX: blurX,
          sigmaY: blurY,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (split.hasLead)
                Text(
                  split.leadText,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.titleSmall?.copyWith(
                    fontSize: leadSize,
                    fontWeight: FontWeight.w800,
                    fontStyle: FontStyle.italic,
                    color: (isLightSurface
                            ? const Color(0xFF161619)
                            : Colors.white)
                        .withAlpha(170),
                    height: 1.08,
                  ),
                ),
              if (split.heroWords.isNotEmpty)
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    split.heroText,
                    maxLines: 1,
                    style: context.text.headlineSmall?.copyWith(
                      fontSize: heroSize,
                      fontWeight: FontWeight.w900,
                      letterSpacing: -0.7,
                      color: palette.bottom.withAlpha(165),
                      height: 1.02,
                      shadows: [
                        Shadow(
                          offset: Offset.zero,
                          blurRadius: 14,
                          color: palette.glow.withAlpha(110),
                        ),
                      ],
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

class _NightcoreLeadWord extends StatelessWidget {
  const _NightcoreLeadWord({
    required this.word,
    required this.clock,
    required this.fontSize,
    required this.bottomColor,
    required this.glowColor,
    required this.isLightSurface,
    required this.reduceMotion,
  });

  final NightcoreWordTiming word;
  final ValueListenable<double> clock;
  final double fontSize;
  final Color bottomColor;
  final Color glowColor;
  final bool isLightSurface;
  final bool reduceMotion;

  @override
  Widget build(BuildContext context) {
    final textColor = isLightSurface
        ? (Color.lerp(const Color(0xFF14151B), bottomColor, 0.26) ??
            const Color(0xFF14151B))
        : Colors.white;

    final baseStyle = (context.text.titleSmall ?? const TextStyle()).copyWith(
      fontSize: fontSize,
      fontWeight: FontWeight.w800,
      fontStyle: FontStyle.italic,
      letterSpacing: -0.25,
      height: 1.14,
      color: textColor,
      shadows: [
        Shadow(
          offset: Offset.zero,
          blurRadius: 6.0,
          color: glowColor.withAlpha(isLightSurface ? 135 : 175),
        ),
        Shadow(
          offset: Offset.zero,
          blurRadius: 15.0,
          color: glowColor.withAlpha(isLightSurface ? 72 : 115),
        ),
        Shadow(
          offset: const Offset(0, 1.2),
          blurRadius: 4.0,
          color: isLightSurface
              ? Colors.white.withAlpha(140)
              : const Color(0x66000000),
        ),
      ],
    );

    return _KineticMotion(
      clock: clock,
      bottom: true,
      motion: (ms) => _wordMotion(ms - word.startMs, false, reduceMotion),
      child: Text(
        word.text,
        maxLines: 1,
        softWrap: false,
        style: baseStyle,
      ),
    );
  }
}

class _NightcoreHeroWord extends StatelessWidget {
  const _NightcoreHeroWord({
    required this.word,
    required this.clock,
    required this.fontSize,
    required this.topColor,
    required this.bottomColor,
    required this.glowColor,
    required this.isLightSurface,
    required this.reduceMotion,
  });

  final NightcoreWordTiming word;
  final ValueListenable<double> clock;
  final double fontSize;
  final Color topColor;
  final Color bottomColor;
  final Color glowColor;
  final bool isLightSurface;
  final bool reduceMotion;

  @override
  Widget build(BuildContext context) {
    final label = word.text.toUpperCase();
    final baseStyle =
        (context.text.headlineSmall ?? const TextStyle()).copyWith(
      fontSize: fontSize,
      fontWeight: FontWeight.w900,
      letterSpacing: -0.65,
      height: 1.04,
    );

    final fillShader = LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: <Color>[topColor, bottomColor],
    ).createShader(Rect.fromLTWH(0, 0, 220, fontSize * 1.18));

    return _KineticMotion(
      clock: clock,
      motion: (ms) => _wordMotion(ms - word.startMs, true, reduceMotion),
      child: Stack(
        children: [
          // Layer 1: Multi-tiered soft atmospheric neon glow (zero hard stroke!)
          Text(
            label,
            maxLines: 1,
            softWrap: false,
            style: baseStyle.copyWith(
              color: Colors.transparent,
              shadows: [
                Shadow(
                  offset: Offset.zero,
                  blurRadius: 6.5,
                  color: glowColor.withAlpha(isLightSurface ? 165 : 210),
                ),
                Shadow(
                  offset: Offset.zero,
                  blurRadius: 16.0,
                  color: glowColor.withAlpha(isLightSurface ? 98 : 145),
                ),
                Shadow(
                  offset: Offset.zero,
                  blurRadius: 28.0,
                  color: glowColor.withAlpha(isLightSurface ? 48 : 82),
                ),
                Shadow(
                  offset: const Offset(0, 2.0),
                  blurRadius: 6.0,
                  color: isLightSurface
                      ? const Color(0x34000000)
                      : const Color(0x66000000),
                ),
              ],
            ),
          ),
          // Layer 2: Direct GPU vertical gradient fill
          Text(
            label,
            maxLines: 1,
            softWrap: false,
            style: baseStyle.copyWith(
              foreground: Paint()..shader = fillShader,
            ),
          ),
        ],
      ),
    );
  }
}

typedef _Motion = ({double dy, double angle, double scale, double opacity});

_Motion _wordMotion(double elapsed, bool hero, bool reduced) {
  if (reduced) return (dy: 0, angle: 0, scale: 1, opacity: 1);
  final t = (elapsed / (hero ? 310 : 260)).clamp(0.0, 1.0);
  final ease = Curves.easeOutQuint.transform(t);
  final spring = evalNightcoreImpactSpring(t);
  final waiting = elapsed < (hero ? -55 : -45);
  return (
    angle: 0,
    dy: waiting ? (hero ? 8.0 : 6.0) : (1 - ease) * (hero ? 11.0 : 7.5),
    scale:
        hero ? (waiting ? 0.90 : 0.86 + 0.14 * spring) : 0.93 + 0.07 * spring,
    opacity: hero
        ? (waiting ? 0.20 : 0.24 + 0.76 * ease)
        : (waiting ? 0.24 : 0.26 + 0.74 * ease),
  );
}

class _KineticMotion extends SingleChildRenderObjectWidget {
  const _KineticMotion({
    required this.clock,
    required this.motion,
    this.bottom = false,
    required super.child,
  });
  final ValueListenable<double> clock;
  final _Motion Function(double) motion;
  final bool bottom;

  @override
  _MotionBox createRenderObject(BuildContext context) => _MotionBox(this);

  @override
  void updateRenderObject(BuildContext context, _MotionBox renderObject) {
    renderObject.update(this);
  }
}

class _MotionBox extends RenderProxyBox {
  _MotionBox(this.config);
  final _transform = LayerHandle<TransformLayer>();
  final _opacity = LayerHandle<OpacityLayer>();

  @override
  void dispose() {
    _transform.layer = null;
    _opacity.layer = null;
    super.dispose();
  }

  _KineticMotion config;

  void update(_KineticMotion next) {
    if (attached && next.clock != config.clock) {
      config.clock.removeListener(markNeedsPaint);
      next.clock.addListener(markNeedsPaint);
    }
    config = next;
    markNeedsPaint();
  }

  @override
  bool get alwaysNeedsCompositing => true;

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    config.clock.addListener(markNeedsPaint);
  }

  @override
  void detach() {
    config.clock.removeListener(markNeedsPaint);
    super.detach();
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final state = config.motion(config.clock.value);
    final pivot = config.bottom ? size.height : size.height / 2;
    final matrix = Matrix4.identity()
      ..translateByDouble(0, pivot + state.dy, 0, 1)
      ..rotateZ(state.angle)
      ..scaleByDouble(state.scale, state.scale, 1, 1)
      ..translateByDouble(0, -pivot, 0, 1);
    _transform.layer = context.pushTransform(
      needsCompositing,
      offset,
      matrix,
      (ctx, origin) {
        if (state.opacity < 1) {
          _opacity.layer = ctx.pushOpacity(
            origin,
            (state.opacity * 255).round(),
            super.paint,
            oldLayer: _opacity.layer,
          );
        } else {
          _opacity.layer = null;
          super.paint(ctx, origin);
        }
      },
      oldLayer: _transform.layer,
    );
  }
}
