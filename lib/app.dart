import 'dart:async';

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:just_audio/just_audio.dart' show AudioPlayer;
import 'package:lottie/lottie.dart';
import 'package:material_ui/material_ui.dart';

import 'core/models/app_ui_style.dart';
import 'core/models/music_style.dart';
import 'core/providers/skift_providers.dart';
import 'core/security/app_access_service.dart';
import 'core/theme/skift_scroll_behavior.dart';
import 'core/theme/skift_theme.dart';
import 'core/theme/ui_dpi_scale_scope.dart';
import 'features/onboarding/intro_screen.dart';
import 'features/onboarding/onboarding_transition.dart';
import 'features/player/player_visibility.dart';
import 'features/player/widgets/connect_device_sheet.dart';
import 'features/security/app_access_locked_screen.dart';
import 'features/shell/mobile_shell.dart';
import 'features/splash/skift_splash_screen.dart';
import 'shared/widgets/jigg_icon.dart';

class SkiftApp extends ConsumerStatefulWidget {
  const SkiftApp({
    super.key,
    this.localeResolver,
    this.appBuilderWrapper,
    this.showColdStartSplash = false,
    this.preloadedSplashComposition,
    this.onSplashCompleted,
  });

  final Locale? Function(BuildContext context)? localeResolver;
  final Widget Function(BuildContext context, Widget child)? appBuilderWrapper;
  final bool showColdStartSplash;
  final LottieComposition? preloadedSplashComposition;
  final VoidCallback? onSplashCompleted;

  @override
  ConsumerState<SkiftApp> createState() => _SkiftAppState();
}

class _SkiftAppState extends ConsumerState<SkiftApp>
    with WidgetsBindingObserver {
  final GlobalKey<NavigatorState> _navigatorKey = GlobalKey<NavigatorState>();
  final _playerRoutes = PlayerRouteObserver();
  bool _isAppForeground = true;
  bool? _lastHideStatusBar;
  bool _permissionsRequested = false;

  void _requestStartupPermissionsOnce() {
    if (_permissionsRequested || !mounted) return;
    _permissionsRequested = true;
    unawaited(
      ref.read(startupPermissionsServiceProvider).requestOnFirstLaunch(),
    );
  }

  void _syncSystemUiMode(bool hideStatusBar) {
    if (_lastHideStatusBar == hideStatusBar) return;
    _lastHideStatusBar = hideStatusBar;
    unawaited(
      SystemChrome.setEnabledSystemUIMode(
        hideStatusBar
            ? SystemUiMode.immersiveSticky
            : SystemUiMode.edgeToEdge,
      ).catchError((_) {}),
    );
  }
  final Map<
      (
        Brightness,
        bool,
        AppUiStyle,
        MinxM3eVariant,
        MinxM3eColorScheme,
        bool,
        AppColorScheme,
        MinimalFeatureColor,
        MinimalFeatureColor,
        AppFontFamily,
        AppIconFamily,
      ),
      ThemeData> _themeCache = <(
    Brightness,
    bool,
    AppUiStyle,
    MinxM3eVariant,
    MinxM3eColorScheme,
    bool,
    AppColorScheme,
    MinimalFeatureColor,
    MinimalFeatureColor,
    AppFontFamily,
    AppIconFamily,
  ), ThemeData>{};

  ThemeData _resolveTheme({
    required Brightness brightness,
    required bool minimal,
    AppUiStyle uiStyle = AppUiStyle.classic,
    MinxM3eVariant minxM3eVariant = MinxM3eVariant.minimalX,
    MinxM3eColorScheme minxM3eColorScheme = MinxM3eColorScheme.iris,
    bool minxMinimalXExpressiveIcons = false,
    required AppColorScheme colorScheme,
    required MinimalFeatureColor minimalToggleColor,
    required MinimalFeatureColor minimalAudioOutputColor,
    required AppFontFamily fontFamily,
    required AppIconFamily iconFamily,
  }) {
    final key = (
      brightness,
      minimal,
      uiStyle,
      minxM3eVariant,
      minxM3eColorScheme,
      minxMinimalXExpressiveIcons,
      colorScheme,
      minimalToggleColor,
      minimalAudioOutputColor,
      fontFamily,
      iconFamily,
    );
    return _themeCache.putIfAbsent(
      key,
      () => brightness == Brightness.dark
          ? SkiftTheme.dark(
              minimal: minimal,
              uiStyle: uiStyle,
              minxM3eVariant: minxM3eVariant,
              minxM3eColorScheme: minxM3eColorScheme,
              minxMinimalXExpressiveIcons: minxMinimalXExpressiveIcons,
              colorScheme: colorScheme,
              minimalToggleColor: minimalToggleColor,
              minimalAudioOutputColor: minimalAudioOutputColor,
              fontFamily: fontFamily,
              iconFamily: iconFamily,
            )
          : SkiftTheme.light(
              minimal: minimal,
              uiStyle: uiStyle,
              minxM3eVariant: minxM3eVariant,
              minxM3eColorScheme: minxM3eColorScheme,
              minxMinimalXExpressiveIcons: minxMinimalXExpressiveIcons,
              colorScheme: colorScheme,
              minimalToggleColor: minimalToggleColor,
              minimalAudioOutputColor: minimalAudioOutputColor,
              fontFamily: fontFamily,
              iconFamily: iconFamily,
            ),
    );
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final life = WidgetsBinding.instance.lifecycleState;
    _isAppForeground = life == null || life == AppLifecycleState.resumed;
    AudioPlayer.isAppInBackground = !_isAppForeground;
    if (!widget.showColdStartSplash) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        widget.onSplashCompleted?.call();
        _requestStartupPermissionsOnce();
      });
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);
    final nextForeground = state == AppLifecycleState.resumed;
    AudioPlayer.isAppInBackground = !nextForeground;
    if (nextForeground != _isAppForeground && mounted) {
      setState(() => _isAppForeground = nextForeground);
    }
    final accessGateEnabled = ref.read(appAccessGateEnabledProvider);
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached) {
      if (accessGateEnabled &&
          (state == AppLifecycleState.paused ||
              state == AppLifecycleState.detached)) {
        ref.read(appAccessProvider.notifier).onAppPaused();
      }
      unawaited(ref.read(authProvider.notifier).flushPendingAutoSync());
      unawaited(ref.read(audioControllerProvider.notifier).sessions.flush());
    } else if (state == AppLifecycleState.resumed) {
      unawaited(ref.read(authProvider.notifier).reconcileCloudOnResume());
      if (accessGateEnabled) {
        unawaited(ref.read(appAccessProvider.notifier).onAppResumed());
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final accessGateEnabled = ref.watch(appAccessGateEnabledProvider);
    AppAccessState? accessState;
    if (accessGateEnabled) {
      ref.listen<AppAccessState>(appAccessProvider, (prev, next) {
        if (next.isBlocked && prev?.isBlocked != true) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            _navigatorKey.currentState?.popUntil((route) => route.isFirst);
          });
        }
      });
      accessState = ref.watch(appAccessProvider);
    }
    final musicStyle = ref.watch(musicStyleProvider);
    final themeMode = ref.watch(themeModeProvider);
    final minimalScheme = ref.watch(
      appSettingsProvider.select((s) => s.minimalColorScheme),
    );
    final minimalToggleColor = ref.watch(
      appSettingsProvider.select((s) => s.minimalToggleColor),
    );
    final minimalAudioOutputColor = ref.watch(
      appSettingsProvider.select((s) => s.minimalAudioOutputColor),
    );
    final colorScheme = ref.watch(
      appSettingsProvider.select((s) => s.colorScheme),
    );
    final uiStyle = ref.watch(
      appSettingsProvider.select((s) => s.uiStyle),
    );
    final minxM3eVariant = ref.watch(
      appSettingsProvider.select((s) => s.minxM3eVariant),
    );
    final minxM3eColorScheme = ref.watch(
      appSettingsProvider.select((s) => s.minxM3eColorScheme),
    );
    final minxMinimalXExpressiveIcons = ref.watch(
      appSettingsProvider.select((s) => s.minxMinimalXExpressiveIcons),
    );
    final fontFamily = ref.watch(
      appSettingsProvider.select((s) => s.fontFamily),
    );
    final screenSize = ref.watch(
      appSettingsProvider.select((s) => s.screenSize),
    );
    final fontSize = ref.watch(
      appSettingsProvider.select((s) => s.appleXFontSize),
    );
    final iconFamily = ref.watch(
      appSettingsProvider.select((s) => s.iconFamily),
    );
    final hideStatusBar = ref.watch(
      appSettingsProvider.select((s) => s.miscHideStatusBar),
    );
    final reduceMotion = ref.watch(
      appSettingsProvider.select((s) => s.reduceMotion),
    );
    _syncSystemUiMode(hideStatusBar);
    final onboardingDone = ref.watch(onboardingCompletedProvider);

    final resolvedLightTheme = _resolveTheme(
      brightness: Brightness.light,
      minimal: minimalScheme,
      uiStyle: uiStyle,
      minxM3eVariant: minxM3eVariant,
      minxM3eColorScheme: minxM3eColorScheme,
      minxMinimalXExpressiveIcons: minxMinimalXExpressiveIcons,
      colorScheme: colorScheme,
      minimalToggleColor: minimalToggleColor,
      minimalAudioOutputColor: minimalAudioOutputColor,
      fontFamily: fontFamily,
      iconFamily: iconFamily,
    );
    final resolvedDarkTheme = _resolveTheme(
      brightness: Brightness.dark,
      minimal: minimalScheme,
      uiStyle: uiStyle,
      minxM3eVariant: minxM3eVariant,
      minxM3eColorScheme: minxM3eColorScheme,
      minxMinimalXExpressiveIcons: minxMinimalXExpressiveIcons,
      colorScheme: colorScheme,
      minimalToggleColor: minimalToggleColor,
      minimalAudioOutputColor: minimalAudioOutputColor,
      fontFamily: fontFamily,
      iconFamily: iconFamily,
    );

    final motionDisabled = reduceMotion || MediaQuery.disableAnimationsOf(context);
    final destination = AnimatedSwitcher(
      duration: const Duration(milliseconds: 280),
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      child: accessState?.isBlocked == true
          ? AppAccessLockedScreen(
              key: const ValueKey<String>('access_locked_screen'),
              accessState: accessState!,
            )
          : accessState?.isChecking == true
              ? const AppAccessCheckingScreen(
                  key: ValueKey<String>('access_checking_screen'),
                )
              : OnboardingTransition(
                  key: const ValueKey<String>('onboarding_to_home_stage'),
                  onboardingDone: onboardingDone,
                  reduceMotion: motionDisabled,
                  intro: const SkiftIntroScreen(key: Key('intro_screen')),
                  home: SplashHomeFrame(
                    child: MusicStyleScope(
                      // Keep the main AppleX tabs and dock independent of the
                      // music label and artwork preferences on player routes.
                      style: uiStyle.isAppleX ? const MusicStyle() : musicStyle,
                      child: const MobileShell(key: Key('mobile_shell')),
                    ),
                  ),
                ),
    );

    return MaterialApp(
      navigatorKey: _navigatorKey,
      navigatorObservers: [_playerRoutes],
      title: 'Skift',
      debugShowCheckedModeBanner: false,
      scrollBehavior: const SkiftScrollBehavior(),
      locale: widget.localeResolver?.call(context),
      builder: (context, child) {
        final scaled = UiDpiScaleScope(
          scale: screenSize.scale,
          textScale: fontSize.percent / 100,
          child: TickerMode(
            enabled: _isAppForeground,
            child: _GlobalIconButtonSoundScope(
              child: Stack(
                children: [
                  child ?? const SizedBox.shrink(),
                  const PreciseVolumeHudOverlay(),
                ],
              ),
            ),
          ),
        );
        final content = MusicStyleScope(style: musicStyle, child: scaled);
        return widget.appBuilderWrapper != null
            ? widget.appBuilderWrapper!(context, content)
            : content;
      },
      theme: resolvedLightTheme,
      darkTheme: resolvedDarkTheme,
      themeMode: themeMode,
      home: widget.showColdStartSplash
          ? SkiftSplashScreen(
              preloadedComposition: widget.preloadedSplashComposition,
              reduceMotion: motionDisabled,
              onCompleted: () {
                final onRevealed = widget.onSplashCompleted;
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  onRevealed?.call();
                  _requestStartupPermissionsOnce();
                });
              },
              child: destination,
            )
          : destination,
    );
  }
}

/// Captures taps on standard Material buttons (`IconButton`, `ElevatedButton`,
/// `TextButton`, etc.) across the entire app so tactile click sounds fire
/// consistently whenever `AppSettingsState.soundsEnabled` is true without
/// interfering with gesture arenas or double-firing alongside `JiggFeedback`.
class _GlobalIconButtonSoundScope extends StatefulWidget {
  const _GlobalIconButtonSoundScope({required this.child});

  final Widget child;

  @override
  State<_GlobalIconButtonSoundScope> createState() =>
      _GlobalIconButtonSoundScopeState();
}

class _GlobalIconButtonSoundScopeState
    extends State<_GlobalIconButtonSoundScope> {
  int? _activePointer;
  Offset? _downPos;
  int _downMs = 0;

  @override
  Widget build(BuildContext context) {
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (event) {
        _activePointer = event.pointer;
        _downPos = event.position;
        _downMs = DateTime.now().millisecondsSinceEpoch;
      },
      onPointerUp: (event) {
        if (_activePointer == event.pointer && _downPos != null) {
          final moved = (event.position - _downPos!).distance;
          final elapsed = DateTime.now().millisecondsSinceEpoch - _downMs;
          if (moved <= 14.0 && elapsed <= 420) {
            final hit = HitTestResult();
            RendererBinding.instance.hitTestInView(
              hit,
              event.position,
              event.viewId,
            );
            var hitInteractiveButton = false;
            for (final entry in hit.path) {
              final target = entry.target;
              if (target is RenderSemanticsAnnotations) {
                final props = target.properties;
                if (props.button == true || props.toggled != null) {
                  hitInteractiveButton = true;
                  break;
                }
              }
            }
            if (hitInteractiveButton) {
              scheduleMicrotask(() {
                if (!mounted) return;
                JiggFeedback.playTapFromContext(context);
              });
            }
          }
        }
        _activePointer = null;
        _downPos = null;
      },
      onPointerCancel: (_) {
        _activePointer = null;
        _downPos = null;
      },
      child: widget.child,
    );
  }
}
