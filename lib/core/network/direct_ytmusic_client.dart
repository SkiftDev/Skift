import 'dart:collection';
import 'dart:convert';
import 'dart:math' as math;

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart'
    show TargetPlatform, compute, debugPrint, defaultTargetPlatform, kIsWeb, visibleForTesting;
import 'package:flutter/services.dart' show MethodChannel, MissingPluginException, PlatformException;

import '../models/audio_fx_state.dart';
import '../models/artwork_url_resolver.dart';
import '../models/home_feed.dart';
import '../models/media_track.dart';
import '../models/ytm_search_models.dart';
import '../taste/user_taste_profiler.dart';
import 'resolved_audio_stream.dart';
import 'resolved_video_stream.dart';

class _CacheEntry<T> {
  const _CacheEntry(this.value, this.expiresAtMs);

  final T value;
  final int expiresAtMs;

  bool get isValid => DateTime.now().millisecondsSinceEpoch < expiresAtMs;
}

class _BoundedCache<T> extends MapBase<String, _CacheEntry<T>> {
  _BoundedCache(this.capacity);
  final int capacity;
  final _entries = <String, _CacheEntry<T>>{};

  @override
  _CacheEntry<T>? operator [](Object? key) {
    final entry = _entries.remove(key);
    if (entry == null || !entry.isValid) return null;
    _entries[key! as String] = entry;
    return entry;
  }

  @override
  void operator []=(String key, _CacheEntry<T> value) {
    _entries.remove(key);
    _entries[key] = value;
    if (_entries.length > capacity) _entries.remove(_entries.keys.first);
  }

  @override
  Iterable<String> get keys => _entries.keys;
  @override
  void clear() => _entries.clear();
  @override
  _CacheEntry<T>? remove(Object? key) => _entries.remove(key);
}

typedef ArtistSongsPage = ({List<MediaTrack> tracks, List<String> continuations});

class _Flights<K, V> {
  final _pending = <K, Future<V>>{};
  Future<V> run(K key, Future<V> Function() load) => _pending.putIfAbsent(
    key,
    () => load().whenComplete(() {
      _pending.remove(key);
    }),
  );
}

class YtAudioFormatCandidate {
  const YtAudioFormatCandidate({
    required this.url,
    required this.mime,
    required this.ua,
    required this.source,
    required this.itag,
    required this.codec,
    required this.bitrate,
    required this.bitrateKbps,
    required this.sampleRateHz,
    required this.contentLength,
    required this.isAudioOnly,
    required this.expiresAtEpochSec,
  });

  final String url;
  final String mime;
  final String ua;
  final String source;
  final int itag;
  final String codec;
  final int bitrate;
  final int bitrateKbps;
  final int sampleRateHz;
  final int contentLength;
  final bool isAudioOnly;
  final int expiresAtEpochSec;

  ResolvedAudioStream toResolved({int durationSec = 0, double? loudnessDb}) {
    final cleanMime = mime.toLowerCase();
    final container = cleanMime.contains('flac')
        ? 'FLAC'
        : cleanMime.contains('webm')
            ? 'WEBM'
            : (cleanMime.contains('mp4') || cleanMime.contains('m4a'))
                ? 'M4A'
                : codec.toUpperCase();
    final isLossless = codec.toUpperCase() == 'FLAC';
    final tier = isLossless
        ? (sampleRateHz > 48000 ? 'hires' : 'lossless')
        : bitrateKbps >= 110
            ? 'high'
            : bitrateKbps >= 60
                ? 'medium'
                : 'low';
    return ResolvedAudioStream(
      id: itag > 0 ? 'itag:$itag' : 'yt:${codec.toLowerCase()}:$bitrateKbps',
      url: url,
      mimeType: mime,
      codec: codec,
      source: source,
      providerId: 'youtube',
      providerLabel: 'YouTube Music',
      container: container,
      headers: <String, String>{
        'User-Agent': ua,
      },
      bitrateKbps: bitrateKbps,
      sampleRateHz: sampleRateHz,
      bitDepth: isLossless ? 16 : 0,
      durationSec: durationSec,
      contentLength: contentLength,
      isLossless: isLossless,
      isHiRes: isLossless && sampleRateHz > 48000,
      tier: tier,
      expiresAtEpochSec: expiresAtEpochSec,
      loudnessDb: loudnessDb,
    );
  }
}

class _FormatBundle {
  const _FormatBundle({
    required this.formats,
    required this.durationSec,
    required this.expiresAtEpochSec,
    this.loudnessDb,
  });

  final List<YtAudioFormatCandidate> formats;
  final int durationSec;
  final int expiresAtEpochSec;
  final double? loudnessDb;

  bool get isValid =>
      formats.isNotEmpty &&
      (DateTime.now().millisecondsSinceEpoch ~/ 1000) < expiresAtEpochSec;
}

/// Direct on-device YouTube Music client ported from
/// `.skift_web-reference-only/includes/ytmusic_bridge.php`.
///
/// Calls upstream InnerTube (`music.youtube.com/youtubei/v1/*`,
/// `www.youtube.com/sw.js_data`, `www.youtube.com/youtubei/v1/player`) and
/// public Piped/Invidious fallback instances directly — zero PHP backend needed.
class DirectYtMusicClient {
  DirectYtMusicClient({
    Dio? dio,
    Future<String?> Function()? loadPersistedVisitorData,
    Future<void> Function(String visitorData)? savePersistedVisitorData,
    String hl = 'en',
    String gl = 'US',
  })  : _dio = dio ??
            Dio(
              BaseOptions(
                connectTimeout: const Duration(seconds: 9),
                receiveTimeout: const Duration(seconds: 12),
                responseType: ResponseType.plain,
                validateStatus: (status) => status != null && status < 600,
              ),
            ),
        _loadPersistedVisitorData = loadPersistedVisitorData,
        _savePersistedVisitorData = savePersistedVisitorData,
        _hl = hl.trim().isNotEmpty ? hl.trim() : 'en',
        _gl = gl.trim().isNotEmpty ? gl.trim().toUpperCase() : 'US';

  static const String _ytmClientVersion = '1.20261201.01.00';

  static const String socsCookie =
      'SOCS=CAISEwgDEgk4MTM4MzYzNTIaAmVuIAEaBgiApPzGBg';
  static const String ytmUa =
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/133.0.0.0 Safari/537.36';
  static const String visionOsUa =
      'Mozilla/5.0 (Macintosh; Intel Mac OS X 15_7_3) AppleWebKit/605.1.15 '
      '(KHTML, like Gecko) Version/26.0 Safari/605.1.15';
  static const String iosUa =
      'com.google.ios.youtube/20.10.4 (iPhone16,2; U; CPU iOS 18_3_2 like Mac OS X;)';
  static const String androidUa =
      'com.google.android.youtube/21.26.364 (Linux; U; Android 15) gzip';
  static const String androidSwUa =
      'com.google.android.youtube/20.10.38 (Linux; U; ANDROID 11) gzip';

  static const String _paramsSongs = 'EgWKAQIIAWoKEAkQChAFEAMQBA==';
  static const String _paramsVideos = 'EgWKAQIQAWoKEAkQChAFEAMQBA==';
  static const String _paramsAlbums = 'EgWKAQIYAWoKEAkQChAFEAMQBA==';
  static const String _paramsArtists = 'EgWKAQIgAWoKEAkQChAFEAMQBA==';
  static const String _paramsPlaylists = 'EgWKAQIoAWoKEAkQChAFEAMQBA==';

  static const List<String> pipedInstances = [
    'https://api.piped.private.coffee',
    'https://pipedapi.ducks.party',
    'https://pipedapi.kavin.rocks',
    'https://pipedapi.adminforge.de',
  ];

  static const List<String> invidiousInstances = [
    'https://invidious.ducks.party',
    'https://invidious.f5.si',
    'https://inv.nadeko.net',
    'https://yewtu.be',
  ];

  static final RegExp _videoIdRe = RegExp(r'^[A-Za-z0-9_-]{11}$');
  static final RegExp _expiryRe = RegExp(r'[?&]expire=(\d{9,12})');
  static final RegExp _durRe = RegExp(r'^(\d{1,2}:)?\d{1,2}:\d{2}$');
  static final RegExp _a11yDurRe = RegExp(
    r'^(?:(\d+)\s*hours?(?:,\s*|\s+)?)?(?:(\d+)\s*minutes?(?:,\s*|\s+)?)?(?:(\d+)\s*seconds?)?$',
    caseSensitive: false,
  );
  static final RegExp _viewsRe = RegExp(
    r'^\d+(\.\d+)?[kmb]?\s*(views|plays|subscribers)',
    caseSensitive: false,
  );
  static final RegExp _artistTitleSplitRe = RegExp(r'^(.+?)\s+[-–—]\s+(.+)$');
  static final RegExp _videoJunkRe = RegExp(
    r'\s*[\(\[](?:[^)\]]*\b(?:official|music\s*video|lyric\s*video|lyrics?|audio|visualizer|mv|hd|hq|4k)[^)\]]*)[\)\]]',
    caseSensitive: false,
  );

  Future<Duration?> mostReplayed(String videoId) async {
    if (!_videoIdRe.hasMatch(videoId)) return null;
    final response = await _dio.get<String>(
      'https://www.youtube.com/watch',
      queryParameters: {'v': videoId, 'hl': 'en'},
      options: Options(
        responseType: ResponseType.plain,
        headers: const {'User-Agent': ytmUa},
      ),
    );
    if (response.statusCode != 200 || response.data == null) {
      throw const FormatException('YouTube watch page unavailable');
    }
    return compute(parseMostReplayed, (response.data!, videoId));
  }

  // Keep YouTube's label unless it would effectively restart the song.
  @visibleForTesting
  static Duration? parseMostReplayed((String, String) input) {
    final (html, videoId) = input;
    final start = RegExp(r'var ytInitialData\s*=\s*').firstMatch(html)?.end;
    final end = start == null ? -1 : html.indexOf('</script>', start);
    if (start == null || end < 0) {
      throw const FormatException('Missing YouTube watch data');
    }
    final json = html.substring(start, end).trim().replaceFirst(RegExp(r';$'), '');
    final data = jsonDecode(json);
    if (data['currentVideoEndpoint']?['watchEndpoint']?['videoId'] != videoId) {
      throw const FormatException('Unexpected YouTube video');
    }
    final mutations = data['frameworkUpdates']?['entityBatchUpdate']?['mutations'];
    if (mutations is! List) return null;
    Duration? alternative;
    for (final mutation in mutations) {
      final list = mutation['payload']?['macroMarkersListEntity']?['markersList'];
      if (list?['markerType'] != 'MARKER_TYPE_HEATMAP') continue;
      final peaks = list['markersDecoration']?['timedMarkerDecorations'];
      if (peaks is! List) continue;
      for (final peak in peaks) {
        final runs = peak['label']?['runs'];
        if (runs is! List || runs.isEmpty ||
            runs.first['text'] != 'Most replayed') {
          continue;
        }
        final ms = int.tryParse('${peak['decorationTimeMillis']}');
        if (ms == null || ms < 0 || ms > 86400000) continue;
        if (ms > 5000) return Duration(milliseconds: ms);
        alternative ??= _laterReplayPeak(list['markers']);
      }
    }
    return alternative;
  }

  // A declining intro can still have the highest scores. Require a local
  // maximum so we don't simply jump to the first bin after the cutoff.
  static Duration? _laterReplayPeak(dynamic markers) {
    if (markers is! List) return null;
    double score(dynamic bin) {
      final value = bin is Map ? bin['intensityScoreNormalized'] : null;
      return value is num && value >= 0 && value <= 1
          ? value.toDouble()
          : double.nan;
    }

    Duration? best;
    var highest = 0.0;
    for (var i = 1; i < markers.length - 1; i++) {
      final current = score(markers[i]);
      if (!(current > highest &&
          current > score(markers[i - 1]) &&
          current > score(markers[i + 1]))) continue;
      final ms = int.tryParse('${markers[i]['startMillis']}');
      if (ms == null || ms < 15000 || ms > 86400000) continue;
      highest = current;
      best = Duration(milliseconds: ms);
    }
    return best;
  }

  final Dio _dio;
  final Future<String?> Function()? _loadPersistedVisitorData;
  final Future<void> Function(String visitorData)? _savePersistedVisitorData;
  final String _hl;
  final String _gl;
  final Map<String, _CacheEntry<String>> _visitorCache = {};
  _CacheEntry<List<MusicShelf>>? _homeCache;
  _CacheEntry<YtmHomeFeedPage>? _ytmHomePageCache;
  YtmHomeFeedPage _lastHomePageMeta = const YtmHomeFeedPage();
  final Map<String, _CacheEntry<YtmHomeFeedPage>> _ytmMoodChipCache = {};
  final Map<String, _CacheEntry<List<MusicShelf>>> _personalizedHomeCache = {};
  final Map<String, _CacheEntry<YtmRadioPage>> _radioSessionCache = {};

  /// Latest `FEmusic_home` metadata (real mood/activity chips, continuation
  /// token, and session `visitorData`) populated by [fetchHomeShelves] /
  /// [fetchYtmHomePage].
  YtmHomeFeedPage get lastHomePageMeta => _lastHomePageMeta;
  final Map<String, _CacheEntry<List<MediaTrack>>> _radioCache = {};
  final Map<String, _CacheEntry<List<MediaTrack>>> _searchCache = {};
  final _artistSearchCache = _BoundedCache<List<YtmArtistResult>>(32);
  final Map<String, _CacheEntry<List<YtmAlbumResult>>> _albumSearchCache = {};
  final Map<String, _CacheEntry<List<YtmPlaylistResult>>> _playlistSearchCache =
      {};
  final Map<String, _CacheEntry<YtmInstantSuggestions>> _suggestionCache = {};
  final _browseTracksCache = _BoundedCache<List<MediaTrack>>(8);
  final _artistByNameCache = _BoundedCache<YtmArtistResult>(96);
  final _artistChannelCache = _BoundedCache<YtmArtistChannelData>(24);
  final _artistShelfCache = _BoundedCache<YtmArtistShelf>(32);
  final _artistPages = _BoundedCache<ArtistSongsPage>(16);
  final _pageFlights = _Flights<(String, String, String), ArtistSongsPage>();
  final _shelfFlights = _Flights<String, YtmArtistShelf?>();
  final _channelFlights = _Flights<String, YtmArtistChannelData?>();
  final _browseFlights = _Flights<String, List<MediaTrack>>();
  final _nameFlights = _Flights<String, YtmArtistResult?>();
  final Map<String, Future<YtmArtistChannelData?>> _artistPrefetchInFlight = {};
  static const int _artistCacheTtlMs = 30 * 60 * 1000;
  final Map<String, _FormatBundle> _formatCache = {};
  final _formatFlights = _Flights<String, _FormatBundle?>();
  final Map<String, int> _profileBackoffUntilSec = {};
  final Map<String, ResolvedVideoBundle> _videoBundleCache = {};
  final Map<
      String,
      _CacheEntry<
          ({
            String videoId,
            bool isCounterpart,
            bool isAudioTrackOnly,
            String title,
          })>> _counterpartCache = {};
  final Map<String, _CacheEntry<({String plainLyrics, String attribution})?>>
      _nativeLyricsCache = {};
  final Map<String, int> _altBackoffUntilSec = {};

  static bool isValidVideoId(String id) => _videoIdRe.hasMatch(id.trim());

  static String? searchParamsForFilter(String filter) {
    return switch (filter.toLowerCase()) {
      'songs' => _paramsSongs,
      'videos' => _paramsVideos,
      'albums' => _paramsAlbums,
      'artists' => _paramsArtists,
      'playlists' => _paramsPlaylists,
      _ => null,
    };
  }

  /// Retrieve & cache signed YouTube Music `visitorData` (persisted across
  /// launches when storage callbacks are supplied so YouTube Music's anonymous
  /// `FEmusic_home` and `RDAMVM` recommendations stay consistent).
  Future<String> getVisitorData({
    bool forceRefresh = false,
    String cacheKey = 'visitor_data',
    bool preferSwJsData = false,
  }) async {
    final existing = _visitorCache[cacheKey];
    if (!forceRefresh &&
        existing != null &&
        existing.isValid &&
        existing.value.length >= 20) {
      return existing.value;
    }

    // Reuse already-warmed session visitorData for player requests (0ms)
    // instead of paying an extra network round-trip on the first song play.
    if (!forceRefresh && cacheKey == 'player_visitor_data') {
      final shared = _visitorCache['visitor_data'];
      if (shared != null && shared.isValid && shared.value.length >= 20) {
        _visitorCache[cacheKey] = shared;
        return shared.value;
      }
    }

    if (!forceRefresh &&
        (cacheKey == 'visitor_data' || cacheKey == 'player_visitor_data') &&
        _loadPersistedVisitorData != null) {
      try {
        final persisted = (await _loadPersistedVisitorData())?.trim() ?? '';
        if (persisted.length >= 20) {
          final entry = _CacheEntry<String>(
            persisted,
            DateTime.now().millisecondsSinceEpoch + 12 * 3600 * 1000,
          );
          _visitorCache['visitor_data'] = entry;
          _visitorCache[cacheKey] = entry;
          return persisted;
        }
      } catch (_) {}
    }

    Future<String> fetchFromVisitorIdEndpoint() async {
      try {
        final res = await _dio.post<String>(
          'https://music.youtube.com/youtubei/v1/visitor_id?prettyPrint=false',
          data: jsonEncode(<String, dynamic>{
            'context': <String, dynamic>{
              'client': <String, dynamic>{
                'clientName': 'WEB_REMIX',
                'clientVersion': _ytmClientVersion,
                'hl': _hl,
                'gl': _gl,
              },
            },
          }),
          options: Options(
            headers: const <String, String>{
              'Content-Type': 'application/json',
              'Origin': 'https://music.youtube.com',
              'Referer': 'https://music.youtube.com/',
              'User-Agent': ytmUa,
              'X-YouTube-Client-Name': '67',
              'X-YouTube-Client-Version': _ytmClientVersion,
              'Cookie': socsCookie,
            },
            sendTimeout: const Duration(seconds: 4),
            receiveTimeout: const Duration(seconds: 4),
          ),
        );
        if ((res.statusCode ?? 0) >= 200 && (res.statusCode ?? 0) < 300) {
          final decoded = jsonDecode(res.data ?? '');
          if (decoded is Map<String, dynamic>) {
            final rc = decoded['responseContext'];
            if (rc is Map<String, dynamic>) {
              final vd = (rc['visitorData'] ?? '').toString().trim();
              if (vd.length >= 20) return vd;
            }
          }
        }
      } catch (_) {}
      return '';
    }

    Future<String> fetchFromSwJsData() async {
      try {
        final res = await _dio.get<String>(
          'https://www.youtube.com/sw.js_data',
          options: Options(
            headers: const <String, String>{
              'Accept': 'application/json',
              'User-Agent': androidSwUa,
              'Cookie': socsCookie,
            },
            receiveTimeout: const Duration(seconds: 5),
          ),
        );
        final body = (res.data ?? '').trimLeft();
        if ((res.statusCode ?? 0) >= 200 &&
            (res.statusCode ?? 0) < 300 &&
            body.isNotEmpty) {
          final cleaned = body.startsWith(")]}'") ? body.substring(4) : body;
          final decoded = jsonDecode(cleaned);
          final candidate = _extractSwVisitorData(decoded);
          if (candidate.length >= 20) return candidate;
        }
      } catch (_) {}
      return '';
    }

    String visitor = preferSwJsData
        ? await fetchFromSwJsData()
        : await fetchFromVisitorIdEndpoint();
    if (visitor.isEmpty) {
      visitor = preferSwJsData
          ? await fetchFromVisitorIdEndpoint()
          : await fetchFromSwJsData();
    }

    if (visitor.isNotEmpty) {
      _visitorCache[cacheKey] = _CacheEntry<String>(
        visitor,
        DateTime.now().millisecondsSinceEpoch + 12 * 3600 * 1000,
      );
      if (cacheKey == 'visitor_data' && _savePersistedVisitorData != null) {
        try {
          await _savePersistedVisitorData(visitor);
        } catch (_) {}
      }
    }
    return visitor;
  }

  static String _extractSwVisitorData(dynamic decoded) {
    try {
      if (decoded is List && decoded.isNotEmpty) {
        final a = decoded[0];
        if (a is List && a.length > 2) {
          final b = a[2];
          if (b is List && b.isNotEmpty) {
            final c = b[0];
            if (c is List && c.isNotEmpty) {
              final d = c[0];
              if (d is List && d.length > 13 && d[13] is String) {
                return (d[13] as String).trim();
              }
            }
          }
        }
      }
    } catch (_) {}
    return '';
  }

  /// POST directly to `https://music.youtube.com/youtubei/v1/<endpoint>`.
  Future<Map<String, dynamic>?> _postYtm(
    String endpoint,
    Map<String, dynamic> payload, {
    Map<String, String>? queryParams,
    String? visitorDataOverride,
  }) async {
    final visitor =
        (visitorDataOverride != null && visitorDataOverride.trim().isNotEmpty)
            ? visitorDataOverride.trim()
            : await getVisitorData();
    final client = <String, dynamic>{
      'clientName': 'WEB_REMIX',
      'clientVersion': _ytmClientVersion,
      'hl': _hl,
      'gl': _gl,
      if (visitor.isNotEmpty) 'visitorData': visitor,
    };
    final body = <String, dynamic>{
      'context': <String, dynamic>{'client': client},
      ...payload,
    };
    final cleanEndpoint =
        endpoint.startsWith('/') ? endpoint.substring(1) : endpoint;
    final qp = <String, String>{
      if (queryParams != null) ...queryParams,
      'prettyPrint': 'false',
    };
    final uri = Uri.https(
      'music.youtube.com',
      '/youtubei/v1/$cleanEndpoint',
      qp,
    );
    try {
      final res = await _dio.postUri<String>(
        uri,
        data: jsonEncode(body),
        options: Options(
          headers: <String, String>{
            'Content-Type': 'application/json',
            'Origin': 'https://music.youtube.com',
            'Referer': 'https://music.youtube.com/',
            'User-Agent': ytmUa,
            'X-YouTube-Client-Name': '67',
            'X-YouTube-Client-Version': _ytmClientVersion,
            'Cookie': socsCookie,
            if (visitor.isNotEmpty) 'X-Goog-Visitor-Id': visitor,
          },
          receiveTimeout: const Duration(seconds: 10),
        ),
      );
      final code = res.statusCode ?? 0;
      if (code < 200 || code >= 300 || (res.data ?? '').isEmpty) {
        return null;
      }
      final decoded = jsonDecode(res.data!);
      return decoded is Map<String, dynamic> ? decoded : null;
    } catch (_) {
      return null;
    }
  }

  static final RegExp _mixJunkRe = RegExp(
    r'\b(continuous dj mix|nonstop|1 hour|megamix|full mix)\b',
    caseSensitive: false,
  );

  /// Mirrors `st_is_clean_single_track` in `ytmusic_bridge.php`.
  static bool isCleanSingleTrack(MediaTrack track) {
    if (track.durationSec > 540) return false;
    if (_mixJunkRe.hasMatch(track.title)) return false;
    return true;
  }

  /// Mirrors `st_genre_query_profile` in `ytmusic_bridge.php`.
  static ({String label, String songs, String artists}) genreQueryProfile(
    String genre,
  ) {
    final key = genre.trim().toLowerCase();
    return switch (key) {
      'edm' => (
          label: 'EDM',
          songs: 'Avicii Martin Garrix Kygo Calvin Harris EDM',
          artists: 'Martin Garrix',
        ),
      'hardstyle' => (
          label: 'Hardstyle',
          songs: 'Headhunterz Sub Zero Project hardstyle',
          artists: 'Headhunterz',
        ),
      'house' => (
          label: 'House',
          songs: 'Fred again Rufus Du Sol melodic house',
          artists: 'Fred again',
        ),
      'phonk' => (
          label: 'Phonk & Wave',
          songs: 'Kordhell Narvent DVRST phonk synthwave',
          artists: 'Kordhell',
        ),
      'pop' => (
          label: 'Pop',
          songs: 'Dua Lipa The Weeknd pop top songs',
          artists: 'Dua Lipa',
        ),
      'hip-hop' => (
          label: 'Hip-Hop & Rap',
          songs: 'Kendrick Lamar Travis Scott hip hop',
          artists: 'Travis Scott',
        ),
      'opm' => (
          label: 'OPM',
          songs: 'Ben&Ben Cup of Joe Arthur Nery OPM',
          artists: 'Ben&Ben',
        ),
      'k-pop' => (
          label: 'K-Pop',
          songs: 'NewJeans aespa SEVENTEEN k-pop',
          artists: 'NewJeans',
        ),
      'j-pop' => (
          label: 'J-Pop & Anime',
          songs: 'YOASOBI Kenshi Yonezu Ado j-pop',
          artists: 'YOASOBI',
        ),
      'r&b' => (
          label: 'R&B & Soul',
          songs: 'SZA Frank Ocean Daniel Caesar R&B',
          artists: 'SZA',
        ),
      'rock' => (
          label: 'Rock & Alt',
          songs: 'Arctic Monkeys Linkin Park rock',
          artists: 'Linkin Park',
        ),
      'lo-fi' => (
          label: 'Lo-Fi & Chill',
          songs: 'Lofi Girl chillhop beats study',
          artists: 'Lofi Girl',
        ),
      'latin' => (
          label: 'Latin',
          songs: 'Bad Bunny Feid Karol G reggaeton',
          artists: 'Bad Bunny',
        ),
      _ => (
          label: genre.trim(),
          songs: '${genre.trim()} top songs',
          artists: '${genre.trim()} artist',
        ),
    };
  }

  static final Map<String, int> _knownDurationsByVideoId = <String, int>{};
  static const int _maxKnownDurationEntries = 2000;

  static void rememberDuration(String videoId, int durationSec) {
    final vid = videoId.trim();
    if (vid.isEmpty || durationSec <= 0) return;
    if (_knownDurationsByVideoId.length >= _maxKnownDurationEntries &&
        !_knownDurationsByVideoId.containsKey(vid)) {
      _knownDurationsByVideoId.remove(_knownDurationsByVideoId.keys.first);
    }
    _knownDurationsByVideoId[vid] = durationSec;
  }

  static int cachedDurationFor(String videoId) {
    final vid = videoId.trim();
    if (vid.isEmpty) return 0;
    return _knownDurationsByVideoId[vid] ?? 0;
  }

  /// Parses a `playlistPanelVideoRenderer` returned by YouTube Music `next`
  /// (`RDAMVM<videoId>` neural radio), mirroring `st_parse_playlist_panel_video`.
  static MediaTrack? parsePlaylistPanelVideo(Map<String, dynamic> p) {
    final vid = (p['videoId'] ?? '').toString().trim();
    if (!isValidVideoId(vid)) return null;
    final title = runsText(p['title']).trim();
    if (title.isEmpty) return null;

    final longByline = p['longBylineText'];
    final shortByline = p['shortBylineText'];
    final longRuns = (longByline is Map<String, dynamic> &&
            longByline['runs'] is List)
        ? longByline['runs'] as List
        : ((shortByline is Map<String, dynamic> && shortByline['runs'] is List)
            ? shortByline['runs'] as List
            : const <dynamic>[]);

    final artists = <String>[];
    var album = '';
    for (final r in longRuns) {
      if (r is! Map<String, dynamic>) continue;
      final txt = (r['text'] ?? '').toString().trim();
      if (txt.isEmpty || txt == '•' || txt == '·' || txt == '&' || txt == ',') {
        continue;
      }
      final pt = _nestedStr(r, const [
        'navigationEndpoint',
        'browseEndpoint',
        'browseEndpointContextSupportedConfigs',
        'browseEndpointContextMusicConfig',
        'pageType',
      ]);
      if (pt == 'MUSIC_PAGE_TYPE_ARTIST' ||
          pt == 'MUSIC_PAGE_TYPE_USER_CHANNEL') {
        if (!artists.contains(txt)) artists.add(txt);
      } else if (pt == 'MUSIC_PAGE_TYPE_ALBUM' && album.isEmpty) {
        album = txt;
      }
    }

    String artist;
    if (artists.isNotEmpty) {
      artist = artists.join(', ');
    } else {
      final shortTxt = runsText(shortByline);
      final firstSeg = shortTxt.split(RegExp(r'\s*[•·]\s*')).first.trim();
      artist = firstSeg.isNotEmpty ? firstSeg : 'YouTube Music';
    }

    var durSec = parseDurationText(runsText(p['lengthText']));
    if (durSec == 0) {
      final lenA11y = _nestedStr(
        p,
        const ['lengthText', 'accessibility', 'accessibilityData', 'label'],
      );
      durSec = parseAccessibilityDuration(lenA11y);
    }
    if (durSec == 0) {
      durSec = int.tryParse((p['lengthSeconds'] ?? '').toString()) ?? 0;
    }
    if (durSec > 0) {
      rememberDuration(vid, durSec);
    } else {
      durSec = cachedDurationFor(vid);
    }
    final art = pickThumbnail(p['thumbnail'], videoId: vid);

    return MediaTrack(
      id: 'ytm_$vid',
      videoId: vid,
      title: title,
      artist: artist,
      album: album,
      provider: TrackProvider.ytmusic,
      artworkUrl: art,
      durationSec: durSec,
      accentSeed: vid.codeUnits.fold<int>(0, (a, b) => a + b),
    );
  }

  /// Extracts a YT Music `next` radio continuation token if present.
  static String _extractRadioContinuationToken(Map<String, dynamic> payload) {
    final conts = <Map<String, dynamic>>[];
    collectRenderers(payload, 'nextRadioContinuationData', conts, limit: 4);
    for (final c in conts) {
      final token = (c['continuation'] ?? '').toString().trim();
      if (token.isNotEmpty) return token;
    }
    final generic = <Map<String, dynamic>>[];
    collectRenderers(payload, 'nextContinuationData', generic, limit: 4);
    for (final c in generic) {
      final token = (c['continuation'] ?? '').toString().trim();
      if (token.isNotEmpty) return token;
    }
    return '';
  }

  /// Parses a YouTube Music `next` Up Next / Radio initial or continuation
  /// payload with 1:1 fidelity to official YouTube Music:
  /// - Extracts ONLY `primaryRenderer` from `playlistPanelVideoWrapperRenderer`
  ///   (never duplicating video counterparts as separate recommendations).
  /// - Extracts `automixPreviewVideoRenderer` (`watchPlaylistEndpoint`) so
  ///   album/playlist queues transition seamlessly into neural automix.
  /// - Extracts `nextRadioContinuationData` for drift-free infinite pagination.
  /// - Extracts `subHeaderChipCloud` radio tuner chips (`All`, `Popular`,
  ///   `Discover`, `Deep cuts`, `Workout`, genre/decade filters).
  /// - Extracts the `MPTRt_` Related tab browseId.
  static YtmRadioPage parseRadioResponse(
    Map<String, dynamic> payload, {
    String seedVideoId = '',
    String fallbackPlaylistId = '',
    String fallbackVisitorData = '',
  }) {
    final cleanSeed = seedVideoId.trim();
    final respVisitor =
        _nestedStr(payload, const ['responseContext', 'visitorData']).trim();
    final visitorData =
        respVisitor.isNotEmpty ? respVisitor : fallbackVisitorData.trim();

    Map<String, dynamic>? panel;
    Map<String, dynamic>? queueRenderer;

    final contPanel = _nestedMap(
      payload,
      const ['continuationContents', 'playlistPanelContinuation'],
    );
    if (contPanel != null) {
      panel = contPanel;
    } else {
      final tabs = _nestedList(
        payload,
        const [
          'contents',
          'singleColumnMusicWatchNextResultsRenderer',
          'tabbedRenderer',
          'watchNextTabbedResultsRenderer',
          'tabs',
        ],
      );
      if (tabs != null) {
        for (final t in tabs) {
          if (t is! Map<String, dynamic>) continue;
          final qr = _nestedMap(
            t,
            const ['tabRenderer', 'content', 'musicQueueRenderer'],
          );
          if (qr != null) {
            queueRenderer = qr;
            panel = _nestedMap(qr, const ['content', 'playlistPanelRenderer']);
            break;
          }
        }
      }
    }

    final seen = <String>{if (cleanSeed.isNotEmpty) cleanSeed};
    final tracks = <MediaTrack>[];
    var automixPlaylistId = '';
    var automixParams = '';

    void acceptPanelVideo(dynamic raw) {
      if (raw is! Map<String, dynamic>) return;
      final parsed = parsePlaylistPanelVideo(raw);
      final vid = (parsed?.videoId ?? '').trim();
      if (parsed != null && vid.isNotEmpty && seen.add(vid)) {
        tracks.add(parsed);
      }
    }

    final rawContents = panel?['contents'];
    if (rawContents is List) {
      for (final entry in rawContents) {
        if (entry is! Map<String, dynamic>) continue;
        final direct = entry['playlistPanelVideoRenderer'];
        if (direct is Map<String, dynamic>) {
          acceptPanelVideo(direct);
          continue;
        }
        // Official YT Music wraps Song + Music Video counterpart pairs inside
        // playlistPanelVideoWrapperRenderer. Only primaryRenderer is queued.
        final wrapper = entry['playlistPanelVideoWrapperRenderer'];
        if (wrapper is Map<String, dynamic>) {
          final primary = _nestedMap(
            wrapper,
            const ['primaryRenderer', 'playlistPanelVideoRenderer'],
          );
          acceptPanelVideo(primary);
          continue;
        }
        final automix = entry['automixPreviewVideoRenderer'];
        if (automix is Map<String, dynamic>) {
          final wp = _nestedMap(automix, const [
            'content',
            'automixPlaylistVideoRenderer',
            'navigationEndpoint',
            'watchPlaylistEndpoint',
          ]);
          if (wp != null) {
            final pid = (wp['playlistId'] ?? '').toString().trim();
            final prm = (wp['params'] ?? '').toString().trim();
            if (pid.isNotEmpty && automixPlaylistId.isEmpty) {
              automixPlaylistId = pid;
              automixParams = prm;
            }
          }
        }
      }
    } else {
      // Fallback for non-standard/compact payloads (still skipping counterpartRenderer).
      final panelItems = <Map<String, dynamic>>[];
      collectRenderers(
        payload,
        'playlistPanelVideoRenderer',
        panelItems,
        limit: 60,
      );
      for (final p in panelItems) {
        acceptPanelVideo(p);
      }
    }

    final contToken = _extractRadioContinuationToken(panel ?? payload);
    var playlistId = (panel?['playlistId'] ?? '').toString().trim();
    if (playlistId.isEmpty) {
      playlistId = fallbackPlaylistId.trim();
    }

    // Parse Up Next tuner chips (All, Popular, Discover, Deep cuts, Party...)
    final tunerChips = <YtmRadioTunerChip>[];
    final seenChips = <String>{};
    final rawChips = _nestedList(
      queueRenderer ?? payload,
      const ['subHeaderChipCloud', 'chipCloudRenderer', 'chips'],
    );
    if (rawChips != null) {
      for (final c in rawChips) {
        if (c is! Map<String, dynamic>) continue;
        final chip = c['chipCloudChipRenderer'];
        if (chip is! Map<String, dynamic>) continue;
        final label = runsText(chip['text']).trim();
        if (label.isEmpty || !seenChips.add(label.toLowerCase())) continue;
        final watchEp = _nestedMap(chip, const [
              'navigationEndpoint',
              'queueUpdateCommand',
              'fetchContentsCommand',
              'watchEndpoint',
            ]) ??
            _nestedMap(chip, const ['navigationEndpoint', 'watchEndpoint']);
        final chipPlaylistId = (watchEp?['playlistId'] ?? '').toString().trim();
        final chipParams = (watchEp?['params'] ?? '').toString().trim();
        final isSelected = chip['isSelected'] == true;
        tunerChips.add(
          YtmRadioTunerChip(
            label: label,
            playlistId: chipPlaylistId,
            params: chipParams,
            isSelected: isSelected,
          ),
        );
      }
    }

    // Parse MPTRt_ Related tab browseId
    var relatedBrowseId = '';
    final tabs = <Map<String, dynamic>>[];
    collectRenderers(payload, 'tabRenderer', tabs, limit: 10);
    for (final tb in tabs) {
      final bid = _nestedStr(
        tb,
        const ['endpoint', 'browseEndpoint', 'browseId'],
      ).trim();
      if (bid.startsWith('MPTRt_')) {
        relatedBrowseId = bid;
        break;
      }
    }

    return YtmRadioPage(
      tracks: tracks,
      continuationToken: contToken,
      playlistId: playlistId,
      relatedBrowseId: relatedBrowseId,
      tunerChips: tunerChips,
      automixPlaylistId: automixPlaylistId,
      automixParams: automixParams,
      visitorData: visitorData,
    );
  }

  /// Parses YouTube Music's `MPTRt_` Related tab response, strictly prioritizing
  /// the `"You might also like"` neural recommendation shelf and excluding
  /// `"Other performances"` (live/cover/remix duplicates of the exact same song).
  static List<MediaTrack> parseRelatedTabResponse(
    Map<String, dynamic> relJson, {
    String excludeVideoId = '',
    int limit = 25,
  }) {
    final seen = <String>{
      if (excludeVideoId.trim().isNotEmpty) excludeVideoId.trim(),
    };
    final prioritized = <MediaTrack>[];
    final secondary = <MediaTrack>[];

    final sections = _nestedList(
          relJson,
          const ['contents', 'sectionListRenderer', 'contents'],
        ) ??
        const <dynamic>[];

    void extractTracksFromShelf(
      Map<String, dynamic> shelf,
      List<MediaTrack> dest,
    ) {
      final items = shelf['contents'];
      if (items is! List) return;
      for (final row in items) {
        if (row is! Map<String, dynamic>) continue;
        final resp = row['musicResponsiveListItemRenderer'];
        if (resp is Map<String, dynamic>) {
          final parsed = parseResponsiveItem(resp);
          final vid = (parsed?.videoId ?? '').trim();
          if (parsed != null && vid.isNotEmpty && seen.add(vid)) {
            dest.add(parsed);
          }
        }
      }
    }

    if (sections.isNotEmpty) {
      for (final sec in sections) {
        if (sec is! Map<String, dynamic>) continue;
        final shelf = sec['musicCarouselShelfRenderer'] ??
            sec['musicShelfRenderer'];
        if (shelf is! Map<String, dynamic>) continue;
        final header = shelf['header'];
        final basic = header is Map<String, dynamic>
            ? (header['musicCarouselShelfBasicHeaderRenderer'] ??
                header['musicShelfBasicHeaderRenderer'])
            : null;
        final title = (basic is Map<String, dynamic>
                ? runsText(basic['title'])
                : runsText(shelf['title']))
            .trim()
            .toLowerCase();

        // Skip duplicate performances/covers of the same song.
        if (title.contains('other performance') ||
            title.contains('other version') ||
            title.contains('cover')) {
          continue;
        }
        if (title.contains('you might also like') ||
            title.contains('similar') ||
            title.contains('recommended song')) {
          extractTracksFromShelf(shelf, prioritized);
        } else {
          extractTracksFromShelf(shelf, secondary);
        }
      }
    } else {
      final respItems = <Map<String, dynamic>>[];
      collectRenderers(
        relJson,
        'musicResponsiveListItemRenderer',
        respItems,
        limit: 40,
      );
      for (final ri in respItems) {
        final parsed = parseResponsiveItem(ri);
        final vid = (parsed?.videoId ?? '').trim();
        if (parsed != null && vid.isNotEmpty && seen.add(vid)) {
          prioritized.add(parsed);
        }
      }
    }

    return <MediaTrack>[...prioritized, ...secondary].take(limit).toList();
  }

  /// Fetches tracks from YouTube Music's `MPTRt_` Related tab (`You might also
  /// like`), excluding `"Other performances"` duplicates.
  Future<List<MediaTrack>> fetchRelatedTabTracks(
    String relatedBrowseId, {
    String excludeVideoId = '',
    String? visitorData,
    int limit = 25,
  }) async {
    final cleanBid = relatedBrowseId.trim();
    if (cleanBid.isEmpty) return const [];
    final relJson = await _postYtm(
      'browse',
      <String, dynamic>{'browseId': cleanBid},
      visitorDataOverride: visitorData,
    );
    if (relJson == null) return const [];
    return parseRelatedTabResponse(
      relJson,
      excludeVideoId: excludeVideoId,
      limit: limit,
    );
  }

  /// Fetches a stateful YouTube Music Up Next / Radio page (`YtmRadioPage`)
  /// matching official `music.youtube.com/youtubei/v1/next` behavior:
  /// - Supports initial song radio (`RDAMVM<videoId>`, `params: 'wAEB'`,
  ///   `tunerSettingValue: 'AUTOMIX_SETTING_NORMAL'`).
  /// - Supports drift-free continuation pagination (`continuationToken`).
  /// - Supports official Up Next tuner chip filtering (`playlistId` + `params`).
  Future<YtmRadioPage> fetchRadioSession({
    String videoId = '',
    String? playlistId,
    String? params,
    String? continuationToken,
    String? visitorData,
    bool forceRefresh = false,
  }) async {
    final cleanCont = (continuationToken ?? '').trim();
    final cleanVid = videoId.trim();
    final cleanPid = (playlistId ?? '').trim();
    final cleanParams = (params ?? '').trim();

    // 1. Continuation page on an active neural radio session
    if (cleanCont.isNotEmpty) {
      final pageJson = await _postYtm(
        'next',
        <String, dynamic>{
          'continuation': cleanCont,
          if (cleanPid.isNotEmpty) 'playlistId': cleanPid,
          'isAudioOnly': true,
          'enablePersistentPlaylistPanel': true,
        },
        visitorDataOverride: visitorData,
      );
      if (pageJson == null) {
        return YtmRadioPage(
          playlistId: cleanPid,
          visitorData: visitorData ?? '',
        );
      }
      return parseRadioResponse(
        pageJson,
        seedVideoId: cleanVid,
        fallbackPlaylistId: cleanPid,
        fallbackVisitorData: visitorData ?? '',
      );
    }

    // 2. Tuned radio chip update (e.g. Popular, Discover, Deep cuts, Workout)
    if (cleanPid.isNotEmpty && cleanParams.isNotEmpty) {
      final tunedJson = await _postYtm(
        'next',
        <String, dynamic>{
          if (isValidVideoId(cleanVid)) 'videoId': cleanVid,
          'playlistId': cleanPid,
          'params': cleanParams,
          'isAudioOnly': true,
          'enablePersistentPlaylistPanel': true,
        },
        visitorDataOverride: visitorData,
      );
      if (tunedJson == null) {
        return YtmRadioPage(
          playlistId: cleanPid,
          visitorData: visitorData ?? '',
        );
      }
      return parseRadioResponse(
        tunedJson,
        seedVideoId: cleanVid,
        fallbackPlaylistId: cleanPid,
        fallbackVisitorData: visitorData ?? '',
      );
    }

    // 3. Initial RDAMVM song radio (or custom playlist radio with automix)
    if (!isValidVideoId(cleanVid) && cleanPid.isEmpty) {
      return const YtmRadioPage();
    }
    final resolvedPid =
        cleanPid.isNotEmpty ? cleanPid : 'RDAMVM$cleanVid';
    final cacheKey = '$cleanVid|$resolvedPid|$cleanParams';
    final cached = _radioSessionCache[cacheKey];
    if (!forceRefresh && cached != null && cached.isValid) {
      return cached.value;
    }

    final nextJson = await _postYtm(
      'next',
      <String, dynamic>{
        if (isValidVideoId(cleanVid)) 'videoId': cleanVid,
        'playlistId': resolvedPid,
        'params': cleanParams.isNotEmpty ? cleanParams : 'wAEB',
        'isAudioOnly': true,
        'enablePersistentPlaylistPanel': true,
        'tunerSettingValue': 'AUTOMIX_SETTING_NORMAL',
      },
      visitorDataOverride: visitorData,
    );
    if (nextJson == null) return const YtmRadioPage();

    var page = parseRadioResponse(
      nextJson,
      seedVideoId: cleanVid,
      fallbackPlaylistId: resolvedPid,
      fallbackVisitorData: visitorData ?? '',
    );

    // If a non-RDAMVM playlist returned an automixPreviewVideoRenderer, follow
    // it automatically to append genuine YouTube Music Automix suggestions.
    if (page.tracks.length < 10 && page.hasAutomix) {
      final automixJson = await _postYtm(
        'next',
        <String, dynamic>{
          if (isValidVideoId(cleanVid)) 'videoId': cleanVid,
          'playlistId': page.automixPlaylistId,
          if (page.automixParams.isNotEmpty) 'params': page.automixParams,
          'isAudioOnly': true,
          'enablePersistentPlaylistPanel': true,
        },
        visitorDataOverride:
            page.visitorData.isNotEmpty ? page.visitorData : visitorData,
      );
      if (automixJson != null) {
        final automixPage = parseRadioResponse(
          automixJson,
          seedVideoId: cleanVid,
          fallbackPlaylistId: page.automixPlaylistId,
          fallbackVisitorData: page.visitorData,
        );
        final seen = <String>{
          if (cleanVid.isNotEmpty) cleanVid,
          for (final t in page.tracks)
            if ((t.videoId ?? '').isNotEmpty) t.videoId!,
        };
        final merged = <MediaTrack>[
          ...page.tracks,
          for (final t in automixPage.tracks)
            if ((t.videoId ?? '').isNotEmpty && seen.add(t.videoId!)) t,
        ];
        page = YtmRadioPage(
          tracks: merged,
          continuationToken: automixPage.continuationToken.isNotEmpty
              ? automixPage.continuationToken
              : page.continuationToken,
          playlistId: automixPage.playlistId.isNotEmpty
              ? automixPage.playlistId
              : page.playlistId,
          relatedBrowseId: page.relatedBrowseId.isNotEmpty
              ? page.relatedBrowseId
              : automixPage.relatedBrowseId,
          tunerChips: page.tunerChips.isNotEmpty
              ? page.tunerChips
              : automixPage.tunerChips,
          automixPlaylistId: page.automixPlaylistId,
          automixParams: page.automixParams,
          visitorData: automixPage.visitorData.isNotEmpty
              ? automixPage.visitorData
              : page.visitorData,
        );
      }
    }

    if (page.tracks.isNotEmpty) {
      _radioSessionCache[cacheKey] = _CacheEntry<YtmRadioPage>(
        page,
        DateTime.now().millisecondsSinceEpoch + 30 * 60 * 1000,
      );
    }
    return page;
  }

  /// Latest stateful [YtmRadioPage] metadata (continuation token, tuner chips,
  /// active radio playlistId, `MPTRt_` related browseId, and session
  /// `visitorData`) recorded for a given seed `videoId`.
  YtmRadioPage? lastRadioSessionFor(String videoId) {
    final cleanId = videoId.trim();
    if (cleanId.isEmpty) return null;
    return _lastRadioPages[cleanId];
  }

  final Map<String, YtmRadioPage> _lastRadioPages = {};

  /// Fetches YouTube Music neural `RDAMVM<videoId>` radio recommendations,
  /// following InnerTube radio continuations and `MPTRt_` `"You might also
  /// like"` tabs so Up Next queues match YouTube Music's full neural mixes.
  Future<List<MediaTrack>> fetchRadioTracks(
    String videoId, {
    int limit = 25,
    bool forceRefresh = false,
  }) async {
    final cleanId = videoId.trim();
    if (!isValidVideoId(cleanId)) return const [];
    final targetLimit = limit.clamp(1, 60);

    final cached = _radioCache[cleanId];
    if (!forceRefresh &&
        cached != null &&
        cached.isValid &&
        cached.value.length >= targetLimit) {
      return cached.value.take(targetLimit).toList();
    }

    final initial = await fetchRadioSession(
      videoId: cleanId,
      forceRefresh: forceRefresh,
    );
    if (initial.tracks.isEmpty &&
        !initial.hasContinuation &&
        initial.relatedBrowseId.isEmpty) {
      return const [];
    }

    final seen = <String>{cleanId};
    final tracks = <MediaTrack>[];
    for (final t in initial.tracks) {
      final vid = (t.videoId ?? '').trim();
      if (vid.isNotEmpty && seen.add(vid)) {
        tracks.add(t);
      }
    }

    // Follow InnerTube radio continuations (up to 2 hops) using the exact same
    // session visitorData if page 1 returned fewer items than requested.
    final usedTokens = <String>{};
    var contToken = initial.continuationToken;
    var activeVisitor = initial.visitorData;
    var hop = 0;
    while (tracks.length < targetLimit &&
        contToken.isNotEmpty &&
        usedTokens.add(contToken) &&
        hop < 2) {
      hop++;
      final page = await fetchRadioSession(
        videoId: cleanId,
        playlistId: initial.playlistId,
        continuationToken: contToken,
        visitorData: activeVisitor,
      );
      final before = tracks.length;
      for (final t in page.tracks) {
        final vid = (t.videoId ?? '').trim();
        if (vid.isNotEmpty && seen.add(vid)) {
          tracks.add(t);
        }
      }
      if (tracks.length == before) break;
      contToken = page.continuationToken;
      if (page.visitorData.isNotEmpty) activeVisitor = page.visitorData;
    }

    // Supplement with MPTRt_ "You might also like" shelf if still below target.
    if (tracks.length < targetLimit && initial.relatedBrowseId.isNotEmpty) {
      final related = await fetchRelatedTabTracks(
        initial.relatedBrowseId,
        excludeVideoId: cleanId,
        visitorData: activeVisitor,
        limit: targetLimit - tracks.length,
      );
      for (final t in related) {
        final vid = (t.videoId ?? '').trim();
        if (vid.isNotEmpty && seen.add(vid)) {
          tracks.add(t);
        }
      }
    }

    _lastRadioPages[cleanId] = YtmRadioPage(
      tracks: tracks,
      continuationToken: contToken,
      playlistId: initial.playlistId,
      relatedBrowseId: initial.relatedBrowseId,
      tunerChips: initial.tunerChips,
      automixPlaylistId: initial.automixPlaylistId,
      automixParams: initial.automixParams,
      visitorData: activeVisitor,
    );

    if (tracks.isNotEmpty) {
      _radioCache[cleanId] = _CacheEntry<List<MediaTrack>>(
        tracks,
        DateTime.now().millisecondsSinceEpoch + 30 * 60 * 1000,
      );
    }
    return tracks.take(targetLimit).toList();
  }

  /// Parses a YouTube Music `FEmusic_home` initial or continuation InnerTube
  /// response into its exact mood/activity chips, rich shelves (Quick picks /
  /// Song mixes 4-row columns, Albums, Playlists, Mixes, Videos, Artists),
  /// continuation token, and session `visitorData`.
  static YtmHomeFeedPage parseYtmHomeResponse(Map<String, dynamic> json) {
    final visitorData = _nestedStr(
      json,
      const ['responseContext', 'visitorData'],
    );

    Map<String, dynamic>? sectionList;
    final contList = _nestedMap(
      json,
      const ['continuationContents', 'sectionListContinuation'],
    );
    if (contList != null) {
      sectionList = contList;
    } else {
      final tabs = _nestedList(
        json,
        const ['contents', 'singleColumnBrowseResultsRenderer', 'tabs'],
      );
      if (tabs != null) {
        for (final tab in tabs) {
          if (tab is! Map<String, dynamic>) continue;
          final slr = _nestedMap(
            tab,
            const ['tabRenderer', 'content', 'sectionListRenderer'],
          );
          if (slr != null) {
            sectionList = slr;
            break;
          }
        }
      }
    }

    if (sectionList == null) {
      return YtmHomeFeedPage(visitorData: visitorData);
    }

    // 1. Parse official YouTube Music mood/activity chips (Energize, Relax, etc.)
    final chips = <YtmHomeChip>[];
    final seenChips = <String>{};
    final rawChips = _nestedList(
      sectionList,
      const ['header', 'chipCloudRenderer', 'chips'],
    );
    if (rawChips != null) {
      for (final entry in rawChips) {
        if (entry is! Map<String, dynamic>) continue;
        final chip = entry['chipCloudChipRenderer'];
        if (chip is! Map<String, dynamic>) continue;
        final label = runsText(chip['text']).trim();
        final params = _nestedStr(
          chip,
          const ['navigationEndpoint', 'browseEndpoint', 'params'],
        ).trim();
        if (label.isNotEmpty &&
            params.isNotEmpty &&
            seenChips.add(label.toLowerCase())) {
          chips.add(YtmHomeChip(label: label, params: params));
        }
      }
    }

    // 2. Parse nextContinuationData token for endless Home scrolling
    String? continuationToken;
    final continuations = sectionList['continuations'];
    if (continuations is List) {
      for (final c in continuations) {
        if (c is! Map<String, dynamic>) continue;
        final tok = _nestedStr(
          c,
          const ['nextContinuationData', 'continuation'],
        ).trim();
        if (tok.isNotEmpty) {
          continuationToken = tok;
          break;
        }
      }
    }

    // 3. Parse every carousel / immersive shelf in exact YouTube Music order
    final shelves = <MusicShelf>[];
    final rawContents = sectionList['contents'];
    if (rawContents is List) {
      for (final entry in rawContents) {
        if (entry is! Map<String, dynamic>) continue;
        final shelfMap = entry['musicCarouselShelfRenderer'] ??
            entry['musicImmersiveCarouselShelfRenderer'];
        if (shelfMap is! Map<String, dynamic>) continue;

        final header = shelfMap['header'];
        final basic = header is Map<String, dynamic>
            ? (header['musicCarouselShelfBasicHeaderRenderer'] ??
                header['musicImmersiveCarouselShelfBasicHeaderRenderer'])
            : null;
        final title = basic is Map<String, dynamic>
            ? runsText(basic['title']).trim()
            : '';
        final strapline = basic is Map<String, dynamic>
            ? runsText(basic['strapline']).trim()
            : '';
        final moreBrowseId = basic is Map<String, dynamic>
            ? _nestedStr(
                basic,
                const [
                  'moreContentButton',
                  'buttonRenderer',
                  'navigationEndpoint',
                  'browseEndpoint',
                  'browseId',
                ],
              ).trim()
            : '';
        if (title.isEmpty) continue;

        final shelfContents = shelfMap['contents'];
        if (shelfContents is! List || shelfContents.isEmpty) continue;

        final numPerColRaw = shelfMap['numItemsPerColumn'];
        final numPerCol = numPerColRaw is int
            ? numPerColRaw
            : int.tryParse(numPerColRaw?.toString() ?? '') ?? 0;

        final items = <YtmHomeCardItem>[];
        final tracks = <MediaTrack>[];
        final seenItemKeys = <String>{};
        var responsiveCount = 0;

        for (final row in shelfContents) {
          if (row is! Map<String, dynamic>) continue;
          final resp = row['musicResponsiveListItemRenderer'];
          final twoRow = row['musicTwoRowItemRenderer'];

          if (resp is Map<String, dynamic>) {
            final parsed = parseResponsiveItem(resp);
            if (parsed != null &&
                (parsed.videoId ?? '').isNotEmpty &&
                seenItemKeys.add('v:${parsed.videoId!}')) {
              responsiveCount++;
              tracks.add(parsed);
              items.add(
                YtmHomeCardItem(
                  id: parsed.id,
                  title: parsed.title,
                  subtitle: parsed.album.isNotEmpty
                      ? '${parsed.artist} • ${parsed.album}'
                      : parsed.artist,
                  artworkUrl: parsed.artworkUrl,
                  kind: YtmHomeItemKind.song,
                  videoId: parsed.videoId!,
                  track: parsed,
                ),
              );
            }
          } else if (twoRow is Map<String, dynamic>) {
            final item = parseTwoRowHomeItem(twoRow);
            if (item != null &&
                seenItemKeys.add('${item.kind.name}:${item.id}')) {
              items.add(item);
              if (item.track != null) {
                tracks.add(item.track!);
              }
            }
          }
        }

        if (items.isEmpty) continue;
        final isQuickPicks = numPerCol >= 3 ||
            (responsiveCount > 0 && responsiveCount == items.length);

        shelves.add(
          MusicShelf(
            title: title,
            subtitle: strapline,
            tracks: tracks,
            items: items,
            layout: isQuickPicks
                ? YtmShelfLayout.quickPicksColumns
                : YtmShelfLayout.carousel,
            moreBrowseId: moreBrowseId,
          ),
        );
      }
    }

    return YtmHomeFeedPage(
      chips: chips,
      shelves: shelves,
      continuationToken: continuationToken,
      visitorData: visitorData,
    );
  }

  /// Parses any `musicTwoRowItemRenderer` inside `FEmusic_home` (song, music
  /// video, album, community playlist, mix, or artist).
  static YtmHomeCardItem? parseTwoRowHomeItem(Map<String, dynamic> item) {
    final title = runsText(item['title']).trim();
    if (title.isEmpty) return null;
    final subtitle = runsText(item['subtitle']).trim();

    final videoId = _nestedStr(
      item,
      const ['navigationEndpoint', 'watchEndpoint', 'videoId'],
    ).trim();
    final browseId = _nestedStr(
      item,
      const ['navigationEndpoint', 'browseEndpoint', 'browseId'],
    ).trim();
    final pageType = _nestedStr(
      item,
      const [
        'navigationEndpoint',
        'browseEndpoint',
        'browseEndpointContextSupportedConfigs',
        'browseEndpointContextMusicConfig',
        'pageType',
      ],
    ).trim();
    var playlistId = _nestedStr(
      item,
      const ['navigationEndpoint', 'watchPlaylistEndpoint', 'playlistId'],
    ).trim();
    if (playlistId.isEmpty) {
      playlistId = _nestedStr(
        item,
        const ['navigationEndpoint', 'watchEndpoint', 'playlistId'],
      ).trim();
    }
    if (playlistId.isEmpty) {
      playlistId = _nestedStr(
        item,
        const [
          'thumbnailOverlay',
          'musicItemThumbnailOverlayRenderer',
          'content',
          'musicPlayButtonRenderer',
          'playNavigationEndpoint',
          'watchPlaylistEndpoint',
          'playlistId',
        ],
      ).trim();
    }

    final aspectRatio = (item['aspectRatio'] ?? '').toString();
    final isLandscape = aspectRatio ==
        'MUSIC_TWO_ROW_ITEM_THUMBNAIL_ASPECT_RATIO_RECTANGLE_16_9';
    final artwork = pickThumbnail(
      item['thumbnailRenderer'],
      videoId: isValidVideoId(videoId) ? videoId : '',
    );

    if (isValidVideoId(videoId)) {
      final track = parseTwoRowItem(item);
      return YtmHomeCardItem(
        id: 'ytm_$videoId',
        title: title,
        subtitle:
            subtitle.isNotEmpty ? subtitle : (track?.artist ?? 'YouTube Music'),
        artworkUrl: artwork.isNotEmpty ? artwork : (track?.artworkUrl ?? ''),
        kind: isLandscape ? YtmHomeItemKind.video : YtmHomeItemKind.song,
        videoId: videoId,
        playlistId: playlistId,
        isLandscape: isLandscape,
        track: track,
      );
    }

    if (browseId.isEmpty && playlistId.isEmpty) return null;

    final YtmHomeItemKind kind;
    if (pageType == 'MUSIC_PAGE_TYPE_ARTIST' || browseId.startsWith('UC')) {
      kind = YtmHomeItemKind.artist;
    } else if (pageType == 'MUSIC_PAGE_TYPE_ALBUM' ||
        browseId.startsWith('MPREb_')) {
      kind = YtmHomeItemKind.album;
    } else {
      kind = YtmHomeItemKind.playlist;
    }

    final itemId = browseId.isNotEmpty ? browseId : playlistId;
    return YtmHomeCardItem(
      id: itemId,
      title: title,
      subtitle: subtitle,
      artworkUrl: artwork,
      kind: kind,
      browseId: browseId,
      playlistId: playlistId,
      isLandscape: isLandscape,
    );
  }

  /// Batch-fetches durations (in seconds) for YouTube Music [videoIds] that
  /// came from Home shelves or TwoRow cards lacking duration metadata.
  ///
  /// Uses InnerTube `next` with `videoIds` (anonymous queue) so up to 40 tracks
  /// resolve in a single fast request, with a small bounded fallback for any
  /// omitted video IDs.
  Future<Map<String, int>> fetchMissingDurations(
    Iterable<String> videoIds,
  ) async {
    final resolved = <String, int>{};
    final missing = <String>[];
    final seen = <String>{};

    for (final raw in videoIds) {
      final vid = raw.trim();
      if (!isValidVideoId(vid) || !seen.add(vid)) continue;
      final cached = cachedDurationFor(vid);
      if (cached > 0) {
        resolved[vid] = cached;
      } else {
        missing.add(vid);
      }
    }
    if (missing.isEmpty) return resolved;

    void extractFromPayload(Map<String, dynamic>? payload) {
      if (payload == null) return;
      final panels = <Map<String, dynamic>>[];
      collectRenderers(payload, 'playlistPanelVideoRenderer', panels, limit: 80);
      for (final p in panels) {
        final parsed = parsePlaylistPanelVideo(p);
        final vid = parsed?.videoId;
        if (parsed != null && vid != null && parsed.durationSec > 0) {
          rememberDuration(vid, parsed.durationSec);
          resolved[vid] = parsed.durationSec;
        }
      }
    }

    // 1. Primary: batch `next` with `videoIds` (40 tracks per single HTTP call).
    for (var i = 0; i < missing.length; i += 40) {
      final chunk = missing.sublist(i, math.min(i + 40, missing.length));
      try {
        final payload = await _postYtm(
          'next',
          <String, dynamic>{
            'videoIds': chunk,
            'isAudioOnly': true,
            'enablePersistentPlaylistPanel': true,
          },
        );
        extractFromPayload(payload);
      } catch (_) {}
    }

    // 2. Bounded fallback for any IDs omitted by batch `next` (up to 8 IDs,
    // 4 in-flight at a time) using lightweight per-video `next`.
    final stillMissing = missing
        .where((vid) => (resolved[vid] ?? 0) <= 0)
        .take(8)
        .toList(growable: false);
    for (var i = 0; i < stillMissing.length; i += 4) {
      final batch = stillMissing.sublist(
        i,
        math.min(i + 4, stillMissing.length),
      );
      await Future.wait(
        batch.map((vid) async {
          try {
            final payload = await _postYtm(
              'next',
              <String, dynamic>{
                'videoId': vid,
                'playlistId': 'RDAMVM$vid',
                'isAudioOnly': true,
                'enablePersistentPlaylistPanel': true,
              },
            );
            extractFromPayload(payload);
          } catch (_) {}
        }),
      );
    }

    return resolved;
  }

  /// Fetches YouTube Music's real `FEmusic_home` feed (initial page + optional
  /// page-2 expansion, mood-chip filtered feed, or endless scroll continuation).
  Future<YtmHomeFeedPage> fetchYtmHomePage({
    String? chipParams,
    String? continuationToken,
    String? visitorData,
    bool forceRefresh = false,
  }) async {
    final cleanChip = chipParams?.trim() ?? '';
    final cleanCont = continuationToken?.trim() ?? '';

    // 1. Continuation page (endless Home scroll)
    if (cleanCont.isNotEmpty) {
      final json = await _postYtm(
        'browse',
        const <String, dynamic>{},
        queryParams: <String, String>{
          'ctoken': cleanCont,
          'continuation': cleanCont,
          'type': 'next',
        },
        visitorDataOverride: visitorData,
      );
      if (json == null) {
        return YtmHomeFeedPage(visitorData: visitorData ?? '');
      }
      final page = parseYtmHomeResponse(json);
      return YtmHomeFeedPage(
        chips: page.chips,
        shelves: page.shelves,
        continuationToken: page.continuationToken,
        visitorData: page.visitorData.isNotEmpty
            ? page.visitorData
            : (visitorData ?? ''),
      );
    }

    // 2. Mood / Activity chip filtered Home feed (Energize, Relax, Workout...)
    if (cleanChip.isNotEmpty) {
      final cached = _ytmMoodChipCache[cleanChip];
      if (!forceRefresh && cached != null && cached.isValid) {
        return cached.value;
      }
      final json = await _postYtm('browse', <String, dynamic>{
        'browseId': 'FEmusic_home',
        'params': cleanChip,
      });
      if (json == null) return const YtmHomeFeedPage();
      final page = parseYtmHomeResponse(json);
      if (page.shelves.isNotEmpty) {
        _ytmMoodChipCache[cleanChip] = _CacheEntry<YtmHomeFeedPage>(
          page,
          DateTime.now().millisecondsSinceEpoch + 10 * 60 * 1000,
        );
      }
      return page;
    }

    // 3. Main FEmusic_home feed (auto-chains page 2 if page 1 has < 4 shelves)
    if (forceRefresh) {
      _homeCache = null;
      _ytmHomePageCache = null;
      _personalizedHomeCache.clear();
    } else if (_ytmHomePageCache != null && _ytmHomePageCache!.isValid) {
      return _ytmHomePageCache!.value;
    }

    final json1 = await _postYtm('browse', const <String, dynamic>{
      'browseId': 'FEmusic_home',
    });
    if (json1 == null) return const YtmHomeFeedPage();

    final page = parseYtmHomeResponse(json1);
    final mergedShelves = <MusicShelf>[...page.shelves];
    var nextToken = page.continuationToken;
    var activeVisitor = page.visitorData;

    if (mergedShelves.length < 4 && nextToken != null && nextToken.isNotEmpty) {
      final json2 = await _postYtm(
        'browse',
        const <String, dynamic>{},
        queryParams: <String, String>{
          'ctoken': nextToken,
          'continuation': nextToken,
          'type': 'next',
        },
        visitorDataOverride: activeVisitor,
      );
      if (json2 != null) {
        final page2 = parseYtmHomeResponse(json2);
        final seenTitles =
            mergedShelves.map((s) => s.title.toLowerCase()).toSet();
        for (final s in page2.shelves) {
          if (seenTitles.add(s.title.toLowerCase()) ||
              s.layout == YtmShelfLayout.quickPicksColumns) {
            mergedShelves.add(s);
          }
        }
        nextToken = page2.continuationToken;
        if (page2.visitorData.isNotEmpty) {
          activeVisitor = page2.visitorData;
        }
      }
    }

    final result = YtmHomeFeedPage(
      chips: page.chips,
      shelves: mergedShelves,
      continuationToken: nextToken,
      visitorData: activeVisitor,
    );

    if (result.shelves.isNotEmpty) {
      _lastHomePageMeta = result;
      _ytmHomePageCache = _CacheEntry<YtmHomeFeedPage>(
        result,
        DateTime.now().millisecondsSinceEpoch + 10 * 60 * 1000,
      );
    }
    return result;
  }

  /// Fetch YouTube Music Home shelves (`FEmusic_home`), optionally weaving in
  /// personalized neural `RDAMVM` + genre/artist shelves without hiding real
  /// YouTube Music Home shelves.
  Future<List<MusicShelf>> fetchHomeShelves({
    UserTasteProfile? profile,
    bool forceRefresh = false,
  }) async {
    if (!forceRefresh && _homeCache != null && _homeCache!.isValid) {
      return _homeCache!.value;
    }

    final realHome = await fetchYtmHomePage(forceRefresh: forceRefresh);
    if (realHome.shelves.isNotEmpty || realHome.chips.isNotEmpty) {
      _lastHomePageMeta = realHome;
    }
    final shelves = <MusicShelf>[...realHome.shelves];

    if (profile != null && profile.isPersonalized) {
      final personalizedShelves = await _fetchPersonalizedHomeShelves(
        profile,
        forceRefresh: forceRefresh,
      );
      if (personalizedShelves.isNotEmpty) {
        final quickPicksPersonalized = personalizedShelves.firstWhere(
          (s) => s.layout == YtmShelfLayout.quickPicksColumns,
          orElse: () => personalizedShelves.first,
        );
        final others = personalizedShelves
            .where((s) => !identical(s, quickPicksPersonalized))
            .toList(growable: false);

        // If FEmusic_home already returned a generic cold-start Quick picks /
        // Song mixes shelf, replace it with our multi-seed neural Quick picks
        // shelf so the top of Home reflects the user's real listening graph.
        final coldQuickIdx = shelves.indexWhere(
          (s) =>
              s.layout == YtmShelfLayout.quickPicksColumns ||
              s.title.toLowerCase() == 'quick picks' ||
              s.title.toLowerCase() == 'song mixes',
        );
        if (quickPicksPersonalized.tracks.isNotEmpty) {
          if (coldQuickIdx >= 0) {
            shelves[coldQuickIdx] = quickPicksPersonalized;
          } else {
            shelves.insert(0, quickPicksPersonalized);
          }
        }

        final existingTitles =
            shelves.map((s) => s.title.toLowerCase()).toSet();
        final insertAt = shelves.length >= 2 ? 2 : shelves.length;
        var offset = 0;
        for (final ps in others.take(2)) {
          if (existingTitles.add(ps.title.toLowerCase())) {
            shelves.insert(insertAt + offset, ps);
            offset++;
          }
        }
      }
    }

    // Fallback: trending song queries only if FEmusic_home returned nothing
    if (shelves.isEmpty) {
      final fallbackResults = await Future.wait<List<MediaTrack>>([
        search('top hits official audio', filter: 'songs', limit: 16),
        search('late night pop r&b chill', filter: 'songs', limit: 12),
      ]);
      if (fallbackResults[0].isNotEmpty) {
        shelves.add(
          MusicShelf(
            title: "Today's biggest hits",
            subtitle: 'YouTube Music',
            tracks: fallbackResults[0],
          ),
        );
      }
      if (fallbackResults[1].isNotEmpty) {
        shelves.add(
          MusicShelf(
            title: 'Quick picks',
            subtitle: 'Start radio from a song',
            tracks: fallbackResults[1],
            layout: YtmShelfLayout.quickPicksColumns,
          ),
        );
      }
    } else if (shelves.every((s) => s.tracks.isEmpty)) {
      // Cold-start FEmusic_home can occasionally return only album/playlist
      // shelves (e.g. New releases). Ensure Home always has playable Quick picks
      // tracks so Speed Dial renders full song tiles immediately.
      final quickFallback = await search(
        'top hits official audio',
        filter: 'songs',
        limit: 16,
      ).catchError((_) => const <MediaTrack>[]);
      final cleanTracks = quickFallback.where(isCleanSingleTrack).toList();
      if (cleanTracks.isNotEmpty) {
        shelves.insert(
          0,
          MusicShelf(
            title: 'Quick picks',
            subtitle: 'Start radio from a song',
            tracks: cleanTracks,
            items: [
              for (final tr in cleanTracks)
                YtmHomeCardItem(
                  id: tr.id,
                  title: tr.title,
                  subtitle: tr.album.isNotEmpty
                      ? '${tr.artist} • ${tr.album}'
                      : tr.artist,
                  artworkUrl: tr.artworkUrl,
                  kind: YtmHomeItemKind.song,
                  videoId: tr.videoId ?? '',
                  track: tr,
                ),
            ],
            layout: YtmShelfLayout.quickPicksColumns,
          ),
        );
      }
    }

    if (shelves.isNotEmpty) {
      _homeCache = _CacheEntry<List<MusicShelf>>(
        shelves,
        DateTime.now().millisecondsSinceEpoch + 10 * 60 * 1000,
      );
    }
    return shelves;
  }

  /// Pure YouTube Music multi-seed neural recommendation ranker.
  ///
  /// Intersects YouTube Music's own `RDAMVM` radio and `MPTRt_` `"You might
  /// also like"` neighborhoods across the user's top weighted seeds:
  /// - Rewards multi-seed collaborative co-occurrence (songs appearing across
  ///   multiple seed radios get a strong consensus multiplier).
  /// - Applies reciprocal rank decay within each YTM radio list scaled by the
  ///   seed's behavioral affinity weight (replays, completions, likes, recency).
  /// - Suppresses early-skipped tracks and seed tracks themselves.
  /// - Applies artist familiarity weighting plus artist-diversity spacing
  ///   (max [maxPerArtist] per shelf, avoiding consecutive same-artist runs).
  static List<MediaTrack> rankMultiSeedRecommendations({
    required List<({WeightedTasteSeed seed, List<MediaTrack> radioTracks})>
        seedRadios,
    List<MediaTrack> relatedTracks = const [],
    UserTasteProfile profile = const UserTasteProfile(),
    Set<String> excludeVideoIds = const {},
    int maxResults = 16,
    int maxPerArtist = 2,
    bool preferDiscovery = false,
  }) {
    final seedIds = <String>{
      for (final sr in seedRadios) sr.seed.videoId.trim(),
      ...excludeVideoIds,
      ...profile.suppressedVideoIds,
    };

    final candidates = <String, ({
      MediaTrack track,
      double baseScore,
      int seedHits,
    })>{};

    void accumulate(MediaTrack tr, double weight, int rank, {bool countAsSeed = true}) {
      final vid = (tr.videoId ?? '').trim();
      if (vid.isEmpty || seedIds.contains(vid)) return;
      if (!isCleanSingleTrack(tr)) return;

      final rankDecay = 1.0 / (1.0 + 0.14 * rank);
      final delta = weight * rankDecay;
      final prev = candidates[vid];
      if (prev != null) {
        candidates[vid] = (
          track: prev.track,
          baseScore: prev.baseScore + delta,
          seedHits: prev.seedHits + (countAsSeed ? 1 : 0),
        );
      } else {
        candidates[vid] = (
          track: tr,
          baseScore: delta,
          seedHits: countAsSeed ? 1 : 0,
        );
      }
    }

    for (final entry in seedRadios) {
      final w = entry.seed.weight.clamp(0.5, 10.0);
      final seenInSeed = <String>{};
      for (var i = 0; i < entry.radioTracks.length; i++) {
        final tr = entry.radioTracks[i];
        final vid = (tr.videoId ?? '').trim();
        if (vid.isEmpty || !seenInSeed.add(vid)) continue;
        accumulate(tr, w, i);
      }
    }

    if (relatedTracks.isNotEmpty) {
      final topWeight = seedRadios.isNotEmpty
          ? seedRadios.first.seed.weight.clamp(0.8, 8.0) * 0.85
          : 2.0;
      for (var i = 0; i < relatedTracks.length; i++) {
        accumulate(relatedTracks[i], topWeight, i, countAsSeed: true);
      }
    }

    if (candidates.isEmpty) return const [];

    final scored = <({MediaTrack track, double score, String primaryArtist})>[];
    for (final entry in candidates.entries) {
      final vid = entry.key;
      final item = entry.value;
      // Multi-seed collaborative filtering consensus boost
      final consensusMult = 1.0 + 0.65 * (item.seedHits - 1).clamp(0, 4);
      var score = item.baseScore * consensusMult;

      final artists = UserTasteProfiler.extractArtists(item.track.artist);
      final primaryArtist = artists.isNotEmpty ? artists.first.toLowerCase() : '';
      final affinity = primaryArtist.isNotEmpty
          ? (profile.artistAffinity[primaryArtist] ?? 0.0)
          : 0.0;

      if (preferDiscovery) {
        // Discovery shelves lift novel artists that co-occur in YTM neural space
        if (affinity <= 0.1) {
          score *= 1.25;
        } else {
          score *= 0.88;
        }
      } else if (affinity > 0) {
        score += math.min(1.6, affinity * 0.12);
      }

      // Gently deprioritize tracks heard in the most recent few plays so Quick
      // Picks feels alive rather than echoing the last 5 minutes verbatim.
      if (profile.recentHistoryVideoIds.contains(vid)) {
        score *= preferDiscovery ? 0.45 : 0.72;
      }

      scored.add(
        (
          track: item.track,
          score: score,
          primaryArtist: primaryArtist,
        ),
      );
    }

    scored.sort((a, b) => b.score.compareTo(a.score));

    // Greedy diversity pass: respect maxPerArtist and avoid consecutive tracks
    // by the same primary artist whenever another candidate is available.
    final selected = <MediaTrack>[];
    final artistCounts = <String, int>{};
    final remaining = List.of(scored);
    var lastArtist = '';

    while (selected.length < maxResults && remaining.isNotEmpty) {
      var pickIdx = -1;
      for (var i = 0; i < remaining.length; i++) {
        final a = remaining[i].primaryArtist;
        final cnt = a.isEmpty ? 0 : (artistCounts[a] ?? 0);
        if (cnt >= maxPerArtist) continue;
        if (a.isNotEmpty && a == lastArtist) continue;
        pickIdx = i;
        break;
      }
      if (pickIdx == -1) {
        // Relax consecutive rule, still respecting maxPerArtist
        for (var i = 0; i < remaining.length; i++) {
          final a = remaining[i].primaryArtist;
          final cnt = a.isEmpty ? 0 : (artistCounts[a] ?? 0);
          if (cnt < maxPerArtist) {
            pickIdx = i;
            break;
          }
        }
      }
      if (pickIdx == -1) break;
      final chosen = remaining.removeAt(pickIdx);
      selected.add(chosen.track);
      if (chosen.primaryArtist.isNotEmpty) {
        artistCounts[chosen.primaryArtist] =
            (artistCounts[chosen.primaryArtist] ?? 0) + 1;
        lastArtist = chosen.primaryArtist;
      }
    }

    return selected;
  }

  /// Builds YouTube Music-grade personalized Home shelves driven directly by
  /// YouTube Music's own multi-seed neural `RDAMVM` + `MPTRt_` `"You might also
  /// like"` recommendation graphs (falling back to genre/artist search only
  /// when the user has zero YouTube videoId seeds).
  Future<List<MusicShelf>> _fetchPersonalizedHomeShelves(
    UserTasteProfile profile, {
    bool forceRefresh = false,
  }) async {
    final sigKey = profile.sig;
    final cached = _personalizedHomeCache[sigKey];
    if (!forceRefresh && cached != null && cached.isValid) {
      return cached.value;
    }

    final primaryGenre =
        profile.genres.isNotEmpty ? genreQueryProfile(profile.genres[0]) : null;
    final topArtist = profile.artists.isNotEmpty ? profile.artists[0] : '';

    final effectiveSeeds = profile.weightedSeeds.isNotEmpty
        ? profile.weightedSeeds.take(4).toList(growable: false)
        : [
            for (var i = 0; i < profile.seeds.length && i < 4; i++)
              WeightedTasteSeed(
                videoId: profile.seeds[i],
                weight: 3.0 - i * 0.4,
              ),
          ];

    // 1. Fetch real YouTube Music neural RDAMVM sessions for up to 4 seeds in parallel.
    final seedPages = effectiveSeeds.isEmpty
        ? const <YtmRadioPage>[]
        : await Future.wait<YtmRadioPage>(
            effectiveSeeds.map(
              (s) => fetchRadioSession(
                videoId: s.videoId,
                forceRefresh: forceRefresh,
              ).catchError((_) => const YtmRadioPage()),
            ),
          );

    // 2. Also fetch MPTRt_ "You might also like" for the #1 seed (zero text-search bias!)
    final relatedTasks = <Future<List<MediaTrack>>>[];
    if (seedPages.isNotEmpty && seedPages.first.relatedBrowseId.isNotEmpty) {
      relatedTasks.add(
        fetchRelatedTabTracks(
          seedPages.first.relatedBrowseId,
          excludeVideoId: effectiveSeeds.first.videoId,
          visitorData: seedPages.first.visitorData,
          limit: 20,
        ).catchError((_) => const <MediaTrack>[]),
      );
    }
    final relatedLists = relatedTasks.isEmpty
        ? const <List<MediaTrack>>[]
        : await Future.wait<List<MediaTrack>>(relatedTasks);
    final topSeedRelated =
        relatedLists.isNotEmpty ? relatedLists.first : const <MediaTrack>[];

    final seedRadios = <({WeightedTasteSeed seed, List<MediaTrack> radioTracks})>[
      for (var i = 0; i < effectiveSeeds.length && i < seedPages.length; i++)
        if (seedPages[i].tracks.isNotEmpty)
          (seed: effectiveSeeds[i], radioTracks: seedPages[i].tracks),
    ];

    final shelves = <MusicShelf>[];
    final usedVids = <String>{};

    // Shelf 1: Quick picks (4-row YT Music columns from multi-seed neural intersection)
    var quickPicks = rankMultiSeedRecommendations(
      seedRadios: seedRadios,
      relatedTracks: topSeedRelated,
      profile: profile,
      maxResults: 16,
      maxPerArtist: 2,
    );

    // Fallback ONLY when user has no YouTube videoId seeds (e.g. local-only library)
    if (quickPicks.isEmpty) {
      final fallbackQuery = primaryGenre != null
          ? primaryGenre.songs
          : (topArtist.isNotEmpty ? '$topArtist songs' : 'trending hits');
      final fallback = await search(fallbackQuery, filter: 'songs', limit: 16)
          .catchError((_) => const <MediaTrack>[]);
      quickPicks = fallback.where(isCleanSingleTrack).take(16).toList();
    }

    if (quickPicks.isNotEmpty) {
      for (final tr in quickPicks) {
        final vid = (tr.videoId ?? '').trim();
        if (vid.isNotEmpty) usedVids.add(vid);
      }
      shelves.add(
        MusicShelf(
          title: 'Quick picks',
          subtitle: 'Start radio from a song',
          tracks: quickPicks,
          items: [
            for (final tr in quickPicks)
              YtmHomeCardItem(
                id: tr.id,
                title: tr.title,
                subtitle: tr.album.isNotEmpty
                    ? '${tr.artist} • ${tr.album}'
                    : tr.artist,
                artworkUrl: tr.artworkUrl,
                kind: YtmHomeItemKind.song,
                videoId: tr.videoId ?? '',
                track: tr,
              ),
          ],
          layout: YtmShelfLayout.quickPicksColumns,
        ),
      );
    }

    // Shelf 2: Because you listen to <TopArtist> (neural seed radio matching top artist + MPTRt_)
    if (topArtist.isNotEmpty) {
      final topArtistLow = topArtist.toLowerCase();
      final artistSeedRadios = seedRadios
          .where((sr) => sr.seed.artist.toLowerCase().contains(topArtistLow))
          .toList(growable: false);
      var artistPicks = rankMultiSeedRecommendations(
        seedRadios: artistSeedRadios.isNotEmpty ? artistSeedRadios : seedRadios.take(1).toList(),
        relatedTracks: topSeedRelated,
        profile: profile,
        excludeVideoIds: usedVids,
        maxResults: 12,
        maxPerArtist: 3,
      );
      if (artistPicks.length < 6) {
        final supplement = await search(topArtist, filter: 'songs', limit: 12)
            .catchError((_) => const <MediaTrack>[]);
        final localSeen = <String>{
          ...usedVids,
          for (final t in artistPicks)
            if ((t.videoId ?? '').isNotEmpty) t.videoId!,
        };
        artistPicks = <MediaTrack>[
          ...artistPicks,
          for (final tr in supplement)
            if ((tr.videoId ?? '').isNotEmpty &&
                isCleanSingleTrack(tr) &&
                localSeen.add(tr.videoId!))
              tr,
        ].take(12).toList();
      }
      if (artistPicks.isNotEmpty) {
        for (final tr in artistPicks) {
          final vid = (tr.videoId ?? '').trim();
          if (vid.isNotEmpty) usedVids.add(vid);
        }
        shelves.add(
          MusicShelf(
            title: 'Because you listen to $topArtist',
            subtitle: 'SIMILAR TO YOUR PLAYS',
            tracks: artistPicks,
          ),
        );
      }
    }

    // Shelf 3: Mixed for you / Discovery (novel co-occurring tracks from neural graph)
    final discoveryPicks = rankMultiSeedRecommendations(
      seedRadios: seedRadios,
      relatedTracks: topSeedRelated,
      profile: profile,
      excludeVideoIds: usedVids,
      maxResults: 12,
      maxPerArtist: 2,
      preferDiscovery: true,
    );
    if (discoveryPicks.isNotEmpty) {
      shelves.add(
        MusicShelf(
          title: primaryGenre != null
              ? '${primaryGenre.label} Mix for you'
              : 'Mixed for you',
          subtitle: 'TAILORED DISCOVERY',
          tracks: discoveryPicks,
        ),
      );
    }

    if (shelves.isNotEmpty) {
      _personalizedHomeCache[sigKey] = _CacheEntry<List<MusicShelf>>(
        shelves,
        DateTime.now().millisecondsSinceEpoch + 10 * 60 * 1000,
      );
    }
    return shelves;
  }

  /// Extracts the InnerTube search continuation token from either an initial
  /// `search` response (`musicShelfRenderer.continuations`) or a follow-up
  /// continuation response (`continuationContents.musicShelfContinuation`).
  static String? extractSearchContinuation(Map<String, dynamic> root) {
    String? found;

    void walk(dynamic node, int depth) {
      if (found != null || depth > 18) return;
      if (node is Map) {
        final continuations = node['continuations'];
        if (continuations is List) {
          for (final entry in continuations) {
            if (entry is Map) {
              final nextData = entry['nextContinuationData'];
              if (nextData is Map) {
                final tok = (nextData['continuation'] ?? '').toString().trim();
                if (tok.isNotEmpty) {
                  found = tok;
                  return;
                }
              }
              final reloadData = entry['reloadContinuationData'];
              if (reloadData is Map) {
                final tok =
                    (reloadData['continuation'] ?? '').toString().trim();
                if (tok.isNotEmpty) {
                  found = tok;
                  return;
                }
              }
            }
          }
        }
        final contItem = node['continuationItemRenderer'];
        if (contItem is Map) {
          final endpoint = contItem['continuationEndpoint'];
          if (endpoint is Map) {
            final cmd = endpoint['continuationCommand'];
            if (cmd is Map) {
              final tok = (cmd['token'] ?? '').toString().trim();
              if (tok.isNotEmpty) {
                found = tok;
                return;
              }
            }
          }
        }
        for (final v in node.values) {
          walk(v, depth + 1);
          if (found != null) return;
        }
      } else if (node is List) {
        for (final v in node) {
          walk(v, depth + 1);
          if (found != null) return;
        }
      }
    }

    walk(root, 0);
    return found;
  }

  /// Extracts a spelling correction query (`showingResultsForRenderer` or
  /// `didYouMeanRenderer`) from an InnerTube `search` response if present.
  static String? extractCorrectedQuery(Map<String, dynamic> root) {
    String? found;
    void walk(dynamic node, int depth) {
      if (found != null || depth > 14) return;
      if (node is Map) {
        for (final key in const [
          'showingResultsForRenderer',
          'didYouMeanRenderer',
        ]) {
          final r = node[key];
          if (r is Map) {
            final corrected = runsText(r['correctedQuery']).trim();
            if (corrected.isNotEmpty) {
              found = corrected;
              return;
            }
          }
        }
        for (final v in node.values) {
          walk(v, depth + 1);
          if (found != null) return;
        }
      } else if (node is List) {
        for (final v in node) {
          walk(v, depth + 1);
          if (found != null) return;
        }
      }
    }

    walk(root, 0);
    return found;
  }

  static final RegExp _nonMusicNoiseRe = RegExp(
    r'\b(tutorial|gameplay|walkthrough|unboxing|review|minecraft|roblox|fortnite|reaction|interview|podcast|trailer|movie|episode|full movie|clip|meme|tiktok compilation|shorts|how to|vs)\b',
    caseSensitive: false,
  );

  static final RegExp _musicBoostRe = RegExp(
    r'\b(song|lyrics|audio|official|remix|acoustic|live|cover|sped up|slowed|instrumental|karaoke|album|feat|ft|music|mv|version|session)\b',
    caseSensitive: false,
  );

  /// Smart YouTube-style ranking & deduplication that merges InnerTube YTM
  /// music suggestions with real-time YouTube global autocomplete queries.
  static List<String> rankSmartSuggestions({
    required String query,
    required List<String> ytmKeywords,
    required List<String> ytGlobalKeywords,
    int maxResults = 10,
  }) {
    final qLower = query.trim().toLowerCase();
    if (qLower.isEmpty) return const [];
    final qTokens = qLower
        .split(RegExp(r'\s+'))
        .where((t) => t.isNotEmpty)
        .toList(growable: false);

    final scored = <String, ({String text, double score})>{};

    void addCandidate(String raw, {required bool fromYtm, required int rank}) {
      final cleaned = raw.trim().replaceAll(RegExp(r'\s+'), ' ');
      if (cleaned.isEmpty) return;
      final lower = cleaned.toLowerCase();

      var score = fromYtm ? 120.0 : 92.0;
      score -= rank * (fromYtm ? 4.5 : 5.0);

      if (lower == qLower) {
        score += 12.0;
      } else if (lower.startsWith(qLower)) {
        // Exact prefix completion (most natural YouTube search bar feel)
        score += 34.0;
        // Prefer concise, natural completions over huge tails
        final extraLen = lower.length - qLower.length;
        if (extraLen <= 28) score += 8.0;
      } else {
        // Multi-word / typo-tolerant token coverage
        var matchedTokens = 0;
        for (final tok in qTokens) {
          if (lower.contains(tok)) matchedTokens++;
        }
        if (qTokens.isNotEmpty) {
          score += (matchedTokens / qTokens.length) * 24.0;
        }
      }

      if (fromYtm) {
        score += 10.0;
      } else {
        if (_musicBoostRe.hasMatch(lower)) score += 14.0;
        if (_nonMusicNoiseRe.hasMatch(lower) &&
            !_nonMusicNoiseRe.hasMatch(qLower)) {
          score -= 48.0;
        }
      }

      final prev = scored[lower];
      if (prev == null || score > prev.score) {
        // If both InnerTube YTM and YouTube global returned the same phrase,
        // consensus bonus lifts it to the top!
        final consensusBonus = prev != null ? 18.0 : 0.0;
        scored[lower] = (
          text: prev != null && fromYtm ? cleaned : (prev?.text ?? cleaned),
          score: (prev != null
                  ? (score > prev.score ? score : prev.score)
                  : score) +
              consensusBonus,
        );
      }
    }

    for (var i = 0; i < ytmKeywords.length; i++) {
      addCandidate(ytmKeywords[i], fromYtm: true, rank: i);
    }
    for (var i = 0; i < ytGlobalKeywords.length; i++) {
      addCandidate(ytGlobalKeywords[i], fromYtm: false, rank: i);
    }

    final sorted = scored.values.toList()
      ..sort((a, b) => b.score.compareTo(a.score));
    return sorted.take(maxResults).map((e) => e.text).toList(growable: false);
  }

  /// Paginated YouTube Music track search (`songs` or `videos`) supporting
  /// endless InnerTube continuation scrolling.
  Future<YtmSearchPage<MediaTrack>> searchPage(
    String query, {
    String filter = 'songs',
    String? continuationToken,
    int limit = 30,
  }) async {
    final cleanQ = query.trim();
    final hasCont =
        continuationToken != null && continuationToken.trim().isNotEmpty;
    if (!hasCont && cleanQ.isEmpty) {
      return const YtmSearchPage<MediaTrack>(items: []);
    }
    final clampedLimit = limit.clamp(1, 60);
    final normFilter = filter.toLowerCase();
    final isVideoFilter = normFilter == 'videos';

    if (hasCont) {
      final token = continuationToken.trim();
      final json = await _postYtm(
        'search',
        <String, dynamic>{'continuation': token},
      );
      if (json == null) {
        return const YtmSearchPage<MediaTrack>(items: []);
      }
      final results = parseSearchPageTracks(
        json,
        includeVideos: isVideoFilter,
        limit: clampedLimit,
      );
      return YtmSearchPage<MediaTrack>(
        items: results,
        continuationToken: extractSearchContinuation(json),
      );
    }

    if (normFilter == 'songs') {
      // Run YouTube Music's unfiltered mixed search alongside the paginated
      // Songs tab so the promoted Top Result card (`musicCardShelfRenderer`)
      // and partial-title hits always lead the results without losing paging.
      final responses = await Future.wait<Map<String, dynamic>?>([
        _postYtm('search', <String, dynamic>{'query': cleanQ})
            .timeout(const Duration(seconds: 6))
            .catchError((_) => null),
        _postYtm(
          'search',
          <String, dynamic>{'query': cleanQ, 'params': _paramsSongs},
        ),
      ]);
      final allJson = responses[0];
      final songsJson = responses[1];
      if (allJson == null && songsJson == null) {
        return const YtmSearchPage<MediaTrack>(items: []);
      }

      final results = <MediaTrack>[];
      final seen = <String>{};

      if (allJson != null) {
        final topTracks = parseSearchPageTracks(
          allJson,
          includeVideos: false,
          limit: 6,
          strictMusicOnly: true,
        );
        for (final t in topTracks) {
          final vid = t.videoId ?? '';
          if (vid.isNotEmpty && seen.add(vid)) {
            results.add(t);
            if (results.length >= clampedLimit) break;
          }
        }
      }

      if (songsJson != null && results.length < clampedLimit) {
        final songTracks = parseSearchPageTracks(
          songsJson,
          includeVideos: false,
          limit: clampedLimit,
        );
        for (final t in songTracks) {
          final vid = t.videoId ?? '';
          if (vid.isNotEmpty && seen.add(vid)) {
            results.add(t);
            if (results.length >= clampedLimit) break;
          }
        }
      }

      final nextCont = songsJson != null
          ? extractSearchContinuation(songsJson)
          : (allJson != null ? extractSearchContinuation(allJson) : null);
      final corrected = (allJson != null ? extractCorrectedQuery(allJson) : null) ??
          (songsJson != null ? extractCorrectedQuery(songsJson) : null);

      return YtmSearchPage<MediaTrack>(
        items: results,
        continuationToken: nextCont,
        correctedQuery: corrected,
      );
    }

    final payload = <String, dynamic>{'query': cleanQ};
    final params = searchParamsForFilter(normFilter);
    if (params != null) {
      payload['params'] = params;
    }

    final json = await _postYtm('search', payload);
    if (json == null) {
      return const YtmSearchPage<MediaTrack>(items: []);
    }

    final results = parseSearchPageTracks(
      json,
      includeVideos: isVideoFilter,
      limit: clampedLimit,
      strictMusicOnly: normFilter == 'all',
    );
    final nextCont = extractSearchContinuation(json);
    final corrected = extractCorrectedQuery(json);

    return YtmSearchPage<MediaTrack>(
      items: results,
      continuationToken: nextCont,
      correctedQuery: corrected,
    );
  }

  /// Search YouTube Music directly (`music.youtube.com/youtubei/v1/search`).
  Future<List<MediaTrack>> search(
    String query, {
    String filter = 'songs',
    int limit = 20,
  }) async {
    final cleanQ = query.trim();
    if (cleanQ.isEmpty) return const [];
    final clampedLimit = limit.clamp(1, 40);
    final cacheKey =
        '${filter.toLowerCase()}|${cleanQ.toLowerCase()}|$clampedLimit';
    final cached = _searchCache[cacheKey];
    if (cached != null && cached.isValid) {
      return cached.value;
    }

    final page = await searchPage(cleanQ, filter: filter, limit: clampedLimit);
    final results = page.items;

    if (results.isNotEmpty) {
      _searchCache[cacheKey] = _CacheEntry<List<MediaTrack>>(
        results,
        DateTime.now().millisecondsSinceEpoch + 5 * 60 * 1000,
      );
    }
    return results;
  }

  /// Live YouTube Music search suggestions (`music/get_search_suggestions`).
  ///
  /// Uses YouTube Music's own `WEB_REMIX` `music/get_search_suggestions` as the
  /// authoritative source — preserving YouTube Music's exact keyword order and
  /// direct entity matches (songs, artists, albums, playlists) without diluting
  /// them with regular YouTube video queries. Only falls back to YouTube
  /// autocomplete when YTM returns < 4 keywords (e.g. severe typos).
  Future<YtmInstantSuggestions> fetchSearchSuggestions(String input) async {
    final cleanQ = input.trim();
    if (cleanQ.isEmpty) return const YtmInstantSuggestions.empty();

    final cacheKey = cleanQ.toLowerCase();
    final cached = _suggestionCache[cacheKey];
    if (cached != null && cached.isValid) {
      return cached.value;
    }

    var json = await _postYtm('music/get_search_suggestions', {'input': cleanQ})
        .catchError((_) => null);

    var parsed = json != null
        ? parseSearchSuggestionsResponse(json, query: cleanQ)
        : YtmInstantSuggestions.empty(cleanQ);

    // If InnerTube returned empty (e.g. cold/expired visitorData), retry once
    // with a fresh native music.youtube.com WEB_REMIX visitorData token.
    if (parsed.isEmpty) {
      final freshVisitor = await getVisitorData(forceRefresh: true);
      if (freshVisitor.isNotEmpty) {
        json = await _postYtm(
          'music/get_search_suggestions',
          {'input': cleanQ},
          visitorDataOverride: freshVisitor,
        ).catchError((_) => null);
        if (json != null) {
          parsed = parseSearchSuggestionsResponse(json, query: cleanQ);
        }
      }
    }

    // Preserve YouTube Music's EXACT keyword ranking whenever YTM returned
    // full suggestions (>= 4). Only supplement with YouTube autocomplete on
    // sparse/misspelled queries, keeping YTM keywords pinned in exact order.
    var finalKeywords = parsed.keywords;
    if (finalKeywords.length < 4 && cleanQ.length >= 2) {
      final fallback = await _fetchYoutubeKeywordFallback(cleanQ)
          .catchError((_) => const <String>[]);
      if (fallback.isNotEmpty) {
        if (finalKeywords.isEmpty) {
          finalKeywords = rankSmartSuggestions(
            query: cleanQ,
            ytmKeywords: const [],
            ytGlobalKeywords: fallback,
            maxResults: 8,
          );
        } else {
          final rankedSupplements = rankSmartSuggestions(
            query: cleanQ,
            ytmKeywords: const [],
            ytGlobalKeywords: fallback,
            maxResults: 8,
          );
          final seen = finalKeywords.map((k) => k.toLowerCase()).toSet();
          finalKeywords = <String>[
            ...finalKeywords,
            for (final s in rankedSupplements)
              if (seen.add(s.toLowerCase())) s,
          ].take(8).toList(growable: false);
        }
      }
    }

    // Preserve direct YTM entity matches verbatim. Only run a lightweight
    // entity backfill when YTM returned ZERO entities at all (e.g. typo query).
    var topSongs = parsed.topSongs.take(3).toList();
    var topArtists = parsed.topArtists.take(2).toList();
    final topAlbums = parsed.topAlbums.take(2).toList();
    final topPlaylists = parsed.topPlaylists.take(2).toList();

    if (topSongs.isEmpty && cleanQ.length >= 2) {
      final entityQuery =
          finalKeywords.isNotEmpty ? finalKeywords.first : cleanQ;
      final page = await searchPage(entityQuery, filter: 'all', limit: 5)
          .catchError((_) => const YtmSearchPage<MediaTrack>(items: []));
      topSongs = page.items.take(3).toList();
      if (topArtists.isEmpty && cleanQ.length >= 3) {
        topArtists = (await searchArtists(entityQuery, limit: 1)
                .catchError((_) => const <YtmArtistResult>[]))
            .take(1)
            .toList();
      }
    }

    parsed = YtmInstantSuggestions(
      query: cleanQ,
      keywords: finalKeywords,
      topSongs: topSongs,
      topArtists: topArtists,
      topAlbums: topAlbums,
      topPlaylists: topPlaylists,
    );

    if (!parsed.isEmpty) {
      _suggestionCache[cacheKey] = _CacheEntry<YtmInstantSuggestions>(
        parsed,
        DateTime.now().millisecondsSinceEpoch + 3 * 60 * 1000,
      );
    }
    return parsed;
  }

  Future<List<String>> _fetchYoutubeKeywordFallback(
    String query, {
    String ds = 'yt',
    bool musicHint = false,
  }) async {
    try {
      final res = await _dio.get<String>(
        'https://suggestqueries-clients6.youtube.com/complete/search',
        queryParameters: <String, dynamic>{
          'client': 'firefox',
          'ds': ds,
          'hl': 'en',
          'q': musicHint ? '$query song' : query,
        },
        options: Options(
          headers: const <String, String>{'User-Agent': ytmUa},
          receiveTimeout: const Duration(seconds: 4),
        ),
      );
      if ((res.statusCode ?? 0) != 200 || (res.data ?? '').isEmpty) {
        return const [];
      }
      final decoded = jsonDecode(res.data!);
      if (decoded is List && decoded.length > 1 && decoded[1] is List) {
        return (decoded[1] as List<dynamic>)
            .map((e) => e.toString().trim())
            .where((s) => s.isNotEmpty)
            .take(12)
            .toList();
      }
    } catch (_) {
      // Non-fatal fallback.
    }
    return const [];
  }

  /// Paginated YouTube Music Artists search (`params: _paramsArtists`).
  Future<YtmSearchPage<YtmArtistResult>> searchArtistsPage(
    String query, {
    String? continuationToken,
    int limit = 25,
  }) async {
    final cleanQ = query.trim();
    final hasCont =
        continuationToken != null && continuationToken.trim().isNotEmpty;
    if (!hasCont && cleanQ.isEmpty) {
      return const YtmSearchPage<YtmArtistResult>(items: []);
    }
    final clampedLimit = limit.clamp(1, 50);

    final json = await _postYtm(
      'search',
      hasCont
          ? <String, dynamic>{'continuation': continuationToken.trim()}
          : <String, dynamic>{'query': cleanQ, 'params': _paramsArtists},
    );
    if (json == null) return const YtmSearchPage<YtmArtistResult>(items: []);

    final renderers = <Map<String, dynamic>>[];
    collectRenderers(
      json,
      'musicResponsiveListItemRenderer',
      renderers,
      limit: clampedLimit * 2,
    );

    final results = <YtmArtistResult>[];
    final seen = <String>{};
    for (final r in renderers) {
      final artist = parseArtistItem(r);
      if (artist != null) {
        final dedupKey = artist.browseId.isNotEmpty
            ? artist.browseId
            : artist.name.toLowerCase();
        if (seen.add(dedupKey)) {
          results.add(artist);
          if (results.length >= clampedLimit) break;
        }
      }
    }

    return YtmSearchPage<YtmArtistResult>(
      items: results,
      continuationToken: extractSearchContinuation(json),
      correctedQuery: hasCont ? null : extractCorrectedQuery(json),
    );
  }

  /// Search YouTube Music Artists (`params: _paramsArtists`).
  Future<List<YtmArtistResult>> searchArtists(
    String query, {
    int limit = 20,
  }) async {
    final cleanQ = query.trim();
    if (cleanQ.isEmpty) return const [];
    final clampedLimit = limit.clamp(1, 30);
    final cacheKey = '${cleanQ.toLowerCase()}|$clampedLimit';
    final cached = _artistSearchCache[cacheKey];
    if (cached != null && cached.isValid) {
      return cached.value;
    }

    final page = await searchArtistsPage(cleanQ, limit: clampedLimit);
    final results = page.items;

    if (results.isNotEmpty) {
      _artistSearchCache[cacheKey] = _CacheEntry<List<YtmArtistResult>>(
        results,
        DateTime.now().millisecondsSinceEpoch + 5 * 60 * 1000,
      );
    }
    return results;
  }

  /// Synchronously peeks a cached [YtmArtistResult] resolved from [artistName].
  YtmArtistResult? peekCachedArtistByName(String artistName) {
    final clean = artistName.trim().toLowerCase();
    if (clean.isEmpty) return null;
    final cached = _artistByNameCache[clean];
    if (cached != null && cached.isValid) return cached.value;
    return null;
  }

  /// Synchronously peeks a cached [YtmArtistChannelData] by [browseId] or
  /// [artistName] so opening an already-played artist renders with zero delay.
  YtmArtistChannelData? peekCachedArtistChannel({
    String browseId = '',
    String artistName = '',
  }) {
    final cleanId = browseId.trim();
    if (cleanId.isNotEmpty) {
      final direct = _artistChannelCache[cleanId];
      if (direct != null && direct.isValid) return direct.value;
    }
    final resolved = peekCachedArtistByName(artistName);
    if (resolved != null && resolved.browseId.trim().isNotEmpty) {
      final byName = _artistChannelCache[resolved.browseId.trim()];
      if (byName != null && byName.isValid) return byName.value;
    }
    return null;
  }

  /// Seeds an artist channel entry into memory caches for unit/widget tests.
  @visibleForTesting
  void seedArtistChannelForTest(
    YtmArtistChannelData data, {
    String artistName = '',
  }) {
    final exp = DateTime.now().millisecondsSinceEpoch + _artistCacheTtlMs;
    _artistChannelCache[data.browseId] = _CacheEntry<YtmArtistChannelData>(
      data,
      exp,
    );
    final names = <String>{
      if (data.name.trim().isNotEmpty) data.name.trim().toLowerCase(),
      if (artistName.trim().isNotEmpty) artistName.trim().toLowerCase(),
    };
    for (final n in names) {
      _artistByNameCache[n] = _CacheEntry<YtmArtistResult>(
        YtmArtistResult(
          browseId: data.browseId,
          name: data.name,
          subtitle: data.subscribersText.isNotEmpty
              ? '${data.subscribersText} subscribers'
              : 'Artist',
          artworkUrl: data.artworkUrl,
        ),
        exp,
      );
    }
  }

  /// Synchronously peeks cached tracks for an artist's `Show all` endpoint.
  List<MediaTrack>? peekCachedBrowseTracks(
    String browseId, {
    String params = '',
    int limit = 1000,
  }) {
    final cleanId = browseId.trim();
    if (cleanId.isEmpty) return null;
    final cacheKey = 'browse:$cleanId:${params.trim()}:$limit';
    final cached = _browseTracksCache[cacheKey];
    if (cached != null && cached.isValid) return cached.value;
    return null;
  }

  /// Resolves a YouTube Music artist channel match from a display [artistName].
  /// Prefers exact case-insensitive matches, then normalized punctuation matches,
  /// then prefix/substring matches.
  Future<YtmArtistResult?> resolveArtistByName(String artistName) =>
      _nameFlights.run(artistName.trim().toLowerCase(), () => _resolveName(artistName));

  Future<YtmArtistResult?> _resolveName(String artistName) async {
    final clean = artistName.trim();
    if (clean.isEmpty || clean.toLowerCase() == 'youtube music') return null;

    final existing = peekCachedArtistByName(clean);
    if (existing != null) return existing;

    final candidates = await searchArtists(clean, limit: 8);
    if (candidates.isEmpty) return null;

    String norm(String raw) => raw
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9\p{L}\p{N}]+', unicode: true), ' ')
        .trim();

    final targetLower = clean.toLowerCase();
    final targetNorm = norm(clean);

    YtmArtistResult? winner;
    for (final c in candidates) {
      if (c.name.trim().toLowerCase() == targetLower &&
          c.browseId.trim().isNotEmpty) {
        winner = c;
        break;
      }
    }
    if (winner == null) {
      for (final c in candidates) {
        if (norm(c.name) == targetNorm && c.browseId.trim().isNotEmpty) {
          winner = c;
          break;
        }
      }
    }
    if (winner == null) {
      for (final c in candidates) {
        final cNorm = norm(c.name);
        if ((cNorm.startsWith(targetNorm) || targetNorm.startsWith(cNorm)) &&
            c.browseId.trim().isNotEmpty) {
          winner = c;
          break;
        }
      }
    }
    if (winner == null) {
      for (final c in candidates) {
        if (c.browseId.trim().isNotEmpty) {
          winner = c;
          break;
        }
      }
    }
    winner ??= candidates.first;
    if (winner.browseId.trim().isNotEmpty) {
      _artistByNameCache[targetLower] = _CacheEntry<YtmArtistResult>(
        winner,
        DateTime.now().millisecondsSinceEpoch + _artistCacheTtlMs,
      );
    }
    return winner;
  }

  /// Fetch one server page. Never truncate a page before its continuation.
  Future<ArtistSongsPage> fetchArtistSongsPage(
    String browseId, {
    String params = '',
    String continuation = '',
    String fallbackArtist = '',
    String fallbackArtwork = '',
  }) {
    final id = browseId.trim();
    final options = params.trim();
    final token = continuation.trim();
    final key = (id, options, token);
    final cacheKey = jsonEncode([id, options, token]);
    final hit = _artistPages[cacheKey];
    if (hit != null) return Future.value(hit.value);
    return _pageFlights.run(key, () async {
      final payload = await _postYtm('browse', token.isNotEmpty
          ? {'continuation': token}
          : {'browseId': id, if (options.isNotEmpty) 'params': options},
      );
      if (payload == null) throw StateError('Artist page unavailable');
      if (token.isEmpty && id.startsWith('UC')) {
        final endpoint = _extractSongsShowAllEndpoint(payload);
        if (endpoint != null && endpoint.browseId.isNotEmpty && endpoint.browseId != id) {
          return fetchArtistSongsPage(
            endpoint.browseId, params: endpoint.params,
            fallbackArtist: fallbackArtist, fallbackArtwork: fallbackArtwork,
          );
        }
      }
      final tracks = parseBrowseTracksResponse(
        payload, fallbackArtist: fallbackArtist, fallbackArtwork: fallbackArtwork,
        limit: 10000,
      );
      final page = (
        tracks: List<MediaTrack>.unmodifiable(tracks),
        continuations: List<String>.unmodifiable(
          _extractBrowseContinuationCandidates(payload).where((t) => t != token),
        ),
      );
      if (tracks.isNotEmpty) {
        _artistPages[cacheKey] = _CacheEntry(
          page, DateTime.now().millisecondsSinceEpoch + _artistCacheTtlMs,
        );
      }
      return page;
    });
  }

  /// Background pre-warmer called when music loads/starts playing so opening the
  /// artist picker or profile renders photos & metadata instantaneously from cache.
  Future<YtmArtistChannelData?> prefetchArtistChannel({
    String browseId = '',
    required String artistName,
    String fallbackArtwork = '',
    void Function(String artworkUrl)? onArtworkResolved,
  }) {
    final cleanId = browseId.trim();
    final cleanName = artistName.trim();
    if (cleanId.isEmpty && cleanName.isEmpty) {
      return Future<YtmArtistChannelData?>.value(null);
    }

    if (cleanName.isNotEmpty) {
      final cachedMeta = peekCachedArtistByName(cleanName);
      final metaArt = cachedMeta?.artworkUrl.trim() ?? '';
      if (metaArt.isNotEmpty) {
        onArtworkResolved?.call(metaArt);
      }
    }

    final existing = peekCachedArtistChannel(
      browseId: cleanId,
      artistName: cleanName,
    );
    if (existing != null) {
      final existingArt = existing.artworkUrl.trim();
      if (existingArt.isNotEmpty) {
        onArtworkResolved?.call(existingArt);
      }
      return Future<YtmArtistChannelData?>.value(existing);
    }

    final flightKey =
        cleanId.isNotEmpty ? 'id:$cleanId' : 'name:${cleanName.toLowerCase()}';
    final existingFlight = _artistPrefetchInFlight[flightKey];
    if (existingFlight != null) {
      if (onArtworkResolved != null) {
        return existingFlight.then((channel) {
          final art = channel?.artworkUrl.trim() ?? '';
          if (art.isNotEmpty) onArtworkResolved(art);
          return channel;
        });
      }
      return existingFlight;
    }

    final future = () async {
      try {
        var targetId = cleanId;
        var targetArt = fallbackArtwork.trim();
        if (targetId.isEmpty) {
          final resolved = await resolveArtistByName(cleanName);
          if (resolved != null) {
            final resolvedArt = resolved.artworkUrl.trim();
            if (resolvedArt.isNotEmpty) {
              onArtworkResolved?.call(resolvedArt);
              if (targetArt.isEmpty) {
                targetArt = resolvedArt;
              }
            }
            if (resolved.browseId.trim().isNotEmpty) {
              targetId = resolved.browseId.trim();
            }
          }
        }
        if (targetId.isEmpty) return null;

        var channel = await fetchArtistChannel(
          targetId,
          fallbackName: cleanName,
          fallbackArtwork: targetArt,
        );
        if (channel == null && cleanId.isNotEmpty && cleanName.isNotEmpty) {
          final fbResolved = await resolveArtistByName(cleanName);
          if (fbResolved != null) {
            final fbArt = fbResolved.artworkUrl.trim();
            if (fbArt.isNotEmpty) {
              onArtworkResolved?.call(fbArt);
              if (targetArt.isEmpty) targetArt = fbArt;
            }
            final fbId = fbResolved.browseId.trim();
            if (fbId.isNotEmpty && fbId != targetId) {
              channel = await fetchArtistChannel(
                fbId,
                fallbackName: cleanName,
                fallbackArtwork: targetArt,
              );
            }
          }
        }
        if (channel != null) {
          final chArt = channel.artworkUrl.trim();
          if (chArt.isNotEmpty) {
            onArtworkResolved?.call(chArt);
          }
          if (cleanName.isNotEmpty) {
            _artistByNameCache[cleanName.toLowerCase()] =
                _CacheEntry<YtmArtistResult>(
              YtmArtistResult(
                browseId: channel.browseId,
                name: channel.name,
                subtitle: channel.subscribersText.isNotEmpty
                    ? '${channel.subscribersText} subscribers'
                    : 'Artist',
                artworkUrl: channel.artworkUrl,
              ),
              DateTime.now().millisecondsSinceEpoch + _artistCacheTtlMs,
            );
          }
        }
        return channel;
      } finally {
        _artistPrefetchInFlight.remove(flightKey);
      }
    }();

    _artistPrefetchInFlight[flightKey] = future;
    return future;
  }

  /// Paginated YouTube Music Albums / EPs / Singles search (`params: _paramsAlbums`).
  Future<YtmSearchPage<YtmAlbumResult>> searchAlbumsPage(
    String query, {
    String? continuationToken,
    int limit = 25,
  }) async {
    final cleanQ = query.trim();
    final hasCont =
        continuationToken != null && continuationToken.trim().isNotEmpty;
    if (!hasCont && cleanQ.isEmpty) {
      return const YtmSearchPage<YtmAlbumResult>(items: []);
    }
    final clampedLimit = limit.clamp(1, 50);

    final json = await _postYtm(
      'search',
      hasCont
          ? <String, dynamic>{'continuation': continuationToken.trim()}
          : <String, dynamic>{'query': cleanQ, 'params': _paramsAlbums},
    );
    if (json == null) return const YtmSearchPage<YtmAlbumResult>(items: []);

    final renderers = <Map<String, dynamic>>[];
    collectRenderers(
      json,
      'musicResponsiveListItemRenderer',
      renderers,
      limit: clampedLimit * 2,
    );

    final results = <YtmAlbumResult>[];
    final seen = <String>{};
    for (final r in renderers) {
      final album = parseAlbumItem(r);
      if (album != null) {
        final dedupKey = album.browseId.isNotEmpty
            ? album.browseId
            : '${album.title.toLowerCase()}|${album.artist.toLowerCase()}';
        if (seen.add(dedupKey)) {
          results.add(album);
          if (results.length >= clampedLimit) break;
        }
      }
    }

    return YtmSearchPage<YtmAlbumResult>(
      items: results,
      continuationToken: extractSearchContinuation(json),
      correctedQuery: hasCont ? null : extractCorrectedQuery(json),
    );
  }

  /// Search YouTube Music Albums / EPs / Singles (`params: _paramsAlbums`).
  Future<List<YtmAlbumResult>> searchAlbums(
    String query, {
    int limit = 20,
  }) async {
    final cleanQ = query.trim();
    if (cleanQ.isEmpty) return const [];
    final clampedLimit = limit.clamp(1, 30);
    final cacheKey = '${cleanQ.toLowerCase()}|$clampedLimit';
    final cached = _albumSearchCache[cacheKey];
    if (cached != null && cached.isValid) {
      return cached.value;
    }

    final page = await searchAlbumsPage(cleanQ, limit: clampedLimit);
    final results = page.items;

    if (results.isNotEmpty) {
      _albumSearchCache[cacheKey] = _CacheEntry<List<YtmAlbumResult>>(
        results,
        DateTime.now().millisecondsSinceEpoch + 5 * 60 * 1000,
      );
    }
    return results;
  }

  /// Paginated YouTube Music Playlists search (`params: _paramsPlaylists`).
  Future<YtmSearchPage<YtmPlaylistResult>> searchPlaylistsPage(
    String query, {
    String? continuationToken,
    int limit = 25,
  }) async {
    final cleanQ = query.trim();
    final hasCont =
        continuationToken != null && continuationToken.trim().isNotEmpty;
    if (!hasCont && cleanQ.isEmpty) {
      return const YtmSearchPage<YtmPlaylistResult>(items: []);
    }
    final clampedLimit = limit.clamp(1, 50);

    final json = await _postYtm(
      'search',
      hasCont
          ? <String, dynamic>{'continuation': continuationToken.trim()}
          : <String, dynamic>{'query': cleanQ, 'params': _paramsPlaylists},
    );
    if (json == null) return const YtmSearchPage<YtmPlaylistResult>(items: []);

    final renderers = <Map<String, dynamic>>[];
    collectRenderers(
      json,
      'musicResponsiveListItemRenderer',
      renderers,
      limit: clampedLimit * 2,
    );

    final results = <YtmPlaylistResult>[];
    final seen = <String>{};
    for (final r in renderers) {
      final pl = parsePlaylistItem(r);
      if (pl != null) {
        final dedupKey =
            pl.browseId.isNotEmpty ? pl.browseId : pl.title.toLowerCase();
        if (seen.add(dedupKey)) {
          results.add(pl);
          if (results.length >= clampedLimit) break;
        }
      }
    }

    return YtmSearchPage<YtmPlaylistResult>(
      items: results,
      continuationToken: extractSearchContinuation(json),
      correctedQuery: hasCont ? null : extractCorrectedQuery(json),
    );
  }

  /// Search YouTube Music Playlists (`params: _paramsPlaylists`).
  Future<List<YtmPlaylistResult>> searchPlaylists(
    String query, {
    int limit = 20,
  }) async {
    final cleanQ = query.trim();
    if (cleanQ.isEmpty) return const [];
    final clampedLimit = limit.clamp(1, 30);
    final cacheKey = '${cleanQ.toLowerCase()}|$clampedLimit';
    final cached = _playlistSearchCache[cacheKey];
    if (cached != null && cached.isValid) {
      return cached.value;
    }

    final page = await searchPlaylistsPage(cleanQ, limit: clampedLimit);
    final results = page.items;

    if (results.isNotEmpty) {
      _playlistSearchCache[cacheKey] = _CacheEntry<List<YtmPlaylistResult>>(
        results,
        DateTime.now().millisecondsSinceEpoch + 5 * 60 * 1000,
      );
    }
    return results;
  }

  /// Fetches playable tracks for a YouTube Music Artist, Album, or Playlist
  /// `browseId` via InnerTube `browse`, automatically following an artist's
  /// `Songs -> Show all` (`bottomEndpoint`) playlist plus InnerTube
  /// continuations so artist channels return their full catalog instead of
  /// stopping at the 5-song preview.
  Future<List<MediaTrack>> fetchBrowseTracks(
    String browseId, {
    String params = '',
    String fallbackQuery = '',
    String fallbackArtwork = '',
    String fallbackArtist = '',
    String fallbackAlbum = '',
    int limit = 1000,
  }) async {
    final cleanId = browseId.trim();
    final cleanParams = params.trim();
    final cacheKey = cleanId.isNotEmpty
        ? 'browse:$cleanId:$cleanParams:$limit'
        : 'q:${fallbackQuery.trim().toLowerCase()}:$limit';
    final cached = _browseTracksCache[cacheKey];
    if (cached != null && cached.isValid) {
      return cached.value;
    }

    return _browseFlights.run(cacheKey, () async {
      var tracks = <MediaTrack>[];
      if (cleanId.isNotEmpty) {
        final body = <String, dynamic>{
          'browseId': cleanId,
          if (cleanParams.isNotEmpty) 'params': cleanParams,
        };
        final firstJson = await _postYtm('browse', body);
        if (firstJson != null) {
          // On YouTube Music artist channels (`UC...`), the initial `musicShelfRenderer`
          // only exposes a 5-song preview with a `bottomEndpoint` pointing to the
          // full `VLOLAK5uy_...` Top Songs playlist. Follow it automatically!
          Map<String, dynamic> activePayload = firstJson;
          if (cleanId.startsWith('UC')) {
            final showAll = _extractSongsShowAllEndpoint(firstJson);
            if (showAll != null && showAll.browseId.isNotEmpty) {
              final fullJson = await _postYtm('browse', {
                'browseId': showAll.browseId,
                if (showAll.params.isNotEmpty) 'params': showAll.params,
              });
              if (fullJson != null) {
                activePayload = fullJson;
              }
            }
          }

          final seen = <String>{};
          void appendPayload(Map<String, dynamic> payload) {
            final page = parseBrowseTracksResponse(
              payload,
              fallbackArtwork: fallbackArtwork,
              fallbackArtist: fallbackArtist,
              fallbackAlbum: fallbackAlbum,
              limit: limit,
            );
            for (final t in page) {
              final vid = (t.videoId ?? '').trim();
              if (vid.isEmpty || !seen.add(vid)) continue;
              tracks.add(t);
              if (tracks.length >= limit) break;
            }
          }

          appendPayload(activePayload);

          // If following `bottomEndpoint` returned fewer tracks than the initial
          // preview (rare), merge the initial preview as safety net.
          if (!identical(activePayload, firstJson) && tracks.length < 5) {
            appendPayload(firstJson);
          }

          // Follow InnerTube browse continuations when more tracks exist.
          await _appendBrowseContinuationPages(
            initialPayload: activePayload,
            limit: limit,
            maxPages: 30,
            currentCount: () => tracks.length,
            onPayload: appendPayload,
          );
        }
      }

      if (tracks.isEmpty && fallbackQuery.trim().isNotEmpty) {
        tracks =
            await search(fallbackQuery.trim(), filter: 'songs', limit: limit);
      }

      if (tracks.isNotEmpty) {
        _browseTracksCache[cacheKey] = _CacheEntry<List<MediaTrack>>(
          tracks,
          DateTime.now().millisecondsSinceEpoch + _artistCacheTtlMs,
        );
      }
      return tracks;
    });
  }

  /// Fetches a complete YouTube Music Artist Channel (`UC...`), mirroring the
  /// official YT Music artist page structure: hero metadata, Top Songs preview
  /// + `Show all` endpoint, Albums, Singles & EPs, Videos, Live performances,
  /// Featured on, Playlists, and Fans might also like.
  Future<YtmArtistChannelData?> fetchArtistChannel(
    String browseId, {
    String fallbackName = '',
    String fallbackArtwork = '',
  }) async {
    final cleanId = browseId.trim();
    if (cleanId.isEmpty) return null;

    final cached = _artistChannelCache[cleanId];
    if (cached != null && cached.isValid) {
      return cached.value;
    }

    return _channelFlights.run(cleanId, () async {
      final json = await _postYtm('browse', {'browseId': cleanId});
      if (json == null) return null;

      final parsed = parseArtistChannelResponse(
        json,
        browseId: cleanId,
        fallbackName: fallbackName,
        fallbackArtwork: fallbackArtwork,
      );
      final exp = DateTime.now().millisecondsSinceEpoch + _artistCacheTtlMs;
      _artistChannelCache[cleanId] = _CacheEntry<YtmArtistChannelData>(
        parsed,
        exp,
      );
      if (parsed.name.trim().isNotEmpty) {
        _artistByNameCache[parsed.name.trim().toLowerCase()] =
            _CacheEntry<YtmArtistResult>(
          YtmArtistResult(
            browseId: parsed.browseId,
            name: parsed.name,
            subtitle: parsed.subscribersText.isNotEmpty
                ? '${parsed.subscribersText} subscribers'
                : 'Artist',
            artworkUrl: parsed.artworkUrl,
          ),
          exp,
        );
      }
      return parsed;
    });
  }

  /// Fetches the full expanded catalog for an artist shelf's `"More"` /
  /// `"Show all"` endpoint (e.g., `MPADUC...` for all Albums / Singles & EPs,
  /// or `VL...` / `UC...` + `params` for Videos & Playlists).
  Future<YtmArtistShelf?> fetchArtistShelfItems(
    String browseId, {
    required String title,
    required YtmArtistShelfKind kind,
    String params = '',
    String fallbackArtist = '',
  }) async {
    final cleanId = browseId.trim();
    final cleanParams = params.trim();
    if (cleanId.isEmpty) return null;

    final cacheKey = 'shelf:$cleanId:$cleanParams:${kind.name}';
    final cached = _artistShelfCache[cacheKey];
    if (cached != null && cached.isValid) {
      return cached.value;
    }

    return _shelfFlights.run(cacheKey, () async {
      final json = await _postYtm('browse', {
        'browseId': cleanId,
        if (cleanParams.isNotEmpty) 'params': cleanParams,
      });
      if (json == null) return null;

      final shelf = parseArtistShelfGridResponse(
        json,
        title: title,
        kind: kind,
        fallbackArtist: fallbackArtist,
      );
      if (!shelf.isEmpty) {
        _artistShelfCache[cacheKey] = _CacheEntry<YtmArtistShelf>(
          shelf,
          DateTime.now().millisecondsSinceEpoch + 5 * 60 * 1000,
        );
      }
      return shelf;
    });
  }

  static ({String browseId, String params})? _extractSongsShowAllEndpoint(
    Map<String, dynamic> json,
  ) {
    final shelves = <Map<String, dynamic>>[];
    collectRenderers(json, 'musicShelfRenderer', shelves, limit: 4);
    for (final shelf in shelves) {
      final be = _nestedMap(shelf, const ['bottomEndpoint', 'browseEndpoint']);
      if (be == null) continue;
      final bid = (be['browseId'] ?? '').toString().trim();
      final p = (be['params'] ?? '').toString().trim();
      if (bid.isNotEmpty) {
        return (browseId: bid, params: p);
      }
    }
    return null;
  }

  static List<String> _extractBrowseContinuationCandidates(
    Map<String, dynamic> payload,
  ) {
    final tokens = <String>[];
    final seen = <String>{};
    // Prioritize `continuationCommand.token` (used by `continuationItemRenderer`
    // at the end of playlist shelves and Artist `Top songs -> Show all` lists).
    final cmdConts = <Map<String, dynamic>>[];
    collectRenderers(payload, 'continuationCommand', cmdConts, limit: 6);
    for (final c in cmdConts) {
      final token = (c['token'] ?? '').toString().trim();
      if (token.isNotEmpty && seen.add(token)) {
        tokens.add(token);
      }
    }
    final conts = <Map<String, dynamic>>[];
    collectRenderers(payload, 'nextContinuationData', conts, limit: 6);
    for (final c in conts) {
      final token = (c['continuation'] ?? '').toString().trim();
      if (token.isNotEmpty && seen.add(token)) {
        tokens.add(token);
      }
    }
    return tokens;
  }

  Future<void> _appendBrowseContinuationPages({
    required Map<String, dynamic> initialPayload,
    required int limit,
    required int maxPages,
    required int Function() currentCount,
    required void Function(Map<String, dynamic> payload) onPayload,
  }) async {
    final usedTokens = <String>{};
    var candidates = _extractBrowseContinuationCandidates(initialPayload);
    var page = 0;
    while (candidates.isNotEmpty &&
        currentCount() < limit &&
        page < maxPages) {
      var advanced = false;
      for (final token in candidates) {
        if (!usedTokens.add(token)) continue;
        page++;
        final nextJson = await _postYtm('browse', {
          'continuation': token,
        });
        if (nextJson == null) continue;
        final before = currentCount();
        onPayload(nextJson);
        if (currentCount() > before) {
          candidates = _extractBrowseContinuationCandidates(nextJson);
          advanced = true;
          break;
        }
        if (page >= maxPages || currentCount() >= limit) break;
      }
      if (!advanced) break;
    }
  }

  /// Fetches full YouTube / YouTube Music playlist metadata (title, creator,
  /// description, cover art) plus playable tracks (following InnerTube
  /// continuation pages) for zero-login playlist import into Library.
  Future<
      ({
        String title,
        String owner,
        String description,
        String artworkUrl,
        List<MediaTrack> tracks,
      })?> fetchPlaylistImportBundle(
    String playlistOrBrowseId, {
    int limit = 5000,
  }) async {
    final raw = playlistOrBrowseId.trim();
    if (raw.isEmpty) return null;
    final browseId =
        (raw.startsWith('VL') || raw.startsWith('MPREb_')) ? raw : 'VL$raw';

    final firstJson = await _postYtm('browse', {'browseId': browseId});
    if (firstJson == null) return null;

    var title = '';
    var owner = '';
    var description = '';
    var artworkUrl = '';

    final headers = <Map<String, dynamic>>[];
    collectRenderers(
      firstJson,
      'musicResponsiveHeaderRenderer',
      headers,
      limit: 2,
    );
    collectRenderers(firstJson, 'musicDetailHeaderRenderer', headers, limit: 2);
    collectRenderers(
      firstJson,
      'musicEditablePlaylistDetailHeaderRenderer',
      headers,
      limit: 1,
    );

    for (final h in headers) {
      if (title.isEmpty) {
        title = runsText(h['title']).trim();
      }
      if (owner.isEmpty) {
        final strap = runsText(h['straplineTextOne']).trim();
        if (strap.isNotEmpty) {
          owner = strap;
        } else {
          final sub = runsText(h['subtitle']).trim();
          final parts = sub
              .split('•')
              .map((s) => s.trim())
              .where(
                (s) =>
                    s.isNotEmpty &&
                    s.toLowerCase() != 'playlist' &&
                    s.toLowerCase() != 'album' &&
                    !RegExp(r'^\d{4}$').hasMatch(s),
              )
              .toList();
          if (parts.isNotEmpty) owner = parts.first;
        }
      }
      if (description.isEmpty) {
        description = runsText(h['description']).trim();
      }
      if (artworkUrl.isEmpty) {
        artworkUrl = pickThumbnail(h['thumbnail']);
      }
    }

    final collected = <MediaTrack>[];
    final seenVideoIds = <String>{};
    void addFromPayload(Map<String, dynamic> payload) {
      final pageTracks = parseBrowseTracksResponse(
        payload,
        fallbackArtwork: artworkUrl,
        fallbackArtist: owner,
        fallbackAlbum: title,
        limit: limit,
      );
      for (final t in pageTracks) {
        final vid = (t.videoId ?? '').trim();
        if (vid.isEmpty || !seenVideoIds.add(vid)) continue;
        collected.add(t);
        if (collected.length >= limit) break;
      }
    }

    addFromPayload(firstJson);

    await _appendBrowseContinuationPages(
      initialPayload: firstJson,
      limit: limit,
      maxPages: 50,
      currentCount: () => collected.length,
      onPayload: addFromPayload,
    );

    if (collected.isEmpty) return null;
    if (artworkUrl.isEmpty) {
      artworkUrl = collected.first.artworkUrl;
    }

    return (
      title: title.isNotEmpty ? title : 'YouTube Music Playlist',
      owner: owner,
      description: description,
      artworkUrl: artworkUrl,
      tracks: List<MediaTrack>.unmodifiable(collected),
    );
  }

  static const MethodChannel _nativeItxChannel =
      MethodChannel('com.skift.app/yt_innertubex');

  static bool get _canUseNativeInnerTubeX =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  static Future<void> prewarmAfterStartup() async {
    if (!_canUseNativeInnerTubeX) return;
    try {
      await _nativeItxChannel.invokeMethod<bool>('prewarm');
    } on MissingPluginException {
      // The player can still initialize on demand.
    } on PlatformException catch (error) {
      debugPrint('Playback warm-up unavailable: ${error.code}');
    }
  }

  final Map<String, _CacheEntry<ResolvedAudioStream>> _nativeItxCache = {};

  /// Notify native InnerTubeX that ExoPlayer/media fetch refused [url] so it
  /// excludes that client profile and refreshes its remote cipher config.
  Future<void> reportStreamRefused(String url) async {
    if (!_canUseNativeInnerTubeX || url.isEmpty) return;
    _nativeItxCache.removeWhere((_, entry) => entry.value.url == url);
    try {
      await _nativeItxChannel.invokeMethod<bool>(
        'reportRefused',
        <String, dynamic>{'url': url},
      );
    } catch (_) {}
  }

  Future<ResolvedAudioStream?> _extractViaNativeInnerTubeX(
    String vid, {
    required StreamQuality quality,
    required bool bypassCache,
  }) async {
    if (!_canUseNativeInnerTubeX || !isValidVideoId(vid)) return null;
    final cacheKey = '$vid:${quality.apiValue}';
    if (!bypassCache) {
      final cached = _nativeItxCache[cacheKey];
      if (cached != null && cached.isValid && !cached.value.isExpired) {
        return cached.value;
      }
    } else {
      _nativeItxCache.remove(cacheKey);
    }
    try {
      final vd = await getVisitorData(cacheKey: 'visitor_data');
      final raw = await _nativeItxChannel.invokeMethod<Map<Object?, Object?>>(
        'extractAudio',
        <String, dynamic>{
          'videoId': vid,
          'quality': quality.apiValue,
          'visitorData': vd,
        },
      );
      if (raw == null) return null;
      final url = (raw['url'] ?? '').toString().trim();
      if (url.isEmpty || !url.startsWith('http')) return null;

      final headers = <String, String>{};
      final rawHeaders = raw['headers'];
      if (rawHeaders is Map) {
        for (final entry in rawHeaders.entries) {
          final k = entry.key?.toString().trim() ?? '';
          final v = entry.value?.toString() ?? '';
          if (k.isNotEmpty && v.isNotEmpty) {
            headers[k] = v;
          }
        }
      }
      final mimeType = (raw['mimeType'] ?? 'audio/mp4').toString();
      final codec = (raw['codec'] ?? 'AAC-LC').toString();
      final bitrateKbps = _toInt(raw['bitrateKbps']);
      final profileId = (raw['profileId'] ?? raw['clientName'] ?? 'itx')
          .toString()
          .toLowerCase();
      final rawLoud = raw['loudnessDb'];
      final loudnessDb = rawLoud is num ? rawLoud.toDouble() : null;
      final cleanMime = mimeType.toLowerCase();
      final container = cleanMime.contains('webm')
          ? 'WEBM'
          : (cleanMime.contains('mp4') || cleanMime.contains('m4a'))
              ? 'M4A'
              : codec.toUpperCase();
      final expiresAtSec = parseUrlExpiry(url);
      final resolved = ResolvedAudioStream(
        id: 'itx:$profileId:${codec.toLowerCase()}:$bitrateKbps',
        url: url,
        mimeType: mimeType,
        codec: codec,
        source: 'innertubex:$profileId',
        providerId: 'youtube',
        providerLabel: 'YouTube Music',
        container: container,
        headers: headers,
        bitrateKbps: bitrateKbps,
        sampleRateHz: codec == 'OPUS' ? 48000 : 44100,
        tier: bitrateKbps >= 110
            ? 'high'
            : bitrateKbps >= 60
                ? 'medium'
                : 'low',
        expiresAtEpochSec: expiresAtSec,
        loudnessDb: loudnessDb,
      );
      _nativeItxCache[cacheKey] = _CacheEntry<ResolvedAudioStream>(
        resolved,
        expiresAtSec * 1000,
      );
      return resolved;
    } catch (_) {
      return null;
    }
  }

  /// Resolve a verified direct playable audio stream for a YouTube `videoId`.
  /// Uses native InnerTubeX first on Android, falling back to Dart VISIONOS / alt sources.
  Future<ResolvedAudioStream?> resolveAudioStream(
    String videoId, {
    StreamQuality quality = StreamQuality.auto,
    bool bypassCache = false,
  }) async {
    final vid = videoId.trim();
    if (!isValidVideoId(vid)) return null;

    if (_canUseNativeInnerTubeX) {
      final nativeStream = await _extractViaNativeInnerTubeX(
        vid,
        quality: quality,
        bypassCache: bypassCache,
      );
      if (nativeStream != null) return nativeStream;
    }

    final bundle = await _resolveFormatBundle(
      vid,
      quality: quality,
      bypassCache: bypassCache,
    );
    if (bundle == null || bundle.formats.isEmpty) return null;
    final picked = _pickFormatForQuality(bundle.formats, quality);
    return picked?.toResolved(
      durationSec: bundle.durationSec,
      loudnessDb: bundle.loudnessDb,
    );
  }

  /// Resolve an ordered list of verified playable audio streams for [videoId]
  /// (primary quality choice + alternate codec + ultra-low-bandwidth safety
  /// net) from a single InnerTube round-trip so ExoPlayer can fail over
  /// instantly without re-querying YouTube.
  Future<List<ResolvedAudioStream>> resolveAudioCandidates(
    String videoId, {
    StreamQuality quality = StreamQuality.auto,
    bool bypassCache = false,
  }) async {
    final primary = await resolveAudioStream(
      videoId,
      quality: quality,
      bypassCache: bypassCache,
    );
    if (primary == null) return const [];

    final vid = videoId.trim();
    final bundle = _formatCache[vid];
    if (bundle == null || bundle.formats.isEmpty) {
      return <ResolvedAudioStream>[primary];
    }

    final results = <ResolvedAudioStream>[primary];
    final seenUrls = <String>{primary.url};
    void addFromCandidate(YtAudioFormatCandidate? c) {
      if (c == null || c.url.isEmpty || !seenUrls.add(c.url)) return;
      results.add(
        c.toResolved(
          durationSec: bundle.durationSec,
          loudnessDb: bundle.loudnessDb,
        ),
      );
    }

    // Secondary alternate codec (Opus <-> AAC-LC) for instant decoder fallback.
    final altQuality = (primary.codec.toUpperCase() == 'OPUS')
        ? StreamQuality.auto
        : StreamQuality.opus;
    addFromCandidate(_pickFormatForQuality(bundle.formats, altQuality));

    // Low-bitrate safety net (HE-AAC / low Opus ~48 kbps) for congested links.
    if (quality != StreamQuality.low) {
      addFromCandidate(_pickFormatForQuality(bundle.formats, StreamQuality.low));
    }

    return List<ResolvedAudioStream>.unmodifiable(results);
  }

  /// Resolve ALL verified YouTube audio formats (OPUS High/Med/Low, AAC-LC,
  /// HE-AAC) for the per-track Quality Picker.
  Future<List<ResolvedAudioStream>> resolveAllAudioFormats(
    String videoId, {
    bool bypassCache = false,
  }) async {
    final bundle = await _resolveFormatBundle(
      videoId,
      quality: StreamQuality.auto,
      bypassCache: bypassCache,
    );
    if (bundle == null || bundle.formats.isEmpty) return const [];
    return bundle.formats
        .map(
          (f) => f.toResolved(
            durationSec: bundle.durationSec,
            loudnessDb: bundle.loudnessDb,
          ),
        )
        .toList(growable: false);
  }

  Future<_FormatBundle?> _resolveFormatBundle(
    String videoId, {
    StreamQuality quality = StreamQuality.auto,
    bool bypassCache = false,
  }) async {
    final vid = videoId.trim();
    if (!isValidVideoId(vid)) return null;

    if (!bypassCache) {
      final cached = _formatCache[vid];
      if (cached != null && cached.isValid) {
        return cached;
      }
      return _formatFlights.run(
        vid,
        () => _resolveFormatBundleUncached(
          vid,
          quality: quality,
          bypassCache: false,
        ),
      );
    }

    _formatCache.remove(vid);
    return _resolveFormatBundleUncached(
      vid,
      quality: quality,
      bypassCache: true,
    );
  }

  Future<_FormatBundle?> _resolveFormatBundleUncached(
    String vid, {
    StreamQuality quality = StreamQuality.auto,
    bool bypassCache = false,
  }) async {
    final nowSec = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    var playerVd = await getVisitorData(
      forceRefresh: bypassCache,
      cacheKey: 'player_visitor_data',
    );

    Future<_FormatBundle?> tryAccept(_PlayerResolveResult res) async {
      if (!res.ok || res.formats.isEmpty) return null;
      final candidate =
          _pickFormatForQuality(res.formats, quality) ?? res.formats.first;
      final code = await _probeStreamUrl(
        candidate.url,
        candidate.contentLength,
        candidate.ua,
      );
      if (code == 200 || code == 206) {
        final bundle = _FormatBundle(
          formats: res.formats,
          durationSec: res.durationSec,
          expiresAtEpochSec: candidate.expiresAtEpochSec,
          loudnessDb: res.loudnessDb,
        );
        _formatCache[vid] = bundle;
        if (res.videoStreams.isNotEmpty) {
          _videoBundleCache[vid] = ResolvedVideoBundle(
            videoId: vid,
            streams: res.videoStreams,
            videoTitle: res.videoTitle,
            durationSec: res.durationSec,
            expiresAtEpochSec: candidate.expiresAtEpochSec,
          );
        }
        return bundle;
      }
      return null;
    }

    // 1. VISIONOS 1.02 primary (requires valid visitorData; fastest working
    //    profile with direct non-ciphered AAC-LC + Opus streams).
    final vis = await _innertubePlayerResolve(vid, 'VISIONOS', playerVd);
    var accepted = await tryAccept(vis);
    if (accepted != null) return accepted;

    // Rotate visitorData across BOTH token sources (sw.js_data + visitor_id)
    // whenever VISIONOS failed for any non-UNPLAYABLE reason.
    if (vis.status != 'UNPLAYABLE') {
      for (var r = 0; r < 2; r++) {
        playerVd = await getVisitorData(
          forceRefresh: true,
          cacheKey: 'player_visitor_data',
          preferSwJsData: r == 0,
        );
        if (playerVd.isEmpty) continue;
        final retry = await _innertubePlayerResolve(vid, 'VISIONOS', playerVd);
        accepted = await tryAccept(retry);
        if (accepted != null) return accepted;
        if (retry.status == 'UNPLAYABLE') break;
      }
    }

    // 2. Backoff-gated IOS / ANDROID fallbacks (skipped for 15 min once
    //    observed returning 403 or signatureCipher-only NO_FORMATS so dead
    //    profiles never stall subsequent track switches).
    if ((_profileBackoffUntilSec['IOS'] ?? 0) <= nowSec) {
      final iosRes = await _innertubePlayerResolve(vid, 'IOS', playerVd);
      accepted = await tryAccept(iosRes);
      if (accepted != null) {
        _profileBackoffUntilSec.remove('IOS');
        return accepted;
      }
      _profileBackoffUntilSec['IOS'] = nowSec + 900;
    }

    if ((_profileBackoffUntilSec['ANDROID'] ?? 0) <= nowSec) {
      final andRes = await _innertubePlayerResolve(vid, 'ANDROID', playerVd);
      accepted = await tryAccept(andRes);
      if (accepted != null) {
        _profileBackoffUntilSec.remove('ANDROID');
        return accepted;
      }
      _profileBackoffUntilSec['ANDROID'] = nowSec + 900;
    }

    // 3. Parallel Piped / Invidious public instances fallback (fast 2.5s cap
    //    with 15-minute backoff per failing instance).
    final altBundle = await _resolveViaAltSources(vid);
    if (altBundle != null) {
      _formatCache[vid] = altBundle;
      return altBundle;
    }

    return null;
  }

  Future<_PlayerResolveResult> _innertubePlayerResolve(
    String videoId,
    String profile,
    String visitorData,
  ) async {
    final Map<String, dynamic> client;
    final String ua;

    if (profile == 'VISIONOS') {
      client = <String, dynamic>{
        'hl': 'en',
        'gl': 'US',
        'utcOffsetMinutes': 0,
        'clientName': 'VISIONOS',
        'clientVersion': '1.02',
        'deviceMake': 'Apple',
        'deviceModel': 'RealityDevice17,1',
        'osName': 'visionOS',
        'osVersion': '26.5.23O471',
      };
      ua = visionOsUa;
    } else if (profile == 'ANDROID') {
      client = <String, dynamic>{
        'hl': 'en',
        'gl': 'US',
        'utcOffsetMinutes': 0,
        'clientName': 'ANDROID',
        'clientVersion': '21.26.364',
        'androidSdkVersion': 35,
        'osName': 'Android',
        'osVersion': '15',
      };
      ua = androidUa;
    } else {
      client = <String, dynamic>{
        'hl': 'en',
        'gl': 'US',
        'utcOffsetMinutes': 0,
        'clientName': 'IOS',
        'clientVersion': '20.10.4',
        'deviceMake': 'Apple',
        'deviceModel': 'iPhone16,2',
        'osName': 'iPhone',
        'osVersion': '18.3.2.22D82',
      };
      ua = iosUa;
    }

    if (visitorData.isNotEmpty) {
      client['visitorData'] = visitorData;
    }

    try {
      final res = await _dio.post<String>(
        'https://www.youtube.com/youtubei/v1/player?prettyPrint=false',
        data: jsonEncode(<String, dynamic>{
          'videoId': videoId,
          'contentCheckOk': true,
          'racyCheckOk': true,
          'context': <String, dynamic>{'client': client},
        }),
        options: Options(
          headers: <String, String>{
            'Content-Type': 'application/json',
            'Origin': 'https://www.youtube.com',
            'User-Agent': ua,
            'Cookie': socsCookie,
            if (visitorData.isNotEmpty) 'X-Goog-Visitor-Id': visitorData,
          },
          sendTimeout: const Duration(seconds: 5),
          receiveTimeout: const Duration(seconds: 6),
        ),
      );

      final code = res.statusCode ?? 0;
      if (code < 200 || code >= 300 || (res.data ?? '').isEmpty) {
        return _PlayerResolveResult(ok: false, status: 'HTTP_$code');
      }
      final decoded = jsonDecode(res.data!);
      if (decoded is! Map<String, dynamic>) {
        return const _PlayerResolveResult(ok: false, status: 'BAD_JSON');
      }

      final playability = decoded['playabilityStatus'];
      final status = playability is Map<String, dynamic>
          ? (playability['status'] ?? 'UNKNOWN').toString()
          : 'UNKNOWN';
      if (status != 'OK') {
        return _PlayerResolveResult(ok: false, status: status);
      }

      final sd = decoded['streamingData'];
      if (sd is! Map<String, dynamic>) {
        return const _PlayerResolveResult(ok: false, status: 'NO_STREAMING');
      }
      final rawList = <Map<String, dynamic>>[];
      for (final listKey in const ['adaptiveFormats', 'formats']) {
        final raw = sd[listKey];
        if (raw is List) {
          rawList.addAll(raw.whereType<Map<String, dynamic>>());
        }
      }

      final parsed = parseInnerTubeAudioFormats(
        rawList,
        source: 'innertube:${profile.toLowerCase()}',
        ua: ua,
      );
      final hlsManifestUrl = (sd['hlsManifestUrl'] ?? '').toString().trim();
      final parsedVideos = parseInnerTubeVideoFormats(
        rawList,
        source: 'innertube:${profile.toLowerCase()}',
        ua: ua,
        hlsManifestUrl: hlsManifestUrl,
      );
      if (parsed.isEmpty && parsedVideos.isEmpty) {
        return const _PlayerResolveResult(ok: false, status: 'NO_FORMATS');
      }

      final vd = decoded['videoDetails'];
      final durationSec = vd is Map<String, dynamic>
          ? (int.tryParse((vd['lengthSeconds'] ?? '').toString()) ?? 0)
          : 0;
      if (durationSec > 0) {
        rememberDuration(videoId, durationSec);
      }
      final videoTitle = vd is Map<String, dynamic>
          ? (vd['title'] ?? '').toString().trim()
          : '';
      double? loudnessDb;
      final pc = decoded['playerConfig'];
      if (pc is Map<String, dynamic>) {
        final ac = pc['audioConfig'];
        if (ac is Map<String, dynamic>) {
          final rawLoud = ac['loudnessDb'];
          if (rawLoud is num && rawLoud.isFinite) {
            loudnessDb = rawLoud.toDouble();
          } else if (rawLoud is String) {
            final p = double.tryParse(rawLoud);
            if (p != null && p.isFinite) loudnessDb = p;
          }
        }
      }

      return _PlayerResolveResult(
        ok: true,
        status: 'OK',
        formats: parsed,
        videoStreams: parsedVideos,
        videoTitle: videoTitle,
        durationSec: durationSec,
        loudnessDb: loudnessDb,
      );
    } catch (_) {
      return const _PlayerResolveResult(ok: false, status: 'NETWORK_ERROR');
    }
  }

  /// Probe a tiny 64-byte mid-stream Range request (`Range: bytes=<mid>-<mid+63>`)
  /// so YouTube GVS 403s are detected in ~100ms without downloading megabytes
  /// or starving 1–2 Mbps links, while cleanly reusing keep-alive sockets.
  Future<int> _probeStreamUrl(
    String url,
    int contentLength,
    String userAgent,
  ) async {
    final mid = contentLength > 16384 ? contentLength ~/ 2 : 0;
    final end = mid + 63;
    try {
      final res = await _dio.get<List<int>>(
        url,
        options: Options(
          responseType: ResponseType.bytes,
          followRedirects: true,
          maxRedirects: 3,
          receiveTimeout: const Duration(seconds: 3),
          headers: <String, String>{
            'User-Agent': userAgent,
            'Range': 'bytes=$mid-$end',
          },
        ),
      );
      return res.statusCode ?? 0;
    } on DioException catch (e) {
      return e.response?.statusCode ?? 0;
    } catch (_) {
      return 0;
    }
  }

  Future<_FormatBundle?> _resolveViaAltSources(String videoId) async {
    final nowSec = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final jobs = <({String type, String inst, String url})>[];

    for (final inst in pipedInstances) {
      if ((_altBackoffUntilSec[inst] ?? 0) > nowSec) continue;
      jobs.add(
        (
          type: 'piped',
          inst: inst,
          url: '$inst/streams/${Uri.encodeComponent(videoId)}',
        ),
      );
    }
    for (final inst in invidiousInstances) {
      if ((_altBackoffUntilSec[inst] ?? 0) > nowSec) continue;
      jobs.add(
        (
          type: 'invidious',
          inst: inst,
          url: '$inst/api/v1/videos/${Uri.encodeComponent(videoId)}',
        ),
      );
    }
    if (jobs.isEmpty) return null;

    final results = await Future.wait<_FormatBundle?>(
      jobs.map((job) async {
        try {
          final res = await _dio.get<String>(
            job.url,
            options: Options(
              headers: const <String, String>{'User-Agent': ytmUa},
              connectTimeout: const Duration(seconds: 2),
              receiveTimeout: const Duration(seconds: 3),
            ),
          );
          final code = res.statusCode ?? 0;
          if (code < 200 || code >= 300 || (res.data ?? '').isEmpty) {
            _altBackoffUntilSec[job.inst] = nowSec + 600;
            return null;
          }
          final decoded = jsonDecode(res.data!);
          if (decoded is! Map<String, dynamic>) {
            _altBackoffUntilSec[job.inst] = nowSec + 600;
            return null;
          }

          final rawList = <Map<String, dynamic>>[];
          final host = Uri.tryParse(job.inst)?.host ?? job.inst;
          final sourceTag = '${job.type}:$host';

          if (job.type == 'piped') {
            final streams = decoded['audioStreams'];
            if (streams is List) {
              for (final s in streams.whereType<Map<String, dynamic>>()) {
                final u = (s['url'] ?? '').toString();
                if (u.isEmpty) continue;
                var mimeStr = (s['mimeType'] ?? 'audio/mp4').toString();
                final codecHint = (s['codec'] ?? '').toString();
                if (codecHint.isNotEmpty && !mimeStr.contains('codecs=')) {
                  mimeStr = '$mimeStr; codecs="$codecHint"';
                }
                rawList.add(<String, dynamic>{
                  'url': u,
                  'mimeType': mimeStr,
                  'itag': s['itag'] ?? 0,
                  'bitrate': s['bitrate'] ?? 0,
                  'averageBitrate': s['bitrate'] ?? 0,
                  'contentLength': s['contentLength'] ?? 0,
                  'audioSampleRate': s['audioSampleRate'] ?? 0,
                });
              }
            }
          } else {
            final formats = decoded['adaptiveFormats'];
            if (formats is List) {
              for (final f in formats.whereType<Map<String, dynamic>>()) {
                final mime = (f['type'] ?? '').toString();
                final u = (f['url'] ?? '').toString();
                if (!mime.toLowerCase().startsWith('audio/') || u.isEmpty) {
                  continue;
                }
                rawList.add(<String, dynamic>{
                  'url': u,
                  'mimeType': mime,
                  'itag': f['itag'] ?? 0,
                  'bitrate': f['bitrate'] ?? 0,
                  'averageBitrate': f['bitrate'] ?? 0,
                  'contentLength': f['clen'] ?? 0,
                  'audioSampleRate': f['audioSampleRate'] ?? 0,
                });
              }
            }
          }

          final parsed = parseInnerTubeAudioFormats(
            rawList,
            source: sourceTag,
            ua: ytmUa,
          );
          if (parsed.isEmpty) {
            _altBackoffUntilSec[job.inst] = nowSec + 600;
            return null;
          }
          final probe = await _probeStreamUrl(
            parsed.first.url,
            parsed.first.contentLength,
            ytmUa,
          );
          if (probe == 200 || probe == 206) {
            _altBackoffUntilSec.remove(job.inst);
            final dur = int.tryParse(
                  (decoded['duration'] ?? decoded['lengthSeconds'] ?? '')
                      .toString(),
                ) ??
                0;
            return _FormatBundle(
              formats: parsed,
              durationSec: dur,
              expiresAtEpochSec: math.min(
                parsed.first.expiresAtEpochSec,
                nowSec + 3600,
              ),
            );
          }
          _altBackoffUntilSec[job.inst] = nowSec + 600;
          return null;
        } catch (_) {
          _altBackoffUntilSec[job.inst] = nowSec + 600;
          return null;
        }
      }),
    );

    for (final bundle in results) {
      if (bundle != null) return bundle;
    }
    return null;
  }

  static YtAudioFormatCandidate? _pickFormatForQuality(
    List<YtAudioFormatCandidate> formats,
    StreamQuality quality,
  ) {
    if (formats.isEmpty) return null;
    final audioOnly = formats.where((f) => f.isAudioOnly).toList();
    final pool = audioOnly.isNotEmpty ? audioOnly : formats;

    switch (quality) {
      case StreamQuality.low:
        // Lowest bandwidth stream (typically ~32-55k Opus/HE-AAC)
        final sortedAsc = List<YtAudioFormatCandidate>.from(pool)
          ..sort((a, b) => a.bitrate.compareTo(b.bitrate));
        return sortedAsc.first;

      case StreamQuality.medium:
        // Balanced ~64-90 kbps (prefer Opus 48kHz)
        final midCandidates = pool
            .where((f) => f.bitrateKbps >= 56 && f.bitrateKbps <= 96)
            .toList();
        if (midCandidates.isNotEmpty) {
          for (final f in midCandidates) {
            if (f.codec == 'OPUS') return f;
          }
          return midCandidates.first;
        }
        return pool[pool.length ~/ 2];

      case StreamQuality.opus:
      case StreamQuality.hires:
      case StreamQuality.lossless:
      case StreamQuality.hq320:
        // Best Opus 48 kHz audio-only stream on YouTube
        for (final f in pool) {
          if (f.codec == 'OPUS') return f;
        }
        return pool.first;

      case StreamQuality.auto:
        // Prefer AAC-LC / M4A for broadest hardware decoding, or best Opus
        for (final f in pool) {
          if (f.codec == 'AAC-LC') return f;
        }
        return pool.first;
    }
  }

  // ===========================================================================
  // PURE PARSING HELPERS (UNIT-TESTABLE WITHOUT NETWORK)
  // ===========================================================================

  static int parseUrlExpiry(String url) {
    final nowSec = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final m = _expiryRe.firstMatch(url);
    if (m != null) {
      final exp = int.tryParse(m.group(1) ?? '') ?? 0;
      if (exp > nowSec + 600) {
        return math.min(exp - 600, nowSec + 4 * 3600);
      }
    }
    return nowSec + 3600;
  }

  static String runsText(dynamic node) {
    if (node is! Map<String, dynamic>) return '';
    final simple = node['simpleText'];
    if (simple is String && simple.trim().isNotEmpty) return simple.trim();
    final runs = node['runs'];
    if (runs is! List) return '';
    final buf = StringBuffer();
    for (final r in runs) {
      if (r is Map<String, dynamic> && r['text'] != null) {
        buf.write(r['text'].toString());
      }
    }
    return buf.toString().trim();
  }

  static int parseDurationText(String raw) {
    final txt = raw.trim();
    if (!_durRe.hasMatch(txt)) return 0;
    final parts = txt.split(':').map((e) => int.tryParse(e) ?? 0).toList();
    if (parts.length == 2) return parts[0] * 60 + parts[1];
    if (parts.length == 3) return parts[0] * 3600 + parts[1] * 60 + parts[2];
    return 0;
  }

  /// Parses duration from YouTube Music play-button accessibility labels such as
  /// `"Play 5000 Miles - Ashley Wallbridge - 3 minutes, 55 seconds"`.
  static int parseAccessibilityDuration(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return 0;
    final lastDash = trimmed.lastIndexOf(' - ');
    final tail = lastDash >= 0 ? trimmed.substring(lastDash + 3).trim() : trimmed;
    final mmss = parseDurationText(tail);
    if (mmss > 0) return mmss;
    final m = _a11yDurRe.firstMatch(tail);
    if (m != null &&
        (m.group(1) != null || m.group(2) != null || m.group(3) != null)) {
      final h = int.tryParse(m.group(1) ?? '') ?? 0;
      final min = int.tryParse(m.group(2) ?? '') ?? 0;
      final s = int.tryParse(m.group(3) ?? '') ?? 0;
      final total = h * 3600 + min * 60 + s;
      if (total > 0) return total;
    }
    return 0;
  }

  static String pickThumbnail(dynamic container, {String videoId = ''}) {
    List<dynamic>? thumbs;
    if (container is Map<String, dynamic>) {
      final mtr = container['musicThumbnailRenderer'];
      if (mtr is Map<String, dynamic>) {
        final t = mtr['thumbnail'];
        if (t is Map<String, dynamic> && t['thumbnails'] is List) {
          thumbs = t['thumbnails'] as List<dynamic>;
        }
      } else if (container['thumbnails'] is List) {
        thumbs = container['thumbnails'] as List<dynamic>;
      }
    }
    if (thumbs != null && thumbs.isNotEmpty) {
      Map<String, dynamic>? best;
      var bestW = -1;
      for (final raw in thumbs.whereType<Map<String, dynamic>>()) {
        final u = (raw['url'] ?? '').toString().trim();
        if (u.isEmpty) continue;
        final w = (raw['width'] is num) ? (raw['width'] as num).toInt() : 0;
        if (w >= bestW) {
          bestW = w;
          best = raw;
        }
      }
      if (best != null) {
        var url = (best['url'] ?? '').toString().trim();
        if (url.startsWith('//')) url = 'https:$url';
        url = ArtworkUrlResolver.upgradePrimary(url);
        if (url.startsWith('http')) return url;
      }
    }
    if (isValidVideoId(videoId)) {
      return 'https://i.ytimg.com/vi/$videoId/maxresdefault.jpg';
    }
    return '';
  }

  static void collectRenderers(
    dynamic node,
    String targetKey,
    List<Map<String, dynamic>> out, {
    int limit = 60,
  }) {
    if (out.length >= limit) return;
    if (node is Map<String, dynamic>) {
      final hit = node[targetKey];
      if (hit is Map<String, dynamic>) {
        out.add(hit);
        if (out.length >= limit) return;
      }
      for (final val in node.values) {
        if (out.length >= limit) return;
        if (val is Map || val is List) {
          collectRenderers(val, targetKey, out, limit: limit);
        }
      }
    } else if (node is List) {
      for (final item in node) {
        if (out.length >= limit) return;
        if (item is Map || item is List) {
          collectRenderers(item, targetKey, out, limit: limit);
        }
      }
    }
  }

  /// Parses tracks from a YouTube Music search response, reading the promoted
  /// Top Result (`musicCardShelfRenderer`) first and inheriting artist credits
  /// for tracks tucked inside a promoted artist card.
  static List<MediaTrack> parseSearchPageTracks(
    Map<String, dynamic> json, {
    bool includeVideos = false,
    int limit = 30,
    bool strictMusicOnly = false,
  }) {
    final results = <MediaTrack>[];
    final seen = <String>{};

    final cards = <Map<String, dynamic>>[];
    if (!includeVideos) {
      collectRenderers(json, 'musicCardShelfRenderer', cards, limit: 4);
      for (final card in cards) {
        final top = parseCardShelfTrack(card);
        if (top != null &&
            (top.videoId ?? '').isNotEmpty &&
            (!strictMusicOnly || !_isCardShelfVideo(card)) &&
            seen.add(top.videoId!)) {
          results.add(top);
          if (results.length >= limit) return results;
        }
      }
    }

    // Build fallback artist credits for songs listed inside a promoted artist card.
    final cardRowCredits = <Map<String, dynamic>, ({String name, String browseId})>{};
    for (final card in cards) {
      final credit = _cardShelfArtistCredit(card);
      if (credit == null) continue;
      final cardRows = <Map<String, dynamic>>[];
      collectRenderers(card, 'musicResponsiveListItemRenderer', cardRows, limit: 10);
      for (final row in cardRows) {
        cardRowCredits[row] = credit;
      }
    }

    final renderers = <Map<String, dynamic>>[];
    collectRenderers(
      json,
      'musicResponsiveListItemRenderer',
      renderers,
      limit: limit * 2,
    );

    for (final r in renderers) {
      if (_isBrowseRow(r)) continue;
      if (strictMusicOnly && _isVideoUploadRow(r)) continue;
      var track = parseResponsiveItem(r, isVideoFilter: includeVideos);
      if (track == null || (track.videoId ?? '').isEmpty) continue;
      final credit = cardRowCredits[r];
      if (credit != null &&
          (track.artist.isEmpty || track.artist == 'YouTube Music')) {
        track = track.copyWith(
          artist: credit.name,
          artistBrowseId:
              track.artistBrowseId.isEmpty ? credit.browseId : track.artistBrowseId,
        );
      }
      if (seen.add(track.videoId!)) {
        results.add(track);
        if (results.length >= limit) break;
      }
    }

    return results;
  }

  static bool _isBrowseRow(Map<String, dynamic> item) {
    final pageType = _nestedStr(item, const [
      'navigationEndpoint',
      'browseEndpoint',
      'browseEndpointContextSupportedConfigs',
      'browseEndpointContextMusicConfig',
      'pageType',
    ]);
    return pageType == 'MUSIC_PAGE_TYPE_ALBUM' ||
        pageType == 'MUSIC_PAGE_TYPE_ARTIST' ||
        pageType == 'MUSIC_PAGE_TYPE_PLAYLIST' ||
        pageType == 'MUSIC_PAGE_TYPE_USER_CHANNEL';
  }

  static bool _isVideoUploadRow(Map<String, dynamic> item) {
    final videoType = _nestedStr(item, const [
      'overlay',
      'musicItemThumbnailOverlayRenderer',
      'content',
      'musicPlayButtonRenderer',
      'playNavigationEndpoint',
      'watchEndpoint',
      'watchEndpointMusicSupportedConfigs',
      'watchEndpointMusicConfig',
      'musicVideoType',
    ]);
    if (videoType == 'MUSIC_VIDEO_TYPE_OMV' ||
        videoType == 'MUSIC_VIDEO_TYPE_UGC') {
      return true;
    }
    final flexCols = item['flexColumns'];
    if (flexCols is List && flexCols.length > 1 && flexCols[1] is Map<String, dynamic>) {
      final col1 = (flexCols[1] as Map<String, dynamic>)['musicResponsiveListItemFlexColumnRenderer'];
      if (col1 is Map<String, dynamic>) {
        final sub = runsText(col1['text']).toLowerCase();
        if (sub.startsWith('video •') || sub.contains('• video •')) {
          return true;
        }
      }
    }
    return false;
  }

  static bool _isCardShelfVideo(Map<String, dynamic> card) {
    final videoType = _nestedStr(card, const [
      'onTap',
      'watchEndpoint',
      'watchEndpointMusicSupportedConfigs',
      'watchEndpointMusicConfig',
      'musicVideoType',
    ]);
    if (videoType == 'MUSIC_VIDEO_TYPE_OMV' ||
        videoType == 'MUSIC_VIDEO_TYPE_UGC') {
      return true;
    }
    final sub = runsText(card['subtitle']).toLowerCase();
    return sub.startsWith('video •') || sub == 'video';
  }

  static ({String name, String browseId})? _cardShelfArtistCredit(
    Map<String, dynamic> card,
  ) {
    final pageType = _nestedStr(card, const [
      'onTap',
      'browseEndpoint',
      'browseEndpointContextSupportedConfigs',
      'browseEndpointContextMusicConfig',
      'pageType',
    ]);
    if (!pageType.contains('ARTIST')) return null;
    final name = runsText(card['title']).trim();
    if (name.isEmpty) return null;
    final browseId = _nestedStr(card, const ['onTap', 'browseEndpoint', 'browseId']).trim();
    return (name: name, browseId: browseId);
  }

  /// Parses a promoted Top Result song from `musicCardShelfRenderer`.
  static MediaTrack? parseCardShelfTrack(Map<String, dynamic> card) {
    final videoId = _nestedStr(card, const ['onTap', 'watchEndpoint', 'videoId']);
    if (!isValidVideoId(videoId)) return null;
    final title = runsText(card['title']).trim();
    if (title.isEmpty) return null;

    final artists = <String>[];
    var artistBrowseId = '';
    var album = '';
    var durationSec = 0;
    final metaParts = <String>[];

    final subRuns = card['subtitle'] is Map<String, dynamic> &&
            (card['subtitle'] as Map<String, dynamic>)['runs'] is List
        ? ((card['subtitle'] as Map<String, dynamic>)['runs'] as List<dynamic>)
            .whereType<Map<String, dynamic>>()
        : const <Map<String, dynamic>>[];

    for (final r in subRuns) {
      final txt = (r['text'] ?? '').toString().trim();
      if (txt.isEmpty || txt == '•' || txt == '·' || txt == '&' || txt == ',') {
        continue;
      }
      final pt = _nestedStr(r, const [
        'navigationEndpoint',
        'browseEndpoint',
        'browseEndpointContextSupportedConfigs',
        'browseEndpointContextMusicConfig',
        'pageType',
      ]);
      if (pt == 'MUSIC_PAGE_TYPE_ARTIST' ||
          pt == 'MUSIC_PAGE_TYPE_USER_CHANNEL') {
        if (!artists.contains(txt)) artists.add(txt);
        if (artistBrowseId.isEmpty) {
          final bid = _nestedStr(r, const ['navigationEndpoint', 'browseEndpoint', 'browseId']).trim();
          if (bid.isNotEmpty) artistBrowseId = bid;
        }
        continue;
      }
      if (pt == 'MUSIC_PAGE_TYPE_ALBUM') {
        album = txt;
        continue;
      }
      final d = parseDurationText(txt);
      if (d > 0) {
        durationSec = d;
        continue;
      }
      metaParts.add(txt);
    }

    if (artists.isEmpty) {
      for (final mp in metaParts) {
        final low = mp.toLowerCase();
        if (const {'song', 'video', 'single', 'ep', 'album', 'explicit'}
            .contains(low)) {
          continue;
        }
        if (_viewsRe.hasMatch(mp)) continue;
        artists.add(mp);
        break;
      }
    }

    if (durationSec > 0) {
      rememberDuration(videoId, durationSec);
    } else {
      durationSec = cachedDurationFor(videoId);
    }

    final artwork = pickThumbnail(card['thumbnail'], videoId: videoId);
    final id = 'ytm_$videoId';
    return MediaTrack(
      id: id,
      title: title,
      artist: artists.isNotEmpty ? artists.join(', ') : 'YouTube Music',
      album: album,
      artistBrowseId: artistBrowseId,
      provider: TrackProvider.ytmusic,
      videoId: videoId,
      durationSec: durationSec,
      artworkUrl: artwork,
      isLosslessAvailable: true,
      accentSeed: id.hashCode,
    );
  }

  static MediaTrack? parseResponsiveItem(
    Map<String, dynamic> item, {
    bool isVideoFilter = false,
  }) {
    final flexCols = item['flexColumns'] is List
        ? (item['flexColumns'] as List<dynamic>)
            .whereType<Map<String, dynamic>>()
            .toList()
        : const <Map<String, dynamic>>[];
    final fixedCols = item['fixedColumns'] is List
        ? (item['fixedColumns'] as List<dynamic>)
            .whereType<Map<String, dynamic>>()
            .toList()
        : const <Map<String, dynamic>>[];

    final firstCol = flexCols.isNotEmpty
        ? flexCols[0]['musicResponsiveListItemFlexColumnRenderer']
        : null;
    final firstText =
        firstCol is Map<String, dynamic> ? firstCol['text'] : null;
    var title = runsText(firstText);
    if (title.isEmpty) return null;

    var videoId = _nestedStr(item, const ['playlistItemData', 'videoId']);
    if (videoId.isEmpty) {
      videoId = _nestedStr(item, const [
        'overlay',
        'musicItemThumbnailOverlayRenderer',
        'content',
        'musicPlayButtonRenderer',
        'playNavigationEndpoint',
        'watchEndpoint',
        'videoId',
      ]);
    }
    if (videoId.isEmpty && firstText is Map<String, dynamic>) {
      final runs = firstText['runs'];
      if (runs is List && runs.isNotEmpty && runs[0] is Map<String, dynamic>) {
        videoId = _nestedStr(
          runs[0] as Map<String, dynamic>,
          const ['navigationEndpoint', 'watchEndpoint', 'videoId'],
        );
      }
    }
    if (!isValidVideoId(videoId)) return null;

    final artists = <String>[];
    var artistBrowseId = '';
    var album = '';
    var durationSec = 0;
    final metaParts = <String>[];

    if (flexCols.length > 1) {
      final col1 = flexCols[1]['musicResponsiveListItemFlexColumnRenderer'];
      final runs = col1 is Map<String, dynamic> &&
              col1['text'] is Map<String, dynamic> &&
              (col1['text'] as Map<String, dynamic>)['runs'] is List
          ? ((col1['text'] as Map<String, dynamic>)['runs'] as List<dynamic>)
              .whereType<Map<String, dynamic>>()
          : const <Map<String, dynamic>>[];
      for (final r in runs) {
        final txt = (r['text'] ?? '').toString().trim();
        if (txt.isEmpty ||
            txt == '•' ||
            txt == '·' ||
            txt == '&' ||
            txt == ',') {
          continue;
        }
        final pt = _nestedStr(r, const [
          'navigationEndpoint',
          'browseEndpoint',
          'browseEndpointContextSupportedConfigs',
          'browseEndpointContextMusicConfig',
          'pageType',
        ]);
        if (pt == 'MUSIC_PAGE_TYPE_ARTIST' ||
            pt == 'MUSIC_PAGE_TYPE_USER_CHANNEL') {
          if (!artists.contains(txt)) artists.add(txt);
          if (artistBrowseId.isEmpty) {
            final bid = _nestedStr(r, const [
              'navigationEndpoint',
              'browseEndpoint',
              'browseId',
            ]).trim();
            if (bid.isNotEmpty) artistBrowseId = bid;
          }
          continue;
        }
        if (pt == 'MUSIC_PAGE_TYPE_ALBUM') {
          album = txt;
          continue;
        }
        final d = parseDurationText(txt);
        if (d > 0) {
          durationSec = d;
          continue;
        }
        metaParts.add(txt);
      }
    }

    for (var i = 2; i < flexCols.length && durationSec == 0; i++) {
      final extraCol = flexCols[i]['musicResponsiveListItemFlexColumnRenderer'];
      if (extraCol is Map<String, dynamic>) {
        final d = parseDurationText(runsText(extraCol['text']));
        if (d > 0) durationSec = d;
      }
    }

    for (final fc in fixedCols) {
      final inner = fc['musicResponsiveListItemFixedColumnRenderer'];
      if (inner is Map<String, dynamic>) {
        var d = parseDurationText(runsText(inner['text']));
        if (d == 0) {
          d = parseAccessibilityDuration(
            _nestedStr(
              inner,
              const ['text', 'accessibility', 'accessibilityData', 'label'],
            ),
          );
        }
        if (d > 0) durationSec = d;
      }
    }

    if (durationSec == 0) {
      final playLabel = _nestedStr(item, const [
        'overlay',
        'musicItemThumbnailOverlayRenderer',
        'content',
        'musicPlayButtonRenderer',
        'accessibilityPlayData',
        'accessibilityData',
        'label',
      ]);
      durationSec = parseAccessibilityDuration(playLabel);
      if (durationSec == 0) {
        final pauseLabel = _nestedStr(item, const [
          'overlay',
          'musicItemThumbnailOverlayRenderer',
          'content',
          'musicPlayButtonRenderer',
          'accessibilityPauseData',
          'accessibilityData',
          'label',
        ]);
        durationSec = parseAccessibilityDuration(pauseLabel);
      }
    }

    if (artists.isEmpty) {
      for (final mp in metaParts) {
        final low = mp.toLowerCase();
        if (const {'song', 'video', 'single', 'ep', 'album', 'explicit'}
            .contains(low)) {
          continue;
        }
        if (_viewsRe.hasMatch(mp)) continue;
        artists.add(mp);
        break;
      }
    }

    var artistStr = artists.isNotEmpty ? artists.join(', ') : 'YouTube Music';
    final isVideoType = isVideoFilter || metaParts.contains('Video');
    if (isVideoType) {
      final m = _artistTitleSplitRe.firstMatch(title);
      if (m != null) {
        final parsedArtist = (m.group(1) ?? '').trim();
        final parsedTitle = (m.group(2) ?? '')
            .replaceAll(RegExp(r'\s*\|.*$'), '')
            .replaceAll(_videoJunkRe, '')
            .trim();
        if (parsedArtist.isNotEmpty &&
            parsedTitle.isNotEmpty &&
            parsedArtist.length <= 60) {
          artistStr = parsedArtist;
          title = parsedTitle;
        }
      }
    }

    if (durationSec > 0) {
      rememberDuration(videoId, durationSec);
    } else {
      durationSec = cachedDurationFor(videoId);
    }

    final artwork = pickThumbnail(item['thumbnail'], videoId: videoId);
    final id = 'ytm_$videoId';
    return MediaTrack(
      id: id,
      title: title,
      artist: artistStr,
      album: album,
      artistBrowseId: artistBrowseId,
      provider: TrackProvider.ytmusic,
      videoId: videoId,
      durationSec: durationSec,
      artworkUrl: artwork,
      isLosslessAvailable: true,
      accentSeed: id.hashCode,
    );
  }

  static MediaTrack? parseTwoRowItem(Map<String, dynamic> item) {
    final title = runsText(item['title']);
    if (title.isEmpty) return null;
    final videoId = _nestedStr(item, const [
      'navigationEndpoint',
      'watchEndpoint',
      'videoId',
    ]);
    if (!isValidVideoId(videoId)) return null;

    final subtitle = runsText(item['subtitle']);
    var artist = 'YouTube Music';
    var durationSec = 0;
    for (final part in subtitle.split(RegExp(r'\s*[•·]\s*'))) {
      final trimmed = part.trim();
      final lp = trimmed.toLowerCase();
      if (lp.isEmpty) continue;
      final parsedDur = parseDurationText(trimmed);
      if (parsedDur > 0) {
        if (durationSec == 0) durationSec = parsedDur;
        continue;
      }
      if (artist == 'YouTube Music' &&
          lp != 'song' &&
          lp != 'video' &&
          !lp.contains('views') &&
          !lp.contains('plays')) {
        artist = trimmed;
      }
    }
    if (durationSec == 0) {
      for (final overlayKey in const ['thumbnailOverlay', 'overlay']) {
        final playLabel = _nestedStr(item, [
          overlayKey,
          'musicItemThumbnailOverlayRenderer',
          'content',
          'musicPlayButtonRenderer',
          'accessibilityPlayData',
          'accessibilityData',
          'label',
        ]);
        durationSec = parseAccessibilityDuration(playLabel);
        if (durationSec > 0) break;
        final pauseLabel = _nestedStr(item, [
          overlayKey,
          'musicItemThumbnailOverlayRenderer',
          'content',
          'musicPlayButtonRenderer',
          'accessibilityPauseData',
          'accessibilityData',
          'label',
        ]);
        durationSec = parseAccessibilityDuration(pauseLabel);
        if (durationSec > 0) break;
      }
    }
    if (durationSec > 0) {
      rememberDuration(videoId, durationSec);
    } else {
      durationSec = cachedDurationFor(videoId);
    }
    final artwork = pickThumbnail(item['thumbnailRenderer'], videoId: videoId);
    final id = 'ytm_$videoId';
    return MediaTrack(
      id: id,
      title: title,
      artist: artist,
      provider: TrackProvider.ytmusic,
      videoId: videoId,
      durationSec: durationSec,
      artworkUrl: artwork,
      isLosslessAvailable: true,
      accentSeed: id.hashCode,
    );
  }

  /// Parses an InnerTube `music/get_search_suggestions` payload into popular
  /// keyword suggestions plus instant Song, Artist, and Album matches.
  static YtmInstantSuggestions parseSearchSuggestionsResponse(
    Map<String, dynamic> json, {
    required String query,
  }) {
    final keywords = <String>[];
    final seenKeywords = <String>{};
    final topSongs = <MediaTrack>[];
    final seenSongs = <String>{};
    final topArtists = <YtmArtistResult>[];
    final seenArtists = <String>{};
    final topAlbums = <YtmAlbumResult>[];
    final seenAlbums = <String>{};
    final topPlaylists = <YtmPlaylistResult>[];
    final seenPlaylists = <String>{};

    void acceptKeywordRenderer(Map<String, dynamic> sr) {
      var text = runsText(sr['suggestion']);
      if (text.isEmpty) {
        text = _nestedStr(sr, const [
          'navigationEndpoint',
          'searchEndpoint',
          'query',
        ]);
      }
      final clean = text.trim();
      if (clean.isNotEmpty && seenKeywords.add(clean.toLowerCase())) {
        keywords.add(clean);
      }
    }

    final historyRenderers = <Map<String, dynamic>>[];
    collectRenderers(
      json,
      'historySuggestionRenderer',
      historyRenderers,
      limit: 5,
    );
    for (final hr in historyRenderers) {
      acceptKeywordRenderer(hr);
    }

    final suggestionRenderers = <Map<String, dynamic>>[];
    collectRenderers(
      json,
      'searchSuggestionRenderer',
      suggestionRenderers,
      limit: 12,
    );
    for (final sr in suggestionRenderers) {
      acceptKeywordRenderer(sr);
      if (keywords.length >= 10) break;
    }

    final entityRenderers = <Map<String, dynamic>>[];
    collectRenderers(
      json,
      'musicResponsiveListItemRenderer',
      entityRenderers,
      limit: 12,
    );
    for (final er in entityRenderers) {
      final pageType = _nestedStr(er, const [
        'navigationEndpoint',
        'browseEndpoint',
        'browseEndpointContextSupportedConfigs',
        'browseEndpointContextMusicConfig',
        'pageType',
      ]);

      if (pageType == 'MUSIC_PAGE_TYPE_ARTIST' ||
          pageType == 'MUSIC_PAGE_TYPE_USER_CHANNEL') {
        final artist = parseArtistItem(er);
        if (artist != null) {
          final key = artist.browseId.isNotEmpty
              ? artist.browseId
              : artist.name.toLowerCase();
          if (seenArtists.add(key)) {
            topArtists.add(artist);
          }
        }
        continue;
      }

      if (pageType == 'MUSIC_PAGE_TYPE_ALBUM') {
        final album = parseAlbumItem(er);
        if (album != null) {
          final key = album.browseId.isNotEmpty
              ? album.browseId
              : album.title.toLowerCase();
          if (seenAlbums.add(key)) {
            topAlbums.add(album);
          }
        }
        continue;
      }

      if (pageType == 'MUSIC_PAGE_TYPE_PLAYLIST') {
        final playlist = parsePlaylistItem(er);
        if (playlist != null) {
          final key = playlist.browseId.isNotEmpty
              ? playlist.browseId
              : playlist.title.toLowerCase();
          if (seenPlaylists.add(key)) {
            topPlaylists.add(playlist);
          }
        }
        continue;
      }

      final track = parseResponsiveItem(er);
      if (track != null &&
          (track.videoId ?? '').isNotEmpty &&
          seenSongs.add(track.videoId!)) {
        topSongs.add(track);
      }
    }

    return YtmInstantSuggestions(
      query: query,
      keywords: keywords.take(10).toList(growable: false),
      topSongs: topSongs.take(3).toList(growable: false),
      topArtists: topArtists.take(2).toList(growable: false),
      topAlbums: topAlbums.take(2).toList(growable: false),
      topPlaylists: topPlaylists.take(2).toList(growable: false),
    );
  }

  /// Parses an Artist `musicResponsiveListItemRenderer` row.
  static YtmArtistResult? parseArtistItem(Map<String, dynamic> item) {
    final flexCols = (item['flexColumns'] is List)
        ? (item['flexColumns'] as List<dynamic>)
            .whereType<Map<String, dynamic>>()
            .toList()
        : const <Map<String, dynamic>>[];
    if (flexCols.isEmpty) return null;

    final col0 = flexCols[0]['musicResponsiveListItemFlexColumnRenderer'];
    final name = col0 is Map<String, dynamic> ? runsText(col0['text']) : '';
    if (name.isEmpty) return null;

    final browseId = _nestedStr(item, const [
      'navigationEndpoint',
      'browseEndpoint',
      'browseId',
    ]);
    final subtitleRaw = flexCols.length > 1
        ? (() {
            final c1 = flexCols[1]['musicResponsiveListItemFlexColumnRenderer'];
            return c1 is Map<String, dynamic> ? runsText(c1['text']) : '';
          })()
        : '';

    final shufflePlaylistId = _nestedStr(item, const [
      'overlay',
      'musicItemThumbnailOverlayRenderer',
      'content',
      'musicPlayButtonRenderer',
      'playNavigationEndpoint',
      'watchPlaylistEndpoint',
      'playlistId',
    ]);

    final artwork = pickThumbnail(item['thumbnail']);
    return YtmArtistResult(
      browseId: browseId,
      name: name,
      subtitle: subtitleRaw.isNotEmpty ? subtitleRaw : 'Artist',
      artworkUrl: artwork,
      shufflePlaylistId: shufflePlaylistId,
    );
  }

  /// Parses an Album / Single / EP `musicResponsiveListItemRenderer` row.
  static YtmAlbumResult? parseAlbumItem(Map<String, dynamic> item) {
    final flexCols = (item['flexColumns'] is List)
        ? (item['flexColumns'] as List<dynamic>)
            .whereType<Map<String, dynamic>>()
            .toList()
        : const <Map<String, dynamic>>[];
    if (flexCols.isEmpty) return null;

    final col0 = flexCols[0]['musicResponsiveListItemFlexColumnRenderer'];
    final title = col0 is Map<String, dynamic> ? runsText(col0['text']) : '';
    if (title.isEmpty) return null;

    final browseId = _nestedStr(item, const [
      'navigationEndpoint',
      'browseEndpoint',
      'browseId',
    ]);
    final playlistId = _nestedStr(item, const [
      'overlay',
      'musicItemThumbnailOverlayRenderer',
      'content',
      'musicPlayButtonRenderer',
      'playNavigationEndpoint',
      'watchPlaylistEndpoint',
      'playlistId',
    ]);

    var typeLabel = 'Album';
    var artist = '';
    var year = '';
    if (flexCols.length > 1) {
      final col1 = flexCols[1]['musicResponsiveListItemFlexColumnRenderer'];
      final sub = col1 is Map<String, dynamic> ? runsText(col1['text']) : '';
      final parts = sub
          .split(RegExp(r'\s*[•·]\s*'))
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toList();
      for (final p in parts) {
        final low = p.toLowerCase();
        if (low == 'album' || low == 'single' || low == 'ep') {
          typeLabel = p;
        } else if (RegExp(r'^(19|20)\d{2}$').hasMatch(p)) {
          year = p;
        } else if (artist.isEmpty) {
          artist = p;
        }
      }
    }

    final artwork = pickThumbnail(item['thumbnail']);
    return YtmAlbumResult(
      browseId: browseId,
      title: title,
      artist: artist,
      year: year,
      typeLabel: typeLabel,
      artworkUrl: artwork,
      playlistId: playlistId,
    );
  }

  /// Parses a Playlist `musicResponsiveListItemRenderer` row.
  static YtmPlaylistResult? parsePlaylistItem(Map<String, dynamic> item) {
    final flexCols = (item['flexColumns'] is List)
        ? (item['flexColumns'] as List<dynamic>)
            .whereType<Map<String, dynamic>>()
            .toList()
        : const <Map<String, dynamic>>[];
    if (flexCols.isEmpty) return null;

    final col0 = flexCols[0]['musicResponsiveListItemFlexColumnRenderer'];
    final title = col0 is Map<String, dynamic> ? runsText(col0['text']) : '';
    if (title.isEmpty) return null;

    final browseId = _nestedStr(item, const [
      'navigationEndpoint',
      'browseEndpoint',
      'browseId',
    ]);

    var author = '';
    var trackCountText = '';
    if (flexCols.length > 1) {
      final col1 = flexCols[1]['musicResponsiveListItemFlexColumnRenderer'];
      final sub = col1 is Map<String, dynamic> ? runsText(col1['text']) : '';
      final parts = sub
          .split(RegExp(r'\s*[•·]\s*'))
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty && e.toLowerCase() != 'playlist')
          .toList();
      for (final p in parts) {
        if (RegExp(r'\b(songs?|tracks?|views?)\b', caseSensitive: false)
            .hasMatch(p)) {
          if (trackCountText.isEmpty) trackCountText = p;
        } else if (author.isEmpty) {
          author = p;
        }
      }
    }

    final artwork = pickThumbnail(item['thumbnail']);
    return YtmPlaylistResult(
      browseId: browseId,
      title: title,
      author: author,
      trackCountText: trackCountText,
      artworkUrl: artwork,
    );
  }

  /// Extracts playable tracks from a YouTube Music `browse` response (Artist
  /// Top Songs, Album tracklist, or Playlist items), inheriting header cover
  /// artwork when album rows omit per-track thumbnails.
  static List<MediaTrack> parseBrowseTracksResponse(
    Map<String, dynamic> json, {
    String fallbackArtwork = '',
    String fallbackArtist = '',
    String fallbackAlbum = '',
    int limit = 30,
  }) {
    var headerArtwork = fallbackArtwork.trim();
    if (headerArtwork.isEmpty) {
      final headers = <Map<String, dynamic>>[];
      collectRenderers(
        json,
        'musicResponsiveHeaderRenderer',
        headers,
        limit: 2,
      );
      collectRenderers(json, 'musicDetailHeaderRenderer', headers, limit: 2);
      for (final h in headers) {
        final thumb = pickThumbnail(h['thumbnail']);
        if (thumb.isNotEmpty) {
          headerArtwork = thumb;
          break;
        }
      }
    }

    final renderers = <Map<String, dynamic>>[];
    collectRenderers(
      json,
      'musicResponsiveListItemRenderer',
      renderers,
      limit: limit * 2,
    );

    final results = <MediaTrack>[];
    final seen = <String>{};
    for (final r in renderers) {
      final parsed = parseResponsiveItem(r);
      if (parsed == null || (parsed.videoId ?? '').isEmpty) continue;
      if (!seen.add(parsed.videoId!)) continue;

      final hasOwnThumb = r['thumbnail'] != null;
      final effectiveArtwork = !hasOwnThumb && headerArtwork.isNotEmpty
          ? headerArtwork
          : parsed.artworkUrl;
      final effectiveArtist =
          parsed.artist == 'YouTube Music' && fallbackArtist.trim().isNotEmpty
              ? fallbackArtist.trim()
              : parsed.artist;
      final effectiveAlbum =
          parsed.album.isEmpty && fallbackAlbum.trim().isNotEmpty
              ? fallbackAlbum.trim()
              : parsed.album;

      results.add(
        parsed.copyWith(
          artworkUrl: effectiveArtwork,
          artist: effectiveArtist,
          album: effectiveAlbum,
        ),
      );
      if (results.length >= limit) break;
    }
    return results;
  }

  /// Pure parser for a YouTube Music Artist Channel InnerTube `browse` payload.
  ///
  /// Extracts hero metadata (`musicImmersiveHeaderRenderer` /
  /// `musicVisualHeaderRenderer`), the `Top songs` `musicShelfRenderer` +
  /// `Show all` (`bottomEndpoint`), and all `musicCarouselShelfRenderer`
  /// sections (`Albums`, `Singles & EPs`, `Videos`, `Live performances`,
  /// `Featured on`, `Playlists`, `Fans might also like`).
  static YtmArtistChannelData parseArtistChannelResponse(
    Map<String, dynamic> json, {
    required String browseId,
    String fallbackName = '',
    String fallbackArtwork = '',
  }) {
    var name = fallbackName.trim();
    var artworkUrl = fallbackArtwork.trim();
    var subscribersText = '';
    var description = '';
    var shufflePlaylistId = '';
    var radioPlaylistId = '';

    final headers = <Map<String, dynamic>>[];
    collectRenderers(json, 'musicImmersiveHeaderRenderer', headers, limit: 2);
    collectRenderers(json, 'musicVisualHeaderRenderer', headers, limit: 2);
    for (final h in headers) {
      final t = runsText(h['title']).trim();
      if (t.isNotEmpty) name = t;
      final primaryThumb = pickThumbnail(h['thumbnail']);
      final thumb = primaryThumb.isNotEmpty
          ? primaryThumb
          : pickThumbnail(h['foregroundThumbnail']);
      if (thumb.isNotEmpty) artworkUrl = thumb;
      final desc = runsText(h['description']).trim();
      if (desc.isNotEmpty) description = desc;
      final subs = runsText(
        _nestedMap(
          h,
          const ['subscriptionButton', 'subscribeButtonRenderer'],
        )?['subscriberCountText'],
      ).trim();
      if (subs.isNotEmpty) subscribersText = subs;
      final shuf = _nestedStr(h, const [
        'playButton',
        'buttonRenderer',
        'navigationEndpoint',
        'watchEndpoint',
        'playlistId',
      ]);
      if (shuf.isNotEmpty) shufflePlaylistId = shuf;
      final radio = _nestedStr(h, const [
        'startRadioButton',
        'buttonRenderer',
        'navigationEndpoint',
        'watchEndpoint',
        'playlistId',
      ]);
      if (radio.isNotEmpty) radioPlaylistId = radio;
    }

    // 1. Top Songs `musicShelfRenderer` (5 preview rows + `bottomEndpoint` Show All)
    final topSongs = <MediaTrack>[];
    var songsBrowseId = '';
    var songsParams = '';
    final musicShelves = <Map<String, dynamic>>[];
    collectRenderers(json, 'musicShelfRenderer', musicShelves, limit: 4);
    for (final shelf in musicShelves) {
      final contents = shelf['contents'];
      if (contents is! List) continue;
      final seenVids = <String>{};
      for (final entry in contents) {
        if (entry is! Map) continue;
        final row = entry['musicResponsiveListItemRenderer'];
        if (row is! Map) continue;
        final parsed = parseResponsiveItem(Map<String, dynamic>.from(row));
        if (parsed == null || (parsed.videoId ?? '').isEmpty) continue;
        if (!seenVids.add(parsed.videoId!)) continue;
        topSongs.add(
          parsed.copyWith(
            artist: parsed.artist == 'YouTube Music' && name.isNotEmpty
                ? name
                : parsed.artist,
            artworkUrl: parsed.artworkUrl.isEmpty && artworkUrl.isNotEmpty
                ? artworkUrl
                : parsed.artworkUrl,
          ),
        );
      }
      final be = _nestedMap(shelf, const ['bottomEndpoint', 'browseEndpoint']);
      if (be != null) {
        final bid = (be['browseId'] ?? '').toString().trim();
        final p = (be['params'] ?? '').toString().trim();
        if (bid.isNotEmpty) {
          songsBrowseId = bid;
          songsParams = p;
        }
      }
      if (topSongs.isNotEmpty) break;
    }

    // 2. Discography & related carousels (`musicCarouselShelfRenderer`)
    final shelves = <YtmArtistShelf>[];
    final carousels = <Map<String, dynamic>>[];
    collectRenderers(json, 'musicCarouselShelfRenderer', carousels, limit: 12);
    for (final carousel in carousels) {
      final basicHeader = _nestedMap(
        carousel,
        const ['header', 'musicCarouselShelfBasicHeaderRenderer'],
      );
      if (basicHeader == null) continue;
      final title = runsText(basicHeader['title']).trim();
      if (title.isEmpty) continue;

      var moreBrowseId = _nestedStr(basicHeader, const [
        'moreContentButton',
        'buttonRenderer',
        'navigationEndpoint',
        'browseEndpoint',
        'browseId',
      ]);
      var moreParams = _nestedStr(basicHeader, const [
        'moreContentButton',
        'buttonRenderer',
        'navigationEndpoint',
        'browseEndpoint',
        'params',
      ]);
      if (moreBrowseId.isEmpty) {
        final titleRuns = basicHeader['title'] is Map
            ? (basicHeader['title'] as Map)['runs']
            : null;
        if (titleRuns is List && titleRuns.isNotEmpty && titleRuns.first is Map) {
          final firstRun = Map<String, dynamic>.from(titleRuns.first as Map);
          moreBrowseId = _nestedStr(firstRun, const [
            'navigationEndpoint',
            'browseEndpoint',
            'browseId',
          ]);
          moreParams = _nestedStr(firstRun, const [
            'navigationEndpoint',
            'browseEndpoint',
            'params',
          ]);
        }
      }

      final contents = carousel['contents'];
      if (contents is! List || contents.isEmpty) continue;

      final shelf = _parseArtistCarouselItems(
        title: title,
        rawItems: contents,
        fallbackArtist: name,
        moreBrowseId: moreBrowseId,
        moreParams: moreParams,
      );
      if (shelf != null && !shelf.isEmpty) {
        shelves.add(shelf);
      }
    }

    return YtmArtistChannelData(
      browseId: browseId,
      name: name.isNotEmpty ? name : 'Artist',
      artworkUrl: artworkUrl,
      subscribersText: subscribersText,
      description: description,
      topSongs: List<MediaTrack>.unmodifiable(topSongs),
      songsBrowseId: songsBrowseId,
      songsParams: songsParams,
      shufflePlaylistId: shufflePlaylistId,
      radioPlaylistId: radioPlaylistId,
      shelves: List<YtmArtistShelf>.unmodifiable(shelves),
    );
  }

  /// Pure parser for a YouTube Music Artist shelf `"More"` / `"Show all"`
  /// grid/list browse response (`MPADUC...`, `VL...`, or `UC...` + `params`).
  static YtmArtistShelf parseArtistShelfGridResponse(
    Map<String, dynamic> json, {
    required String title,
    required YtmArtistShelfKind kind,
    String fallbackArtist = '',
  }) {
    final twoRowItems = <Map<String, dynamic>>[];
    collectRenderers(json, 'musicTwoRowItemRenderer', twoRowItems, limit: 500);
    if (twoRowItems.isNotEmpty) {
      final wrapped = twoRowItems
          .map((r) => <String, dynamic>{'musicTwoRowItemRenderer': r})
          .toList(growable: false);
      final parsed = _parseArtistCarouselItems(
        title: title,
        rawItems: wrapped,
        fallbackArtist: fallbackArtist,
        forcedKind: kind,
      );
      if (parsed != null && !parsed.isEmpty) return parsed;
    }

    // Fallback: some "Show all" shelves (e.g. Videos / Playlists) render as
    // `musicResponsiveListItemRenderer` rows.
    if (kind == YtmArtistShelfKind.videos) {
      final tracks = parseBrowseTracksResponse(
        json,
        fallbackArtist: fallbackArtist,
        limit: 500,
      );
      return YtmArtistShelf(
        title: title,
        kind: kind,
        videos: tracks,
      );
    }

    return YtmArtistShelf(title: title, kind: kind);
  }

  static YtmArtistShelf? _parseArtistCarouselItems({
    required String title,
    required List<dynamic> rawItems,
    required String fallbackArtist,
    String moreBrowseId = '',
    String moreParams = '',
    YtmArtistShelfKind? forcedKind,
  }) {
    final titleLower = title.toLowerCase();
    final albums = <YtmAlbumResult>[];
    final playlists = <YtmPlaylistResult>[];
    final videos = <MediaTrack>[];
    final artists = <YtmArtistResult>[];
    final seenIds = <String>{};

    for (final raw in rawItems) {
      if (raw is! Map) continue;
      final twoRow = raw['musicTwoRowItemRenderer'];
      if (twoRow is! Map) continue;
      final item = Map<String, dynamic>.from(twoRow);

      final itemTitle = runsText(item['title']).trim();
      if (itemTitle.isEmpty) continue;
      final subtitle = runsText(item['subtitle']).trim();
      final artwork = pickThumbnail(item['thumbnailRenderer']);

      final watchVideoId = _nestedStr(
        item,
        const ['navigationEndpoint', 'watchEndpoint', 'videoId'],
      );
      if (watchVideoId.isNotEmpty) {
        if (!seenIds.add('v:$watchVideoId')) continue;
        final parts = subtitle
            .split('•')
            .map((s) => s.trim())
            .where((s) => s.isNotEmpty)
            .toList();
        final artistName = parts.isNotEmpty &&
                !parts.first.toLowerCase().contains('view') &&
                !parts.first.toLowerCase().contains('play')
            ? parts.first
            : (fallbackArtist.isNotEmpty ? fallbackArtist : 'YouTube Music');
        videos.add(
          MediaTrack(
            id: 'ytm_$watchVideoId',
            title: itemTitle,
            artist: artistName,
            album: title,
            provider: TrackProvider.ytmusic,
            videoId: watchVideoId,
            artworkUrl: artwork,
            accentSeed: watchVideoId.hashCode.abs(),
          ),
        );
        continue;
      }

      final browseId = _nestedStr(
        item,
        const ['navigationEndpoint', 'browseEndpoint', 'browseId'],
      );
      final pageType = _nestedStr(item, const [
        'navigationEndpoint',
        'browseEndpoint',
        'browseEndpointContextSupportedConfigs',
        'browseEndpointContextMusicConfig',
        'pageType',
      ]);
      if (browseId.isEmpty) continue;

      if (pageType == 'MUSIC_PAGE_TYPE_ARTIST' || browseId.startsWith('UC')) {
        if (!seenIds.add('a:$browseId')) continue;
        artists.add(
          YtmArtistResult(
            browseId: browseId,
            name: itemTitle,
            subtitle: subtitle.isNotEmpty ? subtitle : 'Artist',
            artworkUrl: artwork,
          ),
        );
      } else if (pageType == 'MUSIC_PAGE_TYPE_ALBUM' ||
          browseId.startsWith('MPREb_')) {
        if (!seenIds.add('alb:$browseId')) continue;
        final parts = subtitle
            .split('•')
            .map((s) => s.trim())
            .where((s) => s.isNotEmpty)
            .toList();
        var typeLabel = titleLower.contains('single') ? 'Single' : 'Album';
        var year = '';
        for (final p in parts) {
          final pl = p.toLowerCase();
          if (pl == 'album' || pl == 'ep' || pl == 'single') {
            typeLabel = p;
          } else if (RegExp(r'^\d{4}$').hasMatch(p)) {
            year = p;
          }
        }
        albums.add(
          YtmAlbumResult(
            browseId: browseId,
            title: itemTitle,
            artist: fallbackArtist,
            year: year,
            typeLabel: typeLabel,
            artworkUrl: artwork,
          ),
        );
      } else {
        if (!seenIds.add('pl:$browseId')) continue;
        playlists.add(
          YtmPlaylistResult(
            browseId: browseId,
            title: itemTitle,
            author: subtitle.isNotEmpty ? subtitle : fallbackArtist,
            artworkUrl: artwork,
          ),
        );
      }
    }

    final resolvedKind = forcedKind ??
        (() {
          if (artists.isNotEmpty &&
              albums.isEmpty &&
              videos.isEmpty &&
              playlists.isEmpty) {
            return YtmArtistShelfKind.artists;
          }
          if (videos.isNotEmpty && albums.isEmpty && playlists.isEmpty) {
            return YtmArtistShelfKind.videos;
          }
          if (albums.isNotEmpty) {
            return titleLower.contains('single')
                ? YtmArtistShelfKind.singles
                : YtmArtistShelfKind.albums;
          }
          return YtmArtistShelfKind.playlists;
        })();

    return YtmArtistShelf(
      title: title,
      kind: resolvedKind,
      moreBrowseId: moreBrowseId,
      moreParams: moreParams,
      albums: List<YtmAlbumResult>.unmodifiable(albums),
      playlists: List<YtmPlaylistResult>.unmodifiable(playlists),
      videos: List<MediaTrack>.unmodifiable(videos),
      artists: List<YtmArtistResult>.unmodifiable(artists),
    );
  }

  static List<YtAudioFormatCandidate> parseInnerTubeAudioFormats(
    List<Map<String, dynamic>> formats, {
    required String source,
    required String ua,
  }) {
    final audioOnly = <String, YtAudioFormatCandidate>{};
    final muxed = <String, YtAudioFormatCandidate>{};

    for (final f in formats) {
      final url = (f['url'] ?? '').toString().trim();
      if (url.isEmpty || !url.startsWith('http')) continue;
      final mimeRaw = (f['mimeType'] ?? '').toString().toLowerCase();
      final isAudioOnly = mimeRaw.startsWith('audio/');
      final itag = _toInt(f['itag']);
      if (!isAudioOnly && itag != 18) continue;

      var cleanMime = mimeRaw.split(';').first.trim();
      if (cleanMime.isEmpty || cleanMime == 'video/mp4') {
        cleanMime = 'audio/mp4';
      }

      var codec = 'AAC-LC';
      if (mimeRaw.contains('flac')) {
        codec = 'FLAC';
      } else if (mimeRaw.contains('opus')) {
        codec = 'OPUS';
      } else if (mimeRaw.contains('vorbis')) {
        codec = 'VORBIS';
      } else if (mimeRaw.contains('mp4a.40.5') || itag == 139 || itag == 599) {
        codec = 'HE-AAC';
      }

      final avgBr = _toInt(f['averageBitrate']);
      final peakBr = _toInt(f['bitrate']);
      final contentLength = _toInt(f['contentLength']);
      final approxDurMs = _toInt(f['approxDurationMs']);
      var bitrate = avgBr > 0 ? avgBr : peakBr;
      if (bitrate <= 0 && contentLength > 0 && approxDurMs > 1000) {
        bitrate = ((contentLength * 8.0) / (approxDurMs / 1000.0)).round();
      }
      final bitrateKbps = bitrate > 0 ? (bitrate / 1000.0).round() : 0;
      var sampleRate = _toInt(f['audioSampleRate']);
      if (sampleRate <= 0) {
        sampleRate = codec == 'OPUS' ? 48000 : 44100;
      }

      final candidate = YtAudioFormatCandidate(
        url: url,
        mime: cleanMime,
        ua: ua,
        source: source,
        itag: itag,
        codec: codec,
        bitrate: bitrate,
        bitrateKbps: bitrateKbps,
        sampleRateHz: sampleRate,
        contentLength: contentLength,
        isAudioOnly: isAudioOnly,
        expiresAtEpochSec: parseUrlExpiry(url),
      );
      final key = itag > 0 ? 'itag:$itag' : 'yt:$codec:$bitrateKbps';
      final bucket = isAudioOnly ? audioOnly : muxed;
      final existing = bucket[key];
      if (existing == null || candidate.bitrate > existing.bitrate) {
        bucket[key] = candidate;
      }
    }

    final list = audioOnly.isNotEmpty
        ? audioOnly.values.toList()
        : muxed.values.toList();
    list.sort((a, b) {
      final cmpBr = b.bitrate.compareTo(a.bitrate);
      if (cmpBr != 0) return cmpBr;
      final cmpSr = b.sampleRateHz.compareTo(a.sampleRateHz);
      if (cmpSr != 0) return cmpSr;
      return b.itag.compareTo(a.itag);
    });
    return list;
  }

  /// Checks whether [track] genuinely has a YouTube Music video (either it is
  /// already a video `OMV`/`UGC` or YT Music links an official video counterpart
  /// via `playlistPanelVideoWrapperRenderer`).
  ///
  /// Actual audio-only Songs (`MUSIC_VIDEO_TYPE_ATV` without a linked
  /// counterpart) and non-YTM tracks return `hasVideo: false` — matching the
  /// official YouTube Music app with NO video-search fallback.
  Future<
      ({
        bool hasVideo,
        String videoId,
        bool isCounterpart,
        String title,
      })> checkVideoAvailabilityForTrack(
    MediaTrack track, {
    bool forceRefresh = false,
  }) async {
    if (track.isLive ||
        track.provider != TrackProvider.ytmusic ||
        !isValidVideoId(track.videoId ?? '')) {
      return (
        hasVideo: false,
        videoId: '',
        isCounterpart: false,
        title: '',
      );
    }

    final baseVid = track.videoId!.trim();
    final cp = await resolveVideoCounterpart(
      baseVid,
      forceRefresh: forceRefresh,
    );
    if (cp == null) {
      return (
        hasVideo: false,
        videoId: '',
        isCounterpart: false,
        title: '',
      );
    }

    if (cp.isCounterpart && isValidVideoId(cp.videoId)) {
      return (
        hasVideo: true,
        videoId: cp.videoId,
        isCounterpart: true,
        title: cp.title.isNotEmpty ? cp.title : track.title,
      );
    }

    if (cp.isAudioTrackOnly) {
      return (
        hasVideo: false,
        videoId: '',
        isCounterpart: false,
        title: '',
      );
    }

    return (
      hasVideo: true,
      videoId: baseVid,
      isCounterpart: false,
      title: cp.title.isNotEmpty ? cp.title : track.title,
    );
  }

  /// Resolves the YouTube Music video bundle for [track] ONLY when [track]
  /// actually has a video (existing OMV/UGC video or YT Music-linked
  /// counterpart). Pure audio-only Songs return `null` with zero search fallback.
  Future<ResolvedVideoBundle?> resolveVideoForTrack(
    MediaTrack track, {
    bool bypassCache = false,
  }) async {
    final avail = await checkVideoAvailabilityForTrack(
      track,
      forceRefresh: bypassCache,
    );
    if (!avail.hasVideo || !isValidVideoId(avail.videoId)) {
      return null;
    }

    return resolveVideoBundle(
      avail.videoId,
      bypassCache: bypassCache,
      isCounterpart: avail.isCounterpart,
      videoTitle: avail.title,
    );
  }

  /// Queries YouTube Music `next` with `isAudioOnly: false` to discover the
  /// official music video counterpart inside `playlistPanelVideoWrapperRenderer`.
  Future<
      ({
        String videoId,
        bool isCounterpart,
        bool isAudioTrackOnly,
        String title,
      })?> resolveVideoCounterpart(
    String videoId, {
    bool forceRefresh = false,
  }) async {
    final cleanId = videoId.trim();
    if (!isValidVideoId(cleanId)) return null;

    if (!forceRefresh) {
      final cached = _counterpartCache[cleanId];
      if (cached != null && cached.isValid) {
        return cached.value;
      }
    }

    final next = await _postYtm('next', <String, dynamic>{
      'videoId': cleanId,
      'isAudioOnly': false,
      'enablePersistentPlaylistPanel': true,
    });
    if (next == null) {
      return (
        videoId: cleanId,
        isCounterpart: false,
        isAudioTrackOnly: true,
        title: '',
      );
    }

    final info = parseCounterpartVideoInfo(next, cleanId);
    _counterpartCache[cleanId] = _CacheEntry(
      info,
      DateTime.now().millisecondsSinceEpoch + 45 * 60 * 1000,
    );
    return info;
  }

  /// Resolves verified video streams (H.264 MP4 adaptive, muxed MP4, HLS) for
  /// [videoId] using the same InnerTube VISIONOS -> ANDROID -> IOS -> Alt
  /// cascade as audio playback.
  Future<ResolvedVideoBundle?> resolveVideoBundle(
    String videoId, {
    bool bypassCache = false,
    bool isCounterpart = false,
    String videoTitle = '',
  }) async {
    final vid = videoId.trim();
    if (!isValidVideoId(vid)) return null;

    if (!bypassCache) {
      final cached = _videoBundleCache[vid];
      if (cached != null && cached.isValid) {
        return ResolvedVideoBundle(
          videoId: cached.videoId,
          streams: cached.streams,
          isCounterpart: isCounterpart,
          videoTitle: videoTitle.isNotEmpty ? videoTitle : cached.videoTitle,
          durationSec: cached.durationSec,
          expiresAtEpochSec: cached.expiresAtEpochSec,
        );
      }
    } else {
      _videoBundleCache.remove(vid);
    }

    var rotated = false;
    var playerVd = await getVisitorData(
      forceRefresh: bypassCache,
      cacheKey: 'player_visitor_data',
    );

    Future<ResolvedVideoBundle?> tryAcceptVideo(
      _PlayerResolveResult res,
    ) async {
      if (!res.ok || res.videoStreams.isEmpty) return null;
      final tempBundle = ResolvedVideoBundle(
        videoId: vid,
        streams: res.videoStreams,
        isCounterpart: isCounterpart,
        videoTitle: videoTitle.isNotEmpty ? videoTitle : res.videoTitle,
        durationSec: res.durationSec,
        expiresAtEpochSec: res.videoStreams.first.expiresAtEpochSec,
      );
      final candidate = tempBundle.pickBestStream() ?? res.videoStreams.first;
      final ua = candidate.headers['User-Agent'] ?? ytmUa;
      final code = candidate.isHls
          ? await _probeSimpleUrl(candidate.url, ua)
          : await _probeTinyRangeUrl(candidate.url, ua);
      if (code == 200 || code == 206) {
        _videoBundleCache[vid] = tempBundle;
        // Also warm audio format cache for zero-latency counterpart audio handoff
        if (res.formats.isNotEmpty) {
          _formatCache[vid] = _FormatBundle(
            formats: res.formats,
            durationSec: res.durationSec,
            expiresAtEpochSec: res.formats.first.expiresAtEpochSec,
          );
        }
        return tempBundle;
      }
      return null;
    }

    // 1. ANDROID 21 primary for video: returns direct adaptive H.264 MP4s
    //    (360p/480p/720p/1080p) with contentLength in a single fast ~250ms call.
    final andRes = await _innertubePlayerResolve(vid, 'ANDROID', playerVd);
    var accepted = await tryAcceptVideo(andRes);
    if (accepted != null) return accepted;

    // 2. VISIONOS 1.02 fallback (with visitorData rotation if needed)
    final vis = await _innertubePlayerResolve(vid, 'VISIONOS', playerVd);
    accepted = await tryAcceptVideo(vis);
    if (accepted != null) return accepted;

    if (vis.status == 'OK' || vis.status == 'LOGIN_REQUIRED') {
      for (var r = 0; r < 2; r++) {
        playerVd = await getVisitorData(
          forceRefresh: true,
          cacheKey: 'player_visitor_data',
        );
        rotated = true;
        final retry = await _innertubePlayerResolve(vid, 'VISIONOS', playerVd);
        accepted = await tryAcceptVideo(retry);
        if (accepted != null) return accepted;
        if (retry.status == 'UNPLAYABLE') break;
      }
    }

    // 3. IOS 20 fallback
    final iosRes = await _innertubePlayerResolve(vid, 'IOS', playerVd);
    accepted = await tryAcceptVideo(iosRes);
    if (accepted != null) return accepted;
    if (iosRes.ok && !rotated) {
      playerVd = await getVisitorData(
        forceRefresh: true,
        cacheKey: 'player_visitor_data',
      );
      final iosRetry = await _innertubePlayerResolve(vid, 'IOS', playerVd);
      accepted = await tryAcceptVideo(iosRetry);
      if (accepted != null) return accepted;
    }

    // 4. Parallel Piped / Invidious fallback for video streams
    final altVideo = await _resolveVideoViaAltSources(
      vid,
      isCounterpart: isCounterpart,
      videoTitle: videoTitle,
    );
    if (altVideo != null) {
      _videoBundleCache[vid] = altVideo;
      return altVideo;
    }

    return null;
  }

  /// Ultra-fast 2-byte Range probe (`bytes=0-1`) so slow (< 5 Mbps) links
  /// validate signed YouTube video URLs in 1 RTT without wasting bandwidth.
  Future<int> _probeTinyRangeUrl(String url, String userAgent) async {
    final cancelToken = CancelToken();
    try {
      final res = await _dio.get<ResponseBody>(
        url,
        cancelToken: cancelToken,
        options: Options(
          responseType: ResponseType.stream,
          followRedirects: true,
          maxRedirects: 3,
          receiveTimeout: const Duration(seconds: 4),
          headers: <String, String>{
            'User-Agent': userAgent,
            'Range': 'bytes=0-1',
          },
        ),
      );
      final code = res.statusCode ?? 0;
      cancelToken.cancel('probe_complete');
      return code;
    } on DioException catch (e) {
      if (CancelToken.isCancel(e)) return 206;
      return e.response?.statusCode ?? 0;
    } catch (_) {
      return 0;
    }
  }

  Future<int> _probeSimpleUrl(String url, String userAgent) async {
    final cancelToken = CancelToken();
    try {
      final res = await _dio.get<ResponseBody>(
        url,
        cancelToken: cancelToken,
        options: Options(
          responseType: ResponseType.stream,
          followRedirects: true,
          maxRedirects: 3,
          receiveTimeout: const Duration(seconds: 5),
          headers: <String, String>{'User-Agent': userAgent},
        ),
      );
      final code = res.statusCode ?? 0;
      cancelToken.cancel('probe_complete');
      return code;
    } on DioException catch (e) {
      if (CancelToken.isCancel(e)) return 200;
      return e.response?.statusCode ?? 0;
    } catch (_) {
      return 0;
    }
  }

  Future<ResolvedVideoBundle?> _resolveVideoViaAltSources(
    String videoId, {
    bool isCounterpart = false,
    String videoTitle = '',
  }) async {
    final nowSec = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final jobs = <({String type, String inst, String url})>[];

    for (final inst in pipedInstances) {
      if ((_altBackoffUntilSec[inst] ?? 0) > nowSec) continue;
      jobs.add(
        (
          type: 'piped',
          inst: inst,
          url: '$inst/streams/${Uri.encodeComponent(videoId)}',
        ),
      );
    }
    for (final inst in invidiousInstances) {
      if ((_altBackoffUntilSec[inst] ?? 0) > nowSec) continue;
      jobs.add(
        (
          type: 'invidious',
          inst: inst,
          url: '$inst/api/v1/videos/${Uri.encodeComponent(videoId)}',
        ),
      );
    }
    if (jobs.isEmpty) return null;

    final results = await Future.wait<ResolvedVideoBundle?>(
      jobs.map((job) async {
        try {
          final res = await _dio.get<String>(
            job.url,
            options: Options(
              headers: const <String, String>{'User-Agent': ytmUa},
              connectTimeout: const Duration(seconds: 2),
              receiveTimeout: const Duration(seconds: 3),
            ),
          );
          final code = res.statusCode ?? 0;
          if (code < 200 || code >= 300 || (res.data ?? '').isEmpty) {
            return null;
          }
          final decoded = jsonDecode(res.data!);
          if (decoded is! Map<String, dynamic>) return null;

          final rawList = <Map<String, dynamic>>[];
          var hlsUrl = '';
          final host = Uri.tryParse(job.inst)?.host ?? job.inst;
          final sourceTag = '${job.type}:$host';

          if (job.type == 'piped') {
            hlsUrl = (decoded['hls'] ?? '').toString().trim();
            final streams = decoded['videoStreams'];
            if (streams is List) {
              for (final s in streams.whereType<Map<String, dynamic>>()) {
                final u = (s['url'] ?? '').toString();
                if (u.isEmpty) continue;
                var mimeStr = (s['mimeType'] ?? 'video/mp4').toString();
                final codecHint = (s['codec'] ?? '').toString();
                if (codecHint.isNotEmpty && !mimeStr.contains('codecs=')) {
                  mimeStr = '$mimeStr; codecs="$codecHint"';
                }
                rawList.add(<String, dynamic>{
                  'url': u,
                  'mimeType': mimeStr,
                  'itag': s['itag'] ?? 0,
                  'width': s['width'] ?? 0,
                  'height': s['height'] ?? 0,
                  'fps': s['fps'] ?? 30,
                  'bitrate': s['bitrate'] ?? 0,
                  'contentLength': s['contentLength'] ?? 0,
                  'qualityLabel': s['quality'] ?? '',
                  'videoOnly': s['videoOnly'] ?? true,
                });
              }
            }
          } else {
            hlsUrl = (decoded['hlsUrl'] ?? '').toString().trim();
            for (final key in const ['adaptiveFormats', 'formatStreams']) {
              final list = decoded[key];
              if (list is! List) continue;
              for (final f in list.whereType<Map<String, dynamic>>()) {
                final mime = (f['type'] ?? '').toString();
                final u = (f['url'] ?? '').toString();
                if (!mime.toLowerCase().startsWith('video/') || u.isEmpty) {
                  continue;
                }
                final sizeStr = (f['size'] ?? '').toString();
                final dims = sizeStr.split('x');
                final w = dims.length == 2 ? (int.tryParse(dims[0]) ?? 0) : 0;
                final h = dims.length == 2 ? (int.tryParse(dims[1]) ?? 0) : 0;
                rawList.add(<String, dynamic>{
                  'url': u,
                  'mimeType': mime,
                  'itag': f['itag'] ?? 0,
                  'width': w,
                  'height': h,
                  'fps': f['fps'] ?? 30,
                  'bitrate': f['bitrate'] ?? 0,
                  'contentLength': f['clen'] ?? 0,
                  'qualityLabel': f['qualityLabel'] ?? '',
                  'videoOnly': key == 'adaptiveFormats',
                });
              }
            }
          }

          final parsed = parseInnerTubeVideoFormats(
            rawList,
            source: sourceTag,
            ua: ytmUa,
            hlsManifestUrl: hlsUrl,
          );
          if (parsed.isEmpty) return null;

          final probeTarget = parsed.first;
          final probe = probeTarget.isHls
              ? await _probeSimpleUrl(probeTarget.url, ytmUa)
              : await _probeStreamUrl(
                  probeTarget.url,
                  probeTarget.contentLength,
                  ytmUa,
                );
          if (probe == 200 || probe == 206) {
            final dur = int.tryParse(
                  (decoded['duration'] ?? decoded['lengthSeconds'] ?? '')
                      .toString(),
                ) ??
                0;
            final title = (decoded['title'] ?? '').toString().trim();
            return ResolvedVideoBundle(
              videoId: videoId,
              streams: parsed,
              isCounterpart: isCounterpart,
              videoTitle: videoTitle.isNotEmpty ? videoTitle : title,
              durationSec: dur,
              expiresAtEpochSec: math.min(
                parsed.first.expiresAtEpochSec,
                nowSec + 3600,
              ),
            );
          }
          return null;
        } catch (_) {
          return null;
        }
      }),
    );

    for (final bundle in results) {
      if (bundle != null) return bundle;
    }
    return null;
  }

  /// Pure parser extracting video-only adaptive MP4/VP9, progressive muxed MP4,
  /// and HLS manifest streams from InnerTube `streamingData`.
  static List<ResolvedVideoStream> parseInnerTubeVideoFormats(
    List<Map<String, dynamic>> formats, {
    required String source,
    required String ua,
    String hlsManifestUrl = '',
  }) {
    final dedup = <String, ResolvedVideoStream>{};

    for (final f in formats) {
      final url = (f['url'] ?? '').toString().trim();
      if (url.isEmpty || !url.startsWith('http')) continue;
      final mimeRaw = (f['mimeType'] ?? '').toString().toLowerCase();
      if (!mimeRaw.startsWith('video/')) continue;

      final itag = _toInt(f['itag']);
      final width = _toInt(f['width']);
      var height = _toInt(f['height']);
      final qualityLabel = (f['qualityLabel'] ?? '').toString().trim();
      if (height <= 0 && qualityLabel.isNotEmpty) {
        final m = RegExp(r'(\d{3,4})p').firstMatch(qualityLabel);
        if (m != null) height = int.tryParse(m.group(1) ?? '') ?? 0;
      }
      final fps = _toInt(f['fps']) > 0 ? _toInt(f['fps']) : 30;
      final bitrate = _toInt(f['averageBitrate']) > 0
          ? _toInt(f['averageBitrate'])
          : _toInt(f['bitrate']);
      final contentLength = _toInt(f['contentLength']);

      var codec = 'MP4';
      if (mimeRaw.contains('avc1') || mimeRaw.contains('h264')) {
        codec = 'AVC1';
      } else if (mimeRaw.contains('vp9') || mimeRaw.contains('vp09')) {
        codec = 'VP9';
      } else if (mimeRaw.contains('av01')) {
        codec = 'AV01';
      }

      // Muxed streams carry an audio codec (`mp4a` / `opus`) or known muxed itag (18, 22, 37)
      final explicitVideoOnly = f['videoOnly'];
      final isMuxed = explicitVideoOnly is bool
          ? !explicitVideoOnly
          : (mimeRaw.contains('mp4a') ||
              mimeRaw.contains('opus') ||
              itag == 18 ||
              itag == 22 ||
              itag == 37);

      final cleanMime = mimeRaw.split(';').first.trim();
      final stream = ResolvedVideoStream(
        url: url,
        mimeType: cleanMime.isNotEmpty ? cleanMime : 'video/mp4',
        codec: codec,
        source: source,
        itag: itag,
        width: width,
        height: height,
        fps: fps,
        bitrate: bitrate,
        contentLength: contentLength,
        qualityLabel: qualityLabel,
        headers: <String, String>{'User-Agent': ua},
        isVideoOnly: !isMuxed,
        isHls: false,
        expiresAtEpochSec: parseUrlExpiry(url),
      );

      final key = itag > 0
          ? 'itag:$itag'
          : '${codec.toLowerCase()}:${height}p:${isMuxed ? "mux" : "vo"}';
      final existing = dedup[key];
      if (existing == null || stream.bitrate > existing.bitrate) {
        dedup[key] = stream;
      }
    }

    final list = dedup.values.toList()
      ..sort((a, b) {
        if (a.isUniversalCodec != b.isUniversalCodec) {
          return a.isUniversalCodec ? -1 : 1;
        }
        final cmpH = b.height.compareTo(a.height);
        if (cmpH != 0) return cmpH;
        if (a.isVideoOnly != b.isVideoOnly) {
          return a.isVideoOnly ? -1 : 1;
        }
        return b.bitrate.compareTo(a.bitrate);
      });

    if (hlsManifestUrl.startsWith('http')) {
      list.add(
        ResolvedVideoStream(
          url: hlsManifestUrl,
          mimeType: 'application/x-mpegurl',
          codec: 'HLS',
          source: source,
          qualityLabel: 'Auto',
          headers: <String, String>{'User-Agent': ua},
          isVideoOnly: false,
          isHls: true,
          expiresAtEpochSec: parseUrlExpiry(hlsManifestUrl),
        ),
      );
    }

    return list;
  }

  /// Pure parser for YT Music `next` payload extracting Official Music Video
  /// counterparts from `playlistPanelVideoWrapperRenderer`.
  static ({
    String videoId,
    bool isCounterpart,
    bool isAudioTrackOnly,
    String title,
  }) parseCounterpartVideoInfo(
    Map<String, dynamic> nextPayload,
    String currentVideoId,
  ) {
    final cleanId = currentVideoId.trim();
    final wrappers = <Map<String, dynamic>>[];
    collectRenderers(
      nextPayload,
      'playlistPanelVideoWrapperRenderer',
      wrappers,
      limit: 12,
    );

    String extractVideoType(Map<String, dynamic> panelItem) {
      return _nestedStr(panelItem, const [
        'navigationEndpoint',
        'watchEndpoint',
        'watchEndpointMusicSupportedConfigs',
        'watchEndpointMusicConfig',
        'musicVideoType',
      ]);
    }

    for (final w in wrappers) {
      final primary = w['primaryRenderer'] is Map<String, dynamic>
          ? (w['primaryRenderer']
              as Map<String, dynamic>)['playlistPanelVideoRenderer']
          : null;
      if (primary is! Map<String, dynamic>) continue;
      final primaryVid = (primary['videoId'] ?? '').toString().trim();
      final primaryType = extractVideoType(primary);
      final primaryTitle = runsText(primary['title']);

      final cpList = w['counterpart'];
      final counterparts = <Map<String, dynamic>>[];
      if (cpList is List) {
        for (final entry in cpList.whereType<Map<String, dynamic>>()) {
          final cpWrap = entry['counterpartRenderer'];
          if (cpWrap is Map<String, dynamic> &&
              cpWrap['playlistPanelVideoRenderer'] is Map<String, dynamic>) {
            counterparts.add(
              cpWrap['playlistPanelVideoRenderer'] as Map<String, dynamic>,
            );
          }
        }
      }

      if (primaryVid == cleanId) {
        final isPrimaryAtv = primaryType == 'MUSIC_VIDEO_TYPE_ATV';
        for (final cp in counterparts) {
          final cpVid = (cp['videoId'] ?? '').toString().trim();
          final cpType = extractVideoType(cp);
          if (isValidVideoId(cpVid) &&
              cpVid != cleanId &&
              cpType != 'MUSIC_VIDEO_TYPE_ATV') {
            return (
              videoId: cpVid,
              isCounterpart: true,
              isAudioTrackOnly: isPrimaryAtv,
              title: runsText(cp['title']),
            );
          }
        }
        return (
          videoId: cleanId,
          isCounterpart: false,
          isAudioTrackOnly: isPrimaryAtv,
          title: primaryTitle,
        );
      }

      // Sometimes the track we started from is already the counterpart entry!
      for (final cp in counterparts) {
        final cpVid = (cp['videoId'] ?? '').toString().trim();
        if (cpVid == cleanId) {
          final cpType = extractVideoType(cp);
          final isCpAtv = cpType == 'MUSIC_VIDEO_TYPE_ATV';
          if (isCpAtv &&
              isValidVideoId(primaryVid) &&
              primaryType != 'MUSIC_VIDEO_TYPE_ATV') {
            return (
              videoId: primaryVid,
              isCounterpart: true,
              isAudioTrackOnly: true,
              title: primaryTitle,
            );
          }
          return (
            videoId: cleanId,
            isCounterpart: false,
            isAudioTrackOnly: isCpAtv,
            title: runsText(cp['title']),
          );
        }
      }
    }

    bool looksSquareAudioThumb(Map<String, dynamic> panelItem) {
      final thumbNode = panelItem['thumbnail'];
      if (thumbNode is! Map<String, dynamic>) return false;
      final list = thumbNode['thumbnails'];
      if (list is! List || list.isEmpty) return false;
      var checked = 0;
      for (final item in list.whereType<Map<String, dynamic>>()) {
        final w = _toInt(item['width']);
        final h = _toInt(item['height']);
        if (w > 0 && h > 0) {
          checked++;
          if ((w - h).abs() > 4) return false;
        }
      }
      return checked > 0;
    }

    // No wrapper found — check plain playlistPanelVideoRenderer to see if it's ATV
    final plainItems = <Map<String, dynamic>>[];
    collectRenderers(
      nextPayload,
      'playlistPanelVideoRenderer',
      plainItems,
      limit: 12,
    );
    for (final p in plainItems) {
      final vid = (p['videoId'] ?? '').toString().trim();
      if (vid == cleanId) {
        final mvt = extractVideoType(p);
        final isAtv = mvt == 'MUSIC_VIDEO_TYPE_ATV' ||
            (mvt.isEmpty && looksSquareAudioThumb(p));
        return (
          videoId: cleanId,
          isCounterpart: false,
          isAudioTrackOnly: isAtv,
          title: runsText(p['title']),
        );
      }
    }

    return (
      videoId: cleanId,
      isCounterpart: false,
      isAudioTrackOnly: true,
      title: '',
    );
  }

  /// Fetch official track-pinned YouTube Music lyrics (`next` -> `browse MPLYt_...`),
  /// mirroring `st_fetch_ytm_native_lyrics` in `ytmusic_bridge.php`.
  Future<({String plainLyrics, String attribution})?> fetchNativeLyrics(
    String videoId,
  ) async {
    final cleanId = videoId.trim();
    if (!isValidVideoId(cleanId)) return null;

    final cached = _nativeLyricsCache[cleanId];
    if (cached != null && cached.isValid) {
      return cached.value;
    }

    final next = await _postYtm('next', <String, dynamic>{
      'videoId': cleanId,
      'isAudioOnly': true,
    });
    if (next == null) return null;

    final tabs = <Map<String, dynamic>>[];
    collectRenderers(next, 'tabRenderer', tabs, limit: 10);
    var lyricsBrowseId = '';
    for (final tb in tabs) {
      final bid =
          _nestedStr(tb, const ['endpoint', 'browseEndpoint', 'browseId']);
      if (bid.startsWith('MPLYt_')) {
        lyricsBrowseId = bid;
        break;
      }
    }

    if (lyricsBrowseId.isEmpty) {
      _nativeLyricsCache[cleanId] = _CacheEntry(
        null,
        DateTime.now().millisecondsSinceEpoch + 30 * 60 * 1000,
      );
      return null;
    }

    final br = await _postYtm('browse', <String, dynamic>{
      'browseId': lyricsBrowseId,
    });
    if (br == null) return null;

    final descs = <Map<String, dynamic>>[];
    collectRenderers(br, 'musicDescriptionShelfRenderer', descs, limit: 2);
    if (descs.isEmpty) return null;

    final text = runsText(descs.first['description']);
    final footer = runsText(descs.first['footer']);
    if (text.trim().length < 30) {
      _nativeLyricsCache[cleanId] = _CacheEntry(
        null,
        DateTime.now().millisecondsSinceEpoch + 30 * 60 * 1000,
      );
      return null;
    }

    final result = (
      plainLyrics: text.trim(),
      attribution: footer.isNotEmpty ? footer : 'Source: YouTube Music',
    );
    _nativeLyricsCache[cleanId] = _CacheEntry(
      result,
      DateTime.now().millisecondsSinceEpoch + 6 * 3600 * 1000,
    );
    return result;
  }

  static String _nestedStr(Map<String, dynamic> root, List<String> path) {
    dynamic cur = root;
    for (final key in path) {
      if (cur is Map<String, dynamic> && cur.containsKey(key)) {
        cur = cur[key];
      } else {
        return '';
      }
    }
    return cur == null ? '' : cur.toString().trim();
  }

  static dynamic _nestedAny(Map<String, dynamic> root, List<String> path) {
    dynamic cur = root;
    for (final key in path) {
      if (cur is Map<String, dynamic> && cur.containsKey(key)) {
        cur = cur[key];
      } else {
        return null;
      }
    }
    return cur;
  }

  static Map<String, dynamic>? _nestedMap(
    Map<String, dynamic> root,
    List<String> path,
  ) {
    final v = _nestedAny(root, path);
    return v is Map<String, dynamic> ? v : null;
  }

  static List<dynamic>? _nestedList(
    Map<String, dynamic> root,
    List<String> path,
  ) {
    final v = _nestedAny(root, path);
    return v is List ? v : null;
  }

  static int _toInt(dynamic v) {
    if (v is int) return v;
    if (v is num) return v.round();
    if (v is String) return int.tryParse(v) ?? 0;
    return 0;
  }
}

class _PlayerResolveResult {
  const _PlayerResolveResult({
    required this.ok,
    required this.status,
    this.formats = const [],
    this.videoStreams = const [],
    this.videoTitle = '',
    this.durationSec = 0,
    this.loudnessDb,
  });

  final bool ok;
  final String status;
  final List<YtAudioFormatCandidate> formats;
  final List<ResolvedVideoStream> videoStreams;
  final String videoTitle;
  final int durationSec;
  final double? loudnessDb;
}
