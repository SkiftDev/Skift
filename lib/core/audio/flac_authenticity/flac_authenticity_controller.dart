import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'flac_authenticity_analyzer.dart';
import 'flac_authenticity_models.dart';

/// Immutable UI state for FLAC Authenticity & Integrity analysis.
@immutable
class FlacAuthenticityState {
  const FlacAuthenticityState({
    this.resultsByPath = const <String, FlacAuthenticityResult>{},
    this.analyzingPaths = const <String>{},
    this.isBatchScanning = false,
    this.batchCompleted = 0,
    this.batchTotal = 0,
    this.hydrated = false,
  });

  final Map<String, FlacAuthenticityResult> resultsByPath;
  final Set<String> analyzingPaths;
  final bool isBatchScanning;
  final int batchCompleted;
  final int batchTotal;
  final bool hydrated;

  FlacAuthenticityResult? resultFor(String filePath) => resultsByPath[filePath];

  bool isAnalyzing(String filePath) => analyzingPaths.contains(filePath);

  int countByStatus(FlacAuthenticityStatus status) {
    var count = 0;
    for (final res in resultsByPath.values) {
      if (res.status == status) count++;
    }
    return count;
  }

  int get authenticCount => countByStatus(FlacAuthenticityStatus.authentic);
  int get transcodeCount =>
      countByStatus(FlacAuthenticityStatus.lossyTranscode);
  int get upsampledCount =>
      countByStatus(FlacAuthenticityStatus.upsampledHires);
  int get fakeBitDepthCount =>
      countByStatus(FlacAuthenticityStatus.fakeBitDepth);
  int get corruptedCount => countByStatus(FlacAuthenticityStatus.corrupted);

  FlacAuthenticityState copyWith({
    Map<String, FlacAuthenticityResult>? resultsByPath,
    Set<String>? analyzingPaths,
    bool? isBatchScanning,
    int? batchCompleted,
    int? batchTotal,
    bool? hydrated,
  }) {
    return FlacAuthenticityState(
      resultsByPath: resultsByPath ?? this.resultsByPath,
      analyzingPaths: analyzingPaths ?? this.analyzingPaths,
      isBatchScanning: isBatchScanning ?? this.isBatchScanning,
      batchCompleted: batchCompleted ?? this.batchCompleted,
      batchTotal: batchTotal ?? this.batchTotal,
      hydrated: hydrated ?? this.hydrated,
    );
  }
}

/// Riverpod controller coordinating single-track and batch FLAC authenticity
/// scans backed by [FlacAuthenticityAnalyzer].
class FlacAuthenticityController extends StateNotifier<FlacAuthenticityState> {
  FlacAuthenticityController({
    FlacAuthenticityAnalyzer? analyzer,
  })  : _analyzer = analyzer ?? FlacAuthenticityAnalyzer(),
        super(const FlacAuthenticityState()) {
    unawaited(_hydrate());
  }

  final FlacAuthenticityAnalyzer _analyzer;
  FlacAnalysisCancelToken? _batchToken;

  FlacAuthenticityAnalyzer get analyzer => _analyzer;

  Future<void> _hydrate() async {
    await _analyzer.ensureHydrated();
    if (!mounted) return;
    state = state.copyWith(
      resultsByPath: Map<String, FlacAuthenticityResult>.unmodifiable(
        _analyzer.cachedResultsByPath,
      ),
      hydrated: true,
    );
  }

  /// Analyzes a single local `.flac` file on a background isolate.
  Future<FlacAuthenticityResult?> analyzeFile(
    String filePath, {
    FlacIntegrityMode mode = FlacIntegrityMode.fast,
    bool forceRefresh = false,
  }) async {
    if (filePath.isEmpty || kIsWeb) return null;
    if (!mounted) return null;

    final nextAnalyzing = <String>{...state.analyzingPaths, filePath};
    state = state.copyWith(analyzingPaths: nextAnalyzing);

    try {
      final result = await _analyzer.analyzeFile(
        filePath,
        mode: mode,
        forceRefresh: forceRefresh,
      );
      if (!mounted) return result;
      final updatedResults = <String, FlacAuthenticityResult>{
        ...state.resultsByPath,
        filePath: result,
      };
      final doneAnalyzing = <String>{...state.analyzingPaths}..remove(filePath);
      state = state.copyWith(
        resultsByPath: Map<String, FlacAuthenticityResult>.unmodifiable(
          updatedResults,
        ),
        analyzingPaths: doneAnalyzing,
        hydrated: true,
      );
      return result;
    } catch (_) {
      if (mounted) {
        final doneAnalyzing = <String>{...state.analyzingPaths}
          ..remove(filePath);
        state = state.copyWith(analyzingPaths: doneAnalyzing);
      }
      return null;
    }
  }

  /// Scans a list of `.flac` files with bounded concurrency and live progress.
  Future<void> scanBatch(
    List<String> flacPaths, {
    FlacIntegrityMode mode = FlacIntegrityMode.fast,
    bool forceRefresh = false,
  }) async {
    if (kIsWeb || flacPaths.isEmpty || state.isBatchScanning) return;

    final uniquePaths = flacPaths
        .where((p) => p.toLowerCase().endsWith('.flac'))
        .toSet()
        .toList(growable: false);
    if (uniquePaths.isEmpty) return;

    final token = FlacAnalysisCancelToken();
    _batchToken = token;

    state = state.copyWith(
      isBatchScanning: true,
      batchCompleted: 0,
      batchTotal: uniquePaths.length,
    );

    try {
      await _analyzer.analyzeBatch(
        uniquePaths,
        mode: mode,
        forceRefresh: forceRefresh,
        cancelToken: token,
        onProgress: (completed, total, path, result) {
          if (!mounted) return;
          final updated = <String, FlacAuthenticityResult>{
            ...state.resultsByPath,
            path: result,
          };
          state = state.copyWith(
            resultsByPath: Map<String, FlacAuthenticityResult>.unmodifiable(
              updated,
            ),
            batchCompleted: completed,
            batchTotal: total,
          );
        },
      );
    } finally {
      if (identical(_batchToken, token)) {
        _batchToken = null;
      }
      if (mounted) {
        state = state.copyWith(isBatchScanning: false);
      }
    }
  }

  /// Cancels any active batch scan cleanly.
  void cancelBatchScan() {
    _batchToken?.cancel();
    _batchToken = null;
    if (mounted && state.isBatchScanning) {
      state = state.copyWith(isBatchScanning: false);
    }
  }

  /// Clears all cached authenticity results.
  Future<void> clearCache() async {
    await _analyzer.clearCache();
    if (!mounted) return;
    state = state.copyWith(
      resultsByPath: const <String, FlacAuthenticityResult>{},
    );
  }

  @override
  void dispose() {
    _batchToken?.cancel();
    _analyzer.dispose();
    super.dispose();
  }
}
