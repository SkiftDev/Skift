import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/home_feed.dart';
import 'home_connectivity_probe_stub.dart'
    if (dart.library.io) 'home_connectivity_probe_io.dart';

/// Persistent per-source disk cache for the Home music catalog ([PulseFeedData]).
///
/// Designed for instant cold-start rendering *only when internet is available*:
/// - Saves every successful live YT Music or SoundCloud Home feed under a
///   source-scoped `SharedPreferences` key.
/// - On restart, verifies live internet reachability via [checkInternet] before
///   hydrating the cached catalog, so offline devices immediately see the
///   Offline / Local Library state instead of stale unplayable online shelves.
class HomeFeedCacheService {
  HomeFeedCacheService({
    Future<bool> Function()? checkInternet,
    this.maxAge = const Duration(hours: 72),
  }) : _checkInternet = checkInternet ?? probeInternetReachability;

  static const String _kKeyPrefix = 'skift_home_feed_cache_v1_';
  static const String _kOfflineModeKey = 'skift_offline_mode_v1';
  static const String _kPreferredSourceKey = 'skift_preferred_sound_source_v1';

  final Future<bool> Function() _checkInternet;
  final Duration maxAge;

  static String storageKeyFor(PreferredSoundSource source) =>
      '$_kKeyPrefix${source.storageKey}';

  /// Verifies real internet connectivity using the configured reachability probe.
  Future<bool> hasInternet() async {
    try {
      return await _checkInternet();
    } catch (_) {
      return false;
    }
  }

  /// Loads the persisted Home catalog for [source] if valid and within [maxAge].
  /// Returns `null` if absent, corrupt, empty, or expired.
  Future<PulseFeedData?> load(PreferredSoundSource source) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(storageKeyFor(source));
      if (raw == null || raw.isEmpty) return null;
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      return PulseFeedData.tryFromCacheJson(
        Map<String, dynamic>.from(decoded),
        maxAgeMs: maxAge.inMilliseconds,
      );
    } catch (_) {
      return null;
    }
  }

  /// Persists a non-empty, online [feed] to disk for instant display on next launch.
  Future<void> save(PulseFeedData feed) async {
    if (feed.isOffline || feed.isEmpty) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final encoded = jsonEncode(feed.toCacheJson());
      await prefs.setString(storageKeyFor(feed.source), encoded);
    } catch (_) {
      // Non-fatal in restricted storage or test environments.
    }
  }

  /// Clears cached catalog data for [source].
  Future<void> clear(PreferredSoundSource source) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(storageKeyFor(source));
    } catch (_) {}
  }

  /// Zero-network disk cache preload for instant Frame 1 Home rendering.
  /// Never runs a live DNS/TCP connectivity probe before `runApp()`; live
  /// freshness is handled asynchronously by `pulseFeedProvider` after Frame 1.
  Future<Map<PreferredSoundSource, PulseFeedData>> preloadCachedLocal() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final offlineMode = prefs.getBool(_kOfflineModeKey) ?? false;
      if (offlineMode) return const <PreferredSoundSource, PulseFeedData>{};

      final source = PreferredSoundSource.fromStorageKey(
        prefs.getString(_kPreferredSourceKey),
      );
      final cached = await load(source);
      if (cached == null) return const <PreferredSoundSource, PulseFeedData>{};
      return <PreferredSoundSource, PulseFeedData>{source: cached};
    } catch (_) {
      return const <PreferredSoundSource, PulseFeedData>{};
    }
  }

  /// Startup preload helper run in `main()` in parallel with audio/auth init.
  ///
  /// Returns a map containing the cached feed for the saved
  /// [PreferredSoundSource] **only if**:
  /// 1. Offline Mode is NOT enabled,
  /// 2. A valid non-empty cache exists on disk, AND
  /// 3. Live internet connectivity is confirmed.
  Future<Map<PreferredSoundSource, PulseFeedData>> preloadIfOnline() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final offlineMode = prefs.getBool(_kOfflineModeKey) ?? false;
      if (offlineMode) return const <PreferredSoundSource, PulseFeedData>{};

      final source = PreferredSoundSource.fromStorageKey(
        prefs.getString(_kPreferredSourceKey),
      );
      final cachedFuture = load(source);
      final internetFuture = hasInternet();

      final cached = await cachedFuture;
      if (cached == null) return const <PreferredSoundSource, PulseFeedData>{};

      final online = await internetFuture;
      if (!online) return const <PreferredSoundSource, PulseFeedData>{};

      return <PreferredSoundSource, PulseFeedData>{source: cached};
    } catch (_) {
      return const <PreferredSoundSource, PulseFeedData>{};
    }
  }
}
