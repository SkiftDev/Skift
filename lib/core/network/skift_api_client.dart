import 'package:dio/dio.dart';

import '../config/app_config.dart';
import '../models/audio_fx_state.dart';
import '../models/home_feed.dart';
import '../models/lyrics_document.dart';
import '../models/media_track.dart';
import '../models/radio_station.dart';
import 'skift_endpoints.dart';

class SkiftApiException implements Exception {
  const SkiftApiException(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  @override
  String toString() => 'SkiftApiException($statusCode): $message';
}

/// HTTP client talking directly to `Skift Web` (`api.php`, `api/ai.php`).
class SkiftApiClient {
  SkiftApiClient(this._config)
      : _dio = Dio(
          BaseOptions(
            baseUrl: _config.apiBaseUrl,
            connectTimeout: const Duration(seconds: 12),
            receiveTimeout: const Duration(seconds: 20),
            headers: <String, dynamic>{
              'Accept': 'application/json',
              if (_config.apiKey.isNotEmpty) 'X-API-Key': _config.apiKey,
              if (_config.deviceUid.isNotEmpty)
                'X-Aether-UID': _config.deviceUid,
            },
          ),
        );

  final SkiftAppConfig _config;
  final Dio _dio;

  String get baseUrl => _config.apiBaseUrl;

  Future<Map<String, dynamic>> _getAction(
    String action, {
    Map<String, dynamic>? query,
  }) async {
    try {
      final response = await _dio.get<dynamic>(
        SkiftEndpoints.apiPhp,
        queryParameters: <String, dynamic>{
          'action': action,
          if (query != null) ...query,
        },
      );
      return _decodeObject(response.data, response.statusCode);
    } on DioException catch (e) {
      throw SkiftApiException(
        e.message ?? 'Network request failed for $action',
        statusCode: e.response?.statusCode,
      );
    }
  }

  Future<Map<String, dynamic>> _postAction(
    String action,
    Map<String, dynamic> body,
  ) async {
    try {
      final response = await _dio.post<dynamic>(
        SkiftEndpoints.apiPhp,
        queryParameters: <String, dynamic>{'action': action},
        data: body,
      );
      return _decodeObject(response.data, response.statusCode);
    } on DioException catch (e) {
      throw SkiftApiException(
        e.message ?? 'POST request failed for $action',
        statusCode: e.response?.statusCode,
      );
    }
  }

  Map<String, dynamic> _decodeObject(dynamic raw, int? statusCode) {
    if (raw is! Map<String, dynamic>) {
      throw SkiftApiException(
        'Unexpected non-JSON response from Skift server',
        statusCode: statusCode,
      );
    }
    if (raw['ok'] == false) {
      throw SkiftApiException(
        (raw['error'] ?? 'Backend returned ok=false').toString(),
        statusCode: statusCode,
      );
    }
    return raw;
  }

  Future<List<MusicShelf>> fetchYtmHome({bool refresh = false}) async {
    final json = await _getAction(
      SkiftEndpoints.ytmHome,
      query: refresh ? const {'refresh': '1'} : null,
    );
    final rawShelves = json['shelves'];
    if (rawShelves is! List) return const [];
    final shelves = <MusicShelf>[];
    for (final raw in rawShelves) {
      if (raw is Map<String, dynamic>) {
        final shelf = MusicShelf.fromYtmShelfJson(raw);
        if (shelf.tracks.isNotEmpty) shelves.add(shelf);
      }
    }
    return shelves;
  }

  Future<List<MediaTrack>> searchYtm(
    String query, {
    String filter = 'songs',
    int limit = 20,
  }) async {
    if (query.trim().isEmpty) return const [];
    final json = await _getAction(
      SkiftEndpoints.ytmSearch,
      query: {'q': query.trim(), 'filter': filter, 'limit': limit},
    );
    final rawItems = json['items'];
    if (rawItems is! List) return const [];
    return rawItems
        .whereType<Map<String, dynamic>>()
        .map(MediaTrack.fromYtmJson)
        .where((t) => (t.videoId ?? '').isNotEmpty)
        .toList();
  }

  Future<List<MediaTrack>> fetchYtmRelated(
    String videoId, {
    int limit = 20,
  }) async {
    final cleanId = videoId.trim();
    if (cleanId.isEmpty) return const [];
    final json = await _getAction(
      SkiftEndpoints.ytmRelated,
      query: {'v': cleanId, 'limit': limit},
    );
    final rawTracks = json['tracks'] ?? json['items'];
    if (rawTracks is! List) return const [];
    return rawTracks
        .whereType<Map<String, dynamic>>()
        .map(MediaTrack.fromYtmJson)
        .where((t) => (t.videoId ?? '').isNotEmpty && t.videoId != cleanId)
        .toList();
  }

  Future<List<MediaTrack>> fetchSoundCloudDiscover({
    String kind = 'trending',
    String genre = 'all-music',
    int limit = 20,
  }) async {
    final json = await _getAction(
      SkiftEndpoints.scDiscover,
      query: {'kind': kind, 'genre': genre, 'limit': limit},
    );
    final rawTracks = json['tracks'] ?? json['items'];
    if (rawTracks is! List) return const [];
    return rawTracks
        .whereType<Map<String, dynamic>>()
        .map(MediaTrack.fromSoundCloudJson)
        .where((t) => (t.scId ?? 0) > 0)
        .toList();
  }

  Future<List<MediaTrack>> searchSoundCloud(String query, {int limit = 20}) async {
    if (query.trim().isEmpty) return const [];
    final json = await _getAction(
      SkiftEndpoints.scSearch,
      query: {'q': query.trim(), 'limit': limit},
    );
    final rawTracks = json['tracks'] ?? json['items'];
    if (rawTracks is! List) return const [];
    return rawTracks
        .whereType<Map<String, dynamic>>()
        .map(MediaTrack.fromSoundCloudJson)
        .where((t) => (t.scId ?? 0) > 0)
        .toList();
  }

  Future<List<MediaTrack>> fetchSoundCloudRelated(
    int trackId, {
    int limit = 20,
  }) async {
    if (trackId <= 0) return const [];
    final json = await _getAction(
      SkiftEndpoints.scRelated,
      query: {'id': trackId, 'limit': limit},
    );
    final rawTracks = json['tracks'] ?? json['items'];
    if (rawTracks is! List) return const [];
    return rawTracks
        .whereType<Map<String, dynamic>>()
        .map(MediaTrack.fromSoundCloudJson)
        .where((t) => (t.scId ?? 0) > 0 && t.scId != trackId)
        .toList();
  }

  Future<List<MediaTrack>> fetchServerVaultTracks() async {
    final json = await _getAction(SkiftEndpoints.bootstrap);
    final data = json['data'];
    if (data is! Map<String, dynamic>) return const [];
    final rawTracks = data['tracks'];
    if (rawTracks is! List) return const [];
    return rawTracks
        .whereType<Map<String, dynamic>>()
        .map(MediaTrack.fromServerJson)
        .toList();
  }

  Future<List<RadioStation>> fetchRadioStations({
    String category = 'top',
    String country = 'PH',
    int limit = 24,
  }) async {
    final json = await _getAction(
      SkiftEndpoints.radioStations,
      query: {
        'category': category,
        if (country.isNotEmpty) 'country': country,
        'limit': limit,
      },
    );
    final rawStations = json['stations'];
    if (rawStations is! List) return const [];
    return rawStations
        .whereType<Map<String, dynamic>>()
        .map(RadioStation.fromJson)
        .where((s) => s.uuid.isNotEmpty && s.name.isNotEmpty)
        .toList();
  }

  Future<List<RadioStation>> searchRadioStations(
    String query, {
    int limit = 24,
  }) async {
    if (query.trim().isEmpty) return const [];
    final json = await _getAction(
      SkiftEndpoints.radioSearch,
      query: {'q': query.trim(), 'limit': limit},
    );
    final rawStations = json['stations'];
    if (rawStations is! List) return const [];
    return rawStations
        .whereType<Map<String, dynamic>>()
        .map(RadioStation.fromJson)
        .where((s) => s.uuid.isNotEmpty)
        .toList();
  }

  Future<LyricsDocument> fetchLyrics({
    required String artist,
    required String track,
    String? videoId,
    int durationSec = 0,
  }) async {
    final json = await _getAction(
      SkiftEndpoints.lyricsGet,
      query: {
        'artist': artist,
        'track': track,
        if (videoId != null && videoId.isNotEmpty) 'videoId': videoId,
        if (durationSec > 0) 'duration': durationSec,
      },
    );
    return LyricsDocument.fromJson(json);
  }

  Future<List<AutoEqEntry>> searchAutoEq(String query) async {
    final json = await _getAction(
      SkiftEndpoints.autoeqCatalog,
      query: query.trim().isNotEmpty ? {'q': query.trim()} : null,
    );
    final rawList = json['items'] ?? json['profiles'] ?? json['results'];
    if (rawList is! List) return const [];
    return rawList
        .whereType<Map<String, dynamic>>()
        .map(AutoEqEntry.fromJson)
        .where((e) => e.model.isNotEmpty)
        .take(30)
        .toList();
  }

  Future<bool> registerDeviceUid({
    required String uid,
    required String label,
    String deviceHash = '',
  }) async {
    final json = await _postAction(SkiftEndpoints.userRegister, {
      'uid': uid,
      'label': label,
      if (deviceHash.isNotEmpty) 'deviceHash': deviceHash,
    });
    return json['ok'] == true;
  }

  Future<Map<String, dynamic>> fetchAiStatus() {
    return _getAction(SkiftEndpoints.aiStatus);
  }
}
