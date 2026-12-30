import 'package:dio/dio.dart';

import '../models/media_track.dart';
import 'spotify_playlist_models.dart';

/// Progress callback emitted during full Spotify playlist synchronization.
typedef SpotifySyncProgressCallback = void Function(
  int completedPlaylists,
  int totalPlaylists,
  String currentPlaylistName,
);

/// Callback invoked if Spotify returns HTTP 401 so the caller can refresh the
/// OAuth access token and retry once seamlessly.
typedef SpotifyTokenRefresher = Future<String?> Function();

/// Typed error thrown by [SpotifyPlaylistSyncService].
class SpotifySyncException implements Exception {
  const SpotifySyncException(
    this.message, {
    this.code = 'spotify_sync_error',
    this.statusCode,
  });

  final String message;
  final String code;
  final int? statusCode;

  @override
  String toString() => 'SpotifySyncException($code): $message';
}

/// Real Spotify Web API v1 client that syncs ALL of a signed-in user's
/// Spotify playlists (public, private, collaborative) plus Liked Songs into
/// playable Skift [MediaTrack] collections.
class SpotifyPlaylistSyncService {
  SpotifyPlaylistSyncService({Dio? dio})
      : _dio = dio ??
            Dio(
              BaseOptions(
                connectTimeout: const Duration(seconds: 15),
                receiveTimeout: const Duration(seconds: 25),
                headers: const <String, dynamic>{'Accept': 'application/json'},
              ),
            );

  final Dio _dio;

  static const int _maxPlaylists = 200;
  static const int _maxTracksPerPlaylist = 5000;
  static const int _maxLikedSongs = 2000;
  static const String _likedSongsPlaylistId = 'spotify_liked_songs';

  /// Fetches every user playlist from `/v1/me/playlists` (following `next`
  /// pagination), fetches each playlist's tracks from
  /// `/v1/playlists/{id}/tracks`, and optionally prepends Spotify Liked Songs
  /// from `/v1/me/tracks`.
  Future<List<SpotifySyncedPlaylist>> fetchAllUserPlaylists({
    required String accessToken,
    SpotifyTokenRefresher? onRefreshToken,
    SpotifySyncProgressCallback? onProgress,
    bool includeLikedSongs = true,
  }) async {
    var activeToken = accessToken.trim();
    if (activeToken.isEmpty) {
      throw const SpotifySyncException(
        'Spotify access token is missing. Please sign in with Spotify again.',
        code: 'missing_token',
      );
    }

    Future<Map<String, dynamic>> authedGet(String url) async {
      return _getJsonWithRetry(
        url,
        getToken: () => activeToken,
        onRefreshToken: onRefreshToken == null
            ? null
            : () async {
                final refreshed = await onRefreshToken();
                if (refreshed != null && refreshed.trim().isNotEmpty) {
                  activeToken = refreshed.trim();
                  return activeToken;
                }
                return null;
              },
      );
    }

    // 1. Paginate `/v1/me/playlists` to gather every playlist header
    final rawHeaders = <Map<String, dynamic>>[];
    String? nextUrl = 'https://api.spotify.com/v1/me/playlists?limit=50';
    var pageGuard = 0;
    while (nextUrl != null &&
        nextUrl.isNotEmpty &&
        rawHeaders.length < _maxPlaylists &&
        pageGuard < 20) {
      pageGuard++;
      final page = await authedGet(nextUrl);
      final items = page['items'];
      if (items is List) {
        for (final item in items) {
          if (item is Map && rawHeaders.length < _maxPlaylists) {
            rawHeaders.add(Map<String, dynamic>.from(item));
          }
        }
      }
      final rawNext = (page['next'] ?? '').toString().trim();
      nextUrl = rawNext.isNotEmpty ? rawNext : null;
    }

    final totalCount = rawHeaders.length;
    final synced = <SpotifySyncedPlaylist>[];

    // 2. Optionally fetch user's Spotify Liked Songs (`/v1/me/tracks`)
    if (includeLikedSongs) {
      try {
        final likedTracks = await _fetchLikedSongs(authedGet);
        if (likedTracks.isNotEmpty) {
          synced.add(
            SpotifySyncedPlaylist(
              id: _likedSongsPlaylistId,
              name: 'Spotify Liked Songs',
              description: 'Synced from your Spotify library',
              imageUrl: likedTracks.first.artworkUrl,
              ownerName: 'Spotify',
              totalTracks: likedTracks.length,
              isPublic: false,
              isCollaborative: false,
              isLikedSongsCollection: true,
              tracks: List<MediaTrack>.unmodifiable(likedTracks),
            ),
          );
        }
      } on SpotifySyncException catch (e) {
        // If the user hasn't granted `user-library-read` (e.g. legacy token),
        // continue syncing their playlists without failing the entire sync.
        if (e.statusCode != 403) rethrow;
      }
    }

    // 3. Fetch full tracklists for every discovered playlist
    for (var i = 0; i < rawHeaders.length; i++) {
      final header = rawHeaders[i];
      final playlistId = (header['id'] ?? '').toString().trim();
      final name = (header['name'] ?? '').toString().trim();
      if (playlistId.isEmpty || name.isEmpty) continue;

      onProgress?.call(i, totalCount, name);

      final imageUrl = _pickBestImage(header['images']);
      final ownerMap = header['owner'];
      final ownerName = ownerMap is Map
          ? (ownerMap['display_name'] ?? ownerMap['id'] ?? '').toString().trim()
          : '';
      final tracksMeta = header['tracks'];
      final reportedTotal = tracksMeta is Map
          ? int.tryParse((tracksMeta['total'] ?? '').toString()) ?? 0
          : 0;
      final description = _stripHtml(
        (header['description'] ?? '').toString().trim(),
      );

      final tracks = await _fetchPlaylistTracks(
        playlistId: playlistId,
        authedGet: authedGet,
      );

      synced.add(
        SpotifySyncedPlaylist(
          id: playlistId,
          name: name,
          description: description,
          imageUrl: imageUrl.isNotEmpty
              ? imageUrl
              : (tracks.isNotEmpty ? tracks.first.artworkUrl : ''),
          ownerName: ownerName,
          totalTracks: reportedTotal > 0 ? reportedTotal : tracks.length,
          isPublic: header['public'] == true,
          isCollaborative: header['collaborative'] == true,
          snapshotId: (header['snapshot_id'] ?? '').toString().trim(),
          tracks: List<MediaTrack>.unmodifiable(tracks),
        ),
      );
      onProgress?.call(i + 1, totalCount, name);
    }

    return List<SpotifySyncedPlaylist>.unmodifiable(synced);
  }

  Future<List<MediaTrack>> _fetchLikedSongs(
    Future<Map<String, dynamic>> Function(String url) authedGet,
  ) async {
    final tracks = <MediaTrack>[];
    String? nextUrl = 'https://api.spotify.com/v1/me/tracks?limit=50';
    var pageGuard = 0;
    while (nextUrl != null &&
        nextUrl.isNotEmpty &&
        tracks.length < _maxLikedSongs &&
        pageGuard < 50) {
      pageGuard++;
      final page = await authedGet(nextUrl);
      final items = page['items'];
      if (items is List) {
        for (final item in items) {
          if (item is Map && tracks.length < _maxLikedSongs) {
            final parsed = parseSpotifyTrackObject(item['track']);
            if (parsed != null) tracks.add(parsed);
          }
        }
      }
      final rawNext = (page['next'] ?? '').toString().trim();
      nextUrl = rawNext.isNotEmpty ? rawNext : null;
    }
    return tracks;
  }

  Future<List<MediaTrack>> _fetchPlaylistTracks({
    required String playlistId,
    required Future<Map<String, dynamic>> Function(String url) authedGet,
  }) async {
    final tracks = <MediaTrack>[];
    final encodedId = Uri.encodeComponent(playlistId);
    const fields =
        'items(is_local,track(id,name,duration_ms,preview_url,is_local,type,artists(name),album(name,images)),item(id,name,duration_ms,preview_url,is_local,type,artists(name),album(name,images))),next,total,offset,limit';
    String? nextUrl =
        'https://api.spotify.com/v1/playlists/$encodedId/tracks?limit=100&fields=${Uri.encodeQueryComponent(fields)}';
    var pageGuard = 0;
    var expectedOffset = 0;
    while (nextUrl != null &&
        nextUrl.isNotEmpty &&
        tracks.length < _maxTracksPerPlaylist &&
        pageGuard < 60) {
      pageGuard++;
      final page = await authedGet(nextUrl);
      final items = page['items'];
      final itemCount = items is List ? items.length : 0;
      if (items is List) {
        for (final item in items) {
          if (item is Map && tracks.length < _maxTracksPerPlaylist) {
            if (item['is_local'] == true) continue;
            final parsed = parseSpotifyTrackObject(
              item['track'] ?? item['item'],
            );
            if (parsed != null) tracks.add(parsed);
          }
        }
      }
      final rawNext = (page['next'] ?? '').toString().trim();
      if (rawNext.isNotEmpty) {
        nextUrl = rawNext;
      } else {
        final total = int.tryParse((page['total'] ?? '').toString()) ?? 0;
        final currentOffset =
            int.tryParse((page['offset'] ?? '').toString()) ?? expectedOffset;
        final nextOffset = currentOffset + itemCount;
        if (itemCount > 0 && total > nextOffset) {
          nextUrl =
              'https://api.spotify.com/v1/playlists/$encodedId/tracks?offset=$nextOffset&limit=100&fields=${Uri.encodeQueryComponent(fields)}';
        } else {
          nextUrl = null;
        }
      }
      expectedOffset += itemCount;
    }
    return tracks;
  }

  /// Parses a Spotify Web API track JSON object into a Skift [MediaTrack].
  ///
  /// Uses a stable `sp_<spotifyId>` identifier with [TrackProvider.ytmusic]
  /// so Skift's audio engine resolves full-length lossless FLAC or YouTube
  /// Music streams on play (falling back to Spotify's `preview_url` when set).
  static MediaTrack? parseSpotifyTrackObject(dynamic rawTrack) {
    if (rawTrack is! Map) return null;
    if (rawTrack['is_local'] == true) return null;
    final type = (rawTrack['type'] ?? 'track').toString().toLowerCase();
    if (type.isNotEmpty && type != 'track') return null;

    final spId = (rawTrack['id'] ?? '').toString().trim();
    final title = (rawTrack['name'] ?? '').toString().trim();
    if (title.isEmpty) return null;

    final artistNames = <String>[];
    final rawArtists = rawTrack['artists'];
    if (rawArtists is List) {
      for (final a in rawArtists) {
        if (a is Map) {
          final n = (a['name'] ?? '').toString().trim();
          if (n.isNotEmpty) artistNames.add(n);
        }
      }
    }
    final artist =
        artistNames.isNotEmpty ? artistNames.join(', ') : 'Unknown Artist';

    final albumMap = rawTrack['album'];
    final albumName =
        albumMap is Map ? (albumMap['name'] ?? '').toString().trim() : '';
    final artworkUrl =
        albumMap is Map ? _pickBestImage(albumMap['images']) : '';

    final durationMs =
        int.tryParse((rawTrack['duration_ms'] ?? '').toString()) ?? 0;
    final durationSec = durationMs > 0 ? (durationMs / 1000).round() : 0;
    final previewUrl = (rawTrack['preview_url'] ?? '').toString().trim();

    final stableId = spId.isNotEmpty
        ? 'sp_$spId'
        : 'sp_${(title + artist).hashCode.abs()}';

    return MediaTrack(
      id: stableId,
      title: title,
      artist: artist,
      album: albumName,
      provider: TrackProvider.ytmusic,
      durationSec: durationSec,
      artworkUrl: artworkUrl,
      directStreamUrl: previewUrl,
      accentSeed: stableId.hashCode.abs(),
    );
  }

  Future<Map<String, dynamic>> _getJsonWithRetry(
    String url, {
    required String Function() getToken,
    SpotifyTokenRefresher? onRefreshToken,
  }) async {
    var retriedAuth = false;
    var retriedRateLimit = false;

    while (true) {
      try {
        final response = await _dio.get<dynamic>(
          url,
          options: Options(
            headers: <String, dynamic>{
              'Authorization': 'Bearer ${getToken()}',
            },
          ),
        );
        final data = response.data;
        if (data is Map<String, dynamic>) return data;
        if (data is Map) return Map<String, dynamic>.from(data);
        throw const SpotifySyncException(
          'Unexpected response while reading Spotify playlists.',
          code: 'invalid_response',
        );
      } on DioException catch (e) {
        final status = e.response?.statusCode;

        if (status == 401 && !retriedAuth && onRefreshToken != null) {
          retriedAuth = true;
          final nextToken = await onRefreshToken();
          if (nextToken != null && nextToken.isNotEmpty) {
            continue;
          }
          throw const SpotifySyncException(
            'Your Spotify session expired. Please reconnect Spotify to sync playlists.',
            code: 'spotify_session_expired',
            statusCode: 401,
          );
        }

        if (status == 429 && !retriedRateLimit) {
          retriedRateLimit = true;
          final retryAfterRaw = e.response?.headers.value('retry-after');
          final seconds = (int.tryParse(retryAfterRaw ?? '') ?? 1).clamp(1, 5);
          await Future<void>.delayed(Duration(seconds: seconds));
          continue;
        }

        if (status == 403) {
          final detail = _extractSpotifyError(e.response?.data);
          final suffix = detail.isNotEmpty ? ' ($detail)' : '';
          throw SpotifySyncException(
            'Spotify denied playlist access (403)$suffix. Check User Management in developer.spotify.com/dashboard or reconnect Spotify.',
            code: 'spotify_forbidden',
            statusCode: 403,
          );
        }

        final detail = _extractSpotifyError(e.response?.data);
        throw SpotifySyncException(
          detail.isNotEmpty
              ? 'Spotify sync failed: $detail'
              : 'Could not reach Spotify right now. Check your connection and try again.',
          code: 'spotify_http_${status ?? 'network'}',
          statusCode: status,
        );
      }
    }
  }

  static String _pickBestImage(dynamic rawImages) {
    if (rawImages is! List || rawImages.isEmpty) return '';
    for (final entry in rawImages) {
      if (entry is Map) {
        final url = (entry['url'] ?? '').toString().trim();
        if (url.isNotEmpty) return url;
      }
    }
    return '';
  }

  static String _stripHtml(String raw) {
    if (raw.isEmpty) return '';
    return raw
        .replaceAll(RegExp(r'<[^>]*>'), '')
        .replaceAll('&amp;', '&')
        .replaceAll('&quot;', '"')
        .replaceAll('&#x27;', "'")
        .trim();
  }

  static String _extractSpotifyError(dynamic data) {
    if (data is Map) {
      final err = data['error'];
      if (err is Map && err['message'] != null) {
        return err['message'].toString().trim();
      }
      if (err is String && err.trim().isNotEmpty) {
        return err.trim();
      }
      if (data['message'] != null) {
        return data['message'].toString().trim();
      }
    } else if (data is String) {
      final text = data.trim();
      if (text.isNotEmpty) {
        return text.length > 180 ? '${text.substring(0, 180)}…' : text;
      }
    }
    return '';
  }
}
