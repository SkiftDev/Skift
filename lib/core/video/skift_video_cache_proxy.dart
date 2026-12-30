import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import '../network/resolved_video_stream.dart';

/// Closed byte interval `[start, end]` (inclusive).
@immutable
class CachedByteRange {
  const CachedByteRange(this.start, this.end);

  final int start;
  final int end;

  int get length => end >= start ? (end - start + 1) : 0;

  Map<String, int> toJson() => <String, int>{'s': start, 'e': end};

  static CachedByteRange? tryFromJson(Object? raw) {
    if (raw is! Map) return null;
    final s = raw['s'];
    final e = raw['e'];
    if (s is int && e is int && s >= 0 && e >= s) {
      return CachedByteRange(s, e);
    }
    return null;
  }

  @override
  bool operator ==(Object other) =>
      other is CachedByteRange && other.start == start && other.end == end;

  @override
  int get hashCode => Object.hash(start, end);

  @override
  String toString() => '[$start..$end]';
}

/// Pure interval utilities for sparse disk range caching.
class ByteRangeSet {
  ByteRangeSet([Iterable<CachedByteRange> initial = const []]) {
    for (final r in initial) {
      add(r.start, r.end);
    }
  }

  final List<CachedByteRange> _ranges = <CachedByteRange>[];

  List<CachedByteRange> get ranges =>
      List<CachedByteRange>.unmodifiable(_ranges);

  int get totalCachedBytes {
    var sum = 0;
    for (final r in _ranges) {
      sum += r.length;
    }
    return sum;
  }

  void add(int start, int end) {
    if (start < 0 || end < start) return;
    _ranges.add(CachedByteRange(start, end));
    _ranges.sort((a, b) => a.start.compareTo(b.start));
    final merged = <CachedByteRange>[];
    for (final cur in _ranges) {
      if (merged.isEmpty || cur.start > merged.last.end + 1) {
        merged.add(cur);
      } else {
        final prev = merged.last;
        merged[merged.length - 1] = CachedByteRange(
          prev.start,
          math.max(prev.end, cur.end),
        );
      }
    }
    _ranges
      ..clear()
      ..addAll(merged);
  }

  void removeRange(int start, int end) {
    if (start < 0 || end < start || _ranges.isEmpty) return;
    final next = <CachedByteRange>[];
    for (final r in _ranges) {
      if (r.end < start || r.start > end) {
        next.add(r);
      } else {
        if (r.start < start) {
          next.add(CachedByteRange(r.start, start - 1));
        }
        if (r.end > end) {
          next.add(CachedByteRange(end + 1, r.end));
        }
      }
    }
    _ranges
      ..clear()
      ..addAll(next);
  }

  /// If [offset] lies inside a cached interval, returns the inclusive end of
  /// that contiguous cached run; otherwise returns `-1`.
  int contiguousCachedEndFrom(int offset) {
    for (final r in _ranges) {
      if (offset < r.start) return -1;
      if (offset >= r.start && offset <= r.end) return r.end;
    }
    return -1;
  }

  /// Returns the start offset of the first cached interval strictly after
  /// [offset], or `-1` if none exists.
  int nextCachedStartAfter(int offset) {
    for (final r in _ranges) {
      if (r.start > offset) return r.start;
    }
    return -1;
  }

  /// True when every byte in `[start, end]` is already cached.
  bool covers(int start, int end) {
    if (end < start) return true;
    final runEnd = contiguousCachedEndFrom(start);
    return runEnd >= end;
  }

  List<Map<String, int>> toJson() =>
      _ranges.map((r) => r.toJson()).toList(growable: false);
}

/// Complete cached video lookup result served directly from local disk with
/// zero upstream network requests.
@immutable
class CompleteCachedVideoHit {
  const CompleteCachedVideoHit({
    required this.videoId,
    required this.playableStream,
    required this.videoTitle,
    required this.isCounterpart,
  });

  final String videoId;
  final ResolvedVideoStream playableStream;
  final String videoTitle;
  final bool isCounterpart;
}

class _RegisteredVideoSource {
  _RegisteredVideoSource({
    required this.cacheKey,
    required this.videoId,
    required this.upstreamUrl,
    required this.headers,
    required this.mimeType,
    required this.entryDir,
    required this.metaFile,
    this.totalLength = 0,
    this.itag = 0,
    this.width = 0,
    this.height = 0,
    this.fps = 30,
    this.bitrate = 0,
    this.codec = 'AVC1',
    this.qualityLabel = '',
  });

  static const int blockSize = 256 * 1024;

  final String cacheKey;
  final String videoId;
  String upstreamUrl;
  Map<String, String> headers;
  String mimeType;
  final Directory entryDir;
  final File metaFile;
  int totalLength;
  int itag;
  int width;
  int height;
  int fps;
  int bitrate;
  String codec;
  String qualityLabel;
  final ByteRangeSet ranges = ByteRangeSet();
  Future<void> _writeChain = Future<void>.value();
  DateTime lastAccess = DateTime.now();

  bool get isComplete =>
      totalLength > 0 && ranges.covers(0, totalLength - 1);

  File blockFile(int blockIdx) =>
      File('${entryDir.path}${Platform.pathSeparator}b_$blockIdx.bin');

  Future<void> flushWrites() => _writeChain;

  /// Writes [bytes] at exact file [offset] using fixed 256 KB block files
  /// (`FileMode.write`), avoiding POSIX `O_APPEND` (`FileMode.append`) bugs
  /// on Android/iOS/Linux where `setPosition()` is ignored on writes.
  Future<void> writeBytes(int offset, Uint8List bytes) {
    if (bytes.isEmpty || offset < 0) return Future<void>.value();
    final completer = Completer<void>();
    _writeChain = _writeChain.then((_) async {
      try {
        if (!await entryDir.exists()) {
          await entryDir.create(recursive: true);
        }
        var remaining = bytes.length;
        var srcPos = 0;
        var filePos = offset;

        while (remaining > 0) {
          final blockIdx = filePos ~/ blockSize;
          final localOffset = filePos % blockSize;
          final maxInBlock = blockSize - localOffset;
          final take = math.min(remaining, maxInBlock);
          final slice = Uint8List.sublistView(bytes, srcPos, srcPos + take);
          final file = blockFile(blockIdx);

          final expectedFullBlockLen = totalLength > 0
              ? math.min(blockSize, totalLength - (blockIdx * blockSize))
              : blockSize;

          if (localOffset == 0 && take >= expectedFullBlockLen) {
            await file.writeAsBytes(slice, flush: false);
          } else {
            Uint8List existing = Uint8List(0);
            if (await file.exists()) {
              existing = await file.readAsBytes();
            }
            final targetLen = math.max(existing.length, localOffset + take);
            final merged = Uint8List(targetLen);
            if (existing.isNotEmpty) {
              merged.setRange(0, existing.length, existing);
            }
            merged.setRange(localOffset, localOffset + take, slice);
            await file.writeAsBytes(merged, flush: false);
          }

          srcPos += take;
          filePos += take;
          remaining -= take;
        }

        ranges.add(offset, offset + bytes.length - 1);
        lastAccess = DateTime.now();
      } catch (_) {
        // Ignore transient IO failures; live playback still succeeds.
      } finally {
        if (!completer.isCompleted) completer.complete();
      }
    });
    return completer.future;
  }

  /// Reads cached byte range `[start, end]` (inclusive) from block files.
  /// Returns `null` if any required block is missing or truncated on disk.
  Future<Uint8List?> readCachedRange(int start, int end) async {
    if (end < start || start < 0) return Uint8List(0);
    await flushWrites();
    final totalNeeded = end - start + 1;
    final out = Uint8List(totalNeeded);
    var dstPos = 0;
    var filePos = start;

    while (filePos <= end) {
      final blockIdx = filePos ~/ blockSize;
      final localOffset = filePos % blockSize;
      final take = math.min(end - filePos + 1, blockSize - localOffset);
      final file = blockFile(blockIdx);
      if (!await file.exists()) {
        ranges.removeRange(blockIdx * blockSize, ((blockIdx + 1) * blockSize) - 1);
        return null;
      }
      final blockBytes = await file.readAsBytes();
      if (blockBytes.length < localOffset + take) {
        ranges.removeRange(filePos, ((blockIdx + 1) * blockSize) - 1);
        return null;
      }
      out.setRange(dstPos, dstPos + take, blockBytes, localOffset);
      dstPos += take;
      filePos += take;
    }

    lastAccess = DateTime.now();
    return out;
  }

  Future<void> persistMeta() {
    final completer = Completer<void>();
    _writeChain = _writeChain.then((_) async {
      try {
        if (!await entryDir.exists()) {
          await entryDir.create(recursive: true);
        }
        final payload = jsonEncode(<String, dynamic>{
          'videoId': videoId,
          'totalLength': totalLength,
          'mimeType': mimeType,
          'itag': itag,
          'width': width,
          'height': height,
          'fps': fps,
          'bitrate': bitrate,
          'codec': codec,
          'qualityLabel': qualityLabel,
          'ranges': ranges.toJson(),
          'updatedAtMs': DateTime.now().millisecondsSinceEpoch,
        });
        await metaFile.writeAsString(payload, flush: false);
      } catch (_) {}
      if (!completer.isCompleted) completer.complete();
    });
    return completer.future;
  }
}

/// Local loopback HTTP Range-caching proxy + POSIX-safe 256 KB block disk cache
/// + bounded LRU eviction + rolling EWMA bandwidth estimator + automatic
/// 30-second video prefetcher.
///
/// Why repeating a song in Classic player (both Default and Mixify) consumes
/// zero extra network data:
/// - ExoPlayer / AVPlayer streams from `http://127.0.0.1:<port>/v/<cacheKey>`.
/// - Every byte downloaded during prefetch or playback is stored in exact
///   256 KB block files (`FileMode.write`, immune to POSIX `O_APPEND` bugs).
/// - Repeat-One, Repeat-All, seeking to 0:00, Song<->Video switches, and
///   Default<->Mixify switches serve 100% from local disk with 0 upstream hits.
/// - Auto-quality stream selection prefers already-cached `itag`s on disk, and
///   100%-cached videos can start straight from local disk without hitting the
///   network at all.
class SkiftVideoCacheProxy {
  SkiftVideoCacheProxy({
    Future<Directory> Function()? cacheDirProvider,
    HttpClient? httpClient,
    int maxCachedEntries = 24,
    int maxTotalBytes = 260 * 1024 * 1024,
  })  : _cacheDirProvider = cacheDirProvider,
        _httpClient = httpClient ?? _buildHttpClient(),
        _maxCachedEntries = maxCachedEntries.clamp(2, 48),
        _maxTotalBytes = maxTotalBytes;

  static HttpClient _buildHttpClient() {
    final client = HttpClient();
    client.connectionTimeout = const Duration(seconds: 7);
    client.idleTimeout = const Duration(seconds: 25);
    client.maxConnectionsPerHost = 6;
    return client;
  }

  /// First upstream Range chunk kept at 256 KB (block-aligned) for instant MP4
  /// `moov` + keyframe delivery even on slow (< 5 Mbps) mobile links.
  static const int firstChunkBytes = 256 * 1024;
  static const int standardChunkBytes = 512 * 1024;
  static const int tailIndexBytes = 64 * 1024;
  static const int _diskStreamSliceBytes = 256 * 1024;

  final Future<Directory> Function()? _cacheDirProvider;
  final HttpClient _httpClient;
  final int _maxCachedEntries;
  final int _maxTotalBytes;

  HttpServer? _server;
  Future<HttpServer?>? _startingServer;
  Directory? _cacheDir;
  final Map<String, _RegisteredVideoSource> _entries = {};
  final Map<String, Map<String, dynamic>> _trackVideoIndex = {};
  bool _indexLoaded = false;
  final Set<String> _activePrefetchKeys = {};
  final Map<String, bool> _prefetchCancelFlags = {};

  /// Rolling EWMA network throughput estimate in Mbps (`null` until measured).
  double? _estimatedMbps;
  double? get estimatedMbps => _estimatedMbps;

  bool get isSupported => !kIsWeb;

  /// Pure helper computing how many bytes correspond to [seconds] (default 30s)
  /// of [stream], bounded cleanly for fast mobile prefetch.
  static int computePrefetchBytes(
    ResolvedVideoStream stream, {
    int durationSec = 0,
    int seconds = 30,
  }) {
    final targetSec = seconds.clamp(5, 60);
    int rawBytes = 0;

    if (stream.contentLength > 0 && durationSec > 0) {
      final ratio = (targetSec / durationSec).clamp(0.05, 1.0);
      rawBytes = (stream.contentLength * ratio).ceil();
    } else if (stream.bitrate > 0) {
      rawBytes = ((stream.bitrate / 8.0) * (targetSec + 2)).ceil();
    } else {
      final kbps = switch (stream.height) {
        >= 1080 => 2200,
        >= 720 => 1200,
        >= 480 => 700,
        _ => 420,
      };
      rawBytes = ((kbps * 1000 / 8.0) * targetSec).ceil();
    }

    var clamped = rawBytes.clamp(900 * 1024, 6 * 1024 * 1024);
    if (stream.contentLength > 0 && clamped > stream.contentLength) {
      clamped = stream.contentLength;
    }
    return clamped;
  }

  /// Pure EWMA throughput estimator in Mbps.
  static double updateEstimatedMbps(
    double? previousMbps, {
    required int bytes,
    required int elapsedMs,
  }) {
    if (bytes < 16 * 1024 || elapsedMs <= 0) {
      return previousMbps ?? 0.0;
    }
    final instantMbps = (bytes * 8.0) / (elapsedMs * 1000.0);
    if (!instantMbps.isFinite || instantMbps <= 0) {
      return previousMbps ?? 0.0;
    }
    final bounded = instantMbps.clamp(0.15, 250.0);
    if (previousMbps == null || previousMbps <= 0) {
      return bounded;
    }
    return previousMbps * 0.65 + bounded * 0.35;
  }

  void _recordThroughput(int bytes, int elapsedMs) {
    if (bytes < 16 * 1024 || elapsedMs <= 0) return;
    _estimatedMbps = updateEstimatedMbps(
      _estimatedMbps,
      bytes: bytes,
      elapsedMs: elapsedMs,
    );
  }

  static String cacheKeyFor(String videoId, ResolvedVideoStream stream) {
    final cleanVid = videoId.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_');
    final tag = stream.itag > 0
        ? 'itag${stream.itag}'
        : '${stream.height}p_${stream.codec.toLowerCase()}';
    return '${cleanVid}_$tag';
  }

  Future<Directory?> _ensureCacheDir() async {
    if (!isSupported) return null;
    if (_cacheDir != null && await _cacheDir!.exists()) return _cacheDir;
    try {
      Directory root;
      if (_cacheDirProvider != null) {
        root = await _cacheDirProvider();
      } else {
        try {
          root = await getApplicationCacheDirectory();
        } catch (_) {
          root = await getTemporaryDirectory();
        }
      }
      final dir = Directory(
        '${root.path}${Platform.pathSeparator}skift_video_cache_v2',
      );
      if (!await dir.exists()) {
        await dir.create(recursive: true);
      }
      _cacheDir = dir;
      return dir;
    } catch (_) {
      return null;
    }
  }

  Future<void> _ensureTrackIndexLoaded() async {
    if (_indexLoaded) return;
    _indexLoaded = true;
    final dir = await _ensureCacheDir();
    if (dir == null) return;
    final file = File('${dir.path}${Platform.pathSeparator}track_index.json');
    if (!await file.exists()) return;
    try {
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is Map<String, dynamic>) {
        for (final kv in decoded.entries) {
          if (kv.value is Map) {
            _trackVideoIndex[kv.key] = Map<String, dynamic>.from(
              kv.value as Map,
            );
          }
        }
      }
    } catch (_) {}
  }

  Future<void> _persistTrackIndex() async {
    final dir = await _ensureCacheDir();
    if (dir == null) return;
    try {
      // Bound persisted index to most recent 64 tracks
      while (_trackVideoIndex.length > 64) {
        _trackVideoIndex.remove(_trackVideoIndex.keys.first);
      }
      final file = File('${dir.path}${Platform.pathSeparator}track_index.json');
      await file.writeAsString(jsonEncode(_trackVideoIndex), flush: false);
    } catch (_) {}
  }

  /// Associates [trackId] with the cached video [videoId]/[stream] so repeating
  /// or replaying the track (even counterpart official videos) resolves straight
  /// from local disk without hitting YouTube again.
  Future<void> rememberTrackVideoMapping({
    required String trackId,
    required String videoId,
    required ResolvedVideoStream stream,
    required String videoTitle,
    required bool isCounterpart,
  }) async {
    if (!isSupported || trackId.isEmpty || videoId.isEmpty || stream.isHls) {
      return;
    }
    await _ensureTrackIndexLoaded();
    final key = cacheKeyFor(videoId, stream);
    _trackVideoIndex.remove(trackId);
    _trackVideoIndex[trackId] = <String, dynamic>{
      'videoId': videoId,
      'cacheKey': key,
      'videoTitle': videoTitle,
      'isCounterpart': isCounterpart,
      'updatedAtMs': DateTime.now().millisecondsSinceEpoch,
    };
    unawaited(_persistTrackIndex());
  }

  Future<HttpServer?> _ensureServer() async {
    if (!isSupported) return null;
    if (_server != null) return _server;
    if (_startingServer != null) return _startingServer;

    _startingServer = () async {
      try {
        final srv = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
        srv.listen(
          _handleRequest,
          onError: (_) {},
          cancelOnError: false,
        );
        _server = srv;
        return srv;
      } catch (_) {
        return null;
      } finally {
        _startingServer = null;
      }
    }();
    return _startingServer;
  }

  Future<_RegisteredVideoSource?> _hydrateEntryFromDisk(String key) async {
    final existing = _entries[key];
    if (existing != null) return existing;
    final dir = await _ensureCacheDir();
    if (dir == null) return null;
    final entryDir = Directory('${dir.path}${Platform.pathSeparator}$key');
    final metaFile = File(
      '${entryDir.path}${Platform.pathSeparator}meta.json',
    );
    if (!await entryDir.exists() || !await metaFile.exists()) return null;

    try {
      final raw = jsonDecode(await metaFile.readAsString());
      if (raw is! Map<String, dynamic>) return null;
      final savedTotal = raw['totalLength'];
      final savedMime = raw['mimeType'];
      final savedVid = raw['videoId'];
      final savedRanges = raw['ranges'];
      final entry = _RegisteredVideoSource(
        cacheKey: key,
        videoId: savedVid is String ? savedVid : '',
        upstreamUrl: '',
        headers: const <String, String>{},
        mimeType: savedMime is String && savedMime.isNotEmpty
            ? savedMime
            : 'video/mp4',
        entryDir: entryDir,
        metaFile: metaFile,
        totalLength: savedTotal is int && savedTotal > 0 ? savedTotal : 0,
        itag: raw['itag'] is int ? raw['itag'] as int : 0,
        width: raw['width'] is int ? raw['width'] as int : 0,
        height: raw['height'] is int ? raw['height'] as int : 0,
        fps: raw['fps'] is int ? raw['fps'] as int : 30,
        bitrate: raw['bitrate'] is int ? raw['bitrate'] as int : 0,
        codec: raw['codec'] is String ? raw['codec'] as String : 'AVC1',
        qualityLabel: raw['qualityLabel'] is String
            ? raw['qualityLabel'] as String
            : '',
      );
      if (savedRanges is List) {
        for (final item in savedRanges) {
          final r = CachedByteRange.tryFromJson(item);
          if (r != null) {
            final startBlock = r.start ~/ _RegisteredVideoSource.blockSize;
            final endBlock = r.end ~/ _RegisteredVideoSource.blockSize;
            if (await entry.blockFile(startBlock).exists() &&
                await entry.blockFile(endBlock).exists()) {
              entry.ranges.add(r.start, r.end);
            }
          }
        }
      }
      _entries[key] = entry;
      return entry;
    } catch (_) {
      return null;
    }
  }

  Future<_RegisteredVideoSource?> _registerEntry(
    String videoId,
    ResolvedVideoStream stream,
  ) async {
    if (!isSupported || stream.isHls || stream.url.isEmpty) return null;
    final dir = await _ensureCacheDir();
    if (dir == null) return null;

    final key = cacheKeyFor(videoId, stream);
    final existing = _entries[key] ?? await _hydrateEntryFromDisk(key);
    if (existing != null) {
      // Refresh signed upstream URL/headers in case an earlier URL expired,
      // while preserving all bytes already cached on disk!
      existing.upstreamUrl = stream.url;
      existing.headers = Map<String, String>.from(stream.headers);
      if (stream.contentLength > 0 && existing.totalLength <= 0) {
        existing.totalLength = stream.contentLength;
      }
      if (stream.itag > 0) existing.itag = stream.itag;
      if (stream.width > 0) existing.width = stream.width;
      if (stream.height > 0) existing.height = stream.height;
      if (stream.fps > 0) existing.fps = stream.fps;
      if (stream.bitrate > 0) existing.bitrate = stream.bitrate;
      if (stream.codec.isNotEmpty) existing.codec = stream.codec;
      if (stream.qualityLabel.isNotEmpty) {
        existing.qualityLabel = stream.qualityLabel;
      }
      existing.lastAccess = DateTime.now();
      return existing;
    }

    final entryDir = Directory('${dir.path}${Platform.pathSeparator}$key');
    final metaFile = File(
      '${entryDir.path}${Platform.pathSeparator}meta.json',
    );
    final entry = _RegisteredVideoSource(
      cacheKey: key,
      videoId: videoId,
      upstreamUrl: stream.url,
      headers: Map<String, String>.from(stream.headers),
      mimeType: stream.mimeType.isNotEmpty ? stream.mimeType : 'video/mp4',
      entryDir: entryDir,
      metaFile: metaFile,
      totalLength: stream.contentLength,
      itag: stream.itag,
      width: stream.width,
      height: stream.height,
      fps: stream.fps,
      bitrate: stream.bitrate,
      codec: stream.codec,
      qualityLabel: stream.qualityLabel,
    );

    _entries[key] = entry;
    unawaited(_pruneCacheIfNeeded(protectKey: key));
    return entry;
  }

  /// Checks whether [trackId] (or [videoId]) already has a **100% complete**
  /// cached video on disk and returns a ready local loopback stream so replay
  /// consumes **0 bytes of network data** and needs zero YouTube resolution.
  Future<CompleteCachedVideoHit?> prepareCompleteCachedStream({
    required String trackId,
    String? videoId,
  }) async {
    if (!isSupported) return null;
    await _ensureTrackIndexLoaded();

    _RegisteredVideoSource? matched;
    var title = '';
    var isCounterpart = false;

    final indexed = _trackVideoIndex[trackId];
    if (indexed != null) {
      final cacheKey = indexed['cacheKey'] as String?;
      if (cacheKey != null && cacheKey.isNotEmpty) {
        final entry = await _hydrateEntryFromDisk(cacheKey);
        if (entry != null && entry.isComplete) {
          matched = entry;
          title = (indexed['videoTitle'] as String?) ?? '';
          isCounterpart = indexed['isCounterpart'] == true;
        }
      }
    }

    // Fallback: scan cache directory for any complete cached itag of [videoId]
    if (matched == null && videoId != null && videoId.isNotEmpty) {
      final prefix =
          '${videoId.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_')}_';
      final dir = await _ensureCacheDir();
      if (dir != null && await dir.exists()) {
        await for (final entity in dir.list()) {
          if (entity is! Directory) continue;
          final name = entity.uri.pathSegments
              .where((s) => s.isNotEmpty)
              .lastOrNull;
          if (name == null || !name.startsWith(prefix)) continue;
          final entry = await _hydrateEntryFromDisk(name);
          if (entry != null && entry.isComplete) {
            if (matched == null || entry.height > matched.height) {
              matched = entry;
            }
          }
        }
      }
    }

    if (matched == null) return null;
    final srv = await _ensureServer();
    if (srv == null) return null;

    matched.lastAccess = DateTime.now();
    final proxyUrl =
        'http://127.0.0.1:${srv.port}/v/${Uri.encodeComponent(matched.cacheKey)}';
    final stream = ResolvedVideoStream(
      url: proxyUrl,
      mimeType: matched.mimeType,
      codec: matched.codec,
      source: 'disk_cache',
      itag: matched.itag,
      width: matched.width > 0 ? matched.width : 854,
      height: matched.height > 0 ? matched.height : 480,
      fps: matched.fps > 0 ? matched.fps : 30,
      bitrate: matched.bitrate,
      contentLength: matched.totalLength,
      qualityLabel: matched.qualityLabel,
      headers: const <String, String>{},
      isVideoOnly: true,
      isHls: false,
      expiresAtEpochSec: 0,
    );
    return CompleteCachedVideoHit(
      videoId: matched.videoId.isNotEmpty ? matched.videoId : (videoId ?? ''),
      playableStream: stream,
      videoTitle: title,
      isCounterpart: isCounterpart,
    );
  }

  /// Picks the candidate from [candidates] that already has the best disk cache
  /// coverage for [videoId] (preferring 100%-complete entries first, then any
  /// entry with >= 256 KB cached from offset 0).
  ///
  /// Prevents Auto quality from switching to a different `itag` on replay and
  /// re-downloading the entire video over the network.
  Future<ResolvedVideoStream?> findBestCachedStream({
    required String videoId,
    required List<ResolvedVideoStream> candidates,
  }) async {
    if (!isSupported || videoId.isEmpty || candidates.isEmpty) return null;
    ResolvedVideoStream? bestComplete;
    var bestCompleteHeight = -1;
    ResolvedVideoStream? bestPartial;
    var bestPartialBytes = 0;

    for (final s in candidates) {
      if (s.isHls || s.url.isEmpty) continue;
      final key = cacheKeyFor(videoId, s);
      final entry = _entries[key] ?? await _hydrateEntryFromDisk(key);
      if (entry == null) continue;
      if (entry.isComplete) {
        if (s.height > bestCompleteHeight) {
          bestComplete = s;
          bestCompleteHeight = s.height;
        }
      } else {
        final prefixBytes = entry.ranges.contiguousCachedEndFrom(0) + 1;
        if (prefixBytes >= firstChunkBytes && prefixBytes > bestPartialBytes) {
          bestPartial = s;
          bestPartialBytes = prefixBytes;
        }
      }
    }
    return bestComplete ?? bestPartial;
  }

  /// Registers [stream] with the loopback disk cache and returns a proxy
  /// [ResolvedVideoStream] pointing at `http://127.0.0.1:<port>/v/<key>`.
  ///
  /// For HLS manifests or unsupported platforms (Web), returns [stream] as-is.
  Future<ResolvedVideoStream> preparePlayableStream({
    required String videoId,
    required ResolvedVideoStream stream,
  }) async {
    if (!isSupported || stream.isHls || !stream.url.startsWith('http')) {
      return stream;
    }
    final srv = await _ensureServer();
    final entry = await _registerEntry(videoId, stream);
    if (srv == null || entry == null) return stream;

    final proxyUrl =
        'http://127.0.0.1:${srv.port}/v/${Uri.encodeComponent(entry.cacheKey)}';
    return ResolvedVideoStream(
      url: proxyUrl,
      mimeType: stream.mimeType,
      codec: stream.codec,
      source: stream.source,
      itag: stream.itag,
      width: stream.width,
      height: stream.height,
      fps: stream.fps,
      bitrate: stream.bitrate,
      contentLength:
          entry.totalLength > 0 ? entry.totalLength : stream.contentLength,
      qualityLabel: stream.qualityLabel,
      headers: const <String, String>{},
      isVideoOnly: stream.isVideoOnly,
      isHls: false,
      expiresAtEpochSec: stream.expiresAtEpochSec,
    );
  }

  /// Returns how many bytes of [stream] are currently cached on disk from
  /// offset 0 contiguously.
  int cachedPrefixBytes(String videoId, ResolvedVideoStream stream) {
    final entry = _entries[cacheKeyFor(videoId, stream)];
    if (entry == null) return 0;
    final end = entry.ranges.contiguousCachedEndFrom(0);
    return end >= 0 ? end + 1 : 0;
  }

  /// True when every byte of [stream] is cached locally on disk.
  bool isCompletelyCached(String videoId, ResolvedVideoStream stream) {
    final entry = _entries[cacheKeyFor(videoId, stream)];
    return entry?.isComplete ?? false;
  }

  /// Cancels background prefetch for any key other than [keepKey].
  void cancelPrefetchesExcept({String? keepKey}) {
    for (final k in _activePrefetchKeys) {
      if (k != keepKey) {
        _prefetchCancelFlags[k] = true;
      }
    }
  }

  /// Prefetches the first [seconds] (default 30s) of [stream] — plus the last
  /// 64 KB MP4 tail index when needed — straight into the local block cache.
  ///
  /// Safe to call repeatedly: skips already-cached ranges cleanly and yields
  /// immediately if cancelled.
  Future<bool> prefetchFirstSeconds({
    required String videoId,
    required ResolvedVideoStream stream,
    int durationSec = 0,
    int seconds = 30,
  }) async {
    if (!isSupported || stream.isHls || !stream.url.startsWith('http')) {
      return false;
    }
    final entry = await _registerEntry(videoId, stream);
    if (entry == null) return false;

    final key = entry.cacheKey;
    final targetBytes = computePrefetchBytes(
      stream,
      durationSec: durationSec,
      seconds: seconds,
    );
    final targetEnd = targetBytes - 1;

    // Already cached on disk! Zero network work needed.
    if (entry.ranges.covers(0, targetEnd)) {
      return true;
    }

    if (_activePrefetchKeys.contains(key)) {
      return false;
    }
    _activePrefetchKeys.add(key);
    _prefetchCancelFlags[key] = false;

    try {
      var cursor = 0;
      while (cursor <= targetEnd) {
        if (_prefetchCancelFlags[key] == true) return false;

        final cachedEnd = entry.ranges.contiguousCachedEndFrom(cursor);
        if (cachedEnd >= cursor) {
          cursor = cachedEnd + 1;
          continue;
        }

        final nextCached = entry.ranges.nextCachedStartAfter(cursor);
        final chunkSize = cursor == 0 ? firstChunkBytes : standardChunkBytes;
        var fetchEnd = math.min(cursor + chunkSize - 1, targetEnd);
        if (nextCached > cursor && nextCached - 1 < fetchEnd) {
          fetchEnd = nextCached - 1;
        }
        if (entry.totalLength > 0 && fetchEnd >= entry.totalLength) {
          fetchEnd = entry.totalLength - 1;
        }
        if (fetchEnd < cursor) break;

        final ok = await _fetchAndStoreRange(entry, cursor, fetchEnd);
        if (!ok) return false;

        cursor = fetchEnd + 1;
        if (entry.totalLength > 0 && cursor >= entry.totalLength) {
          break;
        }
      }

      // Also cache the tail 64 KB if file is larger than prefetched prefix, so
      // non-faststart MP4 containers parse their index in 0 ms without a RTT.
      if (_prefetchCancelFlags[key] != true &&
          entry.totalLength > targetEnd + tailIndexBytes) {
        final tailStart = entry.totalLength - tailIndexBytes;
        final tailEnd = entry.totalLength - 1;
        if (!entry.ranges.covers(tailStart, tailEnd)) {
          await _fetchAndStoreRange(entry, tailStart, tailEnd);
        }
      }

      await entry.persistMeta();
      return entry.ranges.contiguousCachedEndFrom(0) >=
          math.min(targetEnd, math.max(0, entry.totalLength - 1));
    } finally {
      _activePrefetchKeys.remove(key);
      _prefetchCancelFlags.remove(key);
    }
  }

  Future<bool> _fetchAndStoreRange(
    _RegisteredVideoSource entry,
    int start,
    int end,
  ) async {
    if (entry.upstreamUrl.isEmpty) return false;
    HttpClientRequest? req;
    final sw = Stopwatch()..start();
    try {
      req = await _httpClient.getUrl(Uri.parse(entry.upstreamUrl));
      entry.headers.forEach((k, v) {
        if (v.isNotEmpty) req!.headers.set(k, v);
      });
      req.headers.set(HttpHeaders.rangeHeader, 'bytes=$start-$end');

      final res = await req.close().timeout(const Duration(seconds: 9));
      if (res.statusCode != HttpStatus.partialContent &&
          res.statusCode != HttpStatus.ok) {
        await res.drain<void>().catchError((_) {});
        return false;
      }

      _updateTotalLengthFromHeaders(entry, res);

      final builder = BytesBuilder(copy: false);
      await for (final chunk in res) {
        builder.add(chunk);
        if (_prefetchCancelFlags[entry.cacheKey] == true) {
          req.abort();
          return false;
        }
      }
      sw.stop();
      final bytes = builder.takeBytes();
      if (bytes.isEmpty) return false;

      _recordThroughput(bytes.length, sw.elapsedMilliseconds);

      final writeOffset =
          res.statusCode == HttpStatus.partialContent ? start : 0;
      await entry.writeBytes(writeOffset, bytes);
      return true;
    } catch (_) {
      try {
        req?.abort();
      } catch (_) {}
      return false;
    }
  }

  Future<void> _handleRequest(HttpRequest request) async {
    final response = request.response;
    try {
      if (request.method != 'GET' && request.method != 'HEAD') {
        response.statusCode = HttpStatus.methodNotAllowed;
        await response.close();
        return;
      }

      final segments = request.uri.pathSegments;
      if (segments.length < 2 || segments[0] != 'v') {
        response.statusCode = HttpStatus.notFound;
        await response.close();
        return;
      }

      final key = Uri.decodeComponent(segments[1]);
      final entry = _entries[key] ?? await _hydrateEntryFromDisk(key);
      if (entry == null) {
        response.statusCode = HttpStatus.notFound;
        await response.close();
        return;
      }
      entry.lastAccess = DateTime.now();

      // Ensure totalLength is discovered before responding so ExoPlayer knows
      // exact seek boundaries immediately.
      if (entry.totalLength <= 0) {
        final probed = await _fetchAndStoreRange(
          entry,
          0,
          firstChunkBytes - 1,
        );
        if (!probed && entry.totalLength <= 0) {
          response.statusCode = HttpStatus.badGateway;
          await response.close();
          return;
        }
        unawaited(entry.persistMeta());
      }

      final total = entry.totalLength;
      final rangeHeader = request.headers.value(HttpHeaders.rangeHeader);
      var start = 0;
      var end = total > 0 ? total - 1 : -1;
      var isRangeRequest = false;

      if (rangeHeader != null && rangeHeader.startsWith('bytes=')) {
        isRangeRequest = true;
        final spec = rangeHeader.substring(6).split(',').first.trim();
        final parts = spec.split('-');
        if (parts.length == 2) {
          final rawStart = parts[0].trim();
          final rawEnd = parts[1].trim();
          if (rawStart.isEmpty && rawEnd.isNotEmpty && total > 0) {
            final suffixLen = int.tryParse(rawEnd) ?? 0;
            start = math.max(0, total - suffixLen);
            end = total - 1;
          } else {
            start = int.tryParse(rawStart) ?? 0;
            if (rawEnd.isNotEmpty) {
              end = int.tryParse(rawEnd) ?? (total > 0 ? total - 1 : -1);
            } else if (total > 0) {
              end = total - 1;
            }
          }
        }
      }

      if (total > 0) {
        if (start >= total) {
          response.statusCode = HttpStatus.requestedRangeNotSatisfiable;
          response.headers.set(HttpHeaders.contentRangeHeader, 'bytes */$total');
          await response.close();
          return;
        }
        if (end < 0 || end >= total) end = total - 1;
      }

      response.headers.set(HttpHeaders.contentTypeHeader, entry.mimeType);
      response.headers.set(HttpHeaders.acceptRangesHeader, 'bytes');
      if (isRangeRequest && total > 0) {
        response.statusCode = HttpStatus.partialContent;
        response.headers.set(
          HttpHeaders.contentRangeHeader,
          'bytes $start-$end/$total',
        );
        response.headers.set(HttpHeaders.contentLengthHeader, end - start + 1);
      } else {
        response.statusCode = HttpStatus.ok;
        if (total > 0) {
          response.headers.set(HttpHeaders.contentLengthHeader, total);
        }
      }

      if (request.method == 'HEAD') {
        await response.close();
        return;
      }

      // Stream requested bytes seamlessly: serve cached segments directly from
      // the 256 KB block store at 0 ms latency, and fetch uncached gaps in
      // 256/512 KB anti-throttle Range chunks while caching every byte to disk.
      var cursor = start;
      var clientClosed = false;
      var wroteNewBytes = false;

      while (total <= 0 || cursor <= end) {
        if (clientClosed) break;

        final cachedEnd = entry.ranges.contiguousCachedEndFrom(cursor);
        if (cachedEnd >= cursor) {
          final runEnd = total > 0 ? math.min(cachedEnd, end) : cachedEnd;
          final sliceEnd = math.min(runEnd, cursor + _diskStreamSliceBytes - 1);
          final diskBytes = await entry.readCachedRange(cursor, sliceEnd);
          if (diskBytes != null && diskBytes.isNotEmpty) {
            try {
              response.add(diskBytes);
              await response.flush();
            } catch (_) {
              clientClosed = true;
              break;
            }
            cursor += diskBytes.length;
            continue;
          }
          // Block was missing/evicted; fall through to upstream fetch.
        }

        if (entry.upstreamUrl.isEmpty) {
          break;
        }

        // Uncached gap: fetch bounded anti-throttle chunk upstream and stream
        // every packet immediately to ExoPlayer + block disk cache.
        final nextCached = entry.ranges.nextCachedStartAfter(cursor);
        final chunkCap = cursor == 0 ? firstChunkBytes : standardChunkBytes;
        var fetchEnd = cursor + chunkCap - 1;
        if (total > 0 && fetchEnd > end) fetchEnd = end;
        if (nextCached > cursor && nextCached - 1 < fetchEnd) {
          fetchEnd = nextCached - 1;
        }

        HttpClientRequest? upReq;
        final sw = Stopwatch()..start();
        try {
          upReq = await _httpClient.getUrl(Uri.parse(entry.upstreamUrl));
          entry.headers.forEach((k, v) {
            if (v.isNotEmpty) upReq!.headers.set(k, v);
          });
          upReq.headers.set(
            HttpHeaders.rangeHeader,
            'bytes=$cursor-$fetchEnd',
          );
          final upRes = await upReq.close().timeout(const Duration(seconds: 9));
          if (upRes.statusCode != HttpStatus.partialContent &&
              upRes.statusCode != HttpStatus.ok) {
            await upRes.drain<void>().catchError((_) {});
            break;
          }
          _updateTotalLengthFromHeaders(entry, upRes);

          final chunkBuf = BytesBuilder(copy: false);
          await for (final packet in upRes) {
            try {
              response.add(packet);
            } catch (_) {
              clientClosed = true;
              upReq.abort();
              break;
            }
            chunkBuf.add(packet);
          }
          sw.stop();

          final collected = chunkBuf.takeBytes();
          if (collected.isNotEmpty) {
            _recordThroughput(collected.length, sw.elapsedMilliseconds);
            final writeAt =
                upRes.statusCode == HttpStatus.partialContent ? cursor : 0;
            await entry.writeBytes(writeAt, collected);
            wroteNewBytes = true;
            cursor += collected.length;
            if (!clientClosed) {
              try {
                await response.flush();
              } catch (_) {
                clientClosed = true;
              }
            }
          } else {
            break;
          }
          if (total <= 0 &&
              entry.totalLength > 0 &&
              cursor >= entry.totalLength) {
            break;
          }
        } catch (_) {
          try {
            upReq?.abort();
          } catch (_) {}
          break;
        }
      }

      if (wroteNewBytes) {
        unawaited(entry.persistMeta());
      }

      try {
        await response.close();
      } catch (_) {}
    } catch (_) {
      try {
        await response.close();
      } catch (_) {}
    }
  }

  void _updateTotalLengthFromHeaders(
    _RegisteredVideoSource entry,
    HttpClientResponse res,
  ) {
    final cr = res.headers.value(HttpHeaders.contentRangeHeader);
    if (cr != null) {
      final slash = cr.lastIndexOf('/');
      if (slash >= 0) {
        final parsed = int.tryParse(cr.substring(slash + 1).trim());
        if (parsed != null && parsed > 0) {
          entry.totalLength = parsed;
          return;
        }
      }
    }
    if (res.statusCode == HttpStatus.ok && res.contentLength > 0) {
      entry.totalLength = res.contentLength;
    }
  }

  Future<void> _pruneCacheIfNeeded({String? protectKey}) async {
    final dir = _cacheDir;
    if (dir == null || !await dir.exists()) return;
    try {
      final dirs = <({Directory dir, int size, DateTime mtime, String key})>[];
      var totalBytes = 0;

      await for (final entity in dir.list()) {
        if (entity is Directory) {
          final key = entity.uri.pathSegments
              .where((s) => s.isNotEmpty)
              .lastOrNull;
          if (key == null) continue;
          var dirSize = 0;
          var latestMtime = DateTime.fromMillisecondsSinceEpoch(0);
          try {
            await for (final f in entity.list()) {
              if (f is File) {
                final st = await f.stat();
                dirSize += st.size;
                if (st.modified.isAfter(latestMtime)) {
                  latestMtime = st.modified;
                }
              }
            }
          } catch (_) {}
          totalBytes += dirSize;
          dirs.add((dir: entity, size: dirSize, mtime: latestMtime, key: key));
        }
      }

      if (dirs.length <= _maxCachedEntries && totalBytes <= _maxTotalBytes) {
        return;
      }

      dirs.sort((a, b) => a.mtime.compareTo(b.mtime));
      var count = dirs.length;
      for (final item in dirs) {
        if (count <= _maxCachedEntries && totalBytes <= _maxTotalBytes) break;
        if (item.key == protectKey) continue;
        try {
          await item.dir.delete(recursive: true);
          _entries.remove(item.key);
          totalBytes -= item.size;
          count--;
        } catch (_) {}
      }
    } catch (_) {}
  }

  Future<void> dispose() async {
    cancelPrefetchesExcept();
    try {
      await _server?.close(force: true);
    } catch (_) {}
    _server = null;
    try {
      _httpClient.close(force: true);
    } catch (_) {}
  }
}
