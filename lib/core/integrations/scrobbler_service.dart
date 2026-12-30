import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';

/// Pure Last.fm API 2.0 MD5 signature builder (`api_sig`).
class LastFmSigner {
  LastFmSigner._();

  /// Computes the required lowercase hex MD5 `api_sig` over sorted parameters
  /// (excluding `format` and `callback`) concatenated with [apiSecret].
  static String sign(Map<String, String> params, String apiSecret) {
    final keys = params.keys
        .where((k) => k != 'format' && k != 'callback')
        .toList()
      ..sort();
    final buffer = StringBuffer();
    for (final key in keys) {
      buffer.write(key);
      buffer.write(params[key] ?? '');
    }
    buffer.write(apiSecret);
    return md5.convert(utf8.encode(buffer.toString())).toString();
  }
}

/// Official Last.fm & ListenBrainz scrobble eligibility threshold:
/// track must be at least 30 seconds long, and played for at least 50% of its
/// duration OR 4 minutes (240 seconds), whichever comes first.
class ScrobbleThreshold {
  ScrobbleThreshold._();

  static const int minTrackDurationSec = 30;
  static const int maxRequiredPlaySec = 240;

  static int requiredSecondsFor(int durationSec) {
    if (durationSec < minTrackDurationSec) return -1;
    final half = (durationSec / 2).ceil();
    return half < maxRequiredPlaySec ? half : maxRequiredPlaySec;
  }

  static bool isEligible({
    required int durationSec,
    required int playedSec,
  }) {
    final needed = requiredSecondsFor(durationSec);
    if (needed <= 0) return false;
    return playedSec >= needed;
  }
}

/// Serializable queued scrobble for offline-safe retry delivery.
class PendingScrobble {
  const PendingScrobble({
    required this.artist,
    required this.track,
    required this.timestampSec,
    this.album = '',
    this.durationSec = 0,
    this.targetLastFm = false,
    this.targetListenBrainz = false,
  });

  final String artist;
  final String track;
  final String album;
  final int durationSec;
  final int timestampSec;
  final bool targetLastFm;
  final bool targetListenBrainz;

  PendingScrobble copyWith({
    bool? targetLastFm,
    bool? targetListenBrainz,
  }) {
    return PendingScrobble(
      artist: artist,
      track: track,
      album: album,
      durationSec: durationSec,
      timestampSec: timestampSec,
      targetLastFm: targetLastFm ?? this.targetLastFm,
      targetListenBrainz: targetListenBrainz ?? this.targetListenBrainz,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'artist': artist,
        'track': track,
        'album': album,
        'durationSec': durationSec,
        'timestampSec': timestampSec,
        'targetLastFm': targetLastFm,
        'targetListenBrainz': targetListenBrainz,
      };

  static PendingScrobble? tryFromJson(Map<String, dynamic>? json) {
    if (json == null) return null;
    final artist = (json['artist'] ?? '').toString().trim();
    final track = (json['track'] ?? '').toString().trim();
    final ts = (json['timestampSec'] as num?)?.toInt() ?? 0;
    if (artist.isEmpty || track.isEmpty || ts <= 0) return null;
    return PendingScrobble(
      artist: artist,
      track: track,
      album: (json['album'] ?? '').toString().trim(),
      durationSec: (json['durationSec'] as num?)?.toInt() ?? 0,
      timestampSec: ts,
      targetLastFm: json['targetLastFm'] == true,
      targetListenBrainz: json['targetListenBrainz'] == true,
    );
  }
}

class LastFmAuthResult {
  const LastFmAuthResult({
    required this.ok,
    this.username = '',
    this.sessionKey = '',
    this.error = '',
  });

  final bool ok;
  final String username;
  final String sessionKey;
  final String error;
}

class ListenBrainzValidateResult {
  const ListenBrainzValidateResult({
    required this.ok,
    this.username = '',
    this.error = '',
  });

  final bool ok;
  final String username;
  final String error;
}

/// Real HTTP client for Last.fm API 2.0 and ListenBrainz API v1 scrobbling.
class ScrobblerService {
  ScrobblerService({Dio? dio})
      : _dio = dio ??
            Dio(
              BaseOptions(
                connectTimeout: const Duration(seconds: 8),
                receiveTimeout: const Duration(seconds: 10),
                validateStatus: (status) => status != null && status < 600,
              ),
            );

  static const String lastFmEndpoint = 'https://ws.audioscrobbler.com/2.0/';
  static const String listenBrainzBase = 'https://api.listenbrainz.org/1';

  final Dio _dio;

  /// Exchanges Last.fm credentials via `auth.getMobileSession` for a permanent
  /// session key (password is never stored after authentication).
  Future<LastFmAuthResult> authenticateLastFm({
    required String apiKey,
    required String apiSecret,
    required String username,
    required String password,
  }) async {
    final key = apiKey.trim();
    final secret = apiSecret.trim();
    final user = username.trim();
    if (key.isEmpty || secret.isEmpty || user.isEmpty || password.isEmpty) {
      return const LastFmAuthResult(
        ok: false,
        error: 'API Key, API Secret, Username, and Password are required.',
      );
    }

    final params = <String, String>{
      'method': 'auth.getMobileSession',
      'api_key': key,
      'username': user,
      'password': password,
    };
    params['api_sig'] = LastFmSigner.sign(params, secret);
    params['format'] = 'json';

    try {
      final resp = await _dio.post<dynamic>(
        lastFmEndpoint,
        data: params,
        options: Options(contentType: Headers.formUrlEncodedContentType),
      );
      final map = _decodeJsonMap(resp.data);
      final session = map?['session'];
      if (session is Map) {
        final sk = (session['key'] ?? '').toString().trim();
        final name = (session['name'] ?? user).toString().trim();
        if (sk.isNotEmpty) {
          return LastFmAuthResult(ok: true, username: name, sessionKey: sk);
        }
      }
      final errMsg = (map?['message'] ?? 'Last.fm authentication failed.')
          .toString()
          .trim();
      return LastFmAuthResult(ok: false, error: errMsg);
    } catch (e) {
      return LastFmAuthResult(ok: false, error: 'Network error: $e');
    }
  }

  /// Sends `track.updateNowPlaying` to Last.fm.
  Future<bool> updateLastFmNowPlaying({
    required String apiKey,
    required String apiSecret,
    required String sessionKey,
    required String artist,
    required String track,
    String album = '',
    int durationSec = 0,
  }) async {
    if (apiKey.isEmpty ||
        apiSecret.isEmpty ||
        sessionKey.isEmpty ||
        artist.trim().isEmpty ||
        track.trim().isEmpty) {
      return false;
    }
    final params = <String, String>{
      'method': 'track.updateNowPlaying',
      'api_key': apiKey,
      'sk': sessionKey,
      'artist': artist.trim(),
      'track': track.trim(),
      if (album.trim().isNotEmpty) 'album': album.trim(),
      if (durationSec > 0) 'duration': durationSec.toString(),
    };
    params['api_sig'] = LastFmSigner.sign(params, apiSecret);
    params['format'] = 'json';
    try {
      final resp = await _dio.post<dynamic>(
        lastFmEndpoint,
        data: params,
        options: Options(contentType: Headers.formUrlEncodedContentType),
      );
      final map = _decodeJsonMap(resp.data);
      return resp.statusCode == 200 && map?['error'] == null;
    } catch (_) {
      return false;
    }
  }

  /// Sends `track.scrobble` to Last.fm.
  Future<bool> submitLastFmScrobble({
    required String apiKey,
    required String apiSecret,
    required String sessionKey,
    required PendingScrobble scrobble,
  }) async {
    if (apiKey.isEmpty || apiSecret.isEmpty || sessionKey.isEmpty) {
      return false;
    }
    final params = <String, String>{
      'method': 'track.scrobble',
      'api_key': apiKey,
      'sk': sessionKey,
      'artist[0]': scrobble.artist,
      'track[0]': scrobble.track,
      'timestamp[0]': scrobble.timestampSec.toString(),
      if (scrobble.album.isNotEmpty) 'album[0]': scrobble.album,
      if (scrobble.durationSec > 0)
        'duration[0]': scrobble.durationSec.toString(),
    };
    params['api_sig'] = LastFmSigner.sign(params, apiSecret);
    params['format'] = 'json';
    try {
      final resp = await _dio.post<dynamic>(
        lastFmEndpoint,
        data: params,
        options: Options(contentType: Headers.formUrlEncodedContentType),
      );
      final map = _decodeJsonMap(resp.data);
      return resp.statusCode == 200 && map?['error'] == null;
    } catch (_) {
      return false;
    }
  }

  /// Validates a ListenBrainz User Token via `GET /1/validate-token`.
  Future<ListenBrainzValidateResult> validateListenBrainzToken(
    String userToken,
  ) async {
    final token = userToken.trim();
    if (token.isEmpty) {
      return const ListenBrainzValidateResult(
        ok: false,
        error: 'Enter your ListenBrainz User Token.',
      );
    }
    try {
      final resp = await _dio.get<dynamic>(
        '$listenBrainzBase/validate-token',
        options: Options(
          headers: <String, String>{
            'Authorization': 'Token $token',
          },
        ),
      );
      final map = _decodeJsonMap(resp.data);
      if (resp.statusCode == 200 && map?['valid'] == true) {
        final userName = (map?['user_name'] ?? '').toString().trim();
        return ListenBrainzValidateResult(
          ok: true,
          username: userName.isNotEmpty ? userName : 'ListenBrainz User',
        );
      }
      final msg = (map?['message'] ?? 'Invalid ListenBrainz user token.')
          .toString()
          .trim();
      return ListenBrainzValidateResult(ok: false, error: msg);
    } catch (e) {
      return ListenBrainzValidateResult(ok: false, error: 'Network error: $e');
    }
  }

  /// Submits `playing_now` listen status to ListenBrainz.
  Future<bool> updateListenBrainzNowPlaying({
    required String userToken,
    required String artist,
    required String track,
    String album = '',
    int durationSec = 0,
  }) async {
    final token = userToken.trim();
    if (token.isEmpty || artist.trim().isEmpty || track.trim().isEmpty) {
      return false;
    }
    final trackMeta = <String, dynamic>{
      'artist_name': artist.trim(),
      'track_name': track.trim(),
      if (album.trim().isNotEmpty) 'release_name': album.trim(),
      'additional_info': <String, dynamic>{
        'media_player': 'Skift',
        if (durationSec > 0) 'duration_ms': durationSec * 1000,
      },
    };
    try {
      final resp = await _dio.post<dynamic>(
        '$listenBrainzBase/submit-listens',
        data: <String, dynamic>{
          'listen_type': 'playing_now',
          'payload': <Map<String, dynamic>>[
            <String, dynamic>{'track_metadata': trackMeta},
          ],
        },
        options: Options(
          headers: <String, String>{
            'Authorization': 'Token $token',
            'Content-Type': 'application/json',
          },
        ),
      );
      return resp.statusCode != null &&
          resp.statusCode! >= 200 &&
          resp.statusCode! < 300;
    } catch (_) {
      return false;
    }
  }

  /// Submits a completed `single` listen scrobble to ListenBrainz.
  Future<bool> submitListenBrainzScrobble({
    required String userToken,
    required PendingScrobble scrobble,
  }) async {
    final token = userToken.trim();
    if (token.isEmpty) return false;
    final trackMeta = <String, dynamic>{
      'artist_name': scrobble.artist,
      'track_name': scrobble.track,
      if (scrobble.album.isNotEmpty) 'release_name': scrobble.album,
      'additional_info': <String, dynamic>{
        'media_player': 'Skift',
        if (scrobble.durationSec > 0) 'duration_ms': scrobble.durationSec * 1000,
      },
    };
    try {
      final resp = await _dio.post<dynamic>(
        '$listenBrainzBase/submit-listens',
        data: <String, dynamic>{
          'listen_type': 'single',
          'payload': <Map<String, dynamic>>[
            <String, dynamic>{
              'listened_at': scrobble.timestampSec,
              'track_metadata': trackMeta,
            },
          ],
        },
        options: Options(
          headers: <String, String>{
            'Authorization': 'Token $token',
            'Content-Type': 'application/json',
          },
        ),
      );
      return resp.statusCode != null &&
          resp.statusCode! >= 200 &&
          resp.statusCode! < 300;
    } catch (_) {
      return false;
    }
  }

  static Map<String, dynamic>? _decodeJsonMap(dynamic raw) {
    if (raw is Map<String, dynamic>) return raw;
    if (raw is Map) {
      return raw.map((k, v) => MapEntry(k.toString(), v));
    }
    if (raw is String && raw.trim().isNotEmpty) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is Map<String, dynamic>) return decoded;
        if (decoded is Map) {
          return decoded.map((k, v) => MapEntry(k.toString(), v));
        }
      } catch (_) {}
    }
    return null;
  }
}
