import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/models/music_style.dart';
import '../../core/models/media_track.dart';
import '../../core/providers/skift_providers.dart';
import '../../core/stats/listening_stats_service.dart';
import '../../core/theme/skift_scroll_behavior.dart';
import '../../core/theme/skift_theme.dart';
import '../../shared/widgets/classic_backdrop.dart';
import '../../shared/widgets/classic_heading.dart';
import '../../shared/widgets/animated_playing_bars.dart';
import '../../shared/widgets/genre_character_kit.dart';
import '../../shared/widgets/jigg_icon.dart';
import '../../shared/widgets/minx_m3e_kit.dart';
import '../../shared/widgets/rolling_number_text.dart';
import '../../shared/widgets/track_artwork.dart';
import '../deck/widgets/sound_lab_minimal_widgets.dart';
import '../shell/widgets/apple_x_dock.dart'
    show AppleXGlassCapsule, appleXAccent;
import 'listening_journal_page.dart';
import 'listening_artist_portrait.dart';
import 'listening_stats_sheet.dart';

part 'apple_x_listening_stats.dart';
part 'classic_listening_stats.dart';

/// Resolved surface and ink tokens for [ListeningStatsSection] so it blends
/// seamlessly across Classic, MinimalX, and Material 3 Expressive
/// in both dark and light modes.
class _StatsPalette {
  const _StatsPalette._({
    required this.isDark,
    this.isAppleX = false,
    required this.isMinx,
    required this.isExpressive,
    required this.canvas,
    required this.card,
    required this.innerCard,
    required this.border,
    required this.ink,
    required this.muted,
    required this.accent,
    required this.cardRadius,
    required this.innerRadius,
  });

  factory _StatsPalette.of(BuildContext context) {
    final tokens = context.tokens;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isMinx = tokens.isMinxM3e;
    final isExpressive = tokens.isMaterial3Expressive;

    if (tokens.isAppleX) {
      return _StatsPalette._(
        isAppleX: true,
        isDark: isDark,
        isMinx: false,
        isExpressive: false,
        canvas: isDark ? Colors.black : const Color(0xfff2f2f7),
        card: isDark ? const Color(0xff1c1c1e) : Colors.white,
        innerCard: isDark ? const Color(0xff2c2c2e) : const Color(0xffededf2),
        border: isDark ? Colors.white12 : Colors.black12,
        ink: isDark ? Colors.white : const Color(0xff161618),
        muted: isDark ? const Color(0xffb0b0b8) : const Color(0xff606068),
        accent: appleXAccent(context),
        cardRadius: 24,
        innerRadius: 15,
      );
    }
    final canvas = isMinx ? MinxPalette.canvas(context) : tokens.canvas;
    final card = isMinx ? MinxPalette.groupedSurface(context) : tokens.surface;
    final innerCard =
        isMinx ? MinxPalette.elevatedFill(context) : tokens.surfaceHigh;
    final border = isMinx
        ? MinxPalette.glassBorder(context)
        : tokens.border.withAlpha(105);
    final ink = isMinx ? MinxPalette.label(context) : tokens.ink;
    final muted =
        isMinx ? MinxPalette.secondaryLabel(context) : tokens.inkMuted;
    final accent = isMinx && isExpressive
        ? MinxPalette.expressivePrimary(context)
        : (isMinx
            ? tokens.accent
            : isDark
                ? const Color(0xffffb588)
                : const Color(0xff984112));

    return _StatsPalette._(
      isDark: isDark,
      isMinx: isMinx,
      isExpressive: isExpressive,
      canvas: canvas,
      card: card,
      innerCard: innerCard,
      border: border,
      ink: ink,
      muted: muted,
      accent: accent,
      cardRadius: isMinx ? (isExpressive ? 24.0 : 18.0) : 26.0,
      innerRadius: isMinx ? (isExpressive ? 18.0 : 13.0) : 16.0,
    );
  }

  final bool isDark;
  bool get isClassic => !isMinx && !isAppleX;
  final bool isAppleX;
  final bool isMinx;
  final bool isExpressive;
  final Color canvas;
  final Color card;
  final Color innerCard;
  final Color border;
  final Color ink;
  final Color muted;
  final Color accent;
  final double cardRadius;
  final double innerRadius;
}

/// Full-screen route wrapper around [ListeningStatsSection] for entry points
/// outside Library (such as Settings) so Listening Stats never appears inside a
/// cramped bottom modal sheet.
class ListeningStatsPage extends StatelessWidget {
  const ListeningStatsPage({super.key});

  static Future<void> open(BuildContext context) {
    return Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => const ListeningStatsPage(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = _StatsPalette.of(context);
    return Scaffold(
      backgroundColor: palette.canvas == Colors.transparent
          ? context.tokens.canvas
          : palette.canvas,
      body: ListeningStatsSection(
        onBack: () => Navigator.of(context).maybePop(),
        bottomPadding: MediaQuery.paddingOf(context).bottom + 36,
      ),
    );
  }
}

/// Standalone full-view Listening Stats section rendered inline inside Library
/// (both MinX-M3E and Classic/LiquidGlass modes) or inside [ListeningStatsPage].
class ListeningStatsSection extends ConsumerStatefulWidget {
  const ListeningStatsSection({
    required this.onBack,
    this.bottomPadding,
    super.key,
  });

  final VoidCallback onBack;
  final double? bottomPadding;

  @override
  ConsumerState<ListeningStatsSection> createState() =>
      _ListeningStatsSectionState();
}

class _ListeningStatsSectionState extends ConsumerState<ListeningStatsSection>
    with SingleTickerProviderStateMixin {
  late final AnimationController _entranceCtrl;
  int? _selectedDayIndex;
  int? _selectedHour;
  bool _showAllArtists = false;
  bool _showAllTracks = false;

  @override
  void initState() {
    super.initState();
    _entranceCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 520),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final reduceMotion = ref.read(appSettingsProvider).reduceMotion;
      if (reduceMotion) {
        _entranceCtrl.value = 1.0;
      } else {
        _entranceCtrl.forward(from: 0.0);
      }
    });
  }

  @override
  void dispose() {
    _entranceCtrl.dispose();
    super.dispose();
  }

  Future<void> _confirmReset(BuildContext context) async {
    final tokens = context.tokens;
    final palette = _StatsPalette.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor:
            palette.isMinx || palette.isAppleX ? palette.card : tokens.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
          side: BorderSide(color: palette.border),
        ),
        title: Text(
          'Reset listening stats?',
          style: context.text.titleLarge?.copyWith(
            fontWeight: FontWeight.w800,
            color: palette.ink,
          ),
        ),
        content: Text(
          'This clears your listening time, play counts, streaks, top rankings and listening journal, including notes and moods on this device.',
          style: context.text.bodyMedium?.copyWith(color: palette.muted),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text('Cancel', style: TextStyle(color: palette.muted)),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: SkiftPalette.coralRed,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Reset'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      HapticFeedback.mediumImpact();
      await Future.wait([
        ref.read(listeningStatsProvider.notifier).clearAllStats(),
        ref.read(personalLibraryProvider.notifier).clearJournal(),
      ]);
      if (mounted) {
        setState(() {
          _selectedDayIndex = null;
          _selectedHour = null;
          _showAllArtists = false;
          _showAllTracks = false;
        });
      }
    }
  }

  Widget _stagger(int index, bool reduceMotion, Widget child) {
    if (reduceMotion) return child;
    final start = (index * 0.08).clamp(0.0, 0.55);
    final end = (start + 0.45).clamp(0.25, 1.0);
    final interval = Interval(start, end, curve: Curves.easeOutCubic);
    return AnimatedBuilder(
      animation: _entranceCtrl,
      child: RepaintBoundary(child: child),
      builder: (context, c) {
        final v = interval.transform(_entranceCtrl.value);
        return Opacity(
          opacity: v,
          child: Transform.translate(
            offset: Offset(0, (1.0 - v) * 14.0),
            child: c,
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = _StatsPalette.of(context);
    final reduceMotion =
        (!palette.isMinx && MediaQuery.disableAnimationsOf(context)) ||
            ref.watch(
              appSettingsProvider.select((s) => s.reduceMotion),
            );
    if (reduceMotion && _entranceCtrl.value != 1.0) {
      _entranceCtrl.value = 1.0;
    }

    final statsState = ref.watch(listeningStatsProvider);
    final range = ref.watch(listeningStatsRangeProvider);
    final summary = statsState.currentSummary(range);
    final tasteProfile = ref.watch(listeningTasteProvider).profile;
    final playback = ref.watch(
      audioControllerProvider.select(
        (s) => (trackId: s.currentTrack?.id, isPlaying: s.isPlaying),
      ),
    );

    final topArtist = summary.topArtist;
    final personaSpec = GenreCharacterCatalog.match(
      summary.topGenre ??
          (tasteProfile.genres.isNotEmpty ? tasteProfile.genres.first : null),
      fallbacks: [
        if (topArtist != null) topArtist.name,
        ...tasteProfile.genres,
        ...tasteProfile.artists,
      ],
    );
    final personaSubtitle = tasteProfile.genres.isNotEmpty
        ? 'Led by ${tasteProfile.genres.take(2).join(' · ')}'
        : topArtist != null
            ? 'Shaped by ${context.musicArtist(topArtist.name)}'
            : 'Play music to evolve your sound profile';

    final bottomClearance = widget.bottomPadding ??
        (palette.isMinx
            ? MinxPalette.bottomScrollClearance(context)
            : MediaQuery.paddingOf(context).bottom + 188);

    final topArtistsVisibleCount = _showAllArtists
        ? math.min(10, summary.topArtists.length)
        : math.min(5, summary.topArtists.length);
    final topTracksVisibleCount = _showAllTracks
        ? math.min(10, summary.topTracks.length)
        : math.min(6, summary.topTracks.length);

    return ColoredBox(
      key: const Key('listening_stats_standalone_section'),
      color: palette.canvas,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final wide = constraints.maxWidth >= 680;
          final hPad = wide ? 28.0 : 18.0;

          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 760),
              child: Column(
                children: [
                  // 1. Standalone Section Header
                  _ListeningStatsTopBar(
                    palette: palette,
                    summary: summary,
                    reduceMotion: reduceMotion,
                    range: range,
                    onBack: widget.onBack,
                  ),

                  // 2. Smooth Sliding Timeframe Selector
                  Padding(
                    padding: EdgeInsets.fromLTRB(hPad, 4, hPad, 12),
                    child: _SlidingTimeframeBar(
                      palette: palette,
                      selected: range,
                      reduceMotion: reduceMotion,
                      onSelect: (next) {
                        if (next == range) return;
                        HapticFeedback.selectionClick();
                        setState(() {
                          _selectedDayIndex = null;
                          _selectedHour = null;
                        });
                        ref.read(listeningStatsRangeProvider.notifier).state =
                            next;
                      },
                    ),
                  ),

                  // 3. Scrollable Editorial Telemetry Canvas
                  Expanded(
                    child: CustomScrollView(
                      key: const Key('listening_stats_scroll_view'),
                      primary: false,
                      physics: SkiftScrollPhysics.vertical,
                      slivers: [
                        SliverPadding(
                          padding: EdgeInsets.fromLTRB(
                            hPad,
                            4,
                            hPad,
                            bottomClearance,
                          ),
                          sliver: SliverList.list(
                            children: [
                              if (palette.isAppleX)
                                _AppleXOverview(
                                  key: ValueKey(range),
                                  palette: palette,
                                  summary: summary,
                                  stats: statsState,
                                  reduceMotion: reduceMotion,
                                )
                              else ...[
                                // Hero Listening Pulse Card
                                _stagger(
                                  0,
                                  reduceMotion,
                                  _ListeningPulseHeroCard(
                                    palette: palette,
                                    summary: summary,
                                    range: range,
                                    personaSpec: personaSpec,
                                    personaSubtitle: personaSubtitle,
                                    reduceMotion: reduceMotion,
                                  ),
                                ),
                                const SizedBox(height: 14),

                                // 2x2 Visual Insight Bento Grid
                                _stagger(
                                  1,
                                  reduceMotion,
                                  _InsightsBentoGrid(
                                    palette: palette,
                                    summary: summary,
                                    personaSpec: personaSpec,
                                    personaSubtitle: personaSubtitle,
                                    reduceMotion: reduceMotion,
                                  ),
                                ),
                                const SizedBox(height: 22),
                              ],
                              if (!palette.isAppleX || summary.hasData) ...[
                                // Interactive 7-Day Listening Rhythm + 24H Clock
                                _stagger(
                                  2,
                                  reduceMotion,
                                  Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      _SectionHeading(
                                        palette: palette,
                                        overline: 'ACTIVITY',
                                        title: palette.isAppleX
                                            ? 'Listening by Hour'
                                            : 'Listening Rhythm',
                                        trailing: summary.hasData
                                            ? 'Tap to inspect'
                                            : null,
                                      ),
                                      const SizedBox(height: 10),
                                      if (!palette.isAppleX) ...[
                                        _InteractiveWeeklyRhythmCard(
                                          palette: palette,
                                          buckets: summary.last7Days,
                                          peakDay: summary.peakDay,
                                          activeDays: summary.activeDays,
                                          selectedIndex: _selectedDayIndex,
                                          reduceMotion: reduceMotion,
                                          onSelectDay: (idx) {
                                            HapticFeedback.selectionClick();
                                            setState(() {
                                              _selectedDayIndex =
                                                  _selectedDayIndex == idx
                                                      ? null
                                                      : idx;
                                            });
                                          },
                                        ),
                                        const SizedBox(height: 12),
                                      ],
                                      _InteractiveHourlyClockCard(
                                        palette: palette,
                                        hourly: summary.hourlyDistribution,
                                        peakHour: summary.peakHour,
                                        peakWindowLabel:
                                            summary.peakWindowLabel,
                                        selectedHour: _selectedHour,
                                        onSelectHour: (hour) {
                                          if (_selectedHour != hour) {
                                            HapticFeedback.selectionClick();
                                          }
                                          setState(() {
                                            _selectedHour = hour;
                                          });
                                        },
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 24),

                                // Top Artists Spotlight + Ranked List
                                _stagger(
                                  3,
                                  reduceMotion,
                                  Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      _SectionHeading(
                                        palette: palette,
                                        overline: 'RANKING',
                                        title: 'Top Artists',
                                        trailing: summary.uniqueArtists > 0
                                            ? '${summary.uniqueArtists} total'
                                            : null,
                                      ),
                                      const SizedBox(height: 10),
                                      if (summary.topArtists.isEmpty)
                                        _StatsEmptyCard(
                                          palette: palette,
                                          glyph: StatsGlyph.totalPlays,
                                          title: 'No artist rankings yet',
                                          message:
                                              'Play tracks across YT Music, SoundCloud, or Device Files to rank your top artists.',
                                        )
                                      else
                                        _TopArtistsShowcaseCard(
                                          palette: palette,
                                          artists: summary.topArtists
                                              .take(topArtistsVisibleCount)
                                              .toList(growable: false),
                                          totalCount: summary.topArtists.length,
                                          totalListenedSec:
                                              summary.totalListenedSec,
                                          totalPlays: summary.totalPlays,
                                          expanded: _showAllArtists,
                                          reduceMotion: reduceMotion,
                                          onToggleExpanded:
                                              summary.topArtists.length > 5
                                                  ? () {
                                                      HapticFeedback
                                                          .selectionClick();
                                                      setState(() {
                                                        _showAllArtists =
                                                            !_showAllArtists;
                                                      });
                                                    }
                                                  : null,
                                        ),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 24),

                                // Most Played Tracks with Quick Play Mix CTA
                                _stagger(
                                  4,
                                  reduceMotion,
                                  Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      _SectionHeading(
                                        palette: palette,
                                        overline: 'ON REPEAT',
                                        title: 'Most Played Tracks',
                                        actionLabel:
                                            summary.topTracks.isNotEmpty
                                                ? 'Play all'
                                                : null,
                                        onAction: summary.topTracks.isNotEmpty
                                            ? () {
                                                HapticFeedback.selectionClick();
                                                final queue = summary.topTracks
                                                    .map(
                                                      (t) => t.toMediaTrack(),
                                                    )
                                                    .toList(growable: false);
                                                ref
                                                    .read(
                                                      audioControllerProvider
                                                          .notifier,
                                                    )
                                                    .playTrack(
                                                      queue.first,
                                                      queue: queue,
                                                    );
                                              }
                                            : null,
                                      ),
                                      const SizedBox(height: 10),
                                      if (summary.topTracks.isEmpty)
                                        _StatsEmptyCard(
                                          palette: palette,
                                          glyph: StatsGlyph.timeListened,
                                          title: 'Nothing on repeat yet',
                                          message:
                                              'Your most replayed tracks will appear here with real play counts and listening time.',
                                        )
                                      else
                                        _TopTracksShowcaseCard(
                                          palette: palette,
                                          tracks: summary.topTracks
                                              .take(topTracksVisibleCount)
                                              .toList(growable: false),
                                          allTopTracks: summary.topTracks,
                                          currentTrackId: playback.trackId,
                                          isPlaying: playback.isPlaying,
                                          expanded: _showAllTracks,
                                          onToggleExpanded:
                                              summary.topTracks.length > 6
                                                  ? () {
                                                      HapticFeedback
                                                          .selectionClick();
                                                      setState(() {
                                                        _showAllTracks =
                                                            !_showAllTracks;
                                                      });
                                                    }
                                                  : null,
                                          onPlayTrack: (item, queue) {
                                            HapticFeedback.selectionClick();
                                            ref
                                                .read(
                                                  audioControllerProvider
                                                      .notifier,
                                                )
                                                .playTrack(
                                                  item.toMediaTrack(),
                                                  queue: queue,
                                                );
                                          },
                                        ),
                                    ],
                                  ),
                                ),

                                // Sources & Genre DNA Breakdown
                                if (summary.providerBreakdown.isNotEmpty ||
                                    summary.genreBreakdown.isNotEmpty) ...[
                                  const SizedBox(height: 24),
                                  _stagger(
                                    5,
                                    reduceMotion,
                                    Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        _SectionHeading(
                                          palette: palette,
                                          overline: 'TASTE & SOURCES',
                                          title: 'Where You Listen',
                                        ),
                                        const SizedBox(height: 10),
                                        _SourcesAndGenresCard(
                                          palette: palette,
                                          providers: summary.providerBreakdown,
                                          genres: summary.genreBreakdown,
                                        ),
                                      ],
                                    ),
                                  ),
                                ],

                                // Recent Activity Timeline
                                if (summary.recentEvents.isNotEmpty) ...[
                                  const SizedBox(height: 24),
                                  _stagger(
                                    6,
                                    reduceMotion,
                                    Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        _SectionHeading(
                                          palette: palette,
                                          overline: 'TIMELINE',
                                          title: 'Recently Tracked',
                                          trailing:
                                              '${summary.recentEvents.length} sessions',
                                        ),
                                        const SizedBox(height: 10),
                                        _RecentSessionsCard(
                                          palette: palette,
                                          events: summary.recentEvents
                                              .take(5)
                                              .toList(growable: false),
                                          currentTrackId: playback.trackId,
                                          onPlayEvent: (ev) {
                                            HapticFeedback.selectionClick();
                                            final track = MediaTrack(
                                              id: ev.trackId,
                                              title: ev.title,
                                              artist: ev.artist,
                                              provider: ev.provider,
                                              videoId: ev.videoId,
                                              artworkUrl: ev.artworkUrl,
                                              localCoverPath: ev.localCoverPath,
                                              durationSec: ev.durationSec,
                                              isLive: ev.isLive,
                                            );
                                            ref
                                                .read(
                                              audioControllerProvider.notifier,
                                            )
                                                .playTrack(
                                              track,
                                              queue: [track],
                                            );
                                          },
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ], // Reset Control
                              if (statsState.lifetimePlays > 0 ||
                                  statsState.lifetimeListenedSec > 0) ...[
                                const SizedBox(height: 26),
                                Center(
                                  child: JiggTapRegion(
                                    child: OutlinedButton.icon(
                                      key: const Key(
                                        'listening_stats_reset_button',
                                      ),
                                      onPressed: () => _confirmReset(context),
                                      style: OutlinedButton.styleFrom(
                                        foregroundColor: palette.muted,
                                        side: BorderSide(
                                          color: palette.border,
                                          width: 0.85,
                                        ),
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 16,
                                          vertical: 10,
                                        ),
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(
                                            999,
                                          ),
                                        ),
                                      ),
                                      icon: JiggAnimatedChild(
                                        motion: JiggMotion.fullSpin,
                                        child: StatsSvgIcon(
                                          StatsGlyph.reset,
                                          size: 14.5,
                                          color: palette.muted,
                                        ),
                                      ),
                                      label: Text(
                                        'Reset listening stats',
                                        style: context.text.bodySmall?.copyWith(
                                          color: palette.muted,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ).withClassicArt(context),
    );
  }
}

class _ListeningStatsTopBar extends StatelessWidget {
  const _ListeningStatsTopBar({
    required this.palette,
    required this.reduceMotion,
    required this.summary,
    required this.range,
    required this.onBack,
  });

  final _StatsPalette palette;
  final ListeningStatsSummary summary;
  final ListeningStatsRange range;
  final bool reduceMotion;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    if (palette.isAppleX) {
      return _AppleXStatsHeader(palette: palette, onBack: onBack);
    }
    return SafeArea(
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 10, 18, 8),
        child: Row(
          children: [
            if (palette.isMinx)
              MinxGlassIconButton(
                key: const Key('listening_stats_back_button'),
                icon: Icons.arrow_back_rounded,
                tooltip: 'Back to Library',
                onTap: onBack,
              )
            else
              SoundLabBackButton(
                key: const Key('listening_stats_back_button'),
                onTap: onBack,
              ),
            const SizedBox(width: 11),
            Expanded(
              child: palette.isClassic
                  ? const ClassicHeading('Listening Stats')
                  : Text(
                      'Listening Stats',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.text.titleLarge?.copyWith(
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.45,
                        color: palette.ink,
                      ),
                    ),
            ),
            if (summary.currentStreakDays > 0) ...[
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5.5,
                ),
                decoration: BoxDecoration(
                  color: tokens.sunnyYellow.withAlpha(
                    palette.isDark ? 28 : 34,
                  ),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: tokens.sunnyYellow.withAlpha(
                      palette.isDark ? 88 : 110,
                    ),
                    width: 0.8,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    StatsSvgIcon(
                      StatsGlyph.dayStreak,
                      size: 13,
                      color: palette.isDark
                          ? tokens.sunnyYellow
                          : const Color(0xFFB47800),
                    ),
                    const SizedBox(width: 4),
                    RollingNumberText(
                      key: const Key('listening_stats_header_streak'),
                      text: '${summary.currentStreakDays}D',
                      reduceMotion: palette.isClassic && reduceMotion,
                      duration: const Duration(milliseconds: 780),
                      delay: const Duration(milliseconds: 90),
                      style: TextStyle(
                        fontFamily: 'Urbanist',
                        color: palette.isDark
                            ? tokens.sunnyYellow
                            : const Color(0xFF8A5A00),
                        fontSize: 11.5,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.2,
                        height: 1.0,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _SlidingTimeframeBar extends StatelessWidget {
  const _SlidingTimeframeBar({
    required this.palette,
    required this.selected,
    required this.reduceMotion,
    required this.onSelect,
  });

  final _StatsPalette palette;
  final ListeningStatsRange selected;
  final bool reduceMotion;
  final ValueChanged<ListeningStatsRange> onSelect;

  @override
  Widget build(BuildContext context) {
    if (palette.isAppleX) {
      return _AppleXRangeBar(
        palette: palette,
        selected: selected,
        reduceMotion: reduceMotion,
        onSelect: onSelect,
      );
    }
    const values = ListeningStatsRange.values;
    final selectedIndex = values.indexOf(selected);
    final alignX = values.length <= 1
        ? 0.0
        : -1.0 + (2.0 * selectedIndex / (values.length - 1));

    return Container(
      height: palette.isClassic ? 48 : 42,
      padding: const EdgeInsets.all(3.5),
      decoration: BoxDecoration(
        color: palette.isClassic
            ? (palette.card)
            : SoundLabMinimalPalette.capsuleFill(context),
        borderRadius: palette.isClassic
            ? (BorderRadius.circular(24))
            : BorderRadius.circular(21),
        border: Border.all(color: palette.border, width: 0.75),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final thumbWidth = constraints.maxWidth / values.length;
          return Stack(
            children: [
              AnimatedAlign(
                duration: reduceMotion
                    ? Duration.zero
                    : const Duration(milliseconds: 220),
                curve: Curves.easeOutCubic,
                alignment: Alignment(alignX, 0),
                child: Container(
                  width: thumbWidth,
                  height: double.infinity,
                  decoration: BoxDecoration(
                    color: palette.isClassic
                        ? (context.tokens.classicControl)
                        : SoundLabMinimalPalette.capsuleActiveFill(context),
                    borderRadius: palette.isClassic
                        ? (BorderRadius.circular(21))
                        : BorderRadius.circular(17.5),
                    border: Border.all(
                      color: palette.ink.withAlpha(palette.isDark ? 24 : 16),
                      width: 0.6,
                    ),
                  ),
                ),
              ),
              Row(
                children: values.map((r) {
                  final active = r == selected;
                  return Expanded(
                    child: GestureDetector(
                      key: Key('detail_stats_range_${r.name}'),
                      behavior: HitTestBehavior.opaque,
                      onTap: () => onSelect(r),
                      child: Center(
                        child: AnimatedDefaultTextStyle(
                          duration: reduceMotion
                              ? Duration.zero
                              : const Duration(milliseconds: 160),
                          style: (context.text.bodySmall ?? const TextStyle())
                              .copyWith(
                            color: palette.isClassic
                                ? (active
                                    ? context.tokens.onClassicControl
                                    : palette.muted)
                                : active
                                    ? palette.ink
                                    : palette.muted,
                            fontWeight:
                                active ? FontWeight.w800 : FontWeight.w600,
                            fontSize: palette.isClassic ? 13 : 12,
                          ),
                          child: Text(
                            r.fullLabel,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                    ),
                  );
                }).toList(growable: false),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _ListeningPulseHeroCard extends StatelessWidget {
  const _ListeningPulseHeroCard({
    required this.palette,
    required this.summary,
    required this.range,
    required this.personaSpec,
    required this.personaSubtitle,
    required this.reduceMotion,
  });

  final _StatsPalette palette;
  final ListeningStatsSummary summary;
  final ListeningStatsRange range;
  final GenreCharacterSpec personaSpec;
  final String personaSubtitle;
  final bool reduceMotion;

  @override
  Widget build(BuildContext context) {
    final classic = palette.isClassic;
    final dark = palette.isDark;
    final ink = classic
        ? (dark ? const Color(0xfffff3e9) : const Color(0xff38160c))
        : dark
            ? Colors.white
            : const Color(0xFF18162D);
    final secondary = classic
        ? (dark ? const Color(0xffffdac9) : const Color(0xff663321))
        : dark
            ? const Color(0xFFE1DFF1)
            : const Color(0xFF413C58);
    final accent = classic
        ? palette.accent
        : dark
            ? const Color(0xFFD0C3FF)
            : const Color(0xFF554097);
    final artist = summary.topArtist;
    final days = summary.activeDays;
    final average =
        ListeningStatsFormatter.formatDuration(summary.averageDailySec);
    final dayUnit = days == 1 ? 'day' : 'days';
    final activeDays = '$days active $dayUnit';

    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final dayLabel = width < 340 ? '$days $dayUnit' : activeDays;
        final inset = (width * 0.06).clamp(16.0, 28.0);
        final artSize = math.min(190.0, width * 0.42);
        final label = context.text.labelSmall?.copyWith(
          fontSize: 10.5,
          fontWeight: FontWeight.w800,
          letterSpacing: 1.25,
          color: accent,
        );
        return Container(
          key: const Key('listening_stats_hero_card'),
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(palette.cardRadius),
            gradient: LinearGradient(
              begin: Alignment.topRight,
              end: Alignment.bottomLeft,
              colors: classic
                  ? (dark
                      ? const [
                          Color(0xffac5948),
                          Color(0xff532820),
                          Color(0xff321e1b),
                        ]
                      : const [
                          Color(0xffffa589),
                          Color(0xffffd5bd),
                          Color(0xffffead9),
                        ])
                  : dark
                      ? const [
                          Color(0xFF443972),
                          Color(0xFF17152B),
                          Color(0xFF100F1D),
                        ]
                      : const [
                          Color(0xFFC5BCFA),
                          Color(0xFFEEEAFD),
                          Color(0xFFF7F5FF),
                        ],
            ),
          ),
          child: Stack(
            children: [
              Positioned.fill(
                child: ListeningArtistPortrait(
                  request: artist == null
                      ? null
                      : (name: artist.name, trackArt: artist.artworkUrl),
                  reduceMotion: reduceMotion,
                  fallback: Padding(
                    padding: EdgeInsets.only(right: inset * 0.6, bottom: 48),
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: Image.asset(
                        'assets/illustrations/listening_kitten.webp',
                        key: const Key('listening_stats_kitten'),
                        width: artSize,
                        height: artSize,
                        cacheWidth:
                            (artSize * MediaQuery.devicePixelRatioOf(context))
                                .ceil(),
                        fit: BoxFit.contain,
                        excludeFromSemantics: true,
                      ),
                    ),
                  ),
                ),
              ),
              Padding(
                padding: EdgeInsets.fromLTRB(inset, inset, inset, 16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: width * 0.50,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (classic)
                                  _PulseMark(
                                    range: range,
                                    reduceMotion: reduceMotion,
                                  )
                                else
                                  Icon(
                                    Icons.graphic_eq_rounded,
                                    size: 20,
                                    color: accent,
                                  ),
                                const SizedBox(width: 6),
                                Text('TIME LISTENED', style: label),
                              ],
                            ),
                          ),
                          const SizedBox(height: 8),
                          _ListeningDuration(
                            seconds: summary.totalListenedSec,
                            reduceMotion: reduceMotion,
                            ink: ink,
                            accent: accent,
                            size: (width * 0.17).clamp(48.0, 76.0),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            summary.hasData
                                ? '$dayLabel · $average avg'
                                : 'Play a song to start tracking your listening time.',
                            semanticsLabel: summary.hasData
                                ? '${range.fullLabel}, $activeDays, $average per active day'
                                : null,
                            style: context.text.bodySmall?.copyWith(
                              color: secondary,
                              fontSize: 12,
                              height: 1.35,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          if (artist != null) ...[
                            const SizedBox(height: 24),
                            Text('TOP ARTIST', style: label),
                            const SizedBox(height: 3),
                            Tooltip(
                              message:
                                  '${artist.name} · ${personaSpec.personaTitle}\n$personaSubtitle',
                              child: Text(
                                context.musicArtist(artist.name),
                                key: const Key(
                                  'listening_stats_featured_artist',
                                ),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: context.text.titleMedium?.copyWith(
                                  color: ink,
                                  fontSize: 18,
                                  height: 1.15,
                                  letterSpacing: -0.3,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),
                    Divider(
                      height: 1,
                      thickness: 0.7,
                      color: ink.withAlpha(45),
                    ),
                    const SizedBox(height: 14),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        for (final (idx, item) in [
                          (summary.totalPlays, 'play'),
                          (summary.uniqueTracks, 'track'),
                          (summary.uniqueArtists, 'artist'),
                        ].indexed)
                          Flexible(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.baseline,
                                textBaseline: TextBaseline.alphabetic,
                                children: [
                                  RollingNumberText(
                                    text: '${item.$1}',
                                    reduceMotion: reduceMotion,
                                    duration: const Duration(milliseconds: 860),
                                    delay: Duration(
                                      milliseconds: 110 + (idx * 75),
                                    ),
                                    style: (context.text.titleMedium ??
                                            const TextStyle())
                                        .copyWith(
                                      color: ink,
                                      fontWeight: FontWeight.w800,
                                      fontSize: 17,
                                      height: 1.1,
                                    ),
                                  ),
                                  Text(
                                    ' ${item.$2}${item.$1 == 1 ? '' : 's'}',
                                    style: context.text.bodySmall?.copyWith(
                                      color: secondary,
                                      fontWeight: FontWeight.w500,
                                      fontSize: 12,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _ListeningDuration extends StatelessWidget {
  const _ListeningDuration({
    required this.seconds,
    required this.reduceMotion,
    required this.ink,
    required this.accent,
    required this.size,
  });

  final int seconds;
  final bool reduceMotion;
  final Color ink;
  final Color accent;
  final double size;

  @override
  Widget build(BuildContext context) {
    final digits = SkiftTheme.display(
      color: ink,
      size: size,
      weight: FontWeight.w700,
      height: 1,
      letterSpacing: -0.6,
      fontFamily: context.tokens.fontFamily,
    );
    final unit = digits.copyWith(
      color: accent,
      fontSize: size * 0.49,
      letterSpacing: -0.6,
      fontWeight: FontWeight.w600,
    );
    final formatted = ListeningStatsFormatter.formatDuration(seconds);
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: RollingNumberText(
        key: const Key('listening_stats_duration'),
        text: formatted,
        style: digits,
        unitStyle: unit,
        duration: const Duration(milliseconds: 960),
        delay: const Duration(milliseconds: 60),
        reduceMotion: reduceMotion,
        semanticsLabel: formatted,
      ),
    );
  }
}

class _InsightsBentoGrid extends StatelessWidget {
  const _InsightsBentoGrid({
    required this.palette,
    required this.summary,
    required this.personaSpec,
    required this.personaSubtitle,
    required this.reduceMotion,
  });

  final _StatsPalette palette;
  final ListeningStatsSummary summary;
  final GenreCharacterSpec personaSpec;
  final String personaSubtitle;
  final bool reduceMotion;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final replayRate = summary.uniqueTracks > 0
        ? '${(summary.totalPlays / summary.uniqueTracks).toStringAsFixed(1)}x'
        : '—';
    final replaySub =
        summary.uniqueTracks > 0 ? 'Avg plays per track' : 'Tracks on repeat';

    final topGenreLabel = summary.topGenre ?? personaSpec.label;
    final topGenreSub = summary.genreBreakdown.isNotEmpty
        ? '${(summary.genreBreakdown.first.share * 100).round()}% of listening'
        : personaSubtitle;

    if (palette.isClassic) {
      return _ClassicInsights(
        summary: summary,
        reduceMotion: reduceMotion,
        replayRate: replayRate,
        replaySub: replaySub,
        topGenreLabel: topGenreLabel,
        topGenreSub: topGenreSub,
      );
    }
    return Column(
      children: [
        // Top visual pair: Circadian Peak Window + 7-Day Consistency Streak
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Container(
                height: 146,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: palette.card,
                  borderRadius: BorderRadius.circular(palette.cardRadius - 2),
                  border: Border.all(color: palette.border, width: 0.8),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const StatsSvgIcon(
                          StatsGlyph.peakWindow,
                          size: 13.5,
                          color: SkiftPalette.tangerine,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            'PEAK WINDOW',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: SkiftTheme.mono(
                              color: palette.muted,
                              size: 8.8,
                              letterSpacing: 0.75,
                              weight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Expanded(
                      child: Center(
                        child: SizedBox(
                          width: 82,
                          height: 44,
                          child: CustomPaint(
                            painter: CircadianArcPainter(
                              peakHour: summary.peakHour,
                              revealProgress: 1.0,
                              accent: SkiftPalette.tangerine,
                              trackColor: palette.border
                                  .withAlpha(palette.isDark ? 210 : 220),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 4),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        summary.peakHourFormatted,
                        style: SkiftTheme.display(
                          color: palette.ink,
                          size: 20,
                          weight: FontWeight.w800,
                          height: 1.05,
                          letterSpacing: -0.5,
                          fontFamily: tokens.fontFamily,
                        ),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      summary.peakWindowLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.text.bodySmall?.copyWith(
                        color: palette.muted,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Container(
                height: 146,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: palette.card,
                  borderRadius: BorderRadius.circular(palette.cardRadius - 2),
                  border: Border.all(color: palette.border, width: 0.8),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        StatsSvgIcon(
                          StatsGlyph.dayStreak,
                          size: 13.5,
                          color: tokens.sunnyYellow,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            'CONSISTENCY',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: SkiftTheme.mono(
                              color: palette.muted,
                              size: 8.8,
                              letterSpacing: 0.75,
                              weight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: RollingNumberText(
                        text: '${summary.currentStreakDays}d streak',
                        reduceMotion: reduceMotion,
                        duration: const Duration(milliseconds: 840),
                        delay: const Duration(milliseconds: 220),
                        style: SkiftTheme.display(
                          color: palette.ink,
                          size: 20,
                          weight: FontWeight.w800,
                          height: 1.05,
                          letterSpacing: -0.5,
                          fontFamily: tokens.fontFamily,
                        ),
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      'Best ${summary.longestStreakDays}d · ${summary.activeDays}d active',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.text.bodySmall?.copyWith(
                        color: palette.muted,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const Spacer(),
                    // 7-day active capsule strip (rounded bars, no dot circles)
                    Row(
                      children: List.generate(summary.last7Days.length, (i) {
                        final b = summary.last7Days[i];
                        final active = b.activityScore > 0;
                        return Expanded(
                          child: Padding(
                            padding: EdgeInsets.only(
                              right: i == summary.last7Days.length - 1 ? 0 : 4,
                            ),
                            child: Column(
                              children: [
                                Container(
                                  height: 10,
                                  decoration: BoxDecoration(
                                    color: active
                                        ? tokens.sunnyYellow
                                        : palette.innerCard,
                                    borderRadius: BorderRadius.circular(4),
                                    border: Border.all(
                                      color: active
                                          ? tokens.sunnyYellow.withAlpha(180)
                                          : palette.border,
                                      width: 0.6,
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  b.weekdayShort.substring(0, 1),
                                  style: SkiftTheme.mono(
                                    color:
                                        b.isToday ? palette.ink : palette.muted,
                                    size: 8,
                                    weight: b.isToday
                                        ? FontWeight.w800
                                        : FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      }),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),

        // Bottom compact pair: Replay Depth + Sound DNA
        Row(
          children: [
            Expanded(
              child: _CompactInsightCard(
                palette: palette,
                glyph: StatsGlyph.totalPlays,
                label: 'REPLAY RATE',
                value: replayRate,
                sub: replaySub,
                accent: SkiftPalette.electricViolet,
                rolling: summary.uniqueTracks > 0,
                reduceMotion: reduceMotion,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _CompactInsightCard(
                palette: palette,
                glyph: StatsGlyph.activity,
                label: 'TOP SOUND',
                value: topGenreLabel,
                sub: topGenreSub,
                accent: palette.accent,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _CompactInsightCard extends StatelessWidget {
  const _CompactInsightCard({
    required this.palette,
    required this.glyph,
    required this.label,
    required this.value,
    required this.sub,
    required this.accent,
    this.rolling = false,
    this.reduceMotion = false,
  });

  final _StatsPalette palette;
  final StatsGlyph glyph;
  final String label;
  final String value;
  final String sub;
  final Color accent;
  final bool rolling;
  final bool reduceMotion;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final valueStyle = SkiftTheme.display(
      color: palette.ink,
      size: 20,
      weight: FontWeight.w800,
      height: 1.1,
      letterSpacing: -0.5,
      fontFamily: tokens.fontFamily,
    );
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: palette.card,
        borderRadius: BorderRadius.circular(palette.cardRadius - 2),
        border: Border.all(color: palette.border, width: 0.8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              StatsSvgIcon(glyph, size: 13.5, color: accent),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: SkiftTheme.mono(
                    color: palette.muted,
                    size: 8.8,
                    letterSpacing: 0.75,
                    weight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: rolling
                ? RollingNumberText(
                    text: value,
                    style: valueStyle,
                    duration: const Duration(milliseconds: 860),
                    delay: const Duration(milliseconds: 260),
                    reduceMotion: reduceMotion,
                  )
                : Text(
                    value,
                    maxLines: 1,
                    style: valueStyle,
                  ),
          ),
          const SizedBox(height: 3),
          Text(
            sub,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: context.text.bodySmall?.copyWith(
              color: palette.muted,
              fontSize: 10.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _InteractiveWeeklyRhythmCard extends StatelessWidget {
  const _InteractiveWeeklyRhythmCard({
    required this.palette,
    required this.buckets,
    required this.peakDay,
    required this.activeDays,
    required this.selectedIndex,
    required this.reduceMotion,
    required this.onSelectDay,
  });

  final _StatsPalette palette;
  final List<DailyListeningBucket> buckets;
  final DailyListeningBucket? peakDay;
  final int activeDays;
  final int? selectedIndex;
  final bool reduceMotion;
  final ValueChanged<int> onSelectDay;

  @override
  Widget build(BuildContext context) {
    var maxScore = 0.0;
    var peakIndex = -1;
    for (var i = 0; i < buckets.length; i++) {
      final score = buckets[i].activityScore;
      if (score > maxScore) {
        maxScore = score;
        peakIndex = i;
      }
    }

    final inspected = (selectedIndex != null &&
            selectedIndex! >= 0 &&
            selectedIndex! < buckets.length)
        ? buckets[selectedIndex!]
        : null;

    final badgeText = () {
      if (inspected != null) {
        final dayLabel = inspected.isToday ? 'Today' : inspected.weekdayShort;
        final dur = ListeningStatsFormatter.formatDuration(
          inspected.listenedSec,
        );
        return '$dayLabel · $dur · ${inspected.plays}p';
      }
      if (peakDay != null) {
        return peakDay!.listenedSec > 0
            ? 'Peak ${peakDay!.weekdayShort} · ${ListeningStatsFormatter.formatDuration(peakDay!.listenedSec)}'
            : 'Peak ${peakDay!.weekdayShort} · ${peakDay!.plays}p';
      }
      return '$activeDays active ${activeDays == 1 ? 'day' : 'days'}';
    }();

    return Container(
      key: const Key('listening_stats_weekly_card'),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
      decoration: BoxDecoration(
        color: palette.card,
        borderRadius: BorderRadius.circular(palette.cardRadius),
        border: Border.all(color: palette.border, width: 0.8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              StatsSvgIcon(
                StatsGlyph.activity,
                size: 14,
                color: palette.accent,
              ),
              const SizedBox(width: 7),
              Text(
                '7-Day Activity',
                style: context.text.titleSmall?.copyWith(
                  color: palette.ink,
                  fontWeight: FontWeight.w800,
                  fontSize: 13.5,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Align(
                  alignment: Alignment.centerRight,
                  child: AnimatedContainer(
                    duration: reduceMotion
                        ? Duration.zero
                        : const Duration(milliseconds: 180),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9.5,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: palette.accent.withAlpha(
                        inspected != null
                            ? (palette.isDark ? 44 : 40)
                            : (palette.isDark ? 24 : 22),
                      ),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: palette.accent.withAlpha(
                          inspected != null ? 130 : 75,
                        ),
                        width: 0.75,
                      ),
                    ),
                    child: Text(
                      badgeText,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: SkiftTheme.mono(
                        color: palette.isDark ? palette.accent : palette.ink,
                        size: 9.0,
                        weight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          // Interactive spline area chart
          LayoutBuilder(
            builder: (context, constraints) {
              return GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapDown: (details) {
                  if (buckets.isEmpty || constraints.maxWidth <= 0) return;
                  final idx =
                      ((details.localPosition.dx / constraints.maxWidth) *
                              buckets.length)
                          .floor()
                          .clamp(0, buckets.length - 1);
                  onSelectDay(idx);
                },
                child: SizedBox(
                  height: 92,
                  width: double.infinity,
                  child: TweenAnimationBuilder<double>(
                    tween: Tween(
                      begin: palette.isClassic && !reduceMotion ? 0 : 1,
                      end: 1,
                    ),
                    duration: palette.isClassic && !reduceMotion
                        ? const Duration(milliseconds: 780)
                        : Duration.zero,
                    curve: Curves.easeOutCubic,
                    builder: (context, reveal, _) => CustomPaint(
                      painter: _InteractiveSparklinePainter(
                        reveal: reveal,
                        buckets: buckets,
                        selectedIndex: selectedIndex,
                        peakIndex: peakIndex,
                        maxScore: maxScore,
                        accent: palette.accent,
                        gridColor: palette.border.withAlpha(
                          palette.isDark ? 120 : 155,
                        ),
                        surfaceColor: palette.card,
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
          const SizedBox(height: 8),

          // Tappable day selector pills
          Row(
            children: List.generate(buckets.length, (i) {
              final b = buckets[i];
              final isSelected = selectedIndex == i;
              final isPeak = i == peakIndex && maxScore > 0;
              return Expanded(
                child: GestureDetector(
                  key: Key('stats_day_bucket_$i'),
                  behavior: HitTestBehavior.opaque,
                  onTap: () => onSelectDay(i),
                  child: AnimatedContainer(
                    duration: reduceMotion
                        ? Duration.zero
                        : const Duration(milliseconds: 150),
                    margin: const EdgeInsets.symmetric(horizontal: 2),
                    padding: const EdgeInsets.symmetric(vertical: 5),
                    decoration: BoxDecoration(
                      color: isSelected
                          ? palette.accent.withAlpha(palette.isDark ? 42 : 34)
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: isSelected
                            ? palette.accent.withAlpha(135)
                            : Colors.transparent,
                        width: 0.75,
                      ),
                    ),
                    child: Text(
                      b.isToday ? 'Now' : b.weekdayShort,
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: SkiftTheme.mono(
                        color: isSelected
                            ? (palette.isDark ? palette.accent : palette.ink)
                            : (isPeak
                                ? (palette.isDark
                                    ? palette.accent
                                    : palette.ink)
                                : (b.isToday ? palette.ink : palette.muted)),
                        size: 8.8,
                        weight: (isSelected || b.isToday || isPeak)
                            ? FontWeight.w800
                            : FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              );
            }),
          ),
        ],
      ),
    );
  }
}

class _InteractiveSparklinePainter extends CustomPainter {
  const _InteractiveSparklinePainter({
    required this.reveal,
    required this.buckets,
    required this.selectedIndex,
    required this.peakIndex,
    required this.maxScore,
    required this.accent,
    required this.gridColor,
    required this.surfaceColor,
  });

  final double reveal;
  final List<DailyListeningBucket> buckets;
  final int? selectedIndex;
  final int peakIndex;
  final double maxScore;
  final Color accent;
  final Color gridColor;
  final Color surfaceColor;

  @override
  void paint(Canvas canvas, Size size) {
    if (buckets.isEmpty) return;

    const topPad = 12.0;
    const bottomPad = 8.0;
    final usableH = math.max(16.0, size.height - topPad - bottomPad);
    final baseY = size.height - bottomPad;

    // Horizontal guide hairlines
    final gridPaint = Paint()
      ..color = gridColor
      ..strokeWidth = 0.75;
    for (final frac in const [0.0, 0.5, 1.0]) {
      final y = topPad + usableH * frac;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }

    final count = buckets.length;
    final step = size.width / count;
    final points = <Offset>[];
    for (var i = 0; i < count; i++) {
      final x = i * step + step / 2;
      final score = buckets[i].activityScore;
      final norm = maxScore > 0 ? (score / maxScore).clamp(0.0, 1.0) : 0.0;
      final y = maxScore > 0
          ? baseY - (usableH * reveal * (0.08 + 0.88 * norm))
          : baseY - usableH * 0.14;
      points.add(Offset(x, y));
    }

    // Highlight vertical column when a day is selected
    if (selectedIndex != null &&
        selectedIndex! >= 0 &&
        selectedIndex! < points.length) {
      final pt = points[selectedIndex!];
      final guidePaint = Paint()
        ..color = accent.withAlpha(115)
        ..strokeWidth = 1.25;
      canvas.drawLine(Offset(pt.dx, topPad), Offset(pt.dx, baseY), guidePaint);
    }

    final linePath = Path()..moveTo(points.first.dx, points.first.dy);
    for (var i = 0; i < points.length - 1; i++) {
      final p0 = points[i];
      final p1 = points[i + 1];
      final midX = (p0.dx + p1.dx) / 2;
      linePath.cubicTo(midX, p0.dy, midX, p1.dy, p1.dx, p1.dy);
    }

    final areaPath = Path.from(linePath)
      ..lineTo(points.last.dx, baseY)
      ..lineTo(points.first.dx, baseY)
      ..close();

    final areaPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          accent.withAlpha(maxScore > 0 ? 86 : 28),
          accent.withAlpha(0),
        ],
      ).createShader(Rect.fromLTWH(0, topPad, size.width, usableH));
    canvas.drawPath(areaPath, areaPaint);

    final strokePaint = Paint()
      ..color = maxScore > 0 ? accent : accent.withAlpha(115)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.3
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(linePath, strokePaint);

    for (var i = 0; i < points.length; i++) {
      final pt = points[i];
      final isSelected = selectedIndex == i;
      final isPeak = i == peakIndex && maxScore > 0;
      final hasActivity = buckets[i].activityScore > 0;
      if (isSelected) {
        canvas.drawCircle(pt, 8.0, Paint()..color = accent.withAlpha(62));
        canvas.drawCircle(pt, 4.4, Paint()..color = accent);
        canvas.drawCircle(pt, 2.0, Paint()..color = surfaceColor);
      } else if (isPeak) {
        canvas.drawCircle(pt, 6.4, Paint()..color = accent.withAlpha(52));
        canvas.drawCircle(pt, 3.6, Paint()..color = accent);
        canvas.drawCircle(pt, 1.6, Paint()..color = surfaceColor);
      } else if (hasActivity) {
        canvas.drawCircle(pt, 2.7, Paint()..color = accent.withAlpha(225));
      } else {
        canvas.drawCircle(pt, 1.9, Paint()..color = accent.withAlpha(90));
      }
    }
  }

  @override
  bool shouldRepaint(covariant _InteractiveSparklinePainter oldDelegate) =>
      oldDelegate.reveal != reveal ||
      oldDelegate.buckets != buckets ||
      oldDelegate.selectedIndex != selectedIndex ||
      oldDelegate.peakIndex != peakIndex ||
      oldDelegate.maxScore != maxScore ||
      oldDelegate.accent != accent ||
      oldDelegate.gridColor != gridColor;
}

class _InteractiveHourlyClockCard extends StatelessWidget {
  const _InteractiveHourlyClockCard({
    required this.palette,
    required this.hourly,
    required this.peakHour,
    required this.peakWindowLabel,
    required this.selectedHour,
    required this.onSelectHour,
  });

  final _StatsPalette palette;
  final List<int> hourly;
  final int? peakHour;
  final String peakWindowLabel;
  final int? selectedHour;
  final ValueChanged<int?> onSelectHour;

  @override
  Widget build(BuildContext context) {
    final maxCount = hourly.fold<int>(0, math.max);
    final totalHourly = hourly.fold<int>(0, (sum, c) => sum + c);

    // Compute real circadian window shares (Morning, Afternoon, Evening, Night)
    var morning = 0;
    var afternoon = 0;
    var evening = 0;
    var night = 0;
    for (var h = 0; h < hourly.length && h < 24; h++) {
      final c = hourly[h];
      if (h >= 5 && h < 12) {
        morning += c;
      } else if (h >= 12 && h < 17) {
        afternoon += c;
      } else if (h >= 17 && h < 22) {
        evening += c;
      } else {
        night += c;
      }
    }

    final headerRight = () {
      if (selectedHour != null &&
          selectedHour! >= 0 &&
          selectedHour! < hourly.length) {
        final count = hourly[selectedHour!];
        final hr = ListeningStatsFormatter.formatHour(selectedHour!);
        return '$hr · $count ${count == 1 ? 'PLAY' : 'PLAYS'}';
      }
      if (peakHour != null) {
        return '$peakWindowLabel · ${ListeningStatsFormatter.formatHour(peakHour!)}';
      }
      return 'NO PEAK YET';
    }();

    int hourFromDx(double dx, double width) {
      if (width <= 0) return 0;
      return ((dx / width) * 24).floor().clamp(0, 23);
    }

    return Container(
      key: const Key('listening_stats_hourly_card'),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      decoration: BoxDecoration(
        color: palette.card,
        borderRadius: BorderRadius.circular(palette.cardRadius),
        border: Border.all(color: palette.border, width: 0.8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const StatsSvgIcon(
                StatsGlyph.peakWindow,
                size: 13.5,
                color: SkiftPalette.coralRed,
              ),
              const SizedBox(width: 6),
              Text(
                '24H CLOCK',
                style: SkiftTheme.mono(
                  color: palette.muted,
                  size: 9.0,
                  letterSpacing: 0.9,
                  weight: FontWeight.w700,
                ),
              ),
              const Spacer(),
              GestureDetector(
                onTap: selectedHour != null ? () => onSelectHour(null) : null,
                child: Text(
                  headerRight,
                  style: SkiftTheme.mono(
                    color: selectedHour != null
                        ? SkiftPalette.coralRed
                        : palette.accent,
                    size: 9.2,
                    weight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          LayoutBuilder(
            builder: (context, constraints) {
              return GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapDown: (d) {
                  final h =
                      hourFromDx(d.localPosition.dx, constraints.maxWidth);
                  onSelectHour(selectedHour == h ? null : h);
                },
                onHorizontalDragUpdate: (d) {
                  final h =
                      hourFromDx(d.localPosition.dx, constraints.maxWidth);
                  onSelectHour(h);
                },
                child: SizedBox(
                  height: 48,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: List.generate(24, (hour) {
                      final count = hour < hourly.length ? hourly[hour] : 0;
                      final frac = maxCount > 0 ? (count / maxCount) : 0.0;
                      final isPeak = peakHour == hour && count > 0;
                      final isSelected = selectedHour == hour;
                      final barH = count > 0
                          ? (8.0 + 40.0 * frac).clamp(8.0, 48.0)
                          : (isSelected ? 10.0 : 4.5);

                      final barColor = isSelected
                          ? palette.ink
                          : (isPeak
                              ? SkiftPalette.coralRed
                              : (count > 0
                                  ? palette.accent.withAlpha(
                                      (95 + (160 * frac).round())
                                          .clamp(95, 255),
                                    )
                                  : palette.border.withAlpha(145)));

                      return Expanded(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 1.5),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 140),
                            height: barH,
                            decoration: BoxDecoration(
                              color: barColor,
                              borderRadius: BorderRadius.circular(999),
                            ),
                          ),
                        ),
                      );
                    }),
                  ),
                ),
              );
            },
          ),
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              for (final tick in const ['12A', '6A', '12P', '6P', '11P'])
                Text(
                  tick,
                  style: SkiftTheme.mono(color: palette.muted, size: 8.5),
                ),
            ],
          ),
          if (totalHourly > 0) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                _CircadianChip(
                  palette: palette,
                  label: 'Morning',
                  pct: ((morning / totalHourly) * 100).round(),
                  highlight: peakWindowLabel == 'MORNING',
                ),
                const SizedBox(width: 6),
                _CircadianChip(
                  palette: palette,
                  label: 'Afternoon',
                  pct: ((afternoon / totalHourly) * 100).round(),
                  highlight: peakWindowLabel == 'AFTERNOON',
                ),
                const SizedBox(width: 6),
                _CircadianChip(
                  palette: palette,
                  label: 'Evening',
                  pct: ((evening / totalHourly) * 100).round(),
                  highlight: peakWindowLabel == 'EVENING',
                ),
                const SizedBox(width: 6),
                _CircadianChip(
                  palette: palette,
                  label: 'Night',
                  pct: ((night / totalHourly) * 100).round(),
                  highlight: peakWindowLabel == 'LATE NIGHT',
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _CircadianChip extends StatelessWidget {
  const _CircadianChip({
    required this.palette,
    required this.label,
    required this.pct,
    required this.highlight,
  });

  final _StatsPalette palette;
  final String label;
  final int pct;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
        decoration: BoxDecoration(
          color: highlight
              ? palette.accent.withAlpha(palette.isDark ? 30 : 24)
              : palette.innerCard,
          borderRadius: BorderRadius.circular(11),
          border: Border.all(
            color: highlight ? palette.accent.withAlpha(110) : palette.border,
            width: 0.7,
          ),
        ),
        child: Column(
          children: [
            Text(
              '$pct%',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: SkiftTheme.mono(
                color: highlight
                    ? (palette.isDark ? palette.accent : palette.ink)
                    : palette.ink,
                size: 10,
                weight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 1),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: context.text.bodySmall?.copyWith(
                color: palette.muted,
                fontSize: 9.2,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TopArtistsShowcaseCard extends StatelessWidget {
  const _TopArtistsShowcaseCard({
    required this.palette,
    required this.artists,
    required this.totalCount,
    required this.totalListenedSec,
    required this.totalPlays,
    required this.expanded,
    required this.reduceMotion,
    required this.onToggleExpanded,
  });

  final _StatsPalette palette;
  final List<ArtistListeningStat> artists;
  final int totalCount;
  final int totalListenedSec;
  final int totalPlays;
  final bool expanded;
  final bool reduceMotion;
  final VoidCallback? onToggleExpanded;

  @override
  Widget build(BuildContext context) {
    final leader = artists.first;
    final rest = artists.skip(1).toList(growable: false);
    final maxVal = math.max(
      1,
      leader.listenedSec > 0 ? leader.listenedSec : leader.plays,
    );
    final leaderShare = () {
      if (totalListenedSec > 0 && leader.listenedSec > 0) {
        return ((leader.listenedSec / totalListenedSec) * 100)
            .round()
            .clamp(1, 100);
      }
      if (totalPlays > 0) {
        return ((leader.plays / totalPlays) * 100).round().clamp(1, 100);
      }
      return 0;
    }();

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: palette.card,
        borderRadius: BorderRadius.circular(palette.cardRadius),
        border: Border.all(color: palette.border, width: 0.8),
      ),
      child: Column(
        children: [
          // #1 Artist Spotlight Banner
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(palette.innerRadius),
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  SkiftPalette.coralRed.withAlpha(palette.isDark ? 36 : 26),
                  palette.innerCard,
                ],
              ),
              border: Border.all(
                color: SkiftPalette.coralRed.withAlpha(
                  palette.isDark ? 88 : 95,
                ),
                width: 0.8,
              ),
            ),
            child: Row(
              children: [
                TrackArtwork(
                  imageUrl: leader.artworkUrl,
                  localPath: leader.localCoverPath,
                  seed: leader.name.hashCode,
                  size: 54,
                  radius: 16,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '#1 TOP ARTIST',
                        style: SkiftTheme.mono(
                          color: SkiftPalette.coralRed,
                          size: 8.8,
                          weight: FontWeight.w800,
                          letterSpacing: 0.9,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        context.musicArtist(leader.name),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: context.text.titleMedium?.copyWith(
                          color: palette.ink,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.3,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        leader.listenedSec > 0
                            ? '${leader.plays} ${leader.plays == 1 ? 'play' : 'plays'} · ${ListeningStatsFormatter.formatDuration(leader.listenedSec)}'
                            : '${leader.plays} ${leader.plays == 1 ? 'play' : 'plays'}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: context.text.bodySmall?.copyWith(
                          color: palette.muted,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
                if (leaderShare > 0) ...[
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: SkiftPalette.coralRed.withAlpha(
                        palette.isDark ? 34 : 28,
                      ),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      '$leaderShare%',
                      style: SkiftTheme.mono(
                        color: SkiftPalette.coralRed,
                        size: 10.5,
                        weight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),

          if (rest.isNotEmpty) const SizedBox(height: 14),

          for (var i = 0; i < rest.length; i++) ...[
            _RankedArtistRow(
              palette: palette,
              rank: i + 2,
              artist: rest[i],
              ratio: ((leader.listenedSec > 0
                          ? rest[i].listenedSec
                          : rest[i].plays) /
                      maxVal)
                  .clamp(0.08, 1.0),
              reduceMotion: reduceMotion,
            ),
            if (i != rest.length - 1) const SizedBox(height: 12),
          ],

          if (onToggleExpanded != null) ...[
            const SizedBox(height: 12),
            _ExpandListButton(
              palette: palette,
              label: expanded
                  ? 'Show top 5'
                  : 'Show all ${math.min(10, totalCount)} artists',
              expanded: expanded,
              onTap: onToggleExpanded!,
            ),
          ],
        ],
      ),
    );
  }
}

class _RankedArtistRow extends StatelessWidget {
  const _RankedArtistRow({
    required this.palette,
    required this.rank,
    required this.artist,
    required this.ratio,
    required this.reduceMotion,
  });

  final _StatsPalette palette;
  final int rank;
  final ArtistListeningStat artist;
  final double ratio;
  final bool reduceMotion;

  @override
  Widget build(BuildContext context) {
    final barColor = switch (rank) {
      2 => SkiftPalette.electricViolet,
      3 => SkiftPalette.tangerine,
      _ => palette.accent,
    };

    return Row(
      children: [
        SizedBox(
          width: 26,
          child: Text(
            '#$rank',
            style: SkiftTheme.mono(
              color: palette.muted,
              size: 11,
              weight: FontWeight.w800,
            ),
          ),
        ),
        const SizedBox(width: 6),
        TrackArtwork(
          imageUrl: artist.artworkUrl,
          localPath: artist.localCoverPath,
          seed: artist.name.hashCode,
          size: 38,
          radius: 12,
        ),
        const SizedBox(width: 11),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      context.musicArtist(artist.name),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.text.titleSmall?.copyWith(
                        color: palette.ink,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    artist.listenedSec > 0
                        ? '${artist.plays}p · ${ListeningStatsFormatter.formatDuration(artist.listenedSec)}'
                        : '${artist.plays} ${artist.plays == 1 ? 'play' : 'plays'}',
                    style: SkiftTheme.mono(
                      color: palette.muted,
                      size: 9.5,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              ClipRRect(
                borderRadius: BorderRadius.circular(999),
                child: TweenAnimationBuilder<double>(
                  tween: Tween<double>(end: ratio),
                  duration: reduceMotion
                      ? Duration.zero
                      : const Duration(milliseconds: 360),
                  curve: Curves.easeOutCubic,
                  builder: (context, v, _) => LinearProgressIndicator(
                    value: v,
                    minHeight: 5.5,
                    backgroundColor: palette.innerCard,
                    valueColor: AlwaysStoppedAnimation<Color>(barColor),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _TopTracksShowcaseCard extends StatelessWidget {
  const _TopTracksShowcaseCard({
    required this.palette,
    required this.tracks,
    required this.allTopTracks,
    required this.currentTrackId,
    required this.isPlaying,
    required this.expanded,
    required this.onToggleExpanded,
    required this.onPlayTrack,
  });

  final _StatsPalette palette;
  final List<TrackListeningStat> tracks;
  final List<TrackListeningStat> allTopTracks;
  final String? currentTrackId;
  final bool isPlaying;
  final bool expanded;
  final VoidCallback? onToggleExpanded;
  final void Function(TrackListeningStat item, List<MediaTrack> queue)
      onPlayTrack;

  @override
  Widget build(BuildContext context) {
    final queue =
        allTopTracks.map((t) => t.toMediaTrack()).toList(growable: false);
    final maxPlays = math.max(1, tracks.first.plays);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      decoration: BoxDecoration(
        color: palette.card,
        borderRadius: BorderRadius.circular(palette.cardRadius),
        border: Border.all(color: palette.border, width: 0.8),
      ),
      child: Column(
        children: [
          for (var i = 0; i < tracks.length; i++) ...[
            _EnhancedTopTrackRow(
              palette: palette,
              rank: i + 1,
              stat: tracks[i],
              intensity: (tracks[i].plays / maxPlays).clamp(0.12, 1.0),
              isCurrent: currentTrackId == tracks[i].trackId,
              isPlaying: isPlaying,
              onTap: () => onPlayTrack(tracks[i], queue),
            ),
            if (i != tracks.length - 1) const SizedBox(height: 4),
          ],
          if (onToggleExpanded != null) ...[
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: _ExpandListButton(
                palette: palette,
                label: expanded
                    ? 'Show top 6'
                    : 'Show all ${math.min(10, allTopTracks.length)} tracks',
                expanded: expanded,
                onTap: onToggleExpanded!,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _EnhancedTopTrackRow extends StatelessWidget {
  const _EnhancedTopTrackRow({
    required this.palette,
    required this.rank,
    required this.stat,
    required this.intensity,
    required this.isCurrent,
    required this.isPlaying,
    required this.onTap,
  });

  final _StatsPalette palette;
  final int rank;
  final TrackListeningStat stat;
  final double intensity;
  final bool isCurrent;
  final bool isPlaying;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final rankColor = isCurrent
        ? palette.accent
        : (rank == 1 ? SkiftPalette.coralRed : palette.muted);

    return Material(
      color: isCurrent ? palette.innerCard : Colors.transparent,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
          child: Row(
            children: [
              SizedBox(
                width: 24,
                child: isCurrent && isPlaying
                    ? Center(
                        child: AnimatedPlayingBars(
                          color: palette.accent,
                          width: 13,
                          height: 11,
                        ),
                      )
                    : Text(
                        '$rank',
                        textAlign: TextAlign.center,
                        style: SkiftTheme.mono(
                          color: rankColor,
                          size: 11.5,
                          weight: FontWeight.w800,
                        ),
                      ),
              ),
              const SizedBox(width: 8),
              TrackArtwork(
                imageUrl: stat.artworkUrl,
                localPath: stat.localCoverPath,
                seed: stat.trackId.hashCode,
                size: 46,
                radius: 11,
                isLive: stat.isLive,
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      context.musicTitle(stat.title),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.text.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: isCurrent ? palette.accent : palette.ink,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        StatsProviderBadge(
                          provider: stat.provider,
                          logoSize: 15,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            context.musicArtist(stat.artist),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: context.text.bodySmall?.copyWith(
                              color: palette.muted,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 5),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(999),
                      child: LinearProgressIndicator(
                        value: intensity,
                        minHeight: 3,
                        backgroundColor: palette.innerCard,
                        valueColor: AlwaysStoppedAnimation<Color>(
                          (isCurrent || rank == 1)
                              ? palette.accent
                              : palette.muted.withAlpha(130),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7.5,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: palette.innerCard,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: palette.border, width: 0.6),
                    ),
                    child: Text(
                      '${stat.plays}x',
                      style: SkiftTheme.mono(
                        color: palette.ink,
                        size: 10.5,
                        weight: FontWeight.w800,
                      ),
                    ),
                  ),
                  if (stat.listenedSec > 0) ...[
                    const SizedBox(height: 3),
                    Text(
                      ListeningStatsFormatter.formatDuration(stat.listenedSec),
                      style: SkiftTheme.mono(
                        color: palette.muted,
                        size: 9.0,
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SourcesAndGenresCard extends StatelessWidget {
  const _SourcesAndGenresCard({
    required this.palette,
    required this.providers,
    required this.genres,
  });

  final _StatsPalette palette;
  final List<ProviderListeningStat> providers;
  final List<GenreListeningStat> genres;

  Color _providerColor(TrackProvider provider) => switch (provider) {
        TrackProvider.ytmusic => SkiftPalette.coralRed,
        TrackProvider.soundcloud => SkiftPalette.tangerine,
        TrackProvider.local => SkiftPalette.iceCyan,
        TrackProvider.radio => SkiftPalette.electricViolet,
        TrackProvider.server => SkiftPalette.wordmarkLilac,
      };

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: palette.card,
        borderRadius: BorderRadius.circular(palette.cardRadius),
        border: Border.all(color: palette.border, width: 0.8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (providers.isNotEmpty) ...[
            // Multi-segment proportional source bar
            ClipRRect(
              borderRadius: BorderRadius.circular(999),
              child: SizedBox(
                height: 9,
                child: Row(
                  children: [
                    for (var i = 0; i < providers.length; i++) ...[
                      Expanded(
                        flex: math.max(
                          4,
                          (providers[i].share * 1000).round(),
                        ),
                        child: Container(
                          color: _providerColor(providers[i].provider),
                        ),
                      ),
                      if (i != providers.length - 1) const SizedBox(width: 2.5),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),
            for (var i = 0; i < providers.length; i++) ...[
              _SourceShareRow(
                palette: palette,
                stat: providers[i],
                color: _providerColor(providers[i].provider),
              ),
              if (i != providers.length - 1) const SizedBox(height: 11),
            ],
          ],
          if (genres.isNotEmpty) ...[
            if (providers.isNotEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 14),
                child: Divider(
                  height: 1,
                  color: palette.border.withAlpha(160),
                ),
              ),
            Text(
              'GENRE DNA',
              style: SkiftTheme.mono(
                color: palette.muted,
                size: 8.8,
                weight: FontWeight.w700,
                letterSpacing: 0.9,
              ),
            ),
            const SizedBox(height: 9),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: genres.map((g) {
                final pct = (g.share * 100).round();
                final isTop = g == genres.first;
                return Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 11.5,
                    vertical: 6.5,
                  ),
                  decoration: BoxDecoration(
                    color: isTop
                        ? palette.accent.withAlpha(palette.isDark ? 30 : 24)
                        : palette.innerCard,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: isTop
                          ? palette.accent.withAlpha(110)
                          : palette.border,
                      width: 0.75,
                    ),
                  ),
                  child: Text(
                    '${g.genre} · $pct%',
                    style: SkiftTheme.mono(
                      color: isTop
                          ? (palette.isDark ? palette.accent : palette.ink)
                          : palette.ink,
                      size: 10,
                      weight: FontWeight.w700,
                    ),
                  ),
                );
              }).toList(growable: false),
            ),
          ],
        ],
      ),
    );
  }
}

class _SourceShareRow extends StatelessWidget {
  const _SourceShareRow({
    required this.palette,
    required this.stat,
    required this.color,
  });

  final _StatsPalette palette;
  final ProviderListeningStat stat;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final pct = (stat.share * 100).round();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            StatsProviderBadge(provider: stat.provider, logoSize: 20),
            const SizedBox(width: 9),
            Expanded(
              child: Text(
                stat.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: context.text.bodyMedium?.copyWith(
                  color: palette.ink,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            Text(
              stat.listenedSec > 0
                  ? '${ListeningStatsFormatter.formatDuration(stat.listenedSec)} · $pct%'
                  : '${stat.plays} plays · $pct%',
              style: SkiftTheme.mono(
                color: palette.muted,
                size: 9.5,
                weight: FontWeight.w700,
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(999),
          child: LinearProgressIndicator(
            value: stat.share.clamp(0.04, 1.0),
            minHeight: 5,
            backgroundColor: palette.innerCard,
            valueColor: AlwaysStoppedAnimation<Color>(color),
          ),
        ),
      ],
    );
  }
}

class _RecentSessionsCard extends StatelessWidget {
  const _RecentSessionsCard({
    required this.palette,
    required this.events,
    required this.currentTrackId,
    required this.onPlayEvent,
  });

  final _StatsPalette palette;
  final List<ListeningPlayEvent> events;
  final String? currentTrackId;
  final ValueChanged<ListeningPlayEvent> onPlayEvent;

  String _relativeTime(int playedAtMs) {
    if (playedAtMs <= 0) return '';
    final diff = DateTime.now()
        .difference(DateTime.fromMillisecondsSinceEpoch(playedAtMs));
    if (diff.inMinutes < 1) return 'Just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    if (diff.inDays == 1) return 'Yesterday';
    return '${diff.inDays}d ago';
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: palette.card,
        borderRadius: BorderRadius.circular(palette.cardRadius),
        border: Border.all(color: palette.border, width: 0.8),
      ),
      child: Column(
        children: [
          for (var i = 0; i < events.length; i++) ...[
            Material(
              color: Colors.transparent,
              borderRadius: BorderRadius.circular(13),
              child: InkWell(
                onTap: () => onPlayEvent(events[i]),
                borderRadius: BorderRadius.circular(13),
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 6, vertical: 7),
                  child: Row(
                    children: [
                      TrackArtwork(
                        imageUrl: events[i].artworkUrl,
                        localPath: events[i].localCoverPath,
                        seed: events[i].trackId.hashCode,
                        size: 40,
                        radius: 10,
                        isLive: events[i].isLive,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              context.musicTitle(events[i].title),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: context.text.titleSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                                color: currentTrackId == events[i].trackId
                                    ? palette.accent
                                    : palette.ink,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Row(
                              children: [
                                StatsProviderBadge(
                                  provider: events[i].provider,
                                  logoSize: 13.5,
                                ),
                                const SizedBox(width: 5),
                                Expanded(
                                  child: Text(
                                    context.musicArtist(events[i].artist),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: context.text.bodySmall?.copyWith(
                                      color: palette.muted,
                                      fontSize: 11.5,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            _relativeTime(events[i].playedAtMs),
                            style: SkiftTheme.mono(
                              color: palette.muted,
                              size: 9.0,
                              weight: FontWeight.w700,
                            ),
                          ),
                          if (events[i].listenedSec > 0) ...[
                            const SizedBox(height: 2),
                            Text(
                              ListeningStatsFormatter.formatDuration(
                                events[i].listenedSec,
                              ),
                              style: SkiftTheme.mono(
                                color: palette.ink.withAlpha(185),
                                size: 9.0,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
            if (i != events.length - 1)
              Divider(
                height: 1,
                indent: 56,
                color: palette.border.withAlpha(120),
              ),
          ],
        ],
      ),
    );
  }
}

class _SectionHeading extends StatelessWidget {
  const _SectionHeading({
    required this.palette,
    required this.overline,
    required this.title,
    this.trailing,
    this.actionLabel,
    this.onAction,
  });

  final _StatsPalette palette;
  final String overline;
  final String title;
  final String? trailing;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    if (palette.isAppleX) {
      return Row(
        children: [
          Expanded(
            child: Text(
              title,
              style: TextStyle(
                color: palette.ink,
                fontWeight: FontWeight.w700,
                fontSize: 21,
                letterSpacing: -.6,
              ),
            ),
          ),
          if (onAction != null && actionLabel != null)
            TextButton.icon(
              onPressed: onAction,
              style: TextButton.styleFrom(foregroundColor: palette.accent),
              icon: const Icon(Icons.play_arrow_rounded),
              label: Text(actionLabel!),
            )
          else if (trailing != null)
            Text(
              trailing!,
              style: TextStyle(color: palette.muted, fontSize: 12),
            ),
        ],
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (!palette.isClassic) ...[
                Text(
                  overline,
                  style: SkiftTheme.mono(
                    color: palette.muted,
                    size: 9.0,
                    letterSpacing: 1.0,
                    weight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
              ],
              Text(
                title,
                style: context.text.titleMedium?.copyWith(
                  fontSize: palette.isClassic ? 23 : null,
                  color: palette.ink,
                  fontWeight: FontWeight.w800,
                  letterSpacing: palette.isClassic ? -.8 : -.3,
                ),
              ),
            ],
          ),
        ),
        if (actionLabel != null && onAction != null)
          GestureDetector(
            onTap: onAction,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
              decoration: BoxDecoration(
                color: palette.accent.withAlpha(palette.isDark ? 30 : 24),
                borderRadius: BorderRadius.circular(999),
                border: Border.all(
                  color: palette.accent.withAlpha(100),
                  width: 0.75,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.play_arrow_rounded,
                    size: 14,
                    color: palette.isDark ? palette.accent : palette.ink,
                  ),
                  const SizedBox(width: 3),
                  Text(
                    actionLabel!,
                    style: SkiftTheme.mono(
                      color: palette.isDark ? palette.accent : palette.ink,
                      size: 9.5,
                      weight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
            ),
          )
        else if (trailing != null)
          Text(
            trailing!,
            style: SkiftTheme.mono(
              color: palette.muted,
              size: palette.isClassic ? 11 : 9.5,
              weight: FontWeight.w600,
            ),
          ),
      ],
    );
  }
}

class _ExpandListButton extends StatelessWidget {
  const _ExpandListButton({
    required this.palette,
    required this.label,
    required this.expanded,
    required this.onTap,
  });

  final _StatsPalette palette;
  final String label;
  final bool expanded;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      child: TextButton(
        onPressed: onTap,
        style: TextButton.styleFrom(
          backgroundColor: palette.innerCard,
          foregroundColor: palette.ink,
          padding: const EdgeInsets.symmetric(vertical: 9),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: BorderSide(color: palette.border, width: 0.7),
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: context.text.bodySmall?.copyWith(
                color: palette.ink,
                fontWeight: FontWeight.w700,
                fontSize: 11.5,
              ),
            ),
            const SizedBox(width: 4),
            Icon(
              expanded
                  ? Icons.keyboard_arrow_up_rounded
                  : Icons.keyboard_arrow_down_rounded,
              size: 16,
              color: palette.muted,
            ),
          ],
        ),
      ),
    );
  }
}

class _StatsEmptyCard extends StatelessWidget {
  const _StatsEmptyCard({
    required this.palette,
    required this.glyph,
    required this.title,
    required this.message,
  });

  final _StatsPalette palette;
  final StatsGlyph glyph;
  final String title;
  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: palette.card,
        borderRadius: BorderRadius.circular(palette.cardRadius - 2),
        border: Border.all(color: palette.border, width: 0.8),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: palette.innerCard,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: palette.border, width: 0.7),
            ),
            child: Center(
              child: StatsSvgIcon(
                glyph,
                size: 18,
                color: palette.accent,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: context.text.titleSmall?.copyWith(
                    color: palette.ink,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  message,
                  style: context.text.bodySmall?.copyWith(
                    color: palette.muted,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
