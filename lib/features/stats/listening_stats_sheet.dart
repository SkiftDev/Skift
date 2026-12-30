import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/models/media_track.dart';
import '../../core/providers/skift_providers.dart';
import '../../core/stats/listening_stats_service.dart';
import '../../core/theme/skift_theme.dart';
import '../../shared/widgets/genre_character_kit.dart';
import '../../shared/widgets/pill_glide_indicator.dart';
import '../../shared/widgets/rolling_number_text.dart';
import '../../shared/widgets/source_badge.dart';
import '../../shared/widgets/track_artwork.dart';
import '../../shared/widgets/tyfs_icons.dart';
import '../../shared/widgets/tyfs_widgets.dart';
import '../deck/widgets/sound_lab_minimal_widgets.dart';
import 'listening_stats_section.dart';

export 'listening_stats_section.dart';

/// Editorial "Listening stats" deck rendered in Library — intentionally distinct
/// in surface language, hierarchy, and data visuals from Home's pastel
/// `Audio telemetry` bento sheet.
///
/// Features a dark obsidian/alabaster editorial frame, a unified Time Listened
/// ledger with 3-column KPI strip, a smooth animated 7-day cubic-spline area
/// sparkline, an artwork-backed Top Artist spotlight, and a 24-hour peak-hour
/// circadian horizon arc.
///
/// Plays a choreographed one-shot (non-looping) reveal every time the user
/// scrolls this deck into the visible viewport, re-arming cleanly only after
/// it leaves the viewport completely.
class ListeningStatsBentoSheet extends ConsumerStatefulWidget {
  const ListeningStatsBentoSheet({
    super.key,
    this.onOpenDetails,
  });

  final VoidCallback? onOpenDetails;

  @override
  ConsumerState<ListeningStatsBentoSheet> createState() =>
      _ListeningStatsBentoSheetState();
}

class _ListeningStatsBentoSheetState
    extends ConsumerState<ListeningStatsBentoSheet>
    with SingleTickerProviderStateMixin {
  static const Duration _triggerDelay = Duration(milliseconds: 160);
  static const Duration _revealDuration = Duration(milliseconds: 1450);

  late final AnimationController _ctrl;
  ScrollableState? _scrollable;
  ScrollPosition? _scrollPosition;
  Timer? _delayTimer;
  bool _inView = false;
  bool _deactivated = false;
  bool _visibilityCheckScheduled = false;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: _revealDuration,
      value: 0.0,
    );
    _scheduleVisibilityCheck();
  }

  @override
  void activate() {
    super.activate();
    _deactivated = false;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _deactivated = false;
    final nextScrollable = Scrollable.maybeOf(context);
    final nextPos = nextScrollable?.position;
    _scrollable = nextScrollable;
    if (_scrollPosition != nextPos) {
      _scrollPosition?.removeListener(_onScrollChanged);
      _scrollPosition = nextPos;
      _scrollPosition?.addListener(_onScrollChanged);
    }
    _scheduleVisibilityCheck();
  }

  @override
  void deactivate() {
    _deactivated = true;
    _delayTimer?.cancel();
    _delayTimer = null;
    _scrollPosition?.removeListener(_onScrollChanged);
    _scrollPosition = null;
    _scrollable = null;
    super.deactivate();
  }

  @override
  void dispose() {
    _deactivated = true;
    _delayTimer?.cancel();
    _delayTimer = null;
    _scrollPosition?.removeListener(_onScrollChanged);
    _scrollPosition = null;
    _scrollable = null;
    _ctrl.dispose();
    super.dispose();
  }

  void _onScrollChanged() {
    if (!mounted || _deactivated) return;
    _evaluateVisibility();
    _scheduleVisibilityCheck();
  }

  void _scheduleVisibilityCheck() {
    if (_visibilityCheckScheduled || _deactivated) return;
    _visibilityCheckScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _visibilityCheckScheduled = false;
      if (!mounted || _deactivated) return;
      _evaluateVisibility();
    });
  }

  void _evaluateVisibility() {
    if (!mounted || _deactivated) return;
    final renderObject = context.findRenderObject();
    if (renderObject is! RenderBox ||
        !renderObject.attached ||
        !renderObject.hasSize) {
      return;
    }

    final reduceMotion = ref.read(appSettingsProvider).reduceMotion;
    if (reduceMotion) {
      _delayTimer?.cancel();
      _delayTimer = null;
      _inView = true;
      if (_ctrl.value != 1.0) {
        _ctrl.value = 1.0;
      }
      return;
    }

    final scrollable = _scrollable;
    final scrollableBox = (scrollable != null && scrollable.mounted)
        ? scrollable.context.findRenderObject()
        : null;
    final double viewportHeight;
    final double top;
    if (scrollableBox is RenderBox &&
        scrollableBox.attached &&
        scrollableBox.hasSize) {
      viewportHeight = scrollableBox.size.height;
      top = renderObject.localToGlobal(Offset.zero, ancestor: scrollableBox).dy;
    } else {
      final view = WidgetsBinding.instance.platformDispatcher.implicitView;
      viewportHeight =
          view != null ? (view.physicalSize.height / view.devicePixelRatio) : 800.0;
      top = renderObject.localToGlobal(Offset.zero).dy;
    }

    final height = renderObject.size.height;
    final bottom = top + height;

    // Completely outside viewport -> cancel any pending reveal and re-arm off-screen.
    if (bottom <= 0.0 || top >= viewportHeight) {
      _delayTimer?.cancel();
      _delayTimer = null;
      if (_inView) {
        _inView = false;
        _ctrl.stop();
        _ctrl.value = 0.0;
      }
      return;
    }

    final dockInset = (viewportHeight * 0.12).clamp(48.0, 96.0);
    final usableBottom = (viewportHeight - dockInset).clamp(120.0, viewportHeight);
    final visibleTop = top.clamp(0.0, usableBottom);
    final visibleBottom = bottom.clamp(0.0, usableBottom);
    final visiblePx = visibleBottom - visibleTop;
    final triggerThreshold = (height * 0.36).clamp(96.0, 175.0);

    if (!_inView && visiblePx >= triggerThreshold && _delayTimer == null) {
      _delayTimer = Timer(_triggerDelay, () {
        _delayTimer = null;
        if (!mounted || _deactivated || _inView) return;
        _inView = true;
        _ctrl.forward(from: 0.0);
      });
    } else if (!_inView && visiblePx < triggerThreshold * 0.6) {
      _delayTimer?.cancel();
      _delayTimer = null;
    }
  }

  double _seg(
    double t,
    double start,
    double end, [
    Curve curve = Curves.easeOutQuart,
  ]) {
    if (t <= start) return 0.0;
    if (t >= end) return 1.0;
    return curve.transform(((t - start) / (end - start)).clamp(0.0, 1.0));
  }

  void _openDetails() {
    HapticFeedback.selectionClick();
    if (widget.onOpenDetails != null) {
      widget.onOpenDetails!();
    } else {
      ListeningStatsDetailSheet.show(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final reduceMotion = ref.watch(
      appSettingsProvider.select((s) => s.reduceMotion),
    );
    if (reduceMotion && _ctrl.value != 1.0) {
      _ctrl.value = 1.0;
    }

    final statsState = ref.watch(listeningStatsProvider);
    final range = ref.watch(listeningStatsRangeProvider);
    final summary = statsState.summarize(range);
    final tasteProfile = ref.watch(listeningTasteProvider).profile;

    final topArtist = summary.topArtist;
    final personaSpec = GenreCharacterCatalog.match(
      tasteProfile.genres.isNotEmpty ? tasteProfile.genres.first : null,
      fallbacks: [
        if (topArtist != null) topArtist.name,
        ...tasteProfile.genres,
        ...tasteProfile.artists,
      ],
    );
    final personaSubtitle = tasteProfile.genres.isNotEmpty
        ? 'Led by ${tasteProfile.genres.take(2).join(' · ')}'
        : topArtist != null
            ? 'Shaped by ${topArtist.name} & ${summary.totalPlays} plays'
            : 'Play a few tracks to evolve your sound profile';
    final isDark = Theme.of(context).brightness == Brightness.dark;

    // Proportional share fraction for the Top Artist spotlight meter
    final topArtistShare = () {
      if (topArtist == null) return 0.0;
      if (summary.totalListenedSec > 0 && topArtist.listenedSec > 0) {
        return (topArtist.listenedSec / summary.totalListenedSec)
            .clamp(0.14, 1.0);
      }
      if (summary.totalPlays > 0) {
        return (topArtist.plays / summary.totalPlays).clamp(0.14, 1.0);
      }
      return 0.0;
    }();
    final topArtistPct = (topArtistShare * 100).round();

    final peakDay = summary.peakDay;
    final sparklinePillValue = peakDay != null
        ? 'Peak ${peakDay.weekdayShort} · ${peakDay.listenedSec > 0 ? ListeningStatsFormatter.formatDuration(peakDay.listenedSec) : '${peakDay.plays}p'}'
        : 'Ready to track';

    final paceCaption = summary.hasData
        ? (summary.averageDailySec > 0
            ? '${ListeningStatsFormatter.formatDuration(summary.averageDailySec)} / active day'
            : '${summary.activeDays} ${summary.activeDays == 1 ? 'day' : 'days'} active')
        : 'Play music to track';

    final topArtistSub = () {
      if (topArtist == null) return 'Play tracks to unlock';
      final parts = <String>[
        '${topArtist.plays} ${topArtist.plays == 1 ? 'play' : 'plays'}',
        if (topArtist.listenedSec > 0)
          ListeningStatsFormatter.formatDuration(topArtist.listenedSec),
      ];
      return parts.join(' · ');
    }();

    return AnimatedBuilder(
      animation: _ctrl,
      builder: (context, _) {
        final t = reduceMotion ? 1.0 : _ctrl.value;

        final sparklineT = _seg(t, 0.08, 0.80, Curves.easeOutCubic);
        final artistBarT = _seg(t, 0.28, 0.90, Curves.easeOutQuart);
        final circadianT = _seg(t, 0.34, 1.00, Curves.easeOutCubic);

        final fg = SoundLabMinimalPalette.primaryText(context);
        final muted = SoundLabMinimalPalette.subtleText(context);
        final hairline = SoundLabMinimalPalette.hairline(context);
        final innerTileBg = isDark
            ? const Color(0xFF0C0D10)
            : tokens.sheet.withAlpha(220);

        return Container(
          padding: const EdgeInsets.fromLTRB(16, 18, 16, 16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(24),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: isDark
                  ? const [Color(0xFF121317), Color(0xFF07080B)]
                  : [tokens.surface, tokens.canvas],
            ),
            border: Border.all(
              color: hairline,
              width: 0.8,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Clean header row (no kicker subtitle)
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Listening stats',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.text.titleLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.4,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  _CompactRangePillBar(
                    selected: range,
                    onSelect: (next) {
                      if (next == range) return;
                      HapticFeedback.selectionClick();
                      ref.read(listeningStatsRangeProvider.notifier).state =
                          next;
                    },
                  ),
                  const SizedBox(width: 8),
                  TyfsCircleButton(
                    key: const Key('listening_stats_open_details_button'),
                    icon: TyfsIconGlyph.arrowUpRight,
                    size: 34,
                    iconSize: 15,
                    semanticLabel: 'Open Listening Stats details',
                    onTap: _openDetails,
                  ),
                ],
              ),
              const SizedBox(height: 14),

              // Block 1: Editorial Time Ledger + 3-column KPI strip
              GestureDetector(
                key: const Key('listening_stats_time_card'),
                behavior: HitTestBehavior.opaque,
                onTap: _openDetails,
                child: Container(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(18),
                    color: innerTileBg,
                    border: Border.all(
                      color: hairline,
                      width: 0.75,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          StatsSvgIcon(
                            StatsGlyph.timeListened,
                            key: const Key('listening_stats_time_icon'),
                            size: 14,
                            color: fg,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              'Time Listened',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: context.text.bodySmall?.copyWith(
                                color: muted,
                                fontWeight: FontWeight.w700,
                                fontSize: 11.5,
                              ),
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3.5,
                            ),
                            decoration: BoxDecoration(
                              color: SoundLabMinimalPalette.capsuleFill(context),
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(
                                color: hairline,
                                width: 0.7,
                              ),
                            ),
                            child: Text(
                              summary.hasData
                                  ? '${summary.activeDays}D ACTIVE'
                                  : range.shortLabel,
                              style: SkiftTheme.mono(
                                color: fg,
                                size: 8.5,
                                weight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Flexible(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: RollingNumberText(
                                text: ListeningStatsFormatter.formatDuration(
                                  summary.totalListenedSec,
                                ),
                                reduceMotion: reduceMotion,
                                duration: const Duration(milliseconds: 920),
                                style: SkiftTheme.display(
                                  color: tokens.ink,
                                  size: 34,
                                  weight: FontWeight.w800,
                                  height: 1.0,
                                  letterSpacing: -1.3,
                                  fontFamily: tokens.fontFamily,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Padding(
                              padding: const EdgeInsets.only(bottom: 4),
                              child: Text(
                                paceCaption,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                textAlign: TextAlign.right,
                                style: context.text.bodySmall?.copyWith(
                                  color: tokens.inkMuted,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 13),
                      Container(
                        height: 1,
                        color: tokens.border.withAlpha(isDark ? 140 : 175),
                      ),
                      const SizedBox(height: 11),
                      Row(
                        children: [
                          Expanded(
                            child: _EditorialKpiCell(
                              label: 'PLAYS',
                              value: '${summary.totalPlays}',
                              sub: '${summary.uniqueTracks} tracks',
                              reduceMotion: reduceMotion,
                              rollDelay: const Duration(milliseconds: 100),
                            ),
                          ),
                          Container(
                            width: 1,
                            height: 28,
                            color: tokens.border.withAlpha(isDark ? 140 : 175),
                          ),
                          Expanded(
                            child: _EditorialKpiCell(
                              label: 'STREAK',
                              value: '${summary.currentStreakDays}d',
                              sub: 'best ${summary.longestStreakDays}d',
                              alignCenter: true,
                              reduceMotion: reduceMotion,
                              rollDelay: const Duration(milliseconds: 170),
                            ),
                          ),
                          Container(
                            width: 1,
                            height: 28,
                            color: tokens.border.withAlpha(isDark ? 140 : 175),
                          ),
                          Expanded(
                            child: _EditorialKpiCell(
                              label: 'ARTISTS',
                              value: '${summary.uniqueArtists}',
                              sub: summary.topGenre ?? 'library',
                              alignEnd: true,
                              reduceMotion: reduceMotion,
                              rollDelay: const Duration(milliseconds: 240),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 10),

              // Block 2: Smooth 7-Day Activity Area Sparkline
              ListeningActivitySparkline(
                key: const Key('listening_stats_rhythm_banner'),
                peakLabel: sparklinePillValue,
                buckets: summary.last7Days,
                revealProgress: sparklineT,
                onTap: _openDetails,
              ),
              const SizedBox(height: 10),

              // Block 3: Asymmetric Editorial Spotlight (Top Artist + Peak Hour)
              Row(
                children: [
                  Expanded(
                    flex: 6,
                    child: GestureDetector(
                      key: const Key('listening_stats_top_artist_card'),
                      behavior: HitTestBehavior.opaque,
                      onTap: _openDetails,
                      child: Container(
                        height: 122,
                        padding: const EdgeInsets.all(13),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(18),
                          color: innerTileBg,
                          border: Border.all(
                            color: hairline,
                            width: 0.75,
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                TrackArtwork(
                                  imageUrl: topArtist?.artworkUrl ?? '',
                                  localPath: topArtist?.localCoverPath ?? '',
                                  seed: (topArtist?.name.hashCode ?? 17).abs(),
                                  size: 34,
                                  radius: 999,
                                ),
                                const SizedBox(width: 9),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        topArtist != null
                                            ? '#1 ARTIST'
                                            : 'SPOTLIGHT',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: SkiftTheme.mono(
                                          color: tokens.inkMuted,
                                          size: 8.2,
                                          letterSpacing: 0.7,
                                          weight: FontWeight.w700,
                                        ),
                                      ),
                                      const SizedBox(height: 1),
                                      Text(
                                        topArtist?.name ?? 'Top Artist',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: context.text.titleSmall?.copyWith(
                                          color: tokens.ink,
                                          fontWeight: FontWeight.w800,
                                          fontSize: 13.5,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            const Spacer(),
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    topArtist != null ? 'Listening share' : 'No plays yet',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: context.text.bodySmall?.copyWith(
                                      color: tokens.inkMuted,
                                      fontSize: 10,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                                if (topArtist != null)
                                  Text(
                                    '$topArtistPct%',
                                    style: SkiftTheme.mono(
                                      color: fg,
                                      size: 9.5,
                                      weight: FontWeight.w800,
                                    ),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 5),
                            LayoutBuilder(
                              builder: (context, constraints) {
                                final maxW = constraints.maxWidth;
                                final frac = topArtist != null
                                    ? (0.10 +
                                        (0.90 * topArtistShare) * artistBarT)
                                    : (0.08 + 0.08 * artistBarT);
                                return Container(
                                  height: 5,
                                  width: maxW,
                                  decoration: BoxDecoration(
                                    color: tokens.border
                                        .withAlpha(isDark ? 145 : 180),
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                  alignment: Alignment.centerLeft,
                                  child: Container(
                                    height: 5,
                                    width: (maxW * frac).clamp(8.0, maxW),
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(999),
                                      gradient: LinearGradient(
                                        colors: isDark
                                            ? const [
                                                Color(0xFFF2F3F5),
                                                Color(0xFF9EA2AB),
                                              ]
                                            : [fg, muted],
                                      ),
                                    ),
                                  ),
                                );
                              },
                            ),
                            const SizedBox(height: 7),
                            Text(
                              topArtistSub,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: context.text.bodySmall?.copyWith(
                                color: tokens.inkMuted,
                                fontSize: 10.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 4,
                    child: GestureDetector(
                      key: const Key('listening_stats_peak_card'),
                      behavior: HitTestBehavior.opaque,
                      onTap: _openDetails,
                      child: Container(
                        height: 122,
                        padding: const EdgeInsets.all(13),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(18),
                          color: innerTileBg,
                          border: Border.all(
                            color: hairline,
                            width: 0.75,
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                StatsSvgIcon(
                                  StatsGlyph.peakWindow,
                                  size: 12.5,
                                  color: tokens.accent,
                                ),
                                const SizedBox(width: 5),
                                Expanded(
                                  child: Text(
                                    'PEAK HOUR',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: SkiftTheme.mono(
                                      color: tokens.inkMuted,
                                      size: 8.2,
                                      letterSpacing: 0.7,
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
                                  width: 68,
                                  height: 38,
                                  child: CustomPaint(
                                    painter: CircadianArcPainter(
                                      peakHour: summary.peakHour,
                                      revealProgress: circadianT,
                                      accent: tokens.accent,
                                      trackColor: tokens.border
                                          .withAlpha(isDark ? 185 : 210),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              summary.peakHour != null
                                  ? summary.peakHourFormatted
                                  : 'Ready',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: SkiftTheme.display(
                                color: tokens.ink,
                                size: 15.5,
                                weight: FontWeight.w800,
                                height: 1.05,
                                letterSpacing: -0.4,
                                fontFamily: tokens.fontFamily,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              summary.peakWindowLabel,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: context.text.bodySmall?.copyWith(
                                color: tokens.inkMuted,
                                fontSize: 10,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              ListeningSoundPersonaCard(
                spec: personaSpec,
                subtitle: personaSubtitle,
                revealProgress: _seg(t, 0.58, 1.0),
                innerTileBg: innerTileBg,
                onTap: _openDetails,
              ),
            ],
          ),
        );
      },
    );
  }
}

class _EditorialKpiCell extends StatelessWidget {
  const _EditorialKpiCell({
    required this.label,
    required this.value,
    required this.sub,
    this.alignCenter = false,
    this.alignEnd = false,
    this.reduceMotion = false,
    this.rollDelay = Duration.zero,
  });

  final String label;
  final String value;
  final String sub;
  final bool alignCenter;
  final bool alignEnd;
  final bool reduceMotion;
  final Duration rollDelay;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final align = alignEnd
        ? CrossAxisAlignment.end
        : (alignCenter ? CrossAxisAlignment.center : CrossAxisAlignment.start);
    final textAlign = alignEnd
        ? TextAlign.right
        : (alignCenter ? TextAlign.center : TextAlign.left);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6),
      child: Column(
        crossAxisAlignment: align,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: textAlign,
            style: SkiftTheme.mono(
              color: tokens.inkMuted,
              size: 8.0,
              letterSpacing: 0.7,
              weight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: RollingNumberText(
              text: value,
              reduceMotion: reduceMotion,
              delay: rollDelay,
              duration: const Duration(milliseconds: 840),
              style: SkiftTheme.display(
                color: tokens.ink,
                size: 16.5,
                weight: FontWeight.w800,
                height: 1.05,
                letterSpacing: -0.4,
                fontFamily: tokens.fontFamily,
              ),
            ),
          ),
          const SizedBox(height: 1),
          Text(
            sub,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: textAlign,
            style: context.text.bodySmall?.copyWith(
              color: tokens.inkMuted,
              fontSize: 9.5,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}

class _CompactRangePillBar extends StatelessWidget {
  const _CompactRangePillBar({
    required this.selected,
    required this.onSelect,
  });

  final ListeningStatsRange selected;
  final ValueChanged<ListeningStatsRange> onSelect;

  @override
  Widget build(BuildContext context) {
    final fg = SoundLabMinimalPalette.primaryText(context);
    final muted = SoundLabMinimalPalette.subtleText(context);
    final hairline = SoundLabMinimalPalette.hairline(context);
    const ranges = ListeningStatsRange.values;
    final selectedIdx = ranges.indexOf(selected).clamp(0, ranges.length - 1);
    return Container(
      width: ranges.length * 44.0 + 5.0,
      padding: const EdgeInsets.all(2.5),
      decoration: BoxDecoration(
        color: SoundLabMinimalPalette.capsuleFill(context),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: hairline, width: 0.7),
      ),
      child: PillGlideTrack(
        count: ranges.length,
        selectedIndex: selectedIdx,
        pillDecoration: BoxDecoration(
          color: SoundLabMinimalPalette.capsuleActiveFill(context),
          borderRadius: BorderRadius.circular(999),
        ),
        child: Row(
          children: ranges.map((range) {
            final active = range == selected;
            return Expanded(
              child: GestureDetector(
                key: Key('listening_stats_range_${range.name}'),
                behavior: HitTestBehavior.opaque,
                onTap: () => onSelect(range),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4.5),
                  child: Center(
                    child: Text(
                      range.shortLabel,
                      style: SkiftTheme.mono(
                        color: active ? fg : muted,
                        size: 9.0,
                        weight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
              ),
            );
          }).toList(growable: false),
        ),
      ),
    );
  }
}

/// Smooth animated 7-day listening activity area sparkline rendered inside the
/// Library editorial Listening stats deck.
class ListeningActivitySparkline extends StatelessWidget {
  const ListeningActivitySparkline({
    required this.peakLabel,
    required this.buckets,
    required this.revealProgress,
    this.onTap,
    super.key,
  });

  final String peakLabel;
  final List<DailyListeningBucket> buckets;
  final double revealProgress;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    var maxScore = 0.0;
    var peakIndex = -1;
    for (var i = 0; i < buckets.length; i++) {
      final score = buckets[i].activityScore;
      if (score > maxScore) {
        maxScore = score;
        peakIndex = i;
      }
    }

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.fromLTRB(15, 13, 15, 11),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          color: isDark
              ? const Color(0xFF0A0B0E)
              : tokens.sheet.withAlpha(190),
          border: Border.all(
            color: SoundLabMinimalPalette.hairline(context),
            width: 0.75,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                StatsSvgIcon(
                  StatsGlyph.activity,
                  size: 14,
                  color: SoundLabMinimalPalette.primaryText(context),
                ),
                const SizedBox(width: 6),
                Text(
                  '7-Day Activity',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.titleSmall?.copyWith(
                    color: tokens.ink,
                    fontWeight: FontWeight.w700,
                    fontSize: 13,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8.5,
                        vertical: 3.5,
                      ),
                      decoration: BoxDecoration(
                        color: tokens.accent.withAlpha(isDark ? 24 : 26),
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(
                          color: tokens.accent.withAlpha(isDark ? 65 : 80),
                        ),
                      ),
                      child: Text(
                        peakLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: SkiftTheme.mono(
                          color: isDark ? tokens.accent : tokens.ink,
                          size: 8.8,
                          weight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 68,
              width: double.infinity,
              child: CustomPaint(
                painter: _ActivitySparklinePainter(
                  buckets: buckets,
                  revealProgress: revealProgress,
                  accent: tokens.accent,
                  gridColor: tokens.border.withAlpha(isDark ? 120 : 155),
                  surfaceColor: isDark ? tokens.canvas : tokens.surface,
                ),
              ),
            ),
            const SizedBox(height: 7),
            Row(
              children: List.generate(buckets.length, (i) {
                final b = buckets[i];
                final isPeak = i == peakIndex && maxScore > 0;
                return Expanded(
                  child: Text(
                    b.isToday ? 'Now' : b.weekdayShort,
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: SkiftTheme.mono(
                      color: isPeak
                          ? (isDark ? tokens.accent : tokens.ink)
                          : (b.isToday ? tokens.ink : tokens.inkMuted),
                      size: 8.5,
                      weight: (b.isToday || isPeak)
                          ? FontWeight.w800
                          : FontWeight.w600,
                    ),
                  ),
                );
              }),
            ),
          ],
        ),
      ),
    );
  }
}

class _ActivitySparklinePainter extends CustomPainter {
  const _ActivitySparklinePainter({
    required this.buckets,
    required this.revealProgress,
    required this.accent,
    required this.gridColor,
    required this.surfaceColor,
  });

  final List<DailyListeningBucket> buckets;
  final double revealProgress;
  final Color accent;
  final Color gridColor;
  final Color surfaceColor;

  @override
  void paint(Canvas canvas, Size size) {
    if (buckets.isEmpty) return;

    const topPad = 10.0;
    const bottomPad = 6.0;
    final usableH = math.max(12.0, size.height - topPad - bottomPad);
    final baseY = size.height - bottomPad;

    // Subtle horizontal guide hairlines
    final gridPaint = Paint()
      ..color = gridColor
      ..strokeWidth = 0.8;
    for (final frac in const [0.0, 0.5, 1.0]) {
      final y = topPad + usableH * frac;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }

    final count = buckets.length;
    final step = size.width / count;
    var maxScore = 0.0;
    var peakIdx = -1;
    for (var i = 0; i < count; i++) {
      final score = buckets[i].activityScore;
      if (score > maxScore) {
        maxScore = score;
        peakIdx = i;
      }
    }

    final p = revealProgress.clamp(0.0, 1.0);
    final points = <Offset>[];
    for (var i = 0; i < count; i++) {
      final x = i * step + step / 2;
      final score = buckets[i].activityScore;
      final norm = maxScore > 0 ? (score / maxScore).clamp(0.0, 1.0) : 0.0;
      final y = maxScore > 0
          ? baseY - (usableH * (0.08 + 0.88 * norm))
          : baseY - usableH * 0.14;
      points.add(Offset(x, y));
    }

    // Build smooth monotone-friendly cubic spline path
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

    // Clip horizontally for smooth left-to-right sweep reveal
    final clipWidth = (size.width * p).clamp(0.0, size.width);
    canvas.save();
    canvas.clipRect(Rect.fromLTWH(0, 0, clipWidth, size.height));

    final areaPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          accent.withAlpha(maxScore > 0 ? 74 : 28),
          accent.withAlpha(0),
        ],
      ).createShader(Rect.fromLTWH(0, topPad, size.width, usableH));
    canvas.drawPath(areaPath, areaPaint);

    final strokePaint = Paint()
      ..color = maxScore > 0 ? accent : accent.withAlpha(115)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.1
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(linePath, strokePaint);

    // Draw subtle data nodes + glowing peak ring
    for (var i = 0; i < points.length; i++) {
      final pt = points[i];
      final hasActivity = buckets[i].activityScore > 0;
      if (i == peakIdx && maxScore > 0) {
        canvas.drawCircle(pt, 6.2, Paint()..color = accent.withAlpha(55));
        canvas.drawCircle(pt, 3.6, Paint()..color = accent);
        canvas.drawCircle(pt, 1.6, Paint()..color = surfaceColor);
      } else if (hasActivity) {
        canvas.drawCircle(pt, 2.5, Paint()..color = accent.withAlpha(220));
      } else {
        canvas.drawCircle(pt, 1.8, Paint()..color = accent.withAlpha(90));
      }
    }

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _ActivitySparklinePainter oldDelegate) =>
      oldDelegate.revealProgress != revealProgress ||
      oldDelegate.buckets != buckets ||
      oldDelegate.accent != accent ||
      oldDelegate.gridColor != gridColor;
}

/// Miniature 24-hour circadian horizon arc showing where the user's peak
/// listening hour sits across the day/night cycle.
class CircadianArcPainter extends CustomPainter {
  const CircadianArcPainter({
    required this.peakHour,
    required this.revealProgress,
    required this.accent,
    required this.trackColor,
  });

  final int? peakHour;
  final double revealProgress;
  final Color accent;
  final Color trackColor;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height - 5);
    final radius = math.min(size.width * 0.44, size.height - 9);
    final arcRect = Rect.fromCircle(center: center, radius: radius);

    // Background 180-degree horizon arc
    final trackPaint = Paint()
      ..color = trackColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.2
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(arcRect, math.pi, math.pi, false, trackPaint);

    // Subtle 5-tick dial markers (0h, 6h, 12h, 18h, 24h)
    final tickPaint = Paint()
      ..color = trackColor.withAlpha(200)
      ..strokeWidth = 1.2
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i <= 4; i++) {
      final a = math.pi + (math.pi * (i / 4));
      final p0 = Offset(
        center.dx + math.cos(a) * (radius - 6.5),
        center.dy + math.sin(a) * (radius - 6.5),
      );
      final p1 = Offset(
        center.dx + math.cos(a) * (radius - 3.5),
        center.dy + math.sin(a) * (radius - 3.5),
      );
      canvas.drawLine(p0, p1, tickPaint);
    }

    final p = revealProgress.clamp(0.0, 1.0);
    final targetFrac = peakHour != null ? (peakHour! / 23.0).clamp(0.04, 0.96) : 0.5;
    final activeSweep = math.pi * targetFrac * p;

    if (peakHour != null && activeSweep > 0.01) {
      final activePaint = Paint()
        ..color = accent
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.2
        ..strokeCap = StrokeCap.round;
      canvas.drawArc(arcRect, math.pi, activeSweep, false, activePaint);

      final markerAngle = math.pi + activeSweep;
      final marker = Offset(
        center.dx + math.cos(markerAngle) * radius,
        center.dy + math.sin(markerAngle) * radius,
      );
      canvas.drawCircle(marker, 5.5, Paint()..color = accent.withAlpha(65));
      canvas.drawCircle(marker, 3.0, Paint()..color = accent);
    } else {
      const idleAngle = math.pi + math.pi * 0.5;
      final marker = Offset(
        center.dx + math.cos(idleAngle) * radius,
        center.dy + math.sin(idleAngle) * radius,
      );
      canvas.drawCircle(marker, 2.6, Paint()..color = accent.withAlpha(110));
    }
  }

  @override
  bool shouldRepaint(covariant CircadianArcPainter oldDelegate) =>
      oldDelegate.peakHour != peakHour ||
      oldDelegate.revealProgress != revealProgress ||
      oldDelegate.accent != accent ||
      oldDelegate.trackColor != trackColor;
}

/// Compatibility launcher for Listening Stats full view. Opens the standalone
/// [ListeningStatsPage] route instead of a bottom modal sheet.
class ListeningStatsDetailSheet extends StatelessWidget {
  const ListeningStatsDetailSheet({super.key});

  static Future<void> show(BuildContext context) {
    return ListeningStatsPage.open(context);
  }

  @override
  Widget build(BuildContext context) {
    return ListeningStatsSection(
      onBack: () => Navigator.of(context).maybePop(),
    );
  }
}

class StatsProviderBadge extends StatelessWidget {
  const StatsProviderBadge({
    required this.provider,
    required this.logoSize,
    super.key,
  });

  final TrackProvider provider;
  final double logoSize;

  @override
  Widget build(BuildContext context) {
    final (String? asset, String label) = switch (provider) {
      TrackProvider.ytmusic => ('assets/icons/yt_music.svg', 'YouTube Music'),
      TrackProvider.soundcloud => ('assets/icons/soundcloud.svg', 'SoundCloud'),
      _ => (null, ''),
    };
    if (asset != null) {
      return Semantics(
        label: label,
        child: SvgPicture.asset(
          asset,
          width: logoSize,
          height: logoSize,
        ),
      );
    }
    return SourceBadge(provider: provider, compact: true);
  }
}

enum StatsGlyph {
  timeListened,
  totalPlays,
  dayStreak,
  peakWindow,
  activity,
  reset,
}

class StatsSvgIcon extends StatelessWidget {
  const StatsSvgIcon(
    this.glyph, {
    required this.size,
    required this.color,
    super.key,
  });

  final StatsGlyph glyph;
  final double size;
  final Color color;

  static const Map<StatsGlyph, String> _kSvgMarkup = <StatsGlyph, String>{
    StatsGlyph.timeListened: '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none">
  <circle cx="12" cy="12" r="8.6" fill="#FFFFFF" fill-opacity="0.16" stroke="#FFFFFF" stroke-width="1.7"/>
  <path d="M12 7.4v4.9l3.3 2.0" stroke="#FFFFFF" stroke-width="1.75" stroke-linecap="round" stroke-linejoin="round"/>
</svg>''',
    StatsGlyph.totalPlays: '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none">
  <circle cx="12" cy="12" r="8.6" fill="#FFFFFF" fill-opacity="0.14" stroke="#FFFFFF" stroke-width="1.7"/>
  <path d="M10.2 8.7 15.8 12l-5.6 3.3V8.7Z" fill="#FFFFFF" stroke="#FFFFFF" stroke-width="1.05" stroke-linejoin="round"/>
</svg>''',
    StatsGlyph.dayStreak: '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none">
  <path d="M12.7 3.4c.4 3.0-1.9 4.7-1.9 7.0 0 1.2.9 2.1 2.0 2.1 1.4 0 2.3-1.2 2.4-2.7 1.9 1.6 3.1 3.8 3.1 6.1a6.3 6.3 0 0 1-12.6 0c0-3.4 2.1-6.4 4.4-8.8.9-.9 1.8-2.2 2.6-3.7Z" fill="#FFFFFF" fill-opacity="0.18" stroke="#FFFFFF" stroke-width="1.65" stroke-linejoin="round"/>
</svg>''',
    StatsGlyph.peakWindow: '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none">
  <path d="M6.8 16.0a5.2 5.2 0 0 1 10.4 0" fill="#FFFFFF" fill-opacity="0.18" stroke="#FFFFFF" stroke-width="1.7" stroke-linecap="round"/>
  <path d="M3.8 16.0h16.4" stroke="#FFFFFF" stroke-width="1.7" stroke-linecap="round"/>
  <path d="M12 5.4v2.3M6.3 8.0l1.6 1.6M17.7 8.0l-1.6 1.6" stroke="#FFFFFF" stroke-width="1.65" stroke-linecap="round"/>
</svg>''',
    StatsGlyph.activity: '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none">
  <path d="M3.4 13.8h3.4l2.3-6.4 3.1 9.4 2.6-5.2 1.7 2.2h4.1" stroke="#FFFFFF" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"/>
</svg>''',
    StatsGlyph.reset: '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none">
  <path d="M4.6 12a7.4 7.4 0 1 1 2.2 5.3" stroke="#FFFFFF" stroke-width="1.75" stroke-linecap="round"/>
  <path d="M4.6 7.3v4.7h4.7" stroke="#FFFFFF" stroke-width="1.75" stroke-linecap="round" stroke-linejoin="round"/>
</svg>''',
  };

  @override
  Widget build(BuildContext context) {
    return SvgPicture.string(
      _kSvgMarkup[glyph]!,
      width: size,
      height: size,
      colorFilter: ColorFilter.mode(color, BlendMode.srcIn),
    );
  }
}
