import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/media_track.dart';
import '../taste/user_taste_profiler.dart';

/// SharedPreferences key storing persisted real listening statistics.
const String kListeningStatsStorageKey = 'skift_listening_stats_v1';

/// Legacy/taste history key used once to seed initial stats if no stats record
/// exists yet on the device.
const String _kLegacyListeningHistoryKey = 'skift_listening_history_v1';

/// Time window selector for [ListeningStatsSummary].
enum ListeningStatsRange {
  week7d,
  month30d,
  allTime;

  String get shortLabel {
    switch (this) {
      case ListeningStatsRange.week7d:
        return '7D';
      case ListeningStatsRange.month30d:
        return '30D';
      case ListeningStatsRange.allTime:
        return 'ALL';
    }
  }

  String get fullLabel {
    switch (this) {
      case ListeningStatsRange.week7d:
        return 'Last 7 days';
      case ListeningStatsRange.month30d:
        return 'Last 30 days';
      case ListeningStatsRange.allTime:
        return 'All time';
    }
  }
}

/// Formatting & calendar helpers for listening statistics.
class ListeningStatsFormatter {
  const ListeningStatsFormatter._();

  static const List<String> _weekdays = <String>[
    'Mon',
    'Tue',
    'Wed',
    'Thu',
    'Fri',
    'Sat',
    'Sun',
  ];

  static String dateKey(DateTime dt) {
    final y = dt.year.toString().padLeft(4, '0');
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  static DateTime? parseDateKey(String key) {
    final parts = key.split('-');
    if (parts.length != 3) return null;
    final y = int.tryParse(parts[0]);
    final m = int.tryParse(parts[1]);
    final d = int.tryParse(parts[2]);
    if (y == null || m == null || d == null) return null;
    return DateTime(y, m, d);
  }

  static String weekdayShort(DateTime dt) {
    return _weekdays[(dt.weekday - 1).clamp(0, 6)];
  }

  /// Human-friendly duration label: `0m`, `42s`, `18m`, `2h 15m`, `124h`.
  static String formatDuration(int totalSeconds) {
    final sec = totalSeconds < 0 ? 0 : totalSeconds;
    if (sec == 0) return '0m';
    if (sec < 60) return '${sec}s';
    final totalMin = sec ~/ 60;
    if (totalMin < 60) return '${totalMin}m';
    final hours = totalMin ~/ 60;
    final remMin = totalMin % 60;
    if (hours >= 100 || remMin == 0) return '${hours}h';
    return '${hours}h ${remMin}m';
  }

  /// Short uppercase label suitable for mono pills (`42M`, `3H 12M`, `0M`).
  static String formatMonoDuration(int totalSeconds) =>
      formatDuration(totalSeconds).toUpperCase();

  static String formatHour(int hour) {
    final h = hour.clamp(0, 23);
    if (h == 0) return '12 AM';
    if (h < 12) return '$h AM';
    if (h == 12) return '12 PM';
    return '${h - 12} PM';
  }

  static String windowNameForHour(int hour) {
    final h = hour.clamp(0, 23);
    if (h >= 5 && h < 12) return 'MORNING';
    if (h >= 12 && h < 17) return 'AFTERNOON';
    if (h >= 17 && h < 22) return 'EVENING';
    return 'LATE NIGHT';
  }

  static String providerDisplayName(TrackProvider provider) {
    switch (provider) {
      case TrackProvider.ytmusic:
        return 'YT Music';
      case TrackProvider.soundcloud:
        return 'SoundCloud';
      case TrackProvider.local:
        return 'Device Files';
      case TrackProvider.radio:
        return 'Live Radio';
      case TrackProvider.server:
        return 'Crate';
    }
  }
}

/// Single persisted listening session / play event.
class ListeningPlayEvent {
  const ListeningPlayEvent({
    required this.trackId,
    required this.title,
    required this.artist,
    required this.playedAtMs,
    required this.provider,
    this.listenedSec = 0,
    this.durationSec = 0,
    this.artworkUrl = '',
    this.localCoverPath = '',
    this.videoId,
    this.genre,
    this.isLive = false,
  });

  final String trackId;
  final String title;
  final String artist;
  final int playedAtMs;
  final TrackProvider provider;
  final int listenedSec;
  final int durationSec;
  final String artworkUrl;
  final String localCoverPath;
  final String? videoId;
  final String? genre;
  final bool isLive;

  ListeningPlayEvent copyWith({
    int? listenedSec,
    int? durationSec,
    String? artworkUrl,
    String? localCoverPath,
  }) {
    return ListeningPlayEvent(
      trackId: trackId,
      title: title,
      artist: artist,
      playedAtMs: playedAtMs,
      provider: provider,
      listenedSec: listenedSec ?? this.listenedSec,
      durationSec: durationSec ?? this.durationSec,
      artworkUrl: artworkUrl ?? this.artworkUrl,
      localCoverPath: localCoverPath ?? this.localCoverPath,
      videoId: videoId,
      genre: genre,
      isLive: isLive,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'trackId': trackId,
        'title': title,
        'artist': artist,
        'playedAtMs': playedAtMs,
        'provider': provider.name,
        'listenedSec': listenedSec,
        'durationSec': durationSec,
        'artworkUrl': artworkUrl,
        'localCoverPath': localCoverPath,
        if (videoId != null) 'videoId': videoId,
        if (genre != null) 'genre': genre,
        if (isLive) 'isLive': true,
      };

  factory ListeningPlayEvent.fromJson(Map<String, dynamic> json) {
    final provName = (json['provider'] ?? 'ytmusic').toString();
    final prov = TrackProvider.values.firstWhere(
      (p) => p.name == provName,
      orElse: () => TrackProvider.ytmusic,
    );
    return ListeningPlayEvent(
      trackId: (json['trackId'] ?? '').toString(),
      title: (json['title'] ?? '').toString(),
      artist: (json['artist'] ?? '').toString(),
      playedAtMs: _safeInt(json['playedAtMs']),
      provider: prov,
      listenedSec: math.max(0, _safeInt(json['listenedSec'])),
      durationSec: math.max(0, _safeInt(json['durationSec'])),
      artworkUrl: (json['artworkUrl'] ?? '').toString(),
      localCoverPath: (json['localCoverPath'] ?? '').toString(),
      videoId: json['videoId'] as String?,
      genre: json['genre'] as String?,
      isLive: json['isLive'] == true,
    );
  }
}

/// Aggregated statistics for one artist.
class ArtistListeningStat {
  const ArtistListeningStat({
    required this.name,
    required this.plays,
    required this.listenedSec,
    this.artworkUrl = '',
    this.localCoverPath = '',
    this.lastPlayedMs = 0,
  });

  final String name;
  final int plays;
  final int listenedSec;
  final String artworkUrl;
  final String localCoverPath;
  final int lastPlayedMs;

  ArtistListeningStat copyWith({
    String? name,
    int? plays,
    int? listenedSec,
    String? artworkUrl,
    String? localCoverPath,
    int? lastPlayedMs,
  }) {
    return ArtistListeningStat(
      name: name ?? this.name,
      plays: plays ?? this.plays,
      listenedSec: listenedSec ?? this.listenedSec,
      artworkUrl: artworkUrl ?? this.artworkUrl,
      localCoverPath: localCoverPath ?? this.localCoverPath,
      lastPlayedMs: lastPlayedMs ?? this.lastPlayedMs,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'name': name,
        'plays': plays,
        'listenedSec': listenedSec,
        'artworkUrl': artworkUrl,
        'localCoverPath': localCoverPath,
        'lastPlayedMs': lastPlayedMs,
      };

  factory ArtistListeningStat.fromJson(Map<String, dynamic> json) {
    return ArtistListeningStat(
      name: (json['name'] ?? '').toString(),
      plays: math.max(0, _safeInt(json['plays'])),
      listenedSec: math.max(0, _safeInt(json['listenedSec'])),
      artworkUrl: (json['artworkUrl'] ?? '').toString(),
      localCoverPath: (json['localCoverPath'] ?? '').toString(),
      lastPlayedMs: _safeInt(json['lastPlayedMs']),
    );
  }
}

/// Aggregated statistics for one track.
class TrackListeningStat {
  const TrackListeningStat({
    required this.trackId,
    required this.title,
    required this.artist,
    required this.provider,
    required this.plays,
    required this.listenedSec,
    this.durationSec = 0,
    this.artworkUrl = '',
    this.localCoverPath = '',
    this.videoId,
    this.lastPlayedMs = 0,
    this.isLive = false,
  });

  final String trackId;
  final String title;
  final String artist;
  final TrackProvider provider;
  final int plays;
  final int listenedSec;
  final int durationSec;
  final String artworkUrl;
  final String localCoverPath;
  final String? videoId;
  final int lastPlayedMs;
  final bool isLive;

  MediaTrack toMediaTrack() {
    return MediaTrack(
      id: trackId,
      title: title,
      artist: artist,
      provider: provider,
      videoId: videoId,
      artworkUrl: artworkUrl,
      localCoverPath: localCoverPath,
      durationSec: durationSec,
      isLive: isLive,
    );
  }

  TrackListeningStat copyWith({
    String? title,
    String? artist,
    int? plays,
    int? listenedSec,
    int? durationSec,
    String? artworkUrl,
    String? localCoverPath,
    int? lastPlayedMs,
  }) {
    return TrackListeningStat(
      trackId: trackId,
      title: title ?? this.title,
      artist: artist ?? this.artist,
      provider: provider,
      plays: plays ?? this.plays,
      listenedSec: listenedSec ?? this.listenedSec,
      durationSec: durationSec ?? this.durationSec,
      artworkUrl: artworkUrl ?? this.artworkUrl,
      localCoverPath: localCoverPath ?? this.localCoverPath,
      videoId: videoId,
      lastPlayedMs: lastPlayedMs ?? this.lastPlayedMs,
      isLive: isLive,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'trackId': trackId,
        'title': title,
        'artist': artist,
        'provider': provider.name,
        'plays': plays,
        'listenedSec': listenedSec,
        'durationSec': durationSec,
        'artworkUrl': artworkUrl,
        'localCoverPath': localCoverPath,
        if (videoId != null) 'videoId': videoId,
        'lastPlayedMs': lastPlayedMs,
        if (isLive) 'isLive': true,
      };

  factory TrackListeningStat.fromJson(Map<String, dynamic> json) {
    final provName = (json['provider'] ?? 'ytmusic').toString();
    final prov = TrackProvider.values.firstWhere(
      (p) => p.name == provName,
      orElse: () => TrackProvider.ytmusic,
    );
    return TrackListeningStat(
      trackId: (json['trackId'] ?? '').toString(),
      title: (json['title'] ?? '').toString(),
      artist: (json['artist'] ?? '').toString(),
      provider: prov,
      plays: math.max(0, _safeInt(json['plays'])),
      listenedSec: math.max(0, _safeInt(json['listenedSec'])),
      durationSec: math.max(0, _safeInt(json['durationSec'])),
      artworkUrl: (json['artworkUrl'] ?? '').toString(),
      localCoverPath: (json['localCoverPath'] ?? '').toString(),
      videoId: json['videoId'] as String?,
      lastPlayedMs: _safeInt(json['lastPlayedMs']),
      isLive: json['isLive'] == true,
    );
  }
}

/// Activity bucket for one calendar day in the 7-day listening rhythm chart.
class DailyListeningBucket {
  const DailyListeningBucket({
    required this.dateKey,
    required this.weekdayShort,
    required this.dayNumber,
    required this.listenedSec,
    required this.plays,
    required this.isToday,
  });

  final String dateKey;
  final String weekdayShort;
  final int dayNumber;
  final int listenedSec;
  final int plays;
  final bool isToday;

  /// Metric used for bar height: prefers real listened seconds, falls back to
  /// plays when legacy seeded entries had 0 duration.
  double get activityScore => listenedSec > 0 ? listenedSec.toDouble() : plays * 60.0;
}

class ProviderListeningStat {
  const ProviderListeningStat({
    required this.provider,
    required this.label,
    required this.plays,
    required this.listenedSec,
    required this.share,
  });

  final TrackProvider provider;
  final String label;
  final int plays;
  final int listenedSec;
  final double share;
}

class GenreListeningStat {
  const GenreListeningStat({
    required this.genre,
    required this.plays,
    required this.listenedSec,
    required this.share,
  });

  final String genre;
  final int plays;
  final int listenedSec;
  final double share;
}

/// Pure computed snapshot of real listening statistics for a selected range.
class ListeningStatsSummary {
  const ListeningStatsSummary({
    required this.range,
    required this.totalListenedSec,
    required this.totalPlays,
    required this.uniqueTracks,
    required this.uniqueArtists,
    required this.currentStreakDays,
    required this.longestStreakDays,
    required this.activeDays,
    required this.averageDailySec,
    required this.last7Days,
    required this.peakDay,
    required this.peakHour,
    required this.peakWindowLabel,
    required this.peakHourFormatted,
    required this.hourlyDistribution,
    required this.topArtists,
    required this.topTracks,
    required this.providerBreakdown,
    required this.genreBreakdown,
    required this.recentEvents,
  });

  final ListeningStatsRange range;
  final int totalListenedSec;
  final int totalPlays;
  final int uniqueTracks;
  final int uniqueArtists;
  final int currentStreakDays;
  final int longestStreakDays;
  final int activeDays;
  final int averageDailySec;
  final List<DailyListeningBucket> last7Days;
  final DailyListeningBucket? peakDay;
  final int? peakHour;
  final String peakWindowLabel;
  final String peakHourFormatted;
  final List<int> hourlyDistribution;
  final List<ArtistListeningStat> topArtists;
  final List<TrackListeningStat> topTracks;
  final List<ProviderListeningStat> providerBreakdown;
  final List<GenreListeningStat> genreBreakdown;
  final List<ListeningPlayEvent> recentEvents;

  bool get hasData => totalPlays > 0 || totalListenedSec > 0;

  ArtistListeningStat? get topArtist =>
      topArtists.isNotEmpty ? topArtists.first : null;

  ArtistListeningStat? get runnerUpArtist =>
      topArtists.length > 1 ? topArtists[1] : null;

  String? get topGenre =>
      genreBreakdown.isNotEmpty ? genreBreakdown.first.genre : null;
}

/// Persisted listening stats store backed by SharedPreferences.
class ListeningStatsState {
  const ListeningStatsState({
    this.events = const <ListeningPlayEvent>[],
    this.lifetimePlays = 0,
    this.lifetimeListenedSec = 0,
    this.dailyListenedSec = const <String, int>{},
    this.dailyPlays = const <String, int>{},
    this.hourlyPlays = const <int>[
      0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
      0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
    ],
    this.artistTotals = const <String, ArtistListeningStat>{},
    this.trackTotals = const <String, TrackListeningStat>{},
    this.providerListenedSec = const <String, int>{},
    this.providerPlays = const <String, int>{},
    this.genrePlays = const <String, int>{},
    this.genreListenedSec = const <String, int>{},
    this.hydrated = false,
  });

  final List<ListeningPlayEvent> events;
  final int lifetimePlays;
  final int lifetimeListenedSec;
  final Map<String, int> dailyListenedSec;
  final Map<String, int> dailyPlays;
  final List<int> hourlyPlays;
  final Map<String, ArtistListeningStat> artistTotals;
  final Map<String, TrackListeningStat> trackTotals;
  final Map<String, int> providerListenedSec;
  final Map<String, int> providerPlays;
  final Map<String, int> genrePlays;
  final Map<String, int> genreListenedSec;
  final bool hydrated;

  ListeningStatsState copyWith({
    List<ListeningPlayEvent>? events,
    int? lifetimePlays,
    int? lifetimeListenedSec,
    Map<String, int>? dailyListenedSec,
    Map<String, int>? dailyPlays,
    List<int>? hourlyPlays,
    Map<String, ArtistListeningStat>? artistTotals,
    Map<String, TrackListeningStat>? trackTotals,
    Map<String, int>? providerListenedSec,
    Map<String, int>? providerPlays,
    Map<String, int>? genrePlays,
    Map<String, int>? genreListenedSec,
    bool? hydrated,
  }) {
    return ListeningStatsState(
      events: events ?? this.events,
      lifetimePlays: lifetimePlays ?? this.lifetimePlays,
      lifetimeListenedSec: lifetimeListenedSec ?? this.lifetimeListenedSec,
      dailyListenedSec: dailyListenedSec ?? this.dailyListenedSec,
      dailyPlays: dailyPlays ?? this.dailyPlays,
      hourlyPlays: hourlyPlays ?? this.hourlyPlays,
      artistTotals: artistTotals ?? this.artistTotals,
      trackTotals: trackTotals ?? this.trackTotals,
      providerListenedSec: providerListenedSec ?? this.providerListenedSec,
      providerPlays: providerPlays ?? this.providerPlays,
      genrePlays: genrePlays ?? this.genrePlays,
      genreListenedSec: genreListenedSec ?? this.genreListenedSec,
      hydrated: hydrated ?? this.hydrated,
    );
  }

  // A playback update creates a new immutable state. Share the latest summary
  // across Settings and Stats while that state, range and local day match.
  static final _latest = Expando<({
    ListeningStatsRange range,
    DateTime day,
    ListeningStatsSummary summary,
  })>();

  ListeningStatsSummary currentSummary(ListeningStatsRange range) {
    final now = DateTime.now();
    final day = DateTime(now.year, now.month, now.day);
    final cached = _latest[this];
    if (cached != null && cached.day == day && cached.range == range) {
      return cached.summary;
    }
    final summary = summarize(range, now: now);
    _latest[this] = (range: range, day: day, summary: summary);
    return summary;
  }

  /// Pure computation of a [ListeningStatsSummary] for [range].
  ListeningStatsSummary summarize(
    ListeningStatsRange range, {
    DateTime? now,
  }) {
    final clock = now ?? DateTime.now();
    final today = DateTime(clock.year, clock.month, clock.day);

    // Always build the trailing 7 calendar days for the rhythm chart.
    final last7Days = List<DailyListeningBucket>.generate(7, (idx) {
      final day = today.subtract(Duration(days: 6 - idx));
      final key = ListeningStatsFormatter.dateKey(day);
      return DailyListeningBucket(
        dateKey: key,
        weekdayShort: ListeningStatsFormatter.weekdayShort(day),
        dayNumber: day.day,
        listenedSec: dailyListenedSec[key] ?? 0,
        plays: dailyPlays[key] ?? 0,
        isToday: idx == 6,
      );
    });

    DailyListeningBucket? peakDay;
    for (final bucket in last7Days) {
      if (bucket.activityScore <= 0) continue;
      if (peakDay == null || bucket.activityScore > peakDay.activityScore) {
        peakDay = bucket;
      }
    }

    final streaks = _computeStreaks(today);

    if (range == ListeningStatsRange.allTime) {
      return _summarizeAllTime(
        today: today,
        last7Days: last7Days,
        peakDay: peakDay,
        currentStreak: streaks.current,
        longestStreak: streaks.longest,
      );
    }

    final windowDays = range == ListeningStatsRange.week7d ? 7 : 30;
    final startDay = today.subtract(Duration(days: windowDays - 1));
    final cutoffMs = startDay.millisecondsSinceEpoch;

    final filteredEvents = events
        .where((e) => e.playedAtMs >= cutoffMs && !isRadioEvent(e))
        .toList(growable: false);

    // Sum daily buckets over the selected window for exact listening time/plays.
    var windowSec = 0;
    var windowPlays = 0;
    var activeDays = 0;
    for (var i = 0; i < windowDays; i++) {
      final day = today.subtract(Duration(days: i));
      final key = ListeningStatsFormatter.dateKey(day);
      final sec = dailyListenedSec[key] ?? 0;
      final plays = dailyPlays[key] ?? 0;
      windowSec += sec;
      windowPlays += plays;
      if (sec > 0 || plays > 0) activeDays++;
    }

    // Aggregate artists, tracks, providers, genres, and hours from events in window.
    final artistMap = <String, ArtistListeningStat>{};
    final trackMap = <String, TrackListeningStat>{};
    final provSec = <TrackProvider, int>{};
    final provPlays = <TrackProvider, int>{};
    final genreSec = <String, int>{};
    final genrePlaysMap = <String, int>{};
    final hourly = List<int>.filled(24, 0);

    var eventSumSec = 0;
    for (final e in filteredEvents) {
      eventSumSec += e.listenedSec;
      final dt = DateTime.fromMillisecondsSinceEpoch(e.playedAtMs);
      hourly[dt.hour.clamp(0, 23)]++;

      final artists = UserTasteProfiler.extractArtists(e.artist);
      final artistList = artists.isNotEmpty
          ? artists
          : (e.artist.trim().isNotEmpty ? <String>[e.artist.trim()] : const <String>[]);
      for (final rawName in artistList) {
        final key = rawName.toLowerCase();
        final prev = artistMap[key];
        artistMap[key] = ArtistListeningStat(
          name: prev?.name ?? rawName,
          plays: (prev?.plays ?? 0) + 1,
          listenedSec: (prev?.listenedSec ?? 0) + e.listenedSec,
          artworkUrl: prev?.artworkUrl.isNotEmpty == true
              ? prev!.artworkUrl
              : e.artworkUrl,
          localCoverPath: prev?.localCoverPath.isNotEmpty == true
              ? prev!.localCoverPath
              : e.localCoverPath,
          lastPlayedMs: math.max(prev?.lastPlayedMs ?? 0, e.playedAtMs),
        );
      }

      if (e.trackId.isNotEmpty) {
        final prev = trackMap[e.trackId];
        trackMap[e.trackId] = TrackListeningStat(
          trackId: e.trackId,
          title: prev?.title.isNotEmpty == true ? prev!.title : e.title,
          artist: prev?.artist.isNotEmpty == true ? prev!.artist : e.artist,
          provider: e.provider,
          plays: (prev?.plays ?? 0) + 1,
          listenedSec: (prev?.listenedSec ?? 0) + e.listenedSec,
          durationSec: math.max(prev?.durationSec ?? 0, e.durationSec),
          artworkUrl: prev?.artworkUrl.isNotEmpty == true
              ? prev!.artworkUrl
              : e.artworkUrl,
          localCoverPath: prev?.localCoverPath.isNotEmpty == true
              ? prev!.localCoverPath
              : e.localCoverPath,
          videoId: prev?.videoId ?? e.videoId,
          lastPlayedMs: math.max(prev?.lastPlayedMs ?? 0, e.playedAtMs),
          isLive: e.isLive,
        );
      }

      provSec[e.provider] = (provSec[e.provider] ?? 0) + e.listenedSec;
      provPlays[e.provider] = (provPlays[e.provider] ?? 0) + 1;

      final g = e.genre ?? UserTasteProfiler.inferPrimaryGenre(e.artist, e.title);
      if (g != null && g.isNotEmpty) {
        genrePlaysMap[g] = (genrePlaysMap[g] ?? 0) + 1;
        genreSec[g] = (genreSec[g] ?? 0) + e.listenedSec;
      }
    }

    final totalSec = math.max(windowSec, eventSumSec);
    final totalPlays = math.max(windowPlays, filteredEvents.length);

    final sortedArtists = artistMap.values.toList()..sort(_compareArtistStat);
    final sortedTracks = trackMap.values.toList()..sort(_compareTrackStat);

    final peakHour = _findPeakHour(hourly);

    return ListeningStatsSummary(
      range: range,
      totalListenedSec: totalSec,
      totalPlays: totalPlays,
      uniqueTracks: trackMap.length,
      uniqueArtists: artistMap.length,
      currentStreakDays: streaks.current,
      longestStreakDays: streaks.longest,
      activeDays: activeDays,
      averageDailySec: activeDays > 0 ? (totalSec / activeDays).round() : 0,
      last7Days: last7Days,
      peakDay: peakDay,
      peakHour: peakHour,
      peakWindowLabel: peakHour != null
          ? ListeningStatsFormatter.windowNameForHour(peakHour)
          : 'READY',
      peakHourFormatted: peakHour != null
          ? ListeningStatsFormatter.formatHour(peakHour)
          : '--',
      hourlyDistribution: hourly,
      topArtists: sortedArtists.take(10).toList(growable: false),
      topTracks: sortedTracks.take(10).toList(growable: false),
      providerBreakdown: _buildProviderBreakdown(provPlays, provSec),
      genreBreakdown: _buildGenreBreakdown(genrePlaysMap, genreSec),
      recentEvents: filteredEvents.take(20).toList(growable: false),
    );
  }

  ListeningStatsSummary _summarizeAllTime({
    required DateTime today,
    required List<DailyListeningBucket> last7Days,
    required DailyListeningBucket? peakDay,
    required int currentStreak,
    required int longestStreak,
  }) {
    final sortedArtists = artistTotals.values.toList()..sort(_compareArtistStat);
    final sortedTracks = trackTotals.values
        .where((t) => !isRadioTrackStat(t))
        .toList()
      ..sort(_compareTrackStat);

    final provSec = <TrackProvider, int>{};
    final provPlays = <TrackProvider, int>{};
    for (final p in TrackProvider.values) {
      if (p == TrackProvider.radio) continue;
      final sec = providerListenedSec[p.name] ?? 0;
      final plays = providerPlays[p.name] ?? 0;
      if (sec > 0 || plays > 0) {
        provSec[p] = sec;
        provPlays[p] = plays;
      }
    }

    final activeDays = _activeDayKeys().length;
    final safeHourly = hourlyPlays.length == 24
        ? hourlyPlays
        : List<int>.filled(24, 0);
    final peakHour = _findPeakHour(safeHourly);

    return ListeningStatsSummary(
      range: ListeningStatsRange.allTime,
      totalListenedSec: lifetimeListenedSec,
      totalPlays: lifetimePlays,
      uniqueTracks: trackTotals.length,
      uniqueArtists: artistTotals.length,
      currentStreakDays: currentStreak,
      longestStreakDays: longestStreak,
      activeDays: activeDays,
      averageDailySec:
          activeDays > 0 ? (lifetimeListenedSec / activeDays).round() : 0,
      last7Days: last7Days,
      peakDay: peakDay,
      peakHour: peakHour,
      peakWindowLabel: peakHour != null
          ? ListeningStatsFormatter.windowNameForHour(peakHour)
          : 'READY',
      peakHourFormatted: peakHour != null
          ? ListeningStatsFormatter.formatHour(peakHour)
          : '--',
      hourlyDistribution: safeHourly,
      topArtists: sortedArtists.take(10).toList(growable: false),
      topTracks: sortedTracks.take(10).toList(growable: false),
      providerBreakdown: _buildProviderBreakdown(provPlays, provSec),
      genreBreakdown: _buildGenreBreakdown(genrePlays, genreListenedSec),
      recentEvents: events
          .where((e) => !isRadioEvent(e))
          .take(20)
          .toList(growable: false),
    );
  }

  Set<String> _activeDayKeys() {
    final keys = <String>{};
    for (final e in dailyPlays.entries) {
      if (e.value > 0) keys.add(e.key);
    }
    for (final e in dailyListenedSec.entries) {
      if (e.value > 0) keys.add(e.key);
    }
    return keys;
  }

  ({int current, int longest}) _computeStreaks(DateTime today) {
    final activeKeys = _activeDayKeys();
    if (activeKeys.isEmpty) return (current: 0, longest: 0);

    // Current streak: consecutive days ending today (or yesterday if not played yet today).
    var current = 0;
    var cursor = today;
    if (!activeKeys.contains(ListeningStatsFormatter.dateKey(cursor))) {
      cursor = today.subtract(const Duration(days: 1));
    }
    while (activeKeys.contains(ListeningStatsFormatter.dateKey(cursor))) {
      current++;
      cursor = cursor.subtract(const Duration(days: 1));
    }

    // Longest streak across tracked dates.
    final parsed = activeKeys
        .map(ListeningStatsFormatter.parseDateKey)
        .whereType<DateTime>()
        .toList()
      ..sort();

    var longest = 0;
    var run = 0;
    DateTime? prev;
    for (final dt in parsed) {
      if (prev != null && dt.difference(prev).inDays == 1) {
        run++;
      } else {
        run = 1;
      }
      if (run > longest) longest = run;
      prev = dt;
    }

    return (current: current, longest: math.max(longest, current));
  }

  static int? _findPeakHour(List<int> hourly) {
    var bestHour = -1;
    var bestVal = 0;
    for (var i = 0; i < hourly.length; i++) {
      if (hourly[i] > bestVal) {
        bestVal = hourly[i];
        bestHour = i;
      }
    }
    return bestVal > 0 ? bestHour : null;
  }

  static int _compareArtistStat(ArtistListeningStat a, ArtistListeningStat b) {
    final bySec = b.listenedSec.compareTo(a.listenedSec);
    if (bySec != 0 && (a.listenedSec > 0 || b.listenedSec > 0)) {
      // Blend duration and plays: if plays differ hugely when duration is tiny,
      // prefer higher plays; otherwise prefer real time listened.
      if (a.listenedSec >= 30 || b.listenedSec >= 30) return bySec;
    }
    final byPlays = b.plays.compareTo(a.plays);
    if (byPlays != 0) return byPlays;
    return b.lastPlayedMs.compareTo(a.lastPlayedMs);
  }

  static int _compareTrackStat(TrackListeningStat a, TrackListeningStat b) {
    final byPlays = b.plays.compareTo(a.plays);
    if (byPlays != 0) return byPlays;
    final bySec = b.listenedSec.compareTo(a.listenedSec);
    if (bySec != 0) return bySec;
    return b.lastPlayedMs.compareTo(a.lastPlayedMs);
  }

  static List<ProviderListeningStat> _buildProviderBreakdown(
    Map<TrackProvider, int> plays,
    Map<TrackProvider, int> seconds,
  ) {
    final providers = <TrackProvider>{...plays.keys, ...seconds.keys};
    if (providers.isEmpty) return const [];

    final totalSec = seconds.values.fold<int>(0, (a, b) => a + b);
    final totalPlays = plays.values.fold<int>(0, (a, b) => a + b);
    final useSec = totalSec > 0;
    final denom = useSec ? totalSec : math.max(1, totalPlays);

    final list = providers.map((p) {
      final pSec = seconds[p] ?? 0;
      final pPlays = plays[p] ?? 0;
      final weight = useSec ? pSec : pPlays;
      return ProviderListeningStat(
        provider: p,
        label: ListeningStatsFormatter.providerDisplayName(p),
        plays: pPlays,
        listenedSec: pSec,
        share: (weight / denom).clamp(0.0, 1.0),
      );
    }).toList()
      ..sort((a, b) => b.share.compareTo(a.share));

    return list;
  }

  static List<GenreListeningStat> _buildGenreBreakdown(
    Map<String, int> plays,
    Map<String, int> seconds,
  ) {
    final genres = <String>{...plays.keys, ...seconds.keys};
    if (genres.isEmpty) return const [];

    final totalPlays = plays.values.fold<int>(0, (a, b) => a + b);
    final totalSec = seconds.values.fold<int>(0, (a, b) => a + b);
    final usePlays = totalPlays > 0;
    final denom = usePlays ? totalPlays : math.max(1, totalSec);

    final list = genres.map((g) {
      final gPlays = plays[g] ?? 0;
      final gSec = seconds[g] ?? 0;
      final weight = usePlays ? gPlays : gSec;
      return GenreListeningStat(
        genre: g,
        plays: gPlays,
        listenedSec: gSec,
        share: (weight / denom).clamp(0.0, 1.0),
      );
    }).toList()
      ..sort((a, b) => b.share.compareTo(a.share));

    return list.take(6).toList(growable: false);
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'v': 1,
        'lifetimePlays': lifetimePlays,
        'lifetimeListenedSec': lifetimeListenedSec,
        'dailyListenedSec': dailyListenedSec,
        'dailyPlays': dailyPlays,
        'hourlyPlays': hourlyPlays,
        'artistTotals': artistTotals.map((k, v) => MapEntry(k, v.toJson())),
        'trackTotals': trackTotals.map((k, v) => MapEntry(k, v.toJson())),
        'providerListenedSec': providerListenedSec,
        'providerPlays': providerPlays,
        'genrePlays': genrePlays,
        'genreListenedSec': genreListenedSec,
        'events': events.map((e) => e.toJson()).toList(growable: false),
      };

  static bool isExcludedTrack(MediaTrack track) =>
      track.provider == TrackProvider.radio ||
      track.isLive ||
      track.id.startsWith('radio_');

  static bool isRadioEvent(ListeningPlayEvent e) =>
      e.provider == TrackProvider.radio ||
      e.isLive ||
      e.trackId.startsWith('radio_');

  static bool isRadioTrackStat(TrackListeningStat t) =>
      t.provider == TrackProvider.radio ||
      t.isLive ||
      t.trackId.startsWith('radio_');

  static bool containsRadioData(Map<String, dynamic> json) {
    final provPlays = _decodeIntMap(json['providerPlays']);
    final provSec = _decodeIntMap(json['providerListenedSec']);
    if ((provPlays[TrackProvider.radio.name] ?? 0) > 0 ||
        (provSec[TrackProvider.radio.name] ?? 0) > 0) {
      return true;
    }
    final rawEvents = json['events'];
    if (rawEvents is List) {
      for (final item in rawEvents) {
        if (item is Map<String, dynamic> &&
            isRadioEvent(ListeningPlayEvent.fromJson(item))) {
          return true;
        }
      }
    }
    final rawTracks = json['trackTotals'];
    if (rawTracks is Map) {
      for (final v in rawTracks.values) {
        if (v is Map<String, dynamic> &&
            isRadioTrackStat(TrackListeningStat.fromJson(v))) {
          return true;
        }
      }
    }
    return false;
  }

  factory ListeningStatsState.fromJson(Map<String, dynamic> json) {
    final rawEvents = json['events'];
    final allEvents = rawEvents is List
        ? rawEvents
            .whereType<Map<String, dynamic>>()
            .map(ListeningPlayEvent.fromJson)
            .where((e) => e.trackId.isNotEmpty && e.title.isNotEmpty)
            .toList(growable: false)
        : const <ListeningPlayEvent>[];

    final rawHourly = json['hourlyPlays'];
    final hourly = List<int>.filled(24, 0);
    if (rawHourly is List) {
      for (var i = 0; i < math.min(24, rawHourly.length); i++) {
        hourly[i] = math.max(0, _safeInt(rawHourly[i]));
      }
    }

    final artistMap = <String, ArtistListeningStat>{};
    final rawArtists = json['artistTotals'];
    if (rawArtists is Map) {
      rawArtists.forEach((k, v) {
        if (v is Map<String, dynamic>) {
          final parsed = ArtistListeningStat.fromJson(v);
          if (parsed.name.isNotEmpty) {
            artistMap[k.toString()] = parsed;
          }
        }
      });
    }

    final trackMap = <String, TrackListeningStat>{};
    final rawTracks = json['trackTotals'];
    if (rawTracks is Map) {
      rawTracks.forEach((k, v) {
        if (v is Map<String, dynamic>) {
          final parsed = TrackListeningStat.fromJson(v);
          if (parsed.trackId.isNotEmpty) {
            trackMap[k.toString()] = parsed;
          }
        }
      });
    }

    var lifetimePlays = math.max(0, _safeInt(json['lifetimePlays']));
    var lifetimeListenedSec =
        math.max(0, _safeInt(json['lifetimeListenedSec']));
    final dailyListenedSec = _decodeIntMap(json['dailyListenedSec']);
    final dailyPlays = _decodeIntMap(json['dailyPlays']);
    final providerListenedSec = _decodeIntMap(json['providerListenedSec']);
    final providerPlays = _decodeIntMap(json['providerPlays']);
    final genrePlays = _decodeIntMap(json['genrePlays']);
    final genreListenedSec = _decodeIntMap(json['genreListenedSec']);

    // Strip any previously persisted radio data so Live Radio never appears in
    // listening totals, streaks, charts, or source breakdown.
    final radioEvents = allEvents.where(isRadioEvent).toList(growable: false);
    final events =
        allEvents.where((e) => !isRadioEvent(e)).toList(growable: false);
    final radioTrackKeys = <String>[];
    final radioTracks = <TrackListeningStat>[];
    trackMap.forEach((k, v) {
      if (isRadioTrackStat(v)) {
        radioTrackKeys.add(k);
        radioTracks.add(v);
      }
    });
    final hadRadioProvider =
        providerPlays.containsKey(TrackProvider.radio.name) ||
            providerListenedSec.containsKey(TrackProvider.radio.name);

    if (radioEvents.isNotEmpty || radioTracks.isNotEmpty || hadRadioProvider) {
      void decrementMap(Map<String, int> map, String key, int delta) {
        if (delta <= 0) return;
        final cur = map[key];
        if (cur == null) return;
        final next = cur - delta;
        if (next <= 0) {
          map.remove(key);
        } else {
          map[key] = next;
        }
      }

      void subtractRadioArtist(String rawArtist, int plays, int sec) {
        final keys = <String>{
          for (final name in ListeningStatsNotifier._resolveArtistNames(rawArtist))
            name.toLowerCase(),
          if (rawArtist.trim().isNotEmpty) rawArtist.trim().toLowerCase(),
        };
        for (final key in keys) {
          final prev = artistMap[key];
          if (prev == null) continue;
          final nextPlays = math.max(0, prev.plays - plays);
          final nextSec = math.max(0, prev.listenedSec - sec);
          if (nextPlays == 0 && nextSec == 0) {
            artistMap.remove(key);
          } else {
            artistMap[key] = prev.copyWith(
              plays: nextPlays,
              listenedSec: nextSec,
            );
          }
        }
      }

      var radioEventSec = 0;
      final radioTrackIdsInTotals = <String>{
        for (final t in radioTracks) t.trackId,
      };
      for (final e in radioEvents) {
        radioEventSec += e.listenedSec;
        final dt = DateTime.fromMillisecondsSinceEpoch(e.playedAtMs);
        final dayKey = ListeningStatsFormatter.dateKey(dt);
        decrementMap(dailyPlays, dayKey, 1);
        decrementMap(dailyListenedSec, dayKey, e.listenedSec);
        final h = dt.hour.clamp(0, 23);
        hourly[h] = math.max(0, hourly[h] - 1);
        final g = e.genre ?? UserTasteProfiler.inferPrimaryGenre(e.artist, e.title);
        if (g != null && g.isNotEmpty) {
          decrementMap(genrePlays, g, 1);
          decrementMap(genreListenedSec, g, e.listenedSec);
        }
        if (!radioTrackIdsInTotals.contains(e.trackId)) {
          subtractRadioArtist(e.artist, 1, e.listenedSec);
        }
      }

      for (final t in radioTracks) {
        subtractRadioArtist(t.artist, t.plays, t.listenedSec);
      }
      for (final k in radioTrackKeys) {
        trackMap.remove(k);
      }

      final removedProvPlays =
          providerPlays.remove(TrackProvider.radio.name) ?? 0;
      final removedProvSec =
          providerListenedSec.remove(TrackProvider.radio.name) ?? 0;
      final totalRadioPlays = math.max(removedProvPlays, radioEvents.length);
      final totalRadioSec = math.max(removedProvSec, radioEventSec);
      lifetimePlays = math.max(0, lifetimePlays - totalRadioPlays);
      lifetimeListenedSec = math.max(0, lifetimeListenedSec - totalRadioSec);
    }

    return ListeningStatsState(
      events: events,
      lifetimePlays: lifetimePlays,
      lifetimeListenedSec: lifetimeListenedSec,
      dailyListenedSec: dailyListenedSec,
      dailyPlays: dailyPlays,
      hourlyPlays: hourly,
      artistTotals: artistMap,
      trackTotals: trackMap,
      providerListenedSec: providerListenedSec,
      providerPlays: providerPlays,
      genrePlays: genrePlays,
      genreListenedSec: genreListenedSec,
      hydrated: true,
    );
  }
}

/// Manages real persisted listening statistics across playback sessions.
class ListeningStatsNotifier extends StateNotifier<ListeningStatsState> {
  ListeningStatsNotifier({
    bool autoHydrate = true,
    void Function()? onPersisted,
  })  : _onPersisted = onPersisted,
        super(const ListeningStatsState()) {
    if (autoHydrate) {
      unawaited(hydrate());
    }
  }

  final void Function()? _onPersisted;

  static const int _maxStoredEvents = 600;
  static const int _maxDailyDays = 90;
  static const int _maxArtists = 150;
  static const int _maxTracks = 200;
  static const int _persistThrottleSec = 15;

  int _pendingUnpersistedSec = 0;

  Future<void> hydrate() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(kListeningStatsStorageKey);
      if (raw != null && raw.trim().isNotEmpty) {
        final decoded = jsonDecode(raw);
        if (decoded is Map<String, dynamic>) {
          final hadRadio = ListeningStatsState.containsRadioData(decoded);
          final parsed = ListeningStatsState.fromJson(decoded);
          state = parsed;
          if (hadRadio) {
            await _persistState(parsed, notifySync: false);
          }
          return;
        }
      }

      // First-time migration: seed from real persisted listening history if present.
      final legacyRaw = prefs.getString(_kLegacyListeningHistoryKey);
      final legacyEntries = UserTasteProfiler.decodeEntries(legacyRaw);
      if (legacyEntries.isNotEmpty) {
        final seeded = _seedFromLegacyHistory(legacyEntries);
        state = seeded;
        await _persistState(seeded, notifySync: false);
        return;
      }

      state = state.copyWith(hydrated: true);
    } catch (_) {
      state = state.copyWith(hydrated: true);
    }
  }

  /// Re-reads persisted listening stats from `SharedPreferences` (e.g. after
  /// pulling or restoring a cloud snapshot).
  Future<void> reloadFromStorage() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!mounted) return;
      final raw = prefs.getString(kListeningStatsStorageKey);
      if (raw != null && raw.trim().isNotEmpty) {
        final decoded = jsonDecode(raw);
        if (decoded is Map<String, dynamic>) {
          final hadRadio = ListeningStatsState.containsRadioData(decoded);
          final parsed = ListeningStatsState.fromJson(decoded);
          state = parsed;
          if (hadRadio) {
            await _persistState(parsed, notifySync: false);
          }
          return;
        }
      }
      state = const ListeningStatsState(hydrated: true);
    } catch (_) {}
  }

  /// Records a new track play start (Live Radio streams are excluded).
  Future<void> recordPlayStart(MediaTrack track, {DateTime? now}) async {
    if (track.title.trim().isEmpty ||
        track.id.trim().isEmpty ||
        ListeningStatsState.isExcludedTrack(track)) {
      return;
    }

    final clock = now ?? DateTime.now();
    final playedAtMs = clock.millisecondsSinceEpoch;
    final dayKey = ListeningStatsFormatter.dateKey(clock);
    final hour = clock.hour.clamp(0, 23);
    final genre = UserTasteProfiler.inferPrimaryGenre(track.artist, track.title);

    final event = ListeningPlayEvent(
      trackId: track.id,
      title: track.title,
      artist: track.artist,
      playedAtMs: playedAtMs,
      provider: track.provider,
      listenedSec: 0,
      durationSec: track.durationSec,
      artworkUrl: track.artworkUrl,
      localCoverPath: track.localCoverPath,
      videoId: track.videoId,
      genre: genre,
      isLive: track.isLive,
    );

    final nextEvents = <ListeningPlayEvent>[
      event,
      ...state.events,
    ].take(_maxStoredEvents).toList(growable: false);

    final nextDailyPlays = Map<String, int>.from(state.dailyPlays);
    nextDailyPlays[dayKey] = (nextDailyPlays[dayKey] ?? 0) + 1;
    _pruneDailyMap(nextDailyPlays, clock);

    final nextHourly = List<int>.from(
      state.hourlyPlays.length == 24 ? state.hourlyPlays : List<int>.filled(24, 0),
    );
    nextHourly[hour] = nextHourly[hour] + 1;

    final nextArtists = Map<String, ArtistListeningStat>.from(state.artistTotals);
    final artists = _resolveArtistNames(track.artist);
    for (final name in artists) {
      final key = name.toLowerCase();
      final prev = nextArtists[key];
      nextArtists[key] = ArtistListeningStat(
        name: prev?.name ?? name,
        plays: (prev?.plays ?? 0) + 1,
        listenedSec: prev?.listenedSec ?? 0,
        artworkUrl: track.artworkUrl.isNotEmpty
            ? track.artworkUrl
            : (prev?.artworkUrl ?? ''),
        localCoverPath: track.localCoverPath.isNotEmpty
            ? track.localCoverPath
            : (prev?.localCoverPath ?? ''),
        lastPlayedMs: playedAtMs,
      );
    }
    _pruneArtists(nextArtists);

    final nextTracks = Map<String, TrackListeningStat>.from(state.trackTotals);
    final prevTrack = nextTracks[track.id];
    nextTracks[track.id] = TrackListeningStat(
      trackId: track.id,
      title: track.title,
      artist: track.artist,
      provider: track.provider,
      plays: (prevTrack?.plays ?? 0) + 1,
      listenedSec: prevTrack?.listenedSec ?? 0,
      durationSec: math.max(prevTrack?.durationSec ?? 0, track.durationSec),
      artworkUrl: track.artworkUrl.isNotEmpty
          ? track.artworkUrl
          : (prevTrack?.artworkUrl ?? ''),
      localCoverPath: track.localCoverPath.isNotEmpty
          ? track.localCoverPath
          : (prevTrack?.localCoverPath ?? ''),
      videoId: track.videoId ?? prevTrack?.videoId,
      lastPlayedMs: playedAtMs,
      isLive: track.isLive,
    );
    _pruneTracks(nextTracks);

    final nextProvPlays = Map<String, int>.from(state.providerPlays);
    nextProvPlays[track.provider.name] =
        (nextProvPlays[track.provider.name] ?? 0) + 1;

    final nextGenrePlays = Map<String, int>.from(state.genrePlays);
    if (genre != null) {
      nextGenrePlays[genre] = (nextGenrePlays[genre] ?? 0) + 1;
    }

    final nextState = state.copyWith(
      events: nextEvents,
      lifetimePlays: state.lifetimePlays + 1,
      dailyPlays: nextDailyPlays,
      hourlyPlays: nextHourly,
      artistTotals: nextArtists,
      trackTotals: nextTracks,
      providerPlays: nextProvPlays,
      genrePlays: nextGenrePlays,
      hydrated: true,
    );

    state = nextState;
    _pendingUnpersistedSec = 0;
    await _persistState(nextState);
  }

  /// Accumulates verified active playback seconds for [track].
  Future<void> recordListeningSeconds(
    MediaTrack track,
    int deltaSec, {
    DateTime? now,
    bool forcePersist = false,
  }) async {
    if (track.id.trim().isEmpty ||
        deltaSec <= 0 ||
        ListeningStatsState.isExcludedTrack(track)) {
      return;
    }
    final clampedDelta = deltaSec.clamp(1, 60);
    final clock = now ?? DateTime.now();
    final dayKey = ListeningStatsFormatter.dateKey(clock);
    final genre = UserTasteProfiler.inferPrimaryGenre(track.artist, track.title);

    final nextEvents = List<ListeningPlayEvent>.from(state.events);
    final idx = nextEvents.indexWhere((e) => e.trackId == track.id);
    if (idx != -1 && idx < 4) {
      final existing = nextEvents[idx];
      nextEvents[idx] = existing.copyWith(
        listenedSec: existing.listenedSec + clampedDelta,
        durationSec: math.max(existing.durationSec, track.durationSec),
      );
    }

    final nextDailySec = Map<String, int>.from(state.dailyListenedSec);
    nextDailySec[dayKey] = (nextDailySec[dayKey] ?? 0) + clampedDelta;
    _pruneDailyMap(nextDailySec, clock);

    final nextArtists = Map<String, ArtistListeningStat>.from(state.artistTotals);
    final artists = _resolveArtistNames(track.artist);
    for (final name in artists) {
      final key = name.toLowerCase();
      final prev = nextArtists[key];
      if (prev != null) {
        nextArtists[key] = prev.copyWith(
          listenedSec: prev.listenedSec + clampedDelta,
        );
      } else {
        nextArtists[key] = ArtistListeningStat(
          name: name,
          plays: 1,
          listenedSec: clampedDelta,
          artworkUrl: track.artworkUrl,
          localCoverPath: track.localCoverPath,
          lastPlayedMs: clock.millisecondsSinceEpoch,
        );
      }
    }

    final nextTracks = Map<String, TrackListeningStat>.from(state.trackTotals);
    final prevTrack = nextTracks[track.id];
    if (prevTrack != null) {
      nextTracks[track.id] = prevTrack.copyWith(
        listenedSec: prevTrack.listenedSec + clampedDelta,
        durationSec: math.max(prevTrack.durationSec, track.durationSec),
      );
    }

    final nextProvSec = Map<String, int>.from(state.providerListenedSec);
    nextProvSec[track.provider.name] =
        (nextProvSec[track.provider.name] ?? 0) + clampedDelta;

    final nextGenreSec = Map<String, int>.from(state.genreListenedSec);
    if (genre != null) {
      nextGenreSec[genre] = (nextGenreSec[genre] ?? 0) + clampedDelta;
    }

    final nextState = state.copyWith(
      events: nextEvents,
      lifetimeListenedSec: state.lifetimeListenedSec + clampedDelta,
      dailyListenedSec: nextDailySec,
      artistTotals: nextArtists,
      trackTotals: nextTracks,
      providerListenedSec: nextProvSec,
      genreListenedSec: nextGenreSec,
      hydrated: true,
    );

    state = nextState;
    _pendingUnpersistedSec += clampedDelta;
    if (forcePersist || _pendingUnpersistedSec >= _persistThrottleSec) {
      _pendingUnpersistedSec = 0;
      await _persistState(nextState);
    }
  }

  /// Resets all stored listening statistics cleanly.
  Future<void> clearAllStats() async {
    const empty = ListeningStatsState(hydrated: true);
    state = empty;
    _pendingUnpersistedSec = 0;
    await _persistState(empty);
  }

  static ListeningStatsState _seedFromLegacyHistory(
    List<ListeningHistoryEntry> entries,
  ) {
    final events = <ListeningPlayEvent>[];
    final dailySec = <String, int>{};
    final dailyPlays = <String, int>{};
    final hourly = List<int>.filled(24, 0);
    final artists = <String, ArtistListeningStat>{};
    final tracks = <String, TrackListeningStat>{};
    final provSec = <String, int>{};
    final provPlays = <String, int>{};
    final genrePlays = <String, int>{};
    final genreSec = <String, int>{};

    var totalSec = 0;
    var totalPlays = 0;

    for (final h in entries) {
      if (h.trackId.isEmpty ||
          h.title.isEmpty ||
          h.provider == TrackProvider.radio ||
          h.trackId.startsWith('radio_')) {
        continue;
      }
      final ts = h.playedAtMs > 0
          ? h.playedAtMs
          : DateTime.now().millisecondsSinceEpoch;
      final dt = DateTime.fromMillisecondsSinceEpoch(ts);
      final dayKey = ListeningStatsFormatter.dateKey(dt);
      final estSec = h.durationSec > 0 ? h.durationSec.clamp(0, 420) : 0;
      final genre = UserTasteProfiler.inferPrimaryGenre(h.artist, h.title);

      events.add(
        ListeningPlayEvent(
          trackId: h.trackId,
          title: h.title,
          artist: h.artist,
          playedAtMs: ts,
          provider: h.provider,
          listenedSec: estSec,
          durationSec: h.durationSec,
          artworkUrl: h.artworkUrl,
          videoId: h.videoId,
          genre: genre,
        ),
      );

      totalPlays++;
      totalSec += estSec;
      dailyPlays[dayKey] = (dailyPlays[dayKey] ?? 0) + 1;
      if (estSec > 0) {
        dailySec[dayKey] = (dailySec[dayKey] ?? 0) + estSec;
      }
      hourly[dt.hour.clamp(0, 23)]++;

      for (final name in _resolveArtistNames(h.artist)) {
        final key = name.toLowerCase();
        final prev = artists[key];
        artists[key] = ArtistListeningStat(
          name: prev?.name ?? name,
          plays: (prev?.plays ?? 0) + 1,
          listenedSec: (prev?.listenedSec ?? 0) + estSec,
          artworkUrl: prev?.artworkUrl.isNotEmpty == true
              ? prev!.artworkUrl
              : h.artworkUrl,
          lastPlayedMs: math.max(prev?.lastPlayedMs ?? 0, ts),
        );
      }

      final prevTrack = tracks[h.trackId];
      tracks[h.trackId] = TrackListeningStat(
        trackId: h.trackId,
        title: h.title,
        artist: h.artist,
        provider: h.provider,
        plays: (prevTrack?.plays ?? 0) + 1,
        listenedSec: (prevTrack?.listenedSec ?? 0) + estSec,
        durationSec: math.max(prevTrack?.durationSec ?? 0, h.durationSec),
        artworkUrl: prevTrack?.artworkUrl.isNotEmpty == true
            ? prevTrack!.artworkUrl
            : h.artworkUrl,
        videoId: h.videoId ?? prevTrack?.videoId,
        lastPlayedMs: math.max(prevTrack?.lastPlayedMs ?? 0, ts),
      );

      provPlays[h.provider.name] = (provPlays[h.provider.name] ?? 0) + 1;
      if (estSec > 0) {
        provSec[h.provider.name] = (provSec[h.provider.name] ?? 0) + estSec;
      }
      if (genre != null) {
        genrePlays[genre] = (genrePlays[genre] ?? 0) + 1;
        if (estSec > 0) {
          genreSec[genre] = (genreSec[genre] ?? 0) + estSec;
        }
      }
    }

    return ListeningStatsState(
      events: events.take(_maxStoredEvents).toList(growable: false),
      lifetimePlays: totalPlays,
      lifetimeListenedSec: totalSec,
      dailyListenedSec: dailySec,
      dailyPlays: dailyPlays,
      hourlyPlays: hourly,
      artistTotals: artists,
      trackTotals: tracks,
      providerListenedSec: provSec,
      providerPlays: provPlays,
      genrePlays: genrePlays,
      genreListenedSec: genreSec,
      hydrated: true,
    );
  }

  static List<String> _resolveArtistNames(String rawArtist) {
    final extracted = UserTasteProfiler.extractArtists(rawArtist);
    if (extracted.isNotEmpty) return extracted;
    final clean = rawArtist.trim();
    if (clean.isEmpty) return const [];
    final low = clean.toLowerCase();
    if (low == 'unknown artist' || low == 'unknown') return const [];
    return <String>[clean];
  }

  static void _pruneDailyMap(Map<String, int> map, DateTime now) {
    if (map.length <= _maxDailyDays) return;
    final cutoff =
        DateTime(now.year, now.month, now.day).subtract(const Duration(days: _maxDailyDays));
    map.removeWhere((k, _) {
      final dt = ListeningStatsFormatter.parseDateKey(k);
      return dt == null || dt.isBefore(cutoff);
    });
  }

  static void _pruneArtists(Map<String, ArtistListeningStat> map) {
    if (map.length <= _maxArtists) return;
    final entries = map.entries.toList()
      ..sort(
        (a, b) => ListeningStatsState._compareArtistStat(a.value, b.value),
      );
    map
      ..clear()
      ..addEntries(entries.take(_maxArtists));
  }

  static void _pruneTracks(Map<String, TrackListeningStat> map) {
    if (map.length <= _maxTracks) return;
    final entries = map.entries.toList()
      ..sort(
        (a, b) => ListeningStatsState._compareTrackStat(a.value, b.value),
      );
    map
      ..clear()
      ..addEntries(entries.take(_maxTracks));
  }

  Future<void> _persistState(
    ListeningStatsState snapshot, {
    bool notifySync = true,
  }) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        kListeningStatsStorageKey,
        jsonEncode(snapshot.toJson()),
      );
      if (notifySync) {
        _onPersisted?.call();
      }
    } catch (_) {
      // Safe fallback in headless tests / sandboxes.
    }
  }
}

int _safeInt(Object? raw) {
  if (raw is int) return raw;
  if (raw is num) return raw.round();
  if (raw is String) return int.tryParse(raw) ?? 0;
  return 0;
}

Map<String, int> _decodeIntMap(Object? raw) {
  if (raw is! Map) return const <String, int>{};
  final out = <String, int>{};
  raw.forEach((k, v) {
    final val = math.max(0, _safeInt(v));
    if (val > 0) out[k.toString()] = val;
  });
  return out;
}
