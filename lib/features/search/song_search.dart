import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models/media_track.dart';
import '../../core/models/ytm_search_models.dart';
import '../../core/network/direct_lyrics_client.dart';
import '../../core/providers/skift_providers.dart';
import 'song_catalog.dart';

final songIndexProvider = Provider.autoDispose<SongIndex>((ref) {
  final files = ref.watch(localLibraryProvider.select((s) => s.tracks));
  final downloads = ref.watch(musicDownloadProvider.select((s) => s.downloads));
  final records = downloads.values.toList()
    ..sort((a, b) => b.downloadedAtEpochMs.compareTo(a.downloadedAtEpochMs));
  return SongIndex([
    for (final record in records)
      if (record.filePath.isNotEmpty)
        SongHit(
          record.toMediaTrack(),
          SongSource.downloads,
          format: record.formatLabel,
        ),
    for (final track in files)
      if (track.isLocal) SongHit(track, SongSource.device),
  ]);
});

final savedLyricsProvider =
    FutureProvider.autoDispose<Map<SongHit, String>>((ref) async {
  final offline = ref.watch(appSettingsProvider.select((s) => s.offlineMode));
  final entries = [...ref.watch(songIndexProvider).entries];
  if (!offline) {
    final taste = ref.watch(listeningTasteProvider);
    for (final item in [...taste.history, ...taste.likedTracks]) {
      final track = item.toMediaTrack();
      if (track.provider == TrackProvider.ytmusic ||
          track.provider == TrackProvider.soundcloud) {
        entries.add(
          SongHit(
            track,
            track.provider == TrackProvider.ytmusic
                ? SongSource.youtube
                : SongSource.soundCloud,
          ),
        );
      }
    }
  }
  final cache = await ref
      .read(directLyricsClientProvider)
      .cachedSearchText(entries.map((e) => e.track));
  return {
    for (final hit in entries)
      if (cache[DirectLyricsClient.cacheKeyFor(hit.track)] case final text?)
        hit: searchText(text),
  };
});

/// One cursor per service per submitted query. Dropping this object invalidates
/// outstanding requests without affecting the other provider's results.
class RemoteSongs {
  RemoteSongs(this.source);
  final SongSource source;
  static const pageSize = 30;
  final hits = <SongHit>[];
  final _seen = <String>{};
  bool loading = false;
  bool failed = false;
  bool started = false;
  bool hasMore = true;
  String? correction;
  String? _token;
  int _offset = 0;

  Future<YtmSearchPage<MediaTrack>> fetch(WidgetRef ref, String query) async {
    if (source == SongSource.youtube) {
      return ref.read(directYtMusicClientProvider).searchPage(
            query,
            continuationToken: _token,
            limit: pageSize,
          );
    }
    final tracks = await ref
        .read(directSoundCloudClientProvider)
        .searchTracks(query, limit: pageSize, offset: _offset);
    return YtmSearchPage(items: tracks);
  }

  void append(YtmSearchPage<MediaTrack> page) {
    final before = hits.length;
    for (final track in page.items) {
      if (_seen.add(track.videoId ?? track.id)) {
        hits.add(SongHit(track, source));
      }
    }
    if (before == 0) correction = page.correctedQuery;
    hasMore = hits.length > before &&
        (source == SongSource.youtube
            ? page.hasMore && page.continuationToken != _token
            : page.items.length == pageSize);
    _token = page.continuationToken;
    _offset += pageSize;
  }
}
