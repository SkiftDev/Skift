import 'dart:convert';
import 'dart:math' as math;

import 'package:dio/dio.dart';

import '../models/media_track.dart';
import '../network/direct_soundcloud_client.dart';
import '../network/direct_ytmusic_client.dart';
import 'levyra_spotify_playlist_importer.dart';
import 'spotify_playlist_models.dart';
import 'spotify_playlist_sync_service.dart';

/// Parsed result of detecting an external playlist (or album) URL across
/// Spotify, Tidal, YouTube Music, Deezer, Apple Music, SoundCloud, or Qobuz.
class DetectedExternalPlaylistLink {
  const DetectedExternalPlaylistLink({
    required this.source,
    required this.playlistId,
    required this.canonicalUrl,
    this.isAlbum = false,
    this.requiresShortLinkResolution = false,
  });

  final PlaylistImportSource source;
  final String playlistId;
  final String canonicalUrl;
  final bool isAlbum;
  final bool requiresShortLinkResolution;
}

/// Unified zero-login playlist importer supporting:
/// - **Spotify** (delegated to [LevyraSpotifyPlaylistImporter])
/// - **Tidal** (`api.tidal.com/v1` via Skift catalog token + HTML JSON-LD fallback)
/// - **YouTube Music / YouTube** (InnerTube `browse` via [DirectYtMusicClient])
/// - **Deezer** (open `api.deezer.com` REST API + `tracks.next` pagination)
/// - **Apple Music** (public `serialized-server-data` + JSON-LD HTML parser)
/// - **SoundCloud** (`api-v2.soundcloud.com/resolve` + stub track hydration)
/// - **Qobuz** (public JSON-LD / `__NEXT_DATA__` HTML parser)
/// - **Tracklist / M3U / M3U8** (offline `#EXTM3U` & `Artist - Title` parser)
class MultiProviderPlaylistImporter {
  MultiProviderPlaylistImporter({
    Dio? dio,
    LevyraSpotifyPlaylistImporter? spotifyImporter,
    DirectYtMusicClient? ytMusicClient,
    DirectSoundCloudClient? soundCloudClient,
  })  : _dio = dio ??
            Dio(
              BaseOptions(
                connectTimeout: const Duration(seconds: 12),
                receiveTimeout: const Duration(seconds: 22),
                headers: const <String, dynamic>{
                  'User-Agent': _userAgent,
                  'Accept-Language': 'en-US,en;q=0.9',
                },
              ),
            ),
        _spotifyImporter =
            spotifyImporter ?? LevyraSpotifyPlaylistImporter(dio: dio),
        _ytMusicClient = ytMusicClient ?? DirectYtMusicClient(),
        _soundCloudClient = soundCloudClient ?? DirectSoundCloudClient();

  final Dio _dio;
  final LevyraSpotifyPlaylistImporter _spotifyImporter;
  final DirectYtMusicClient _ytMusicClient;
  final DirectSoundCloudClient _soundCloudClient;

  static const String _userAgent =
      'Mozilla/5.0 (Linux; Android 15) AppleWebKit/537.36 Chrome/126 Mobile Safari/537.36';
  static const int _maxTracks = 5000;

  static final RegExp _tidalUuidRe = RegExp(
    r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
  );
  static final RegExp _numericIdRe = RegExp(r'^\d{3,}$');
  static final RegExp _ytListIdRe = RegExp(r'^[A-Za-z0-9_-]{10,}$');
  static final RegExp _jsonLdRe = RegExp(
    r'<script[^>]*type=["\x27]application/ld\+json["\x27][^>]*>(.*?)</script>',
    dotAll: true,
    caseSensitive: false,
  );
  static final RegExp _appleServerDataRe = RegExp(
    r'<script[^>]*id=["\x27]serialized-server-data["\x27][^>]*>(.*?)</script>',
    dotAll: true,
    caseSensitive: false,
  );
  static final RegExp _nextDataRe = RegExp(
    r'<script[^>]*id=["\x27]__NEXT_DATA__["\x27][^>]*>(.*?)</script>',
    dotAll: true,
    caseSensitive: false,
  );
  static final RegExp _ogMetaRe = RegExp(
    r'<meta[^>]+(?:property|name)=["\x27]([^"\x27]+)["\x27][^>]+content=["\x27]([^"\x27]*)["\x27]',
    caseSensitive: false,
  );
  static final RegExp _ogMetaReverseRe = RegExp(
    r'<meta[^>]+content=["\x27]([^"\x27]*)["\x27][^>]+(?:property|name)=["\x27]([^"\x27]+)["\x27]',
    caseSensitive: false,
  );
  static final RegExp _isoDurRe = RegExp(
    r'^PT(?:(\d+)H)?(?:(\d+)M)?(?:(\d+(?:\.\d+)?)S)?$',
    caseSensitive: false,
  );
  static final RegExp _extInfRe = RegExp(r'^#EXTINF:\s*(-?\d+(?:\.\d+)?)\s*,(.*)$');
  static final RegExp _leadingTrackNumberRe = RegExp(r'^\s*\d{1,4}[\.\)\]]\s+');

  /// Detects a single supported playlist/album link across all providers.
  static DetectedExternalPlaylistLink? detectLink(String raw) {
    final trimmed = raw.trim().replaceAll(RegExp(r'^[<(\[]+|[>)\],.;]+$'), '');
    if (trimmed.isEmpty) return null;

    // 1. Spotify (URL, URI, short link, or raw 22-char Spotify ID)
    final sp = LevyraSpotifyPlaylistImporter.detectPlaylistLink(trimmed);
    if (sp != null) {
      return DetectedExternalPlaylistLink(
        source: PlaylistImportSource.spotify,
        playlistId: sp.playlistId,
        canonicalUrl: sp.canonicalUrl,
        requiresShortLinkResolution: sp.requiresShortLinkResolution,
      );
    }

    // Raw Tidal playlist UUID
    if (_tidalUuidRe.hasMatch(trimmed)) {
      return DetectedExternalPlaylistLink(
        source: PlaylistImportSource.tidal,
        playlistId: trimmed,
        canonicalUrl: 'https://tidal.com/browse/playlist/$trimmed',
      );
    }

    final uri = Uri.tryParse(trimmed);
    if (uri == null || !uri.hasAuthority) return null;
    final host = uri.host.toLowerCase();
    final segs =
        uri.pathSegments.where((s) => s.isNotEmpty).toList(growable: false);

    // 2. Tidal
    if (host == 'tidal.com' ||
        host == 'www.tidal.com' ||
        host == 'listen.tidal.com' ||
        host == 'offer.tidal.com') {
      final plIdx = segs.indexOf('playlist');
      if (plIdx >= 0 && plIdx + 1 < segs.length) {
        final id = segs[plIdx + 1].trim();
        if (_tidalUuidRe.hasMatch(id) || id.length >= 8) {
          return DetectedExternalPlaylistLink(
            source: PlaylistImportSource.tidal,
            playlistId: id,
            canonicalUrl: 'https://tidal.com/browse/playlist/$id',
          );
        }
      }
      final albIdx = segs.indexOf('album');
      if (albIdx >= 0 && albIdx + 1 < segs.length) {
        final id = segs[albIdx + 1].trim();
        if (_numericIdRe.hasMatch(id)) {
          return DetectedExternalPlaylistLink(
            source: PlaylistImportSource.tidal,
            playlistId: id,
            canonicalUrl: 'https://tidal.com/browse/album/$id',
            isAlbum: true,
          );
        }
      }
      return null;
    }

    // 3. YouTube Music & YouTube playlists
    if (host == 'music.youtube.com' ||
        host == 'youtube.com' ||
        host == 'www.youtube.com' ||
        host == 'm.youtube.com' ||
        host == 'youtu.be') {
      final listParam = (uri.queryParameters['list'] ?? '').trim();
      if (_ytListIdRe.hasMatch(listParam)) {
        return DetectedExternalPlaylistLink(
          source: PlaylistImportSource.youtubeMusic,
          playlistId: listParam,
          canonicalUrl: 'https://music.youtube.com/playlist?list=$listParam',
        );
      }
      final browseIdx = segs.indexOf('browse');
      if (browseIdx >= 0 && browseIdx + 1 < segs.length) {
        final bid = segs[browseIdx + 1].trim();
        if (bid.startsWith('VL') || bid.startsWith('MPREb_')) {
          return DetectedExternalPlaylistLink(
            source: PlaylistImportSource.youtubeMusic,
            playlistId: bid,
            canonicalUrl: 'https://music.youtube.com/browse/$bid',
            isAlbum: bid.startsWith('MPREb_'),
          );
        }
      }
      return null;
    }

    // 4. Deezer (standard URLs + short links)
    if (host == 'deezer.page.link' || host == 'link.deezer.com') {
      if (segs.isNotEmpty) {
        return DetectedExternalPlaylistLink(
          source: PlaylistImportSource.deezer,
          playlistId: '',
          canonicalUrl: uri.replace(scheme: 'https').toString(),
          requiresShortLinkResolution: true,
        );
      }
      return null;
    }
    if (host == 'deezer.com' || host == 'www.deezer.com') {
      final plIdx = segs.indexOf('playlist');
      if (plIdx >= 0 && plIdx + 1 < segs.length) {
        final id = segs[plIdx + 1].trim();
        if (_numericIdRe.hasMatch(id)) {
          return DetectedExternalPlaylistLink(
            source: PlaylistImportSource.deezer,
            playlistId: id,
            canonicalUrl: 'https://www.deezer.com/playlist/$id',
          );
        }
      }
      final albIdx = segs.indexOf('album');
      if (albIdx >= 0 && albIdx + 1 < segs.length) {
        final id = segs[albIdx + 1].trim();
        if (_numericIdRe.hasMatch(id)) {
          return DetectedExternalPlaylistLink(
            source: PlaylistImportSource.deezer,
            playlistId: id,
            canonicalUrl: 'https://www.deezer.com/album/$id',
            isAlbum: true,
          );
        }
      }
      return null;
    }

    // 5. Apple Music
    if (host == 'music.apple.com' || host == 'embed.music.apple.com') {
      final plIdx = segs.indexOf('playlist');
      if (plIdx >= 0 && plIdx + 1 < segs.length) {
        final id = segs.last.trim();
        if (id.isNotEmpty) {
          return DetectedExternalPlaylistLink(
            source: PlaylistImportSource.appleMusic,
            playlistId: id,
            canonicalUrl: uri
                .replace(
                  scheme: 'https',
                  host: 'music.apple.com',
                  queryParameters: const <String, String>{},
                )
                .toString()
                .replaceAll(RegExp(r'\?$'), ''),
          );
        }
      }
      final albIdx = segs.indexOf('album');
      if (albIdx >= 0 && albIdx + 1 < segs.length) {
        final id = segs.last.trim();
        if (id.isNotEmpty) {
          return DetectedExternalPlaylistLink(
            source: PlaylistImportSource.appleMusic,
            playlistId: id,
            canonicalUrl: uri
                .replace(
                  scheme: 'https',
                  host: 'music.apple.com',
                  queryParameters: const <String, String>{},
                )
                .toString()
                .replaceAll(RegExp(r'\?$'), ''),
            isAlbum: true,
          );
        }
      }
      return null;
    }

    // 6. SoundCloud sets / playlists + short links
    if (host == 'on.soundcloud.com') {
      if (segs.isNotEmpty) {
        return DetectedExternalPlaylistLink(
          source: PlaylistImportSource.soundcloud,
          playlistId: segs.first,
          canonicalUrl: uri.replace(scheme: 'https').toString(),
          requiresShortLinkResolution: true,
        );
      }
      return null;
    }
    if (host == 'soundcloud.com' ||
        host == 'www.soundcloud.com' ||
        host == 'm.soundcloud.com') {
      final setsIdx = segs.indexOf('sets');
      if (setsIdx >= 1 && setsIdx + 1 < segs.length) {
        final user = segs[setsIdx - 1];
        final slug = segs[setsIdx + 1];
        return DetectedExternalPlaylistLink(
          source: PlaylistImportSource.soundcloud,
          playlistId: '$user/$slug',
          canonicalUrl: 'https://soundcloud.com/$user/sets/$slug',
        );
      }
      return null;
    }

    // 7. Qobuz playlists / albums
    if (host == 'open.qobuz.com' ||
        host == 'play.qobuz.com' ||
        host == 'www.qobuz.com' ||
        host == 'qobuz.com') {
      final plIdx = segs.indexOf('playlist');
      if (plIdx >= 0 && plIdx + 1 < segs.length) {
        final id = segs[plIdx + 1].trim();
        if (id.isNotEmpty) {
          return DetectedExternalPlaylistLink(
            source: PlaylistImportSource.qobuz,
            playlistId: id,
            canonicalUrl: uri.replace(scheme: 'https').toString(),
          );
        }
      }
      final albIdx = segs.indexOf('album');
      if (albIdx >= 0 && albIdx + 1 < segs.length) {
        final id = segs.last.trim();
        if (id.isNotEmpty) {
          return DetectedExternalPlaylistLink(
            source: PlaylistImportSource.qobuz,
            playlistId: id,
            canonicalUrl: uri.replace(scheme: 'https').toString(),
            isAlbum: true,
          );
        }
      }
      return null;
    }

    return null;
  }

  /// Extracts all distinct supported playlist links from free-form pasted text.
  static List<DetectedExternalPlaylistLink> extractAllLinks(String raw) {
    final tokens = raw
        .split(RegExp(r'[\s,]+'))
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty);
    final seen = <String>{};
    final results = <DetectedExternalPlaylistLink>[];
    for (final token in tokens) {
      final detected = detectLink(token);
      if (detected == null) continue;
      final key =
          '${detected.source.id}:${detected.playlistId.isNotEmpty ? detected.playlistId : detected.canonicalUrl}';
      if (seen.add(key)) {
        results.add(detected);
      }
    }
    return results;
  }

  /// Checks whether [raw] looks like an M3U/M3U8 file or plain-text tracklist
  /// (`Artist - Title` lines) rather than URLs.
  static bool looksLikeTracklist(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return false;
    if (trimmed.startsWith('#EXTM3U') || trimmed.contains('#EXTINF:')) {
      return true;
    }
    if (extractAllLinks(trimmed).isNotEmpty) return false;
    final lines = trimmed
        .split(RegExp(r'\r?\n'))
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty && !l.startsWith('#'))
        .toList();
    if (lines.isEmpty) return false;
    var songLikeCount = 0;
    for (final line in lines) {
      if (line.contains(' - ') ||
          line.contains(' – ') ||
          line.contains(' — ') ||
          line.contains(' | ')) {
        songLikeCount++;
      }
    }
    return songLikeCount >= 1 && (lines.length >= 2 || songLikeCount == 1);
  }

  /// Imports a single detected external playlist link.
  Future<SpotifySyncedPlaylist> importDetectedLink(
    DetectedExternalPlaylistLink link,
  ) async {
    switch (link.source) {
      case PlaylistImportSource.spotify:
        final pl = await _spotifyImporter.importPlaylist(link.canonicalUrl);
        return SpotifySyncedPlaylist(
          id: pl.id,
          name: pl.name,
          description: pl.description,
          imageUrl: pl.imageUrl,
          ownerName: pl.ownerName,
          totalTracks: pl.totalTracks,
          isPublic: pl.isPublic,
          isCollaborative: pl.isCollaborative,
          isLikedSongsCollection: pl.isLikedSongsCollection,
          snapshotId: pl.snapshotId,
          source: PlaylistImportSource.spotify,
          sourceUrl: link.canonicalUrl,
          tracks: pl.tracks,
        );
      case PlaylistImportSource.tidal:
        return _importTidal(link);
      case PlaylistImportSource.youtubeMusic:
        return _importYouTubeMusic(link);
      case PlaylistImportSource.deezer:
        return _importDeezer(link);
      case PlaylistImportSource.appleMusic:
        return _importAppleMusic(link);
      case PlaylistImportSource.soundcloud:
        return _importSoundCloud(link);
      case PlaylistImportSource.qobuz:
        return _importQobuz(link);
      case PlaylistImportSource.tracklist:
        throw const SpotifySyncException(
          'Use importTracklistText for pasted tracklists or M3U content.',
          code: 'invalid_source',
        );
    }
  }

  /// Imports a playlist directly from an M3U/M3U8 export or plain-text
  /// `Artist - Title` list (completely offline parsing).
  SpotifySyncedPlaylist importTracklistText(
    String raw, {
    String? customTitle,
  }) {
    final parsed = parseTracklistText(raw, customTitle: customTitle);
    if (parsed.tracks.isEmpty) {
      throw const SpotifySyncException(
        'No tracks found. Paste lines like "Artist - Song Title" or an #EXTM3U playlist.',
        code: 'empty_tracklist',
      );
    }
    return parsed;
  }

  // ---------------------------------------------------------------------------
  // Provider 1: Tidal (api.tidal.com/v1 + public HTML JSON-LD fallback)
  // ---------------------------------------------------------------------------

  Future<SpotifySyncedPlaylist> _importTidal(
    DetectedExternalPlaylistLink link,
  ) async {
    final token = await _fetchTidalCatalogToken();
    if (token != null) {
      final apiResult = await _fetchTidalViaApi(link, token: token);
      if (apiResult != null && apiResult.tracks.isNotEmpty) {
        return apiResult;
      }
    }

    // Fallback: public Tidal browse page HTML (JSON-LD / OpenGraph)
    try {
      final res = await _dio.get<String>(
        link.canonicalUrl,
        options: Options(
          responseType: ResponseType.plain,
          headers: const <String, dynamic>{
            'Accept': 'text/html,application/xhtml+xml',
          },
        ),
      );
      final html = res.data ?? '';
      if (html.isNotEmpty) {
        final parsed = parseTidalHtml(
          html,
          playlistId: link.playlistId,
          sourceUrl: link.canonicalUrl,
        );
        if (parsed != null && parsed.tracks.isNotEmpty) {
          return parsed;
        }
      }
    } catch (_) {}

    throw const SpotifySyncException(
      'Could not read that Tidal playlist. Make sure the playlist is public and try again.',
      code: 'tidal_import_failed',
    );
  }

  Future<String?> _fetchTidalCatalogToken() async {
    try {
      final res = await _dio.get<dynamic>(
        'https://auth.odskyler.workers.dev/token',
        options: Options(headers: const {'Accept': 'application/json'}),
      );
      if ((res.statusCode ?? 0) != 200) return null;
      final map = _asMap(res.data);
      final token = (map?['access_token'] ?? '').toString().trim();
      return token.length >= 16 ? token : null;
    } catch (_) {
      return null;
    }
  }

  Future<SpotifySyncedPlaylist?> _fetchTidalViaApi(
    DetectedExternalPlaylistLink link, {
    required String token,
  }) async {
    final resourceType = link.isAlbum ? 'albums' : 'playlists';
    final base = 'https://api.tidal.com/v1/$resourceType/${link.playlistId}';
    final headers = <String, dynamic>{
      'Accept': 'application/json',
      'Authorization': 'Bearer $token',
    };

    try {
      final metaRes = await _dio.get<dynamic>(
        base,
        queryParameters: const {'countryCode': 'US'},
        options: Options(headers: headers),
      );
      if ((metaRes.statusCode ?? 0) != 200) return null;
      final meta = _asMap(metaRes.data);
      if (meta == null) return null;

      final title = (meta['title'] ?? '').toString().trim();
      final description = (meta['description'] ?? '').toString().trim();
      final creator = _asMap(meta['creator']);
      final artistObj = _asMap(meta['artist']);
      final owner = _firstNonEmpty([
        creator?['name'],
        artistObj?['name'],
        if (meta['type']?.toString().toUpperCase() == 'EDITORIAL') 'TIDAL',
      ]);
      final coverUuid = _firstNonEmpty([
        meta['squareImage'],
        meta['image'],
        meta['cover'],
      ]);
      final artworkUrl = _tidalImageUrl(coverUuid);

      final tracks = <MediaTrack>[];
      final seenIds = <String>{};
      var offset = 0;
      const pageSize = 100;
      var total = _toInt(meta['numberOfTracks']);

      while (tracks.length < _maxTracks) {
        final itemsRes = await _dio.get<dynamic>(
          '$base/items',
          queryParameters: <String, dynamic>{
            'countryCode': 'US',
            'limit': pageSize,
            'offset': offset,
          },
          options: Options(headers: headers),
        );
        if ((itemsRes.statusCode ?? 0) != 200) break;
        final itemsJson = _asMap(itemsRes.data);
        final rawItems = itemsJson?['items'];
        if (rawItems is! List || rawItems.isEmpty) break;
        final reportedTotal = _toInt(itemsJson?['totalNumberOfItems']);
        if (reportedTotal > total) total = reportedTotal;

        for (final entry in rawItems) {
          final parsed = parseTidalTrackItem(
            entry,
            fallbackAlbum: link.isAlbum ? title : '',
            fallbackArtwork: artworkUrl,
          );
          if (parsed == null || !seenIds.add(parsed.id)) continue;
          tracks.add(parsed);
          if (tracks.length >= _maxTracks) break;
        }

        offset += rawItems.length;
        if (rawItems.length < pageSize) break;
        if (total > 0 && offset >= total) break;
      }

      if (tracks.isEmpty) return null;
      return SpotifySyncedPlaylist(
        id: 'tidal_${link.playlistId}',
        name: title.isNotEmpty ? title : 'Tidal Playlist',
        description: description,
        imageUrl: artworkUrl.isNotEmpty ? artworkUrl : tracks.first.artworkUrl,
        ownerName: owner,
        totalTracks: math.max(total, tracks.length),
        isPublic: true,
        source: PlaylistImportSource.tidal,
        sourceUrl: link.canonicalUrl,
        tracks: List<MediaTrack>.unmodifiable(tracks),
      );
    } catch (_) {
      return null;
    }
  }

  /// Parses a single Tidal `/items` track wrapper (`{item: {...}}` or direct track map).
  static MediaTrack? parseTidalTrackItem(
    dynamic raw, {
    String fallbackAlbum = '',
    String fallbackArtwork = '',
  }) {
    final wrapper = _asMap(raw);
    if (wrapper == null) return null;
    final item = _asMap(wrapper['item']) ?? wrapper;
    final id = (item['id'] ?? '').toString().trim();
    var title = (item['title'] ?? '').toString().trim();
    if (title.isEmpty) return null;
    final version = (item['version'] ?? '').toString().trim();
    if (version.isNotEmpty &&
        !title.toLowerCase().contains(version.toLowerCase())) {
      title = '$title ($version)';
    }

    final artists = <String>[];
    if (item['artists'] is List) {
      for (final a in item['artists'] as List) {
        final name = (_asMap(a)?['name'] ?? '').toString().trim();
        if (name.isNotEmpty && !artists.contains(name)) artists.add(name);
      }
    }
    if (artists.isEmpty) {
      final single = (_asMap(item['artist'])?['name'] ?? '').toString().trim();
      if (single.isNotEmpty) artists.add(single);
    }

    final album = _asMap(item['album']);
    final albumName = _firstNonEmpty([album?['title'], fallbackAlbum]);
    final coverUrl = _tidalImageUrl((album?['cover'] ?? '').toString().trim());
    final durationSec = _toInt(item['duration']);

    final stableId = id.isNotEmpty
        ? 'td_$id'
        : 'td_${_slugHash('$title|${artists.join(',')}')}';
    return MediaTrack(
      id: stableId,
      title: title,
      artist: artists.isNotEmpty ? artists.join(', ') : 'Unknown Artist',
      album: albumName,
      provider: TrackProvider.ytmusic,
      durationSec: durationSec,
      artworkUrl: coverUrl.isNotEmpty ? coverUrl : fallbackArtwork,
      isLosslessAvailable: true,
      accentSeed: stableId.hashCode.abs(),
    );
  }

  /// Parses public Tidal browse HTML (`application/ld+json` + OpenGraph fallback).
  static SpotifySyncedPlaylist? parseTidalHtml(
    String html, {
    required String playlistId,
    required String sourceUrl,
  }) {
    return _parseJsonLdPlaylistHtml(
      html,
      source: PlaylistImportSource.tidal,
      idPrefix: 'td',
      playlistKey: 'tidal_$playlistId',
      fallbackTitle: 'Tidal Playlist',
      sourceUrl: sourceUrl,
      markLosslessHint: true,
    );
  }

  static String _tidalImageUrl(String uuid) {
    final clean = uuid.trim();
    if (clean.isEmpty) return '';
    if (clean.startsWith('http://') || clean.startsWith('https://')) {
      return clean;
    }
    final path = clean.replaceAll('-', '/');
    return 'https://resources.tidal.com/images/$path/640x640.jpg';
  }

  // ---------------------------------------------------------------------------
  // Provider 2: YouTube Music / YouTube Playlists
  // ---------------------------------------------------------------------------

  Future<SpotifySyncedPlaylist> _importYouTubeMusic(
    DetectedExternalPlaylistLink link,
  ) async {
    final bundle = await _ytMusicClient.fetchPlaylistImportBundle(
      link.playlistId,
      limit: _maxTracks,
    );
    if (bundle == null || bundle.tracks.isEmpty) {
      throw const SpotifySyncException(
        'Could not load tracks from that YouTube Music playlist. Make sure it is public or unlisted.',
        code: 'ytm_import_failed',
      );
    }

    return SpotifySyncedPlaylist(
      id: 'ytm_${link.playlistId}',
      name: bundle.title,
      description: bundle.description,
      imageUrl: bundle.artworkUrl,
      ownerName: bundle.owner,
      totalTracks: bundle.tracks.length,
      isPublic: true,
      source: PlaylistImportSource.youtubeMusic,
      sourceUrl: link.canonicalUrl,
      tracks: bundle.tracks,
    );
  }

  // ---------------------------------------------------------------------------
  // Provider 3: Deezer Public REST API (api.deezer.com)
  // ---------------------------------------------------------------------------

  Future<SpotifySyncedPlaylist> _importDeezer(
    DetectedExternalPlaylistLink link,
  ) async {
    var effective = link;
    if (link.requiresShortLinkResolution) {
      final resolvedUrl = await _resolveRedirectUrl(link.canonicalUrl);
      final redetected = resolvedUrl != null ? detectLink(resolvedUrl) : null;
      if (redetected == null ||
          redetected.source != PlaylistImportSource.deezer ||
          redetected.playlistId.isEmpty) {
        throw const SpotifySyncException(
          'Could not resolve that Deezer short link.',
          code: 'deezer_short_link_failed',
        );
      }
      effective = redetected;
    }

    final endpoint = effective.isAlbum
        ? 'https://api.deezer.com/album/${effective.playlistId}'
        : 'https://api.deezer.com/playlist/${effective.playlistId}';
    try {
      final res = await _dio.get<dynamic>(
        endpoint,
        options: Options(headers: const {'Accept': 'application/json'}),
      );
      if ((res.statusCode ?? 0) != 200) {
        throw const SpotifySyncException(
          'Could not load that Deezer playlist.',
          code: 'deezer_http_error',
        );
      }
      final payload = _asMap(res.data);
      if (payload == null || payload['error'] != null) {
        throw const SpotifySyncException(
          'That Deezer playlist is private or unavailable.',
          code: 'deezer_unavailable',
        );
      }

      final basePlaylist = parseDeezerPayload(
        payload,
        isAlbum: effective.isAlbum,
        sourceUrl: effective.canonicalUrl,
      );

      final tracks = List<MediaTrack>.from(basePlaylist.tracks);
      final seen = <String>{for (final t in tracks) t.id};
      var nextUrl =
          (_asMap(payload['tracks'])?['next'] ?? '').toString().trim();
      var page = 0;
      while (nextUrl.startsWith('https://') &&
          tracks.length < _maxTracks &&
          page < 10) {
        page++;
        final nextRes = await _dio.get<dynamic>(
          nextUrl,
          options: Options(headers: const {'Accept': 'application/json'}),
        );
        if ((nextRes.statusCode ?? 0) != 200) break;
        final nextJson = _asMap(nextRes.data);
        final pageTracks = _parseDeezerTrackList(
          nextJson?['data'],
          fallbackAlbum: effective.isAlbum ? basePlaylist.name : '',
          fallbackArtwork: basePlaylist.imageUrl,
        );
        if (pageTracks.isEmpty) break;
        for (final t in pageTracks) {
          if (seen.add(t.id)) {
            tracks.add(t);
            if (tracks.length >= _maxTracks) break;
          }
        }
        nextUrl = (nextJson?['next'] ?? '').toString().trim();
      }

      if (tracks.isEmpty) {
        throw const SpotifySyncException(
          'That Deezer playlist has no playable tracks.',
          code: 'deezer_empty',
        );
      }

      return SpotifySyncedPlaylist(
        id: basePlaylist.id,
        name: basePlaylist.name,
        description: basePlaylist.description,
        imageUrl: basePlaylist.imageUrl.isNotEmpty
            ? basePlaylist.imageUrl
            : tracks.first.artworkUrl,
        ownerName: basePlaylist.ownerName,
        totalTracks: math.max(basePlaylist.totalTracks, tracks.length),
        isPublic: true,
        source: PlaylistImportSource.deezer,
        sourceUrl: effective.canonicalUrl,
        tracks: List<MediaTrack>.unmodifiable(tracks),
      );
    } on SpotifySyncException {
      rethrow;
    } catch (e) {
      throw SpotifySyncException(
        'Deezer import failed: $e',
        code: 'deezer_import_failed',
      );
    }
  }

  /// Parses a Deezer `/playlist/<id>` or `/album/<id>` JSON payload.
  static SpotifySyncedPlaylist parseDeezerPayload(
    Map<String, dynamic> json, {
    bool isAlbum = false,
    String sourceUrl = '',
  }) {
    final id = (json['id'] ?? '').toString().trim();
    final title = (json['title'] ?? '').toString().trim();
    final description = (json['description'] ?? '').toString().trim();
    final owner = _firstNonEmpty([
      _asMap(json['creator'])?['name'],
      _asMap(json['artist'])?['name'],
    ]);
    final artwork = _firstNonEmpty([
      json['picture_xl'],
      json['picture_big'],
      json['cover_xl'],
      json['cover_big'],
      json['picture_medium'],
      json['cover_medium'],
    ]);
    final total = _toInt(json['nb_tracks']);
    final tracks = _parseDeezerTrackList(
      _asMap(json['tracks'])?['data'],
      fallbackAlbum: isAlbum ? title : '',
      fallbackArtwork: artwork,
    );

    return SpotifySyncedPlaylist(
      id: 'dz_${id.isNotEmpty ? id : _slugHash(title)}',
      name: title.isNotEmpty ? title : 'Deezer Playlist',
      description: description,
      imageUrl: artwork,
      ownerName: owner,
      totalTracks: math.max(total, tracks.length),
      isPublic: true,
      source: PlaylistImportSource.deezer,
      sourceUrl: sourceUrl,
      tracks: List<MediaTrack>.unmodifiable(tracks),
    );
  }

  static List<MediaTrack> _parseDeezerTrackList(
    dynamic rawData, {
    String fallbackAlbum = '',
    String fallbackArtwork = '',
  }) {
    if (rawData is! List) return const <MediaTrack>[];
    final out = <MediaTrack>[];
    for (final item in rawData) {
      final map = _asMap(item);
      if (map == null) continue;
      final title = (map['title'] ?? map['title_short'] ?? '').toString().trim();
      if (title.isEmpty) continue;
      final id = (map['id'] ?? '').toString().trim();
      final artist = (_asMap(map['artist'])?['name'] ?? '').toString().trim();
      final albumMap = _asMap(map['album']);
      final albumName = _firstNonEmpty([albumMap?['title'], fallbackAlbum]);
      final cover = _firstNonEmpty([
        albumMap?['cover_big'],
        albumMap?['cover_xl'],
        albumMap?['cover_medium'],
        fallbackArtwork,
      ]);
      final durationSec = _toInt(map['duration']);
      final stableId =
          id.isNotEmpty ? 'dz_$id' : 'dz_${_slugHash('$title|$artist')}';
      out.add(
        MediaTrack(
          id: stableId,
          title: title,
          artist: artist.isNotEmpty ? artist : 'Unknown Artist',
          album: albumName,
          provider: TrackProvider.ytmusic,
          durationSec: durationSec,
          artworkUrl: cover,
          accentSeed: stableId.hashCode.abs(),
        ),
      );
    }
    return out;
  }

  // ---------------------------------------------------------------------------
  // Provider 4: Apple Music (serialized-server-data + JSON-LD)
  // ---------------------------------------------------------------------------

  Future<SpotifySyncedPlaylist> _importAppleMusic(
    DetectedExternalPlaylistLink link,
  ) async {
    try {
      final res = await _dio.get<String>(
        link.canonicalUrl,
        options: Options(
          responseType: ResponseType.plain,
          headers: const <String, dynamic>{
            'Accept': 'text/html,application/xhtml+xml',
          },
        ),
      );
      final html = res.data ?? '';
      if (html.isEmpty) {
        throw const SpotifySyncException(
          'Apple Music returned an empty page.',
          code: 'apple_empty_html',
        );
      }
      final parsed = parseAppleMusicHtml(
        html,
        playlistId: link.playlistId,
        sourceUrl: link.canonicalUrl,
      );
      if (parsed == null || parsed.tracks.isEmpty) {
        throw const SpotifySyncException(
          'Could not read tracks from that Apple Music link. Make sure the playlist is public.',
          code: 'apple_empty_tracks',
        );
      }
      return parsed;
    } on SpotifySyncException {
      rethrow;
    } catch (e) {
      throw SpotifySyncException(
        'Apple Music import failed: $e',
        code: 'apple_import_failed',
      );
    }
  }

  /// Parses public Apple Music playlist/album HTML (`serialized-server-data`
  /// first, falling back to `application/ld+json`).
  static SpotifySyncedPlaylist? parseAppleMusicHtml(
    String html, {
    required String playlistId,
    required String sourceUrl,
  }) {
    final og = _extractOpenGraph(html);
    var title = '';
    var owner = '';
    var description = '';
    var artworkUrl = og['og:image'] ?? '';
    final tracks = <MediaTrack>[];
    final seen = <String>{};

    // Strategy A: Apple Music SSR `serialized-server-data` JSON
    final ssrMatch = _appleServerDataRe.firstMatch(html);
    if (ssrMatch != null) {
      final rawJson = _decodeHtmlEntities(ssrMatch.group(1) ?? '');
      try {
        final decoded = jsonDecode(rawJson);
        final headerCandidates = <Map<String, dynamic>>[];
        _collectMapsWhere(
          decoded,
          (m) =>
              m['itemKind'] == 'trackLockup' ||
              m['type'] == 'songs' ||
              m['type'] == 'music-videos',
          headerCandidates,
          limit: _maxTracks,
        );

        // Extract playlist header metadata if present
        final metaMaps = <Map<String, dynamic>>[];
        _collectMapsWhere(
          decoded,
          (m) =>
              m['title'] is String &&
              (m['curatorName'] is String ||
                  m['subtitleLinks'] is List ||
                  m['artwork'] is Map),
          metaMaps,
          limit: 6,
        );
        for (final m in metaMaps) {
          if (title.isEmpty) title = (m['title'] ?? '').toString().trim();
          if (owner.isEmpty) {
            owner = (m['curatorName'] ?? '').toString().trim();
            if (owner.isEmpty && m['subtitleLinks'] is List) {
              final firstSub = _asMap((m['subtitleLinks'] as List).firstOrNull);
              owner = (firstSub?['title'] ?? '').toString().trim();
            }
          }
          if (artworkUrl.isEmpty) {
            final art = _asMap(m['artwork']);
            final artDict = _asMap(art?['dictionary']);
            artworkUrl = _formatAppleArtworkUrl(
              (artDict?['url'] ?? art?['url'])?.toString(),
            );
          }
        }

        for (final item in headerCandidates) {
          final attrs = _asMap(item['attributes']) ?? item;
          final trackTitle =
              (attrs['title'] ?? attrs['name'] ?? '').toString().trim();
          if (trackTitle.isEmpty) continue;
          var artist = (attrs['artistName'] ?? '').toString().trim();
          if (artist.isEmpty && attrs['subtitleLinks'] is List) {
            final names = <String>[];
            for (final sub in attrs['subtitleLinks'] as List) {
              final n = (_asMap(sub)?['title'] ?? '').toString().trim();
              if (n.isNotEmpty) names.add(n);
            }
            artist = names.join(', ');
          }
          final album = _firstNonEmpty([
            attrs['albumName'],
            attrs['tertiaryTitle'],
          ]);
          final durMs = _toInt(attrs['duration'] ?? attrs['durationInMillis']);
          final durationSec = durMs > 1000 ? (durMs / 1000).round() : durMs;
          final artMap = _asMap(attrs['artwork']);
          final artDict = _asMap(artMap?['dictionary']);
          final artUrl = _formatAppleArtworkUrl(
            (artDict?['url'] ?? artMap?['url'])?.toString(),
          );
          final rawId = (item['id'] ?? attrs['playParams']?['id'] ?? '')
              .toString()
              .trim();
          final stableId = rawId.isNotEmpty
              ? 'am_$rawId'
              : 'am_${_slugHash('$trackTitle|$artist')}';
          if (!seen.add(stableId)) continue;
          tracks.add(
            MediaTrack(
              id: stableId,
              title: trackTitle,
              artist: artist.isNotEmpty ? artist : 'Unknown Artist',
              album: album,
              provider: TrackProvider.ytmusic,
              durationSec: durationSec,
              artworkUrl: artUrl.isNotEmpty ? artUrl : artworkUrl,
              accentSeed: stableId.hashCode.abs(),
            ),
          );
        }
      } catch (_) {}
    }

    // Strategy B: JSON-LD MusicPlaylist / MusicAlbum fallback
    final ldResult = _parseJsonLdPlaylistHtml(
      html,
      source: PlaylistImportSource.appleMusic,
      idPrefix: 'am',
      playlistKey: 'am_$playlistId',
      fallbackTitle: 'Apple Music Playlist',
      sourceUrl: sourceUrl,
    );
    if (tracks.isEmpty && ldResult != null && ldResult.tracks.isNotEmpty) {
      return ldResult;
    }

    if (tracks.isEmpty) return null;

    if (title.isEmpty) {
      title = ldResult?.name ?? _cleanOgTitle(og['og:title'] ?? '');
    }
    if (owner.isEmpty) {
      owner = ldResult?.ownerName ?? '';
    }
    if (description.isEmpty) {
      description = ldResult?.description ?? (og['og:description'] ?? '');
    }

    return SpotifySyncedPlaylist(
      id: 'am_$playlistId',
      name: title.isNotEmpty ? title : 'Apple Music Playlist',
      description: description,
      imageUrl: artworkUrl.isNotEmpty ? artworkUrl : tracks.first.artworkUrl,
      ownerName: owner,
      totalTracks: tracks.length,
      isPublic: true,
      source: PlaylistImportSource.appleMusic,
      sourceUrl: sourceUrl,
      tracks: List<MediaTrack>.unmodifiable(tracks),
    );
  }

  static String _formatAppleArtworkUrl(String? template) {
    final raw = (template ?? '').trim();
    if (raw.isEmpty) return '';
    return raw
        .replaceAll('{w}', '600')
        .replaceAll('{h}', '600')
        .replaceAll('{f}', 'jpg')
        .replaceAll('{c}', 'bb');
  }

  // ---------------------------------------------------------------------------
  // Provider 5: SoundCloud Sets / Playlists
  // ---------------------------------------------------------------------------

  Future<SpotifySyncedPlaylist> _importSoundCloud(
    DetectedExternalPlaylistLink link,
  ) async {
    var targetUrl = link.canonicalUrl;
    if (link.requiresShortLinkResolution) {
      final resolved = await _resolveRedirectUrl(targetUrl);
      if (resolved != null && resolved.startsWith('http')) {
        targetUrl = resolved;
      }
    }

    final clientId = await _soundCloudClient.getClientId();
    if (clientId == null || clientId.isEmpty) {
      throw const SpotifySyncException(
        'Could not initialize SoundCloud access right now. Try again in a moment.',
        code: 'sc_client_id_failed',
      );
    }

    try {
      final res = await _dio.get<dynamic>(
        'https://api-v2.soundcloud.com/resolve',
        queryParameters: <String, dynamic>{
          'url': targetUrl,
          'client_id': clientId,
        },
        options: Options(headers: const {'Accept': 'application/json'}),
      );
      if ((res.statusCode ?? 0) != 200) {
        throw const SpotifySyncException(
          'Could not resolve that SoundCloud playlist.',
          code: 'sc_resolve_failed',
        );
      }
      final payload = _asMap(res.data);
      if (payload == null) {
        throw const SpotifySyncException(
          'Invalid response from SoundCloud.',
          code: 'sc_invalid_payload',
        );
      }

      final rawTracks = payload['tracks'];
      final hydratedTracks = <Map<String, dynamic>>[];
      final stubIds = <int>[];

      if (rawTracks is List) {
        for (final entry in rawTracks) {
          final m = _asMap(entry);
          if (m == null) continue;
          final title = (m['title'] ?? '').toString().trim();
          final id = _toInt(m['id']);
          if (title.isNotEmpty && id > 0) {
            hydratedTracks.add(m);
          } else if (id > 0) {
            stubIds.add(id);
          }
        }
      }

      // Hydrate SoundCloud stub track IDs in chunks of 50
      for (var i = 0; i < stubIds.length && hydratedTracks.length < _maxTracks; i += 50) {
        final chunk = stubIds.sublist(i, math.min(i + 50, stubIds.length));
        try {
          final batchRes = await _dio.get<dynamic>(
            'https://api-v2.soundcloud.com/tracks',
            queryParameters: <String, dynamic>{
              'ids': chunk.join(','),
              'client_id': clientId,
            },
            options: Options(headers: const {'Accept': 'application/json'}),
          );
          if ((batchRes.statusCode ?? 0) == 200 && batchRes.data is List) {
            for (final item in batchRes.data as List) {
              final m = _asMap(item);
              if (m != null) hydratedTracks.add(m);
            }
          }
        } catch (_) {}
      }

      final parsed = parseSoundCloudPlaylistPayload(
        payload,
        hydratedTracks: hydratedTracks,
        sourceUrl: targetUrl,
      );
      if (parsed.tracks.isEmpty) {
        throw const SpotifySyncException(
          'That SoundCloud playlist has no public tracks.',
          code: 'sc_empty',
        );
      }
      return parsed;
    } on SpotifySyncException {
      rethrow;
    } catch (e) {
      throw SpotifySyncException(
        'SoundCloud import failed: $e',
        code: 'sc_import_failed',
      );
    }
  }

  /// Parses a SoundCloud `resolve` playlist payload + optional hydrated tracks.
  static SpotifySyncedPlaylist parseSoundCloudPlaylistPayload(
    Map<String, dynamic> payload, {
    List<Map<String, dynamic>>? hydratedTracks,
    String sourceUrl = '',
  }) {
    final id = (payload['id'] ?? '').toString().trim();
    final title = (payload['title'] ?? '').toString().trim();
    final description = (payload['description'] ?? '').toString().trim();
    final user = _asMap(payload['user']);
    final owner = (user?['username'] ?? user?['full_name'] ?? '').toString().trim();
    final artwork = _upgradeSoundCloudArt(
      _firstNonEmpty([payload['artwork_url'], user?['avatar_url']]),
    );

    final trackMaps = hydratedTracks ??
        (payload['tracks'] is List
            ? (payload['tracks'] as List)
                .map(_asMap)
                .whereType<Map<String, dynamic>>()
                .toList()
            : const <Map<String, dynamic>>[]);

    final tracks = <MediaTrack>[];
    final seen = <String>{};
    for (final m in trackMaps) {
      final scId = _toInt(m['id']);
      final trackTitle = (m['title'] ?? '').toString().trim();
      if (trackTitle.isEmpty) continue;
      final trackUser = _asMap(m['user']);
      final artist = (trackUser?['username'] ??
              trackUser?['full_name'] ??
              owner)
          .toString()
          .trim();
      final durMs = _toInt(m['duration'] ?? m['full_duration']);
      final art = _upgradeSoundCloudArt(
        _firstNonEmpty([m['artwork_url'], trackUser?['avatar_url'], artwork]),
      );
      final stableId =
          scId > 0 ? 'sc_$scId' : 'sc_${_slugHash('$trackTitle|$artist')}';
      if (!seen.add(stableId)) continue;
      tracks.add(
        MediaTrack(
          id: stableId,
          title: trackTitle,
          artist: artist.isNotEmpty ? artist : 'SoundCloud Artist',
          album: title,
          provider:
              scId > 0 ? TrackProvider.soundcloud : TrackProvider.ytmusic,
          scId: scId > 0 ? scId : null,
          durationSec: durMs > 0 ? (durMs / 1000).round() : 0,
          artworkUrl: art,
          accentSeed: stableId.hashCode.abs(),
        ),
      );
    }

    return SpotifySyncedPlaylist(
      id: 'sc_pl_${id.isNotEmpty ? id : _slugHash(title)}',
      name: title.isNotEmpty ? title : 'SoundCloud Playlist',
      description: description,
      imageUrl: artwork.isNotEmpty
          ? artwork
          : (tracks.isNotEmpty ? tracks.first.artworkUrl : ''),
      ownerName: owner,
      totalTracks: math.max(_toInt(payload['track_count']), tracks.length),
      isPublic: true,
      source: PlaylistImportSource.soundcloud,
      sourceUrl: sourceUrl,
      tracks: List<MediaTrack>.unmodifiable(tracks),
    );
  }

  static String _upgradeSoundCloudArt(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return '';
    return trimmed.replaceAll('-large.', '-t500x500.');
  }

  // ---------------------------------------------------------------------------
  // Provider 6: Qobuz (JSON-LD / __NEXT_DATA__ HTML parser)
  // ---------------------------------------------------------------------------

  Future<SpotifySyncedPlaylist> _importQobuz(
    DetectedExternalPlaylistLink link,
  ) async {
    try {
      final res = await _dio.get<String>(
        link.canonicalUrl,
        options: Options(
          responseType: ResponseType.plain,
          headers: const <String, dynamic>{
            'Accept': 'text/html,application/xhtml+xml',
          },
        ),
      );
      final html = res.data ?? '';
      if (html.isEmpty) {
        throw const SpotifySyncException(
          'Qobuz returned an empty page.',
          code: 'qobuz_empty_html',
        );
      }
      final parsed = parseQobuzHtml(
        html,
        playlistId: link.playlistId,
        sourceUrl: link.canonicalUrl,
      );
      if (parsed == null || parsed.tracks.isEmpty) {
        throw const SpotifySyncException(
          'Could not read tracks from that Qobuz link. Make sure the playlist is public.',
          code: 'qobuz_empty_tracks',
        );
      }
      return parsed;
    } on SpotifySyncException {
      rethrow;
    } catch (e) {
      throw SpotifySyncException(
        'Qobuz import failed: $e',
        code: 'qobuz_import_failed',
      );
    }
  }

  /// Parses public Qobuz playlist/album HTML (`application/ld+json` + `__NEXT_DATA__`).
  static SpotifySyncedPlaylist? parseQobuzHtml(
    String html, {
    required String playlistId,
    required String sourceUrl,
  }) {
    final fromLd = _parseJsonLdPlaylistHtml(
      html,
      source: PlaylistImportSource.qobuz,
      idPrefix: 'qb',
      playlistKey: 'qobuz_$playlistId',
      fallbackTitle: 'Qobuz Playlist',
      sourceUrl: sourceUrl,
      markLosslessHint: true,
    );
    if (fromLd != null && fromLd.tracks.isNotEmpty) return fromLd;

    final nextMatch = _nextDataRe.firstMatch(html);
    if (nextMatch == null) return null;
    try {
      final decoded = jsonDecode(_decodeHtmlEntities(nextMatch.group(1) ?? ''));
      final trackMaps = <Map<String, dynamic>>[];
      _collectMapsWhere(
        decoded,
        (m) =>
            m['title'] is String &&
            (m['performer'] is Map || m['artist'] is Map) &&
            m['duration'] != null,
        trackMaps,
        limit: _maxTracks,
      );
      if (trackMaps.isEmpty) return null;
      final og = _extractOpenGraph(html);
      final artwork = og['og:image'] ?? '';
      final title = _cleanOgTitle(og['og:title'] ?? '');
      final tracks = <MediaTrack>[];
      final seen = <String>{};
      for (final m in trackMaps) {
        final tTitle = (m['title'] ?? '').toString().trim();
        if (tTitle.isEmpty) continue;
        final artist = _firstNonEmpty([
          _asMap(m['performer'])?['name'],
          _asMap(m['artist'])?['name'],
        ]);
        final albumMap = _asMap(m['album']);
        final albumTitle = (albumMap?['title'] ?? '').toString().trim();
        final art = _firstNonEmpty([
          _asMap(albumMap?['image'])?['large'],
          _asMap(albumMap?['image'])?['small'],
          artwork,
        ]);
        final dur = _toInt(m['duration']);
        final rawId = (m['id'] ?? '').toString().trim();
        final stableId = rawId.isNotEmpty
            ? 'qb_$rawId'
            : 'qb_${_slugHash('$tTitle|$artist')}';
        if (!seen.add(stableId)) continue;
        tracks.add(
          MediaTrack(
            id: stableId,
            title: tTitle,
            artist: artist.isNotEmpty ? artist : 'Unknown Artist',
            album: albumTitle,
            provider: TrackProvider.ytmusic,
            durationSec: dur,
            artworkUrl: art,
            isLosslessAvailable: true,
            accentSeed: stableId.hashCode.abs(),
          ),
        );
      }
      if (tracks.isEmpty) return null;
      return SpotifySyncedPlaylist(
        id: 'qobuz_$playlistId',
        name: title.isNotEmpty ? title : 'Qobuz Playlist',
        imageUrl: artwork.isNotEmpty ? artwork : tracks.first.artworkUrl,
        ownerName: 'Qobuz',
        totalTracks: tracks.length,
        isPublic: true,
        source: PlaylistImportSource.qobuz,
        sourceUrl: sourceUrl,
        tracks: List<MediaTrack>.unmodifiable(tracks),
      );
    } catch (_) {
      return null;
    }
  }

  // ---------------------------------------------------------------------------
  // Provider 7: Offline M3U / M3U8 & Plain-Text Tracklist Parser
  // ---------------------------------------------------------------------------

  /// Parses `#EXTM3U` / `#EXTINF:<sec>,Artist - Title` or plain `Artist - Title`
  /// lines into a playable Skift playlist.
  static SpotifySyncedPlaylist parseTracklistText(
    String raw, {
    String? customTitle,
  }) {
    final lines = raw.split(RegExp(r'\r?\n'));
    var detectedPlaylistName = (customTitle ?? '').trim();
    final tracks = <MediaTrack>[];
    final seen = <String>{};

    void addParsedLine(String rawLabel, {int durationSec = 0}) {
      final cleaned = rawLabel.trim().replaceFirst(_leadingTrackNumberRe, '');
      if (cleaned.isEmpty) return;

      var artist = 'Unknown Artist';
      var title = cleaned;

      for (final sep in const [' - ', ' – ', ' — ', ' | ']) {
        final idx = cleaned.indexOf(sep);
        if (idx > 0 && idx + sep.length < cleaned.length) {
          artist = cleaned.substring(0, idx).trim();
          title = cleaned.substring(idx + sep.length).trim();
          break;
        }
      }

      if (title.isEmpty) return;
      final stableId = 'txt_${_slugHash('${artist.toLowerCase()}|${title.toLowerCase()}')}';
      if (!seen.add(stableId)) return;
      tracks.add(
        MediaTrack(
          id: stableId,
          title: title,
          artist: artist,
          provider: TrackProvider.ytmusic,
          durationSec: durationSec > 0 ? durationSec : 0,
          accentSeed: stableId.hashCode.abs(),
        ),
      );
    }

    var isM3u = false;
    for (final rawLine in lines) {
      final line = rawLine.trim();
      if (line.isEmpty) continue;
      if (line.startsWith('#EXTM3U')) {
        isM3u = true;
        continue;
      }
      if (line.startsWith('#PLAYLIST:')) {
        final name = line.substring('#PLAYLIST:'.length).trim();
        if (detectedPlaylistName.isEmpty && name.isNotEmpty) {
          detectedPlaylistName = name;
        }
        continue;
      }
      final extMatch = _extInfRe.firstMatch(line);
      if (extMatch != null) {
        isM3u = true;
        final dur = double.tryParse(extMatch.group(1) ?? '')?.round() ?? 0;
        final label = (extMatch.group(2) ?? '').trim();
        addParsedLine(label, durationSec: dur);
        continue;
      }
      if (line.startsWith('#')) continue;
      if (isM3u &&
          (line.contains('/') ||
              line.contains('\\') ||
              line.startsWith('http://') ||
              line.startsWith('https://'))) {
        // File path or stream URL line following #EXTINF; skip duplicate entry.
        continue;
      }
      addParsedLine(line);
      if (tracks.length >= _maxTracks) break;
    }

    final finalName = detectedPlaylistName.isNotEmpty
        ? detectedPlaylistName
        : 'Imported Tracklist';
    final idSeed = '$finalName|${tracks.take(6).map((t) => t.id).join(',')}';
    return SpotifySyncedPlaylist(
      id: 'tracklist_${_slugHash(idSeed)}',
      name: finalName,
      ownerName: isM3u ? 'M3U Playlist' : 'Custom List',
      totalTracks: tracks.length,
      isPublic: false,
      source: PlaylistImportSource.tracklist,
      tracks: List<MediaTrack>.unmodifiable(tracks),
    );
  }

  // ---------------------------------------------------------------------------
  // Shared HTML / JSON-LD / Redirect Utilities
  // ---------------------------------------------------------------------------

  Future<String?> _resolveRedirectUrl(String url) async {
    try {
      final res = await _dio.get<dynamic>(
        url,
        options: Options(
          followRedirects: true,
          maxRedirects: 6,
          validateStatus: (code) => code != null && code < 500,
        ),
      );
      return res.realUri.toString();
    } catch (_) {
      return null;
    }
  }

  static SpotifySyncedPlaylist? _parseJsonLdPlaylistHtml(
    String html, {
    required PlaylistImportSource source,
    required String idPrefix,
    required String playlistKey,
    required String fallbackTitle,
    required String sourceUrl,
    bool markLosslessHint = false,
  }) {
    final og = _extractOpenGraph(html);
    var title = '';
    var owner = '';
    var description = '';
    var artworkUrl = og['og:image'] ?? '';
    final tracks = <MediaTrack>[];
    final seen = <String>{};

    for (final match in _jsonLdRe.allMatches(html)) {
      final rawJson = _decodeHtmlEntities((match.group(1) ?? '').trim());
      if (rawJson.isEmpty) continue;
      dynamic decoded;
      try {
        decoded = jsonDecode(rawJson);
      } catch (_) {
        continue;
      }

      final objects = <Map<String, dynamic>>[];
      void collect(dynamic node) {
        if (node is Map) {
          final m = Map<String, dynamic>.from(node);
          objects.add(m);
          if (m['@graph'] is List) {
            for (final g in m['@graph'] as List) {
              collect(g);
            }
          }
        } else if (node is List) {
          for (final item in node) {
            collect(item);
          }
        }
      }

      collect(decoded);

      for (final obj in objects) {
        final type = (obj['@type'] ?? '').toString().toLowerCase();
        if (type.contains('playlist') || type.contains('album')) {
          if (title.isEmpty) {
            title = (obj['name'] ?? '').toString().trim();
          }
          if (description.isEmpty) {
            description = (obj['description'] ?? '').toString().trim();
          }
          if (owner.isEmpty) {
            owner = _extractJsonLdName(
              obj['author'] ?? obj['creator'] ?? obj['byArtist'],
            );
          }
          if (artworkUrl.isEmpty) {
            artworkUrl = _extractJsonLdImage(obj['image']);
          }
        }

        final rawTracks = obj['track'] ?? obj['tracks'];
        List<dynamic>? trackList;
        if (rawTracks is List) {
          trackList = rawTracks;
        } else if (rawTracks is Map && rawTracks['itemListElement'] is List) {
          trackList = rawTracks['itemListElement'] as List;
        }
        if (trackList == null) continue;

        for (final entry in trackList) {
          var item = _asMap(entry);
          if (item == null) continue;
          if (item['item'] is Map) {
            item = _asMap(item['item']);
            if (item == null) continue;
          }
          final tTitle = (item['name'] ?? '').toString().trim();
          if (tTitle.isEmpty) continue;
          final artist = _extractJsonLdName(
            item['byArtist'] ?? item['author'] ?? obj['byArtist'],
          );
          final album = _extractJsonLdName(item['inAlbum']);
          final art = _extractJsonLdImage(item['image']);
          final durSec = _parseIsoDurationSeconds(
            (item['duration'] ?? '').toString().trim(),
          );
          final stableId =
              '${idPrefix}_${_slugHash('$tTitle|${artist.toLowerCase()}')}';
          if (!seen.add(stableId)) continue;
          tracks.add(
            MediaTrack(
              id: stableId,
              title: tTitle,
              artist: artist.isNotEmpty ? artist : 'Unknown Artist',
              album: album,
              provider: TrackProvider.ytmusic,
              durationSec: durSec,
              artworkUrl: art.isNotEmpty ? art : artworkUrl,
              isLosslessAvailable: markLosslessHint,
              accentSeed: stableId.hashCode.abs(),
            ),
          );
          if (tracks.length >= _maxTracks) break;
        }
      }
    }

    if (tracks.isEmpty) return null;
    if (title.isEmpty) {
      title = _cleanOgTitle(og['og:title'] ?? '');
    }
    if (description.isEmpty) {
      description = og['og:description'] ?? '';
    }

    return SpotifySyncedPlaylist(
      id: playlistKey,
      name: title.isNotEmpty ? title : fallbackTitle,
      description: description,
      imageUrl: artworkUrl.isNotEmpty ? artworkUrl : tracks.first.artworkUrl,
      ownerName: owner,
      totalTracks: tracks.length,
      isPublic: true,
      source: source,
      sourceUrl: sourceUrl,
      tracks: List<MediaTrack>.unmodifiable(tracks),
    );
  }

  static Map<String, String> _extractOpenGraph(String html) {
    final map = <String, String>{};
    for (final m in _ogMetaRe.allMatches(html)) {
      final k = (m.group(1) ?? '').trim().toLowerCase();
      final v = _decodeHtmlEntities((m.group(2) ?? '').trim());
      if (k.isNotEmpty && v.isNotEmpty) map.putIfAbsent(k, () => v);
    }
    for (final m in _ogMetaReverseRe.allMatches(html)) {
      final v = _decodeHtmlEntities((m.group(1) ?? '').trim());
      final k = (m.group(2) ?? '').trim().toLowerCase();
      if (k.isNotEmpty && v.isNotEmpty) map.putIfAbsent(k, () => v);
    }
    return map;
  }

  static String _cleanOgTitle(String raw) {
    return raw
        .replaceAll(RegExp(r'\s+on\s+Apple\s+Music\s*$', caseSensitive: false), '')
        .replaceAll(RegExp(r'\s+on\s+TIDAL\s*$', caseSensitive: false), '')
        .replaceAll(RegExp(r'\s*\|\s*Qobuz\s*$', caseSensitive: false), '')
        .trim();
  }

  static String _extractJsonLdName(dynamic node) {
    if (node is String) return node.trim();
    if (node is Map) return (node['name'] ?? '').toString().trim();
    if (node is List) {
      final names = <String>[];
      for (final entry in node) {
        final n = _extractJsonLdName(entry);
        if (n.isNotEmpty && !names.contains(n)) names.add(n);
      }
      return names.join(', ');
    }
    return '';
  }

  static String _extractJsonLdImage(dynamic node) {
    if (node is String) return node.trim();
    if (node is Map) {
      return (node['url'] ?? node['contentUrl'] ?? '').toString().trim();
    }
    if (node is List) {
      for (final entry in node) {
        final u = _extractJsonLdImage(entry);
        if (u.startsWith('http')) return u;
      }
    }
    return '';
  }

  static int _parseIsoDurationSeconds(String raw) {
    if (raw.isEmpty) return 0;
    final direct = int.tryParse(raw);
    if (direct != null && direct > 0) return direct;
    final m = _isoDurRe.firstMatch(raw);
    if (m == null) return 0;
    final hours = int.tryParse(m.group(1) ?? '0') ?? 0;
    final mins = int.tryParse(m.group(2) ?? '0') ?? 0;
    final secs = double.tryParse(m.group(3) ?? '0')?.round() ?? 0;
    return hours * 3600 + mins * 60 + secs;
  }

  static void _collectMapsWhere(
    dynamic node,
    bool Function(Map<String, dynamic>) predicate,
    List<Map<String, dynamic>> out, {
    required int limit,
    int depth = 0,
  }) {
    if (depth > 28 || out.length >= limit || node == null) return;
    if (node is Map) {
      final typed =
          node is Map<String, dynamic> ? node : Map<String, dynamic>.from(node);
      if (predicate(typed)) {
        out.add(typed);
        if (out.length >= limit) return;
      }
      for (final value in typed.values) {
        _collectMapsWhere(value, predicate, out, limit: limit, depth: depth + 1);
        if (out.length >= limit) return;
      }
    } else if (node is List) {
      for (final item in node) {
        _collectMapsWhere(item, predicate, out, limit: limit, depth: depth + 1);
        if (out.length >= limit) return;
      }
    }
  }

  static Map<String, dynamic>? _asMap(dynamic raw) {
    if (raw is Map<String, dynamic>) return raw;
    if (raw is Map) return Map<String, dynamic>.from(raw);
    if (raw is String && raw.trim().startsWith('{')) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is Map<String, dynamic>) return decoded;
        if (decoded is Map) return Map<String, dynamic>.from(decoded);
      } catch (_) {}
    }
    return null;
  }

  static String _firstNonEmpty(List<dynamic> values) {
    for (final v in values) {
      final s = (v ?? '').toString().trim();
      if (s.isNotEmpty) return s;
    }
    return '';
  }

  static int _toInt(dynamic v) {
    if (v is int) return v;
    if (v is double) return v.round();
    return int.tryParse((v ?? '').toString().trim()) ?? 0;
  }

  static String _decodeHtmlEntities(String input) {
    return input
        .replaceAll('&amp;', '&')
        .replaceAll('&quot;', '"')
        .replaceAll('&#39;', "'")
        .replaceAll('&apos;', "'")
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>');
  }

  static String _slugHash(String input) {
    // Deterministic FNV-1a 32-bit hex hash (stable across Dart runs).
    var hash = 0x811c9dc5;
    for (final unit in input.codeUnits) {
      hash ^= unit;
      hash = (hash * 0x01000193) & 0xffffffff;
    }
    return hash.toRadixString(16).padLeft(8, '0');
  }
}
