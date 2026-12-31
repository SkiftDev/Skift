part of 'listening_stats_section.dart';

class _PulseMark extends StatelessWidget {
  const _PulseMark({required this.range, required this.reduceMotion});
  final ListeningStatsRange range;
  final bool reduceMotion;
  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        key: ValueKey(range),
        tween: Tween(begin: reduceMotion ? 1 : 0, end: 1),
        duration: const Duration(milliseconds: 1050),
        builder: (context, t, _) => SizedBox(
          height: 24,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final (i, h) in [9, 16, 23, 14, 8].indexed)
                Container(
                  width: 3.6,
                  margin: const EdgeInsets.symmetric(horizontal: 1),
                  height: h *
                      (1 -
                          .62 *
                              math.sin(math.pi * t) *
                              (.5 + .5 * math.sin(i * 1.5 - t * 15))),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(3),
                    color: const [
                      Color(0xff9064e7),
                      Color(0xffcf79cf),
                      Color(0xffff757e),
                      Color(0xffff904e),
                      Color(0xffffb035),
                    ][i],
                  ),
                ),
            ],
          ),
        ),
      );
}

class _ClassicInsights extends StatelessWidget {
  const _ClassicInsights({
    required this.summary,
    required this.reduceMotion,
    required this.replayRate,
    required this.replaySub,
    required this.topGenreLabel,
    required this.topGenreSub,
  });
  final ListeningStatsSummary summary;
  final bool reduceMotion;
  final String replayRate, replaySub, topGenreLabel, topGenreSub;
  @override
  Widget build(BuildContext context) {
    final tiles = [
      (
        StatsGlyph.peakWindow,
        'Peak time',
        summary.peakHourFormatted,
        '',
        const Color(0xffffd4ae),
        const Color(0xffa33909)
      ),
      (
        StatsGlyph.dayStreak,
        'Consistency',
        '${summary.currentStreakDays}d streak',
        'Best ${summary.longestStreakDays}d · ${summary.activeDays}d active',
        const Color(0xffffcbd7),
        const Color(0xffab204c)
      ),
      (
        StatsGlyph.totalPlays,
        'Replay rate',
        replayRate,
        replaySub,
        const Color(0xffdcd2ff),
        const Color(0xff5830b1)
      ),
      (
        StatsGlyph.activity,
        'Top sound',
        topGenreLabel,
        topGenreSub,
        const Color(0xffbcebdc),
        const Color(0xff006854)
      ),
    ];
    return LayoutBuilder(
      builder: (context, c) {
        final single =
            c.maxWidth < 290 || MediaQuery.textScalerOf(context).scale(14) > 18;
        final width = single ? c.maxWidth : (c.maxWidth - 10) / 2;
        return Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            for (final (i, (glyph, title, value, caption, fill, accent))
                in tiles.indexed)
              Container(
                width: width,
                padding:
                    const EdgeInsets.symmetric(horizontal: 15, vertical: 14),
                decoration: BoxDecoration(
                  color: fill,
                  borderRadius: BorderRadius.circular(24),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TweenAnimationBuilder<double>(
                      key: ValueKey((summary.range, i)),
                      tween: Tween(begin: reduceMotion ? 1 : 0, end: 1),
                      duration: Duration(milliseconds: 720 + i * 70),
                      builder: (context, t, child) {
                        final reveal = Curves.easeOutCubic.transform(t);
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Transform.rotate(
                                  angle:
                                      (i.isEven ? -1 : 1) * (1 - reveal) * 1.4,
                                  child: Transform.scale(
                                    scale: .55 +
                                        .45 * Curves.easeOutBack.transform(t),
                                    child: child,
                                  ),
                                ),
                                const SizedBox(width: 7),
                                Expanded(
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    alignment: Alignment.centerLeft,
                                    child: Text(
                                      title,
                                      style: context.text.labelLarge?.copyWith(
                                        color: accent,
                                        fontWeight: FontWeight.w800,
                                        fontSize: 14,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Transform.translate(
                              offset: Offset(0, 7 * (1 - reveal)),
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: Alignment.centerLeft,
                                child: Text(
                                  value,
                                  maxLines: 1,
                                  style: context.text.headlineSmall?.copyWith(
                                    fontSize: 26,
                                    height: 1.1,
                                    letterSpacing: -.9,
                                    fontWeight: FontWeight.w800,
                                    color: Color.lerp(
                                      accent,
                                      Colors.black,
                                      .55,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            if (glyph == StatsGlyph.peakWindow)
                              Center(
                                child: SizedBox(
                                  width: 76,
                                  height: 43,
                                  child: CustomPaint(
                                    painter: CircadianArcPainter(
                                      peakHour: summary.peakHour,
                                      revealProgress: reveal,
                                      accent: accent,
                                      trackColor: accent.withAlpha(44),
                                    ),
                                  ),
                                ),
                              )
                            else ...[
                              const SizedBox(height: 4),
                              Text(
                                caption,
                                maxLines: single ? 3 : 1,
                                overflow: TextOverflow.ellipsis,
                                style: context.text.bodySmall?.copyWith(
                                  color: Color.lerp(
                                    accent,
                                    Colors.black,
                                    .22,
                                  ),
                                  fontWeight: FontWeight.w600,
                                  fontSize: 11.5,
                                ),
                              ),
                              if (glyph == StatsGlyph.dayStreak) ...[
                                const SizedBox(height: 7),
                                Row(
                                  children: [
                                    for (final (j, day)
                                        in summary.last7Days.indexed)
                                      Expanded(
                                        child: Column(
                                          children: [
                                            Container(
                                              margin:
                                                  const EdgeInsets.symmetric(
                                                horizontal: 1.5,
                                              ),
                                              height: 6,
                                              decoration: BoxDecoration(
                                                color: day.activityScore > 0 &&
                                                        reveal * 7 > j
                                                    ? accent
                                                    : accent.withAlpha(35),
                                                borderRadius:
                                                    BorderRadius.circular(4),
                                              ),
                                            ),
                                            Text(
                                              day.weekdayShort[0],
                                              style: TextStyle(
                                                fontSize: 10,
                                                fontWeight: day.isToday
                                                    ? FontWeight.w900
                                                    : FontWeight.w600,
                                                color: accent,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                  ],
                                ),
                              ],
                            ],
                          ],
                        );
                      },
                      child: Container(
                        width: 32,
                        height: 32,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: accent,
                          borderRadius:
                              BorderRadius.circular(i.isEven ? 16 : 11),
                        ),
                        child: StatsSvgIcon(
                          glyph,
                          size: 21,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        );
      },
    );
  }
}
