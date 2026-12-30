import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/media_track.dart';
import 'resolved_audio_stream.dart';

class _ScCacheEntry<T> {
  const _ScCacheEntry(this.value, this.expiresAtMs);

  final T value;
  final int expiresAtMs;

  bool get isValid => DateTime.now().millisecondsSinceEpoch < expiresAtMs;
}

/// Direct on-device SoundCloud API v2 client ported from
/// `.skift_web-reference-only/includes/soundcloud_bridge.php`.
///
/// Automatically scrapes & caches a valid public `client_id` from
/// `soundcloud.com` (hydration JSON or `a-v2.sndcdn.com/assets/*.js`),
/// fetches live charts & track search from `api-v2.soundcloud.com`, and
/// resolves signed progressive MP3/AAC or native HLS `.m3u8` stream URLs
/// directly for `just_audio` — zero PHP proxy server required.
class DirectSoundCloudClient {
  DirectSoundCloudClient({Dio? dio})
      : _dio = dio ??
            Dio(
              BaseOptions(
                connectTimeout: const Duration(seconds: 9),
                receiveTimeout: const Duration(seconds: 12),
                responseType: ResponseType.plain,
                validateStatus: (status) => status != null && status < 600,
              ),
            );

  static const String apiV2 = 'https://api-v2.soundcloud.com';
  static const String baseUrl = 'https://soundcloud.com';
  static const String userAgent =
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36';
  static const int _clientIdTtlSec = 21600; // 6 hours
  static const String _prefClientIdKey = 'skift_sc_client_id_v1';
  static const String _prefClientIdTsKey = 'skift_sc_client_id_ts_v1';

  static final RegExp _hydrationRe = RegExp(
    r'"hydratable"\s*:\s*"apiClient"\s*,\s*"data"\s*:\s*\{\s*"id"\s*:\s*"([a-zA-Z0-9]{20,48})"',
  );
  static final RegExp _jsClientIdRe =
      RegExp(r'''client_id\s*:\s*["']([a-zA-Z0-9]{24,40})["']''');
  static final RegExp _assetJsRe =
      RegExp(r'src="(https://a-v2\.sndcdn\.com/assets/[^"]+\.js)"');

  final Dio _dio;
  String? _clientId;
  int _clientIdTsSec = 0;

  final Map<String, _ScCacheEntry<List<MediaTrack>>> _discoverCache = {};
  final Map<String, _ScCacheEntry<List<MediaTrack>>> _searchCache = {};
  final Map<int, _ScCacheEntry<List<MediaTrack>>> _relatedCache = {};
  final Map<int, _ScCacheEntry<Map<String, dynamic>>> _trackMetaCache = {};

  /// Clears cached Discover / Charts responses so pull-to-refresh fetches fresh tracks.
  void clearDiscoverCache() => _discoverCache.clear();

  /// Retrieve or scrape a fresh SoundCloud public `client_id`.
  Future<String?> getClientId({bool forceRefresh = false}) async {
    final nowSec = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    if (!forceRefresh &&
        _clientId != null &&
        _clientId!.isNotEmpty &&
        (nowSec - _clientIdTsSec) < _clientIdTtlSec) {
      return _clientId;
    }

    if (!forceRefresh && _clientId == null) {
      try {
        final prefs = await SharedPreferences.getInstance();
        final saved = prefs.getString(_prefClientIdKey) ?? '';
        final ts = prefs.getInt(_prefClientIdTsKey) ?? 0;
        if (saved.isNotEmpty && (nowSec - ts) < _clientIdTtlSec) {
          _clientId = saved;
          _clientIdTsSec = ts;
          return saved;
        }
      } catch (_) {}
    }

    final scraped = await _scrapeClientId();
    if (scraped != null && scraped.isNotEmpty) {
      _clientId = scraped;
      _clientIdTsSec = nowSec;
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(_prefClientIdKey, scraped);
        await prefs.setInt(_prefClientIdTsKey, nowSec);
      } catch (_) {}
      return scraped;
    }

    // Fallback to previously known client_id if homepage scrape failed transiently.
    return _clientId;
  }

  Future<String?> _scrapeClientId() async {
    try {
      final res = await _dio.get<String>(
        baseUrl,
        options: Options(
          headers: const <String, String>{
            'User-Agent': userAgent,
            'Accept': 'text/html,application/xhtml+xml',
          },
          receiveTimeout: const Duration(seconds: 10),
        ),
      );
      final code = res.statusCode ?? 0;
      final html = res.data ?? '';
      if (code < 200 || code >= 300 || html.isEmpty) return null;

      final fromHydration = extractClientIdFromHydration(html);
      if (fromHydration != null) return fromHydration;

      final matches = _assetJsRe.allMatches(html).map((m) => m.group(1)!).toList();
      if (matches.isEmpty) return null;
      final scripts = matches.reversed.take(6).toList();

      final candidates = await Future.wait<String?>(
        scripts.map((surl) async {
          try {
            final jsRes = await _dio.get<String>(
              surl,
              options: Options(
                headers: const <String, String>{'User-Agent': userAgent},
                receiveTimeout: const Duration(seconds: 8),
              ),
            );
            if ((jsRes.statusCode ?? 0) >= 200 &&
                (jsRes.statusCode ?? 0) < 300) {
              return extractClientIdFromJs(jsRes.data ?? '');
            }
          } catch (_) {}
          return null;
        }),
      );
      for (final c in candidates) {
        if (c != null && c.isNotEmpty) return c;
      }
    } catch (_) {}
    return null;
  }

  Future<Map<String, dynamic>?> _apiGetJson(String url) async {
    final cid = await getClientId();
    if (cid == null || cid.isEmpty) return null;

    Future<({bool ok, int status, Map<String, dynamic>? data})> attempt(
      String clientId,
    ) async {
      final target = appendClientId(url, clientId);
      const maxAttempts = 3;
      var lastStatus = 0;
      for (var i = 0; i < maxAttempts; i++) {
        if (i > 0) {
          await Future<void>.delayed(
            Duration(milliseconds: i == 1 ? 250 : 600),
          );
        }
        try {
          final res = await _dio.get<String>(
            target,
            options: Options(
              headers: const <String, String>{
                'User-Agent': userAgent,
                'Accept': 'application/json',
                'Origin': 'https://soundcloud.com',
                'Referer': 'https://soundcloud.com/',
              },
              receiveTimeout: const Duration(seconds: 12),
            ),
          );
          final status = res.statusCode ?? 0;
          lastStatus = status;
          if (status >= 200 && status < 300 && (res.data ?? '').isNotEmpty) {
            final decoded = jsonDecode(res.data!);
            if (decoded is Map<String, dynamic>) {
              return (ok: true, status: status, data: decoded);
            }
          }
          final retryable = status == 0 || status == 429 || status >= 500;
          if (!retryable) {
            return (ok: false, status: status, data: null);
          }
        } catch (_) {
          lastStatus = 0;
        }
      }
      return (ok: false, status: lastStatus, data: null);
    }

    var first = await attempt(cid);
    if (!first.ok && (first.status == 401 || first.status == 403)) {
      final fresh = await getClientId(forceRefresh: true);
      if (fresh != null && fresh.isNotEmpty) {
        first = await attempt(fresh);
      }
    }
    return first.data;
  }

  void _cacheTrackMetaFromRaw(Map<String, dynamic> raw) {
    final id = raw['id'] is num
        ? (raw['id'] as num).toInt()
        : (int.tryParse((raw['id'] ?? '').toString()) ?? 0);
    if (id <= 0) return;
    final media = raw['media'];
    if (media is Map<String, dynamic> &&
        media['transcodings'] is List &&
        (media['transcodings'] as List).isNotEmpty) {
      _trackMetaCache[id] = _ScCacheEntry<Map<String, dynamic>>(
        <String, dynamic>{
          'id': id,
          'track_authorization': (raw['track_authorization'] ?? '').toString(),
          'media': <String, dynamic>{'transcodings': media['transcodings']},
        },
        DateTime.now().millisecondsSinceEpoch + 15 * 60 * 1000,
      );
    }
  }

  /// Fetch SoundCloud Discover / Charts directly (`api-v2.soundcloud.com/charts`),
  /// with clean search fallback if `/charts` is region-restricted.
  Future<List<MediaTrack>> fetchDiscoverTracks({
    String kind = 'trending',
    String genre = 'all-music',
    int limit = 16,
  }) async {
    final cleanKind = kind == 'top' ? 'top' : 'trending';
    final clamped = limit.clamp(6, 40);
    final cacheKey = '$cleanKind|$genre|$clamped';
    final cached = _discoverCache[cacheKey];
    if (cached != null && cached.isValid) return cached.value;

    final uri = Uri.parse('$apiV2/charts').replace(
      queryParameters: <String, String>{
        'kind': cleanKind,
        'genre': 'soundcloud:genres:$genre',
        'limit': '$clamped',
        'linked_partitioning': '1',
      },
    );
    final data = await _apiGetJson(uri.toString());
    var tracks = <MediaTrack>[];
    final collection = data?['collection'];
    if (collection is List) {
      for (final raw in collection.whereType<Map<String, dynamic>>()) {
        final t = raw['track'];
        if (t is Map<String, dynamic>) {
          _cacheTrackMetaFromRaw(t);
          final mapped = mapTrack(t);
          if (mapped != null) tracks.add(mapped);
        }
      }
    }

    // Region-restricted fallback matching sc_fetch_discover_charts
    if (tracks.isEmpty) {
      const genreFallbacks = <String, String>{
        'danceedm': 'edm festival dance mix',
        'electronic': 'electronic future bass synth',
        'house': 'deep house tech house club',
        'hiphoprap': 'hip hop rap underground',
        'trap': 'trap phonk beats',
        'rbsoul': 'modern rnb soul late night',
        'indie': 'indie bedroom pop alternative',
        'drumbass': 'drum and bass liquid dnb',
        'ambient': 'lofi ambient chill beats',
        'pop': 'pop remix flip',
        'alternativerock': 'alternative rock shoegaze',
        'techno': 'melodic techno rave',
      };
      final mappedFallback = genreFallbacks[genre];
      final cleanGenre = genre == 'all-music'
          ? ''
          : genre.replaceAll('-', ' ').trim();
      final fallbackQuery = mappedFallback ??
          (cleanGenre.isNotEmpty
              ? '$cleanGenre ${cleanKind == 'top' ? 'top tracks' : 'trending'}'
              : (cleanKind == 'top' ? 'top hits 2026' : 'trending hits 2026'));
      tracks = await searchTracks(fallbackQuery, limit: clamped);
    }

    if (tracks.isNotEmpty) {
      _discoverCache[cacheKey] = _ScCacheEntry<List<MediaTrack>>(
        tracks,
        DateTime.now().millisecondsSinceEpoch + 10 * 60 * 1000,
      );
    }
    return tracks;
  }

  /// Synchronously peeks cached SoundCloud search results for [query].
  List<MediaTrack>? peekCachedSearchTracks(
    String query, {
    int limit = 20,
    int offset = 0,
  }) {
    final q = query.trim();
    if (q.isEmpty) return null;
    final clamped = limit.clamp(1, 40);
    final cacheKey = '${q.toLowerCase()}|$clamped|$offset';
    final cached = _searchCache[cacheKey];
    if (cached != null && cached.isValid) return cached.value;
    return null;
  }

  /// Search SoundCloud tracks directly (`api-v2.soundcloud.com/search/tracks`).
  Future<List<MediaTrack>> searchTracks(
    String query, {
    int limit = 20,
    int offset = 0,
  }) async {
    final q = query.trim();
    if (q.isEmpty) return const [];
    final clamped = limit.clamp(1, 40);
    final cacheKey = '${q.toLowerCase()}|$clamped|$offset';
    final cached = _searchCache[cacheKey];
    if (cached != null && cached.isValid) return cached.value;

    final uri = Uri.parse('$apiV2/search/tracks').replace(
      queryParameters: <String, String>{
        'q': q,
        'limit': '$clamped',
        'offset': '${offset < 0 ? 0 : offset}',
        'access': 'playable,preview,blocked',
        'linked_partitioning': '1',
      },
    );
    final data = await _apiGetJson(uri.toString());
    final collection = data?['collection'];
    if (collection is! List) return const [];

    final tracks = <MediaTrack>[];
    for (final raw in collection.whereType<Map<String, dynamic>>()) {
      _cacheTrackMetaFromRaw(raw);
      final mapped = mapTrack(raw);
      if (mapped != null) tracks.add(mapped);
    }

    if (tracks.isNotEmpty) {
      _searchCache[cacheKey] = _ScCacheEntry<List<MediaTrack>>(
        tracks,
        DateTime.now().millisecondsSinceEpoch + 4 * 60 * 1000,
      );
    }
    return tracks;
  }

  /// Fetch SoundCloud related tracks directly (`api-v2.soundcloud.com/tracks/<id>/related`),
  /// mirroring `handle_sc_related` in `soundcloud_bridge.php`.
  Future<List<MediaTrack>> fetchRelatedTracks(
    int trackId, {
    int limit = 20,
    bool forceRefresh = false,
  }) async {
    if (trackId <= 0) return const [];
    final clamped = limit.clamp(5, 40);
    final cached = _relatedCache[trackId];
    if (!forceRefresh && cached != null && cached.isValid) {
      return cached.value.take(clamped).toList();
    }

    final uri = Uri.parse('$apiV2/tracks/$trackId/related').replace(
      queryParameters: <String, String>{
        'limit': '$clamped',
        'access': 'playable,preview,blocked',
      },
    );
    final data = await _apiGetJson(uri.toString());
    final collection = data?['collection'];
    if (collection is! List) return const [];

    final seen = <int>{trackId};
    final tracks = <MediaTrack>[];
    for (final raw in collection.whereType<Map<String, dynamic>>()) {
      final rawId = (raw['id'] as num?)?.toInt() ?? 0;
      if (rawId <= 0 || !seen.add(rawId)) continue;
      _cacheTrackMetaFromRaw(raw);
      final mapped = mapTrack(raw);
      if (mapped != null) tracks.add(mapped);
    }

    if (tracks.isNotEmpty) {
      _relatedCache[trackId] = _ScCacheEntry<List<MediaTrack>>(
        tracks,
        DateTime.now().millisecondsSinceEpoch + 10 * 60 * 1000,
      );
    }
    return tracks.take(clamped).toList();
  }

  /// Resolve a fresh signed SoundCloud media URL directly (progressive MP3/AAC
  /// preferred; native HLS `.m3u8` played directly by ExoPlayer / AVPlayer).
  Future<ResolvedAudioStream?> resolveAudioStream(
    int trackId, {
    bool preferHq = true,
    bool bypassCache = false,
  }) async {
    final candidates = await resolveAudioStreams(
      trackId,
      preferHq: preferHq,
      bypassCache: bypassCache,
      maxCandidates: 1,
    );
    return candidates.isNotEmpty ? candidates.first : null;
  }

  /// Resolve an ordered list of playable signed SoundCloud streams (progressive
  /// MP3/AAC and native fMP4/MP3 HLS `.m3u8`, with automatic 30s preview
  /// fallback matching `soundcloud_bridge.php`).
  ///
  /// Returning multiple candidates lets the audio controller seamlessly fail
  /// over if a specific transcoding fails to decode on the current device.
  Future<List<ResolvedAudioStream>> resolveAudioStreams(
    int trackId, {
    bool preferHq = true,
    bool bypassCache = false,
    int maxCandidates = 3,
  }) async {
    if (trackId <= 0) return const [];

    Map<String, dynamic>? trackData;
    var usedCachedMeta = false;
    if (!bypassCache) {
      final cached = _trackMetaCache[trackId];
      if (cached != null && cached.isValid) {
        trackData = cached.value;
        usedCachedMeta = true;
      }
    }

    Future<Map<String, dynamic>?> fetchMeta() async {
      final data = await _apiGetJson('$apiV2/tracks/$trackId');
      if (data == null) return null;
      _cacheTrackMetaFromRaw(data);
      return data;
    }

    trackData ??= await fetchMeta();
    if (trackData == null) return const [];

    var resolved = await _resolveAllFromTrackMeta(
      trackData,
      preferHq: preferHq,
      maxCandidates: maxCandidates,
    );
    if (resolved.isEmpty && usedCachedMeta) {
      // Cached track_authorization may have expired — refetch once fresh.
      final fresh = await fetchMeta();
      if (fresh != null) {
        resolved = await _resolveAllFromTrackMeta(
          fresh,
          preferHq: preferHq,
          maxCandidates: maxCandidates,
        );
      }
    }
    return resolved;
  }

  Future<List<ResolvedAudioStream>> _resolveAllFromTrackMeta(
    Map<String, dynamic> trackData, {
    required bool preferHq,
    required int maxCandidates,
  }) async {
    final media = trackData['media'];
    final rawTranscodings =
        media is Map<String, dynamic> && media['transcodings'] is List
            ? (media['transcodings'] as List<dynamic>)
                .whereType<Map<String, dynamic>>()
                .toList()
            : const <Map<String, dynamic>>[];
    if (rawTranscodings.isEmpty) return const [];

    final trackAuth = (trackData['track_authorization'] ?? '').toString().trim();
    final cap = maxCandidates.clamp(1, 6);

    Future<List<ResolvedAudioStream>> tryList(
      List<Map<String, dynamic>> list, {
      required bool asPreview,
    }) async {
      final batch = list.take(cap).toList(growable: false);
      final resolved = await Future.wait<ResolvedAudioStream?>(
        batch.map((tc) async {
          var tcUrl = (tc['url'] ?? '').toString().trim();
          if (tcUrl.isEmpty) return null;
          if (trackAuth.isNotEmpty && !tcUrl.contains('track_authorization=')) {
            final sep = tcUrl.contains('?') ? '&' : '?';
            tcUrl =
                '$tcUrl${sep}track_authorization=${Uri.encodeQueryComponent(trackAuth)}';
          }
          final resp = await _apiGetJson(tcUrl);
          final mediaUrl = (resp?['url'] ?? '').toString().trim();
          if (mediaUrl.isEmpty || !mediaUrl.startsWith('https://')) {
            return null;
          }

          final format = tc['format'];
          final proto = format is Map<String, dynamic>
              ? (format['protocol'] ?? '').toString()
              : '';
          final mimeRaw = format is Map<String, dynamic>
              ? (format['mime_type'] ?? '').toString()
              : '';
          final preset = (tc['preset'] ?? '').toString();

          var mime = 'audio/mpeg';
          var codec = 'MP3';
          if (mimeRaw.contains('mp4') || preset.startsWith('aac_')) {
            mime = 'audio/mp4';
            codec = 'AAC';
          } else if (mimeRaw.contains('ogg') || preset.startsWith('opus_')) {
            mime = 'audio/ogg';
            codec = 'OPUS';
          }

          final isHls = !isProgressive(proto) ||
              mediaUrl.toLowerCase().contains('.m3u8') ||
              mimeRaw.toLowerCase().contains('mpegurl');
          if (isHls) {
            mime = 'application/vnd.apple.mpegurl';
          }

          return ResolvedAudioStream(
            url: mediaUrl,
            mimeType: mime,
            codec: codec,
            source: isHls ? 'soundcloud:hls' : 'soundcloud:progressive',
            // Signed CloudFront CDN URLs only require User-Agent (matching
            // soundcloud_bridge.php); omitting Origin/Referer avoids iOS
            // AVURLAsset private header fallbacks and CDN header quirks.
            headers: const <String, String>{
              'User-Agent': userAgent,
            },
            bitrateKbps: preset.contains('256')
                ? 256
                : (preset.contains('160')
                    ? 160
                    : (preset.contains('96') ? 96 : 128)),
            isPreview: asPreview || isPreviewUrl(mediaUrl),
          );
        }),
      );

      final out = <ResolvedAudioStream>[];
      final seenUrls = <String>{};
      for (final item in resolved) {
        if (item != null && seenUrls.add(item.url)) {
          out.add(item);
        }
      }
      return out;
    }

    final ranked = rankTranscodings(rawTranscodings, preferHq: preferHq);
    if (ranked.isNotEmpty) {
      final fullStreams = await tryList(ranked, asPreview: false);
      if (fullStreams.isNotEmpty) return fullStreams;
    }

    // Match soundcloud_bridge.php: if full streams are empty or all failed to
    // resolve (e.g. Go+ HQ / region-gated track), fall back to 30s previews.
    final previews = rankPreviewTranscodings(rawTranscodings);
    if (previews.isNotEmpty) {
      return tryList(previews, asPreview: true);
    }
    return const [];
  }

  // ===========================================================================
  // PURE PARSING & RANKING HELPERS (UNIT-TESTABLE WITHOUT NETWORK)
  // ===========================================================================

  static String? extractClientIdFromHydration(String html) {
    return _hydrationRe.firstMatch(html)?.group(1);
  }

  static String? extractClientIdFromJs(String js) {
    return _jsClientIdRe.firstMatch(js)?.group(1);
  }

  static String appendClientId(String url, String clientId) {
    if (url.contains('client_id=')) return url;
    final sep = url.contains('?') ? '&' : '?';
    return '$url${sep}client_id=${Uri.encodeQueryComponent(clientId)}';
  }

  static String upgradeArtworkUrl(String raw, {String size = '-t500x500.'}) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return '';
    for (final variant in const [
      '-original.',
      '-t500x500.',
      '-crop.',
      '-t300x300.',
      '-t200x200.',
      '-t120x120.',
      '-t67x67.',
      '-large.',
      '-badge.',
      '-small.',
      '-tiny.',
      '-mini.',
    ]) {
      if (trimmed.contains(variant)) {
        return trimmed.replaceFirst(variant, size);
      }
    }
    return trimmed;
  }

  static bool isPreviewUrl(String url) {
    final low = url.toLowerCase();
    return low.contains('/preview/') ||
        low.contains('/0/30/') ||
        low.contains('cf-preview-media.sndcdn.com') ||
        low.contains('preview_mp3');
  }

  static bool isHardwareDrm(String proto, String url) {
    return proto.startsWith('ctr-') ||
        proto.startsWith('cbc-') ||
        url.contains('/ctr-encrypted-hls') ||
        url.contains('/cbc-encrypted-hls');
  }

  static bool isProgressive(String proto) =>
      proto == 'progressive' || proto == 'http';

  static List<Map<String, dynamic>> rankTranscodings(
    List<Map<String, dynamic>> transcodings, {
    bool preferHq = true,
  }) {
    List<Map<String, dynamic>> filter(bool excludeAbr) {
      final out = <Map<String, dynamic>>[];
      for (final t in transcodings) {
        final url = (t['url'] ?? '').toString().trim();
        if (url.isEmpty) continue;
        final format = t['format'];
        final proto = format is Map<String, dynamic>
            ? (format['protocol'] ?? '').toString()
            : '';
        final preset = (t['preset'] ?? '').toString();
        if (isHardwareDrm(proto, url)) continue;
        if (t['snipped'] == true ||
            url.contains('/preview') ||
            isPreviewUrl(url)) {
          continue;
        }
        if (excludeAbr && preset.startsWith('abr')) continue;
        out.add(t);
      }
      return out;
    }

    var candidates = filter(true);
    if (candidates.isEmpty) candidates = filter(false);

    candidates.sort((a, b) {
      final pa = _priority(a, preferHq: preferHq);
      final pb = _priority(b, preferHq: preferHq);
      final c0 = pa.$1.compareTo(pb.$1);
      return c0 != 0 ? c0 : pa.$2.compareTo(pb.$2);
    });
    return candidates;
  }

  static List<Map<String, dynamic>> rankPreviewTranscodings(
    List<Map<String, dynamic>> transcodings,
  ) {
    final out = <Map<String, dynamic>>[];
    for (final t in transcodings) {
      final url = (t['url'] ?? '').toString().trim();
      if (url.isEmpty) continue;
      final format = t['format'];
      final proto = format is Map<String, dynamic>
          ? (format['protocol'] ?? '').toString()
          : '';
      final preset = (t['preset'] ?? '').toString();
      final isPrev =
          t['snipped'] == true || isPreviewUrl(url) || url.contains('/preview');
      if (isHardwareDrm(proto, url) || !isPrev || preset.startsWith('abr')) {
        continue;
      }
      out.add(t);
    }
    out.sort((a, b) {
      final fa = a['format'];
      final fb = b['format'];
      final pa = isProgressive(
        fa is Map<String, dynamic> ? (fa['protocol'] ?? '').toString() : '',
      )
          ? 0
          : 1;
      final pb = isProgressive(
        fb is Map<String, dynamic> ? (fb['protocol'] ?? '').toString() : '',
      )
          ? 0
          : 1;
      if (pa != pb) return pa.compareTo(pb);
      final ma = (a['preset'] ?? '').toString().startsWith('mp3_') ? 0 : 1;
      final mb = (b['preset'] ?? '').toString().startsWith('mp3_') ? 0 : 1;
      return ma.compareTo(mb);
    });
    return out;
  }

  static (int, int) _priority(
    Map<String, dynamic> t, {
    required bool preferHq,
  }) {
    final preset = (t['preset'] ?? '').toString();
    final isHq = (t['quality'] ?? '').toString() == 'hq';
    final format = t['format'];
    final proto = format is Map<String, dynamic>
        ? (format['protocol'] ?? '').toString()
        : '';
    final mimeRaw = format is Map<String, dynamic>
        ? (format['mime_type'] ?? '').toString().toLowerCase()
        : '';
    final url = (t['url'] ?? '').toString();
    final isProg = isProgressive(proto);
    final isAes = proto == 'encrypted-hls' || url.contains('/encrypted-hls');
    // ExoPlayer's DefaultHlsExtractorFactory and Apple AVPlayer do not support
    // Ogg/Opus segments inside HLS playlists; demote Opus HLS to last resort.
    final isOpusHls =
        !isProg && (preset.startsWith('opus_') || mimeRaw.contains('ogg'));

    final int qRank;
    if (isOpusHls) {
      qRank = 6;
    } else if (preferHq) {
      if (preset == 'aac_256k' || isHq) {
        qRank = 0;
      } else if (preset == 'aac_160k') {
        qRank = 1;
      } else if (preset.startsWith('mp3_')) {
        qRank = 2;
      } else if (preset.startsWith('aac_')) {
        qRank = 3;
      } else if (preset.startsWith('opus_')) {
        qRank = 4;
      } else {
        qRank = 5;
      }
    } else {
      if (preset.startsWith('mp3_')) {
        qRank = 0;
      } else if (preset == 'aac_160k') {
        qRank = 1;
      } else if (preset.startsWith('aac_')) {
        qRank = 2;
      } else if (preset.startsWith('opus_')) {
        qRank = 3;
      } else {
        qRank = 4;
      }
    }

    // Prefer progressive MP3/AAC over HLS, and clear HLS over encrypted HLS.
    final pRank = isProg ? 0 : (isAes ? 2 : 1);
    return (qRank, pRank);
  }

  static MediaTrack? mapTrack(Map<String, dynamic> raw) {
    final id = raw['id'] is num
        ? (raw['id'] as num).toInt()
        : (int.tryParse((raw['id'] ?? '').toString()) ?? 0);
    final title = (raw['title'] ?? '').toString().trim();
    if (id <= 0 || title.isEmpty) return null;

    final pub = raw['publisher_metadata'];
    final pubArtist =
        pub is Map<String, dynamic> ? (pub['artist'] ?? '').toString().trim() : '';
    final user = raw['user'];
    final uploader = user is Map<String, dynamic>
        ? (user['username'] ?? '').toString().trim()
        : '';
    final artist = pubArtist.isNotEmpty
        ? pubArtist
        : (uploader.isNotEmpty ? uploader : 'SoundCloud Artist');

    final rawArt = (raw['artwork_url'] ?? '').toString().trim().isNotEmpty
        ? (raw['artwork_url'] ?? '').toString()
        : (user is Map<String, dynamic>
            ? (user['avatar_url'] ?? '').toString()
            : '');
    final artwork = upgradeArtworkUrl(rawArt);

    final fullMs = raw['full_duration'] is num
        ? (raw['full_duration'] as num).toInt()
        : 0;
    final durMs = raw['duration'] is num ? (raw['duration'] as num).toInt() : 0;
    final durationSec = ((fullMs > 0 ? fullMs : durMs) / 1000.0).round();

    final trackIdStr = 'soundcloud:$id';
    return MediaTrack(
      id: trackIdStr,
      title: title,
      artist: artist,
      provider: TrackProvider.soundcloud,
      scId: id,
      durationSec: durationSec,
      artworkUrl: artwork,
      accentSeed: trackIdStr.hashCode,
    );
  }
}
