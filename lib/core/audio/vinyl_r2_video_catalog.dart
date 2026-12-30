import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:path_provider/path_provider.dart';

import '../models/player_appearance.dart';

/// Metadata for a single downloadable outer-vinyl loop hosted on Cloudflare R2
/// (`vinyl-videos` bucket / `vinyl-videos.larrbi.app`).
class VinylR2VideoItem {
  const VinylR2VideoItem({
    required this.id,
    required this.key,
    required this.title,
    required this.category,
    required this.downloadUrl,
    this.thumbnailUrl,
    this.sizeBytes,
    this.durationSec,
  });

  final String id;
  final String key;
  final String title;
  final String category;
  final String downloadUrl;
  final String? thumbnailUrl;
  final int? sizeBytes;
  final int? durationSec;

  /// Deterministic safe filename for local app-private caching.
  String get safeLocalFileName {
    final normalized = key.trim().replaceAll('\\', '/');
    final extMatch = RegExp(r'\.([a-zA-Z0-9]+)$').firstMatch(normalized);
    final ext = (extMatch?.group(1) ?? 'mp4').toLowerCase();
    final baseRaw = normalized
        .split('/')
        .last
        .replaceFirst(RegExp(r'\.[^.]+$'), '')
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
    final base = baseRaw.isEmpty ? 'vinyl_loop' : baseRaw;
    final clipped = base.length > 36 ? base.substring(0, 36) : base;
    final shortHash = sha1.convert(utf8.encode(normalized)).toString().substring(0, 8);
    return '${clipped}_$shortHash.$ext';
  }

  String get formattedSize {
    final bytes = sizeBytes;
    if (bytes == null || bytes <= 0) return '';
    if (bytes >= 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    }
    if (bytes >= 1024) {
      return '${(bytes / 1024).round()} KB';
    }
    return '$bytes B';
  }
}

/// Offline-cached video downloaded earlier from Cloudflare R2.
class VinylR2LocalVideo {
  const VinylR2LocalVideo({
    required this.filePath,
    required this.fileName,
    required this.displayName,
    required this.sizeBytes,
  });

  final String filePath;
  final String fileName;
  final String displayName;
  final int sizeBytes;

  String get formattedSize {
    if (sizeBytes >= 1024 * 1024) {
      return '${(sizeBytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    }
    if (sizeBytes >= 1024) {
      return '${(sizeBytes / 1024).round()} KB';
    }
    return '$sizeBytes B';
  }
}

/// Structured result returned by [VinylR2VideoCatalogService.fetchCatalog].
class VinylR2CatalogResult {
  const VinylR2CatalogResult({
    required this.items,
    this.errorMessage,
    this.sourceEndpoint,
  });

  final List<VinylR2VideoItem> items;
  final String? errorMessage;
  final String? sourceEndpoint;

  bool get hasError => errorMessage != null && errorMessage!.isNotEmpty;
}

/// Direct Cloudflare R2 catalog & streaming downloader for Skift's
/// `vinyl-videos` bucket (`https://vinyl-videos.larrbi.app`).
///
/// Supports:
/// - Static JSON manifests (`manifest.json`, `catalog.json`, `index.json`)
/// - Cloudflare Worker R2 object listings (`{ "objects": [ { "key", "size" } ] }`)
/// - S3-compatible XML bucket listings (`/?list-type=2`)
/// - Direct filename/key downloads (e.g. `anime/sakura.mp4`) even without a manifest
class VinylR2VideoCatalogService {
  VinylR2VideoCatalogService({
    Dio? dio,
    this.baseUrl = customDomainBaseUrl,
    this.fallbackBaseUrls = const <String>[workerFallbackBaseUrl],
    Future<Directory> Function()? storageDirProvider,
  })  : _dio = dio ??
            Dio(
              BaseOptions(
                connectTimeout: const Duration(seconds: 6),
                receiveTimeout: const Duration(seconds: 60),
                sendTimeout: const Duration(seconds: 10),
                headers: const <String, Object>{
                  'User-Agent': 'SkiftApp/1.0 (+https://larrbi.app)',
                  'Accept': 'application/json, application/xml, text/xml, */*',
                },
              ),
            ),
        _storageDirProvider = storageDirProvider;

  static const String bucketName = 'vinyl-videos';
  static const String customDomainBaseUrl = 'https://vinyl-videos.larrbi.app';
  static const String workerFallbackBaseUrl =
      'https://larrbi-vinyl-videos.itzmebenz13.workers.dev';
  static const String s3ApiEndpoint =
      'https://6d2d42321df7781af93e2460cce5778f.r2.cloudflarestorage.com/vinyl-videos';

  static const String _kRootFolder = 'vinyl_outer_media';
  static const String _kR2SubFolder = 'r2_downloads';

  static const List<String> _kCatalogProbePaths = <String>[
    '/manifest.json',
    '/catalog.json',
    '/index.json',
    '/?list-type=2',
  ];

  final Dio _dio;
  final String baseUrl;
  final List<String> fallbackBaseUrls;
  final Future<Directory> Function()? _storageDirProvider;
  String? _resolvedBaseUrl;

  List<String> _candidateBaseUrls() {
    final seen = <String>{};
    final out = <String>[];
    for (final raw in <String?>[_resolvedBaseUrl, baseUrl, ...fallbackBaseUrls]) {
      if (raw == null || raw.trim().isEmpty) continue;
      final norm = _normalizeBaseUrl(raw);
      if (seen.add(norm)) out.add(norm);
    }
    return out;
  }

  /// Fetches the live video catalog from Cloudflare R2 (`vinyl-videos.larrbi.app`
  /// with automatic failover to the deployed `skift-vinyl-videos` Worker).
  Future<VinylR2CatalogResult> fetchCatalog() async {
    final candidates = _candidateBaseUrls();
    String? lastNetworkError;
    var sawReachable404 = false;

    for (final normalizedBase in candidates) {
      for (final probePath in _kCatalogProbePaths) {
        final url = '$normalizedBase$probePath';
        try {
          final response = await _dio.get<dynamic>(
            url,
            options: Options(
              responseType: ResponseType.plain,
              validateStatus: (status) => status != null && status < 500,
            ),
          );
          final status = response.statusCode ?? 0;
          if (status == 200 && response.data != null) {
            final parsed = parseCatalogResponse(
              response.data,
              baseUrl: normalizedBase,
            );
            if (parsed.isNotEmpty) {
              _resolvedBaseUrl = normalizedBase;
              return VinylR2CatalogResult(
                items: parsed,
                sourceEndpoint: url,
              );
            }
            // Valid empty manifest JSON returned cleanly -> bucket has 0 videos yet
            if (_looksLikeEmptyValidCatalog(response.data)) {
              _resolvedBaseUrl = normalizedBase;
              return VinylR2CatalogResult(
                items: const <VinylR2VideoItem>[],
                sourceEndpoint: url,
              );
            }
          } else if (status == 404 || status == 403) {
            sawReachable404 = true;
          }
        } on DioException catch (e) {
          final msg = e.message ?? e.error?.toString() ?? 'Network error';
          if (msg.contains('Failed host lookup') ||
              msg.contains('SocketException') ||
              msg.contains('No address associated')) {
            lastNetworkError =
                'Could not reach $normalizedBase (DNS not active or offline).';
            break; // Skip remaining probe paths on unreachable host and try next fallback host
          }
          lastNetworkError = 'Could not connect to R2 storage ($msg).';
        } catch (e) {
          lastNetworkError = 'Catalog error: $e';
        }
      }
    }

    if (sawReachable404) {
      return const VinylR2CatalogResult(
        items: <VinylR2VideoItem>[],
        errorMessage:
            'Connected to R2 storage, but no manifest.json listing was found yet. Upload manifest.json or download by filename below.',
      );
    }

    return VinylR2CatalogResult(
      items: const <VinylR2VideoItem>[],
      errorMessage: lastNetworkError ??
          'Unable to load videos from $customDomainBaseUrl right now.',
    );
  }

  /// Resolves and ensures the managed local download directory exists.
  Future<Directory?> resolveDownloadsDirectory() async {
    if (kIsWeb) return null;
    final dir = _storageDirProvider != null
        ? await _storageDirProvider()
        : Directory(
            '${(await getApplicationDocumentsDirectory()).path}'
            '${Platform.pathSeparator}$_kRootFolder'
            '${Platform.pathSeparator}$_kR2SubFolder',
          );
    if (!dir.existsSync()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  /// Returns a map of `safeLocalFileName -> local File` for all cached R2 videos.
  Future<Map<String, File>> listDownloadedFilesByName() async {
    final dir = await resolveDownloadsDirectory();
    if (dir == null || !dir.existsSync()) return const <String, File>{};
    final out = <String, File>{};
    for (final entity in dir.listSync()) {
      if (entity is! File) continue;
      final name = entity.uri.pathSegments.isNotEmpty
          ? entity.uri.pathSegments.last
          : '';
      if (name.isEmpty || name.endsWith('.part')) continue;
      if (classifyVinylCustomMediaKind(name) != VinylCustomMediaKind.video) {
        continue;
      }
      if (entity.lengthSync() > 0) {
        out[name] = entity;
      }
    }
    return out;
  }

  /// Lists all locally downloaded R2 videos for instant offline switching.
  Future<List<VinylR2LocalVideo>> listDownloadedVideos() async {
    final files = await listDownloadedFilesByName();
    final items = <VinylR2LocalVideo>[];
    for (final entry in files.entries) {
      final f = entry.value;
      final cleanBase = entry.key
          .replaceFirst(RegExp(r'_[a-f0-9]{8}\.[^.]+$'), '')
          .replaceFirst(RegExp(r'\.[^.]+$'), '');
      items.add(
        VinylR2LocalVideo(
          filePath: f.path,
          fileName: entry.key,
          displayName: humanizeTitle(cleanBase),
          sizeBytes: f.lengthSync(),
        ),
      );
    }
    items.sort((a, b) => a.displayName.compareTo(b.displayName));
    return items;
  }

  /// Streams a video directly from Cloudflare R2 into app-private storage with
  /// atomic `.part` -> final rename and real-time download progress.
  Future<File> downloadVideo(
    VinylR2VideoItem item, {
    void Function(double progress)? onProgress,
    CancelToken? cancelToken,
  }) async {
    final dir = await resolveDownloadsDirectory();
    if (dir == null) {
      throw UnsupportedError('R2 video downloads are not supported on web.');
    }
    final destFile = File(
      '${dir.path}${Platform.pathSeparator}${item.safeLocalFileName}',
    );
    if (destFile.existsSync() && destFile.lengthSync() > 0) {
      onProgress?.call(1.0);
      return destFile;
    }

    final partFile = File('${destFile.path}.part');
    if (partFile.existsSync()) {
      try {
        partFile.deleteSync();
      } catch (_) {}
    }

    try {
      await _dio.download(
        item.downloadUrl,
        partFile.path,
        cancelToken: cancelToken,
        deleteOnError: true,
        onReceiveProgress: (received, total) {
          if (total > 0) {
            onProgress?.call((received / total).clamp(0.0, 0.99));
          } else if (item.sizeBytes != null && item.sizeBytes! > 0) {
            onProgress?.call((received / item.sizeBytes!).clamp(0.0, 0.99));
          }
        },
      );

      if (!partFile.existsSync() || partFile.lengthSync() <= 0) {
        throw const FileSystemException('Downloaded video file was empty.');
      }
      if (destFile.existsSync()) {
        destFile.deleteSync();
      }
      final saved = await partFile.rename(destFile.path);
      onProgress?.call(1.0);
      return saved;
    } catch (e) {
      try {
        if (partFile.existsSync()) partFile.deleteSync();
      } catch (_) {}
      rethrow;
    }
  }

  /// Downloads any object directly by its R2 key/filename (e.g. `sakura.mp4`
  /// or `anime/cyber_rain.mp4`) from `https://vinyl-videos.larrbi.app/<key>`.
  Future<({VinylR2VideoItem item, File file})> downloadDirectKey(
    String rawKey, {
    void Function(double progress)? onProgress,
    CancelToken? cancelToken,
  }) async {
    final sanitized = sanitizeObjectKey(rawKey);
    if (sanitized == null ||
        classifyVinylCustomMediaKind(sanitized) != VinylCustomMediaKind.video) {
      throw const FormatException(
        'Enter a valid video filename (.mp4, .mov, .webm, .m4v, or .mkv).',
      );
    }
    final candidates = _candidateBaseUrls();
    Object? lastError;
    for (final normalizedBase in candidates) {
      final url = buildPublicObjectUrl(normalizedBase, sanitized);
      final item = VinylR2VideoItem(
        id: sanitized,
        key: sanitized,
        title: humanizeTitle(sanitized),
        category: inferCategoryFromKey(sanitized),
        downloadUrl: url,
      );
      try {
        final file = await downloadVideo(
          item,
          onProgress: onProgress,
          cancelToken: cancelToken,
        );
        _resolvedBaseUrl = normalizedBase;
        return (item: item, file: file);
      } catch (e) {
        lastError = e;
        if (e is DioException && CancelToken.isCancel(e)) rethrow;
      }
    }
    throw lastError ?? const FileSystemException('Download failed.');
  }

  /// Deletes a single cached R2 video inside our managed `r2_downloads` folder.
  Future<bool> deleteDownloadedVideo(String filePath) async {
    if (kIsWeb || filePath.trim().isEmpty) return false;
    final dir = await resolveDownloadsDirectory();
    if (dir == null) return false;
    final normalizedDir = dir.path.toLowerCase();
    if (!filePath.toLowerCase().startsWith(normalizedDir)) return false;
    final file = File(filePath);
    if (file.existsSync()) {
      await file.delete();
      return true;
    }
    return false;
  }

  // ---------------------------------------------------------------------------
  // Pure catalog parsing & URL helpers (100% unit-testable offline)
  // ---------------------------------------------------------------------------

  static List<VinylR2VideoItem> parseCatalogResponse(
    dynamic rawBody, {
    String baseUrl = customDomainBaseUrl,
  }) {
    final normalizedBase = _normalizeBaseUrl(baseUrl);
    final text = rawBody is String ? rawBody.trim() : '';

    // 1. S3-compatible XML ListBucketResult
    if (text.startsWith('<') && text.contains('Contents')) {
      return _parseS3XmlListing(text, normalizedBase);
    }

    // 2. JSON manifest / Worker object listing / plain list
    dynamic decoded = rawBody;
    if (rawBody is String) {
      if (text.isEmpty) return const <VinylR2VideoItem>[];
      try {
        decoded = jsonDecode(text);
      } catch (_) {
        return const <VinylR2VideoItem>[];
      }
    }

    List<dynamic>? rawList;
    if (decoded is List<dynamic>) {
      rawList = decoded;
    } else if (decoded is Map<String, dynamic>) {
      for (final field in const <String>[
        'videos',
        'items',
        'objects',
        'files',
        'data',
      ]) {
        final candidate = decoded[field];
        if (candidate is List<dynamic>) {
          rawList = candidate;
          break;
        }
      }
    }

    if (rawList == null) return const <VinylR2VideoItem>[];

    final out = <VinylR2VideoItem>[];
    final seenKeys = <String>{};

    for (final entry in rawList) {
      VinylR2VideoItem? item;
      if (entry is String) {
        item = _itemFromRawKey(entry, normalizedBase);
      } else if (entry is Map) {
        item = _itemFromJsonMap(
          Map<String, dynamic>.from(entry),
          normalizedBase,
        );
      }
      if (item != null && seenKeys.add(item.key)) {
        out.add(item);
      }
    }
    return out;
  }

  static bool _looksLikeEmptyValidCatalog(dynamic rawBody) {
    if (rawBody is! String) return false;
    final text = rawBody.trim();
    if (text.startsWith('<ListBucketResult')) return true;
    try {
      final decoded = jsonDecode(text);
      if (decoded is List) return true;
      if (decoded is Map) {
        return decoded.containsKey('videos') ||
            decoded.containsKey('objects') ||
            decoded.containsKey('items');
      }
    } catch (_) {}
    return false;
  }

  static List<VinylR2VideoItem> _parseS3XmlListing(
    String xml,
    String normalizedBase,
  ) {
    final out = <VinylR2VideoItem>[];
    final seen = <String>{};
    final blockRe = RegExp(r'<Contents>([\s\S]*?)</Contents>');
    final keyRe = RegExp(r'<Key>([^<]+)</Key>');
    final sizeRe = RegExp(r'<Size>(\d+)</Size>');

    for (final m in blockRe.allMatches(xml)) {
      final block = m.group(1) ?? '';
      final rawKey = _unescapeXml(keyRe.firstMatch(block)?.group(1) ?? '');
      final sizeStr = sizeRe.firstMatch(block)?.group(1);
      final item = _itemFromRawKey(
        rawKey,
        normalizedBase,
        sizeBytes: sizeStr != null ? int.tryParse(sizeStr) : null,
      );
      if (item != null && seen.add(item.key)) {
        out.add(item);
      }
    }
    return out;
  }

  static VinylR2VideoItem? _itemFromRawKey(
    String rawKey,
    String normalizedBase, {
    int? sizeBytes,
  }) {
    final key = sanitizeObjectKey(rawKey);
    if (key == null) return null;
    if (classifyVinylCustomMediaKind(key) != VinylCustomMediaKind.video) {
      return null;
    }
    return VinylR2VideoItem(
      id: key,
      key: key,
      title: humanizeTitle(key),
      category: inferCategoryFromKey(key),
      downloadUrl: buildPublicObjectUrl(normalizedBase, key),
      sizeBytes: sizeBytes,
    );
  }

  static VinylR2VideoItem? _itemFromJsonMap(
    Map<String, dynamic> map,
    String normalizedBase,
  ) {
    final rawKeyOrUrl = (map['key'] ??
            map['file'] ??
            map['filename'] ??
            map['path'] ??
            map['url'] ??
            '')
        .toString()
        .trim();
    if (rawKeyOrUrl.isEmpty) return null;

    String? downloadUrl;
    String? key;
    if (rawKeyOrUrl.startsWith('http://') ||
        rawKeyOrUrl.startsWith('https://')) {
      final uri = Uri.tryParse(rawKeyOrUrl);
      if (uri == null) return null;
      downloadUrl = rawKeyOrUrl;
      key = sanitizeObjectKey(uri.path);
    } else {
      key = sanitizeObjectKey(rawKeyOrUrl);
      if (key != null) {
        downloadUrl = buildPublicObjectUrl(normalizedBase, key);
      }
    }

    // Explicit `url` field overrides constructed URL if present
    final explicitUrl = map['url']?.toString().trim();
    if (explicitUrl != null &&
        (explicitUrl.startsWith('https://') ||
            explicitUrl.startsWith('http://'))) {
      downloadUrl = explicitUrl;
    }

    if (key == null || downloadUrl == null) return null;
    if (classifyVinylCustomMediaKind(key) != VinylCustomMediaKind.video) {
      return null;
    }

    final rawTitle = (map['title'] ?? map['name'] ?? '').toString().trim();
    final rawCategory = (map['category'] ?? map['theme'] ?? map['tag'] ?? '')
        .toString()
        .trim();
    final rawThumb = (map['thumbnail'] ?? map['thumb'] ?? map['poster'] ?? '')
        .toString()
        .trim();

    String? thumbUrl;
    if (rawThumb.isNotEmpty) {
      if (rawThumb.startsWith('https://') || rawThumb.startsWith('http://')) {
        thumbUrl = rawThumb;
      } else {
        final thumbKey = sanitizeObjectKey(rawThumb);
        if (thumbKey != null) {
          thumbUrl = buildPublicObjectUrl(normalizedBase, thumbKey);
        }
      }
    }

    final sizeRaw = map['sizeBytes'] ?? map['size_bytes'] ?? map['size'];
    final sizeBytes = sizeRaw is int
        ? sizeRaw
        : (sizeRaw is num ? sizeRaw.toInt() : int.tryParse('$sizeRaw'));

    final durRaw = map['durationSec'] ?? map['duration_sec'] ?? map['duration'];
    final durationSec = durRaw is int
        ? durRaw
        : (durRaw is num ? durRaw.round() : int.tryParse('$durRaw'));

    return VinylR2VideoItem(
      id: (map['id'] ?? key).toString().trim(),
      key: key,
      title: rawTitle.isNotEmpty ? rawTitle : humanizeTitle(key),
      category: rawCategory.isNotEmpty
          ? _normalizeCategoryLabel(rawCategory)
          : inferCategoryFromKey(key),
      downloadUrl: downloadUrl,
      thumbnailUrl: thumbUrl,
      sizeBytes: sizeBytes,
      durationSec: durationSec,
    );
  }

  /// Strips leading slashes and rejects path traversal segments.
  static String? sanitizeObjectKey(String raw) {
    final cleaned = raw.trim().replaceAll('\\', '/').replaceFirst(
          RegExp(r'^/+'),
          '',
        );
    if (cleaned.isEmpty || cleaned.endsWith('/')) return null;
    final parts = cleaned.split('/').where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return null;
    for (final p in parts) {
      if (p == '.' || p == '..') return null;
    }
    return parts.join('/');
  }

  static String buildPublicObjectUrl(String normalizedBase, String key) {
    final encoded = key.split('/').map(Uri.encodeComponent).join('/');
    return '$normalizedBase/$encoded';
  }

  static String _normalizeBaseUrl(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return customDomainBaseUrl;
    return trimmed.replaceFirst(RegExp(r'/+$'), '');
  }

  static String humanizeTitle(String keyOrName) {
    final leaf = keyOrName
        .replaceAll('\\', '/')
        .split('/')
        .last
        .replaceFirst(RegExp(r'\.[^.]+$'), '');
    final words = leaf
        .replaceAll(RegExp(r'[-_]+'), ' ')
        .replaceAllMapped(
          RegExp(r'^([a-zA-Z]{2,4})(\d+)(\b)'),
          (m) => '${m.group(1)} ${m.group(2)}${m.group(3)}',
        )
        .trim()
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .map((w) {
      if (w.length <= 3 && RegExp(r'^[0-9a-zA-Z]+$').hasMatch(w)) {
        final upper = w.toUpperCase();
        if (const {
          '4K',
          '8K',
          'HD',
          'RGB',
          'VU',
          'PCB',
          'LED',
          'CRT',
          '24K',
          'MVC',
          'NV',
        }.contains(upper)) {
          return upper;
        }
      }
      return '${w[0].toUpperCase()}${w.length > 1 ? w.substring(1) : ''}';
    }).toList();
    return words.isEmpty ? 'Vinyl Loop' : words.join(' ');
  }

  static String inferCategoryFromKey(String key) {
    final lower = key.toLowerCase();
    if (lower.contains('anime') ||
        lower.contains('sakura') ||
        lower.contains('manga') ||
        lower.contains('tokyo')) {
      return 'Anime';
    }
    if (lower.contains('audiophile') ||
        lower.contains('studio') ||
        lower.contains('hifi') ||
        lower.contains('vu')) {
      return 'Audiophile';
    }
    if (lower.contains('cyber') ||
        lower.contains('neon') ||
        lower.contains('circuit') ||
        lower.contains('glitch')) {
      return 'Cyberpunk';
    }
    if (lower.contains('aesthetic') ||
        lower.contains('pastel') ||
        lower.contains('vapor') ||
        lower.contains('dream') ||
        lower.contains('lofi')) {
      return 'Aesthetic';
    }
    if (lower.contains('gamer') ||
        lower.contains('gaming') ||
        lower.contains('rgb') ||
        lower.contains('mecha') ||
        lower.contains('hex')) {
      return 'Gamer';
    }
    if (lower.contains('astro') ||
        lower.contains('cosmos') ||
        lower.contains('space') ||
        lower.contains('nebula') ||
        lower.contains('galaxy') ||
        lower.contains('planet')) {
      return 'Astrophile';
    }
    return 'Featured';
  }

  static String _normalizeCategoryLabel(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return 'Featured';
    return '${trimmed[0].toUpperCase()}${trimmed.length > 1 ? trimmed.substring(1) : ''}';
  }

  static String _unescapeXml(String raw) {
    return raw
        .replaceAll('&amp;', '&')
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&quot;', '"')
        .replaceAll('&apos;', "'");
  }
}
