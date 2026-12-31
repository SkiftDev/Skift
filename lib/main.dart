import 'dart:async';
import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/foundation.dart' show LicenseRegistry;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lottie/lottie.dart';
import 'package:material_ui/material_ui.dart';

import 'app.dart';
import 'core/audio/skift_audio_handler.dart';
import 'core/auth/auth_models.dart';
import 'core/auth/skift_auth_service.dart';
import 'core/cloud/skift_cloud_sync_service.dart';
import 'core/config/app_config.dart';
import 'core/config/skift_licenses.dart';
import 'core/config/standalone_boot.dart';
import 'core/models/home_feed.dart';
import 'core/models/music_style.dart';
import 'core/network/direct_ytmusic_client.dart';
import 'core/network/home_feed_cache_service.dart';
import 'core/providers/skift_providers.dart';
import 'features/splash/skift_splash_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  LicenseRegistry.addLicense(skiftLicenses);
  // Guard against unhandled framework or background async errors terminating
  // release builds during rapid stream/track transitions.
  FlutterError.onError = (FlutterErrorDetails details) {
    FlutterError.presentError(details);
  };
  PlatformDispatcher.instance.onError = (Object error, StackTrace stack) {
    debugPrint('Uncaught platform error: $error\n$stack');
    return true;
  };
  // Keep decoded downsampled track covers warm in RAM without thrashing GPU
  // textures or causing memory/thermal pressure on mid-range mobile devices.
  PaintingBinding.instance.imageCache
    ..maximumSize = 140
    ..maximumSizeBytes = 48 << 20;
  unawaited(SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge));
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      systemNavigationBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
      systemNavigationBarIconBrightness: Brightness.light,
      statusBarBrightness: Brightness.dark,
    ),
  );

  final homeFeedCache = HomeFeedCacheService();
  final appConfig = SkiftAppConfig.initial();
  final authService = SkiftAuthService.cloud(config: appConfig);
  final cloudSync = SkiftCloudSyncService(config: appConfig);

  // Start Android MediaBrowserService / audio_service initialization in the
  // background immediately WITHOUT blocking Frame 1.
  final audioHandlerFuture = SkiftAudioHandler.init();

  // Hydrate ONLY pure local storage state + preload the lightweight cold-start
  // Lottie composition in parallel (zero network, zero beta gate, zero
  // AudioService bind) so Frame 1 renders the splash animation instantaneously.
  final localBootResults = await Future.wait<Object?>(<Future<Object?>>[
    OnboardingNotifier.loadSavedValue(),
    authService.hydrateSessionFast(),
    StandaloneBootPlan.readPersistedOfflineMode(),
    homeFeedCache.preloadCachedLocal(),
    preloadLauncherSplash(),
    MusicStyleController.load(),
    AppSettingsNotifier.loadDisableSplashAnimation(),
  ]);
  final seenIntro = (localBootResults[0] as bool?) ?? false;
  final initialSession = localBootResults[1] as AuthSession?;
  final offlineMode = (localBootResults[2] as bool?) ?? false;
  final rawPreloadedFeed =
      (localBootResults[3] as Map<PreferredSoundSource, PulseFeedData>?) ??
          const <PreferredSoundSource, PulseFeedData>{};
  final preloadedSplash = localBootResults[4] as LottieComposition?;
  final disableSplashAnimation = (localBootResults[6] as bool?) ?? false;

  final bootPlan = StandaloneBootPlan.resolve(
    offlineMode: offlineMode,
    hasStoredSession: initialSession != null,
  );
  final preloadedHomeFeed = bootPlan.shouldPreloadOnlineFeed
      ? rawPreloadedFeed
      : const <PreferredSoundSource, PulseFeedData>{};

  final revealed = Completer<void>();
  final container = ProviderContainer(
    overrides: [
      startupRevealProvider.overrideWithValue(revealed.future),
      musicStyleProvider.overrideWith(
        (ref) => MusicStyleController(localBootResults[5] as MusicStyle),
      ),
      homeFeedCacheServiceProvider.overrideWithValue(homeFeedCache),
      if (preloadedHomeFeed.isNotEmpty)
        initialOnlineCachedHomeFeedProvider
            .overrideWithValue(preloadedHomeFeed),
      onboardingCompletedProvider.overrideWith(
        (ref) => OnboardingNotifier(initialValue: seenIntro),
      ),
      authServiceProvider.overrideWithValue(authService),
      cloudSyncServiceProvider.overrideWithValue(cloudSync),
      authProvider.overrideWith(
        (ref) => AuthController(
          authService,
          cloudSync: cloudSync,
          onCloudStatePulled: () => reloadAllCloudSyncedProviders(ref),
          initialSession: initialSession,
          autoHydrate: false,
        ),
      ),
    ],
  );

  runApp(
    UncontrolledProviderScope(
      container: container,
      child: SkiftApp(
        showColdStartSplash: !disableSplashAnimation,
        onSplashCompleted: () {
          if (revealed.isCompleted) return;
          revealed.complete();
          if (!offlineMode) unawaited(DirectYtMusicClient.prewarmAfterStartup());
        },
        preloadedSplashComposition:
            disableSplashAnimation ? null : preloadedSplash,
      ),
    ),
  );

  // Attach MediaSession / lockscreen handler as soon as AudioService finishes
  // binding in the background.
  unawaited(
    audioHandlerFuture.then((handler) {
      if (handler != null) {
        container
            .read(audioControllerProvider.notifier)
            .attachAudioHandler(handler);
      }
    }).catchError((_) {}),
  );

  // Reconciliation can invalidate many providers. Keep it outside both
  // the animation and the first visible Home frame.
  if (bootPlan.shouldReconcileCloudInBackground && initialSession != null) {
    final sessionSnapshot = initialSession;
    unawaited(
      Future<void>(() async {
        await revealed.future;
        final refreshed = await authService.hydrateSession();
        final activeSession = refreshed ?? sessionSnapshot;
        await cloudSync.reconcileOnSessionStart(
          activeSession,
          refreshSession: ({bool forceRefresh = false}) async {
            try {
              return await authService.ensureValidCloudSession(
                activeSession,
                forceRefresh: forceRefresh,
              );
            } catch (_) {
              return activeSession;
            }
          },
        );
      }).catchError((_) {}),
    );
  }
}
