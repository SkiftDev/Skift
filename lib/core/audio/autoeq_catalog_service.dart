import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import '../models/audio_fx_state.dart';
import 'skift_eq_codec.dart';

/// Lightweight index item for a headphone or IEM measurement from the bundled
/// 6,290-model AutoEQ catalog (`assets/autoeq/autoeq_index_v1.json.gz`).
class AutoEqCatalogItem {
  const AutoEqCatalogItem({
    required this.name,
    required this.source,
    required this.target,
    required this.by,
    required this.path,
    required this.model,
    this.preamp,
    this.bands,
  });

  final String name;
  final String source;
  final String target;
  final String by;
  final String path;
  final String model;

  /// Optional bundled offline preamp (dB) from `jaakkopasanen/AutoEq` FixedBandEQ.
  final double? preamp;

  /// Optional bundled offline 10-band ISO peaking gains (`31..16k Hz`, Q=1.41).
  final List<double>? bands;

  bool get hasEmbeddedCurve => bands != null && bands!.length == 10;

  String get displayAttribution {
    if (by.isNotEmpty) return by;
    if (target.isNotEmpty) return '$source · $target';
    return source;
  }

  String get cacheKey => path.isNotEmpty ? path : '$source/$model';

  factory AutoEqCatalogItem.fromJson(Map<String, dynamic> json) {
    final name =
        (json['name'] ?? json['n'] ?? json['model'] ?? '').toString().trim();
    final source = (json['source'] ?? json['s'] ?? '').toString().trim();
    final target = (json['target'] ?? json['t'] ?? '').toString().trim();
    final by = (json['by'] ?? '').toString().trim();
    final path = (json['path'] ?? json['p'] ?? '').toString().trim();
    final model = (json['model'] ?? json['m'] ?? name).toString().trim();
    final rawPreamp = json['preamp'] ?? json['pa'];
    final preamp =
        rawPreamp is num ? rawPreamp.toDouble().clamp(-24.0, 12.0) : null;
    final rawBands = json['bands'] ?? json['b'];
    List<double>? bands;
    if (rawBands is List && rawBands.length == 10) {
      bands = rawBands
          .map((v) => v is num ? v.toDouble().clamp(-12.0, 12.0) : 0.0)
          .toList(growable: false);
    }
    return AutoEqCatalogItem(
      name: name,
      source: source,
      target: target,
      by: by,
      path: path,
      model: model,
      preamp: preamp,
      bands: bands,
    );
  }
}

/// Result of searching the offline 6,290-model AutoEQ index.
class AutoEqSearchResult {
  const AutoEqSearchResult({
    required this.totalCatalogCount,
    required this.matchedCount,
    required this.items,
  });

  final int totalCatalogCount;
  final int matchedCount;
  final List<AutoEqCatalogItem> items;
}

/// Result of resolving a headphone/IEM AutoEQ profile.
class AutoEqProfileResolution {
  const AutoEqProfileResolution({
    this.entry,
    this.fromOfflineCache = false,
    this.error,
  });

  final AutoEqEntry? entry;
  final bool fromOfflineCache;
  final String? error;

  bool get ok => entry != null;
}

/// Pre-lowercased catalog entry for zero-allocation offline search.
class _IndexedAutoEqItem {
  const _IndexedAutoEqItem({
    required this.item,
    required this.nameLower,
    required this.haystackLower,
  });

  final AutoEqCatalogItem item;
  final String nameLower;
  final String haystackLower;
}

List<_IndexedAutoEqItem> _parseGzippedAutoEqIndex(Uint8List rawBytes) {
  final jsonStr = utf8.decode(gzip.decode(rawBytes));
  final decoded = jsonDecode(jsonStr);
  if (decoded is! List) return const <_IndexedAutoEqItem>[];
  final parsed = <_IndexedAutoEqItem>[];
  for (final raw in decoded) {
    if (raw is Map<String, dynamic>) {
      final item = AutoEqCatalogItem.fromJson(raw);
      if (item.name.isNotEmpty && item.path.isNotEmpty) {
        final nameLower = item.name.toLowerCase();
        parsed.add(
          _IndexedAutoEqItem(
            item: item,
            nameLower: nameLower,
            haystackLower:
                '$nameLower ${item.source.toLowerCase()} ${item.target.toLowerCase()} ${item.by.toLowerCase()}',
          ),
        );
      }
    }
  }
  return parsed;
}

List<_IndexedAutoEqItem> _indexAutoEqItems(List<AutoEqCatalogItem> items) {
  return items.map(
    (item) {
      final nameLower = item.name.toLowerCase();
      return _IndexedAutoEqItem(
        item: item,
        nameLower: nameLower,
        haystackLower:
            '$nameLower ${item.source.toLowerCase()} ${item.target.toLowerCase()} ${item.by.toLowerCase()}',
      );
    },
  ).toList(growable: false);
}

/// Offline-first AutoEQ Calibration service ported from Skift Web
/// (`includes/audio_features.php` + `assets/js/audio-hub.js` + `jaakkopasanen/AutoEq`):
///
/// - Bundles the complete 6,290-model AutoEQ index offline (`75.5 KB` gzip asset)
///   so searching headphones & IEMs works instantaneously with zero internet.
/// - Includes built-in offline curves for popular reference headphones/IEMs and
///   permanently caches every fetched `ParametricEQ.txt` profile on disk so
///   previously applied models work 100% offline forever.
/// - Evaluates arbitrary `PK` / `LSC` / `HSC` parametric biquad filters into the
///   exact 10 ISO frequencies (`32..16k Hz`) driven by `SkiftDspCore.kt`.
/// - Supports 100% offline `Paste Custom ParametricEQ.txt` parsing & calibration.
class AutoEqCatalogService {
  AutoEqCatalogService({
    Dio? dio,
    Future<List<AutoEqCatalogItem>> Function()? indexLoader,
    Future<Directory> Function()? storageDirProvider,
  })  : _dio = dio ??
            Dio(
              BaseOptions(
                connectTimeout: const Duration(seconds: 7),
                receiveTimeout: const Duration(seconds: 9),
                followRedirects: true,
                validateStatus: (s) => s != null && s < 500,
              ),
            ),
        _indexLoader = indexLoader,
        _storageDirProvider = storageDirProvider;

  static const String assetIndexPath = 'assets/autoeq/autoeq_index_v1.json.gz';
  static const String repoRawBase =
      'https://raw.githubusercontent.com/jaakkopasanen/AutoEq/master';

  /// Exact 10 ISO center frequencies matching `SkiftDspCore.kt::EQ_FREQS_HZ`.
  static const List<double> isoBandFreqsHz = <double>[
    32.0,
    64.0,
    125.0,
    250.0,
    500.0,
    1000.0,
    2000.0,
    4000.0,
    8000.0,
    16000.0,
  ];

  static const List<String> _popularPatterns = <String>[
    'sony wh-1000xm',
    'airpods pro',
    'sennheiser hd 600',
    'sennheiser hd 650',
    'audio-technica ath-m50x',
    'beyerdynamic dt 770',
    'moondrop',
    'kz ',
    'bose quietcomfort',
    'apple earpods',
    'samsung galaxy buds',
    'hyperx cloud',
  ];

  /// Built-in offline Harman compensation curves for flagship headphones & IEMs
  /// (keyed by lowercase model name) so top models apply immediately with zero
  /// internet even before any online profile download.
  static const Map<String, ({double preamp, List<double> bands})>
      _builtinOfflineCurves = <String, ({double preamp, List<double> bands})>{
    'sony wh-1000xm5': (
      preamp: -3.2,
      bands: <double>[-1.5, -3.5, -4.0, -2.0, 0.5, 1.0, 2.0, 3.0, 2.0, 1.5],
    ),
    'sony wh-1000xm4': (
      preamp: -3.6,
      bands: <double>[-2.0, -4.2, -4.5, -2.5, 0.4, 0.8, 2.4, 3.2, 2.5, 1.2],
    ),
    'sony wh-1000xm3': (
      preamp: -3.8,
      bands: <double>[-2.2, -4.5, -4.8, -2.8, 0.2, 0.9, 2.5, 3.5, 2.2, 1.4],
    ),
    'apple airpods pro 2': (
      preamp: -2.0,
      bands: <double>[1.5, 0.5, -1.0, -0.5, 0.5, 0.5, 1.5, 1.0, -0.5, 2.0],
    ),
    'apple airpods pro': (
      preamp: -2.4,
      bands: <double>[2.0, 1.0, -0.8, -0.4, 0.6, 0.8, 1.8, 1.4, -0.8, 1.8],
    ),
    'apple airpods max': (
      preamp: -2.6,
      bands: <double>[1.2, 0.4, -1.2, -0.8, 0.4, 0.6, 1.8, 2.4, -0.5, 1.5],
    ),
    'moondrop chu ii': (
      preamp: -1.8,
      bands: <double>[1.5, 1.0, 0.0, -0.5, 0.5, 0.0, -0.5, -1.5, -2.0, 1.5],
    ),
    'moondrop chu': (
      preamp: -2.2,
      bands: <double>[2.5, 1.8, 0.6, -0.2, 0.4, 0.0, -0.8, -1.8, -1.2, 1.4],
    ),
    'moondrop aria': (
      preamp: -1.9,
      bands: <double>[1.2, 0.6, -0.4, -0.6, 0.3, 0.2, -0.4, -1.2, -1.0, 1.2],
    ),
    'sennheiser hd 600': (
      preamp: -5.0,
      bands: <double>[5.0, 3.5, 1.5, -0.5, -0.5, -0.5, 0.0, 1.5, 1.0, 1.5],
    ),
    'sennheiser hd 650': (
      preamp: -5.2,
      bands: <double>[5.4, 3.8, 1.2, -1.0, -0.6, -0.4, 0.6, 2.0, 1.4, 1.8],
    ),
    'audio-technica ath-m50x': (
      preamp: -3.0,
      bands: <double>[-0.8, -2.2, -1.8, 0.4, 0.6, 0.2, -1.0, -1.4, -1.8, 1.0],
    ),
    'beyerdynamic dt 770 pro 80 ohm': (
      preamp: -3.5,
      bands: <double>[1.4, 0.6, -1.0, 1.2, 0.8, 0.4, 0.8, -2.2, -4.5, -1.5],
    ),
    'beyerdynamic dt 770 pro 250 ohm': (
      preamp: -3.6,
      bands: <double>[1.6, 0.8, -0.8, 1.0, 0.6, 0.4, 1.0, -2.0, -4.8, -1.8],
    ),
    'samsung galaxy buds2 pro': (
      preamp: -2.0,
      bands: <double>[0.8, 0.2, -0.6, -0.4, 0.4, 0.2, -0.6, -1.8, -1.4, 1.2],
    ),
    'bose quietcomfort 45': (
      preamp: -2.8,
      bands: <double>[0.6, -1.4, -2.2, -1.0, 0.6, 0.8, 1.2, 0.4, -2.2, 1.0],
    ),
    'jbl tune beam 2': (
      preamp: -1.5,
      bands: <double>[-3.0, -2.6, -2.0, -0.6, -1.0, 0.5, -0.3, -0.4, 1.8, -3.0],
    ),
  };

  final Dio _dio;
  final Future<List<AutoEqCatalogItem>> Function()? _indexLoader;
  final Future<Directory> Function()? _storageDirProvider;

  List<AutoEqCatalogItem>? _catalog;
  List<_IndexedAutoEqItem>? _indexedCatalog;
  List<AutoEqCatalogItem>? _cachedFeatured;
  Future<List<AutoEqCatalogItem>>? _loadingCatalog;
  final Map<String, AutoEqEntry> _diskCachedProfiles = <String, AutoEqEntry>{};
  bool _diskCacheLoaded = false;

  bool get isCatalogLoaded => _catalog != null;

  int get loadedCatalogCount => _catalog?.length ?? 0;

  static bool get _canUseBackgroundIsolate {
    if (kIsWeb) return false;
    try {
      return !Platform.environment.containsKey('FLUTTER_TEST');
    } catch (_) {
      return false;
    }
  }

  void _storeIndexedCatalog(List<_IndexedAutoEqItem> indexed) {
    _indexedCatalog = indexed;
    final items = indexed.map((e) => e.item).toList(growable: false);
    _catalog = items;

    final featured = <AutoEqCatalogItem>[];
    for (final e in indexed) {
      for (final pat in _popularPatterns) {
        if (e.nameLower.contains(pat)) {
          featured.add(e.item);
          break;
        }
      }
      if (featured.length >= 80) break;
    }
    _cachedFeatured =
        featured.isNotEmpty ? featured : items.take(80).toList(growable: false);
  }

  bool isCachedOffline(AutoEqCatalogItem item) {
    if (item.hasEmbeddedCurve) return true;
    if (_diskCachedProfiles.containsKey(item.cacheKey)) return true;
    return _lookupBuiltinCurve(item.name) != null ||
        _lookupBuiltinCurve(item.model) != null;
  }

  static ({double preamp, List<double> bands})? _lookupBuiltinCurve(
    String name,
  ) {
    final clean = name.trim().toLowerCase();
    if (clean.isEmpty) return null;
    final exact = _builtinOfflineCurves[clean];
    if (exact != null) return exact;
    // Strip measurement suffixes like "(ANC On)" or "(earpads)"
    final stripped = clean.replaceAll(RegExp(r'\s*\([^)]*\)\s*$'), '').trim();
    return _builtinOfflineCurves[stripped];
  }

  /// Loads the bundled 6,290-model AutoEQ index from Flutter assets (100% offline).
  /// Runs gzip decompression, JSON decoding, and lowercase indexing on a
  /// background isolate on native platforms so modal animations never drop frames.
  Future<List<AutoEqCatalogItem>> loadCatalog() async {
    if (_catalog != null) return _catalog!;
    if (_loadingCatalog != null) return _loadingCatalog!;

    _loadingCatalog = () async {
      try {
        if (_indexLoader != null) {
          final loaded = await _indexLoader();
          _storeIndexedCatalog(_indexAutoEqItems(loaded));
          return _catalog!;
        }
        final data = await rootBundle.load(assetIndexPath);
        final rawBytes = data.buffer.asUint8List(
          data.offsetInBytes,
          data.lengthInBytes,
        );
        final indexed = _canUseBackgroundIsolate
            ? await compute(_parseGzippedAutoEqIndex, rawBytes)
            : _parseGzippedAutoEqIndex(rawBytes);
        if (indexed.isNotEmpty) {
          _storeIndexedCatalog(indexed);
          return _catalog!;
        }
      } catch (_) {
        // Safe fallback to built-in default profiles if asset unavailable
      }
      final fallback = AutoEqEntry.defaultProfiles
          .map(
            (e) => AutoEqCatalogItem(
              name: e.model,
              source: e.source,
              target: 'over-ear',
              by: e.source,
              path: e.path,
              model: e.model,
            ),
          )
          .toList(growable: false);
      _storeIndexedCatalog(_indexAutoEqItems(fallback));
      return _catalog!;
    }();

    try {
      return await _loadingCatalog!;
    } finally {
      _loadingCatalog = null;
    }
  }

  /// Synchronous search against the already-loaded in-memory catalog, or `null`
  /// if [loadCatalog] has not finished yet. Lets UI open with zero spinner flash.
  AutoEqSearchResult? trySearchCached(
    String query, {
    int limit = 30,
  }) {
    final indexed = _indexedCatalog;
    if (indexed == null) return null;
    return _searchIndexed(indexed, query, limit: limit);
  }

  AutoEqSearchResult _searchIndexed(
    List<_IndexedAutoEqItem> entries,
    String query, {
    int limit = 30,
  }) {
    final q = query.trim().toLowerCase();
    final safeLimit = limit.clamp(5, 80);

    if (q.isEmpty) {
      final cached = _cachedFeatured ?? const <AutoEqCatalogItem>[];
      final slice =
          cached.length <= safeLimit ? cached : cached.sublist(0, safeLimit);
      return AutoEqSearchResult(
        totalCatalogCount: entries.length,
        matchedCount: entries.length,
        items: slice,
      );
    }

    final tokens = q
        .split(RegExp(r'\s+'))
        .where((t) => t.isNotEmpty)
        .toList(growable: false);
    final scored = <({AutoEqCatalogItem item, int score})>[];
    for (final e in entries) {
      final hay = e.haystackLower;
      var allMatch = true;
      for (final tok in tokens) {
        if (!hay.contains(tok)) {
          allMatch = false;
          break;
        }
      }
      if (!allMatch) continue;
      final lowName = e.nameLower;
      var score = lowName.startsWith(q) ? 100 : (lowName.contains(q) ? 50 : 10);
      if (isCachedOffline(e.item)) score += 15;
      scored.add((item: e.item, score: score));
    }

    scored.sort((a, b) => b.score.compareTo(a.score));
    return AutoEqSearchResult(
      totalCatalogCount: entries.length,
      matchedCount: scored.length,
      items: scored.take(safeLimit).map((s) => s.item).toList(growable: false),
    );
  }

  /// Searches all 6,290 headphones & IEMs locally with zero network requests,
  /// mirroring `handle_autoeq_catalog()` in `includes/audio_features.php`.
  Future<AutoEqSearchResult> searchCatalog(
    String query, {
    int limit = 30,
  }) async {
    await loadCatalog();
    return _searchIndexed(_indexedCatalog!, query, limit: limit);
  }

  /// Resolves an [AutoEqEntry] for [item]:
  /// 1. Permanent local disk cache (instant 0 ms offline).
  /// 2. Direct fetch of `<path>/<model> ParametricEQ.txt` from
  ///    `jaakkopasanen/AutoEq` (when online), parsed & saved permanently to disk.
  /// 3. Built-in curated offline curve fallback (so popular models work offline
  ///    immediately even on first launch).
  Future<AutoEqProfileResolution> resolveProfile(
    AutoEqCatalogItem item, {
    bool offlineMode = false,
  }) async {
    // 1. In-memory cache hit
    final memCached = _diskCachedProfiles[item.cacheKey];
    if (memCached != null) {
      return AutoEqProfileResolution(
        entry: memCached,
        fromOfflineCache: true,
      );
    }

    // 2. Bundled offline FixedBandEQ curve (10-band ISO Q=1.41 from AutoEq)
    if (item.hasEmbeddedCurve) {
      final entry = AutoEqEntry(
        model: item.name,
        source: item.source.isNotEmpty ? item.source : 'AutoEQ',
        path: item.path,
        target: item.target,
        by: item.displayAttribution,
        preamp: item.preamp ?? 0.0,
        bands: item.bands!,
      );
      return AutoEqProfileResolution(
        entry: entry,
        fromOfflineCache: true,
      );
    }

    // 3. Permanent disk cache hit (previously fetched exact ParametricEQ.txt)
    await _hydrateDiskProfileCache();
    final diskCached = _diskCachedProfiles[item.cacheKey];
    if (diskCached != null) {
      return AutoEqProfileResolution(
        entry: diskCached,
        fromOfflineCache: true,
      );
    }

    // 3. Online exact ParametricEQ.txt fetch from jaakkopasanen/AutoEq
    if (!offlineMode &&
        item.path.startsWith('results/') &&
        !item.path.contains('..')) {
      final remote = await _fetchRemoteParametricProfile(item);
      if (remote != null) {
        _diskCachedProfiles[item.cacheKey] = remote;
        await _persistDiskProfileCache();
        return AutoEqProfileResolution(
          entry: remote,
          fromOfflineCache: false,
        );
      }
    }

    // 3. Built-in offline reference curve fallback
    final builtin =
        _lookupBuiltinCurve(item.name) ?? _lookupBuiltinCurve(item.model);
    if (builtin != null) {
      final entry = AutoEqEntry(
        model: item.name,
        source: item.source.isNotEmpty ? item.source : 'AutoEQ',
        path: item.path,
        target: item.target,
        by: item.displayAttribution,
        preamp: builtin.preamp,
        bands: builtin.bands,
      );
      return AutoEqProfileResolution(
        entry: entry,
        fromOfflineCache: true,
      );
    }

    return AutoEqProfileResolution(
      error: offlineMode
          ? 'Offline Mode is on. Connect once to cache "${item.name}", or paste its ParametricEQ.txt below.'
          : 'Could not download ParametricEQ profile for "${item.name}". Check your connection or paste ParametricEQ.txt below.',
    );
  }

  /// Parses user-pasted `ParametricEQ.txt` 100% offline and returns a ready
  /// [AutoEqEntry] with analytically evaluated 10-band ISO DSP gains.
  static AutoEqEntry? buildEntryFromRawParametric(
    String rawText, {
    String name = 'Custom AutoEQ',
    String source = 'Custom ParametricEQ',
    String path = 'custom',
    String target = '',
    String by = '',
  }) {
    final parsed = parseParametricEq(rawText);
    if (parsed.filters.isEmpty) return null;
    final bands = evaluateParametricTo10Bands(
      parsed.filters,
      preamp: parsed.preamp,
    );
    return AutoEqEntry(
      model: name.trim().isNotEmpty ? name.trim() : 'Custom AutoEQ',
      source: source,
      path: path,
      target: target,
      by: by.isNotEmpty ? by : source,
      preamp: parsed.preamp,
      filters: parsed.filters,
      bands: bands,
    );
  }

  static ({double preamp, List<AutoEqParametricFilter> filters})
      parseParametricEq(String text) {
    final preset = SkiftEqCodec.parseEqualizerApoTxt(text);
    return (
      preamp: preset?.preampDb ?? 0.0,
      filters: [
        for (final band
            in preset?.parametricBands ?? const <ParametricEqBand>[])
          AutoEqParametricFilter(
            type: band.type.apoCode,
            freq: band.freqHz,
            gain: band.gainDb,
            q: band.q,
            channel: band.channel,
            enabled: band.enabled,
          ),
      ],
    );
  }

  /// Analytically evaluates the combined RBJ biquad frequency response (in dB)
  /// of [filters] at the 10 ISO center frequencies (`32..16k Hz`) driven by
  /// `SkiftDspCore.kt::autoEqFilters`.
  static List<double> evaluateParametricTo10Bands(
    List<AutoEqParametricFilter> filters, {
    double preamp = 0.0,
    double sampleRate = 48000.0,
  }) {
    if (filters.isEmpty) {
      return const <double>[0, 0, 0, 0, 0, 0, 0, 0, 0, 0];
    }

    final rawDb = List<double>.filled(isoBandFreqsHz.length, 0.0);
    for (final f in filters) {
      if (!f.enabled) continue;
      if (f.gain.abs() < 0.01) continue;
      final coeffs = _rbjCoefficients(f, sampleRate);
      if (coeffs == null) continue;
      for (var i = 0; i < isoBandFreqsHz.length; i++) {
        rawDb[i] += _biquadMagnitudeDb(coeffs, isoBandFreqsHz[i], sampleRate);
      }
    }

    // Preserve relative curve shape without clipping native +/-12 dB DSP bounds
    var maxPeak = 0.0;
    for (final v in rawDb) {
      if (v > maxPeak) maxPeak = v;
    }
    final trim = maxPeak > 11.5 ? (11.5 - maxPeak) : 0.0;
    // Apply a subtle preamp bias only when requested preamp is negative and
    // doesn't double-attenuate already-trimmed curves.
    final effectiveOffset =
        trim < 0 ? trim : (preamp < 0 ? math.max(preamp * 0.25, -2.5) : 0.0);

    return List<double>.generate(
      isoBandFreqsHz.length,
      (i) {
        final v = (rawDb[i] + effectiveOffset).clamp(-12.0, 12.0);
        return double.parse(v.toStringAsFixed(2));
      },
      growable: false,
    );
  }

  static ({
    double b0,
    double b1,
    double b2,
    double a0,
    double a1,
    double a2,
  })? _rbjCoefficients(AutoEqParametricFilter f, double fs) {
    final fc = f.freq.clamp(20.0, fs * 0.45);
    final q = f.q.clamp(0.2, 15.0);
    final a = math.pow(10.0, f.gain / 40.0).toDouble();
    final w0 = 2.0 * math.pi * fc / fs;
    final cosW = math.cos(w0);
    final sinW = math.sin(w0);
    final alpha = sinW / (2.0 * q);

    if (f.type == 'LSC' || f.type == 'LSQ') {
      final twoSqrtAAlpha = 2.0 * math.sqrt(a) * alpha;
      return (
        b0: a * ((a + 1) - (a - 1) * cosW + twoSqrtAAlpha),
        b1: 2 * a * ((a - 1) - (a + 1) * cosW),
        b2: a * ((a + 1) - (a - 1) * cosW - twoSqrtAAlpha),
        a0: (a + 1) + (a - 1) * cosW + twoSqrtAAlpha,
        a1: -2 * ((a - 1) + (a + 1) * cosW),
        a2: (a + 1) + (a - 1) * cosW - twoSqrtAAlpha,
      );
    }
    if (f.type == 'HSC' || f.type == 'HSQ') {
      final twoSqrtAAlpha = 2.0 * math.sqrt(a) * alpha;
      return (
        b0: a * ((a + 1) + (a - 1) * cosW + twoSqrtAAlpha),
        b1: -2 * a * ((a - 1) + (a + 1) * cosW),
        b2: a * ((a + 1) + (a - 1) * cosW - twoSqrtAAlpha),
        a0: (a + 1) - (a - 1) * cosW + twoSqrtAAlpha,
        a1: 2 * ((a - 1) - (a + 1) * cosW),
        a2: (a + 1) - (a - 1) * cosW - twoSqrtAAlpha,
      );
    }
    // Default PK (Peaking EQ)
    return (
      b0: 1.0 + alpha * a,
      b1: -2.0 * cosW,
      b2: 1.0 - alpha * a,
      a0: 1.0 + alpha / a,
      a1: -2.0 * cosW,
      a2: 1.0 - alpha / a,
    );
  }

  static double _biquadMagnitudeDb(
    ({double b0, double b1, double b2, double a0, double a1, double a2}) c,
    double freqHz,
    double fs,
  ) {
    final w = 2.0 * math.pi * freqHz / fs;
    final cos1 = math.cos(w);
    final sin1 = math.sin(w);
    final cos2 = math.cos(2.0 * w);
    final sin2 = math.sin(2.0 * w);

    final numRe = c.b0 + c.b1 * cos1 + c.b2 * cos2;
    final numIm = -(c.b1 * sin1 + c.b2 * sin2);
    final denRe = c.a0 + c.a1 * cos1 + c.a2 * cos2;
    final denIm = -(c.a1 * sin1 + c.a2 * sin2);

    final numMag2 = numRe * numRe + numIm * numIm;
    final denMag2 = denRe * denRe + denIm * denIm;
    if (denMag2 <= 1e-18 || numMag2 <= 1e-18) return 0.0;
    return 10.0 * math.log(numMag2 / denMag2) / math.ln10;
  }

  Future<AutoEqEntry?> _fetchRemoteParametricProfile(
    AutoEqCatalogItem item,
  ) async {
    final cleanPath = item.path.replaceAll(RegExp(r'/+$'), '');
    final modelFolder =
        item.model.isNotEmpty ? item.model : cleanPath.split('/').last;
    final fullRel = '$cleanPath/$modelFolder ParametricEQ.txt';
    final encodedRel = fullRel.split('/').map(Uri.encodeComponent).join('/');
    final url = '$repoRawBase/$encodedRel';

    try {
      final res = await _dio.get<String>(
        url,
        options: Options(
          responseType: ResponseType.plain,
          headers: const <String, String>{'Accept': 'text/plain'},
        ),
      );
      final code = res.statusCode ?? 0;
      final body = res.data ?? '';
      if (code < 200 || code >= 300 || body.length < 20) return null;

      return buildEntryFromRawParametric(
        body,
        name: item.name,
        source: item.source.isNotEmpty ? item.source : 'AutoEQ',
        path: item.path,
        target: item.target,
        by: item.displayAttribution,
      );
    } catch (_) {
      return null;
    }
  }

  Future<File?> _diskCacheFile() async {
    if (kIsWeb) return null;
    try {
      final dir = _storageDirProvider != null
          ? await _storageDirProvider()
          : await getApplicationDocumentsDirectory();
      return File(
        '${dir.path}${Platform.pathSeparator}autoeq_profiles_v1.json',
      );
    } catch (_) {
      return null;
    }
  }

  Future<void> _hydrateDiskProfileCache() async {
    if (_diskCacheLoaded) return;
    _diskCacheLoaded = true;
    try {
      final file = await _diskCacheFile();
      if (file == null || !await file.exists()) return;
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is Map<String, dynamic>) {
        decoded.forEach((key, val) {
          if (val is Map<String, dynamic>) {
            final entry = AutoEqEntry.fromJson(val);
            if (entry.model.isNotEmpty) {
              _diskCachedProfiles[key] = entry;
            }
          }
        });
      }
    } catch (_) {}
  }

  Future<void> _persistDiskProfileCache() async {
    try {
      final file = await _diskCacheFile();
      if (file == null) return;
      final map = <String, dynamic>{};
      _diskCachedProfiles.forEach((k, v) {
        map[k] = v.toJson();
      });
      await file.writeAsString(jsonEncode(map), flush: true);
    } catch (_) {}
  }
}
