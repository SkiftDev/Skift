/*
 * Includes Dart ports of PlaylistInputDetector and RemotePlaylistPayloads
 * from Levyra DeepSound (GNU GPL version 3).
 * Modified for Skift on 2026-12-30. See THIRD_PARTY_NOTICES.md.
 */
import 'dart:convert';

import 'package:dio/dio.dart';

import '../models/media_track.dart';
import 'spotify_playlist_models.dart';
import 'spotify_playlist_sync_service.dart';

/// Parsed result of detecting a Spotify playlist link or URI (ported from
/// Levyra's `PlaylistInputDetector`).
class DetectedSpotifyPlaylistLink {
  const DetectedSpotifyPlaylistLink({
    required this.playlistId,
    required this.canonicalUrl,
    this.requiresShortLinkResolution = false,
  });

  final String playlistId;
  final String canonicalUrl;
  final bool requiresShortLinkResolution;
}

/// Zero-login Spotify playlist importer ported directly from
/// `LUC4N3X/Levyra-deepsound` (`SpotifyPlaylistAdapter` +
/// `RemotePlaylistPayloads`):
///
/// 1. Accepts any `open.spotify.com/playlist/<id>`, `spotify:playlist:<id>`,
///    `open.spotify.com/embed/playlist/<id>`, or short link (`spotify.link`,
///    `spotify.app.link`).
/// 2. Fetches `https://open.spotify.com/embed/playlist/<id>` HTML and extracts
///    `<script id="__NEXT_DATA__">` JSON for playlist title, owner, artwork,
///    initial 100 tracks, and the embedded web-player `accessToken`.
/// 3. Uses that `accessToken` to paginate ALL tracks beyond 100 via Spotify's
///    Pathfinder GraphQL endpoint (`fetchPlaylist` persisted query), falling
///    back cleanly to the embed's 100 tracks if Pathfinder is unavailable.
///
/// Requires ZERO Spotify Developer App allowlist / ZERO User Management 403s.
class LevyraSpotifyPlaylistImporter {
  LevyraSpotifyPlaylistImporter({Dio? dio})
      : _dio = dio ??
            Dio(
              BaseOptions(
                connectTimeout: const Duration(seconds: 12),
                receiveTimeout: const Duration(seconds: 30),
                headers: const <String, dynamic>{
                  'User-Agent': _userAgent,
                  'Accept-Language': 'en-US,en;q=0.8',
                },
              ),
            );

  final Dio _dio;

  static const String _userAgent =
      'Mozilla/5.0 (Linux; Android 15) AppleWebKit/537.36 Chrome/126 Mobile Safari/537.36';
  static const String _desktopUserAgent =
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36';
  static const String _pathfinderUrl =
      'https://api-partner.spotify.com/pathfinder/v2/query';
  static const String _fetchPlaylistHash =
      '346811f856fb0b7e4f6c59f8ebea78dd081c6e2fb01b77c954b26259d5fc6763';
  static const int _pathfinderPageSize = 100;
  static const int _pathfinderRetryPageSize = 50;
  static const int _maxTracks = 5000;

  static final RegExp _playlistIdRe = RegExp(r'^[A-Za-z0-9]{22}$');
  static final RegExp _spotifyUriRe =
      RegExp(r'^spotify:(?:user:[^:]+:)?playlist:([A-Za-z0-9]{22})$');
  static final RegExp _spotifyTrackUriRe =
      RegExp(r'^spotify:track:([A-Za-z0-9]{22})$');
  static final RegExp _nextDataRe = RegExp(
    r'<script[^>]*id="__NEXT_DATA__"[^>]*>(.*?)</script>',
    dotAll: true,
    caseSensitive: false,
  );
  static const Set<String> _spotifyHosts = <String>{
    'open.spotify.com',
    'play.spotify.com',
    'www.spotify.com',
    'spotify.com',
  };
  static const Set<String> _spotifyShortHosts = <String>{
    'spotify.link',
    'spotify.app.link',
  };

  /// Detects a single Spotify playlist URL or `spotify:playlist:` URI.
  static DetectedSpotifyPlaylistLink? detectPlaylistLink(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;

    final uriMatch = _spotifyUriRe.firstMatch(trimmed);
    if (uriMatch != null) {
      final id = uriMatch.group(1)!;
      return DetectedSpotifyPlaylistLink(
        playlistId: id,
        canonicalUrl: 'https://open.spotify.com/playlist/$id',
      );
    }

    if (_playlistIdRe.hasMatch(trimmed)) {
      return DetectedSpotifyPlaylistLink(
        playlistId: trimmed,
        canonicalUrl: 'https://open.spotify.com/playlist/$trimmed',
      );
    }

    final parsed = Uri.tryParse(trimmed);
    if (parsed == null || !parsed.hasAuthority) return null;
    final host = parsed.host.toLowerCase();

    if (_spotifyShortHosts.contains(host) && parsed.pathSegments.isNotEmpty) {
      return DetectedSpotifyPlaylistLink(
        playlistId: '',
        canonicalUrl: parsed.replace(scheme: 'https').toString(),
        requiresShortLinkResolution: true,
      );
    }

    if (!_spotifyHosts.contains(host)) return null;

    final segments = parsed.pathSegments
        .where((s) => s.isNotEmpty)
        .skipWhile((s) => s.startsWith('intl-') || s == 'embed')
        .toList(growable: false);
    if (segments.isEmpty) return null;

    // Support both `/playlist/<id>` and `/user/<uid>/playlist/<id>`
    final playlistIdx = segments.indexOf('playlist');
    if (playlistIdx >= 0 && playlistIdx + 1 < segments.length) {
      final id = segments[playlistIdx + 1];
      if (_playlistIdRe.hasMatch(id)) {
        return DetectedSpotifyPlaylistLink(
          playlistId: id,
          canonicalUrl: 'https://open.spotify.com/playlist/$id',
        );
      }
    }
    return null;
  }

  /// Extracts all distinct Spotify playlist links/URIs from free-form text
  /// (e.g. multiple pasted links separated by newlines or spaces).
  static List<DetectedSpotifyPlaylistLink> extractAllPlaylistLinks(String raw) {
    final tokens = raw
        .split(RegExp(r'[\s,]+'))
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty);
    final seen = <String>{};
    final results = <DetectedSpotifyPlaylistLink>[];
    for (final token in tokens) {
      final detected = detectPlaylistLink(token);
      if (detected == null) continue;
      final dedupKey = detected.playlistId.isNotEmpty
          ? detected.playlistId
          : detected.canonicalUrl;
      if (seen.add(dedupKey)) {
        results.add(detected);
      }
    }
    return results;
  }

  /// Fetches a Spotify playlist (and all its tracks via Embed + Pathfinder)
  /// using Levyra's zero-login pipeline.
  Future<SpotifySyncedPlaylist> importPlaylist(String urlOrId) async {
    final detected = detectPlaylistLink(urlOrId);
    if (detected == null) {
      throw const SpotifySyncException(
        'Paste a valid Spotify playlist link (open.spotify.com/playlist/... or spotify:playlist:...).',
        code: 'invalid_spotify_url',
      );
    }

    final playlistId = detected.requiresShortLinkResolution
        ? await _resolveShortLink(detected.canonicalUrl)
        : detected.playlistId;

    if (!_playlistIdRe.hasMatch(playlistId)) {
      throw const SpotifySyncException(
        'Could not find a valid Spotify playlist ID in that link.',
        code: 'invalid_playlist_id',
      );
    }

    // Step 1: Fetch Spotify Embed HTML (`__NEXT_DATA__`)
    final embedHtml = await _getHtml(
      'https://open.spotify.com/embed/playlist/$playlistId',
    );
    final embed = parseEmbedPayload(embedHtml, playlistId: playlistId);
    if (embed.tracks.isEmpty) {
      throw const SpotifySyncException(
        'That Spotify playlist appears empty or private. Make sure the playlist is public or link-accessible.',
        code: 'spotify_playlist_empty',
      );
    }

    // Step 2: Paginate ALL tracks beyond the embed's 100-track preview via
    // Spotify Pathfinder GraphQL with per-page retries, token refresh, and
    // tail-stitch fallback if offset=0 fails.
    List<MediaTrack> finalTracks = embed.tracks;
    int? totalCount;
    var token = embed.accessToken;
    if ((token == null || token.isEmpty) && embed.tracks.length >= 100) {
      token = await _fetchFreshEmbedToken(
        playlistId,
        userAgent: _desktopUserAgent,
      );
    }
    if (token != null && token.isNotEmpty) {
      final paged = await _readPathfinderPages(
        playlistId: playlistId,
        accessToken: token,
        startOffset: 0,
      );
      if (paged != null &&
          paged.tracks.isNotEmpty &&
          (paged.complete || paged.tracks.length >= embed.tracks.length)) {
        finalTracks = paged.tracks;
        totalCount = paged.total;
      } else if (embed.tracks.length >= 100) {
        // Fallback: if page 0 failed or returned fewer items than embed,
        // still try reading pages from offset=100 and stitch onto embed.tracks.
        final freshToken = await _fetchFreshEmbedToken(
              playlistId,
              userAgent: _desktopUserAgent,
            ) ??
            token;
        final tail = await _readPathfinderPages(
          playlistId: playlistId,
          accessToken: freshToken,
          startOffset: embed.tracks.length,
        );
        if (tail != null && tail.tracks.isNotEmpty) {
          final seen = <String>{for (final t in embed.tracks) t.id};
          final stitched = <MediaTrack>[...embed.tracks];
          for (final t in tail.tracks) {
            if (seen.add(t.id)) stitched.add(t);
          }
          finalTracks = stitched;
          totalCount = tail.total > stitched.length ? tail.total : stitched.length;
        }
      }
    }

    final coverUrl = embed.artworkUrl.isNotEmpty
        ? embed.artworkUrl
        : (finalTracks.firstOrNull?.artworkUrl ?? '');

    return SpotifySyncedPlaylist(
      id: playlistId,
      name: embed.title.isNotEmpty ? embed.title : 'Spotify Playlist',
      description: 'Imported via Spotify link',
      imageUrl: coverUrl,
      ownerName: embed.owner.isNotEmpty ? embed.owner : 'Spotify',
      totalTracks: totalCount ?? finalTracks.length,
      isPublic: true,
      source: PlaylistImportSource.spotify,
      sourceUrl: 'https://open.spotify.com/playlist/$playlistId',
      tracks: List<MediaTrack>.unmodifiable(finalTracks),
    );
  }

  Future<String> _resolveShortLink(String shortUrl) async {
    try {
      final response = await _dio.get<dynamic>(
        shortUrl,
        options: Options(
          followRedirects: true,
          maxRedirects: 5,
          responseType: ResponseType.plain,
        ),
      );
      final finalUri = response.realUri.toString();
      final detected = detectPlaylistLink(finalUri);
      if (detected != null && detected.playlistId.isNotEmpty) {
        return detected.playlistId;
      }
      throw const SpotifySyncException(
        'Short Spotify link did not point to a playlist.',
        code: 'short_link_not_playlist',
      );
    } on DioException catch (e) {
      throw SpotifySyncException(
        'Could not resolve Spotify short link: ${e.message ?? 'network error'}',
        code: 'short_link_failed',
        statusCode: e.response?.statusCode,
      );
    }
  }

  Future<String> _getHtml(String url, {String? userAgent}) async {
    try {
      final response = await _dio.get<dynamic>(
        url,
        options: Options(
          responseType: ResponseType.plain,
          headers: <String, dynamic>{
            'Accept': 'text/html,application/xhtml+xml',
            'User-Agent': userAgent ?? _userAgent,
          },
        ),
      );
      final body = response.data?.toString() ?? '';
      if (body.isEmpty) {
        throw const SpotifySyncException(
          'Spotify returned an empty playlist page.',
          code: 'empty_embed_html',
        );
      }
      return body;
    } on DioException catch (e) {
      final status = e.response?.statusCode;
      if (status == 404 || status == 403) {
        throw SpotifySyncException(
          'Spotify playlist is private or unavailable (HTTP $status). Set the playlist to public and try again.',
          code: 'playlist_unavailable',
          statusCode: status,
        );
      }
      throw SpotifySyncException(
        'Could not load Spotify playlist page (${status ?? 'network error'}).',
        code: 'embed_fetch_failed',
        statusCode: status,
      );
    }
  }

  Future<String?> _fetchFreshEmbedToken(
    String playlistId, {
    String? userAgent,
  }) async {
    try {
      final html = await _getHtml(
        'https://open.spotify.com/embed/playlist/$playlistId',
        userAgent: userAgent,
      );
      final parsed = parseEmbedPayload(html, playlistId: playlistId);
      final token = parsed.accessToken?.trim() ?? '';
      return token.isNotEmpty ? token : null;
    } catch (_) {
      return null;
    }
  }

  Future<_PathfinderResult?> _readPathfinderPages({
    required String playlistId,
    required String accessToken,
    int startOffset = 0,
  }) async {
    final tracks = <MediaTrack>[];
    var offset = startOffset;
    var activeToken = accessToken;
    var refreshedTokenOnce = false;
    int? total;
    var complete = false;

    while (offset < _maxTracks) {
      SpotifyPathfinderPage? page;

      for (var attempt = 0; attempt < 3; attempt++) {
        final desiredLimit =
            attempt == 0 ? _pathfinderPageSize : _pathfinderRetryPageSize;
        final pageSize = (_maxTracks - offset).clamp(1, desiredLimit);
        try {
          final response = await _dio.post<dynamic>(
            _pathfinderUrl,
            data: jsonEncode(<String, dynamic>{
              'variables': <String, dynamic>{
                'uri': 'spotify:playlist:$playlistId',
                'offset': offset,
                'limit': pageSize,
                'enableWatchFeedEntrypoint': false,
              },
              'operationName': 'fetchPlaylist',
              'extensions': <String, dynamic>{
                'persistedQuery': <String, dynamic>{
                  'version': 1,
                  'sha256Hash': _fetchPlaylistHash,
                },
              },
            }),
            options: Options(
              contentType: Headers.jsonContentType,
              headers: <String, dynamic>{
                'Authorization': 'Bearer $activeToken',
                'app-platform': 'WebPlayer',
                'Origin': 'https://open.spotify.com',
                'Referer': 'https://open.spotify.com/',
                'Accept': 'application/json',
                'User-Agent': attempt == 0 ? _userAgent : _desktopUserAgent,
              },
            ),
          );

          final data = response.data;
          final Map<String, dynamic>? root = data is Map<String, dynamic>
              ? data
              : (data is Map
                  ? Map<String, dynamic>.from(data)
                  : (data is String ? _tryDecodeMap(data) : null));
          if (root != null) {
            final parsed = parsePathfinderPage(root, requestedOffset: offset);
            if (parsed != null) {
              page = parsed;
              break;
            }
          }
          if (attempt < 2) {
            await Future<void>.delayed(Duration(milliseconds: 450 * (attempt + 1)));
          }
        } on DioException catch (e) {
          final status = e.response?.statusCode;
          if ((status == 401 || status == 403) && !refreshedTokenOnce) {
            refreshedTokenOnce = true;
            final nextToken = await _fetchFreshEmbedToken(
              playlistId,
              userAgent: _desktopUserAgent,
            );
            if (nextToken != null && nextToken != activeToken) {
              activeToken = nextToken;
              continue;
            }
            break;
          }
          if (attempt < 2) {
            final retryAfterRaw = e.response?.headers.value('retry-after');
            final retrySec = int.tryParse(retryAfterRaw ?? '');
            final delayMs = retrySec != null
                ? (retrySec.clamp(1, 4) * 1000)
                : (500 * (attempt + 1));
            await Future<void>.delayed(Duration(milliseconds: delayMs));
            continue;
          }
          break;
        } catch (_) {
          if (attempt < 2) {
            await Future<void>.delayed(Duration(milliseconds: 500 * (attempt + 1)));
            continue;
          }
          break;
        }
      }

      if (page == null || page.itemCount == 0) break;

      total = page.total;
      tracks.addAll(page.tracks);
      offset += page.itemCount;

      if (!page.hasNext || offset >= page.total) {
        complete = offset >= page.total;
        break;
      }
    }

    if (tracks.isEmpty && total == null) return null;
    return _PathfinderResult(
      tracks: tracks,
      total: total ?? tracks.length,
      complete: complete,
    );
  }

  /// Parses Spotify's `/embed/playlist/<id>` `__NEXT_DATA__` script payload
  /// (exact port of Levyra's `RemotePlaylistPayloads.spotifyEmbedPayload`).
  static SpotifyEmbedParseResult parseEmbedPayload(
    String html, {
    required String playlistId,
  }) {
    final match = _nextDataRe.firstMatch(html);
    final rawJson = match?.group(1);
    if (rawJson == null || rawJson.trim().isEmpty) {
      throw const SpotifySyncException(
        'Could not parse Spotify embed data. Spotify may have changed its embed format.',
        code: 'embed_parse_failed',
      );
    }

    final root = _tryDecodeMap(rawJson);
    final state = _nestedMap(root, const ['props', 'pageProps', 'state']);
    final entity = _nestedMap(state, const ['data', 'entity']);
    final rawList = entity?['trackList'];
    if (entity == null || rawList is! List) {
      throw const SpotifySyncException(
        'Spotify playlist embed did not include a track list.',
        code: 'embed_tracks_missing',
      );
    }

    final artwork = _pickFirstHttpsSource(
      _nestedMap(entity, const ['coverArt'])?['sources'],
    );
    final title = _firstNonEmpty(entity['name'], entity['title']);
    final owner = (entity['subtitle'] ?? '').toString().trim();

    final tracks = <MediaTrack>[];
    for (final rawItem in rawList) {
      if (rawItem is! Map) continue;
      final trackTitle = (rawItem['title'] ?? '').toString().trim();
      if (trackTitle.isEmpty) continue;
      final artist = (rawItem['subtitle'] ?? '').toString().trim();
      final durationMs =
          int.tryParse((rawItem['duration'] ?? '').toString()) ?? 0;
      final uri = (rawItem['uri'] ?? '').toString().trim();
      final idMatch = _spotifyTrackUriRe.firstMatch(uri);
      final spId = idMatch?.group(1) ?? '';
      final stableId = spId.isNotEmpty
          ? 'sp_$spId'
          : 'sp_${(trackTitle + artist).hashCode.abs()}';

      tracks.add(
        MediaTrack(
          id: stableId,
          title: trackTitle,
          artist: artist.isNotEmpty ? artist : 'Unknown Artist',
          album: title,
          provider: TrackProvider.ytmusic,
          durationSec: durationMs > 0 ? (durationMs / 1000).round() : 0,
          artworkUrl: artwork,
          accentSeed: stableId.hashCode.abs(),
        ),
      );
    }

    final accessToken = _extractAccessToken(state);
    return SpotifyEmbedParseResult(
      title: title,
      owner: owner,
      artworkUrl: artwork,
      tracks: tracks,
      accessToken: accessToken,
    );
  }

  /// Parses a single Pathfinder GraphQL `fetchPlaylist` page response
  /// (exact port of Levyra's `RemotePlaylistPayloads.spotifyPathfinderTracks`).
  static SpotifyPathfinderPage? parsePathfinderPage(
    Map<String, dynamic> root, {
    required int requestedOffset,
  }) {
    final content = _nestedMap(
      root,
      const ['data', 'playlistV2', 'content'],
    );
    if (content == null) return null;
    final items = content['items'];
    if (items is! List) return null;
    final total = int.tryParse((content['totalCount'] ?? '').toString());
    if (total == null || total < 0) return null;

    final tracks = <MediaTrack>[];
    for (final rawItem in items) {
      if (rawItem is! Map) continue;
      final wrapper = rawItem['itemV2'];
      if (wrapper is! Map) continue;
      final data = wrapper['data'];
      if (data is! Map) continue;

      final uri = _firstNonEmpty(
        data['uri'],
        data['_uri'],
        wrapper['_uri'],
        wrapper['uri'],
      );
      final idMatch = _spotifyTrackUriRe.firstMatch(uri);
      final spId = idMatch?.group(1) ?? '';
      if (spId.isEmpty) continue;

      final title = (data['name'] ?? '').toString().trim();
      if (title.isEmpty) continue;

      final artistNames = <String>[];
      final artistsItems = _nestedMap(
        Map<String, dynamic>.from(data),
        const ['artists'],
      )?['items'];
      if (artistsItems is List) {
        for (final a in artistsItems) {
          if (a is Map) {
            final prof = a['profile'];
            if (prof is Map) {
              final n = (prof['name'] ?? '').toString().trim();
              if (n.isNotEmpty) artistNames.add(n);
            }
          }
        }
      }
      final artist =
          artistNames.isNotEmpty ? artistNames.join(', ') : 'Unknown Artist';

      final album = data['albumOfTrack'] is Map
          ? Map<String, dynamic>.from(data['albumOfTrack'] as Map)
          : null;
      final albumName = (album?['name'] ?? '').toString().trim();
      final artworkUrl = _pickFirstHttpsSource(
        _nestedMap(album, const ['coverArt'])?['sources'],
      );

      final trackDur = _nestedMap(
        Map<String, dynamic>.from(data),
        const ['trackDuration'],
      );
      final fallbackDur = _nestedMap(
        Map<String, dynamic>.from(data),
        const ['duration'],
      );
      final durationMs = int.tryParse(
            (trackDur?['totalMilliseconds'] ??
                    fallbackDur?['totalMilliseconds'] ??
                    '')
                .toString(),
          ) ??
          0;

      final stableId = 'sp_$spId';
      tracks.add(
        MediaTrack(
          id: stableId,
          title: title,
          artist: artist,
          album: albumName,
          provider: TrackProvider.ytmusic,
          durationSec: durationMs > 0 ? (durationMs / 1000).round() : 0,
          artworkUrl: artworkUrl,
          accentSeed: stableId.hashCode.abs(),
        ),
      );
    }

    return SpotifyPathfinderPage(
      tracks: tracks,
      total: total,
      itemCount: items.length,
      hasNext: requestedOffset + items.length < total,
    );
  }

  static String? _extractAccessToken(Map<String, dynamic>? state) {
    if (state == null) return null;
    final candidates = [
      _nestedMap(state, const ['settings', 'session'])?['accessToken'],
      _nestedMap(state, const ['session'])?['accessToken'],
      _nestedMap(state, const ['settings'])?['accessToken'],
    ];
    for (final c in candidates) {
      final s = (c ?? '').toString().trim();
      if (s.isNotEmpty) return s;
    }
    return _findStringDeep(state, 'accessToken', 0);
  }

  static String? _findStringDeep(dynamic node, String key, int depth) {
    if (depth > 20 || node == null) return null;
    if (node is Map) {
      final direct = node[key];
      if (direct is String && direct.trim().isNotEmpty) {
        return direct.trim();
      }
      for (final value in node.values) {
        final found = _findStringDeep(value, key, depth + 1);
        if (found != null) return found;
      }
    } else if (node is List) {
      for (final item in node) {
        final found = _findStringDeep(item, key, depth + 1);
        if (found != null) return found;
      }
    }
    return null;
  }

  static Map<String, dynamic>? _tryDecodeMap(String raw) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) return decoded;
      if (decoded is Map) return Map<String, dynamic>.from(decoded);
    } catch (_) {
      // Malformed JSON.
    }
    return null;
  }

  static Map<String, dynamic>? _nestedMap(
    Map<String, dynamic>? root,
    List<String> keys,
  ) {
    dynamic current = root;
    for (final k in keys) {
      if (current is Map && current[k] is Map) {
        current = current[k];
      } else {
        return null;
      }
    }
    if (current is Map<String, dynamic>) return current;
    if (current is Map) return Map<String, dynamic>.from(current);
    return null;
  }

  static String _pickFirstHttpsSource(dynamic sources) {
    if (sources is! List) return '';
    for (final entry in sources) {
      if (entry is Map) {
        final url = (entry['url'] ?? '').toString().trim();
        if (url.startsWith('https://')) return url;
      }
    }
    return '';
  }

  static String _firstNonEmpty([
    dynamic a,
    dynamic b,
    dynamic c,
    dynamic d,
  ]) {
    for (final v in [a, b, c, d]) {
      final s = (v ?? '').toString().trim();
      if (s.isNotEmpty) return s;
    }
    return '';
  }
}

class SpotifyEmbedParseResult {
  const SpotifyEmbedParseResult({
    required this.title,
    required this.owner,
    required this.artworkUrl,
    required this.tracks,
    this.accessToken,
  });

  final String title;
  final String owner;
  final String artworkUrl;
  final List<MediaTrack> tracks;
  final String? accessToken;
}

class SpotifyPathfinderPage {
  const SpotifyPathfinderPage({
    required this.tracks,
    required this.total,
    required this.itemCount,
    required this.hasNext,
  });

  final List<MediaTrack> tracks;
  final int total;
  final int itemCount;
  final bool hasNext;
}

class _PathfinderResult {
  const _PathfinderResult({
    required this.tracks,
    required this.total,
    required this.complete,
  });

  final List<MediaTrack> tracks;
  final int total;
  final bool complete;
}
