import 'package:dio/dio.dart';

import '../models/media_track.dart';
import 'spotify_playlist_models.dart';
import 'spotify_playlist_sync_service.dart';

/// Real YouTube Data API v3 client that imports a Google-authenticated user's
/// YouTube & YouTube Music playlists into playable Skift [MediaTrack]
/// collections (`PlaylistImportSource.youtubeMusic`).
class YouTubeMusicPlaylistSyncService {
  YouTubeMusicPlaylistSyncService({Dio? dio})
      : _dio = dio ??
            Dio(
              BaseOptions(
                connectTimeout: const Duration(seconds: 15),
                receiveTimeout: const Duration(seconds: 25),
                headers: const <String, dynamic>{'Accept': 'application/json'},
              ),
            );

  final Dio _dio;

  static const String _baseUrl = 'https://www.googleapis.com/youtube/v3';
  static const int _maxPlaylists = 100;
  static const int _maxTracksPerPlaylist = 1000;
  static const int _pageGuardLimit = 25;

  /// Fetches every playlist owned by the authorized Google account and its
  /// items via YouTube Data API v3 (`youtube.readonly` scope required).
  Future<List<SpotifySyncedPlaylist>> fetchUserPlaylists({
    required String accessToken,
    SpotifyTokenRefresher? onRefreshToken,
    SpotifySyncProgressCallback? onProgress,
  }) async {
    var activeToken = accessToken.trim();
    if (activeToken.isEmpty) {
      throw const SpotifySyncException(
        'Google YouTube authorization is missing. Connect your Google account first.',
        code: 'ytm_missing_token',
      );
    }

    Future<Map<String, dynamic>> authedGet(
      String path,
      Map<String, dynamic> queryParameters,
    ) {
      return _getJsonWithRetry(
        '$_baseUrl/$path',
        queryParameters: queryParameters,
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

    // 1. Paginate `playlists?mine=true`
    final rawHeaders = <Map<String, dynamic>>[];
    String? pageToken;
    var pageGuard = 0;
    do {
      pageGuard++;
      final page = await authedGet('playlists', <String, dynamic>{
        'part': 'snippet,contentDetails,status',
        'mine': 'true',
        'maxResults': 50,
        if (pageToken != null && pageToken.isNotEmpty) 'pageToken': pageToken,
      });
      final items = page['items'];
      if (items is List) {
        for (final item in items) {
          if (item is Map && rawHeaders.length < _maxPlaylists) {
            rawHeaders.add(Map<String, dynamic>.from(item));
          }
        }
      }
      final next = (page['nextPageToken'] ?? '').toString().trim();
      pageToken = next.isNotEmpty ? next : null;
    } while (pageToken != null &&
        rawHeaders.length < _maxPlaylists &&
        pageGuard < _pageGuardLimit);

    final totalCount = rawHeaders.length;
    final synced = <SpotifySyncedPlaylist>[];

    // 2. Fetch items + video durations for each playlist
    for (var i = 0; i < rawHeaders.length; i++) {
      final header = rawHeaders[i];
      final playlistId = (header['id'] ?? '').toString().trim();
      final snippet = header['snippet'] is Map
          ? Map<String, dynamic>.from(header['snippet'] as Map)
          : const <String, dynamic>{};
      final title = (snippet['title'] ?? '').toString().trim();
      if (playlistId.isEmpty || title.isEmpty) continue;

      onProgress?.call(i, totalCount, title);

      final description = (snippet['description'] ?? '').toString().trim();
      final ownerName = (snippet['channelTitle'] ?? '').toString().trim();
      final imageUrl = _pickBestThumbnail(snippet['thumbnails']);
      final statusMap = header['status'] is Map
          ? Map<String, dynamic>.from(header['status'] as Map)
          : const <String, dynamic>{};
      final isPublic =
          (statusMap['privacyStatus'] ?? '').toString().toLowerCase() ==
              'public';
      final contentDetails = header['contentDetails'] is Map
          ? Map<String, dynamic>.from(header['contentDetails'] as Map)
          : const <String, dynamic>{};
      final reportedTotal =
          int.tryParse((contentDetails['itemCount'] ?? '').toString()) ?? 0;

      final tracks = await _fetchPlaylistTracks(
        playlistId: playlistId,
        authedGet: authedGet,
      );

      if (tracks.isEmpty) continue;

      synced.add(
        SpotifySyncedPlaylist(
          id: 'ytm_$playlistId',
          name: title,
          description: description,
          imageUrl: imageUrl.isNotEmpty ? imageUrl : tracks.first.artworkUrl,
          ownerName: ownerName.isNotEmpty ? ownerName : 'YouTube Music',
          totalTracks: reportedTotal > tracks.length ? reportedTotal : tracks.length,
          isPublic: isPublic,
          source: PlaylistImportSource.youtubeMusic,
          sourceUrl: 'https://music.youtube.com/playlist?list=$playlistId',
          tracks: List<MediaTrack>.unmodifiable(tracks),
        ),
      );
    }

    onProgress?.call(totalCount, totalCount, '');
    return List<SpotifySyncedPlaylist>.unmodifiable(synced);
  }

  Future<List<MediaTrack>> _fetchPlaylistTracks({
    required String playlistId,
    required Future<Map<String, dynamic>> Function(
      String path,
      Map<String, dynamic> queryParameters,
    ) authedGet,
  }) async {
    final pending = <({
      String videoId,
      String title,
      String artist,
      String artworkUrl,
    })>[];

    String? pageToken;
    var pageGuard = 0;
    do {
      pageGuard++;
      final page = await authedGet('playlistItems', <String, dynamic>{
        'part': 'snippet,contentDetails,status',
        'playlistId': playlistId,
        'maxResults': 50,
        if (pageToken != null && pageToken.isNotEmpty) 'pageToken': pageToken,
      });

      final items = page['items'];
      if (items is List) {
        for (final item in items) {
          if (item is! Map || pending.length >= _maxTracksPerPlaylist) continue;
          final map = Map<String, dynamic>.from(item);
          final snippet = map['snippet'] is Map
              ? Map<String, dynamic>.from(map['snippet'] as Map)
              : const <String, dynamic>{};
          final contentDetails = map['contentDetails'] is Map
              ? Map<String, dynamic>.from(map['contentDetails'] as Map)
              : const <String, dynamic>{};
          final status = map['status'] is Map
              ? Map<String, dynamic>.from(map['status'] as Map)
              : const <String, dynamic>{};

          final privacy =
              (status['privacyStatus'] ?? '').toString().toLowerCase();
          if (privacy == 'private') continue;

          final resourceId = snippet['resourceId'] is Map
              ? Map<String, dynamic>.from(snippet['resourceId'] as Map)
              : const <String, dynamic>{};
          final videoId = (contentDetails['videoId'] ??
                  resourceId['videoId'] ??
                  '')
              .toString()
              .trim();
          final title = (snippet['title'] ?? '').toString().trim();
          if (videoId.isEmpty ||
              title.isEmpty ||
              title == 'Deleted video' ||
              title == 'Private video') {
            continue;
          }

          final rawArtist = (snippet['videoOwnerChannelTitle'] ??
                  snippet['channelTitle'] ??
                  '')
              .toString()
              .trim();
          final artist = cleanChannelArtist(rawArtist);
          final thumb = _pickBestThumbnail(snippet['thumbnails']);
          final artworkUrl = thumb.isNotEmpty
              ? thumb
              : 'https://i.ytimg.com/vi/$videoId/hqdefault.jpg';

          pending.add((
            videoId: videoId,
            title: title,
            artist: artist.isNotEmpty ? artist : 'YouTube Music',
            artworkUrl: artworkUrl,
          ),);
        }
      }

      final next = (page['nextPageToken'] ?? '').toString().trim();
      pageToken = next.isNotEmpty ? next : null;
    } while (pageToken != null &&
        pending.length < _maxTracksPerPlaylist &&
        pageGuard < _pageGuardLimit);

    if (pending.isEmpty) return const <MediaTrack>[];

    // Best-effort duration enrichment (1 request per 50 unique video IDs).
    final durations = <String, int>{};
    final uniqueIds = pending.map((e) => e.videoId).toSet().toList();
    for (var offset = 0; offset < uniqueIds.length; offset += 50) {
      final end = offset + 50 < uniqueIds.length ? offset + 50 : uniqueIds.length;
      final batch = uniqueIds.sublist(offset, end);
      try {
        final videosPage = await authedGet('videos', <String, dynamic>{
          'part': 'contentDetails',
          'id': batch.join(','),
        });
        final vItems = videosPage['items'];
        if (vItems is List) {
          for (final v in vItems) {
            if (v is! Map) continue;
            final vid = (v['id'] ?? '').toString().trim();
            final cd = v['contentDetails'];
            final iso = cd is Map ? (cd['duration'] ?? '').toString() : '';
            if (vid.isNotEmpty && iso.isNotEmpty) {
              durations[vid] = parseIso8601DurationSec(iso);
            }
          }
        }
      } catch (_) {
        // Duration lookup is optional; tracks remain playable without it.
      }
    }

    return pending
        .map(
          (entry) => MediaTrack(
            id: 'ytm_${entry.videoId}',
            videoId: entry.videoId,
            title: entry.title,
            artist: entry.artist,
            provider: TrackProvider.ytmusic,
            durationSec: durations[entry.videoId] ?? 0,
            artworkUrl: entry.artworkUrl,
          ),
        )
        .toList(growable: false);
  }

  Future<Map<String, dynamic>> _getJsonWithRetry(
    String url, {
    required Map<String, dynamic> queryParameters,
    required String Function() getToken,
    required Future<String?> Function()? onRefreshToken,
    bool hasRetried = false,
  }) async {
    try {
      final response = await _dio.get<dynamic>(
        url,
        queryParameters: queryParameters,
        options: Options(
          headers: <String, dynamic>{
            'Authorization': 'Bearer ${getToken()}',
            'Accept': 'application/json',
          },
        ),
      );
      if (response.data is Map) {
        return Map<String, dynamic>.from(response.data as Map);
      }
      throw const SpotifySyncException(
        'YouTube returned an unexpected response.',
        code: 'ytm_invalid_response',
      );
    } on DioException catch (e) {
      final status = e.response?.statusCode;
      if (status == 401 && !hasRetried && onRefreshToken != null) {
        final nextToken = await onRefreshToken();
        if (nextToken != null && nextToken.isNotEmpty) {
          return _getJsonWithRetry(
            url,
            queryParameters: queryParameters,
            getToken: () => nextToken,
            onRefreshToken: null,
            hasRetried: true,
          );
        }
      }
      throw _mapDioError(e);
    }
  }

  SpotifySyncException _mapDioError(DioException e) {
    final status = e.response?.statusCode;
    String reason = '';
    String apiMessage = '';
    final data = e.response?.data;
    if (data is Map && data['error'] is Map) {
      final err = data['error'] as Map;
      apiMessage = (err['message'] ?? '').toString().trim();
      final errors = err['errors'];
      if (errors is List && errors.isNotEmpty && errors.first is Map) {
        reason = ((errors.first as Map)['reason'] ?? '').toString().trim();
      }
    }

    if (status == 401) {
      return const SpotifySyncException(
        'Google YouTube authorization expired. Reconnect your Google account to import playlists.',
        code: 'ytm_unauthorized',
        statusCode: 401,
      );
    }
    if (status == 403) {
      if (reason == 'accessNotConfigured') {
        return const SpotifySyncException(
          'YouTube Data API v3 is not enabled for this Google Cloud project yet.',
          code: 'ytm_api_disabled',
          statusCode: 403,
        );
      }
      if (reason == 'youtubeSignupRequired') {
        return const SpotifySyncException(
          'This Google account does not have a YouTube channel yet.',
          code: 'ytm_no_channel',
          statusCode: 403,
        );
      }
      if (reason == 'insufficientPermissions' || reason == 'forbidden') {
        return const SpotifySyncException(
          'YouTube read permission was not granted. Reconnect and allow read access to your YouTube account.',
          code: 'ytm_insufficient_scope',
          statusCode: 403,
        );
      }
      return SpotifySyncException(
        apiMessage.isNotEmpty
            ? 'YouTube denied playlist access: $apiMessage'
            : 'YouTube denied access to your playlists.',
        code: 'ytm_forbidden',
        statusCode: 403,
      );
    }
    if (status == 429 || reason == 'quotaExceeded') {
      return SpotifySyncException(
        'YouTube API quota limit reached. Please try again later.',
        code: 'ytm_quota_exceeded',
        statusCode: status,
      );
    }
    return SpotifySyncException(
      apiMessage.isNotEmpty
          ? apiMessage
          : 'Could not reach YouTube to load your playlists. Check your connection.',
      code: 'ytm_network_error',
      statusCode: status,
    );
  }

  /// Strips YouTube Music's ` - Topic` suffix from auto-generated artist channels.
  static String cleanChannelArtist(String raw) {
    final trimmed = raw.trim();
    const topicSuffix = ' - Topic';
    if (trimmed.endsWith(topicSuffix)) {
      return trimmed.substring(0, trimmed.length - topicSuffix.length).trim();
    }
    return trimmed;
  }

  /// Parses an ISO-8601 duration string (e.g. `PT3M45S`, `PT1H2M3S`) into seconds.
  static int parseIso8601DurationSec(String iso) {
    final match = RegExp(r'^PT(?:(\d+)H)?(?:(\d+)M)?(?:(\d+)S)?$')
        .firstMatch(iso.trim().toUpperCase());
    if (match == null) return 0;
    final h = int.tryParse(match.group(1) ?? '') ?? 0;
    final m = int.tryParse(match.group(2) ?? '') ?? 0;
    final s = int.tryParse(match.group(3) ?? '') ?? 0;
    return h * 3600 + m * 60 + s;
  }

  static String _pickBestThumbnail(dynamic thumbnails) {
    if (thumbnails is! Map) return '';
    for (final key in const <String>['maxres', 'standard', 'high', 'medium', 'default']) {
      final entry = thumbnails[key];
      if (entry is Map) {
        final url = (entry['url'] ?? '').toString().trim();
        if (url.isNotEmpty) return url;
      }
    }
    return '';
  }
}
