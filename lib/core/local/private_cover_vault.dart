import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import '../models/media_track.dart';
import '../network/direct_ytmusic_client.dart';
import 'local_track_parser.dart';

class CoverVaultResult {
  const CoverVaultResult({
    required this.localPath,
    required this.source,
    this.matchedTitle = '',
    this.matchedArtist = '',
    this.score = 0,
  });

  final String localPath;
  final String source;
  final String matchedTitle;
  final String matchedArtist;
  final double score;
}

/// Private on-device cover art vault mirroring Skift Web `cover-vault.js` and
/// `includes/cover_art.php`:
///
/// 1. Stores every cover strictly inside app-private storage
///    (`<ApplicationSupportDirectory>/private_cover_vault/`) with a `.nomedia`
///    guard so phone gallery/photo apps never index downloaded covers.
/// 2. Resolution order per local track:
///    - Private disk cache hit (instant, offline-safe)
///    - Embedded audio cover extraction (ID3v2 APIC/PIC, FLAC PICTURE, MP4 covr)
///    - Wave 1 parallel online lookup: iTunes Search (600px) + Deezer Track Search
///    - Wave 2 fallback: Deezer Structured + Deezer Album + YouTube Music search
/// 3. Caches confirmed misses for 30 minutes (`_missTtlMs`), NEVER caching
///    offline/timeout/rate-limit errors so covers auto-heal once online.
class PrivateCoverVault {
  PrivateCoverVault({
    DirectYtMusicClient? ytMusicClient,
    Dio? dio,
    Future<Directory> Function()? vaultRootOverride,
    bool Function()? isOfflineMode,
  })  : _ytMusicClient = ytMusicClient,
        _vaultRootOverride = vaultRootOverride,
        _isOfflineMode = isOfflineMode,
        _dio = dio ??
            Dio(
              BaseOptions(
                connectTimeout: const Duration(seconds: 7),
                receiveTimeout: const Duration(seconds: 10),
                headers: const <String, String>{
                  'User-Agent': 'Skift-Studio/2.5 (+https://larrbi.freedev.app)',
                  'Accept': 'application/json',
                },
              ),
            );

  static const int _missTtlMs = 30 * 60 * 1000; // 30 minutes (cover_art.php)
  static const int _maxCoverBytes = 4 * 1024 * 1024; // 4 MB safety guard
  static const int _maxHeaderReadBytes = 3 * 1024 * 1024; // 3 MB embedded art cap

  final DirectYtMusicClient? _ytMusicClient;
  final Dio _dio;
  final Future<Directory> Function()? _vaultRootOverride;
  final bool Function()? _isOfflineMode;

  Directory? _vaultDir;
  Map<String, dynamic> _index = <String, dynamic>{};
  bool _indexLoaded = false;

  Future<Directory> _ensureVaultDir() async {
    if (_vaultDir != null && await _vaultDir!.exists()) {
      return _vaultDir!;
    }
    final root = _vaultRootOverride != null
        ? await _vaultRootOverride()
        : await getApplicationSupportDirectory();
    final dir = Directory('${root.path}${Platform.pathSeparator}private_cover_vault');
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    // Keep Android MediaStore / gallery apps from indexing private cover files.
    final nomedia = File('${dir.path}${Platform.pathSeparator}.nomedia');
    if (!await nomedia.exists()) {
      try {
        await nomedia.writeAsString('');
      } catch (_) {}
    }
    _vaultDir = dir;
    return dir;
  }

  Future<void> _ensureIndexLoaded() async {
    if (_indexLoaded || kIsWeb) return;
    _indexLoaded = true;
    try {
      final dir = await _ensureVaultDir();
      final idxFile = File('${dir.path}${Platform.pathSeparator}vault_index_v1.json');
      if (await idxFile.exists()) {
        final raw = await idxFile.readAsString();
        final decoded = jsonDecode(raw);
        if (decoded is Map<String, dynamic>) {
          _index = decoded;
        }
      }
    } catch (_) {
      _index = <String, dynamic>{};
    }
  }

  Future<void> _saveIndex() async {
    if (kIsWeb) return;
    try {
      final dir = await _ensureVaultDir();
      final idxFile = File('${dir.path}${Platform.pathSeparator}vault_index_v1.json');
      final tmp = File('${idxFile.path}.tmp');
      await tmp.writeAsString(jsonEncode(_index));
      await tmp.rename(idxFile.path);
    } catch (_) {}
  }

  String _trackKeyFor(MediaTrack track) {
    final parts = cleanCoverQueryParts(track.title, track.artist);
    if (parts.normKey != '|') {
      return stableVaultHash('meta:${parts.normKey}');
    }
    return stableVaultHash('file:${track.localFilePath.toLowerCase()}');
  }

  String _customKeyFor(MediaTrack track) =>
      stableVaultHash('custom:${track.id}');

  /// Fast local-only lookup for an already privately saved cover file.
  Future<String?> getCachedPrivateCoverPath(MediaTrack track) async {
    if (kIsWeb) return null;
    await _ensureIndexLoaded();
    // 0. User-picked custom cover always takes precedence.
    final customEntry = _index[_customKeyFor(track)];
    if (customEntry is Map<String, dynamic>) {
      final path = (customEntry['path'] ?? '').toString();
      if (path.isNotEmpty && await File(path).exists()) {
        return path;
      }
    }
    final key = _trackKeyFor(track);
    final entry = _index[key];
    if (entry is Map<String, dynamic>) {
      final path = (entry['path'] ?? '').toString();
      if (path.isNotEmpty && await File(path).exists()) {
        return path;
      }
    }
    // Also check file-path key (for embedded artwork tied to a specific file)
    final fileKey = stableVaultHash('file:${track.localFilePath.toLowerCase()}');
    final fileEntry = _index[fileKey];
    if (fileEntry is Map<String, dynamic>) {
      final path = (fileEntry['path'] ?? '').toString();
      if (path.isNotEmpty && await File(path).exists()) {
        return path;
      }
    }
    return null;
  }

  /// Returns the recorded provenance source (`custom`, `embedded`, `itunes`,
  /// `deezer`, `ytmusic`, or `''`) for a track's cached cover if present.
  Future<String> getCachedCoverSource(MediaTrack track) async {
    if (kIsWeb) return '';
    await _ensureIndexLoaded();
    for (final k in <String>[
      _customKeyFor(track),
      _trackKeyFor(track),
      stableVaultHash('file:${track.localFilePath.toLowerCase()}'),
    ]) {
      final entry = _index[k];
      if (entry is Map<String, dynamic>) {
        final path = (entry['path'] ?? '').toString();
        if (path.isNotEmpty && await File(path).exists()) {
          return (entry['source'] ?? '').toString();
        }
      }
    }
    return '';
  }

  /// Imports a user-selected image file into the private cover vault for
  /// [track], validating file size and raster image magic bytes.
  Future<CoverVaultResult?> saveCustomCoverFromFile(
    MediaTrack track,
    String imageFilePath,
  ) async {
    if (kIsWeb || imageFilePath.trim().isEmpty) return null;
    await _ensureIndexLoaded();
    try {
      final sourceFile = File(imageFilePath.trim());
      if (!await sourceFile.exists()) return null;
      final len = await sourceFile.length();
      if (len < 128 || len > _maxCoverBytes) return null;
      final bytes = await sourceFile.readAsBytes();
      final ext = detectImageExtension(bytes);
      if (ext == null) return null;

      final customKey = _customKeyFor(track);
      final savedPath = await _writePrivateCoverBytes(customKey, bytes, ext);
      if (savedPath == null) return null;

      _index[customKey] = <String, dynamic>{
        'path': savedPath,
        'source': 'custom',
        'ts': DateTime.now().millisecondsSinceEpoch,
      };
      await _saveIndex();
      return CoverVaultResult(localPath: savedPath, source: 'custom');
    } catch (_) {
      return null;
    }
  }

  /// Stores raw image [bytes] received via direct Wi-Fi transfer into the
  /// private cover vault for [track], validating size and raster magic bytes.
  Future<CoverVaultResult?> saveTransferredCoverBytes(
    MediaTrack track,
    Uint8List bytes,
  ) async {
    if (kIsWeb || bytes.length < 128 || bytes.length > _maxCoverBytes) {
      return null;
    }
    await _ensureIndexLoaded();
    try {
      final ext = detectImageExtension(bytes);
      if (ext == null) return null;

      final key = _trackKeyFor(track);
      final savedPath = await _writePrivateCoverBytes(key, bytes, ext);
      if (savedPath == null) return null;

      _index[key] = <String, dynamic>{
        'path': savedPath,
        'source': 'wifi_transfer',
        'ts': DateTime.now().millisecondsSinceEpoch,
      };
      await _saveIndex();
      return CoverVaultResult(localPath: savedPath, source: 'wifi_transfer');
    } catch (_) {
      return null;
    }
  }

  /// Clears any user-picked custom cover override for [track].
  Future<void> clearCustomCover(MediaTrack track) async {
    if (kIsWeb) return;
    await _ensureIndexLoaded();
    final customKey = _customKeyFor(track);
    final existing = _index.remove(customKey);
    if (existing is Map<String, dynamic>) {
      final path = (existing['path'] ?? '').toString();
      if (path.isNotEmpty) {
        try {
          final f = File(path);
          if (await f.exists()) await f.delete();
        } catch (_) {}
      }
    }
    await _saveIndex();
  }

  /// Resolves and privately saves cover artwork for a local track.
  Future<CoverVaultResult?> resolveAndCacheCover(
    MediaTrack track, {
    bool forceRefresh = false,
  }) async {
    if (kIsWeb) return null;
    await _ensureIndexLoaded();

    final key = _trackKeyFor(track);
    final fileKey = stableVaultHash('file:${track.localFilePath.toLowerCase()}');

    // 0. Check existing private cached cover
    if (!forceRefresh) {
      final cachedPath = await getCachedPrivateCoverPath(track);
      if (cachedPath != null) {
        final source = await getCachedCoverSource(track);
        return CoverVaultResult(
          localPath: cachedPath,
          source: source.isNotEmpty ? source : 'cache',
        );
      }

      // Respect 30-minute confirmed-miss cooldown
      final entry = _index[key];
      if (entry is Map<String, dynamic> && entry['miss'] == true) {
        final ts = (entry['ts'] is int) ? entry['ts'] as int : 0;
        if (DateTime.now().millisecondsSinceEpoch - ts < _missTtlMs) {
          return null;
        }
      }
    } else {
      // Explicit refresh clears a previous custom override so fresh lookup wins.
      await clearCustomCover(track);
    }

    // 1. Try embedded artwork directly from the local audio file header
    if (track.localFilePath.isNotEmpty) {
      final embedded = await _extractAndSaveEmbeddedCover(
        track.localFilePath,
        fileKey,
      );
      if (embedded != null) {
        _index[fileKey] = <String, dynamic>{
          'path': embedded.localPath,
          'source': 'embedded',
          'ts': DateTime.now().millisecondsSinceEpoch,
        };
        _index[key] = _index[fileKey];
        await _saveIndex();
        return embedded;
      }
    }

    // 2. Auto-download from multi-source cover catalogs (iTunes -> Deezer -> YTM)
    if (_isOfflineMode?.call() ?? false) {
      return null;
    }
    final meta = cleanCoverQueryParts(track.title, track.artist);
    if (meta.songCore.isEmpty) return null;

    final lookup = await _searchOnlineBestCover(meta);
    if (lookup.networkUnavailable) {
      // Never cache offline / rate-limit errors as misses.
      return null;
    }

    final best = lookup.hit;
    if (best == null || best.url.isEmpty) {
      _index[key] = <String, dynamic>{
        'miss': true,
        'ts': DateTime.now().millisecondsSinceEpoch,
      };
      await _saveIndex();
      return null;
    }

    final savedPath = await _downloadAndSavePrivately(best.url, key);
    if (savedPath == null) return null;

    _index[key] = <String, dynamic>{
      'path': savedPath,
      'source': best.source,
      'matchedTitle': best.matchedTitle,
      'matchedArtist': best.matchedArtist,
      'score': best.score,
      'ts': DateTime.now().millisecondsSinceEpoch,
    };
    await _saveIndex();

    return CoverVaultResult(
      localPath: savedPath,
      source: best.source,
      matchedTitle: best.matchedTitle,
      matchedArtist: best.matchedArtist,
      score: best.score,
    );
  }

  Future<CoverVaultResult?> _extractAndSaveEmbeddedCover(
    String audioPath,
    String fileKey,
  ) async {
    try {
      final file = File(audioPath);
      if (!await file.exists()) return null;
      final fileLen = await file.length();
      if (fileLen < 32) return null;

      final raf = await file.open();
      try {
        final peek = await raf.read(10);
        var readLen = 256 * 1024; // 256 KB default header read
        final id3Len = declaredId3v2Size(peek);
        if (id3Len != null && id3Len > readLen) {
          readLen = id3Len.clamp(256 * 1024, _maxHeaderReadBytes);
        }
        readLen = readLen.clamp(32, fileLen);
        await raf.setPosition(0);
        final headerBytes = await raf.read(readLen);
        final parsed = extractEmbeddedAudioMetadata(headerBytes);
        if (!parsed.hasCover) return null;

        final savedPath = await _writePrivateCoverBytes(
          fileKey,
          parsed.coverBytes!,
          parsed.coverExt!,
        );
        if (savedPath == null) return null;
        return CoverVaultResult(localPath: savedPath, source: 'embedded');
      } finally {
        await raf.close();
      }
    } catch (_) {
      return null;
    }
  }

  Future<_OnlineLookupResult> _searchOnlineBestCover(
    CoverQueryParts meta,
  ) async {
    var anyResponseOk = false;
    var anyRateLimited = false;
    CoverCandidateHit? best;

    void consider(CoverCandidateHit? candidate) {
      if (candidate == null) return;
      if (best == null || candidate.score > best!.score) {
        best = candidate;
      }
    }

    Future<Map<String, dynamic>?> fetchJson(String url) async {
      try {
        final resp = await _dio.get<dynamic>(
          url,
          options: Options(responseType: ResponseType.plain),
        );
        if (resp.statusCode == 429) {
          anyRateLimited = true;
          return null;
        }
        if (resp.statusCode != null &&
            resp.statusCode! >= 200 &&
            resp.statusCode! < 300) {
          anyResponseOk = true;
          final raw = resp.data?.toString() ?? '';
          if (raw.isEmpty) return null;
          final decoded = jsonDecode(raw);
          return decoded is Map<String, dynamic> ? decoded : null;
        }
      } on DioException catch (e) {
        if (e.response?.statusCode == 429) {
          anyRateLimited = true;
        }
      } catch (_) {}
      return null;
    }

    // Wave 1: iTunes + Deezer Track Search in parallel (+ fallback query if distinct)
    final qEnc = Uri.encodeQueryComponent(meta.query);
    final fbEnc = Uri.encodeQueryComponent(meta.fallbackQuery);
    final hasDistinctFb = meta.fallbackQuery.isNotEmpty &&
        meta.fallbackQuery.toLowerCase() != meta.query.toLowerCase();

    final wave1Futures = <Future<Map<String, dynamic>?>>[
      fetchJson(
        'https://itunes.apple.com/search?term=$qEnc&media=music&entity=song&limit=10',
      ),
      fetchJson('https://api.deezer.com/search?q=$qEnc&limit=10'),
      if (hasDistinctFb)
        fetchJson(
          'https://itunes.apple.com/search?term=$fbEnc&media=music&entity=song&limit=10',
        ),
      if (hasDistinctFb)
        fetchJson('https://api.deezer.com/search?q=$fbEnc&limit=10'),
    ];

    final wave1 = await Future.wait(wave1Futures);
    if (wave1[0] != null) consider(pickBestItunesCover(meta, wave1[0]!));
    if (wave1[1] != null) consider(pickBestDeezerCover(meta, wave1[1]!));
    if (hasDistinctFb) {
      if (wave1[2] != null) consider(pickBestItunesCover(meta, wave1[2]!));
      if (wave1[3] != null) consider(pickBestDeezerCover(meta, wave1[3]!));
    }

    // Wave 2: Deezer structured artist/track + Deezer album search if still missing/weak
    if (best == null || best!.score < 58.0) {
      final wave2Futures = <Future<Map<String, dynamic>?>>[];
      if (meta.artistCore.isNotEmpty) {
        final structured = Uri.encodeQueryComponent(
          'artist:"${meta.artistCore}" track:"${meta.songCore}"',
        );
        wave2Futures.add(
          fetchJson('https://api.deezer.com/search?q=$structured&limit=10'),
        );
      } else {
        wave2Futures.add(Future.value(null));
      }
      wave2Futures.add(
        fetchJson('https://api.deezer.com/search/album?q=$qEnc&limit=6'),
      );

      final wave2 = await Future.wait(wave2Futures);
      if (wave2[0] != null) consider(pickBestDeezerCover(meta, wave2[0]!));
      if (wave2[1] != null) consider(pickBestDeezerAlbumCover(meta, wave2[1]!));
    }

    // Wave 3: Direct YouTube Music cover fallback if iTunes & Deezer missed
    if (best == null && _ytMusicClient != null && anyResponseOk) {
      try {
        final ytmResults = await _ytMusicClient.search(meta.query, limit: 5);
        for (final item in ytmResults) {
          if (item.artworkUrl.isEmpty) continue;
          final score = scoreCoverCandidate(
            meta: meta,
            candTitle: item.title,
            candArtist: item.artist,
            candAlbum: item.album,
          );
          if (score >= 38.0) {
            consider(
              CoverCandidateHit(
                url: item.artworkUrl,
                source: 'ytmusic',
                matchedTitle: item.title,
                matchedArtist: item.artist,
                score: double.parse(score.toStringAsFixed(1)),
              ),
            );
          }
        }
      } catch (_) {}
    }

    return _OnlineLookupResult(
      hit: best,
      networkUnavailable: (!anyResponseOk && best == null) || anyRateLimited,
    );
  }

  Future<String?> _downloadAndSavePrivately(String url, String key) async {
    try {
      final resp = await _dio.get<List<int>>(
        url,
        options: Options(
          responseType: ResponseType.bytes,
          receiveTimeout: const Duration(seconds: 10),
        ),
      );
      final rawBytes = resp.data;
      if (rawBytes == null ||
          rawBytes.length < 128 ||
          rawBytes.length > _maxCoverBytes) {
        return null;
      }
      final bytes = Uint8List.fromList(rawBytes);
      final ext = detectImageExtension(bytes);
      if (ext == null) return null;
      return await _writePrivateCoverBytes(key, bytes, ext);
    } catch (_) {
      return null;
    }
  }

  Future<String?> _writePrivateCoverBytes(
    String key,
    Uint8List bytes,
    String ext,
  ) async {
    try {
      final dir = await _ensureVaultDir();
      final target = File('${dir.path}${Platform.pathSeparator}$key.$ext');
      final tmp = File('${target.path}.tmp');
      await tmp.writeAsBytes(bytes, flush: true);
      await tmp.rename(target.path);
      return target.path;
    } catch (_) {
      return null;
    }
  }

  Future<void> clearPrivateCovers() async {
    if (kIsWeb) return;
    try {
      final dir = await _ensureVaultDir();
      if (await dir.exists()) {
        await for (final entity in dir.list()) {
          if (entity is File && !entity.path.endsWith('.nomedia')) {
            try {
              await entity.delete();
            } catch (_) {}
          }
        }
      }
      _index = <String, dynamic>{};
    } catch (_) {}
  }
}

class _OnlineLookupResult {
  const _OnlineLookupResult({
    required this.hit,
    required this.networkUnavailable,
  });

  final CoverCandidateHit? hit;
  final bool networkUnavailable;
}
