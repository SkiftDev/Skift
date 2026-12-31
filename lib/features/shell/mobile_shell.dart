import 'package:flutter/gestures.dart' show DragStartBehavior;
import 'dart:async';
import 'dart:ui' show ImageFilter, lerpDouble;

import 'package:flutter/foundation.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:video_player/video_player.dart';

import '../../core/models/music_style.dart';
import '../../core/audio/audio_output_service.dart';
import '../../core/audio/skift_audio_controller.dart';
import '../../core/models/media_track.dart';
import '../../core/models/navigation_bar_style.dart';
import '../../core/models/player_appearance.dart';
import '../../core/providers/skift_providers.dart';
import '../../core/services/window_focus_service.dart';
import '../../core/theme/adaptive_layout.dart';
import '../../core/theme/skift_theme.dart';
import '../../shared/widgets/inline_svg_icons.dart';
import '../../shared/widgets/jigg_icon.dart';
import '../../shared/widgets/skift_liquid_glass_surface.dart';
import '../../shared/widgets/skift_luxury_switch.dart';
import '../../shared/widgets/marquee_text.dart';
import '../../shared/widgets/minx_m3e_kit.dart';
import '../../shared/widgets/pill_glide_indicator.dart';
import '../../shared/widgets/track_artwork.dart';
import '../../shared/widgets/tyfs_icons.dart';
import '../boombox/boombox_mode.dart';
import '../deck/deck_screen.dart';
import '../deck/widgets/sound_lab_minimal_widgets.dart';
import '../explore/explore_screen.dart';
import '../explore/widgets/library_motion.dart';
import '../player/now_playing_sheet.dart';
import '../player/widgets/connect_device_sheet.dart';
import '../player/widgets/mini_player_cover_anchor.dart';
import '../pulse/pulse_screen.dart';
import '../search/widgets/apple_x_search_view.dart' show appleXSearchCovers;
import '../search/widgets/ytm_artist_channel_sheet.dart';
import '../search/ytm_search_screen.dart';
import '../tuner/tuner_screen.dart';
import '../tuner/widgets/apple_x_radio_view.dart' show appleXRadioCovers;
import 'widgets/apple_x_dock.dart';

/// Root mobile shell uniting:
/// - Lazy-mounted, TickerMode-isolated tabs (off-screen tabs never burn frame
///   tickers or repaint while scrolling the active tab).
/// - Selective Riverpod subscriptions + ValueListenable progress filament so
///   playback position ticks never rebuild the shell or tab trees.
/// - Zero-stall translucent frosted dock + YT Music Mini-Player wrapped in
///   RepaintBoundary (no per-frame double BackdropFilter blur readbacks).
const double _kFloatingDockMaxWidth = 560.0;
const double _kFloatingDockHorizontalMargin = 14.0;

class MobileShell extends ConsumerStatefulWidget {
  const MobileShell({super.key});

  @override
  ConsumerState<MobileShell> createState() => _MobileShellState();
}

class _MobileShellState extends ConsumerState<MobileShell>
    with TickerProviderStateMixin {
  final _dockKey = GlobalKey();
  final _dockHeight = ValueNotifier<double>(0);
  late final _screens = <Widget>[
    const PulseScreen(),
    const ExploreScreen(),
    const TunerScreen(),
    DeckScreen(dockHeight: _dockHeight),
  ];

  static const String _kMiniDockedPrefKey = 'skift_mini_player_docked_in_nav_v1';
  static const double _kDockDragDistance = 80.0;

  final Set<int> _mountedTabs = <int>{0};
  final _searchFocus = FocusNode();
  final _libraryTint = ValueNotifier<Color?>(null);
  final _libraryDock = SnapshotController();
  int _beforeSearch = 0;

  void _updateLibraryTint(Color? color) {
    if (mounted) _libraryTint.value = color;
  }

  void _openSearchTab() {
    JiggFeedback.playTap(ref);
    if (ref.read(activeTabProvider) == appleXSearchTabIndex) {
      _searchFocus.requestFocus();
    } else {
      ref.read(activeTabProvider.notifier).state = appleXSearchTabIndex;
    }
  }
  bool _startupTabApplied = false;
  String _lastUpcomingPrewarmSig = '';
  String _lastArtistPrewarmSig = '';

  late final AnimationController _dockController;
  late final AnimationController _dockSquashController;
  bool _isDocked = false;
  bool _isDraggingDock = false;
  double _dragOffsetY = 0.0;
  double _settleStartOffsetY = 0.0;
  bool _settleWasStateChange = false;
  bool _dockThresholdHapticFired = false;

  static const SpringDescription _kDockSpring = SpringDescription(
    mass: 1.0,
    stiffness: 195.0,
    damping: 20.5,
  );
  static const SpringDescription _kDockCancelSpring = SpringDescription(
    mass: 1.0,
    stiffness: 260.0,
    damping: 24.0,
  );

  @override
  void initState() {
    super.initState();
    _measureDock();
    ref.listenManual(activeTabProvider, (previous, next) {
      if (next == appleXSearchTabIndex) _beforeSearch = previous ?? 0;
      if (previous == appleXSearchTabIndex) _searchFocus.unfocus();
    });
    ref.listenManual(appSettingsProvider.select((s) => s.uiStyle.isAppleX),
        (_, appleX) {
      if (!appleX && ref.read(activeTabProvider) == appleXSearchTabIndex) {
        ref.read(activeTabProvider.notifier).state = _beforeSearch;
      }
    });
    ref.listenManual<bool>(
      activeTabProvider.select((tab) => tab == 1),
      (previous, active) {
        if (active || previous == true) {
          unawaited(AppWindowFocus.setLibraryMotionActive(active));
        }
      },
      fireImmediately: true,
    );
    _dockController = AnimationController.unbounded(
      vsync: this,
      value: 1.0,
    );
    _dockSquashController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 520),
      value: 1.0,
    );
    unawaited(_hydrateDockedMiniPref());
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _startupTabApplied) return;
      _startupTabApplied = true;
      if (ref.read(appSettingsProvider).uiStyle.isAppleX) {
        unawaited(_warmTabCovers());
      }
      final preferred = ref.read(appSettingsProvider).startupTabIndex;
      if (preferred > 0 &&
          preferred < _screens.length &&
          ref.read(activeTabProvider) == 0) {
        ref.read(activeTabProvider.notifier).state = preferred;
      }
    });
  }

  // Decode one bundled image at a time between Home frames. Keep tabs lazy
  // so this never starts station requests or artist searches in the background.
  Future<void> _warmTabCovers() async {
    for (final image in [...appleXSearchCovers, ...appleXRadioCovers]) {
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted ||
          ref.read(activeTabProvider) != 0 ||
          !ref.read(appSettingsProvider).uiStyle.isAppleX ||
          ModalRoute.isCurrentOf(context) == false ||
          WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) {
        return;
      }
      await precacheImage(image, context, onError: (_, __) {});
    }
  }

  @override
  void dispose() {
    unawaited(AppWindowFocus.setLibraryMotionActive(false));
    _searchFocus.dispose();
    _libraryTint.dispose();
    _libraryDock.dispose();
    _dockHeight.dispose();
    _dockController.dispose();
    _dockSquashController.dispose();
    super.dispose();
  }

  Future<void> _hydrateDockedMiniPref() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!mounted) return;
      final saved = prefs.getBool(_kMiniDockedPrefKey) ?? false;
      if (saved != _isDocked) {
        setState(() => _isDocked = saved);
        _dockController.value = 1.0;
      }
    } catch (_) {}
  }

  Future<void> _persistDockedMiniPref(bool docked) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_kMiniDockedPrefKey, docked);
    } catch (_) {}
  }

  void _handleDockDragStart() {
    _dockController.stop();
    _dockSquashController.stop();
    _dockSquashController.value = 1.0;
    _dockThresholdHapticFired = false;
    setState(() {
      _isDraggingDock = true;
      _dragOffsetY = 0.0;
      _settleStartOffsetY = 0.0;
      _settleWasStateChange = false;
    });
  }

  void _handleDockDragUpdate(double deltaY) {
    final prev = _dragOffsetY;
    final next = _isDocked
        ? (_dragOffsetY + deltaY).clamp(-_kDockDragDistance, 12.0)
        : (_dragOffsetY + deltaY).clamp(-12.0, _kDockDragDistance);
    setState(() => _dragOffsetY = next);
    if (!_dockThresholdHapticFired &&
        ((!_isDocked && prev < 34.0 && next >= 34.0) ||
            (_isDocked && prev > -34.0 && next <= -34.0))) {
      _dockThresholdHapticFired = true;
      HapticFeedback.selectionClick();
    } else if (_dockThresholdHapticFired &&
        ((!_isDocked && next < 24.0) || (_isDocked && next > -24.0))) {
      _dockThresholdHapticFired = false;
    }
  }

  void _handleDockDragEnd(
    double velocityY, {
    required bool isFromDocked,
    required bool reduceMotion,
  }) {
    final bool shouldDock;
    if (!isFromDocked) {
      shouldDock =
          velocityY >= -240 && (velocityY > 240 || _dragOffsetY >= 34.0);
    } else {
      shouldDock =
          velocityY > 240 || !(velocityY < -240 || _dragOffsetY <= -34.0);
    }
    final changed = shouldDock != _isDocked;
    final releaseOffsetY = _dragOffsetY;
    if (changed) {
      HapticFeedback.mediumImpact();
      unawaited(_persistDockedMiniPref(shouldDock));
    }
    setState(() {
      _isDocked = shouldDock;
      _isDraggingDock = false;
      _dragOffsetY = 0.0;
      _settleWasStateChange = changed;
      _settleStartOffsetY = changed ? 0.0 : releaseOffsetY;
    });
    if (reduceMotion || (!changed && releaseOffsetY.abs() < 0.5)) {
      _dockController.value = 1.0;
      _dockSquashController.value = 1.0;
    } else if (changed) {
      final springVel = (velocityY.abs() / 340.0).clamp(0.0, 3.0);
      _dockController.value = 0.0;
      _dockController.animateWith(
        SpringSimulation(_kDockSpring, 0.0, 1.0, springVel),
      );
      _dockSquashController.forward(from: 0.0);
    } else {
      _dockController.value = 0.0;
      _dockController.animateWith(
        SpringSimulation(_kDockCancelSpring, 0.0, 1.0, 0.0),
      );
      _dockSquashController.value = 1.0;
    }
  }

  void _scheduleArtistPhotoPrewarm({
    required PlaybackState playback,
    required bool offlineMode,
    required String soundSourceName,
  }) {
    final track = playback.currentTrack;
    if (track == null || track.isLive || offlineMode) return;
    final upcoming = SkiftAudioController.peekUpcomingTrack(playback);
    final sig =
        '${track.id}|${track.artist}|${track.artistBrowseId}|${upcoming?.id ?? ''}|$soundSourceName';
    if (sig == _lastArtistPrewarmSig) return;
    _lastArtistPrewarmSig = sig;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      YtmArtistChannelSheet.prewarmTrackArtists(
        context,
        ref,
        track: track,
        nextTrack: upcoming,
      );
    });
  }

  void _scheduleUpcomingCoverPrewarm({
    required PlaybackState playback,
    required bool offlineMode,
    required bool adaptiveEnabled,
    required MusicPlayerAppearance appearance,
    required bool vinylFullCover,
  }) {
    final upcoming = SkiftAudioController.peekPrewarmTracks(
      playback,
      offlineMode: offlineMode,
      maxTracks: 2,
    );
    final current = playback.currentTrack;
    final targets = <MediaTrack>[
      if (current != null && (!offlineMode || current.isLocal)) current,
      for (final t in upcoming)
        if (current == null || t.id != current.id) t,
    ];
    if (targets.isEmpty) return;

    final sig =
        '${appearance.name}|$vinylFullCover|$adaptiveEnabled|${targets.map((t) => '${t.id}:${t.effectiveArtwork}').join(',')}';
    if (sig == _lastUpcomingPrewarmSig) return;
    _lastUpcomingPrewarmSig = sig;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final sizes = <double>[
        44.0,
        if ((appearance == MusicPlayerAppearance.vinylDeck ||
                appearance == MusicPlayerAppearance.lumaAura) &&
            !vinylFullCover)
          140.0,
        360.0,
      ];
      unawaited(
        TrackArtwork.prewarmTracks(
          context,
          targets,
          displaySizes: sizes,
          prewarmAdaptiveColors: adaptiveEnabled,
        ),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final selectedTab = ref.watch(activeTabProvider);
    final appleX = ref.watch(appSettingsProvider.select((s) => s.uiStyle.isAppleX));
    final tabIndex = !appleX && selectedTab == appleXSearchTabIndex
        ? _beforeSearch
        : selectedTab;
    _mountedTabs.add(tabIndex);

    final mini = ref.watch(
      audioControllerProvider.select(
        (s) {
          final upcoming = SkiftAudioController.peekUpcomingTrack(s);
          return (
            track: s.currentTrack,
            artwork: s.currentTrack?.effectiveArtwork,
            isPlaying: s.isPlaying,
            isBuffering: s.isBuffering,
            duration: s.duration,
            upcomingId: upcoming?.id,
            upcomingArtwork: upcoming?.effectiveArtwork,
            queueLength: s.queue.length,
            queueIndex: s.queueIndex,
          );
        },
      ),
    );
    final track = mini.track;
    final audioCtrl = ref.read(audioControllerProvider.notifier);
    final prewarmPrefs = ref.watch(
      appSettingsProvider.select(
        (s) => (
          offlineMode: s.offlineMode,
          adaptiveEnabled: s.effectivePlayerAdaptiveColor,
          appearance: s.playerAppearance,
          vinylFullCover: s.vinylDeckFullCover,
          soundSourceName: s.preferredSoundSource.name,
        ),
      ),
    );
    ref.listen<int>(
      audioControllerProvider.select((s) => s.manualPlaySeq),
      (prev, next) {
        if (next <= (prev ?? 0)) return;
        final settings = ref.read(appSettingsProvider);
        if (!settings.miscAutoOpenPlayer) return;
        final nextTrack = ref.read(audioControllerProvider).currentTrack;
        if (nextTrack == null ||
            nextTrack.isLive ||
            nextTrack.provider == TrackProvider.radio ||
            NowPlayingSheet.isOpen ||
            BoomBoxMode.isOpen) {
          return;
        }
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted || NowPlayingSheet.isOpen || BoomBoxMode.isOpen) return;
          final s = ref.read(appSettingsProvider);
          if (!s.miscAutoOpenPlayer) return;
          NowPlayingSheet.show(
            context,
            initialTab:
                s.miscOpenOnLyricsTab ? NowPlayingTab.lyrics : NowPlayingTab.song,
          );
        });
      },
    );

    if (track != null) {
      final playbackNow = ref.read(audioControllerProvider);
      _scheduleUpcomingCoverPrewarm(
        playback: playbackNow,
        offlineMode: prewarmPrefs.offlineMode,
        adaptiveEnabled: prewarmPrefs.adaptiveEnabled,
        appearance: prewarmPrefs.appearance,
        vinylFullCover: prewarmPrefs.vinylFullCover,
      );
      _scheduleArtistPhotoPrewarm(
        playback: playbackNow,
        offlineMode: prewarmPrefs.offlineMode,
        soundSourceName: prewarmPrefs.soundSourceName,
      );
    }
    final navPrefs = ref.watch(
      appSettingsProvider.select(
        (s) => (
          style: s.navigationBarStyle,
          classicSurface: s.classicNavBarSurface,
          classicTone: s.classicNavBarTone,
          pillAccent: s.floatingNavPillAccent,
          pillSurface: s.floatingNavPillSurface,
          reduceMotion: s.reduceMotion,
        ),
      ),
    );
    final isFloatingNav = navPrefs.style == NavigationBarStyle.floatingPill;
    final miniPillSurface =
        isFloatingNav ? navPrefs.pillSurface : FloatingNavPillSurface.plain;
    final carDapMode = ref.watch(
      appSettingsProvider.select((s) => s.carDapMode),
    );
    final layoutSpec = AdaptiveLayoutSpec.of(context, carDapMode: carDapMode);
    final outputSnap = ref.watch(
      audioOutputProvider.select(
        (o) => (
          name: o.activeDeviceName,
          isExternal: o.isExternalActive,
        ),
      ),
    );
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final uiStyle = ref.watch(
      appSettingsProvider.select((s) => s.uiStyle),
    );

    final showExpressiveHomeWash = uiStyle.isMinxM3e &&
        MinxPalette.isExpressive(context) &&
        tabIndex == 0;
    final topPad = MediaQuery.paddingOf(context).top;
    final defaultShellBg = uiStyle.isAppleX
        ? (isDark ? const Color(0xFF000000) : const Color(0xFFF7F7F9))
        : (uiStyle.isMinxM3e ? MinxPalette.canvas(context) : tokens.canvas);
    final shellBgColor = uiStyle.isAppleX
        ? defaultShellBg
        : (!isDark
            ? (tabIndex != 0
                ? SoundLabMinimalPalette.canvas(context)
                : (!(uiStyle.isMinxM3e && MinxPalette.isExpressive(context))
                    ? SoundLabMinimalPalette.lightHomeCanvas
                    : defaultShellBg))
            : defaultShellBg);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: (isDark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark)
          .copyWith(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: isDark ? Brightness.light : Brightness.dark,
        statusBarBrightness: isDark ? Brightness.dark : Brightness.light,
        systemStatusBarContrastEnforced: false,
        systemNavigationBarColor: Colors.transparent,
        systemNavigationBarIconBrightness:
            isDark ? Brightness.light : Brightness.dark,
        systemNavigationBarContrastEnforced: false,
      ),
      child: AppleXShellHostScope(
        onLibraryTintChanged: _updateLibraryTint,
        child: Scaffold(
          extendBody: true,
          extendBodyBehindAppBar: true,
          resizeToAvoidBottomInset: false,
          backgroundColor: shellBgColor,
        body: Stack(
          fit: StackFit.expand,
          children: [
            if (showExpressiveHomeWash)
              Positioned(
                left: 0,
                right: 0,
                top: 0,
                height: topPad + 220,
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          MinxPalette.expressivePrimary(context)
                              .withAlpha(isDark ? 20 : 16),
                          Colors.transparent,
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            SafeArea(
              top: false,
              bottom: false,
              child: Row(
            children: [
              if (layoutSpec.useNavigationRail)
                SafeArea(
                  left: false,
                  right: false,
                  bottom: false,
                  child: Container(
                  key: const Key('adaptive_navigation_rail'),
                  width: layoutSpec.railWidth,
                  decoration: BoxDecoration(
                    color: uiStyle.isMinxM3e
                        ? MinxPalette.groupedSurface(context)
                        : tokens.sheet,
                    border: Border(
                      right: BorderSide(
                        color: uiStyle.isMinxM3e
                            ? MinxPalette.separator(context)
                            : tokens.border,
                        width: uiStyle.isMinxM3e ? 0.6 : 1.0,
                      ),
                    ),
                  ),
                  child: NavigationRail(
                    selectedIndex: tabIndex,
                    backgroundColor: Colors.transparent,
                    labelType: NavigationRailLabelType.all,
                    useIndicator: true,
                    indicatorShape: const StadiumBorder(),
                    indicatorColor: uiStyle.isMinxM3e
                        ? Theme.of(context).colorScheme.secondaryContainer
                        : tokens.accent.withAlpha(isDark ? 46 : 34),
                    selectedIconTheme: IconThemeData(
                      color: uiStyle.isMinxM3e
                          ? Theme.of(context).colorScheme.onSecondaryContainer
                          : tokens.accent,
                    ),
                    unselectedIconTheme: IconThemeData(color: tokens.inkMuted),
                    selectedLabelTextStyle: TextStyle(
                      color: tokens.ink,
                      fontWeight: FontWeight.w700,
                      fontSize: layoutSpec.isCarDapMode ? 13 : 11,
                    ),
                    unselectedLabelTextStyle: TextStyle(
                      color: tokens.inkMuted,
                      fontSize: layoutSpec.isCarDapMode ? 12 : 11,
                    ),
                    onDestinationSelected: (idx) {
                      if (idx == appleXSearchTabIndex) return _openSearchTab();
                      if (idx == tabIndex) return;
                      JiggFeedback.playTap(ref);
                      ref.read(activeTabProvider.notifier).state = idx;
                    },
                    destinations: [
                      ...tokens.useExpressiveIcons
                        ? const [
                            NavigationRailDestination(
                              icon: Icon(Icons.home_rounded),
                              selectedIcon: Icon(Icons.home_rounded),
                              label: Text('Home'),
                            ),
                            NavigationRailDestination(
                              icon: Icon(Icons.library_music_rounded),
                              selectedIcon: Icon(Icons.library_music_rounded),
                              label: Text('Library'),
                            ),
                            NavigationRailDestination(
                              icon: Icon(Icons.podcasts_rounded),
                              selectedIcon: Icon(Icons.podcasts_rounded),
                              label: Text('Radio'),
                            ),
                            NavigationRailDestination(
                              icon: Icon(Icons.equalizer_rounded),
                              selectedIcon: Icon(Icons.equalizer_rounded),
                              label: Text('Sound Lab'),
                            ),
                          ]
                        : const [
                            NavigationRailDestination(
                              icon: Icon(Icons.home_outlined),
                              selectedIcon: Icon(Icons.home_rounded),
                              label: Text('Home'),
                            ),
                            NavigationRailDestination(
                              icon: Icon(Icons.library_music_outlined),
                              selectedIcon: Icon(Icons.library_music_rounded),
                              label: Text('Library'),
                            ),
                            NavigationRailDestination(
                              icon: Icon(Icons.sensors_outlined),
                              selectedIcon: Icon(Icons.sensors_rounded),
                              label: Text('Radio'),
                            ),
                            NavigationRailDestination(
                              icon: Icon(Icons.tune_outlined),
                              selectedIcon: Icon(Icons.tune_rounded),
                              label: Text('Sound Lab'),
                            ),
                          ],
                      if (uiStyle.isAppleX)
                        const NavigationRailDestination(
                          icon: Icon(Icons.search_rounded),
                          label: Text('Search'),
                        ),
                    ],
                  ),
                ),
                ),
              Expanded(
                child: Stack(
            children: [
              IndexedStack(
                index: tabIndex,
                children: List<Widget>.generate(_screens.length + (appleX ? 1 : 0), (i) {
                  final active = i == tabIndex;
                  if (i == appleXSearchTabIndex) {
                    if (!_mountedTabs.contains(i)) return const SizedBox.shrink();
                    return TickerMode(
                      enabled: active,
                      child: RepaintBoundary(
                        child: YtmSearchScreen(
                          key: const Key('apple_x_search_tab'),
                          autoFocus: false,
                          appleXTabFocus: _searchFocus,
                          onExitSearchTab: active
                              ? () => ref.read(activeTabProvider.notifier).state = _beforeSearch
                              : null,
                        ),
                      ),
                    );
                  }
                  final screen = _mountedTabs.contains(i)
                      ? (i == 1 || uiStyle.isAppleX
                          ? _screens[i]
                          : SafeArea(
                              left: false,
                              right: false,
                              bottom: false,
                              child: _screens[i],
                            ))
                      : const SizedBox.shrink();
                  return TickerMode(
                    enabled: active,
                    child: RepaintBoundary(
                      child: i == 1
                          ? LibraryDockScope(
                              controller: active ? _libraryDock : null,
                              child: screen,
                            )
                          : screen,
                    ),
                  );
                }),
              ),

              // Gentle bottom veil (skipped in AppleX so scrolling cards stay
              // at full brightness directly behind the clear liquid-glass dock)
              if (!uiStyle.isAppleX)
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  height: layoutSpec.useNavigationRail ? 76 : 98,
                  child: IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            (isDark ? tokens.canvas : shellBgColor).withAlpha(0),
                            (isDark ? tokens.canvas : shellBgColor).withAlpha(46),
                            (isDark ? tokens.canvas : shellBgColor)
                                .withAlpha(112),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),

              // Full-width docked YT Music Mini-Player + Bottom Bar (hidden when rail active)
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: RepaintBoundary(
                  child: _freezeLibraryDock(
                    AnimatedBuilder(
                    animation: Listenable.merge(
                      <Listenable>[
                        _dockController,
                        _dockSquashController,
                        _libraryTint,
                      ],
                    ),
                    builder: (context, _) {
                      final canDockInNav = track != null &&
                          (isFloatingNav || uiStyle.isAppleX) &&
                          !layoutSpec.useNavigationRail;
                      final showDockedBar = canDockInNav && _isDocked;
                      final isDraggingDock = canDockInNav && _isDraggingDock;
                      final rawSettleT = _dockController.value;
                      final settleT = rawSettleT.clamp(0.0, 1.0);
                      final isSettling = (1.0 - rawSettleT).abs() > 0.001 ||
                          _dockController.isAnimating;
                      final isStateSettling =
                          isSettling && _settleWasStateChange;
                      final isCancelSettling =
                          isSettling && !_settleWasStateChange;
                      final squashWave = navPrefs.reduceMotion
                          ? 0.0
                          : ToggleSquashPhysics.capsuleImpact(
                              _dockSquashController.value,
                            );
                      final effectiveDragOffsetY = isDraggingDock
                          ? _dragOffsetY
                          : (isCancelSettling
                              ? lerpDouble(_settleStartOffsetY, 0.0, rawSettleT)!
                              : 0.0);
                      final dragProgress = ((_isDocked
                                  ? -effectiveDragOffsetY
                                  : effectiveDragOffsetY) /
                              _kDockDragDistance)
                          .clamp(0.0, 1.0);
                      final showProgress = ref.watch(
                        appSettingsProvider.select(
                          (s) => s.miniPlayerShowProgress,
                        ),
                      );
                      final swipeToSkip = ref.watch(
                        appSettingsProvider.select(
                          (s) => s.miniPlayerSwipeToSkip,
                        ),
                      );
                      final VoidCallback? expandHandler = (track == null ||
                              track.isLive ||
                              track.provider == TrackProvider.radio)
                          ? null
                          : () {
                              JiggFeedback.playTap(ref);
                              final openLyrics = ref
                                  .read(appSettingsProvider)
                                  .miscOpenOnLyricsTab;
                              NowPlayingSheet.show(
                                context,
                                initialTab: openLyrics
                                    ? NowPlayingTab.lyrics
                                    : NowPlayingTab.song,
                              );
                            };

                      final double topMiniOffsetY =
                          isDraggingDock || isCancelSettling
                              ? effectiveDragOffsetY.clamp(-8.0, 56.0)
                              : (isStateSettling
                                  ? (1.0 - rawSettleT) * 54.0
                                  : 0.0);
                      final double topMiniScaleX =
                          isDraggingDock || isCancelSettling
                              ? (1.0 - dragProgress * 0.09)
                              : (isStateSettling
                                  ? (lerpDouble(0.86, 1.0, rawSettleT)! +
                                      squashWave * 0.045)
                                  : 1.0);
                      final double topMiniScaleY =
                          isDraggingDock || isCancelSettling
                              ? (1.0 - dragProgress * 0.055)
                              : (isStateSettling
                                  ? (lerpDouble(0.88, 1.0, rawSettleT)! -
                                      squashWave * 0.062)
                                  : 1.0);
                      final double topMiniOpacity = isStateSettling
                          ? (settleT * 2.4).clamp(0.0, 1.0)
                          : 1.0;

                      final double floatingNavOffsetY =
                          !showDockedBar && (isDraggingDock || isCancelSettling)
                              ? dragProgress * 4.0
                              : (!showDockedBar && isStateSettling
                                  ? (1.0 - rawSettleT) * 8.0
                                  : 0.0);
                      final double floatingNavScaleX =
                          !showDockedBar && (isDraggingDock || isCancelSettling)
                              ? 1.0 + dragProgress * 0.025
                              : (!showDockedBar && isStateSettling
                                  ? lerpDouble(0.92, 1.0, rawSettleT)! +
                                      squashWave * 0.032
                                  : 1.0);
                      final double floatingNavScaleY =
                          !showDockedBar && (isDraggingDock || isCancelSettling)
                              ? 1.0 - dragProgress * 0.075
                              : (!showDockedBar && isStateSettling
                                  ? lerpDouble(0.90, 1.0, rawSettleT)! -
                                      squashWave * 0.045
                                  : 1.0);

                      if (uiStyle.isAppleX) {
                        final tint = tabIndex == 1 ? _libraryTint.value : null;
                        if (tabIndex == appleXSearchTabIndex &&
                            MediaQuery.viewInsetsOf(context).bottom > 0) {
                          return const SizedBox.shrink();
                        }
                        if (showDockedBar) {
                          return AppleXDockedMiniNavBar(
                            tintColor: tint,
                            forceDark: tint != null,
                            dockProgress: isDraggingDock || isCancelSettling
                                ? (1.0 - dragProgress * 0.42)
                                : rawSettleT,
                            squashImpact: squashWave,
                            dragOffsetY: isDraggingDock || isCancelSettling
                                ? effectiveDragOffsetY.clamp(-42.0, 6.0)
                                : 0.0,
                            isDragging: isDraggingDock,
                            currentIndex: tabIndex,
                            searchActive: tabIndex == appleXSearchTabIndex,
                            reduceMotion: navPrefs.reduceMotion,
                            title: context.musicTitle(track.title),
                            artist: context.musicArtist(track.artist),
                            artworkUrl: track.artworkUrl,
                            localCoverPath: track.localCoverPath,
                            seed: track.accentSeed,
                            isLive: track.isLive ||
                                track.provider == TrackProvider.radio,
                            isPlaying: mini.isPlaying,
                            isBuffering: mini.isBuffering,
                            duration: mini.duration,
                            positionListenable: audioCtrl.positionListenable,
                            showProgressBar: showProgress,
                            swipeToSkipEnabled: swipeToSkip,
                            onSelectTab: (idx) {
                              if (idx == tabIndex) return;
                              JiggFeedback.playTap(ref);
                              ref.read(activeTabProvider.notifier).state = idx;
                            },
                            onSearch: _openSearchTab,
                            onExpand: expandHandler,
                            onPlayPause: () {
                              JiggFeedback.playTap(ref);
                              audioCtrl.togglePlayPause();
                            },
                            onNext: () {
                              JiggFeedback.playTap(ref);
                              audioCtrl.skipNext();
                            },
                            onPrevious: () {
                              JiggFeedback.playTap(ref);
                              audioCtrl.skipPrevious();
                            },
                            onUndockDragStart: _handleDockDragStart,
                            onUndockDragUpdate: _handleDockDragUpdate,
                            onUndockDragEnd: (vy) => _handleDockDragEnd(
                              vy,
                              isFromDocked: true,
                              reduceMotion: navPrefs.reduceMotion,
                            ),
                          );
                        }
                        return Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (track != null)
                              Opacity(
                                opacity: topMiniOpacity,
                                child: Transform.translate(
                                  offset: Offset(0, topMiniOffsetY),
                                  child: Transform(
                                    alignment: Alignment.bottomCenter,
                                    transform: Matrix4.diagonal3Values(
                                      topMiniScaleX,
                                      topMiniScaleY,
                                      1.0,
                                    ),
                                    child: AppleXMiniPlayer(
                                      tintColor: tint,
                                      forceDark: tint != null,
                                      title: context.musicTitle(track.title),
                                      artist: context.musicArtist(track.artist),
                                      artworkUrl: track.artworkUrl,
                                      localCoverPath: track.localCoverPath,
                                      seed: track.accentSeed,
                                      isLive: track.isLive ||
                                          track.provider == TrackProvider.radio,
                                      isPlaying: mini.isPlaying,
                                      isBuffering: mini.isBuffering,
                                      duration: mini.duration,
                                      positionListenable:
                                          audioCtrl.positionListenable,
                                      showProgressBar: showProgress,
                                      swipeToSkipEnabled: swipeToSkip,
                                      onExpand: expandHandler,
                                      onPlayPause: () {
                                        JiggFeedback.playTap(ref);
                                        audioCtrl.togglePlayPause();
                                      },
                                      onNext: () {
                                        JiggFeedback.playTap(ref);
                                        audioCtrl.skipNext();
                                      },
                                      onPrevious: () {
                                        JiggFeedback.playTap(ref);
                                        audioCtrl.skipPrevious();
                                      },
                                      onDockDragStart: canDockInNav
                                          ? _handleDockDragStart
                                          : null,
                                      onDockDragUpdate: canDockInNav
                                          ? _handleDockDragUpdate
                                          : null,
                                      onDockDragEnd: canDockInNav
                                          ? (vy) => _handleDockDragEnd(
                                                vy,
                                                isFromDocked: false,
                                                reduceMotion:
                                                    navPrefs.reduceMotion,
                                              )
                                          : null,
                                    ),
                                  ),
                                ),
                              ),
                            if (!layoutSpec.useNavigationRail)
                              Transform.translate(
                                offset: Offset(0, floatingNavOffsetY),
                                child: Transform(
                                  alignment: Alignment.bottomCenter,
                                  transform: Matrix4.diagonal3Values(
                                    floatingNavScaleX,
                                    floatingNavScaleY,
                                    1.0,
                                  ),
                                  child: AppleXBottomNavBar(
                                    tintColor: tint,
                                    forceDark: tint != null,
                                    currentIndex: tabIndex,
                                    searchActive:
                                        tabIndex == appleXSearchTabIndex,
                                    reduceMotion: navPrefs.reduceMotion,
                                    onSelectTab: (idx) {
                                      if (idx == tabIndex) return;
                                      JiggFeedback.playTap(ref);
                                      ref
                                          .read(activeTabProvider.notifier)
                                          .state = idx;
                                    },
                                    onSearch: _openSearchTab,
                                  ),
                                ),
                              )
                            else
                              SizedBox(
                                height:
                                    MediaQuery.paddingOf(context).bottom + 10,
                              ),
                          ],
                        );
                      }

                      final Widget? topMiniPlayer = track == null
                          ? null
                          : YtMusicGlassMiniPlayer(
                              title: context.musicTitle(track.title),
                              artist: context.musicArtist(track.artist),
                              artworkUrl: track.artworkUrl,
                              localCoverPath: track.localCoverPath,
                              seed: track.accentSeed,
                              isLive: track.isLive ||
                                  track.provider == TrackProvider.radio,
                              isPlaying: mini.isPlaying,
                              isBuffering: mini.isBuffering,
                              duration: mini.duration,
                              positionListenable: audioCtrl.positionListenable,
                              floating:
                                  isFloatingNav || layoutSpec.useNavigationRail,
                              classicSurface: navPrefs.classicSurface,
                              classicTone: navPrefs.classicTone,
                              useMaterial3Surface: uiStyle.isMinxM3e,
                              pillSurface: miniPillSurface,
                              floatingEmeraldAccent: isFloatingNav &&
                                  navPrefs.pillAccent ==
                                      FloatingNavPillAccent.emerald,
                              connectedDeviceName: outputSnap.name,
                              isExternalDeviceActive: outputSnap.isExternal,
                              showProgressBar: showProgress,
                              swipeToSkipEnabled: swipeToSkip,
                              onExpand: expandHandler,
                              onOpenConnectDevice: () {
                                JiggFeedback.playTap(ref);
                                ConnectDeviceSheet.show(context);
                              },
                              onPlayPause: () {
                                JiggFeedback.playTap(ref);
                                audioCtrl.togglePlayPause();
                              },
                              onNext: () {
                                JiggFeedback.playTap(ref);
                                audioCtrl.skipNext();
                              },
                              onPrevious: () {
                                JiggFeedback.playTap(ref);
                                audioCtrl.skipPrevious();
                              },
                              onDockDragStart:
                                  canDockInNav ? _handleDockDragStart : null,
                              onDockDragUpdate:
                                  canDockInNav ? _handleDockDragUpdate : null,
                              onDockDragEnd: canDockInNav
                                  ? (vy) => _handleDockDragEnd(
                                        vy,
                                        isFromDocked: false,
                                        reduceMotion: navPrefs.reduceMotion,
                                      )
                                  : null,
                            );

                      // Keep Transform wrappers mounted unconditionally so starting
                      // or ending a dock drag never unmounts the active GestureDetector.
                      final Widget? renderedTopMini =
                          topMiniPlayer == null || showDockedBar
                              ? null
                              : Opacity(
                                  opacity: topMiniOpacity,
                                  child: Transform.translate(
                                    offset: Offset(0, topMiniOffsetY),
                                    child: Transform(
                                      alignment: Alignment.bottomCenter,
                                      transform: Matrix4.diagonal3Values(
                                        topMiniScaleX,
                                        topMiniScaleY,
                                        1.0,
                                      ),
                                      child: topMiniPlayer,
                                    ),
                                  ),
                                );

                      return Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (renderedTopMini != null) renderedTopMini,
                          if (!layoutSpec.useNavigationRail) ...[
                            if (showDockedBar)
                              _DockedCenterMiniNavBar(
                                dockProgress: isDraggingDock || isCancelSettling
                                    ? (1.0 - dragProgress * 0.42)
                                    : rawSettleT,
                                squashImpact: squashWave,
                                dragOffsetY: isDraggingDock || isCancelSettling
                                    ? effectiveDragOffsetY.clamp(-42.0, 6.0)
                                    : 0.0,
                                isDragging: isDraggingDock,
                                isFloatingNav: isFloatingNav,
                                currentIndex: tabIndex,
                                pillAccent: navPrefs.pillAccent,
                                pillSurface: navPrefs.pillSurface,
                                classicSurface: navPrefs.classicSurface,
                                classicTone: navPrefs.classicTone,
                                reduceMotion: navPrefs.reduceMotion,
                                useMaterial3Icons: uiStyle.isMinxM3e,
                                title: context.musicTitle(track.title),
                                artist: context.musicArtist(track.artist),
                                artworkUrl: track.artworkUrl,
                                localCoverPath: track.localCoverPath,
                                seed: track.accentSeed,
                                isLive: track.isLive ||
                                  track.provider == TrackProvider.radio,
                                isPlaying: mini.isPlaying,
                                isBuffering: mini.isBuffering,
                                duration: mini.duration,
                                positionListenable:
                                    audioCtrl.positionListenable,
                                isVideoActive: false,
                                videoController: null,
                                videoSurfaceBuilder: null,
                                videoAspectRatio: 16 / 9,
                                showProgressBar: showProgress,
                                swipeToSkipEnabled: swipeToSkip,
                                onSelect: (idx) {
                                  if (idx == tabIndex) return;
                                  JiggFeedback.playTap(ref);
                                  ref.read(activeTabProvider.notifier).state =
                                      idx;
                                },
                                onExpand: expandHandler,
                                onPlayPause: () {
                                  JiggFeedback.playTap(ref);
                                  audioCtrl.togglePlayPause();
                                },
                                onNext: () {
                                  JiggFeedback.playTap(ref);
                                  audioCtrl.skipNext();
                                },
                                onPrevious: () {
                                  JiggFeedback.playTap(ref);
                                  audioCtrl.skipPrevious();
                                },
                                onUndockDragStart: _handleDockDragStart,
                                onUndockDragUpdate: _handleDockDragUpdate,
                                onUndockDragEnd: (vy) => _handleDockDragEnd(
                                  vy,
                                  isFromDocked: true,
                                  reduceMotion: navPrefs.reduceMotion,
                                ),
                              )
                            else if (isFloatingNav)
                              Transform.translate(
                                offset: Offset(0, floatingNavOffsetY),
                                child: Transform(
                                  alignment: Alignment.bottomCenter,
                                  transform: Matrix4.diagonal3Values(
                                    floatingNavScaleX,
                                    floatingNavScaleY,
                                    1.0,
                                  ),
                                  child: _FloatingPillBottomBar(
                                    currentIndex: tabIndex,
                                    pillAccent: navPrefs.pillAccent,
                                    pillSurface: navPrefs.pillSurface,
                                    reduceMotion: navPrefs.reduceMotion,
                                    useMaterial3Icons: uiStyle.isMinxM3e,
                                    onSelect: (idx) {
                                      if (idx == tabIndex) return;
                                      JiggFeedback.playTap(ref);
                                      ref
                                          .read(activeTabProvider.notifier)
                                          .state = idx;
                                    },
                                  ),
                                ),
                              )
                            else
                              _FullWidthBottomBar(
                                currentIndex: tabIndex,
                                surface: navPrefs.classicSurface,
                                tone: navPrefs.classicTone,
                                hasDockedMiniPlayer: track != null,
                                reduceMotion: navPrefs.reduceMotion,
                                useMaterial3Icons: uiStyle.isMinxM3e,
                                onSelect: (idx) {
                                  if (idx == tabIndex) return;
                                  JiggFeedback.playTap(ref);
                                  ref.read(activeTabProvider.notifier).state =
                                      idx;
                                },
                              ),
                          ] else
                            SizedBox(
                              height: MediaQuery.paddingOf(context).bottom + 10,
                            ),
                        ],
                      );
                    },
                    ),
                  ),
                ),
              ),
            ],
          ),
              ),
            ],
          ),
            ),
          ],
        ),
      ),
      ),
    );
  }

  // The dock includes the bottom inset. Measure it after layout so changes
  // to navigation style, playback and orientation use the real occupied area.
  void _measureDock() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final size = _dockKey.currentContext?.size;
      if (size != null) _dockHeight.value = size.height;
    });
  }

  Widget _freezeLibraryDock(Widget child) =>
      NotificationListener<SizeChangedLayoutNotification>(
        onNotification: (event) {
          _measureDock();
          return false;
        },
        child: SizeChangedLayoutNotifier(
          key: _dockKey,
          child: SnapshotWidget(
            controller: _libraryDock,
            mode: SnapshotMode.permissive,
            autoresize: true,
            child: child,
          ),
        ),
      );
}

Color _resolvePlainClassicDockColor({
  required SkiftThemeTokens tokens,
  required ColorScheme colorScheme,
  required bool isDark,
  required bool useMaterial3,
  required ClassicNavBarTone tone,
}) {
  if (isDark) {
    if (tone.isAmoled) {
      return const Color(0xFF000000);
    }
    return const Color(0xFF15161B);
  }
  if (useMaterial3) {
    return colorScheme.surfaceContainer.withAlpha(0xFF);
  }
  return colorScheme.surfaceContainer.withAlpha(0xFF);
}

/// YT Music bottom mini-player elevated into TYFS glass styling:
/// artwork, bold title + muted artist, cast/FX trigger, crisp play/pause,
/// horizontal swipe to skip track, and isolated 60/120fps progress filament.
class YtMusicGlassMiniPlayer extends StatelessWidget {
  const YtMusicGlassMiniPlayer({
    super.key,
    required this.title,
    required this.artist,
    required this.artworkUrl,
    required this.localCoverPath,
    required this.seed,
    required this.isLive,
    required this.isPlaying,
    required this.isBuffering,
    required this.duration,
    required this.positionListenable,
    this.isVideoActive = false,
    this.videoController,
    this.videoSurfaceBuilder,
    this.videoAspectRatio = 16 / 9,
    this.floating = false,
    this.classicSurface = ClassicNavBarSurface.liquidGlass,
    this.classicTone = ClassicNavBarTone.gray,
    this.useMaterial3Surface = false,
    this.pillSurface = FloatingNavPillSurface.plain,
    this.floatingEmeraldAccent = false,
    this.connectedDeviceName = 'This phone',
    this.isExternalDeviceActive = false,
    this.showProgressBar = true,
    this.swipeToSkipEnabled = true,
    required this.onExpand,
    required this.onOpenConnectDevice,
    required this.onPlayPause,
    required this.onNext,
    required this.onPrevious,
    this.onDockDragStart,
    this.onDockDragUpdate,
    this.onDockDragEnd,
  });

  final String title;
  final String artist;
  final String artworkUrl;
  final String localCoverPath;
  final int seed;
  final bool isLive;
  final bool isPlaying;
  final bool isBuffering;
  final Duration duration;
  final ValueListenable<Duration> positionListenable;
  final bool isVideoActive;
  final VideoPlayerController? videoController;
  final Widget Function(VideoPlayerController)? videoSurfaceBuilder;
  final double videoAspectRatio;
  final bool floating;
  final ClassicNavBarSurface classicSurface;
  final ClassicNavBarTone classicTone;
  final bool useMaterial3Surface;
  final FloatingNavPillSurface pillSurface;
  final bool floatingEmeraldAccent;
  final String connectedDeviceName;
  final bool isExternalDeviceActive;
  final bool showProgressBar;
  final bool swipeToSkipEnabled;
  final VoidCallback? onExpand;
  final VoidCallback onOpenConnectDevice;
  final VoidCallback onPlayPause;
  final VoidCallback onNext;
  final VoidCallback onPrevious;
  final VoidCallback? onDockDragStart;
  final ValueChanged<double>? onDockDragUpdate;
  final ValueChanged<double>? onDockDragEnd;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final filled = tokens.isClassic && !floatingEmeraldAccent;
    final controlInk = filled ? tokens.navigationInk : tokens.ink;
    final progressColor = isLive
        ? tokens.coral
        : (floatingEmeraldAccent ? _kFloatingPillEmerald : tokens.isClassicMinimal ? tokens.pureControl : tokens.accent);

    final innerContent = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 9, 12, 9),
          child: Row(
            children: [
              MiniPlayerCoverSlot(
                borderRadius: 10,
                child: TrackArtwork(
                  imageUrl: artworkUrl,
                  localPath: localCoverPath,
                  seed: seed,
                  size: 44,
                  radius: 10,
                  isLive: isLive,
                ),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    MarqueeText(
                      title,
                      velocityPxPerSec: 30.0,
                      style: context.text.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        fontSize: 13.5,
                        color: isDark
                            ? Colors.white
                            : const Color(0xFF0B0C10),
                        shadows:
                            isDark ? kSkiftLiquidGlassTextShadows : null,
                      ),
                    ),
                    const SizedBox(height: 1.5),
                    Row(
                      children: [
                        if (isLive) ...[
                          Container(
                            width: 6,
                            height: 6,
                            margin: const EdgeInsets.only(right: 5),
                            decoration: BoxDecoration(
                              color: tokens.coral,
                              shape: BoxShape.circle,
                            ),
                          ),
                        ],
                        Expanded(
                          child: MarqueeText(
                            artist,
                            velocityPxPerSec: 28.0,
                            style: context.text.bodySmall?.copyWith(
                              fontSize: 12,
                              fontWeight:
                                  isDark ? FontWeight.w400 : FontWeight.w500,
                              color: isDark
                                  ? Colors.white.withAlpha(206)
                                  : const Color(0xFF3C3C43),
                              shadows: isDark
                                  ? kSkiftLiquidGlassTextShadows
                                  : null,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              // Spotify Connect-style audio output device trigger
              Semantics(
                button: true,
                label: isExternalDeviceActive
                    ? 'Connected to $connectedDeviceName'
                    : 'Connect to a device',
                child: JiggTapRegion(
                  child: GestureDetector(
                    key: const Key('mini_player_connect_device'),
                    behavior: HitTestBehavior.opaque,
                    onTap: onOpenConnectDevice,
                    child: SizedBox(
                      width: 42,
                      height: 42,
                      child: Center(
                        child: TyfsIcon(
                          TyfsIconGlyph.cast,
                          size: 25,
                          color: isExternalDeviceActive
                              ? (tokens.isClassic
                                  ? MinimalFeatureColor.emeraldGreen.resolve(
                                      Theme.of(context).brightness,
                                    )
                                  : tokens.isMinimal
                                      ? tokens.resolvedMinimalAudioOutputColor(
                                          Theme.of(context).brightness,
                                        )
                                      : (floatingEmeraldAccent
                                          ? _kFloatingPillEmerald
                                          : tokens.accent))
                              : tokens.inkMuted,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 2),
              // Keep the full hit target around the compact play button.
              Semantics(
                button: true,
                label: isPlaying ? 'Pause' : 'Play',
                child: JiggTapRegion(
                  child: GestureDetector(
                    key: const Key('mini_player_play_pause'),
                    behavior: HitTestBehavior.opaque,
                    onTap: onPlayPause,
                    child: Container(
                      decoration: filled
                          ? BoxDecoration(
                              color: tokens.navigationFill,
                              shape: BoxShape.circle,
                            )
                          : null,
                      width: 40,
                      height: 40,
                      child: Center(
                        child: isBuffering
                            ? SizedBox(
                                width: 17,
                                height: 17,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: controlInk,
                                ),
                              )
                            : TyfsIcon(
                                isPlaying
                                    ? TyfsIconGlyph.pause
                                    : TyfsIconGlyph.play,
                                size: 22,
                                color: controlInk,
                              ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        // Isolated 60/120fps YT Music progress filament along bottom edge
        if (showProgressBar && !isLive)
          RepaintBoundary(
            child: _MiniPlayerProgressFilament(
              isLive: isLive,
              duration: duration,
              positionListenable: positionListenable,
              color: progressColor,
            ),
          ),
        if (!floating)
          Container(
            key: const Key('mini_player_bottom_divider'),
            height: 0.65,
            width: double.infinity,
            color: isDark
                ? Colors.white.withAlpha(22)
                : tokens.border.withAlpha(185),
          ),
      ],
    );

    final miniAccent =
        floatingEmeraldAccent ? _kFloatingPillEmerald : tokens.isClassicMinimal ? tokens.pureControl : tokens.accent;
    final miniBorderRadius =
        floating ? BorderRadius.circular(22) : BorderRadius.zero;
    final accentTint = floating
        ? (pillSurface.accentTintStrength > 0 ? miniAccent : null)
        : (isDark && classicTone.isAmoled ? Colors.black : null);
    final miniBorderColor = floating && accentTint != null
        ? Color.lerp(Colors.white, accentTint, isDark ? 0.30 : 0.20)!
            .withAlpha(isDark ? 76 : 220)
        : null;

    final usePlainDockedSurface = !floating && !classicSurface.isLiquidGlass;
    final colorScheme = Theme.of(context).colorScheme;
    final plainDockedColor = _resolvePlainClassicDockColor(
      tokens: tokens,
      colorScheme: colorScheme,
      isDark: isDark,
      useMaterial3: useMaterial3Surface,
      tone: classicTone,
    );

    final Widget bar = usePlainDockedSurface
        ? ColoredBox(
            color: plainDockedColor,
            child: RepaintBoundary(child: innerContent),
          )
        : DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: floating ? miniBorderRadius : null,
              boxShadow: floating
                  ? [
                      BoxShadow(
                        color: Colors.black.withAlpha(isDark ? 76 : 24),
                        blurRadius: 36,
                        spreadRadius: -2,
                        offset: const Offset(0, 14),
                      ),
                    ]
                  : null,
            ),
            child: ClipRRect(
              borderRadius: miniBorderRadius,
              child: Stack(
                children: [
                  // Isolate BackdropFilter from inner MarqueeText & progress filament
                  Positioned.fill(
                    child: RepaintBoundary(
                      child: SkiftLiquidGlassBackdrop(
                        isDark: isDark,
                        borderRadius: miniBorderRadius,
                        borderColor: miniBorderColor,
                        accentTint: accentTint,
                        topBorderOnly: !floating,
                        showBorder: floating,
                      ),
                    ),
                  ),
                  RepaintBoundary(child: innerContent),
                ],
              ),
            ),
          );

    final interactive = RepaintBoundary(
      child: _MiniPlayerInteractiveContainer(
        onExpand: isLive ? null : onExpand,
        onNext: onNext,
        onPrevious: onPrevious,
        swipeToSkipEnabled: swipeToSkipEnabled,
        onDockDragStart: onDockDragStart,
        onDockDragUpdate: onDockDragUpdate,
        onDockDragEnd: onDockDragEnd,
        child: MiniPlayerSurface(child: bar),
      ),
    );

    if (!floating) return interactive;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        _kFloatingDockHorizontalMargin,
        0,
        _kFloatingDockHorizontalMargin,
        8,
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: _kFloatingDockMaxWidth),
          child: interactive,
        ),
      ),
    );
  }
}

class _MiniPlayerInteractiveContainer extends StatefulWidget {
  const _MiniPlayerInteractiveContainer({
    required this.onExpand,
    required this.onNext,
    required this.onPrevious,
    this.swipeToSkipEnabled = true,
    this.onDockDragStart,
    this.onDockDragUpdate,
    this.onDockDragEnd,
    required this.child,
  });

  final VoidCallback? onExpand;
  final VoidCallback onNext;
  final VoidCallback onPrevious;
  final bool swipeToSkipEnabled;
  final VoidCallback? onDockDragStart;
  final ValueChanged<double>? onDockDragUpdate;
  final ValueChanged<double>? onDockDragEnd;
  final Widget child;

  @override
  State<_MiniPlayerInteractiveContainer> createState() =>
      _MiniPlayerInteractiveContainerState();
}

class _MiniPlayerInteractiveContainerState
    extends State<_MiniPlayerInteractiveContainer> {
  bool _pressed = false;
  bool _isDockDragging = false;
  double _verticalDragAccum = 0.0;
  double? _lastGlobalY;

  void _setPressed(bool next) {
    if (widget.onExpand == null) return;
    if (_pressed == next || !mounted) return;
    setState(() => _pressed = next);
  }

  @override
  Widget build(BuildContext context) {
    final canDockDrag = widget.onDockDragUpdate != null;
    return GestureDetector(
      key: const Key('mini_player_bar'),
      dragStartBehavior: DragStartBehavior.down,
      onTapDown: widget.onExpand == null ? null : (_) => _setPressed(true),
      onTapUp: widget.onExpand == null ? null : (_) => _setPressed(false),
      onTapCancel: widget.onExpand == null ? null : () => _setPressed(false),
      onTap: widget.onExpand,
      onVerticalDragStart: (widget.onExpand != null || canDockDrag)
          ? (details) {
              _setPressed(false);
              _isDockDragging = false;
              _verticalDragAccum = 0.0;
              _lastGlobalY = details.globalPosition.dy;
            }
          : null,
      onVerticalDragUpdate: canDockDrag
          ? (details) {
              final dy = _lastGlobalY == null
                  ? (details.primaryDelta ?? 0.0)
                  : (details.globalPosition.dy - _lastGlobalY!);
              _lastGlobalY = details.globalPosition.dy;
              _verticalDragAccum += dy;
              if (!_isDockDragging && _verticalDragAccum > 6.0) {
                _isDockDragging = true;
                widget.onDockDragStart?.call();
                widget.onDockDragUpdate?.call(_verticalDragAccum);
              } else if (_isDockDragging) {
                widget.onDockDragUpdate?.call(dy);
              }
            }
          : null,
      onVerticalDragEnd: (widget.onExpand != null || canDockDrag)
          ? (details) {
              _setPressed(false);
              final vy = details.primaryVelocity ?? 0.0;
              if (_isDockDragging) {
                _isDockDragging = false;
                widget.onDockDragEnd?.call(vy);
              } else if (vy < -240) {
                widget.onExpand?.call();
              } else if (canDockDrag && vy > 320) {
                widget.onDockDragStart?.call();
                widget.onDockDragEnd?.call(vy);
              }
              _verticalDragAccum = 0.0;
              _lastGlobalY = null;
            }
          : null,
      onVerticalDragCancel: canDockDrag
          ? () {
              if (_isDockDragging) {
                _isDockDragging = false;
                widget.onDockDragEnd?.call(0.0);
              }
              _verticalDragAccum = 0.0;
              _lastGlobalY = null;
            }
          : null,
      onHorizontalDragEnd: widget.swipeToSkipEnabled
          ? (details) {
              _setPressed(false);
              final v = details.primaryVelocity ?? 0;
              if (v < -220) {
                widget.onNext();
              } else if (v > 220) {
                widget.onPrevious();
              }
            }
          : null,
      child: AnimatedScale(
        scale: _pressed ? 0.976 : 1.0,
        duration: Duration(milliseconds: _pressed ? 90 : 180),
        curve: _pressed ? Curves.easeOut : Curves.easeOutBack,
        child: widget.child,
      ),
    );
  }
}

class _MiniPlayerProgressFilament extends StatelessWidget {
  const _MiniPlayerProgressFilament({
    required this.isLive,
    required this.duration,
    required this.positionListenable,
    required this.color,
  });

  final bool isLive;
  final Duration duration;
  final ValueListenable<Duration> positionListenable;
  final Color color;

  @override
  Widget build(BuildContext context) {
    if (isLive) {
      return const SizedBox.shrink();
    }
    return ValueListenableBuilder<Duration>(
      valueListenable: positionListenable,
      builder: (context, pos, _) {
        final totalMs = duration.inMilliseconds;
        final progress =
            totalMs > 0 ? (pos.inMilliseconds / totalMs).clamp(0.0, 1.0) : 0.0;
        return LinearProgressIndicator(
          value: progress,
          minHeight: 2.2,
          backgroundColor: Colors.transparent,
          valueColor: AlwaysStoppedAnimation<Color>(color),
        );
      },
    );
  }
}

const Color _kFloatingPillEmerald = Color(0xFF25E066);
const Color _kFloatingPillActiveInk = Color(0xFF0A0D0B);

const _kShellNavItems = <(TyfsIconGlyph?, String?, String)>[
  (TyfsIconGlyph.bentoHome, null, 'Home'),
  (TyfsIconGlyph.libraryStack, null, 'Library'),
  (null, 'assets/icons/nav_radio.svg', 'Radio'),
  (TyfsIconGlyph.slidersDeck, null, 'Lab'),
];

const _kMinimalXShellNavIcons = <(IconData, IconData)>[
  (Icons.home_outlined, Icons.home_rounded),
  (Icons.library_music_outlined, Icons.library_music_rounded),
  (Icons.sensors_outlined, Icons.sensors_rounded),
  (Icons.tune_outlined, Icons.tune_rounded),
];

const _kMaterial3ShellNavIcons = <IconData>[
  Icons.home_rounded,
  Icons.library_music_rounded,
  Icons.podcasts_rounded,
  Icons.equalizer_rounded,
];

/// Eye-friendly pastel-tonal per-tab accents for Material 3 Expressive nav bar
/// (dark, light): Iris, Slate Blue, Seafoam, Sage.
const _kExpressiveNavTabAccents = <(Color, Color)>[
  (Color(0xFFB59AE8), Color(0xFF6B53A6)),
  (Color(0xFF8BB8E8), Color(0xFF4570A1)),
  (Color(0xFF84C9C2), Color(0xFF39827B)),
  (Color(0xFF8FD1A4), Color(0xFF3B7B50)),
];

Color _expressiveNavAccent(int idx, bool isDark) {
  final (darkColor, lightColor) =
      _kExpressiveNavTabAccents[idx % _kExpressiveNavTabAccents.length];
  return isDark ? darkColor : lightColor;
}

/// Floating rounded capsule dock with Material 3 Expressive ergonomics:
/// - Translucent or tonal M3 stadium container floating above the bottom edge.
/// - Active destination expands into a high-contrast stadium pill with icon +
///   bold label and M3 state-layer ripple feedback.
/// - Inactive destinations sit inside equal circular buttons with tooltips.
class _FloatingPillBottomBar extends StatefulWidget {
  const _FloatingPillBottomBar({
    required this.currentIndex,
    required this.pillAccent,
    required this.pillSurface,
    required this.reduceMotion,
    required this.useMaterial3Icons,
    required this.onSelect,
  });

  final int currentIndex;
  final FloatingNavPillAccent pillAccent;
  final FloatingNavPillSurface pillSurface;
  final bool reduceMotion;
  final bool useMaterial3Icons;
  final ValueChanged<int> onSelect;

  @override
  State<_FloatingPillBottomBar> createState() => _FloatingPillBottomBarState();
}

class _FloatingPillBottomBarState extends State<_FloatingPillBottomBar>
    with TickerProviderStateMixin {
  late final AnimationController _glideCtrl;
  late final AnimationController _stretchCtrl;
  late int _fromIndex;
  late int _toIndex;

  @override
  void initState() {
    super.initState();
    _fromIndex = widget.currentIndex;
    _toIndex = widget.currentIndex;
    _glideCtrl = AnimationController.unbounded(
      vsync: this,
      value: 1.0,
    );
    _stretchCtrl = AnimationController(
      vsync: this,
      duration: PillGlidePhysics.stretchDuration,
      value: 1.0,
    );
  }

  @override
  void didUpdateWidget(covariant _FloatingPillBottomBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.currentIndex != widget.currentIndex) {
      _fromIndex = oldWidget.currentIndex;
      _toIndex = widget.currentIndex;
      if (widget.reduceMotion) {
        _glideCtrl.stop();
        _glideCtrl.value = 1.0;
        _stretchCtrl.value = 1.0;
      } else {
        _glideCtrl.value = 0.0;
        _glideCtrl.animateWith(
          SpringSimulation(
            PillGlidePhysics.glideSpring,
            0.0,
            1.0,
            0.0,
          ),
        );
        _stretchCtrl.forward(from: 0.0);
      }
    }
  }

  @override
  void dispose() {
    _glideCtrl.dispose();
    _stretchCtrl.dispose();
    super.dispose();
  }

  Widget _buildTabIcon({
    required int idx,
    required TyfsIconGlyph? glyph,
    required String? svgAsset,
    required bool active,
    required Color color,
    required SkiftThemeTokens tokens,
    required bool lightSurface,
  }) {
    if (widget.useMaterial3Icons) {
      final expressiveIcons = tokens.useExpressiveIcons;
      final glyphIcon = expressiveIcons
          ? _kMaterial3ShellNavIcons[idx]
          : (active
              ? _kMinimalXShellNavIcons[idx].$2
              : _kMinimalXShellNavIcons[idx].$1);
      return AnimatedScale(
        scale: active ? 1.06 : 1.0,
        duration: widget.reduceMotion ? Duration.zero : MinxMotion.fast,
        curve: Curves.easeOutCubic,
        child: Icon(
          glyphIcon,
          size: expressiveIcons ? 22.5 : 22,
          color: color,
        ),
      );
    }
    if (idx == 0 && tokens.iconFamily == AppIconFamily.classic) {
      return Icon(
        active ? Icons.home_rounded : Icons.home_outlined,
        size: 21.5,
        color: color,
      );
    }
    if (svgAsset != null) {
      return JiggAnimatedChild(
        motion: JiggMotion.chimeWiggle,
        child: buildInlineOrAssetSvg(
          svgAsset,
          size: 20.5,
          colorFilter: ColorFilter.mode(color, BlendMode.srcIn),
          iconFamily: tokens.iconFamily,
          lightSurface: lightSurface,
          muted: !active,
        ),
      );
    }
    return TyfsIcon(
      glyph!,
      size: 20.5,
      strokeWidth: active ? 2.2 : 1.65,
      color: color,
    );
  }

  @override
  Widget build(BuildContext context) {
    final currentIndex = widget.currentIndex;
    final pillAccent = widget.pillAccent;
    final pillSurface = widget.pillSurface;
    final reduceMotion = widget.reduceMotion;
    final useMaterial3Icons = widget.useMaterial3Icons;
    final onSelect = widget.onSelect;
    final tokens = context.tokens;
    final colorScheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final useEmerald =
        !useMaterial3Icons && pillAccent == FloatingNavPillAccent.emerald;
    final isLiquidGlass = pillSurface.isGlass;
    final darkDock = useEmerald || isDark;
    final activePillBg = useEmerald
        ? _kFloatingPillEmerald
        : (useMaterial3Icons
            ? MinxPalette.monoPillBg(context)
            : tokens.navigationFill);
    final activePillInk = useEmerald
        ? _kFloatingPillActiveInk
        : (useMaterial3Icons
            ? MinxPalette.monoPillFg(context)
            : tokens.navigationInk);
    final hasAccentTint = pillSurface.accentTintStrength > 0;
    final darkBodyBase = hasAccentTint
        ? Color.lerp(
            useEmerald ? const Color(0xFF131A16) : const Color(0xFF15141C),
            activePillBg,
            pillSurface.accentTintStrength,
          )!
        : (useEmerald ? const Color(0xFF131A16) : const Color(0xFF15141C));
    final lightBodyBase = hasAccentTint
        ? Color.lerp(
            const Color(0xFFF3EFF8),
            activePillBg,
            pillSurface.accentTintStrength * 0.45,
          )!
        : const Color(0xFFF3EFF8);

    final dockColors = isLiquidGlass
        ? (darkDock
            ? [
                (hasAccentTint
                        ? Color.lerp(Colors.white, activePillBg, 0.22)!
                        : Colors.white)
                    .withAlpha(pillSurface.darkTopAlpha),
                darkBodyBase.withAlpha(pillSurface.darkBodyAlpha),
                Colors.white.withAlpha(pillSurface.darkBottomAlpha),
              ]
            : [
                Colors.white.withAlpha(pillSurface.lightTopAlpha),
                lightBodyBase.withAlpha(pillSurface.lightBodyAlpha),
                Colors.white.withAlpha(pillSurface.lightBottomAlpha),
              ])
        : (useEmerald
            ? const [Color(0xF01C201E), Color(0xF8111412)]
            : (useMaterial3Icons
                ? [
                    colorScheme.surfaceContainerHigh,
                    colorScheme.surfaceContainer,
                  ]
                : (isDark
                    ? const [Color(0xF21B1922), Color(0xF8121118)]
                    : [
                        Colors.white.withAlpha(248),
                        const Color(0xFFF3EFF7).withAlpha(252),
                      ])));
    final dockBorder = isLiquidGlass
        ? (hasAccentTint
                ? Color.lerp(Colors.white, activePillBg, darkDock ? 0.36 : 0.24)!
                : Colors.white)
            .withAlpha(
              darkDock
                  ? pillSurface.darkBorderAlpha
                  : pillSurface.lightBorderAlpha,
            )
        : (useEmerald
            ? Colors.white.withAlpha(26)
            : (useMaterial3Icons
                ? colorScheme.outlineVariant
                : (isDark
                    ? Colors.white.withAlpha(24)
                    : tokens.border.withAlpha(210))));
    final inactiveCircleBg = isLiquidGlass
        ? (darkDock
            ? Colors.white.withAlpha(pillSurface.darkCircleAlpha)
            : Colors.white.withAlpha(pillSurface.lightCircleAlpha))
        : (useEmerald
            ? const Color(0xFF2C302E)
            : (useMaterial3Icons
                ? colorScheme.surfaceContainerHighest.withAlpha(
                    isDark ? 180 : 210,
                  )
                : (isDark ? Colors.white.withAlpha(24) : tokens.surfaceHigh)));
    final inactiveCircleBorder = isLiquidGlass
        ? (hasAccentTint
                ? Color.lerp(Colors.white, activePillBg, darkDock ? 0.26 : 0.16)!
                : Colors.white)
            .withAlpha(
              darkDock
                  ? pillSurface.darkCircleBorderAlpha
                  : pillSurface.lightCircleBorderAlpha,
            )
        : (useEmerald
            ? Colors.white.withAlpha(20)
            : (useMaterial3Icons
                ? colorScheme.outlineVariant
                : (isDark
                    ? Colors.white.withAlpha(18)
                    : tokens.border.withAlpha(140))));
    final inactiveIconInk = useEmerald
        ? const Color(0xE8FFFFFF)
        : (useMaterial3Icons
            ? colorScheme.onSurfaceVariant
            : (isDark ? Colors.white.withAlpha(224) : tokens.isClassicMinimal ? tokens.ink : tokens.inkMuted));

    final animDuration =
        reduceMotion ? Duration.zero : MinxMotion.medium;

    final innerDockContent = Padding(
      padding: const EdgeInsets.all(6),
      child: LayoutBuilder(
        builder: (context, constraints) {
          const count = 4;
          final innerWidth = constraints.maxWidth;
          final gap = innerWidth >= 400
              ? 10.0
              : (innerWidth < 300 ? 6.0 : 8.0);
          final circleSize = innerWidth >= 324
              ? 52.0
              : ((innerWidth - (count - 1) * gap) / (count + 1.25))
                  .clamp(40.0, 52.0);

          final activeWidth = (innerWidth -
                  (count - 1) * circleSize -
                  (count - 1) * gap)
              .clamp(circleSize, innerWidth);
          final pillRadius = BorderRadius.circular(circleSize / 2);
          final activeGradient = isLiquidGlass && !useMaterial3Icons
              ? LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Color.lerp(activePillBg, Colors.white, 0.16)!,
                    activePillBg.withAlpha(232),
                  ],
                )
              : null;

          double slotLeftForActive(int slotIdx, int activeIdx) {
            var x = 0.0;
            for (var i = 0; i < slotIdx; i++) {
              x += (i == activeIdx ? activeWidth : circleSize) + gap;
            }
            return x;
          }

          return SizedBox(
            height: circleSize,
            child: AnimatedBuilder(
              animation: Listenable.merge(
                <Listenable>[_glideCtrl, _stretchCtrl],
              ),
              builder: (context, _) {
                final rawP = _glideCtrl.value;
                final p = rawP.clamp(0.0, 1.0);
                final stretchWave = reduceMotion
                    ? 0.0
                    : PillGlidePhysics.glideStretch(_stretchCtrl.value);

                final startLeft = slotLeftForActive(_fromIndex, _fromIndex);
                final endLeft = slotLeftForActive(_toIndex, _toIndex);
                final stretchPx =
                    (_fromIndex == _toIndex ? 0.0 : activeWidth * 0.12) *
                        stretchWave;
                final pillW = (activeWidth + stretchPx)
                    .clamp(circleSize, innerWidth);
                final rawPillLeft = lerpDouble(startLeft, endLeft, rawP)! -
                    (stretchPx * 0.5);
                final pillLeft =
                    rawPillLeft.clamp(0.0, innerWidth - pillW);

                return Stack(
                  clipBehavior: Clip.none,
                  children: [
                    // Gliding active capsule pill behind the interactive tab row
                    Positioned(
                      left: pillLeft,
                      top: 0,
                      width: pillW,
                      height: circleSize,
                      child: IgnorePointer(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: activeGradient == null ? activePillBg : null,
                            gradient: activeGradient,
                            borderRadius: pillRadius,
                            border: isLiquidGlass
                                ? Border.all(
                                    color: Colors.white.withAlpha(88),
                                    width: 0.9,
                                  )
                                : null,
                            boxShadow: useEmerald
                                ? const [
                                    BoxShadow(
                                      color: Color(0x4525E066),
                                      blurRadius: 14,
                                      offset: Offset(0, 4),
                                    ),
                                  ]
                                : null,
                          ),
                        ),
                      ),
                    ),

                    // Interactive tab slots with smoothly interpolated widths
                    Row(
                      children: List.generate(_kShellNavItems.length, (idx) {
                        final (glyph, svgAsset, label) = _kShellNavItems[idx];
                        final active = idx == currentIndex;
                        final startW =
                            idx == _fromIndex ? activeWidth : circleSize;
                        final endW =
                            idx == _toIndex ? activeWidth : circleSize;
                        final slotW = lerpDouble(startW, endW, p)!;
                        final iconWidget = _buildTabIcon(
                          idx: idx,
                          glyph: glyph,
                          svgAsset: svgAsset,
                          active: active,
                          color: active ? activePillInk : inactiveIconInk,
                          tokens: tokens,
                          lightSurface: active
                              ? activePillBg.computeLuminance() > 0.5
                              : !darkDock,
                        );

                        final rippleColor =
                            (active ? activePillInk : inactiveIconInk)
                                .withAlpha(30);

                        final tabControl = AnimatedContainer(
                          key: active
                              ? Key('floating_pill_active_tab_$idx')
                              : Key('floating_pill_circle_tab_$idx'),
                          duration: animDuration,
                          curve: MinxMotion.emphasizedDecelerate,
                          height: circleSize,
                          decoration: BoxDecoration(
                            color: active
                                ? Colors.transparent
                                : inactiveCircleBg,
                            borderRadius: pillRadius,
                            border: active
                                ? null
                                : Border.all(
                                    color: inactiveCircleBorder,
                                    width: isLiquidGlass ? 0.95 : 0.85,
                                  ),
                          ),
                          child: ClipRRect(
                            borderRadius: pillRadius,
                            child: Material(
                              type: MaterialType.transparency,
                              child: InkWell(
                                key: Key('nav_tab_$idx'),
                                onTap: () => onSelect(idx),
                                borderRadius: pillRadius,
                                splashColor: rippleColor,
                                highlightColor: rippleColor.withAlpha(18),
                                child: Center(
                                  child: active
                                      ? SingleChildScrollView(
                                          scrollDirection: Axis.horizontal,
                                          physics:
                                              const NeverScrollableScrollPhysics(),
                                          child: Padding(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 14,
                                            ),
                                            child: Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                iconWidget,
                                                const SizedBox(width: 7),
                                                Text(
                                                  label,
                                                  maxLines: 1,
                                                  softWrap: false,
                                                  style: context
                                                      .text.labelLarge
                                                      ?.copyWith(
                                                    fontSize: 13.5,
                                                    fontWeight: FontWeight.w700,
                                                    letterSpacing: 0.1,
                                                    color: activePillInk,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        )
                                      : iconWidget,
                                ),
                              ),
                            ),
                          ),
                        );

                        return Padding(
                          padding: EdgeInsets.only(left: idx == 0 ? 0 : gap),
                          child: Semantics(
                            button: true,
                            selected: active,
                            label: label,
                            child: JiggTapRegion(
                              child: SizedBox(
                                width: slotW,
                                height: circleSize,
                                child: active
                                    ? tabControl
                                    : Tooltip(
                                        message: label,
                                        child: tabControl,
                                      ),
                              ),
                            ),
                          ),
                        );
                      }),
                    ),
                  ],
                );
              },
            ),
          );
        },
      ),
    );

    final Widget dockSurface;
    if (isLiquidGlass) {
      dockSurface = DecoratedBox(
        key: const Key('floating_pill_bottom_bar'),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(999),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withAlpha(darkDock ? 105 : 28),
              blurRadius: 26,
              spreadRadius: -2,
              offset: const Offset(0, 10),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(999),
          child: KeyedSubtree(
            key: Key('floating_pill_surface_${pillSurface.id}'),
            child: Stack(
              children: [
                Positioned.fill(
                  child: RepaintBoundary(
                    child: BackdropFilter(
                      filter: ImageFilter.blur(
                        sigmaX: pillSurface.blurSigma.clamp(0.0, 10.0),
                        sigmaY: pillSurface.blurSigma.clamp(0.0, 10.0),
                      ),
                      child: DecoratedBox(
                        key: const Key('floating_pill_liquid_glass_surface'),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(999),
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: dockColors,
                            stops: const [0.0, 0.52, 1.0],
                          ),
                          border: Border.all(
                            color: dockBorder,
                            width: pillSurface.borderWidth,
                          ),
                        ),
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(999),
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [
                                Colors.white.withAlpha(
                                  darkDock
                                      ? pillSurface.darkSpecularAlpha
                                      : pillSurface.lightSpecularAlpha,
                                ),
                                Colors.transparent,
                              ],
                              stops: const [0.0, 0.46],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                innerDockContent,
              ],
            ),
          ),
        ),
      );
    } else {
      dockSurface = DecoratedBox(
        key: const Key('floating_pill_bottom_bar'),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(999),
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: dockColors,
          ),
          border: Border.all(color: dockBorder, width: 1.0),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withAlpha(darkDock ? 128 : 30),
              blurRadius: 24,
              spreadRadius: -2,
              offset: const Offset(0, 10),
            ),
          ],
        ),
        child: KeyedSubtree(
          key: const Key('floating_pill_plain_surface'),
          child: innerDockContent,
        ),
      );
    }

    return SafeArea(
      top: false,
      minimum: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          _kFloatingDockHorizontalMargin,
          4,
          _kFloatingDockHorizontalMargin,
          0,
        ),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: _kFloatingDockMaxWidth),
            child: dockSurface,
          ),
        ),
      ),
    );
  }
}

/// Full-width Material 3 bottom navigation bar with tonal surface container,
/// animated 64×32 stadium active indicator pill, M3 state-layer ripple, and
/// `labelMedium` typography. Uses Material 3 icons only when MinX-M3E
/// UI is enabled.
class _FullWidthBottomBar extends StatelessWidget {
  const _FullWidthBottomBar({
    required this.currentIndex,
    this.surface = ClassicNavBarSurface.liquidGlass,
    this.tone = ClassicNavBarTone.gray,
    this.hasDockedMiniPlayer = false,
    required this.reduceMotion,
    required this.useMaterial3Icons,
    required this.onSelect,
  });

  final int currentIndex;
  final ClassicNavBarSurface surface;
  final ClassicNavBarTone tone;
  final bool hasDockedMiniPlayer;
  final bool reduceMotion;
  final bool useMaterial3Icons;
  final ValueChanged<int> onSelect;

  static const _items = _kShellNavItems;

  Widget _buildTabIcon({
    required int idx,
    required TyfsIconGlyph? glyph,
    required String? svgAsset,
    required bool active,
    required Color color,
    required SkiftThemeTokens tokens,
    required bool isDark,
  }) {
    if (useMaterial3Icons) {
      final expressiveIcons = tokens.useExpressiveIcons;
      final glyphIcon = expressiveIcons
          ? _kMaterial3ShellNavIcons[idx]
          : (active
              ? _kMinimalXShellNavIcons[idx].$2
              : _kMinimalXShellNavIcons[idx].$1);
      return Icon(
        glyphIcon,
        size: expressiveIcons ? 24 : 23,
        color: color,
      );
    }
    if (svgAsset != null) {
      return JiggAnimatedChild(
        motion: JiggMotion.chimeWiggle,
        child: buildInlineOrAssetSvg(
          svgAsset,
          size: 22,
          colorFilter: ColorFilter.mode(color, BlendMode.srcIn),
          iconFamily: tokens.iconFamily,
          lightSurface: !isDark,
          muted: !active,
        ),
      );
    }
    return TyfsIcon(
      glyph!,
      size: 22,
      strokeWidth: active ? 2.1 : 1.55,
      color: color,
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final colorScheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final animDuration = reduceMotion ? Duration.zero : MinxMotion.medium;

    final useLiquidGlass = surface.isLiquidGlass;
    final surfaceColor = _resolvePlainClassicDockColor(
      tokens: tokens,
      colorScheme: colorScheme,
      isDark: isDark,
      useMaterial3: useMaterial3Icons,
      tone: tone,
    );
    final topBorderColor = useMaterial3Icons
        ? colorScheme.outlineVariant
        : (isDark
            ? Colors.white.withAlpha(20)
            : tokens.border.withAlpha(185));
    final indicatorColor = useLiquidGlass
        ? Colors.transparent
        : (useMaterial3Icons
            ? colorScheme.secondaryContainer
            : tokens.accent.withAlpha(isDark ? 46 : 34));
    final activeIconColor = useMaterial3Icons
        ? (useLiquidGlass
            ? (isDark ? Colors.white : colorScheme.primary)
            : colorScheme.onSecondaryContainer)
        : tokens.accent;
    final inactiveIconColor = useMaterial3Icons
        ? (useLiquidGlass && isDark
            ? Colors.white.withAlpha(186)
            : colorScheme.onSurfaceVariant)
        : (isDark
            ? Colors.white.withAlpha(useLiquidGlass ? 176 : 156)
            : tokens.inkMuted);
    final activeLabelColor = useMaterial3Icons
        ? (useLiquidGlass && isDark ? Colors.white : colorScheme.onSurface)
        : tokens.isClassicMinimal ? tokens.ink : tokens.accent;
    final inactiveLabelColor = useMaterial3Icons
        ? (useLiquidGlass && isDark
            ? Colors.white.withAlpha(186)
            : colorScheme.onSurfaceVariant)
        : (useLiquidGlass && isDark
            ? Colors.white.withAlpha(176)
            : tokens.inkMuted);
    final labelShadows = (useLiquidGlass && isDark)
        ? const [
            Shadow(
              color: Color(0x88000000),
              blurRadius: 7,
              offset: Offset(0, 0.8),
            ),
          ]
        : null;

    final activeExpressiveTab =
        useMaterial3Icons && tokens.isMaterial3Expressive;
    final classic = tokens.isClassic;
    final activeGlideColor = classic
        ? tokens.navigationFill
        : useLiquidGlass
        ? (isDark ? Colors.white.withAlpha(26) : Colors.black.withAlpha(14))
        : (activeExpressiveTab
            ? _expressiveNavAccent(currentIndex, isDark)
                .withAlpha(isDark ? 42 : 30)
            : indicatorColor);

    final navContent = SizedBox(
      width: double.infinity,
      child: SafeArea(
        top: false,
        minimum: const EdgeInsets.only(bottom: 8),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 10, 8, 4),
          child: PillGlideTrack(
            count: _items.length,
            selectedIndex: currentIndex,
            pillWidth: 64,
            pillHeight: 32,
            pillTop: 2,
            reduceMotion: reduceMotion,
            pillDecoration: BoxDecoration(
              color: activeGlideColor,
              borderRadius: BorderRadius.circular(16),
              border: useLiquidGlass
                  ? Border.all(
                      color: Colors.white.withAlpha(isDark ? 48 : 110),
                      width: 0.75,
                    )
                  : null,
            ),
            child: Row(
              children: List.generate(_items.length, (idx) {
                final (glyph, svgAsset, label) = _items[idx];
                final active = idx == currentIndex;
                final expressiveTab =
                    useMaterial3Icons && tokens.isMaterial3Expressive;
                final tabAccent = _expressiveNavAccent(idx, isDark);
                final tabActiveIconColor =
                    classic
                        ? tokens.navigationInk
                        : expressiveTab ? tabAccent : activeIconColor;
                final tabActiveLabelColor = expressiveTab
                    ? (useLiquidGlass && isDark
                        ? Colors.white
                        : colorScheme.onSurface)
                    : activeLabelColor;
                final iconColor =
                    active ? tabActiveIconColor : inactiveIconColor;
                return Expanded(
                  child: Semantics(
                    button: true,
                    selected: active,
                    label: label,
                    child: JiggTapRegion(
                      child: InkWell(
                        key: Key('nav_tab_$idx'),
                        onTap: () => onSelect(idx),
                        borderRadius: BorderRadius.circular(16),
                        splashColor: tabActiveIconColor.withAlpha(24),
                        highlightColor: tabActiveIconColor.withAlpha(14),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 2),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              SizedBox(
                                width: 64,
                                height: 32,
                                child: Stack(
                                  alignment: Alignment.center,
                                  children: [
                                    SizedBox(
                                      key: Key('m3_nav_indicator_$idx'),
                                      width: active ? 64 : 0,
                                      height: 32,
                                    ),
                                    AnimatedScale(
                                    scale: active ? 1.04 : 1.0,
                                    duration: animDuration,
                                    curve: MinxMotion.emphasizedDecelerate,
                                    child: _buildTabIcon(
                                      idx: idx,
                                      glyph: glyph,
                                      svgAsset: svgAsset,
                                      active: active,
                                      color: iconColor,
                                      tokens: tokens,
                                      isDark: isDark,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: context.text.labelMedium?.copyWith(
                                fontSize: 12,
                                fontWeight:
                                    active ? FontWeight.w700 : FontWeight.w500,
                                letterSpacing: 0.2,
                                color: active
                                    ? tabActiveLabelColor
                                    : inactiveLabelColor,
                                shadows: labelShadows,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              );
            }),
            ),
          ),
        ),
      ),
    );

    if (!useLiquidGlass) {
      return Material(
        key: const Key('classic_bottom_bar'),
        color: surfaceColor,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        child: hasDockedMiniPlayer
            ? navContent
            : DecoratedBox(
                decoration: BoxDecoration(
                  border: Border(
                    top: BorderSide(
                      color: topBorderColor,
                      width: useMaterial3Icons ? 0.6 : 1.0,
                    ),
                  ),
                ),
                child: navContent,
              ),
      );
    }

    return ClipRRect(
      key: const Key('classic_bottom_bar'),
      child: Stack(
        children: [
          Positioned.fill(
            child: RepaintBoundary(
              child: SkiftLiquidGlassBackdrop(
                isDark: isDark,
                borderRadius: BorderRadius.zero,
                accentTint: isDark && tone.isAmoled ? Colors.black : null,
                topBorderOnly: true,
                showBorder: !hasDockedMiniPlayer,
              ),
            ),
          ),
          Material(
            type: MaterialType.transparency,
            child: navContent,
          ),
        ],
      ),
    );
  }
}

/// Morphing navigation bar that transforms into 3 standalone floating pieces:
/// 1 full-circle button on the left | 1 fully-pill Mini-Player with full nav-bar
/// border in the center | 1 full-circle button on the right.
class _DockedCenterMiniNavBar extends StatefulWidget {
  const _DockedCenterMiniNavBar({
    required this.dockProgress,
    this.squashImpact = 0.0,
    this.dragOffsetY = 0.0,
    required this.isDragging,
    required this.isFloatingNav,
    required this.currentIndex,
    required this.pillAccent,
    required this.pillSurface,
    required this.classicSurface,
    required this.classicTone,
    required this.reduceMotion,
    required this.useMaterial3Icons,
    required this.title,
    required this.artist,
    required this.artworkUrl,
    required this.localCoverPath,
    required this.seed,
    required this.isLive,
    required this.isPlaying,
    required this.isBuffering,
    required this.duration,
    required this.positionListenable,
    required this.isVideoActive,
    required this.videoController,
    required this.videoSurfaceBuilder,
    required this.videoAspectRatio,
    required this.showProgressBar,
    required this.swipeToSkipEnabled,
    required this.onSelect,
    required this.onExpand,
    required this.onPlayPause,
    required this.onNext,
    required this.onPrevious,
    required this.onUndockDragStart,
    required this.onUndockDragUpdate,
    required this.onUndockDragEnd,
  });

  final double dockProgress;
  final double squashImpact;
  final double dragOffsetY;
  final bool isDragging;
  final bool isFloatingNav;
  final int currentIndex;
  final FloatingNavPillAccent pillAccent;
  final FloatingNavPillSurface pillSurface;
  final ClassicNavBarSurface classicSurface;
  final ClassicNavBarTone classicTone;
  final bool reduceMotion;
  final bool useMaterial3Icons;

  final String title;
  final String artist;
  final String artworkUrl;
  final String localCoverPath;
  final int seed;
  final bool isLive;
  final bool isPlaying;
  final bool isBuffering;
  final Duration duration;
  final ValueListenable<Duration> positionListenable;
  final bool isVideoActive;
  final VideoPlayerController? videoController;
  final Widget Function(VideoPlayerController)? videoSurfaceBuilder;
  final double videoAspectRatio;
  final bool showProgressBar;
  final bool swipeToSkipEnabled;

  final ValueChanged<int> onSelect;
  final VoidCallback? onExpand;
  final VoidCallback onPlayPause;
  final VoidCallback onNext;
  final VoidCallback onPrevious;
  final VoidCallback onUndockDragStart;
  final ValueChanged<double> onUndockDragUpdate;
  final ValueChanged<double> onUndockDragEnd;

  @override
  State<_DockedCenterMiniNavBar> createState() =>
      _DockedCenterMiniNavBarState();
}

class _DockedCenterMiniNavBarState extends State<_DockedCenterMiniNavBar> {
  bool _showQuickSwitcher = false;

  Widget _buildTabIcon({
    required int idx,
    required bool active,
    required Color color,
    required SkiftThemeTokens tokens,
    required bool lightSurface,
    double size = 21.0,
  }) {
    final (glyph, svgAsset, _) = _kShellNavItems[idx];
    if (widget.useMaterial3Icons) {
      final expressiveIcons = tokens.useExpressiveIcons;
      final glyphIcon = expressiveIcons
          ? _kMaterial3ShellNavIcons[idx]
          : (active
              ? _kMinimalXShellNavIcons[idx].$2
              : _kMinimalXShellNavIcons[idx].$1);
      return Icon(glyphIcon, size: size + 1.0, color: color);
    }
    if (idx == 0 && tokens.iconFamily == AppIconFamily.classic) {
      return Icon(
        active ? Icons.home_rounded : Icons.home_outlined,
        size: size + 1.0,
        color: color,
      );
    }
    if (svgAsset != null) {
      return buildInlineOrAssetSvg(
        svgAsset,
        size: size,
        colorFilter: ColorFilter.mode(color, BlendMode.srcIn),
        iconFamily: tokens.iconFamily,
        lightSurface: lightSurface,
        muted: !active,
      );
    }
    return TyfsIcon(
      glyph!,
      size: size,
      strokeWidth: active ? 2.2 : 1.65,
      color: color,
    );
  }

  Widget _buildStandaloneCircleButton({
    required BuildContext context,
    required Key buttonKey,
    required int idx,
    required bool active,
    required SkiftThemeTokens tokens,
    required bool darkDock,
    required bool useLiquidGlass,
    required bool useEmerald,
    required Color activeBg,
    required Color activeInk,
    required Color plainSurfaceBg,
    required Color borderColor,
    required Color inactiveInk,
    required Duration animDuration,
    required VoidCallback onTap,
    VoidCallback? onLongPress,
  }) {
    final (_, _, label) = _kShellNavItems[idx];
    final iconColor = active ? activeInk : inactiveInk;
    final lightSurface = active
        ? activeBg.computeLuminance() > 0.5
        : !darkDock;
    const double circleSize = 54.0;
    final circleRadius = BorderRadius.circular(circleSize / 2);

    final Widget content = Material(
      type: MaterialType.transparency,
      child: InkWell(
        key: buttonKey,
        onTap: onTap,
        onLongPress: onLongPress,
        customBorder: const CircleBorder(),
        splashColor: iconColor.withAlpha(36),
        highlightColor: iconColor.withAlpha(18),
        child: Center(
          child: AnimatedScale(
            scale: active ? 1.08 : 1.0,
            duration: animDuration,
            curve: Curves.easeOutBack,
            child: _buildTabIcon(
              idx: idx,
              active: active,
              color: iconColor,
              tokens: tokens,
              lightSurface: lightSurface,
              size: 21.0,
            ),
          ),
        ),
      ),
    );

    final Widget shell;
    if (active) {
      shell = AnimatedContainer(
        duration: animDuration,
        curve: Curves.easeOutCubic,
        width: circleSize,
        height: circleSize,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: activeBg,
          border: Border.all(
            color: useLiquidGlass
                ? Colors.white.withAlpha(92)
                : borderColor,
            width: 0.95,
          ),
          boxShadow: [
            BoxShadow(
              color: (useEmerald ? _kFloatingPillEmerald : activeBg)
                  .withAlpha(darkDock ? 82 : 54),
              blurRadius: 16,
              offset: const Offset(0, 5),
            ),
          ],
        ),
        child: content,
      );
    } else if (useLiquidGlass) {
      shell = SizedBox(
        width: circleSize,
        height: circleSize,
        child: ClipOval(
          child: Stack(
            children: [
              Positioned.fill(
                child: SkiftLiquidGlassBackdrop(
                  isDark: darkDock,
                  borderRadius: circleRadius,
                  accentTint: useEmerald ? _kFloatingPillEmerald : null,
                  showBorder: true,
                ),
              ),
              content,
            ],
          ),
        ),
      );
    } else {
      shell = Container(
        width: circleSize,
        height: circleSize,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: plainSurfaceBg,
          border: Border.all(color: borderColor, width: 0.95),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withAlpha(darkDock ? 86 : 24),
              blurRadius: 16,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: content,
      );
    }

    return Semantics(
      button: true,
      selected: active,
      label: label,
      child: Tooltip(message: label, child: shell),
    );
  }

  Widget _buildQuickSwitcherPopover({
    required BuildContext context,
    required SkiftThemeTokens tokens,
    required bool darkDock,
    required bool useLiquidGlass,
    required bool useEmerald,
    required Color activeBg,
    required Color activeInk,
    required Color plainSurfaceBg,
    required Color borderColor,
    required Color inactiveInk,
  }) {
    final radius = BorderRadius.circular(999);
    final row = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: List.generate(_kShellNavItems.length, (idx) {
          final active = idx == widget.currentIndex;
          final (_, _, label) = _kShellNavItems[idx];
          return Padding(
            padding: EdgeInsets.only(left: idx == 0 ? 0 : 6),
            child: Semantics(
              button: true,
              selected: active,
              label: label,
              child: InkWell(
                key: Key('docked_quick_tab_$idx'),
                onTap: () {
                  setState(() => _showQuickSwitcher = false);
                  widget.onSelect(idx);
                },
                borderRadius: radius,
                child: Container(
                  height: 36,
                  padding: const EdgeInsets.symmetric(horizontal: 11),
                  decoration: BoxDecoration(
                    color: active ? activeBg : Colors.transparent,
                    borderRadius: radius,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _buildTabIcon(
                        idx: idx,
                        active: active,
                        color: active ? activeInk : inactiveInk,
                        tokens: tokens,
                        lightSurface: active
                            ? activeBg.computeLuminance() > 0.5
                            : !darkDock,
                        size: 17.5,
                      ),
                      if (active) ...[
                        const SizedBox(width: 5),
                        Text(
                          label,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: activeInk,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          );
        }),
      ),
    );

    if (useLiquidGlass) {
      return ClipRRect(
        borderRadius: radius,
        child: Stack(
          children: [
            Positioned.fill(
              child: SkiftLiquidGlassBackdrop(
                isDark: darkDock,
                borderRadius: radius,
                accentTint: useEmerald ? _kFloatingPillEmerald : null,
                showBorder: true,
              ),
            ),
            Material(type: MaterialType.transparency, child: row),
          ],
        ),
      );
    }

    return Container(
      decoration: BoxDecoration(
        color: plainSurfaceBg,
        borderRadius: radius,
        border: Border.all(color: borderColor, width: 0.95),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withAlpha(darkDock ? 96 : 28),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Material(type: MaterialType.transparency, child: row),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final colorScheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final rawT = widget.dockProgress;
    final animDuration = widget.reduceMotion ? Duration.zero : MinxMotion.fast;

    final useEmerald = widget.isFloatingNav &&
        !widget.useMaterial3Icons &&
        widget.pillAccent == FloatingNavPillAccent.emerald;
    final darkDock = useEmerald || isDark;
    final useLiquidGlass = widget.isFloatingNav
        ? widget.pillSurface.isGlass
        : widget.classicSurface.isLiquidGlass;
    final curvedEnterT = rawT;

    final activeBg = useEmerald
        ? _kFloatingPillEmerald
        : (widget.useMaterial3Icons
            ? MinxPalette.monoPillBg(context)
            : tokens.navigationFill);
    final activeInk = useEmerald
        ? _kFloatingPillActiveInk
        : (widget.useMaterial3Icons
            ? MinxPalette.monoPillFg(context)
            : tokens.navigationInk);
    final plainSurfaceBg = useEmerald
        ? const Color(0xF6131715)
        : (widget.useMaterial3Icons
            ? colorScheme.surfaceContainerHigh
            : (isDark
                ? (widget.classicTone.isAmoled
                    ? const Color(0xFA060609)
                    : const Color(0xF616151D))
                : Colors.white.withAlpha(250)));
    final borderColor = useLiquidGlass
        ? Colors.white.withAlpha(
            darkDock
                ? widget.pillSurface.darkBorderAlpha
                : widget.pillSurface.lightBorderAlpha,
          )
        : (useEmerald
            ? Colors.white.withAlpha(28)
            : (widget.useMaterial3Icons
                ? colorScheme.outlineVariant
                : (isDark
                    ? Colors.white.withAlpha(26)
                    : tokens.border.withAlpha(210))));
    final inactiveInk = useEmerald
        ? const Color(0xE8FFFFFF)
        : (widget.useMaterial3Icons
            ? colorScheme.onSurfaceVariant
            : (darkDock ? Colors.white.withAlpha(224) : tokens.isClassicMinimal ? tokens.ink : tokens.inkMuted));

    final rightTabIdx = widget.currentIndex > 0 ? widget.currentIndex : 1;
    final sideSlide = (1.0 - curvedEnterT) * 26.0;
    final sideScale = lerpDouble(0.76, 1.0, curvedEnterT)!.clamp(0.72, 1.06);

    final leftCircle = _buildStandaloneCircleButton(
      context: context,
      buttonKey: const Key('nav_tab_0'),
      idx: 0,
      active: widget.currentIndex == 0,
      tokens: tokens,
      darkDock: darkDock,
      useLiquidGlass: useLiquidGlass,
      useEmerald: useEmerald,
      activeBg: activeBg,
      activeInk: activeInk,
      plainSurfaceBg: plainSurfaceBg,
      borderColor: borderColor,
      inactiveInk: inactiveInk,
      animDuration: animDuration,
      onTap: () {
        if (_showQuickSwitcher) {
          setState(() => _showQuickSwitcher = false);
        }
        widget.onSelect(0);
      },
      onLongPress: () {
        HapticFeedback.selectionClick();
        setState(() => _showQuickSwitcher = !_showQuickSwitcher);
      },
    );

    final leftButton = Transform.translate(
      offset: Offset(sideSlide, 0),
      child: Transform.scale(scale: sideScale, child: leftCircle),
    );

    final rightCircle = _buildStandaloneCircleButton(
      context: context,
      buttonKey: Key('nav_tab_$rightTabIdx'),
      idx: rightTabIdx,
      active: widget.currentIndex > 0,
      tokens: tokens,
      darkDock: darkDock,
      useLiquidGlass: useLiquidGlass,
      useEmerald: useEmerald,
      activeBg: activeBg,
      activeInk: activeInk,
      plainSurfaceBg: plainSurfaceBg,
      borderColor: borderColor,
      inactiveInk: inactiveInk,
      animDuration: animDuration,
      onTap: () {
        if (widget.currentIndex == 0) {
          setState(() => _showQuickSwitcher = false);
          widget.onSelect(1);
        } else {
          HapticFeedback.selectionClick();
          setState(() => _showQuickSwitcher = !_showQuickSwitcher);
        }
      },
      onLongPress: () {
        HapticFeedback.selectionClick();
        setState(() => _showQuickSwitcher = !_showQuickSwitcher);
      },
    );

    final rightButton = Transform.translate(
      offset: Offset(-sideSlide, 0),
      child: Transform.scale(scale: sideScale, child: rightCircle),
    );

    final centerMiniCard = _DockedCenterMiniPlayer(
      title: widget.title,
      artist: widget.artist,
      artworkUrl: widget.artworkUrl,
      localCoverPath: widget.localCoverPath,
      seed: widget.seed,
      isLive: widget.isLive,
      isPlaying: widget.isPlaying,
      isBuffering: widget.isBuffering,
      duration: widget.duration,
      positionListenable: widget.positionListenable,
      isVideoActive: widget.isVideoActive,
      videoController: widget.videoController,
      videoSurfaceBuilder: widget.videoSurfaceBuilder,
      videoAspectRatio: widget.videoAspectRatio,
      showProgressBar: widget.showProgressBar,
      swipeToSkipEnabled: widget.swipeToSkipEnabled,
      darkSurface: darkDock,
      useLiquidGlass: useLiquidGlass,
      useEmerald: useEmerald,
      plainSurfaceBg: plainSurfaceBg,
      borderColor: borderColor,
      accentColor: activeBg,
      isDragging: widget.isDragging,
      onExpand: widget.onExpand,
      onPlayPause: widget.onPlayPause,
      onNext: widget.onNext,
      onPrevious: widget.onPrevious,
      onUndockDragStart: widget.onUndockDragStart,
      onUndockDragUpdate: widget.onUndockDragUpdate,
      onUndockDragEnd: widget.onUndockDragEnd,
    );

    final isCancelSettling = !widget.isDragging && widget.dragOffsetY < -0.01;
    final isDragActive = widget.isDragging || isCancelSettling;
    final liftProgress = ((-widget.dragOffsetY).clamp(0.0, 80.0) / 80.0);
    final centerOffsetY =
        isDragActive ? widget.dragOffsetY : (1.0 - curvedEnterT) * -36.0;
    final centerScaleX = isDragActive
        ? (1.0 - liftProgress * 0.03)
        : (lerpDouble(0.88, 1.0, curvedEnterT)! + widget.squashImpact * 0.05);
    final centerScaleY = isDragActive
        ? (1.0 + liftProgress * 0.055)
        : (lerpDouble(0.90, 1.0, curvedEnterT)! - widget.squashImpact * 0.072);

    // Keep Transform wrappers mounted unconditionally so starting or ending
    // an undock drag never unmounts _DockedCenterMiniPlayer's GestureDetector.
    final centerPillMini = Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10),
        child: Transform.translate(
          offset: Offset(0, centerOffsetY),
          child: Transform(
            alignment: Alignment.center,
            transform: Matrix4.diagonal3Values(
              centerScaleX,
              centerScaleY,
              1.0,
            ),
            child: centerMiniCard,
          ),
        ),
      ),
    );

    return SafeArea(
      key: widget.isFloatingNav
          ? const Key('floating_pill_bottom_bar')
          : const Key('classic_bottom_bar'),
      top: false,
      minimum: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: _kFloatingDockHorizontalMargin,
        ),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: _kFloatingDockMaxWidth),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (_showQuickSwitcher)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: _buildQuickSwitcherPopover(
                        context: context,
                        tokens: tokens,
                        darkDock: darkDock,
                        useLiquidGlass: useLiquidGlass,
                        useEmerald: useEmerald,
                        activeBg: activeBg,
                        activeInk: activeInk,
                        plainSurfaceBg: plainSurfaceBg,
                        borderColor: borderColor,
                        inactiveInk: inactiveInk,
                      ),
                    ),
                  ),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    leftButton,
                    centerPillMini,
                    rightButton,
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Fully-pill center Mini-Player styled with the navigation bar's full border
/// and glass/plain surface, nestled between 2 standalone full-circle buttons.
class _DockedCenterMiniPlayer extends StatefulWidget {
  const _DockedCenterMiniPlayer({
    required this.title,
    required this.artist,
    required this.artworkUrl,
    required this.localCoverPath,
    required this.seed,
    required this.isLive,
    required this.isPlaying,
    required this.isBuffering,
    required this.duration,
    required this.positionListenable,
    required this.isVideoActive,
    required this.videoController,
    required this.videoSurfaceBuilder,
    required this.videoAspectRatio,
    required this.showProgressBar,
    required this.swipeToSkipEnabled,
    required this.darkSurface,
    required this.useLiquidGlass,
    required this.useEmerald,
    required this.plainSurfaceBg,
    required this.borderColor,
    required this.accentColor,
    required this.isDragging,
    required this.onExpand,
    required this.onPlayPause,
    required this.onNext,
    required this.onPrevious,
    required this.onUndockDragStart,
    required this.onUndockDragUpdate,
    required this.onUndockDragEnd,
  });

  final String title;
  final String artist;
  final String artworkUrl;
  final String localCoverPath;
  final int seed;
  final bool isLive;
  final bool isPlaying;
  final bool isBuffering;
  final Duration duration;
  final ValueListenable<Duration> positionListenable;
  final bool isVideoActive;
  final VideoPlayerController? videoController;
  final Widget Function(VideoPlayerController)? videoSurfaceBuilder;
  final double videoAspectRatio;
  final bool showProgressBar;
  final bool swipeToSkipEnabled;
  final bool darkSurface;
  final bool useLiquidGlass;
  final bool useEmerald;
  final Color plainSurfaceBg;
  final Color borderColor;
  final Color accentColor;
  final bool isDragging;
  final VoidCallback? onExpand;
  final VoidCallback onPlayPause;
  final VoidCallback onNext;
  final VoidCallback onPrevious;
  final VoidCallback onUndockDragStart;
  final ValueChanged<double> onUndockDragUpdate;
  final ValueChanged<double> onUndockDragEnd;

  @override
  State<_DockedCenterMiniPlayer> createState() =>
      _DockedCenterMiniPlayerState();
}

class _DockedCenterMiniPlayerState extends State<_DockedCenterMiniPlayer> {
  bool _pressed = false;
  bool _isUndocking = false;
  double _dragAccum = 0.0;
  double? _lastGlobalY;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final dark = widget.darkSurface;
    final primaryText = dark ? Colors.white : tokens.ink;
    final secondaryText =
        dark ? Colors.white.withAlpha(176) : tokens.inkMuted;
    final effectiveBorder = widget.isDragging
        ? widget.accentColor.withAlpha(210)
        : widget.borderColor;
    const pillRadius = BorderRadius.all(Radius.circular(999));

    final innerContent = Stack(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 6, 8, 6),
          child: Row(
            children: [
              ClipOval(
                child: SizedBox(
                  width: 38,
                  height: 38,
                  child: MiniPlayerCoverSlot(
                    borderRadius: 19,
                    child: TrackArtwork(
                      imageUrl: widget.artworkUrl,
                      localPath: widget.localCoverPath,
                      seed: widget.seed,
                      size: 38,
                      radius: 19,
                      isLive: widget.isLive,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    MarqueeText(
                      widget.title,
                      velocityPxPerSec: 30.0,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: primaryText,
                        height: 1.15,
                      ),
                    ),
                    const SizedBox(height: 1.5),
                    Text(
                      widget.artist,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w500,
                        color: secondaryText,
                        height: 1.15,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: widget.onPlayPause,
                child: Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: dark
                        ? Colors.white.withAlpha(24)
                        : Colors.black.withAlpha(14),
                    shape: BoxShape.circle,
                  ),
                  child: Center(
                    child: widget.isBuffering
                        ? SizedBox(
                            width: 15,
                            height: 15,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.0,
                              color: primaryText,
                            ),
                          )
                        : Icon(
                            widget.isPlaying
                                ? Icons.pause_rounded
                                : Icons.play_arrow_rounded,
                            size: 20,
                            color: primaryText,
                          ),
                  ),
                ),
              ),
            ],
          ),
        ),
        if (widget.showProgressBar && !widget.isLive)
          Positioned(
            left: 22,
            right: 22,
            bottom: 0,
            child: _MiniPlayerProgressFilament(
              isLive: widget.isLive,
              duration: widget.duration,
              positionListenable: widget.positionListenable,
              color: widget.accentColor,
            ),
          ),
      ],
    );

    final pillBody = widget.useLiquidGlass
        ? SizedBox(
            height: 54,
            child: ClipRRect(
              borderRadius: pillRadius,
              child: Stack(
                children: [
                  Positioned.fill(
                    child: SkiftLiquidGlassBackdrop(
                      isDark: dark,
                      borderRadius: pillRadius,
                      accentTint:
                          widget.useEmerald ? _kFloatingPillEmerald : null,
                      showBorder: true,
                    ),
                  ),
                  innerContent,
                  if (widget.isDragging)
                    Positioned.fill(
                      child: IgnorePointer(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            borderRadius: pillRadius,
                            border: Border.all(
                              color: effectiveBorder,
                              width: 1.35,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          )
        : Container(
            height: 54,
            decoration: BoxDecoration(
              color: widget.plainSurfaceBg,
              borderRadius: pillRadius,
              border: Border.all(
                color: effectiveBorder,
                width: widget.isDragging ? 1.35 : 0.95,
              ),
              boxShadow: [
                BoxShadow(
                  color: widget.isDragging
                      ? widget.accentColor.withAlpha(78)
                      : Colors.black.withAlpha(dark ? 90 : 24),
                  blurRadius: widget.isDragging ? 18 : 20,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: pillRadius,
              child: innerContent,
            ),
          );

    return GestureDetector(
      key: const Key('docked_center_mini_player'),
      dragStartBehavior: DragStartBehavior.down,
      onTapDown: widget.onExpand == null
          ? null
          : (_) => setState(() => _pressed = true),
      onTapUp: widget.onExpand == null
          ? null
          : (_) => setState(() => _pressed = false),
      onTapCancel: widget.onExpand == null
          ? null
          : () => setState(() => _pressed = false),
      onTap: widget.onExpand,
      onVerticalDragStart: (details) {
        if (_pressed) setState(() => _pressed = false);
        _isUndocking = false;
        _dragAccum = 0.0;
        _lastGlobalY = details.globalPosition.dy;
      },
      onVerticalDragUpdate: (details) {
        final dy = _lastGlobalY == null
            ? (details.primaryDelta ?? 0.0)
            : (details.globalPosition.dy - _lastGlobalY!);
        _lastGlobalY = details.globalPosition.dy;
        _dragAccum += dy;
        if (!_isUndocking && _dragAccum < -6.0) {
          _isUndocking = true;
          widget.onUndockDragStart();
          widget.onUndockDragUpdate(_dragAccum);
        } else if (_isUndocking) {
          widget.onUndockDragUpdate(dy);
        }
      },
      onVerticalDragEnd: (details) {
        final vy = details.primaryVelocity ?? 0.0;
        if (_isUndocking) {
          _isUndocking = false;
          widget.onUndockDragEnd(vy);
        } else if (vy < -280) {
          widget.onUndockDragStart();
          widget.onUndockDragEnd(vy);
        }
        _dragAccum = 0.0;
        _lastGlobalY = null;
      },
      onVerticalDragCancel: () {
        if (_isUndocking) {
          _isUndocking = false;
          widget.onUndockDragEnd(0.0);
        }
        _dragAccum = 0.0;
        _lastGlobalY = null;
      },
      onHorizontalDragEnd: widget.swipeToSkipEnabled
          ? (details) {
              final v = details.primaryVelocity ?? 0.0;
              if (v < -200) {
                widget.onNext();
              } else if (v > 200) {
                widget.onPrevious();
              }
            }
          : null,
      child: AnimatedScale(
        scale: _pressed ? 0.968 : 1.0,
        duration: Duration(milliseconds: _pressed ? 80 : 170),
        curve: _pressed ? Curves.easeOut : Curves.easeOutBack,
        child: MiniPlayerSurface(child: pillBody),
      ),
    );
  }
}
