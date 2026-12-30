import 'dart:convert';

import 'package:dio/dio.dart';

import '../audio/spatial_stream_policy.dart';

/// One selectable option declared inside an HTTP addon manifest's `settings`.
class AddonQualityOption {
  const AddonQualityOption({
    required this.value,
    required this.label,
  });

  final String value;
  final String label;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'value': value,
        'label': label,
      };

  static AddonQualityOption? fromJson(Map<String, dynamic> json) {
    final v = _stringifyQueryValue(json['value']);
    if (v == null || v.isEmpty) return null;
    final l = _stringifyQueryValue(json['label']) ?? v;
    return AddonQualityOption(value: v, label: l);
  }
}

/// One declared setting inside an HTTP addon's `manifest.json`.
class AddonSetting {
  const AddonSetting({
    required this.key,
    this.defaultValue,
    this.options = const [],
  });

  final String key;
  final String? defaultValue;
  final List<AddonQualityOption> options;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'key': key,
        if (defaultValue != null) 'default': defaultValue,
        if (options.isNotEmpty)
          'options': options.map((e) => e.toJson()).toList(),
      };

  static AddonSetting? fromJson(Map<String, dynamic> json) {
    final key = (json['key'] ?? '').toString().trim();
    if (key.isEmpty) return null;
    final rawOptions = json['options'];
    final options = <AddonQualityOption>[];
    if (rawOptions is List) {
      for (final o in rawOptions) {
        if (o is Map<String, dynamic>) {
          final parsed = AddonQualityOption.fromJson(o);
          if (parsed != null) options.add(parsed);
        }
      }
    }
    return AddonSetting(
      key: key,
      defaultValue: _stringifyQueryValue(json['default']),
      options: options,
    );
  }
}

/// Parsed `GET {baseUrl}/manifest.json` response for an external HTTP audio addon.
class AddonManifest {
  const AddonManifest({
    required this.id,
    required this.name,
    this.version = '',
    this.description = '',
    this.resources = const [],
    this.settings = const [],
    this.allowDownloads = true,
    this.searchMetadata = false,
  });

  final String id;
  final String name;
  final String version;
  final String description;
  final List<String> resources;
  final List<AddonSetting> settings;
  final bool allowDownloads;
  final bool searchMetadata;

  String get displayName => name.trim().isNotEmpty ? name.trim() : id;

  bool declares(String resource) =>
      resources.any((r) => r.toLowerCase() == resource.toLowerCase());

  /// Playable when `resources` is omitted/empty or explicitly declares `search`.
  bool get isPlayable => resources.isEmpty || declares('search');

  List<AddonQualityOption> get qualityOptions {
    for (final s in settings) {
      if (s.key == HttpAddonClient.qualityKey) {
        final seen = <String>{};
        final deduped = <AddonQualityOption>[];
        for (final opt in s.options) {
          if (seen.add(opt.value)) deduped.add(opt);
        }
        return deduped.length > 1 ? deduped : const [];
      }
    }
    return const [];
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'name': name,
        'version': version,
        'description': description,
        'resources': resources,
        'settings': settings.map((e) => e.toJson()).toList(),
        'allowDownloads': allowDownloads,
        'searchMetadata': searchMetadata,
      };

  static AddonManifest fromJson(Map<String, dynamic> json) {
    final id = (json['id'] ?? '').toString().trim();
    final name = (json['name'] ?? '').toString().trim();
    final version = (json['version'] ?? '').toString().trim();
    final description = (json['description'] ?? '').toString().trim();
    final rawResources = json['resources'];
    final resources = rawResources is List
        ? rawResources
            .map((e) => e.toString().trim())
            .where((e) => e.isNotEmpty)
            .toList()
        : const <String>[];
    final rawSettings = json['settings'];
    final settings = <AddonSetting>[];
    if (rawSettings is List) {
      for (final s in rawSettings) {
        if (s is Map<String, dynamic>) {
          final parsed = AddonSetting.fromJson(s);
          if (parsed != null) settings.add(parsed);
        }
      }
    }
    return AddonManifest(
      id: id,
      name: name,
      version: version,
      description: description,
      resources: resources,
      settings: settings,
      allowDownloads: _parseFlag(json['allowDownloads']) ?? true,
      searchMetadata: _parseFlag(json['searchMetadata']) ?? false,
    );
  }
}

/// One track row returned by `GET {baseUrl}/search?q=...`.
class AddonTrack {
  const AddonTrack({
    required this.id,
    required this.title,
    required this.artist,
    this.album = '',
    this.durationSec = 0,
    this.format = '',
    this.audioQuality = '',
    this.streamUrl,
    this.audioModes = const [],
    this.explicitAtmos,
  });

  final String id;
  final String title;
  final String artist;
  final String album;
  final int durationSec;
  final String format;
  final String audioQuality;
  final String? streamUrl;
  final List<String> audioModes;
  final bool? explicitAtmos;

  bool get isHiRes =>
      !isSpatialAudio &&
      RegExp(r'hi[-_ ]?res|24[-_ ]?bit', caseSensitive: false)
          .hasMatch('$audioQuality $format');

  /// Classified spatial/immersive format (`'ATMOS'`, `'AC-4'`, `'EC-3'`,
  /// `'360RA'`) or `''` for standard stereo rows.
  String get spatialFormat => SpatialFormatClassifier.classify(
        explicitAtmos: explicitAtmos,
        audioModes: audioModes,
        format: format,
        quality: audioQuality,
      );

  bool get isSpatialAudio => spatialFormat.isNotEmpty;

  static AddonTrack? fromJson(Map<String, dynamic> json) {
    final id = (json['id'] ?? '').toString().trim();
    final title = (json['title'] ?? '').toString().trim();
    if (id.isEmpty && title.isEmpty) return null;
    final durRaw = json['duration'];
    final durSec = durRaw is num && durRaw > 0 ? durRaw.round() : 0;
    final rawStream =
        (json['streamURL'] ?? json['streamUrl'] ?? '').toString().trim();
    final rawModes = json['audioModes'];
    final audioModes = rawModes is List
        ? rawModes
            .map((e) => e.toString().trim())
            .where((e) => e.isNotEmpty)
            .toList(growable: false)
        : const <String>[];
    final explicitAtmos = _parseFlag(json['atmos']) ??
        _parseFlag(json['isAtmos']) ??
        _parseFlag(json['dolbyAtmos']);
    return AddonTrack(
      id: id,
      title: title,
      artist: (json['artist'] ?? '').toString().trim(),
      album: (json['album'] ?? '').toString().trim(),
      durationSec: durSec,
      format: (json['format'] ?? '').toString().trim(),
      audioQuality: (json['audioQuality'] ?? '').toString().trim(),
      streamUrl: rawStream.isNotEmpty ? rawStream : null,
      audioModes: audioModes,
      explicitAtmos: explicitAtmos,
    );
  }
}

/// Parsed `GET {baseUrl}/stream/{id}` response for an external HTTP audio addon.
class AddonStream {
  const AddonStream({
    required this.url,
    this.format = '',
    this.quality = '',
    this.codec = '',
    this.container = '',
    this.manifest = '',
    this.mimeType = '',
    this.encrypted = false,
    this.sampleRateHz = 0,
    this.bitDepth = 0,
    this.bitrateKbps = 0,
    this.audioModes = const [],
    this.explicitAtmos,
    this.error,
  });

  final String url;
  final String format;
  final String quality;
  final String codec;
  final String container;
  final String manifest;
  final String mimeType;
  final bool encrypted;
  final int sampleRateHz;
  final int bitDepth;
  final int bitrateKbps;
  final List<String> audioModes;
  final bool? explicitAtmos;
  final String? error;

  /// Classified spatial/immersive format (`'ATMOS'`, `'AC-4'`, `'EC-3'`,
  /// `'360RA'`) or `''` for standard stereo streams.
  String get spatialFormat => SpatialFormatClassifier.classify(
        explicitAtmos: explicitAtmos,
        audioModes: audioModes,
        codec: codec,
        mimeType: mimeType,
        container: container,
        format: format,
        quality: quality,
      );

  bool get isSpatialAudio => spatialFormat.isNotEmpty;

  bool get isDash =>
      manifest.toLowerCase() == 'dash' ||
      mimeType.toLowerCase().contains('dash+xml') ||
      url.toLowerCase().contains('.mpd');

  bool get isHls =>
      manifest.toLowerCase() == 'hls' ||
      mimeType.toLowerCase().contains('mpegurl') ||
      url.toLowerCase().contains('.m3u8');

  bool get isLossless {
    final combined =
        '$codec $format $quality $mimeType $container'.toLowerCase();
    return combined.contains('flac') ||
        combined.contains('alac') ||
        combined.contains('lossless') ||
        combined.contains('wav') ||
        combined.contains('pcm') ||
        bitDepth >= 16 && bitrateKbps >= 700;
  }

  bool get isHiRes =>
      bitDepth > 16 ||
      sampleRateHz > 48000 ||
      RegExp(r'hi[-_ ]?res|24[-_ ]?bit', caseSensitive: false)
          .hasMatch('$quality $format');

  static AddonStream fromJson(Map<String, dynamic> json) {
    final url = (json['url'] ?? '').toString().trim();
    final format = (json['format'] ?? '').toString().trim();
    final quality = (json['quality'] ??
            json['streamQuality'] ??
            json['audioQuality'] ??
            '')
        .toString()
        .trim();
    final codec = (json['codec'] ?? json['fileCodec'] ?? '').toString().trim();
    final container =
        (json['container'] ?? json['containerFormat'] ?? '').toString().trim();
    final manifest =
        (json['manifest'] ?? json['mediaType'] ?? '').toString().trim();
    final mimeType = (json['mimeType'] ?? '').toString().trim();

    // Anything other than absent / null / false / "false" / 0 is treated as encrypted.
    final rawEnc = json['encrypted'];
    var encrypted = false;
    if (rawEnc != null) {
      final asBool = _parseFlag(rawEnc);
      if (asBool != null) {
        encrypted = asBool;
      } else if (rawEnc.toString().trim().isNotEmpty &&
          rawEnc.toString().trim().toLowerCase() != 'none') {
        encrypted = true;
      }
    }

    final srRaw = json['sampleRate'];
    var srHz = srRaw is num && srRaw > 0 ? srRaw.round() : 0;
    if (srHz > 0 && srHz < 1000) {
      // Handle kHz numbers like 44.1 or 96.
      srHz = ((srRaw as num).toDouble() * 1000).round();
    }

    final bdRaw = json['bitDepth'];
    final bitDepth = bdRaw is num && bdRaw > 0 ? bdRaw.round() : 0;

    // Normalize bps vs kbps: > 10000 is bits/sec (e.g. 1411200 -> 1411 kbps).
    final brRaw = json['bitrate'];
    var bitrateKbps = 0;
    if (brRaw is num && brRaw > 0) {
      bitrateKbps = brRaw > 10000 ? (brRaw / 1000).round() : brRaw.round();
    }

    final error = (json['error'] ?? '').toString().trim();
    final rawModes = json['audioModes'];
    final audioModes = rawModes is List
        ? rawModes
            .map((e) => e.toString().trim())
            .where((e) => e.isNotEmpty)
            .toList(growable: false)
        : const <String>[];
    final explicitAtmos = _parseFlag(json['atmos']) ??
        _parseFlag(json['isAtmos']) ??
        _parseFlag(json['dolbyAtmos']);

    return AddonStream(
      url: url,
      format: format,
      quality: quality,
      codec: codec,
      container: container,
      manifest: manifest,
      mimeType: mimeType,
      encrypted: encrypted,
      sampleRateHz: srHz,
      bitDepth: bitDepth,
      bitrateKbps: bitrateKbps,
      audioModes: audioModes,
      explicitAtmos: explicitAtmos,
      error: error.isNotEmpty ? error : null,
    );
  }
}

/// Pure Dart client for external 3-endpoint HTTP JSON audio addons:
/// - `GET {baseUrl}/manifest.json`
/// - `GET {baseUrl}/search?q=...`
/// - `GET {baseUrl}/stream/{trackId}`
class HttpAddonClient {
  HttpAddonClient({Dio? dio})
      : _dio = dio ??
            Dio(
              BaseOptions(
                connectTimeout: const Duration(seconds: 7),
                receiveTimeout: const Duration(seconds: 12),
                responseType: ResponseType.plain,
                headers: const {
                  'User-Agent':
                      'Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 '
                          '(KHTML, like Gecko) Chrome/131.0.0.0 Mobile Safari/537.36',
                  'Accept': 'application/json, text/plain, */*',
                },
              ),
            );

  static const String qualityKey = 'quality';
  static const String atmosKey = 'atmos';
  static const String tierLossless = 'LOSSLESS';
  static const String tierHigh = 'HIGH';
  static const String tierLow = 'LOW';

  final Dio _dio;

  /// Normalizes a pasted addon URL by trimming whitespace, trailing slashes,
  /// and any trailing `/manifest.json`.
  static String normalizeBaseUrl(String rawUrl) {
    var s = rawUrl.trim();
    if (s.isEmpty) return '';
    final qIdx = s.indexOf('?');
    if (qIdx != -1) s = s.substring(0, qIdx);
    final hIdx = s.indexOf('#');
    if (hIdx != -1) s = s.substring(0, hIdx);
    s = s.trim();
    while (s.endsWith('/')) {
      s = s.substring(0, s.length - 1);
    }
    if (s.toLowerCase().endsWith('/manifest.json')) {
      s = s.substring(0, s.length - '/manifest.json'.length);
    }
    while (s.endsWith('/')) {
      s = s.substring(0, s.length - 1);
    }
    return s;
  }

  /// Validates that [rawUrl] is an HTTP(S) URL with a non-empty host.
  static bool isValidAddonUrl(String rawUrl) {
    final normalized = normalizeBaseUrl(rawUrl);
    final uri = Uri.tryParse(normalized);
    return uri != null &&
        (uri.scheme == 'https' || uri.scheme == 'http') &&
        uri.host.isNotEmpty;
  }

  static Uri buildEndpointUri(
    String baseUrl,
    List<String> pathSegments, [
    Map<String, String>? queryParams,
  ]) {
    final base = Uri.parse(normalizeBaseUrl(baseUrl));
    final combinedSegments = <String>[
      ...base.pathSegments.where((s) => s.isNotEmpty),
      ...pathSegments.where((s) => s.isNotEmpty),
    ];
    return base.replace(
      pathSegments: combinedSegments,
      queryParameters:
          (queryParams != null && queryParams.isNotEmpty) ? queryParams : null,
    );
  }

  /// Builds query parameters from declared manifest settings, quality tier,
  /// and spatial audio negotiation policy:
  /// 1) Declared defaults from `manifest.settings`.
  /// 2) `quality` chosen from user's pick or first listed option for LOSSLESS.
  /// 3) Spatial key (`atmos` / `spatial` / `immersive`) resolved via
  ///    [AddonSpatialNegotiator] so both opt-in and opt-out addons obey user
  ///    preference cleanly.
  static Map<String, String> buildSettingsParams({
    required AddonManifest? manifest,
    required String tier,
    String? pickedQuality,
    bool requestSpatial = false,
    bool stereoOnly = false,
  }) {
    final params = <String, String>{};
    final declared = manifest?.settings ?? const <AddonSetting>[];
    for (final s in declared) {
      if (s.key.isNotEmpty && s.defaultValue != null) {
        params[s.key] = s.defaultValue!;
      }
    }
    if (tier.isNotEmpty) {
      final options = declared
          .where((s) => s.key == qualityKey)
          .expand((s) => s.options)
          .map((o) => o.value)
          .toList();
      String? chosen;
      if (tier != tierLossless) {
        chosen = _matchTier(tier, options);
      } else if (manifest == null) {
        chosen = pickedQuality;
      } else if (pickedQuality != null && options.contains(pickedQuality)) {
        chosen = pickedQuality;
      } else if (options.isNotEmpty) {
        chosen = options.first;
      }
      params[qualityKey] = chosen ?? tier;
    }
    AddonSpatialNegotiator.applyToQueryParams(
      params: params,
      declaredSettings: declared
          .map(
            (s) => SpatialSettingDescriptor(
              key: s.key,
              defaultValue: s.defaultValue,
              optionValues: s.options.map((o) => o.value).toList(growable: false),
            ),
          )
          .toList(growable: false),
      requestSpatial: requestSpatial,
      stereoOnly: stereoOnly,
    );
    return params;
  }

  static String? _matchTier(String tier, List<String> options) {
    if (options.isEmpty) return null;
    if (tier == tierLow) return options.last;
    if (tier == tierHigh) {
      for (final opt in options) {
        final l = opt.toLowerCase();
        if (l.contains('320') || l.contains('high')) return opt;
      }
      return options.length > 1 ? options[1] : options.first;
    }
    return options.first;
  }

  static AddonManifest parseManifestJson(String rawBody) {
    final decoded = jsonDecode(rawBody);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Manifest response is not a JSON object.');
    }
    final manifest = AddonManifest.fromJson(decoded);
    if (manifest.id.isEmpty) {
      throw const FormatException(
        'That URL answered, but not with an addon manifest (missing "id").',
      );
    }
    if (!manifest.isPlayable) {
      throw const FormatException(
        'This addon does not declare a "search" resource.',
      );
    }
    return manifest;
  }

  static List<AddonTrack> parseSearchJson(String rawBody) {
    final decoded = jsonDecode(rawBody);
    if (decoded is! Map<String, dynamic>) return const [];
    final rawTracks = decoded['tracks'];
    if (rawTracks is! List) return const [];
    final out = <AddonTrack>[];
    for (final row in rawTracks) {
      if (row is Map<String, dynamic>) {
        final parsed = AddonTrack.fromJson(row);
        if (parsed != null) out.add(parsed);
      }
    }
    return out;
  }

  static AddonStream? parseStreamJson(String rawBody) {
    final decoded = jsonDecode(rawBody);
    if (decoded is! Map<String, dynamic>) return null;
    return AddonStream.fromJson(decoded);
  }

  Future<AddonManifest> fetchManifest(String rawBaseUrl) async {
    final base = normalizeBaseUrl(rawBaseUrl);
    if (!isValidAddonUrl(base)) {
      throw const FormatException(
        'Enter a valid http:// or https:// addon URL.',
      );
    }
    final uri = buildEndpointUri(base, const ['manifest.json']);
    final resp = await _dio.getUri<String>(
      uri,
      options: Options(responseType: ResponseType.plain),
    );
    return parseManifestJson(resp.data ?? '');
  }

  Future<List<AddonTrack>> search({
    required String baseUrl,
    required AddonManifest? manifest,
    required String query,
    String tier = tierLossless,
    String? pickedQuality,
    String? title,
    String? artist,
    bool requestSpatial = false,
    bool stereoOnly = false,
  }) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return const [];
    final params = buildSettingsParams(
      manifest: manifest,
      tier: tier,
      pickedQuality: pickedQuality,
      requestSpatial: requestSpatial,
      stereoOnly: stereoOnly,
    );
    params['q'] = trimmed;
    if (manifest?.searchMetadata == true) {
      if (title != null &&
          title.trim().isNotEmpty &&
          title.trim().length <= 200) {
        params['title'] = title.trim();
      }
      if (artist != null &&
          artist.trim().isNotEmpty &&
          artist.trim().length <= 200) {
        params['artist'] = artist.trim();
      }
    }
    final uri = buildEndpointUri(baseUrl, const ['search'], params);
    final resp = await _dio.getUri<String>(
      uri,
      options: Options(responseType: ResponseType.plain),
    );
    return parseSearchJson(resp.data ?? '');
  }

  Future<AddonStream?> fetchStream({
    required String baseUrl,
    required AddonManifest? manifest,
    required String trackId,
    String tier = tierLossless,
    String? pickedQuality,
    bool requestSpatial = false,
    bool stereoOnly = false,
  }) async {
    if (trackId.trim().isEmpty) return null;
    final params = buildSettingsParams(
      manifest: manifest,
      tier: tier,
      pickedQuality: pickedQuality,
      requestSpatial: requestSpatial,
      stereoOnly: stereoOnly,
    );
    final uri = buildEndpointUri(baseUrl, ['stream', trackId], params);
    final resp = await _dio.getUri<String>(
      uri,
      options: Options(responseType: ResponseType.plain),
    );
    final parsed = parseStreamJson(resp.data ?? '');
    if (parsed == null || parsed.url.isEmpty || parsed.encrypted) {
      return null;
    }
    return parsed;
  }
}

bool? _parseFlag(dynamic raw) {
  if (raw == null) return null;
  if (raw is bool) return raw;
  if (raw is num) return raw != 0;
  final s = raw.toString().trim().toLowerCase();
  if (s == '1' || s == 'true' || s == 'yes' || s == 'on') return true;
  if (s == '0' || s == 'false' || s == 'no' || s == 'off') return false;
  return null;
}

String? _stringifyQueryValue(dynamic raw) {
  if (raw == null) return null;
  if (raw is String) return raw.trim().isEmpty ? null : raw.trim();
  if (raw is num || raw is bool) return raw.toString();
  return null;
}
