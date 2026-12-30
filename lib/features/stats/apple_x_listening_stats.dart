part of 'listening_stats_section.dart';

class _AppleXStatsHeader extends StatelessWidget {
  const _AppleXStatsHeader({required this.palette, required this.onBack});
  final _StatsPalette palette;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    Widget control(IconData icon, String label, VoidCallback action, Key key) =>
        AppleXGlassCapsule(
          dark: palette.isDark,
          borderRadius: BorderRadius.circular(24),
          child: IconButton(
            key: key,
            tooltip: label,
            color: palette.ink,
            constraints: const BoxConstraints.tightFor(width: 46, height: 46),
            icon: Icon(icon),
            onPressed: action,
          ),
        );
    return SafeArea(
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
        child: Row(
          children: [
            control(
              Icons.arrow_back_ios_new_rounded,
              'Back',
              onBack,
              const Key('listening_stats_back_button'),
            ),
            Expanded(
              child: Semantics(
                header: true,
                child: Text(
                  'Listening Stats',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 20,
                    letterSpacing: -.5,
                    fontWeight: FontWeight.w700,
                    color: palette.ink,
                  ),
                ),
              ),
            ),
            control(
              Icons.menu_book_rounded,
              'Listening Journal',
              () => ListeningJournalPage.show(context),
              const Key('stats_open_journal'),
            ),
          ],
        ),
      ),
    );
  }
}

class _AppleXRangeBar extends StatelessWidget {
  const _AppleXRangeBar({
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
    const ranges = ListeningStatsRange.values;
    return Container(
      height: 48,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: palette.ink.withAlpha(20),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          AnimatedAlign(
            duration: reduceMotion
                ? Duration.zero
                : const Duration(milliseconds: 210),
            curve: Curves.easeOutCubic,
            alignment: AlignmentDirectional(selected.index - 1.0, 0),
            child: FractionallySizedBox(
              widthFactor: 1 / ranges.length,
              heightFactor: 1,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color:
                      palette.isDark ? const Color(0xff48484a) : Colors.white,
                  boxShadow: const [
                    BoxShadow(
                      color: Colors.black12,
                      blurRadius: 4,
                      offset: Offset(0, 1),
                    ),
                  ],
                  borderRadius: BorderRadius.circular(13),
                ),
              ),
            ),
          ),
          Row(
            children: [
              for (final range in ranges)
                Expanded(
                  child: Semantics(
                    selected: selected == range,
                    child: TextButton(
                      key: Key('detail_stats_range_${range.name}'),
                      style: TextButton.styleFrom(
                        padding: EdgeInsets.zero,
                        foregroundColor: palette.ink,
                      ),
                      onPressed: () => onSelect(range),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          range.fullLabel.replaceFirst('Last ', ''),
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: selected == range
                                ? FontWeight.w700
                                : FontWeight.w500,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

typedef _ActivityBar = ({String label, String date, int seconds, int plays});

class _AppleXOverview extends StatefulWidget {
  const _AppleXOverview({
    super.key,
    required this.palette,
    required this.summary,
    required this.stats,
    required this.reduceMotion,
  });
  final _StatsPalette palette;
  final ListeningStatsSummary summary;
  final ListeningStatsState stats;
  final bool reduceMotion;

  @override
  State<_AppleXOverview> createState() => _AppleXOverviewState();
}

class _AppleXOverviewState extends State<_AppleXOverview> {
  int? selected;
  bool showPlays = false;

  List<_ActivityBar> _bars(MaterialLocalizations dates) {
    final summary = widget.summary;
    if (summary.range != ListeningStatsRange.month30d) {
      return [
        for (final day in summary.last7Days)
          (
            label: day.weekdayShort,
            date: dates.formatMediumDate(DateTime.parse(day.dateKey)),
            seconds: day.listenedSec,
            plays: day.plays
          ),
      ];
    }
    final today = DateTime.parse(summary.last7Days.last.dateKey);
    DateTime day(int offset) =>
        DateTime(today.year, today.month, today.day - 29 + offset);
    return List.generate(6, (i) {
      final start = day(i * 5);
      final end = day(i * 5 + 4);
      var seconds = 0;
      var plays = 0;
      for (var j = 0; j < 5; j++) {
        final key = ListeningStatsFormatter.dateKey(day(i * 5 + j));
        seconds += widget.stats.dailyListenedSec[key] ?? 0;
        plays += widget.stats.dailyPlays[key] ?? 0;
      }
      return (
        label: '${start.day}–${end.day}',
        date: '${dates.formatShortDate(start)} – ${dates.formatShortDate(end)}',
        seconds: seconds,
        plays: plays
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final s = widget.summary;
    final bars = _bars(MaterialLocalizations.of(context));
    const duration = ListeningStatsFormatter.formatDuration;
    int value(_ActivityBar b) => showPlays ? b.plays : b.seconds;
    final artist = s.topArtist;
    final peak = bars.map(value).fold<int>(0, math.max);
    final current = selected == null ? null : bars[selected!];
    String detail(_ActivityBar b) =>
        '${b.date} · ${duration(b.seconds)} · ${b.plays} ${b.plays == 1 ? "play" : "plays"}';
    final muted =
        TextStyle(color: p.muted, fontSize: 13, fontWeight: FontWeight.w500);
    final period = s.range == ListeningStatsRange.month30d
        ? '5-day totals'
        : 'Last 7 days';
    void select(int i) {
      HapticFeedback.selectionClick();
      setState(() => selected = selected == i ? null : i);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          key: const Key('listening_stats_hero_card'),
          clipBehavior: Clip.antiAlias,
          margin: const EdgeInsets.only(top: 4, bottom: 14),
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(p.cardRadius),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Color.alphaBlend(p.accent.withAlpha(26), p.card),
                p.card,
                p.card,
              ],
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  if (artist != null)
                    Positioned.fill(
                      top: -18,
                      left: -18,
                      right: -18,
                      child: ListeningArtistPortrait(
                        progressiveBlur: true,
                        request: (
                          name: artist.name,
                          trackArt: artist.artworkUrl
                        ),
                        reduceMotion: widget.reduceMotion,
                        fallback: Align(
                          alignment: Alignment.centerRight,
                          child: Padding(
                            padding: const EdgeInsets.only(
                              right: 12,
                              bottom: 10,
                            ),
                            child: Image.asset(
                              'assets/illustrations/listening_kitten.webp',
                              key: const Key('listening_stats_kitten'),
                              width: 114,
                              fit: BoxFit.contain,
                              excludeFromSemantics: true,
                            ),
                          ),
                        ),
                      ),
                    ),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: FractionallySizedBox(
                      widthFactor: artist == null ? 1 : .60,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(
                                Icons.graphic_eq_rounded,
                                color: p.accent,
                                size: 20,
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  'Time listened',
                                  style: TextStyle(
                                    color: p.accent,
                                    fontSize: 15,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              duration(s.totalListenedSec),
                              style: TextStyle(
                                color: p.ink,
                                fontSize: 46,
                                fontWeight: FontWeight.w700,
                                letterSpacing: -1.8,
                                height: 1.25,
                              ),
                            ),
                          ),
                          if (artist != null) ...[
                            const SizedBox(height: 6),
                            AppleXGlassCapsule(
                              dark: p.isDark,
                              borderRadius: BorderRadius.circular(16),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 6,
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.star_rounded,
                                      color: p.accent,
                                      size: 16,
                                    ),
                                    const SizedBox(width: 4),
                                    Flexible(
                                      child: Text(
                                        context.musicArtist(artist.name),
                                        key: const Key(
                                          'listening_stats_featured_artist',
                                        ),
                                        semanticsLabel:
                                            'Top artist, ${artist.name}',
                                        style: TextStyle(
                                          color: p.ink,
                                          fontSize: 13,
                                          fontWeight: FontWeight.w600,
                                        ),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(height: 6),
                          ],
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              if (!s.hasData)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  child: Text(
                    widget.stats.lifetimePlays > 0
                        ? 'No listening in this period. Try a longer range.'
                        : 'Play a song to start your chart and discover your top artists.',
                    style: muted,
                  ),
                )
              else ...[
                Wrap(
                  spacing: 12,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(period, style: muted),
                    TextButton.icon(
                      key: const Key('stats_toggle_metric'),
                      style: TextButton.styleFrom(
                        foregroundColor: p.accent,
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                      ),
                      onPressed: () => setState(() => showPlays = !showPlays),
                      icon: const Icon(Icons.swap_vert_rounded, size: 17),
                      label: Text(showPlays ? 'Plays' : 'Time'),
                    ),
                  ],
                ),
                Row(
                  children: [
                    for (var i = 0; i < bars.length; i++)
                      Expanded(
                        child: Semantics(
                          button: true,
                          selected: i == selected,
                          label: detail(bars[i]),
                          onTap: () => select(i),
                          excludeSemantics: true,
                          child: GestureDetector(
                            key: Key('stats_bar_$i'),
                            behavior: HitTestBehavior.opaque,
                            onTap: () => select(i),
                            child: Column(
                              children: [
                                SizedBox(
                                  height: 98,
                                  child: FractionallySizedBox(
                                    widthFactor: .58,
                                    child: Stack(
                                      alignment: Alignment.bottomCenter,
                                      children: [
                                        Container(
                                          decoration: BoxDecoration(
                                            color: p.ink.withAlpha(12),
                                            borderRadius: BorderRadius.circular(
                                              9,
                                            ),
                                          ),
                                        ),
                                        AnimatedContainer(
                                          duration: widget.reduceMotion
                                              ? Duration.zero
                                              : const Duration(
                                                  milliseconds: 260,
                                                ),
                                          curve: Curves.easeOutCubic,
                                          height: value(bars[i]) == 0
                                              ? 0
                                              : math.max(
                                                  5.0,
                                                  98 * value(bars[i]) / peak,
                                                ),
                                          decoration: BoxDecoration(
                                            borderRadius: BorderRadius.circular(
                                              9,
                                            ),
                                            color: selected == null ||
                                                    selected == i
                                                ? p.accent
                                                : p.accent.withAlpha(80),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 7),
                                FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(
                                    bars[i].label,
                                    style: muted.copyWith(
                                      fontSize: 11,
                                      color: selected == i ? p.accent : p.muted,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                Center(
                  child: Semantics(
                    liveRegion: true,
                    child: Text(
                      current == null
                          ? 'Tap a bar for details'
                          : detail(current),
                      textAlign: TextAlign.center,
                      style: muted.copyWith(
                        color: current == null ? p.muted : p.ink,
                      ),
                    ),
                  ),
                ),
              ],
              Divider(height: 30, color: p.border),
              Row(
                children: [
                  for (final item in [
                    (s.totalPlays, 'Plays'),
                    (s.uniqueTracks, 'Tracks'),
                    (s.uniqueArtists, 'Artists'),
                  ])
                    Expanded(
                      child: Column(
                        children: [
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              '${item.$1}',
                              style: TextStyle(
                                color: p.ink,
                                fontWeight: FontWeight.w700,
                                fontSize: 22,
                              ),
                            ),
                          ),
                          Text(item.$2, style: muted),
                        ],
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
        if (s.hasData) ...[
          Container(
            padding: const EdgeInsets.all(16),
            margin: const EdgeInsets.only(bottom: 24),
            decoration: BoxDecoration(
              color: p.card,
              borderRadius: BorderRadius.circular(p.cardRadius),
            ),
            child: Column(
              children: [
                for (final row in [
                  (
                    Icons.local_fire_department_rounded,
                    'Current streak',
                    '${s.currentStreakDays}d · Best ${s.longestStreakDays}d'
                  ),
                  (
                    Icons.calendar_today_rounded,
                    'Per active day',
                    duration(s.averageDailySec)
                  ),
                  (
                    Icons.repeat_rounded,
                    'Plays per track',
                    s.uniqueTracks == 0
                        ? '—'
                        : (s.totalPlays / s.uniqueTracks).toStringAsFixed(1)
                  ),
                ])
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 7),
                    child: Row(
                      children: [
                        Icon(row.$1, size: 20, color: p.accent),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            row.$2,
                            style: TextStyle(
                              color: p.ink,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                        Flexible(
                          child: Text(
                            row.$3,
                            textAlign: TextAlign.end,
                            style: muted,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}
