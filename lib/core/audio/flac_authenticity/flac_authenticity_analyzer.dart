import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:typed_data';

import 'package:shared_preferences/shared_preferences.dart';

import 'flac_authenticity_io.dart'
    if (dart.library.html) 'flac_authenticity_stub.dart';
import 'flac_authenticity_models.dart';

/// Cooperative cancellation token for single-file or batch FLAC scans.
class FlacAnalysisCancelToken {
  bool _cancelled = false;

  bool get isCancelled => _cancelled;

  void cancel() {
    _cancelled = true;
  }
}

/// Thrown when an analysis task is cancelled before completion.
class FlacAnalysisCancelledException implements Exception {
  const FlacAnalysisCancelledException();

  @override
  String toString() => 'FlacAnalysisCancelledException';
}

/// Asynchronous FLAC Audio Authenticity & Integrity Analyzer service.
///
/// Features:
/// - Bounded worker queue ([maxConcurrent], default 2) so batch library scans
///   never saturate CPU/disk I/O or cause active playback stutter.
/// - Runs decode + Welch PSD FFT inside background Dart isolates.
/// - Cooperative cancellation via [FlacAnalysisCancelToken].
/// - Persistent cache keyed by `(filePath, fileSize, modifiedEpochMs, mode)`
///   so modified/replaced files automatically invalidate without hashing the
///   entire `.flac` payload.
class FlacAuthenticityAnalyzer {
  FlacAuthenticityAnalyzer({
    this.maxConcurrent = 2,
    this.maxCacheEntries = 2000,
    this.enablePersistence = true,
  }) : assert(maxConcurrent >= 1);

  static const String _kCachePrefsKey = 'skift_flac_authenticity_cache_v1';

  final int maxConcurrent;
  final int maxCacheEntries;
  final bool enablePersistence;

  final LinkedHashMap<String, _CachedEntry> _cacheByKey =
      LinkedHashMap<String, _CachedEntry>();
  final Map<String, FlacAuthenticityResult> _latestByPath =
      <String, FlacAuthenticityResult>{};
  final Map<String, Future<FlacAuthenticityResult>> _inflight =
      <String, Future<FlacAuthenticityResult>>{};

  final Queue<Completer<void>> _waiters = Queue<Completer<void>>();
  int _activeWorkers = 0;
  bool _hydrated = false;
  Future<void>? _hydrateFuture;
  Timer? _persistDebounce;

  /// Loads previously cached authenticity results from local storage.
  Future<void> ensureHydrated() {
    if (_hydrated || !enablePersistence) {
      _hydrated = true;
      return Future<void>.value();
    }
    return _hydrateFuture ??= _hydrateFromPrefs();
  }

  Future<void> _hydrateFromPrefs() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_kCachePrefsKey);
      if (raw != null && raw.isNotEmpty) {
        final decoded = jsonDecode(raw);
        if (decoded is Map<String, dynamic>) {
          for (final entry in decoded.entries) {
            final value = entry.value;
            if (value is Map<String, dynamic>) {
              final path = value['path']?.toString() ?? '';
              final resultMap = value['result'];
              if (path.isNotEmpty && resultMap is Map<String, dynamic>) {
                final res = FlacAuthenticityResult.fromJson(resultMap);
                _cacheByKey[entry.key] = _CachedEntry(path: path, result: res);
                _latestByPath[path] = res;
              }
            }
          }
        }
      }
    } catch (_) {
      // Ignore corrupt/unavailable storage; start with clean cache.
    } finally {
      _hydrated = true;
    }
  }

  /// Returns the most recently cached result for [filePath], if any.
  FlacAuthenticityResult? getCachedForPath(String filePath) {
    return _latestByPath[filePath];
  }

  /// Snapshot of all cached results indexed by normalized file path.
  Map<String, FlacAuthenticityResult> get cachedResultsByPath =>
      Map<String, FlacAuthenticityResult>.unmodifiable(_latestByPath);

  /// Clears both in-memory and persisted authenticity cache entries.
  Future<void> clearCache() async {
    _cacheByKey.clear();
    _latestByPath.clear();
    _persistDebounce?.cancel();
    if (!enablePersistence) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_kCachePrefsKey);
    } catch (_) {}
  }

  /// Analyzes an in-memory `.flac` buffer directly in a background isolate.
  Future<FlacAuthenticityResult> analyzeBytes(
    Uint8List bytes, {
    FlacIntegrityMode mode = FlacIntegrityMode.fast,
    FlacAnalysisCancelToken? cancelToken,
  }) async {
    if (cancelToken?.isCancelled ?? false) {
      throw const FlacAnalysisCancelledException();
    }
    await _acquireWorker(cancelToken);
    try {
      if (cancelToken?.isCancelled ?? false) {
        throw const FlacAnalysisCancelledException();
      }
      return await runFlacBytesAnalysisInIsolate(bytes: bytes, mode: mode);
    } finally {
      _releaseWorker();
    }
  }

  /// Analyzes a local `.flac` file on disk using the bounded background worker
  /// pool and `(filePath, fileSize, modifiedTimestamp, mode)` cache.
  Future<FlacAuthenticityResult> analyzeFile(
    String filePath, {
    FlacIntegrityMode mode = FlacIntegrityMode.fast,
    bool forceRefresh = false,
    FlacAnalysisCancelToken? cancelToken,
  }) async {
    await ensureHydrated();
    if (cancelToken?.isCancelled ?? false) {
      throw const FlacAnalysisCancelledException();
    }

    final stat = await statFlacFile(filePath);
    if (!stat.exists) {
      return FlacAuthenticityResult(
        status: FlacAuthenticityStatus.corrupted,
        flags: const <String>['file_not_found'],
        estimatedCutoffHz: null,
        confidence: 1.0,
        sampleRate: 0,
        containerBitDepth: 0,
        effectiveBitDepth: null,
        channels: 0,
        md5Status: FlacMd5Status.skipped,
        integrityMode: mode,
        analyzedAtEpochMs: DateTime.now().millisecondsSinceEpoch,
        errorDetail: 'File not found at $filePath',
      );
    }

    final cacheKey = _buildCacheKey(
      filePath: filePath,
      sizeBytes: stat.sizeBytes,
      modifiedEpochMs: stat.modifiedEpochMs,
      mode: mode,
    );

    if (!forceRefresh) {
      // Exact cache hit for requested mode.
      final exact = _touchCache(cacheKey);
      if (exact != null) return exact;

      // If fast mode was requested and a full-mode result already exists for
      // this exact file version, reuse the stronger full-mode result.
      if (mode == FlacIntegrityMode.fast) {
        final fullKey = _buildCacheKey(
          filePath: filePath,
          sizeBytes: stat.sizeBytes,
          modifiedEpochMs: stat.modifiedEpochMs,
          mode: FlacIntegrityMode.full,
        );
        final fullCached = _touchCache(fullKey);
        if (fullCached != null) return fullCached;
      }
    }

    final existingInflight = _inflight[cacheKey];
    if (existingInflight != null) {
      return existingInflight;
    }

    final future = _runFileJob(
      filePath: filePath,
      cacheKey: cacheKey,
      mode: mode,
      cancelToken: cancelToken,
    );
    _inflight[cacheKey] = future;
    try {
      return await future;
    } finally {
      if (identical(_inflight[cacheKey], future)) {
        _inflight.remove(cacheKey);
      }
    }
  }

  /// Scans a batch of `.flac` files concurrently up to [maxConcurrent] workers,
  /// invoking [onProgress] after each track completes.
  Future<Map<String, FlacAuthenticityResult>> analyzeBatch(
    List<String> filePaths, {
    FlacIntegrityMode mode = FlacIntegrityMode.fast,
    bool forceRefresh = false,
    FlacAnalysisCancelToken? cancelToken,
    void Function(
      int completed,
      int total,
      String filePath,
      FlacAuthenticityResult result,
    )? onProgress,
  }) async {
    await ensureHydrated();
    final uniquePaths = filePaths.toSet().toList(growable: false);
    final results = <String, FlacAuthenticityResult>{};
    if (uniquePaths.isEmpty) return results;

    var nextIndex = 0;
    var completed = 0;
    final total = uniquePaths.length;
    final workerCount =
        uniquePaths.length < maxConcurrent ? uniquePaths.length : maxConcurrent;

    Future<void> workerLoop() async {
      while (true) {
        if (cancelToken?.isCancelled ?? false) return;
        final idx = nextIndex++;
        if (idx >= total) return;
        final path = uniquePaths[idx];
        try {
          final res = await analyzeFile(
            path,
            mode: mode,
            forceRefresh: forceRefresh,
            cancelToken: cancelToken,
          );
          results[path] = res;
          completed++;
          onProgress?.call(completed, total, path, res);
        } on FlacAnalysisCancelledException {
          return;
        }
      }
    }

    await Future.wait<void>(
      List<Future<void>>.generate(workerCount, (_) => workerLoop()),
    );
    return results;
  }

  Future<FlacAuthenticityResult> _runFileJob({
    required String filePath,
    required String cacheKey,
    required FlacIntegrityMode mode,
    required FlacAnalysisCancelToken? cancelToken,
  }) async {
    await _acquireWorker(cancelToken);
    try {
      if (cancelToken?.isCancelled ?? false) {
        throw const FlacAnalysisCancelledException();
      }
      final result = await runFlacFileAnalysisInIsolate(
        filePath: filePath,
        mode: mode,
      );
      _putCache(cacheKey, filePath, result);
      return result;
    } finally {
      _releaseWorker();
    }
  }

  Future<void> _acquireWorker(FlacAnalysisCancelToken? cancelToken) async {
    if (cancelToken?.isCancelled ?? false) {
      throw const FlacAnalysisCancelledException();
    }
    if (_activeWorkers < maxConcurrent) {
      _activeWorkers++;
      return;
    }
    final waiter = Completer<void>();
    _waiters.addLast(waiter);
    await waiter.future;
    if (cancelToken?.isCancelled ?? false) {
      _releaseWorker();
      throw const FlacAnalysisCancelledException();
    }
  }

  void _releaseWorker() {
    if (_waiters.isNotEmpty) {
      final next = _waiters.removeFirst();
      next.complete();
    } else if (_activeWorkers > 0) {
      _activeWorkers--;
    }
  }

  String _buildCacheKey({
    required String filePath,
    required int sizeBytes,
    required int modifiedEpochMs,
    required FlacIntegrityMode mode,
  }) {
    return '$filePath|$sizeBytes|$modifiedEpochMs|${mode.wireValue}';
  }

  FlacAuthenticityResult? _touchCache(String key) {
    final entry = _cacheByKey.remove(key);
    if (entry == null) return null;
    _cacheByKey[key] = entry;
    _latestByPath[entry.path] = entry.result;
    return entry.result;
  }

  void _putCache(String key, String path, FlacAuthenticityResult result) {
    _cacheByKey.remove(key);
    _cacheByKey[key] = _CachedEntry(path: path, result: result);
    _latestByPath[path] = result;
    while (_cacheByKey.length > maxCacheEntries) {
      final oldestKey = _cacheByKey.keys.first;
      _cacheByKey.remove(oldestKey);
    }
    _schedulePersist();
  }

  void _schedulePersist() {
    if (!enablePersistence) return;
    _persistDebounce?.cancel();
    _persistDebounce = Timer(const Duration(milliseconds: 350), () {
      unawaited(_persistNow());
    });
  }

  Future<void> _persistNow() async {
    if (!enablePersistence) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final payload = <String, dynamic>{};
      for (final entry in _cacheByKey.entries) {
        payload[entry.key] = <String, dynamic>{
          'path': entry.value.path,
          'result': entry.value.result.toJson(),
        };
      }
      await prefs.setString(_kCachePrefsKey, jsonEncode(payload));
    } catch (_) {
      // Non-fatal in headless tests or restricted storage environments.
    }
  }

  /// Disposes pending timers.
  void dispose() {
    _persistDebounce?.cancel();
  }
}

class _CachedEntry {
  const _CachedEntry({required this.path, required this.result});

  final String path;
  final FlacAuthenticityResult result;
}
