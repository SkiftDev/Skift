import '../models/media_track.dart';
import '../stats/listening_stats_service.dart';
import 'discovery.dart';
import 'user_taste_profiler.dart';

/// A single pass over listening events supplies all seven rules. Files from
/// the current library and downloads take precedence over history metadata.
class SmartPlaylists {
  SmartPlaylists({
    required this.now,
    required List<MediaTrack> local,
    required Map<String, int> downloadedAt,
    required List<ListeningHistoryEntry> likes,
    required List<ListeningHistoryEntry> history,
    required ListeningStatsState stats,
    required UserTasteProfile profile,
    required Discovery settings,
    required bool offline,
  }) {
    final tracks = <String, MediaTrack>{};
    final liked = {for (final item in likes) item.trackId: item.playedAtMs};
    final played = <String, int>{};
    final counts = <String, int>{};
    final recent = <String, int>{};
    final night = <String, int>{};
    final favorites = profile.artists.take(12).expand(artistKeys).toSet();
    for (final item in stats.trackTotals.values) {
      played[item.trackId] = item.lastPlayedMs;
      counts[item.trackId] = item.plays;
      if (item.provider == TrackProvider.ytmusic &&
          (item.videoId ?? '').isNotEmpty) {
        tracks[item.trackId] = item.toMediaTrack();
      }
    }
    for (final entry in [...history, ...likes]) {
      if (entry.provider != TrackProvider.local) {
        tracks[entry.trackId] = entry.toMediaTrack();
      }
    }
    for (final entry in history) {
      if ((played[entry.trackId] ?? 0) < entry.playedAtMs) {
        played[entry.trackId] = entry.playedAtMs;
      }
      counts[entry.trackId] ??= entry.playCount;
    }
    for (final track in local) {
      if (track.isLocal) tracks[track.id] = track;
    }
    final week = _cutoff(7);
    for (final event in stats.events) {
      if (event.isLive || event.playedAtMs > now.millisecondsSinceEpoch) {
        continue;
      }
      final id = event.trackId;
      if ((played[id] ?? 0) < event.playedAtMs) played[id] = event.playedAtMs;
      final hour = DateTime.fromMillisecondsSinceEpoch(event.playedAtMs).hour;
      if ((hour >= 22 || hour < 4) && event.listenedSec >= 10) {
        night[id] = (night[id] ?? 0) + 1;
      }
      if (event.playedAtMs >= week &&
          event.durationSec > 0 &&
          event.listenedSec >= event.durationSec * .9) {
        recent[id] = (recent[id] ?? 0) + 1;
      }
    }
    final old = _cutoff(60);
    final fresh = _cutoff(30);
    final added = {...liked};
    for (final entry in downloadedAt.entries) {
      if ((added[entry.key] ?? 0) < entry.value) added[entry.key] = entry.value;
    }

    for (final t in tracks.values) {
      final id = t.id;
      if (id.isEmpty ||
          t.isLive ||
          t.provider == TrackProvider.radio ||
          (offline && !t.isLocal) ||
          settings.hides(t.artist)) {
        continue;
      }
      if (liked.containsKey(id)) {
        if (t.isLocal) _add(SmartRule.offline, t, liked[id]!);
        final last = played[id] ?? liked[id]!;
        if (last > 0 && last <= old) _add(SmartRule.forgotten, t, -last);
      }
      if ((recent[id] ?? 0) >= 2) _add(SmartRule.repeat, t, recent[id]!);
      if ((night[id] ?? 0) >= 2) _add(SmartRule.night, t, night[id]!);
      if ((added[id] ?? 0) >= fresh) _add(SmartRule.fresh, t, added[id]!);
      if (t.isLocal && t.isLosslessAvailable) _add(SmartRule.lossless, t, 0);
      if ((counts[id] ?? 0) <= 1 &&
          artistKeys(t.artist).any(favorites.contains) &&
          !liked.containsKey(id)) {
        _add(SmartRule.deep, t, -(counts[id] ?? 0));
      }
    }
    for (final list in _rows.values) {
      list.sort((a, b) {
        final byScore = b.score.compareTo(a.score);
        return byScore == 0 ? a.track.title.compareTo(b.track.title) : byScore;
      });
    }
  }

  final DateTime now;
  int _cutoff(int days) =>
      now.subtract(Duration(days: days)).millisecondsSinceEpoch;
  final _rows = <SmartRule, List<({MediaTrack track, int score})>>{};
  void _add(SmartRule rule, MediaTrack track, int score) {
    (_rows[rule] ??= []).add((track: track, score: score));
  }

  List<MediaTrack> resolve(SmartList list) {
    final artist = artistKey(list.artist);
    return [
      for (final row
          in _rows[list.rule] ?? const <({MediaTrack track, int score})>[])
        if ((!list.offlineOnly || row.track.isLocal) &&
            (artist.isEmpty || artistKey(row.track.artist).contains(artist)))
          row.track,
    ];
  }
}
