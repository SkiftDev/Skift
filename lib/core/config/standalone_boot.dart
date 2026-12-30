import 'package:shared_preferences/shared_preferences.dart';

const String kStandaloneOfflineModeKey = 'skift_offline_mode_v1';

/// Startup execution plan derived from local-only persisted preferences so
/// Skift boots directly into Local Library, USB DAC, and Sound Lab DSP
/// without blocking Frame 1 on remote backends.
class StandaloneBootPlan {
  const StandaloneBootPlan({
    required this.offlineMode,
    required this.shouldPreloadOnlineFeed,
    required this.shouldReconcileCloudInBackground,
    required this.feedPreloadTimeout,
  });

  final bool offlineMode;
  final bool shouldPreloadOnlineFeed;
  final bool shouldReconcileCloudInBackground;
  final Duration feedPreloadTimeout;

  /// Pure planner deciding what startup work may touch the network.
  static StandaloneBootPlan resolve({
    required bool offlineMode,
    required bool hasStoredSession,
  }) {
    if (offlineMode) {
      return const StandaloneBootPlan(
        offlineMode: true,
        shouldPreloadOnlineFeed: false,
        shouldReconcileCloudInBackground: false,
        feedPreloadTimeout: Duration.zero,
      );
    }
    return StandaloneBootPlan(
      offlineMode: false,
      shouldPreloadOnlineFeed: true,
      shouldReconcileCloudInBackground: hasStoredSession,
      feedPreloadTimeout: const Duration(milliseconds: 400),
    );
  }

  /// Reads the user's persisted offline/standalone preference directly from
  /// `SharedPreferences` without touching the network.
  static Future<bool> readPersistedOfflineMode({
    SharedPreferences? prefs,
  }) async {
    try {
      final store = prefs ?? await SharedPreferences.getInstance();
      return store.getBool(kStandaloneOfflineModeKey) ?? false;
    } catch (_) {
      return false;
    }
  }
}
