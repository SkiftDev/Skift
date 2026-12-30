import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

/// Metadata for a cached audio file stored on disk for instant / offline playback.
class CachedAudioEntry {
  const CachedAudioEntry({
    required this.trackId,
    required this.filePath,
    required this.sourceLabel,
    required this.sizeBytes,
    this.durationSec = 0,
  });

  final String trackId;
  final String filePath;
  final String sourceLabel;
  final int sizeBytes;
  final int durationSec;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'trackId': trackId,
        'filePath': filePath,
        'sourceLabel': sourceLabel,
        'sizeBytes': sizeBytes,
        'durationSec': durationSec,
      };

  static CachedAudioEntry? fromJson(Map<String, dynamic> json) {
    final trackId = (json['trackId'] ?? '').toString().trim();
    final filePath = (json['filePath'] ?? '').toString().trim();
    if (trackId.isEmpty || filePath.isEmpty) return null;
    final sizeRaw = json['sizeBytes'];
    final durRaw = json['durationSec'];
    return CachedAudioEntry(
      trackId: trackId,
      filePath: filePath,
      sourceLabel: (json['sourceLabel'] ?? 'CACHED').toString(),
      sizeBytes: sizeRaw is num ? sizeRaw.toInt() : 0,
      durationSec: durRaw is num ? durRaw.toInt() : 0,
    );
  }
}

class _InFlightDownload {
  _InFlightDownload({
    required this.trackId,
    required this.slot,
    required this.token,
    required this.future,
  });

  final String trackId;
  final String slot;
  final CancelToken token;
  final Future<CachedAudioEntry?> future;
}

/// Persistent, bounded on-device LRU audio disk cache for both the actively
/// playing track (zero repeat re-downloads & offline repeat) and upcoming queue
/// tracks (instant transitions, Crossfade, and Automix DJ on slow networks).
///
/// Key guarantees:
/// - Atomic writes (`.part` -> final file) with persistent `index.json` so
///   cached songs survive across player recreations and app restarts.
/// - Independent concurrent slots (`current` and `next`) with in-flight
///   deduplication so caching the current song and pre-caching the next song
///   never cancel or restart each other.
/// - Range-chunked downloading for `googlevideo.com` URLs (avoiding YouTube's
///   single-stream throttle) with automatic fallback to standard download +
///   transient retry.
/// - Protects active / prepared tracks from LRU eviction so ExoPlayer never
///   loses a file it is currently decoding.
class NextTrackAudioCache {
  NextTrackAudioCache({
    Dio? dio,
    Future<Directory> Function()? cacheDirProvider,
    int maxEntries = 20,
    int maxTotalBytes = 250 * 1024 * 1024,
  })  : _dio = dio ??
            Dio(
              BaseOptions(
                connectTimeout: const Duration(seconds: 12),
                receiveTimeout: const Duration(seconds: 120),
                followRedirects: true,
                validateStatus: (s) => s != null && s < 500,
              ),
            ),
        _cacheDirProvider = cacheDirProvider,
        _maxEntries = maxEntries.clamp(1, 64),
        _maxTotalBytes = maxTotalBytes;

  static const int _minValidBytes = 8 * 1024; // Reject empty/HTML error pages
  static const int _maxSingleFileBytes =
      120 * 1024 * 1024; // 120 MB cap (supports 24-bit/96kHz+ Hi-Res FLAC)
  static const int _ytRangeChunkBytes = 1536 * 1024; // 1.5 MB per Range chunk
  static const String _indexFileName = 'index.json';

  final Dio _dio;
  final Future<Directory> Function()? _cacheDirProvider;
  final int _maxEntries;
  final int _maxTotalBytes;

  Directory? _dir;
  bool _hydrated = false;
  Future<void>? _hydrateFuture;
  final Map<String, CachedAudioEntry> _entries = <String, CachedAudioEntry>{};
  final Map<String, _InFlightDownload> _inFlightByTrackId =
      <String, _InFlightDownload>{};
  final Set<String> _protectedTrackIds = <String>{};

  bool get isSupported => !kIsWeb;

  /// Marks a single protected track key (backwards-compatible helper).
  void setProtectedTrackId(String? trackId) {
    _protectedTrackIds.clear();
    if (trackId != null && trackId.isNotEmpty) {
      _protectedTrackIds.add(trackId);
    }
  }

  /// Marks multiple track keys (e.g. currently playing + prepared/crossfading)
  /// so LRU eviction never deletes any file ExoPlayer is actively reading.
  void setProtectedTrackIds(Iterable<String> trackIds) {
    _protectedTrackIds
      ..clear()
      ..addAll(trackIds.where((id) => id.isNotEmpty));
  }

  /// Returns whether a download is currently running for [trackId].
  bool isDownloading(String trackId) =>
      _inFlightByTrackId.containsKey(trackId);

  /// Hydrates previously cached files from `<cacheDir>/index.json` once and
  /// cleans up any orphaned `.part` files left by an earlier crash/kill.
  Future<void> ensureHydrated() {
    if (!isSupported || _hydrated) return Future<void>.value();
    return _hydrateFuture ??= _hydrateFromDisk();
  }

  Future<void> _hydrateFromDisk() async {
    try {
      final dir = await _ensureDir();
      if (dir == null) {
        _hydrated = true;
        return;
      }

      // Clean orphaned `.part` files from interrupted earlier sessions.
      try {
        await for (final entity in dir.list()) {
          if (entity is File && entity.path.endsWith('.part')) {
            await _deleteQuietly(entity.path);
          }
        }
      } catch (_) {}

      final indexFile =
          File('${dir.path}${Platform.pathSeparator}$_indexFileName');
      if (await indexFile.exists()) {
        try {
          final raw = await indexFile.readAsString();
          final decoded = jsonDecode(raw);
          if (decoded is List) {
            for (final item in decoded) {
              if (item is Map<String, dynamic>) {
                final entry = CachedAudioEntry.fromJson(item);
                if (entry == null) continue;
                final f = File(entry.filePath);
                if (!f.existsSync()) continue;
                final len = f.lengthSync();
                if (len < _minValidBytes || len > _maxSingleFileBytes) {
                  await _deleteQuietly(entry.filePath);
                  continue;
                }
                _entries.putIfAbsent(
                  entry.trackId,
                  () => CachedAudioEntry(
                    trackId: entry.trackId,
                    filePath: entry.filePath,
                    sourceLabel: entry.sourceLabel,
                    sizeBytes: len,
                    durationSec: entry.durationSec,
                  ),
                );
              }
            }
          }
        } catch (_) {}
      }

      _hydrated = true;
      if (_entries.isNotEmpty) {
        await _evictIfNeeded(keepTrackId: '');
        await _persistIndex();
      }
    } catch (_) {
      _hydrated = true;
    } finally {
      _hydrateFuture = null;
    }
  }

  Future<Directory?> _ensureDir() async {
    if (!isSupported) return null;
    if (_dir != null && await _dir!.exists()) return _dir;
    try {
      final root = _cacheDirProvider != null
          ? await _cacheDirProvider()
          : await getTemporaryDirectory();
      final cacheDir = Directory(
        '${root.path}${Platform.pathSeparator}skift_next_audio_cache',
      );
      if (!await cacheDir.exists()) {
        await cacheDir.create(recursive: true);
      }
      _dir = cacheDir;
      return cacheDir;
    } catch (_) {
      return null;
    }
  }

  Future<void> _persistIndex() async {
    final dir = _dir;
    if (dir == null) return;
    try {
      final indexFile =
          File('${dir.path}${Platform.pathSeparator}$_indexFileName');
      final tmpFile = File('${indexFile.path}.tmp');
      final payload =
          jsonEncode(_entries.values.map((e) => e.toJson()).toList());
      await tmpFile.writeAsString(payload, flush: true);
      if (await indexFile.exists()) {
        await indexFile.delete();
      }
      await tmpFile.rename(indexFile.path);
    } catch (_) {}
  }

  /// Returns a validated on-disk cached file for [trackId], or `null` if absent
  /// or evicted.
  CachedAudioEntry? getCachedEntry(String trackId) {
    if (!isSupported || trackId.isEmpty) return null;
    final entry = _entries[trackId];
    if (entry == null) return null;
    final file = File(entry.filePath);
    if (!file.existsSync()) {
      _entries.remove(trackId);
      return null;
    }
    try {
      if (file.lengthSync() < _minValidBytes) {
        _entries.remove(trackId);
        return null;
      }
    } catch (_) {
      _entries.remove(trackId);
      return null;
    }
    // Touch LRU order
    _entries.remove(trackId);
    _entries[trackId] = entry;
    return entry;
  }

  /// Offline fallback lookup: returns any valid cached file whose key starts
  /// with [prefix] (e.g. `'${track.id}__'`), preferring the most recently used.
  CachedAudioEntry? getAnyCachedEntryForPrefix(String prefix) {
    if (!isSupported || prefix.isEmpty) return null;
    final keys = _entries.keys.toList(growable: false);
    for (var i = keys.length - 1; i >= 0; i--) {
      final k = keys[i];
      if (k.startsWith(prefix)) {
        final hit = getCachedEntry(k);
        if (hit != null) return hit;
      }
    }
    return null;
  }

  /// Cancels running background downloads. When [slot] is specified (e.g.
  /// `'next'` or `'current'`), only downloads in that slot are cancelled so
  /// caching the current track never gets killed by next-track queue changes.
  void cancelInFlight({String? slot}) {
    final toRemove = <String>[];
    for (final entry in _inFlightByTrackId.entries) {
      if (slot == null || entry.value.slot == slot) {
        if (!entry.value.token.isCancelled) {
          entry.value.token.cancel('Superseded by newer playback queue');
        }
        toRemove.add(entry.key);
      }
    }
    for (final k in toRemove) {
      _inFlightByTrackId.remove(k);
    }
  }

  /// Downloads a progressive audio URL to disk for [trackId]. Returns the
  /// validated [CachedAudioEntry] on success, or `null` if cancelled/failed.
  ///
  /// If [trackId] is already downloading in any slot, awaits the existing
  /// in-flight download instead of cancelling and restarting from 0%.
  Future<CachedAudioEntry?> cacheProgressiveStream({
    required String trackId,
    required String url,
    required Map<String, String> headers,
    required String mimeType,
    required String sourceLabel,
    int durationSec = 0,
    int contentLengthHint = 0,
    String slot = 'next',
  }) {
    if (!isSupported || trackId.isEmpty || url.isEmpty) {
      return Future<CachedAudioEntry?>.value(null);
    }

    // Never download HLS/DASH manifests as raw progressive audio files.
    final lowUrl = url.toLowerCase();
    final lowMime = mimeType.toLowerCase();
    if (lowUrl.contains('.m3u8') ||
        lowMime.contains('mpegurl') ||
        lowUrl.contains('.mpd') ||
        lowMime.contains('dash+xml')) {
      return Future<CachedAudioEntry?>.value(null);
    }

    // Fast synchronous hit when already hydrated and cached on disk.
    final fastHit = getCachedEntry(trackId);
    if (fastHit != null) return Future<CachedAudioEntry?>.value(fastHit);

    // Synchronous deduplication BEFORE any `await`: if this exact trackId is
    // already downloading in any slot, share its Future immediately so two
    // overlapping calls never fire duplicate HTTP requests.
    final running = _inFlightByTrackId[trackId];
    if (running != null && !running.token.isCancelled) {
      return running.future;
    }

    // Cancel any previous download occupying the SAME slot for a different track.
    final staleKeys = <String>[];
    for (final e in _inFlightByTrackId.entries) {
      if (e.value.slot == slot && e.key != trackId) {
        if (!e.value.token.isCancelled) {
          e.value.token.cancel('Superseded by newer track in slot "$slot"');
        }
        staleKeys.add(e.key);
      }
    }
    for (final k in staleKeys) {
      _inFlightByTrackId.remove(k);
    }

    final token = CancelToken();
    late final _InFlightDownload record;
    final future = () async {
      try {
        await ensureHydrated();
        if (token.isCancelled) return null;
        final existing = getCachedEntry(trackId);
        if (existing != null) return existing;
        final dir = await _ensureDir();
        if (dir == null || token.isCancelled) return null;
        return await _runDownloadWithRetry(
          dir: dir,
          trackId: trackId,
          url: url,
          headers: headers,
          mimeType: mimeType,
          sourceLabel: sourceLabel,
          durationSec: durationSec,
          contentLengthHint: contentLengthHint,
          token: token,
        );
      } finally {
        if (identical(_inFlightByTrackId[trackId], record)) {
          _inFlightByTrackId.remove(trackId);
        }
      }
    }();

    record = _InFlightDownload(
      trackId: trackId,
      slot: slot,
      token: token,
      future: future,
    );
    _inFlightByTrackId[trackId] = record;
    return future;
  }

  Future<CachedAudioEntry?> _runDownloadWithRetry({
    required Directory dir,
    required String trackId,
    required String url,
    required Map<String, String> headers,
    required String mimeType,
    required String sourceLabel,
    required int durationSec,
    required int contentLengthHint,
    required CancelToken token,
  }) async {
    final safeKey = _safeFileKey(trackId);
    final ext = _extensionFor(url: url, mimeType: mimeType);
    final finalPath = '${dir.path}${Platform.pathSeparator}$safeKey.$ext';
    final partPath = '$finalPath.part';

    final host = Uri.tryParse(url)?.host.toLowerCase() ?? '';
    final isGoogleVideo = host.contains('googlevideo.com');

    for (var attempt = 0; attempt < 2; attempt++) {
      if (token.isCancelled) return null;
      if (attempt > 0) {
        await Future<void>.delayed(const Duration(milliseconds: 350));
        if (token.isCancelled) return null;
      }

      try {
        final partFile = File(partPath);
        if (await partFile.exists()) {
          await partFile.delete();
        }

        var ok = false;
        if (isGoogleVideo) {
          ok = await _downloadRangeChunked(
            url: url,
            partPath: partPath,
            headers: headers,
            contentLengthHint: contentLengthHint,
            token: token,
          );
        }

        if (!ok && !token.isCancelled) {
          if (await partFile.exists()) {
            await partFile.delete();
          }
          ok = await _downloadSingleRequest(
            url: url,
            partPath: partPath,
            headers: headers,
            token: token,
          );
        }

        if (!ok || token.isCancelled) {
          await _deleteQuietly(partPath);
          if (token.isCancelled) return null;
          continue;
        }

        if (!await partFile.exists()) continue;
        final size = await partFile.length();
        if (size < _minValidBytes || size > _maxSingleFileBytes) {
          await _deleteQuietly(partPath);
          return null;
        }

        final targetFile = File(finalPath);
        if (await targetFile.exists()) {
          await targetFile.delete();
        }
        await partFile.rename(finalPath);

        final entry = CachedAudioEntry(
          trackId: trackId,
          filePath: finalPath,
          sourceLabel: sourceLabel,
          sizeBytes: size,
          durationSec: durationSec,
        );
        _entries.remove(trackId);
        _entries[trackId] = entry;

        await _evictIfNeeded(keepTrackId: trackId);
        await _persistIndex();
        return entry;
      } catch (_) {
        await _deleteQuietly(partPath);
        if (token.isCancelled) return null;
      }
    }
    return null;
  }

  /// Downloads a `googlevideo.com` progressive stream in 1.5 MB HTTP Range
  /// chunks to bypass YouTube's single-GET bandwidth throttling.
  /// Returns `false` if the server does not support 206 Partial Content so the
  /// caller seamlessly falls back to a standard single GET download.
  Future<bool> _downloadRangeChunked({
    required String url,
    required String partPath,
    required Map<String, String> headers,
    required int contentLengthHint,
    required CancelToken token,
  }) async {
    IOSink? sink;
    var sinkClosed = false;
    try {
      final file = File(partPath);
      final activeSink = file.openWrite(mode: FileMode.writeOnly);
      sink = activeSink;

      var offset = 0;
      var totalBytes = contentLengthHint > 0 ? contentLengthHint : -1;
      if (totalBytes > _maxSingleFileBytes) return false;

      while (!token.isCancelled) {
        final end = totalBytes > 0
            ? math.min(offset + _ytRangeChunkBytes - 1, totalBytes - 1)
            : offset + _ytRangeChunkBytes - 1;
        if (end < offset) break;

        final chunkHeaders = <String, dynamic>{
          ...headers,
          'Range': 'bytes=$offset-$end',
        };

        Response<List<int>>? resp;
        for (var retry = 0; retry < 2; retry++) {
          if (token.isCancelled) return false;
          try {
            resp = await _dio.get<List<int>>(
              url,
              cancelToken: token,
              options: Options(
                headers: chunkHeaders,
                responseType: ResponseType.bytes,
              ),
            );
            break;
          } catch (_) {
            if (token.isCancelled || retry == 1) return false;
            await Future<void>.delayed(const Duration(milliseconds: 250));
          }
        }
        if (resp == null || token.isCancelled) return false;

        final status = resp.statusCode ?? 0;
        final ct =
            (resp.headers.value(Headers.contentTypeHeader) ?? '').toLowerCase();
        if (ct.contains('text/html') || ct.contains('application/json')) {
          return false;
        }
        if (status == 200 && offset == 0) {
          // Server ignored Range and returned the full payload in one shot.
          final bytes = resp.data ?? const <int>[];
          if (bytes.length < _minValidBytes ||
              bytes.length > _maxSingleFileBytes) {
            return false;
          }
          activeSink.add(bytes);
          await activeSink.flush();
          await activeSink.close();
          sinkClosed = true;
          return true;
        }
        if (status != 206) {
          return false;
        }

        final contentRange = resp.headers.value('content-range') ?? '';
        final parsedTotal = _parseTotalFromContentRange(contentRange);
        if (parsedTotal > 0) {
          totalBytes = parsedTotal;
          if (totalBytes > _maxSingleFileBytes) return false;
        }

        final bytes = resp.data ?? const <int>[];
        if (bytes.isEmpty) break;
        activeSink.add(bytes);
        offset += bytes.length;

        if (offset > _maxSingleFileBytes) return false;
        if (totalBytes > 0 && offset >= totalBytes) break;
        if (bytes.length < (end - (offset - bytes.length) + 1) &&
            totalBytes <= 0) {
          break;
        }
      }

      await activeSink.flush();
      await activeSink.close();
      sinkClosed = true;

      if (token.isCancelled) return false;
      if (totalBytes > 0 && offset < totalBytes) return false;
      return offset >= _minValidBytes;
    } catch (_) {
      return false;
    } finally {
      if (!sinkClosed) {
        try {
          await sink?.close();
        } catch (_) {}
      }
    }
  }

  Future<bool> _downloadSingleRequest({
    required String url,
    required String partPath,
    required Map<String, String> headers,
    required CancelToken token,
  }) async {
    final response = await _dio.download(
      url,
      partPath,
      cancelToken: token,
      deleteOnError: true,
      options: Options(
        headers: headers.isEmpty ? null : headers,
        responseType: ResponseType.stream,
      ),
      onReceiveProgress: (received, total) {
        if (received > _maxSingleFileBytes ||
            (total > 0 && total > _maxSingleFileBytes)) {
          if (!token.isCancelled) {
            token.cancel('Audio file exceeds cache size limit');
          }
        }
      },
    );

    if (token.isCancelled) return false;

    final status = response.statusCode ?? 0;
    final respContentType =
        (response.headers.value(Headers.contentTypeHeader) ?? '').toLowerCase();
    if (status < 200 ||
        status >= 300 ||
        respContentType.contains('text/html') ||
        respContentType.contains('application/json')) {
      return false;
    }
    return true;
  }

  Future<void> _evictIfNeeded({required String keepTrackId}) async {
    int totalBytes() =>
        _entries.values.fold<int>(0, (acc, e) => acc + e.sizeBytes);

    while (_entries.length > _maxEntries ||
        (_entries.length > 1 && totalBytes() > _maxTotalBytes)) {
      final oldestKey = _entries.keys.firstWhere(
        (k) => k != keepTrackId && !_protectedTrackIds.contains(k),
        orElse: () => '',
      );
      if (oldestKey.isEmpty) break;
      final removed = _entries.remove(oldestKey);
      if (removed != null) {
        await _deleteQuietly(removed.filePath);
      }
    }
  }

  /// Explicit cache wipe (e.g. from Settings -> Clear Cache).
  Future<void> clearAll() async {
    cancelInFlight();
    final paths = _entries.values.map((e) => e.filePath).toList();
    _entries.clear();
    for (final p in paths) {
      await _deleteQuietly(p);
    }
    final dir = _dir;
    if (dir != null) {
      await _deleteQuietly('${dir.path}${Platform.pathSeparator}$_indexFileName');
    }
  }

  /// Cancels active background downloads without wiping already-cached audio
  /// files on disk so songs remain available offline across restarts.
  Future<void> dispose() async {
    cancelInFlight();
    await _persistIndex();
  }

  static int _parseTotalFromContentRange(String header) {
    final slash = header.lastIndexOf('/');
    if (slash < 0 || slash + 1 >= header.length) return -1;
    return int.tryParse(header.substring(slash + 1).trim()) ?? -1;
  }

  static Future<void> _deleteQuietly(String path) async {
    try {
      final f = File(path);
      if (await f.exists()) {
        await f.delete();
      }
    } catch (_) {}
  }

  static String _safeFileKey(String trackId) {
    final cleaned = trackId.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_');
    return cleaned.length > 64 ? cleaned.substring(0, 64) : cleaned;
  }

  static String _extensionFor({
    required String url,
    required String mimeType,
  }) {
    final lowMime = mimeType.toLowerCase();
    if (lowMime.contains('webm') || lowMime.contains('opus')) return 'webm';
    if (lowMime.contains('mp4') || lowMime.contains('m4a')) return 'm4a';
    if (lowMime.contains('mpeg') || lowMime.contains('mp3')) return 'mp3';
    if (lowMime.contains('flac')) return 'flac';
    if (lowMime.contains('ogg')) return 'ogg';
    final path = Uri.tryParse(url)?.path.toLowerCase() ?? '';
    if (path.endsWith('.mp3')) return 'mp3';
    if (path.endsWith('.webm')) return 'webm';
    if (path.endsWith('.flac')) return 'flac';
    if (path.endsWith('.ogg')) return 'ogg';
    return 'm4a';
  }
}
