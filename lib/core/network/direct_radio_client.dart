import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';

import '../models/radio_station.dart';

/// Direct on-device Radio Browser directory & playlist-unwrapper client
/// ported directly from `includes/audio_features.php` (`LEVYRA_RADIO_SERVERS`).
///
/// Queries the public Radio Browser mirrors (`de1`, `fi1`, `nl1`, `at1`) with
/// deterministic load rotation and fail-over so Live Radio works standalone on
/// mobile without requiring a local PHP relay server.
class DirectRadioClient {
  DirectRadioClient({Dio? dio})
      : _dio = dio ??
            Dio(
              BaseOptions(
                connectTimeout: const Duration(seconds: 7),
                receiveTimeout: const Duration(seconds: 7),
                headers: const {
                  'Accept': 'application/json',
                  'User-Agent': 'SkiftApp/1.0 (+https://larrbi.app)',
                },
              ),
            );

  final Dio _dio;

  static const List<String> _servers = [
    'de1.api.radio-browser.info',
    'fi1.api.radio-browser.info',
    'nl1.api.radio-browser.info',
    'at1.api.radio-browser.info',
  ];

  static const Map<String, String> _categoryTags = {
    'pop': 'pop',
    'rock': 'rock',
    'electronic': 'electronic',
    'jazz': 'jazz',
    'classical': 'classical',
    'hiphop': 'hip hop',
    'lofi': 'lofi',
    'ambient': 'ambient',
    'chill': 'chillout',
    'news': 'news',
    'indie': 'indie',
    'dance': 'dance',
  };

  /// All 13 Live Radio categories mirrored from `radio-player.js`.
  static const List<(String, String)> categories = [
    ('top', 'Top Stations'),
    ('trending', 'Trending'),
    ('pop', 'Pop'),
    ('rock', 'Rock'),
    ('electronic', 'Electronic'),
    ('lofi', 'Lo-Fi'),
    ('jazz', 'Jazz'),
    ('classical', 'Classical'),
    ('hiphop', 'Hip-Hop'),
    ('chill', 'Chill'),
    ('indie', 'Indie'),
    ('dance', 'Dance'),
    ('news', 'News'),
  ];

  Future<dynamic> _getJson(
    String path,
    Map<String, String> query, {
    Duration timeout = const Duration(seconds: 7),
  }) async {
    final startIdx =
        (DateTime.now().millisecondsSinceEpoch ~/ 300000) % _servers.length;
    Object? lastErr;

    for (var i = 0; i < _servers.length; i++) {
      final host = _servers[(startIdx + i) % _servers.length];
      final uri = Uri.https(host, path, query.isEmpty ? null : query);
      try {
        final res = await _dio
            .getUri<dynamic>(
              uri,
              options: Options(
                responseType: ResponseType.plain,
                receiveTimeout: timeout,
              ),
            )
            .timeout(timeout);
        final body = res.data?.toString() ?? '';
        if (res.statusCode == 200 && body.isNotEmpty) {
          return jsonDecode(body);
        }
        lastErr = Exception('HTTP ${res.statusCode} from $host');
      } catch (e) {
        lastErr = e;
      }
    }
    throw lastErr ?? Exception('Radio Browser mirrors unreachable.');
  }

  /// Fetches live radio stations by [category], [country] ISO-2 code (empty =
  /// Worldwide), or free-text [searchQuery].
  Future<List<RadioStation>> fetchStations({
    String category = 'top',
    String country = 'PH',
    String searchQuery = '',
    int limit = 48,
  }) async {
    final cat = category.trim().toLowerCase();
    final cc = country.trim().toUpperCase();
    final q = searchQuery.trim();

    final params = <String, String>{
      'hidebroken': 'true',
      'limit': limit.clamp(8, 100).toString(),
      'reverse': 'true',
    };

    if (q.isNotEmpty) {
      params['name'] = q;
      params['order'] = 'clickcount';
    } else if (_categoryTags.containsKey(cat)) {
      params['tag'] = _categoryTags[cat]!;
      params['order'] = 'votes';
    } else if (cat == 'trending') {
      params['order'] = 'clicktrend';
    } else {
      params['order'] = 'clickcount';
    }

    if (cc.length == 2) {
      params['countrycode'] = cc;
    }

    final raw = await _getJson('/json/stations/search', params);
    if (raw is! List) return const [];

    final seen = <String>{};
    final out = <RadioStation>[];
    for (final row in raw) {
      if (row is! Map<String, dynamic>) continue;
      if (RadioStation.parseInt(row['hls']) == 1) continue;
      final station = RadioStation.fromJson(row);
      if (station.streamUrl.isEmpty ||
          !(station.streamUrl.startsWith('http://') ||
              station.streamUrl.startsWith('https://'))) {
        continue;
      }
      final dedupe = station.streamUrl.toLowerCase();
      if (!seen.add(dedupe)) continue;
      out.add(station);
    }
    return out;
  }

  /// Fetches live country directory sorted by active station count.
  Future<List<RadioCountryEntry>> fetchCountries({int limit = 60}) async {
    final raw = await _getJson('/json/countries', {
      'hidebroken': 'true',
      'order': 'stationcount',
      'reverse': 'true',
    });
    if (raw is! List) return RadioCountryEntry.curated;

    final seen = <String>{};
    final out = <RadioCountryEntry>[];
    for (final row in raw) {
      if (row is! Map<String, dynamic>) continue;
      final entry = RadioCountryEntry.fromJson(row);
      if (entry.code.length != 2 || entry.stationCount <= 0) continue;
      if (!seen.add(entry.code)) continue;
      out.add(entry);
      if (out.length >= limit) break;
    }
    return out.isEmpty ? RadioCountryEntry.curated : out;
  }

  static bool isPlaylistWrapperUrl(String rawUrl) {
    final lower = Uri.tryParse(rawUrl.trim())?.path.toLowerCase() ?? '';
    return lower.endsWith('.pls') ||
        lower.endsWith('.m3u') ||
        lower.endsWith('.xspf');
  }

  /// Extracts the first playable stream URL from a `.pls`, `.m3u`, or `.xspf`
  /// playlist body without accidentally matching XML namespaces or comments.
  static String? extractStreamUrlFromPlaylist(
    String body, {
    String pathLower = '',
  }) {
    if (body.trim().isEmpty) return null;

    if (pathLower.endsWith('.xspf') || body.contains('<location>')) {
      final locMatch = RegExp(
        r'<location>\s*(https?://[^<\s]+)\s*</location>',
        caseSensitive: false,
      ).firstMatch(body);
      if (locMatch != null) {
        return locMatch.group(1)!.trim();
      }
    }

    if (pathLower.endsWith('.pls') ||
        RegExp(r'^\s*File\d+\s*=', multiLine: true, caseSensitive: false)
            .hasMatch(body)) {
      final fileMatch = RegExp(
        r'^\s*File\d+\s*=\s*(https?://\S+)',
        multiLine: true,
        caseSensitive: false,
      ).firstMatch(body);
      if (fileMatch != null) {
        return fileMatch.group(1)!.trim();
      }
    }

    for (final rawLine in body.split(RegExp(r'\r?\n'))) {
      final line = rawLine.trim();
      if (line.isEmpty || line.startsWith('#')) continue;
      if (line.startsWith('http://') || line.startsWith('https://')) {
        return line;
      }
    }

    final fallbackMatch = RegExp(
      r'https?://[^\s"<>]+',
      caseSensitive: false,
    ).firstMatch(body);
    return fallbackMatch?.group(0)?.trim();
  }

  /// Unwraps `.pls` / `.m3u` / `.xspf` playlist wrapper URLs into the inner
  /// direct audio stream URL (ported from `levyra_radio_unwrap_playlist_url`).
  Future<String> resolvePlayableUrl(String rawUrl) async {
    final trimmed = rawUrl.trim();
    if (trimmed.isEmpty) return trimmed;
    if (!isPlaylistWrapperUrl(trimmed)) return trimmed;
    final lower = Uri.tryParse(trimmed)?.path.toLowerCase() ?? '';

    try {
      final res = await _dio
          .get<String>(
            trimmed,
            options: Options(
              responseType: ResponseType.plain,
              receiveTimeout: const Duration(seconds: 4),
            ),
          )
          .timeout(const Duration(seconds: 4));
      final body = res.data ?? '';
      if (res.statusCode == 200 && body.isNotEmpty) {
        final extracted = extractStreamUrlFromPlaylist(
          body,
          pathLower: lower,
        );
        if (extracted != null && extracted.isNotEmpty) {
          return extracted;
        }
      }
    } catch (_) {
      // Fall back to original URL if playlist fetch times out.
    }
    return trimmed;
  }

  /// Best-effort Radio Browser station click counter registration.
  Future<void> registerClick(String uuid) async {
    final clean = uuid.trim();
    if (clean.isEmpty || clean.startsWith('custom_') || clean.startsWith('st_')) {
      return;
    }
    try {
      await _getJson(
        '/json/url/${Uri.encodeComponent(clean)}',
        const {},
        timeout: const Duration(seconds: 3),
      );
    } catch (_) {}
  }
}
