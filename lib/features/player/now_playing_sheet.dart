import '../../shared/widgets/classic_heading.dart';
import '../../shared/widgets/classic_backdrop.dart';
import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/audio/audio_output_service.dart';
import '../../core/audio/skift_audio_controller.dart';
import '../../core/downloads/music_download_controller.dart';
import '../../core/models/audio_fx_state.dart';
import '../../core/models/media_track.dart';
import '../../core/models/music_style.dart';
import '../../core/models/player_appearance.dart';
import '../../core/providers/skift_providers.dart';
import 'listening_screen.dart';
import '../deck/widgets/sound_lab_minimal_widgets.dart';
import '../discovery/discovery_sheet.dart';
import '../../core/share/music_share_service.dart';
import '../../core/theme/cover_color_extractor.dart';
import '../../core/theme/skift_scroll_behavior.dart';
import '../../core/theme/skift_theme.dart';
import '../../core/video/skift_video_controller.dart';
import '../../shared/widgets/classic_settings_icons.dart';
import '../../shared/widgets/inline_svg_icons.dart';
import '../../shared/widgets/jigg_icon.dart';
import '../../shared/widgets/marquee_text.dart';
import '../../shared/widgets/minx_m3e_kit.dart';
import '../../shared/widgets/minx_m3e_player_kit.dart';
import '../../shared/widgets/track_artwork.dart';
import '../../shared/widgets/track_download_share_actions.dart';
import '../../shared/widgets/tyfs_icons.dart';
import '../search/widgets/ytm_artist_channel_sheet.dart';
import '../visualizer/ncs_visualizer_screen.dart';
import '../visualizer/ncs_visualizer_state.dart';
import '../visualizer/widgets/ncs_visualizer_settings_sheet.dart';
import '../visualizer/widgets/now_playing_ncs_stage.dart';
import 'player_visibility.dart';
import 'replay_jump.dart';
import 'widgets/aurelia_player_view.dart';
import 'widgets/car_dap_player_view.dart';
import 'widgets/card_stack_player_view.dart';
import 'widgets/connect_device_sheet.dart';
import 'widgets/fx_console_sheet.dart';
import 'widgets/glued_cover_blur_backdrop.dart';
import 'widgets/horizon_noir_player_view.dart';
import 'widgets/immersive_glass_player_view.dart';
import 'widgets/luma_aura_player_view.dart';
import 'widgets/lyrics_stage.dart';
import 'widgets/lyric_tools_page.dart';
import 'widgets/mini_player_cover_anchor.dart';
import 'widgets/waveform_page.dart';
import 'widgets/mixify_controls_section.dart';
import 'widgets/mixify_lyrics_stage.dart';
import 'widgets/mixify_track_fade.dart';
import 'widgets/player_appearance_selector.dart';
import 'widgets/playback_sessions_sheet.dart';
import 'widgets/quality_picker_sheet.dart';
import 'widgets/signal_path_sheet.dart';
import 'widgets/video_stage.dart';
import 'widgets/vinyl_deck_player_view.dart';

enum NowPlayingTab { song, lyrics, fx }

enum _PlayerDrawer {
  none,
  style,
  appearance,
  visualizer,
  lyrics,
  fx,
  queue,
  sleep,
  more,
}

/// Exact 1:1 Flutter port of Skift Web's full-screen mobile Now Playing sheet
/// (`player.php` -> `normal-player.js` + `normal-player.css` + `minimal-theme.css`):
/// - Calm Charcoal Obsidian canvas (`#141219`), Drawer (`#0C0B0F`), Wordmark Lilac (`#DDB7F9`)
/// - Minimal top bar: naked `⌄` close chevron; right pills `Artwork`, `⚡ Original`, `⋮`
/// - Centered square rounded album artwork with deep drop shadow
/// - Track title + artist + naked minimal heart icon (no circle, no "Like" text)
/// - Compact inline pill row above scrubber: `🎤 Lyrics`, Queue, FX/Studio, Sleep, Quality
/// - Ultra-thin 3px precision scrubber (`#DDB7F9` fill, pearl/lilac thumb) + elapsed & `-remaining`
/// - Spacious borderless 5-control transport row with 62px `#DDB7F9` Play/Pause circle
/// - Naked bottom `LYRICS` label + 134x4.5px swipe-up bar opening the full-screen Lyrics drawer
class NowPlayingSheet extends ConsumerStatefulWidget {
  const NowPlayingSheet({
    super.key,
    this.initialTab = NowPlayingTab.song,
  });

  final NowPlayingTab initialTab;

  static bool isOpen = false;

  static Future<void> show(
    BuildContext context, {
    NowPlayingTab initialTab = NowPlayingTab.song,
  }) {
    MediaTrack? currentTrack;
    var isClassicDefault = false;
    var isMixify = false;
    var settingsReduceMotion = false;
    try {
      final container = ProviderScope.containerOf(context, listen: false);
      currentTrack = container.read(audioControllerProvider).currentTrack;
      if (currentTrack?.isLive == true ||
          currentTrack?.provider == TrackProvider.radio) {
        return Future<void>.value();
      }
      final settings = container.read(appSettingsProvider);
      settingsReduceMotion = settings.reduceMotion;
      isMixify = settings.playerAppearance == MusicPlayerAppearance.classic &&
          settings.classicPlayerStyle == ClassicPlayerStyle.mixify;
      isClassicDefault =
          settings.playerAppearance == MusicPlayerAppearance.classic &&
              settings.classicPlayerStyle == ClassicPlayerStyle.defaultStyle;
    } catch (_) {
      // Isolated widget tests without a ProviderScope open NowPlayingSheet directly.
    }

    final reduceMotion =
        (MediaQuery.maybeDisableAnimationsOf(context) ?? false) ||
            settingsReduceMotion;
    final sourceAnchor = (!reduceMotion &&
            (isClassicDefault || isMixify) &&
            currentTrack != null &&
            initialTab == NowPlayingTab.song)
        ? MiniPlayerCoverAnchor.capture()
        : null;
    final useClassicSharedCover = !reduceMotion &&
        isClassicDefault &&
        currentTrack != null &&
        sourceAnchor != null &&
        initialTab == NowPlayingTab.song;
    if (useClassicSharedCover) {
      MiniPlayerCoverAnchor.flightActive.value = true;
      FullPlayerCoverAnchor.flightActive.value = true;
    }
    isOpen = true;
    return Navigator.of(context, rootNavigator: true)
        .push<void>(
          _NowPlayingRoute(
            initialTab: initialTab,
            reduceMotion: reduceMotion,
            useClassicSharedCover: useClassicSharedCover,
            useMixifyReturn: isMixify && !reduceMotion,
            initialTrack: currentTrack,
            initialSource: sourceAnchor,
          ),
        )
        .whenComplete(() {
          isOpen = false;
        });
  }

  @override
  ConsumerState<NowPlayingSheet> createState() => _NowPlayingSheetState();
}

/// Layout and the initial snapshot can each miss the next vsync. Charging
/// those stalls to the steep opening curve would skip most of the slide.
/// Only correct missed frames during startup. After that, use wall time.
class _PlayerEntranceSimulation extends Simulation {
  _PlayerEntranceSimulation(Duration duration, double refreshRate)
      : _duration = duration.inMicroseconds / Duration.microsecondsPerSecond,
        _frame = 1 / (refreshRate > 0 ? refreshRate : 60);

  final double _duration;
  final double _frame;
  double _previous = 0;
  double _lostTime = 0;
  int _startupFrames = 2;

  @override
  double x(double time) {
    if (_startupFrames > 0 && time > _previous) {
      final delta = time - _previous;
      if (delta > 2 * _frame) _lostTime += delta - _frame;
      _previous = time;
      _startupFrames--;
    }
    return ((time - _lostTime) / _duration).clamp(0.0, 1.0);
  }

  @override
  double dx(double time) => isDone(time) ? 0 : 1 / _duration;

  @override
  bool isDone(double time) => x(time) >= 1;
}

/// Pure GPU-composited full-screen route for [NowPlayingSheet].
///
/// When Classic Default player is active (in Classic UI, MinX-M3E, or AppleX)
/// and a song is loaded, performs an Apple Music-style 120 fps shared-element
/// cover zoom directly from the mini-player thumbnail to
/// `classic_default_cover_card` and shrinks back on dismiss. Mixify keeps
/// its immersive entrance and only separates the artwork on return.
class _NowPlayingRoute extends PageRoute<void> {
  _NowPlayingRoute({
    required this.initialTab,
    required this.reduceMotion,
    this.useClassicSharedCover = false,
    this.useMixifyReturn = false,
    this.initialTrack,
    this.initialSource,
  })  : _classicSharedStillActive = useClassicSharedCover,
        _flightTrack = initialTrack,
        _flightSource = initialSource,
        super(fullscreenDialog: true);

  final NowPlayingTab initialTab;
  final bool reduceMotion;
  final bool useClassicSharedCover;
  final bool useMixifyReturn;
  final _mixifyBackdrop = GlobalKey(debugLabel: 'Mixify artwork bounds');
  bool _mixifyFlying = false;
  bool _borderlessCover = false;

  static Key? mixifyBackdropKey(BuildContext context) {
    final route = ModalRoute.of(context);
    return route is _NowPlayingRoute ? route._mixifyBackdrop : null;
  }
  final MediaTrack? initialTrack;
  final MiniPlayerCoverSnapshot? initialSource;

  static void setDismissOffset(BuildContext context, double offsetY) {
    final route = ModalRoute.of(context);
    if (route is _NowPlayingRoute) {
      route._dismissOffsetY = offsetY;
      if (route._classicSharedStillActive) {
        final liveDest = FullPlayerCoverAnchor.capture();
        if (liveDest != null) {
          route._flightDest = liveDest;
        }
      }
    }
  }

  CurvedAnimation? _slideAnim;
  CurvedAnimation? _scaleAnim;
  CurvedAnimation? _fadeAnim;
  CurvedAnimation? _scrimAnim;
  CurvedAnimation? _flightAnim;
  final _transitionFrame = SnapshotController();
  Animation<double>? _statusSource;
  BuildContext? _pageContext;

  bool _classicSharedStillActive;
  MediaTrack? _flightTrack;
  MiniPlayerCoverSnapshot? _flightSource;
  MiniPlayerCoverSnapshot? _flightDest;
  bool _destCaptureScheduled = false;
  double _dismissOffsetY = 0.0;

  String? _cachedCoverKey;
  double _cachedCoverSide = 0.0;
  Widget? _cachedCoverWidget;

  bool get _expandSurface => _canRunSharedFlight && initialSource?.surface != null;

  bool get _canRunSharedFlight =>
      useClassicSharedCover &&
      _classicSharedStillActive &&
      !reduceMotion &&
      _flightTrack != null &&
      _flightSource != null;

  @override
  bool get opaque => !useClassicSharedCover && initialTrack != null;

  // Let the underlying page paint while a finger pulls the sheet down.
  // Flutter handles the same switch for the actual push/pop animation.
  void _setDragging(bool dragging) {
    if (opaque && isCurrent && animation?.isCompleted == true &&
        overlayEntries.isNotEmpty) {
      overlayEntries.first.opaque = !dragging;
    }
  }

  @override
  bool get barrierDismissible => false;

  @override
  Color? get barrierColor => null;

  @override
  String? get barrierLabel => null;

  @override
  bool get maintainState => true;

  @override
  Simulation? createSimulation({required bool forward}) {
    if (!forward || (useClassicSharedCover && !_expandSurface) || reduceMotion || kIsWeb) return null;
    return _PlayerEntranceSimulation(
      transitionDuration,
      View.of(navigator!.context).display.refreshRate,
    );
  }

  @override
  Duration get transitionDuration => Duration(
        milliseconds: reduceMotion
            ? 130
            : (_expandSurface ? 540 : useClassicSharedCover ? 340 : 260),
      );

  @override
  Duration get reverseTransitionDuration => Duration(
        milliseconds: reduceMotion
            ? 110
            : (_expandSurface || useMixifyReturn ? 390 : useClassicSharedCover ? 290 : 200),
      );

  void _refreshFlightStateForReverse() {
    final liveAnchor = MiniPlayerCoverAnchor.capture();
    if (liveAnchor != null) {
      _flightSource = liveAnchor;
    }
    final liveDest = FullPlayerCoverAnchor.capture();
    if (liveDest != null) {
      _flightDest = liveDest;
    }
    final ctx = _pageContext;
    if (ctx != null && ctx.mounted) {
      try {
        final container = ProviderScope.containerOf(ctx, listen: false);
        final settings = container.read(appSettingsProvider);
        final isClassicDefault =
            settings.playerAppearance == MusicPlayerAppearance.classic &&
                settings.classicPlayerStyle == ClassicPlayerStyle.defaultStyle;
        _classicSharedStillActive =
            isClassicDefault && !settings.reduceMotion && _flightDest != null;
        final liveTrack = container.read(audioControllerProvider).currentTrack;
        if (liveTrack != null) {
          _flightTrack = liveTrack;
        }
      } catch (_) {}
    }
  }

  void _prepareMixifyReturn() {
    final ctx = _pageContext;
    if (ctx == null || !ctx.mounted || initialTab != NowPlayingTab.song ||
        MediaQuery.disableAnimationsOf(ctx)) return;
    final container = ProviderScope.containerOf(ctx, listen: false);
    final settings = container.read(appSettingsProvider);
    if (settings.reduceMotion ||
        settings.playerAppearance != MusicPlayerAppearance.classic ||
        settings.classicPlayerStyle != ClassicPlayerStyle.mixify) return;
    final track = container.read(audioControllerProvider).currentTrack;
    final mini = MiniPlayerCoverAnchor.capture() ?? initialSource;
    if (track == null || mini == null) return;

    // In portrait the sharp layer shares the blur's crop. Only the clean
    // artwork flies. Landscape already has a separate square cover slot.
    final backdrop = _mixifyBackdrop.currentWidget;
    final box = _mixifyBackdrop.currentContext?.findRenderObject();
    if (backdrop is GluedCoverBlurBackdrop && !backdrop.fullBlur &&
        box is RenderBox && box.attached && box.hasSize) {
      _borderlessCover = true;
      _flightDest = MiniPlayerCoverSnapshot(
        rect: box.localToGlobal(Offset.zero) &
            Size(box.size.width, backdrop.coverHeight),
        borderRadius: 0,
      );
    } else {
      _flightDest = FullPlayerCoverAnchor.capture();
    }
    if (_flightDest == null) return;
    _flightSource = mini;
    _flightTrack = track;
    _mixifyFlying = true;
    MiniPlayerCoverAnchor.flightActive.value = true;
    if (!_borderlessCover) FullPlayerCoverAnchor.flightActive.value = true;
  }

  void _handleAnimationStatus(AnimationStatus status) {
    if (useMixifyReturn && status == AnimationStatus.reverse) {
      _prepareMixifyReturn();
    }
    if (_mixifyFlying && status == AnimationStatus.dismissed) {
      MiniPlayerCoverAnchor.flightActive.value = false;
      FullPlayerCoverAnchor.flightActive.value = false;
    }
    if (!useClassicSharedCover) {
      _transitionFrame.allowSnapshotting = !reduceMotion && !kIsWeb &&
          (status == AnimationStatus.forward || status == AnimationStatus.reverse);
      return;
    }
    if (status == AnimationStatus.forward) {
      _dismissOffsetY = 0.0;
      MiniPlayerCoverAnchor.flightActive.value = _canRunSharedFlight;
      FullPlayerCoverAnchor.flightActive.value = _canRunSharedFlight;
    } else if (status == AnimationStatus.reverse) {
      _refreshFlightStateForReverse();
      MiniPlayerCoverAnchor.flightActive.value = _canRunSharedFlight;
      FullPlayerCoverAnchor.flightActive.value = _canRunSharedFlight;
    } else if (status == AnimationStatus.completed ||
        status == AnimationStatus.dismissed) {
      MiniPlayerCoverAnchor.flightActive.value = false;
      FullPlayerCoverAnchor.flightActive.value = false;
    }
  }

  void _scheduleDestCapture() {
    if (_destCaptureScheduled) return;
    _destCaptureScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _destCaptureScheduled = false;
      final captured = FullPlayerCoverAnchor.capture();
      if (captured != null) {
        _flightDest = captured;
      }
    });
  }

  void _ensureAnimations(Animation<double> animation) {
    if (_slideAnim != null && _slideAnim!.parent == animation) return;
    _disposeAnimations();
    _statusSource = animation;
    animation.addStatusListener(_handleAnimationStatus);
    if (!useClassicSharedCover) _handleAnimationStatus(animation.status);

    _slideAnim = CurvedAnimation(
      parent: animation,
      curve: reduceMotion
          ? Curves.easeOut
          : MinxM3ePlayerMotion.emphasizedDecelerate,
      reverseCurve: reduceMotion
          ? Curves.easeIn
          : MinxM3ePlayerMotion.emphasizedAccelerate,
    );
    _scaleAnim = CurvedAnimation(
      parent: animation,
      curve: reduceMotion
          ? Curves.linear
          : MinxM3ePlayerMotion.emphasizedDecelerate,
      reverseCurve: Curves.easeInCubic,
    );
    _fadeAnim = CurvedAnimation(
      parent: animation,
      curve: Interval(0.0, reduceMotion ? 0.8 : 0.22, curve: Curves.easeOut),
      reverseCurve: const Interval(0.55, 1.0, curve: Curves.easeIn),
    );
    _scrimAnim = CurvedAnimation(
      parent: animation,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    );
    _flightAnim = CurvedAnimation(
      parent: animation,
      // Apple Music-inspired fast-launch, silky long deceleration on open and
      // decisive shrink back into the mini player on close.
      curve: _expandSurface
          ? const Cubic(0.28, 0.06, 0.14, 1.0)
          : const Cubic(0.22, 1.0, 0.36, 1.0),
      reverseCurve: const Cubic(0.32, 0.0, 0.24, 1.0),
    );
  }

  void _disposeAnimations() {
    _statusSource?.removeStatusListener(_handleAnimationStatus);
    _statusSource = null;
    _slideAnim?.dispose();
    _scaleAnim?.dispose();
    _fadeAnim?.dispose();
    _scrimAnim?.dispose();
    _flightAnim?.dispose();
    _slideAnim = null;
    _scaleAnim = null;
    _fadeAnim = null;
    _scrimAnim = null;
    _flightAnim = null;
  }

  @override
  void dispose() {
    if (useClassicSharedCover || _mixifyFlying) {
      if (MiniPlayerCoverAnchor.flightActive.value) {
        MiniPlayerCoverAnchor.flightActive.value = false;
      }
      if (FullPlayerCoverAnchor.flightActive.value) {
        FullPlayerCoverAnchor.flightActive.value = false;
      }
    }
    _disposeAnimations();
    _transitionFrame.dispose();
    _cachedCoverWidget = null;
    _pageContext = null;
    super.dispose();
  }

  Widget _cachedFlightCover(MediaTrack track, double maxSide) {
    final key = '${track.id}|${track.artworkUrl}|${track.localCoverPath}';
    if (_cachedCoverWidget != null &&
        _cachedCoverKey == key &&
        (_cachedCoverSide - maxSide).abs() < 1.0) {
      return _cachedCoverWidget!;
    }
    _cachedCoverKey = key;
    _cachedCoverSide = maxSide;
    _cachedCoverWidget = RepaintBoundary(
      child: TrackArtwork(
        imageUrl: track.artworkUrl,
        localPath: track.localCoverPath,
        seed: track.accentSeed,
        size: maxSide,
        radius: 0,
        isLive: track.isLive,
        disableOuterClip: true,
        disableFade: true,
      ),
    );
    return _cachedCoverWidget!;
  }

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) {
    _pageContext = context;
    final sheet = RepaintBoundary(
      child: NowPlayingSheet(initialTab: initialTab),
    );
    if (useClassicSharedCover || reduceMotion || kIsWeb) return sheet;
    // Move one native-resolution image for the short slide. Keep the live
    // player mounted, and release the frame as soon as the route settles.
    return SnapshotWidget(
      controller: _transitionFrame,
      mode: SnapshotMode.permissive,
      autoresize: true,
      child: sheet,
    );
  }

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    _ensureAnimations(animation);
    if (reduceMotion) return FadeTransition(opacity: animation, child: child);
    if (useMixifyReturn && animation.status == AnimationStatus.reverse &&
        !_mixifyFlying) {
      return FadeTransition(opacity: animation, child: child);
    }
    if (_canRunSharedFlight || _mixifyFlying) {
      return _buildSharedCoverTransitions(context, animation, child);
    }

    return Stack(
      fit: StackFit.expand,
      children: [
        IgnorePointer(
          child: FadeTransition(
            opacity: _scrimAnim!,
            child: const ColoredBox(color: Color(0xA6000000)),
          ),
        ),
        AnimatedBuilder(
          animation: animation,
          child: child,
          builder: (context, inner) {
            final dy = 1.0 - _slideAnim!.value;
            final scale = 0.94 + 0.06 * _scaleAnim!.value;
            // At zero the entire sheet is below the viewport. Let it paint
            // there so Opacity doesn't defer the snapshot until mid-slide.
            final prime = _transitionFrame.allowSnapshotting &&
                animation.status == AnimationStatus.forward &&
                animation.value == 0;
            final opacity = prime ? 1.0 : _fadeAnim!.value.clamp(0.0, 1.0);
            final h = MediaQuery.sizeOf(context).height;
            final transform = Matrix4.identity()
              ..translateByDouble(0.0, dy * h, 0.0, 1.0)
              ..scaleByDouble(scale, scale, 1.0, 1.0);
            return Opacity(
              opacity: opacity,
              child: Transform(
                alignment: Alignment.bottomCenter,
                transform: transform,
                child: inner,
              ),
            );
          },
        ),
      ],
    );
  }

  Widget _buildSharedCoverTransitions(
    BuildContext context,
    Animation<double> animation,
    Widget child,
  ) {
    final screenSize = MediaQuery.sizeOf(context);
    final screenW = screenSize.width;
    final safeTop = MediaQuery.paddingOf(context).top;

    return AnimatedBuilder(
      animation: animation,
      child: child,
      builder: (context, inner) {
        final t = _flightAnim!.value.clamp(0.0, 1.0);
        final status = animation.status;
        final isFlying = status == AnimationStatus.forward ||
            status == AnimationStatus.reverse;
        final reversing = status == AnimationStatus.reverse;
        final source = _flightSource;
        final track = _flightTrack;

        if (!isFlying || source == null || track == null) {
          return inner!;
        }

        final liveCaptured = _mixifyFlying ? null : FullPlayerCoverAnchor.capture();
        if (liveCaptured != null) {
          _flightDest = liveCaptured;
        } else if (_flightDest == null) {
          _scheduleDestCapture();
        }
        final Rect destRect;
        final double destRadius;
        if (_flightDest != null) {
          destRect = _flightDest!.rect;
          destRadius = _flightDest!.borderRadius;
        } else {
          final estSide = (screenW - 44.0).clamp(220.0, 356.0);
          destRect = Rect.fromLTWH(
            (screenW - estSide) * 0.5,
            safeTop + 72.0 + (reversing ? _dismissOffsetY : 0.0),
            estSide,
            estSide,
          );
          destRadius = 18.0;
        }

        final maxSide = math.max(destRect.width, destRect.height);
        final bar = _expandSurface || _mixifyFlying ? source.surface : null;
        final travel = Rect.lerp(source.rect, destRect, t)!;
        // Move the cover away from the left edge before it reaches full width.
        final path = bar == null ? travel : travel.translate(
          (destRect.center.dx - source.rect.center.dx) * .36 * t * (1 - t),
          -math.max(0.0, source.rect.bottom - destRect.bottom) *
              .72 * t * (1 - t),
        );
        // Reveal the square album before docking, without stretching pixels.
        final crop = _borderlessCover ? t * t * t : 1.0;
        final rect = Rect.fromLTWH(path.left, path.top, path.width,
            ui.lerpDouble(path.width, path.height, crop)!);
        final radius = ui.lerpDouble(source.borderRadius, destRadius, t)! +
            (_borderlessCover ? 52 * t * (1 - t) : 0);

        final playerAlpha = ((t - 0.14) / 0.56).clamp(0.0, 1.0);
        final playerDy = (1.0 - t) * 24.0;

        final scale = (math.max(rect.width, rect.height) / maxSide)
            .clamp(0.01, 2.0);
        // A shadow under the transparent starting frame would briefly draw
        // a dark rectangle across the full-bleed artwork.
        final lift = _borderlessCover
            ? const Interval(0, .42).transform(1 - animation.value)
            : 1.0;
        final elevationAlpha = (ui.lerpDouble(24.0, 118.0, t)! * lift).round();
        Widget cover = _cachedFlightCover(track, maxSide);
        if (_borderlessCover) {
          // Preserve the feathered lower edge at handoff. As the crop
          // approaches a square, reveal the rest of the album image.
          cover = Opacity(
            opacity: const Interval(0, .10).transform(1 - animation.value),
            child: ShaderMask(
              blendMode: BlendMode.dstIn,
              shaderCallback: (bounds) => LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Colors.white, Colors.white, Colors.white.withValues(alpha: lift)],
                stops: [0, .59 + .38 * lift, .86 + .14 * lift],
              ).createShader(bounds),
              child: cover,
            ),
          );
        }

        return Stack(
          fit: StackFit.expand,
          children: [
            IgnorePointer(
              child: ColoredBox(
                color: Color.fromARGB(
                  (_scrimAnim!.value * 0xA6).round().clamp(0, 0xA6),
                  0,
                  0,
                  0,
                ),
              ),
            ),
            // On Back only the cover travels. Dissolve the full-size player
            // in place, without clipping its background to the mini bar.
            if (reversing)
              IgnorePointer(
                child: Opacity(
                  key: const Key('classic_player_exit_fade'),
                  opacity: const Interval(.42, 1, curve: Curves.easeIn)
                      .transform(animation.value),
                  child: inner,
                ),
              )
            else if (bar != null)
              IgnorePointer(
                child: Opacity(
                  // Hand off the mini title and play button at the bar edge.
                  opacity: const Interval(0, .16).transform(animation.value),
                  child: ClipRRect(
                    key: const Key('classic_player_expansion'),
                    clipper: _PlayerSurfaceClip(bar, t + .32 * t * (1 - t)),
                    child: inner,
                  ),
                ),
              )
            else
              Opacity(
                opacity: playerAlpha,
                child: Transform.translate(
                  offset: Offset(0.0, playerDy),
                  child: inner,
                ),
              ),
            Positioned.fromRect(
              rect: rect,
              child: IgnorePointer(
                child: DecoratedBox(
                  key: const Key('classic_shared_cover_flight'),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(radius),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withAlpha(elevationAlpha),
                        blurRadius: 28,
                        spreadRadius: -3,
                        offset: const Offset(0, 12),
                      ),
                    ],
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(radius),
                    child: OverflowBox(
                      minWidth: maxSide,
                      maxWidth: maxSide,
                      minHeight: maxSide,
                      maxHeight: maxSide,
                      alignment: Alignment.topCenter,
                      child: Transform.scale(
                        scale: scale,
                        alignment: Alignment.topCenter,
                        child: cover,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

// Clip the full-size player rather than laying out the controls at every
// intermediate width. The destination cover stays in screen coordinates.
class _PlayerSurfaceClip extends CustomClipper<RRect> {
  const _PlayerSurfaceClip(this.bar, this.t);
  final Rect bar;
  final double t;
  @override
  RRect getClip(Size size) {
    final bounds = Rect.lerp(bar, Offset.zero & size, t)!;
    final radius = math.min(28.0, bar.height / 2) * (1 - t * t * t);
    return RRect.fromRectAndRadius(bounds, Radius.circular(radius));
  }

  @override
  bool shouldReclip(_PlayerSurfaceClip old) => old.bar != bar || old.t != t;
}

/// Only unfold on entry. Keep controls stationary during the exit fade. Reuse the
/// live controls so seeking, button state and accessibility stay in sync.
class _PlayerReveal extends StatelessWidget {
  const _PlayerReveal(this.start, this.child, {this.spread = false});
  final double start;
  final Widget child;
  final bool spread;

  @override
  Widget build(BuildContext context) {
    final route = ModalRoute.of(context);
    if (route is! _NowPlayingRoute || !route._expandSurface) return child;
    final animation = route.animation!;
    return AnimatedBuilder(
      animation: animation,
      child: child,
      builder: (_, content) {
        final time = animation.status == AnimationStatus.reverse
            ? 1.0
            : animation.value;
        final t = Interval(start, math.min(1.0, start + .43)).transform(time);
        final ease = Curves.easeOutCubic.transform(t);
        final x = spread ? .72 + .28 * Curves.easeOutBack.transform(t) : 1.0;
        return Opacity(
          opacity: ease,
          child: Transform.translate(
            offset: Offset(0, (1 - ease) * 34),
            child: Transform.scale(scaleX: x, scaleY: 1, child: content),
          ),
        );
      },
    );
  }
}

/// Diffuse the same artwork used by the flight at low resolution. The wash
/// clears to the user's chosen adaptive or neutral surface on landing.
class _PlayerOpeningWash extends StatelessWidget {
  const _PlayerOpeningWash(this.track);
  final MediaTrack track;
  @override
  Widget build(BuildContext context) {
    final route = ModalRoute.of(context);
    if (route is! _NowPlayingRoute || !route._expandSurface) {
      return const SizedBox.shrink();
    }
    final animation = route.animation!;
    return AnimatedBuilder(
      animation: animation,
      builder: (_, child) {
        final t = animation.value;
        if (animation.status != AnimationStatus.forward || t == 1 || t == 0) {
          return const SizedBox.shrink();
        }
        return IgnorePointer(
          child: Opacity(
            opacity: .48 * math.sin(math.pi * math.sqrt(t)),
            child: child,
          ),
        );
      },
      child: FittedBox(
        fit: BoxFit.cover,
        clipBehavior: Clip.hardEdge,
        child: RepaintBoundary(
          child: ImageFiltered(
            imageFilter: ui.ImageFilter.blur(sigmaX: 10, sigmaY: 10, tileMode: TileMode.clamp),
            child: TrackArtwork(
              imageUrl: track.artworkUrl,
              localPath: track.localCoverPath,
              seed: track.accentSeed,
              size: route.initialSource!.rect.width,
              radius: 0,
              disableFade: true,
            ),
          ),
        ),
      ),
    );
  }
}

class _NowPlayingSheetState extends ConsumerState<NowPlayingSheet> {
  late _PlayerDrawer _drawer;
  // Queue does not change any of the controls underneath it. Retain that
  // subtree across open/close, including the artwork, wave and gesture state.
  final _queueOpen = ValueNotifier(false);
  bool _mixifyLyricsOpen = false;
  final _dismissDragY = ValueNotifier<double>(0);
  bool _showDoubleTapHeart = false;
  Timer? _heartBurstTimer;
  String? _seekHudLabel;
  Timer? _seekHudTimer;
  bool _autoNcsFullscreenOpening = false;
  bool _autoNcsFullscreenDismissedInLandscape = false;
  Timer? _artistPrewarmTimer;
  Timer? _coverPrewarmTimer;
  CoverAtmosphere _atmosphere = CoverAtmosphere.defaultObsidian;
  CoverAtmosphere _oldAtmosphere = CoverAtmosphere.defaultObsidian;
  CoverButtonPalette _oldButtonPalette = CoverButtonPalette.defaultObsidian;
  CoverButtonPalette _newButtonPalette = CoverButtonPalette.defaultObsidian;
  final MorphProgressNotifier _mixifyMorphProgress = MorphProgressNotifier(1.0);
  String _resolvedCoverKey = '';
  int _atmosphereSeq = 0;
  String? _lastMixifyTrackId;
  String _lastUpcomingPrewarmSig = '';
  String _lastArtistPrewarmSig = '';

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
    _artistPrewarmTimer?.cancel();
    _artistPrewarmTimer = Timer(const Duration(milliseconds: 420), () {
      if (!mounted) return;
      YtmArtistChannelSheet.prewarmTrackArtists(
        context,
        ref,
        track: track,
        nextTrack: upcoming,
      );
    });
  }

  static const MethodChannel _windowChannel =
      MethodChannel('com.skift.app/window_focus');
  bool? _lastKeepScreenOn;
  bool? _lastUseLightSystemIcons;

  void _syncKeepScreenOn(bool enabled) {
    if (_lastKeepScreenOn == enabled) return;
    _lastKeepScreenOn = enabled;
    unawaited(
      _windowChannel
          .invokeMethod<void>('setKeepScreenOn', {'enabled': enabled}).catchError(
        (_) {},
      ),
    );
  }

  @override
  void initState() {
    super.initState();
    _drawer = switch (widget.initialTab) {
      NowPlayingTab.song => _PlayerDrawer.none,
      NowPlayingTab.lyrics => _PlayerDrawer.lyrics,
      NowPlayingTab.fx => _PlayerDrawer.fx,
    };
  }

  @override
  void dispose() {
    _heartBurstTimer?.cancel();
    _seekHudTimer?.cancel();
    _artistPrewarmTimer?.cancel();
    _coverPrewarmTimer?.cancel();
    _queueOpen.dispose();
    _dismissDragY.dispose();
    _mixifyMorphProgress.dispose();
    if (_lastKeepScreenOn == true) {
      unawaited(
        _windowChannel
            .invokeMethod<void>('setKeepScreenOn', {'enabled': false}).catchError(
          (_) {},
        ),
      );
    }
    super.dispose();
  }

  String _formatElapsed(Duration d) {
    final totalSec = d.inSeconds.clamp(0, 35999);
    final mins = totalSec ~/ 60;
    final secs = totalSec % 60;
    return '$mins:${secs.toString().padLeft(2, '0')}';
  }

  String _formatRemaining(Duration pos, Duration dur) {
    final remSec = (dur.inSeconds - pos.inSeconds).clamp(0, 35999);
    final mins = remSec ~/ 60;
    final secs = remSec % 60;
    return '-$mins:${secs.toString().padLeft(2, '0')}';
  }

  void _openDrawer(_PlayerDrawer target) {
    if (target == _PlayerDrawer.visualizer) {
      final settings = ref.read(appSettingsProvider);
      if (settings.carDapMode ||
          settings.playerAppearance != MusicPlayerAppearance.classic ||
          settings.classicPlayerStyle != ClassicPlayerStyle.defaultStyle ||
          !settings.classicShowNcsVisualizer) {
        return;
      }
    }
    HapticFeedback.selectionClick();
    if (target == _PlayerDrawer.queue && _drawer == _PlayerDrawer.none) {
      _queueOpen.value = !_queueOpen.value;
      return;
    }
    _queueOpen.value = false;
    final next = _drawer == target ? _PlayerDrawer.none : target;
    setState(() {
      _drawer = next;
    });
  }

  void _closeDrawer() {
    if (_queueOpen.value) {
      HapticFeedback.selectionClick();
      _queueOpen.value = false;
      return;
    }
    if (_drawer == _PlayerDrawer.none) return;
    HapticFeedback.selectionClick();
    setState(() => _drawer = _PlayerDrawer.none);
  }

  void _dismissPlayer() {
    HapticFeedback.selectionClick();
    _NowPlayingRoute.setDismissOffset(context, _dismissDragY.value);
    if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
    }
  }

  void _dragTo(double value) {
    if (_dismissDragY.value == 0 && value > 0) {
      final route = ModalRoute.of(context);
      if (route is _NowPlayingRoute) route._setDragging(true);
    }
    _dismissDragY.value = value;
  }

  void _openArtistChannel(MediaTrack track) {
    HapticFeedback.selectionClick();
    unawaited(
      YtmArtistChannelSheet.showForTrack(
        context,
        track: track,
        openedFromPlayer: true,
      ),
    );
  }

  void _triggerHeartBurst() {
    _heartBurstTimer?.cancel();
    setState(() => _showDoubleTapHeart = true);
    _heartBurstTimer = Timer(const Duration(milliseconds: 560), () {
      if (mounted) setState(() => _showDoubleTapHeart = false);
    });
  }

  void _triggerSeekHud(int deltaSeconds) {
    _seekHudTimer?.cancel();
    final sign = deltaSeconds >= 0 ? '+' : '';
    setState(() => _seekHudLabel = '$sign${deltaSeconds}s');
    _seekHudTimer = Timer(const Duration(milliseconds: 620), () {
      if (mounted) setState(() => _seekHudLabel = null);
    });
  }

  void _syncMixifyMorphTransition({
    required String trackId,
    required bool morphActive,
    required TrackCrossfade? fade,
  }) {
    if (!morphActive) {
      _lastMixifyTrackId = trackId;
      _oldAtmosphere = _atmosphere;
      _oldButtonPalette = _newButtonPalette;
      _mixifyMorphProgress.setSilent(1.0);
      return;
    }
    final previousTrackId = _lastMixifyTrackId;
    _lastMixifyTrackId = trackId;
    if (previousTrackId == null) {
      _oldAtmosphere = _atmosphere;
      _oldButtonPalette = _newButtonPalette;
      _mixifyMorphProgress.setSilent(1.0);
      return;
    }
    if (previousTrackId == trackId) return;

    // Snapshot the currently visible interpolated palette as oldPalette so
    // even rapid consecutive skips morph smoothly from the live on-screen color.
    final liveT = _mixifyMorphProgress.value;
    _oldButtonPalette = CoverButtonPalette.lerp(
      _oldButtonPalette,
      _newButtonPalette,
      liveT,
    );
    _oldAtmosphere = _atmosphere;

    final hasActiveCrossfade = fade != null &&
        fade.trackId == trackId &&
        fade.duration > Duration.zero;
    final initial = hasActiveCrossfade
        ? (fade.elapsed().inMicroseconds / fade.duration.inMicroseconds)
            .clamp(0.0, 1.0)
        : 0.0;
    _mixifyMorphProgress.setSilent(initial);
  }

  void _syncCoverAtmosphere(MediaTrack track, {required bool isFirstMount}) {
    final key = CoverColorExtractor.cacheKeyFor(track);
    if (key == _resolvedCoverKey) return;
    _resolvedCoverKey = key;

    if (key.isEmpty) {
      _atmosphere = CoverAtmosphere.defaultObsidian;
      _newButtonPalette = CoverButtonPalette.defaultObsidian;
      if (isFirstMount) {
        _oldAtmosphere = _atmosphere;
        _oldButtonPalette = _newButtonPalette;
      }
      return;
    }

    final cached = CoverColorExtractor.peekCached(track);
    if (cached != null) {
      _atmosphere = cached;
      _newButtonPalette = cached.toButtonPalette();
      if (isFirstMount) {
        _oldAtmosphere = _atmosphere;
        _oldButtonPalette = _newButtonPalette;
      }
      return;
    }

    final seq = ++_atmosphereSeq;
    unawaited(
      CoverColorExtractor.resolve(track).then((resolved) {
        if (!mounted || seq != _atmosphereSeq) return;
        setState(() {
          _atmosphere = resolved;
          _newButtonPalette = resolved.toButtonPalette();
          if (_mixifyMorphProgress.value >= 1.0) {
            _oldAtmosphere = resolved;
            _oldButtonPalette = _newButtonPalette;
          }
        });
      }),
    );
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
      maxTracks: 3,
    );
    if (upcoming.isEmpty) return;

    final sig =
        '${appearance.name}|$vinylFullCover|$adaptiveEnabled|${upcoming.map((t) => '${t.id}:${t.effectiveArtwork}').join(',')}';
    if (sig == _lastUpcomingPrewarmSig) return;
    _lastUpcomingPrewarmSig = sig;

    // Keep upcoming cover decoding out of the opening animation.
    final route = ModalRoute.of(context);
    final delay = route is _NowPlayingRoute && route._expandSurface &&
            route.animation?.status == AnimationStatus.forward
        ? route.transitionDuration + const Duration(milliseconds: 80)
        : const Duration(milliseconds: 420);
    _coverPrewarmTimer?.cancel();
    _coverPrewarmTimer = Timer(delay, () {
      if (!mounted) return;
      final viewSize = MediaQuery.maybeSizeOf(context) ?? const Size(390, 844);
      final sizes = <double>[44.0];
      if (appearance == MusicPlayerAppearance.vinylDeck ||
          appearance == MusicPlayerAppearance.lumaAura) {
        final fullW = viewSize.width;
        final fullH = viewSize.height;
        final isSplit = fullW > fullH || fullW >= 600;
        final discDiameter = isSplit
            ? math.min((fullW * 0.45).clamp(160.0, fullW * 0.49) * 0.80, fullH * 0.78)
            : math.min(
                fullW * 1.25,
                fullH * (fullH < 640 ? 0.45 : (fullH < 700 ? 0.52 : 0.576)),
              );
        final artDiameter =
            vinylFullCover ? (discDiameter - 4.0) : (discDiameter * 0.515);
        sizes.add(artDiameter);
      } else {
        sizes.add(360.0);
      }
      unawaited(
        TrackArtwork.prewarmTracks(
          context,
          upcoming,
          displaySizes: sizes,
          prewarmAdaptiveColors: adaptiveEnabled,
        ),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    // Watch playback metadata excluding `position` so audio ticks never rebuild
    // the entire full-screen player or open Lyrics/FX/Queue drawers.
    ref.watch(
      audioControllerProvider.select(
        (s) {
          final upcoming = SkiftAudioController.peekUpcomingTrack(s);
          return (
            s.currentTrack?.id,
            s.currentTrack?.effectiveArtwork,
            s.currentTrack?.title,
            s.currentTrack?.artist,
            s.duration,
            s.isPlaying,
            s.isBuffering,
            s.isShuffled,
            s.repeatMode,
            s.queue.length,
            s.queueIndex,
            upcoming?.id,
            upcoming?.effectiveArtwork,
            s.errorMessage,
            s.activeStream,
            s.activeStreamSource,
            s.isSwitchingQuality,
          );
        },
      ),
    );
    final current = ref.read(audioControllerProvider);
    // A local player can retain its loading tick after starting. Keep pause
    // accessible across skins without changing the backend's buffering state.
    final playback = current.isPlaying &&
            current.isBuffering &&
            current.currentTrack?.isLocal == true
        ? current.copyWith(isBuffering: false)
        : current;
    final controller = ref.read(audioControllerProvider.notifier);
    final offlineMode = ref.watch(
      appSettingsProvider.select((s) => s.offlineMode),
    );
    final carDapMode = ref.watch(
      appSettingsProvider.select((s) => s.carDapMode),
    );
    final videoModeEnabled = ref.watch(
      appSettingsProvider.select((s) => s.videoModeEnabled),
    );
    final showFormatBadges = ref.watch(
      appSettingsProvider.select((s) => s.miscShowAudioFormatBadges),
    );
    final keepScreenOn = ref.watch(
      appSettingsProvider.select((s) => s.miscKeepScreenOn),
    );
    _syncKeepScreenOn(keepScreenOn);
    final playerAdaptiveColor = ref.watch(
      appSettingsProvider.select((s) => s.effectivePlayerAdaptiveColor),
    );
    final playerAppearance = ref.watch(
      appSettingsProvider.select((s) => s.playerAppearance),
    );
    final horizonCoverTransitionStyle = ref.watch(
      appSettingsProvider.select((s) => s.horizonCoverTransitionStyle),
    );
    final vinylFullCover = ref.watch(
      appSettingsProvider.select((s) => s.vinylDeckFullCover),
    );
    final isClassicPlayer =
        !carDapMode && playerAppearance == MusicPlayerAppearance.classic;
    final effectiveVideoModeEnabled = videoModeEnabled && isClassicPlayer;
    final videoState = effectiveVideoModeEnabled
        ? ref.watch(videoModeProvider)
        : ref.read(videoModeProvider);
    final videoCtrl = ref.read(videoModeProvider.notifier);
    final fx = ref.watch(audioFxProvider);
    final classicShowNcsVisualizer = ref.watch(
      appSettingsProvider.select((s) => s.classicShowNcsVisualizer),
    );
    final classicStyle = isClassicPlayer
        ? ref.watch(
            appSettingsProvider.select((s) => s.classicPlayerStyle),
          )
        : ClassicPlayerStyle.defaultStyle;
    final isClassicDefault =
        isClassicPlayer && classicStyle == ClassicPlayerStyle.defaultStyle;
    final isMixify =
        isClassicPlayer && classicStyle == ClassicPlayerStyle.mixify;
    // Mixify's slider listens locally while the rest of the stage stays put.
    if (!isMixify) {
      ref.watch(audioControllerProvider.select((s) => s.playerVolume));
    }
    final rawNcsVisualizer = isClassicDefault
        ? ref.watch(ncsVisualizerSettingsProvider)
        : ref.read(ncsVisualizerSettingsProvider);
    final ncsVisualizer = isClassicDefault
        ? rawNcsVisualizer
        : rawNcsVisualizer.copyWith(enabled: false);
    final needsSleepTick = isClassicPlayer ||
        _drawer == _PlayerDrawer.sleep ||
        _drawer == _PlayerDrawer.more;
    final sleepTimer = needsSleepTick
        ? ref.watch(sleepTimerProvider)
        : ref.read(sleepTimerProvider);
    final track = playback.currentTrack;
    final isFav = track != null &&
        ref.watch(
          favoriteTrackIdsProvider.select((favs) => favs.contains(track.id)),
        );
    final soundSourceName = ref.watch(
      appSettingsProvider.select((s) => s.preferredSoundSource.name),
    );

    if (track == null) return const SizedBox.shrink();

    final isVideoStageActive =
        effectiveVideoModeEnabled && videoState.isVideoMode;
    final showMixifyVideo = isMixify && isVideoStageActive && !_mixifyLyricsOpen;
    final reduceMotion =
        ref.watch(appSettingsProvider.select((s) => s.reduceMotion));
    final mixifyAnimationsEnabled =
        isMixify && !showMixifyVideo && !reduceMotion;
    final mixifyFade =
        mixifyAnimationsEnabled ? controller.trackCrossfade : null;

    final isFirstMixifyTrack = _lastMixifyTrackId == null;
    _syncMixifyMorphTransition(
      trackId: track.id,
      morphActive: mixifyAnimationsEnabled,
      fade: mixifyFade,
    );
    if (playerAdaptiveColor || isMixify) {
      _syncCoverAtmosphere(track, isFirstMount: isFirstMixifyTrack);
    }
    _scheduleUpcomingCoverPrewarm(
      playback: playback,
      offlineMode: offlineMode,
      adaptiveEnabled: playerAdaptiveColor,
      appearance: playerAppearance,
      vinylFullCover: vinylFullCover,
    );
    _scheduleArtistPhotoPrewarm(
      playback: playback,
      offlineMode: offlineMode,
      soundSourceName: soundSourceName,
    );

    final playerPadding = MediaQuery.paddingOf(context);

    // Auto-trigger fullscreen NCS Visualizer when rotating into landscape while
    // NCS Visualizer is active in Classic Default player (otherwise keep normal landscape).
    final routeSize = MediaQuery.sizeOf(context);
    final isDeviceLandscape =
        routeSize.width > routeSize.height && routeSize.width >= 560;
    if (!isDeviceLandscape && _autoNcsFullscreenDismissedInLandscape) {
      _autoNcsFullscreenDismissedInLandscape = false;
    }
    if (isDeviceLandscape &&
        ModalRoute.isCurrentOf(context) != false &&
        isClassicDefault &&
        classicShowNcsVisualizer &&
        ncsVisualizer.enabled &&
        !isVideoStageActive &&
        _drawer == _PlayerDrawer.none &&
        !_queueOpen.value &&
        !_autoNcsFullscreenOpening &&
        !_autoNcsFullscreenDismissedInLandscape &&
        !NcsVisualizerScreen.isOpen) {
      _autoNcsFullscreenOpening = true;
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        if (!mounted) {
          _autoNcsFullscreenOpening = false;
          return;
        }
        try {
          await NcsVisualizerScreen.show(this.context, autoFromLandscape: true);
        } finally {
          _autoNcsFullscreenOpening = false;
          if (mounted) {
            final afterSize = MediaQuery.sizeOf(this.context);
            if (afterSize.width > afterSize.height && afterSize.width >= 560) {
              _autoNcsFullscreenDismissedInLandscape = true;
            }
          }
        }
      });
    }
    final checkedForTrack = videoState.availabilityTrackId == track.id;
    final canPlayVideo = SkiftVideoController.videoUnavailableReason(
          track: track,
          videoModeEnabled: effectiveVideoModeEnabled,
          offlineMode: offlineMode,
          trackHasVideo: checkedForTrack
              ? (!videoState.isCheckingAvailability && videoState.trackHasVideo)
              : false,
        ) ==
        null;
    bool hasDrawer() => _queueOpen.value || _drawer != _PlayerDrawer.none;
    final isClassicDefaultLight = isClassicDefault && !isDark;
    final classicBaseCanvas = isClassicDefaultLight
        ? SoundLabMinimalPalette.lightHomeCanvas
        : tokens.canvas;
    final atmosphere = (playerAdaptiveColor || isMixify)
        ? _atmosphere
        : CoverAtmosphere(
            darkTop: tokens.canvas,
            darkMid: tokens.canvas,
            darkBottom: tokens.canvas,
            glowColor: Colors.transparent,
            lightTop: classicBaseCanvas,
            lightBottom: classicBaseCanvas,
            isDefault: true,
          );
    final effectiveDark = isMixify || isDark;
    final adaptiveClassicButtons = playerAdaptiveColor &&
        playerAppearance == MusicPlayerAppearance.classic;
    final mixifyInkColor =
        playerAdaptiveColor ? _newButtonPalette.accent : null;
    final mixifyLightModeDarkAccent =
        isMixify && !isDark && tokens.accent.computeLuminance() < 0.30;
    final classicLightSoftenBlackAccent = isClassicDefaultLight &&
        (tokens.isMinimal || tokens.accent.computeLuminance() < 0.08);
    final accent = adaptiveClassicButtons
        ? (effectiveDark
            ? _newButtonPalette.accent
            : _newButtonPalette.accentLight)
        : (mixifyLightModeDarkAccent
            ? Colors.white
            : (classicLightSoftenBlackAccent
                ? const Color(0xFF34312C)
                : tokens.accent));
    final onAccent = adaptiveClassicButtons
        ? (effectiveDark
            ? _newButtonPalette.onAccent
            : _newButtonPalette.onAccentLight)
        : (mixifyLightModeDarkAccent
            ? const Color(0xFF1A1D24)
            : (isClassicDefaultLight
                ? const Color(0xFFF8F6F3)
                : tokens.onAccent));
    final transportColors = isClassicDefault && MinxPalette.isExpressive(context)
        ? MinxTransportColors(accent, onAccent)
        : null;
    final expressiveMixify = isMixify && MinxPalette.isExpressive(context);
    final mixifyScheme = tokens.minxM3eColorScheme;
    final switchColors = expressiveMixify
        ? MinxTransportColors.glass(
            playerAdaptiveColor ? _newButtonPalette.accent : Color(mixifyScheme.darkAccent),
            playerAdaptiveColor ? _newButtonPalette.onAccent : Color(mixifyScheme.darkOnAccent),
            playerAdaptiveColor ? _newButtonPalette.primaryText : Colors.white,
            atmosphere.darkTop,
          )
        : transportColors;
    final repeatEnabled = playback.repeatMode != PlaybackRepeatMode.off;
    final topBarIconColor = adaptiveClassicButtons
        ? (effectiveDark
            ? _newButtonPalette.ink.withAlpha(236)
            : _newButtonPalette.accentLight)
        : (effectiveDark
            ? Colors.white.withAlpha(232)
            : (isClassicDefaultLight ? const Color(0xFF34312C) : tokens.ink));
    final pillBg = adaptiveClassicButtons
        ? accent.withAlpha(effectiveDark ? 36 : 26)
        : (isMixify
            ? Colors.white.withAlpha(24)
            : (isDark
                ? Colors.white.withAlpha(18)
                : (isClassicDefaultLight
                    ? const Color(0xFFF8F6F3)
                    : tokens.surface)));
    final pillBorder = adaptiveClassicButtons
        ? accent.withAlpha(effectiveDark ? 76 : 84)
        : (isMixify
            ? Colors.white.withAlpha(42)
            : (isDark
                ? Colors.white.withAlpha(28)
                : (isClassicDefaultLight
                    ? const Color(0xFFDAD6CE)
                    : tokens.border)));
    final elevatedBg = adaptiveClassicButtons
        ? accent.withAlpha(effectiveDark ? 64 : 44)
        : (isMixify
            ? Colors.white.withAlpha(44)
            : (isClassicDefaultLight
                ? const Color(0xFFEAE7E2)
                : tokens.surfaceHigh));
    final primaryInk = adaptiveClassicButtons
        ? (effectiveDark
            ? _newButtonPalette.ink
            : _newButtonPalette.accentLight)
        : (effectiveDark
            ? Colors.white
            : (isClassicDefaultLight ? const Color(0xFF2B2825) : tokens.ink));
    final mutedInk = adaptiveClassicButtons
        ? primaryInk.withAlpha(effectiveDark ? 204 : 196)
        : (effectiveDark
            ? Colors.white.withAlpha(isMixify ? 194 : 158)
            : (isClassicDefaultLight
                ? const Color(0xFF66625B)
                : tokens.inkMuted));
    final timeInk = adaptiveClassicButtons
        ? primaryInk.withAlpha(effectiveDark ? 186 : 178)
        : (effectiveDark
            ? Colors.white.withAlpha(isMixify ? 172 : 138)
            : (isClassicDefaultLight
                ? const Color(0xFF66625B)
                : tokens.inkMuted));

    void toggleFavorite({bool showBurst = false}) {
      HapticFeedback.lightImpact();
      final next = {...ref.read(favoriteTrackIdsProvider)};
      if (isFav) {
        next.remove(track.id);
      } else {
        next.add(track.id);
        if (showBurst) _triggerHeartBurst();
      }
      ref.read(favoriteTrackIdsProvider.notifier).state = next;
      ref
          .read(listeningTasteProvider.notifier)
          .toggleLikedTrack(track, !isFav);
    }

    final useLightSystemIcons =
        playerAppearance == MusicPlayerAppearance.horizonNoir
            ? horizonCoverTransitionStyle ==
                HorizonCoverTransitionStyle.liquidGlass
            : (effectiveDark ||
                playerAppearance != MusicPlayerAppearance.classic);
    final overlayStyle = useLightSystemIcons
        ? const SystemUiOverlayStyle(
            statusBarColor: Colors.transparent,
            statusBarIconBrightness: Brightness.light,
            statusBarBrightness: Brightness.dark,
            systemStatusBarContrastEnforced: false,
            systemNavigationBarColor: Colors.transparent,
            systemNavigationBarIconBrightness: Brightness.light,
            systemNavigationBarContrastEnforced: false,
          )
        : const SystemUiOverlayStyle(
            statusBarColor: Colors.transparent,
            statusBarIconBrightness: Brightness.dark,
            statusBarBrightness: Brightness.light,
            systemStatusBarContrastEnforced: false,
            systemNavigationBarColor: Colors.transparent,
            systemNavigationBarIconBrightness: Brightness.dark,
            systemNavigationBarContrastEnforced: false,
          );
    if (_lastUseLightSystemIcons != useLightSystemIcons) {
      _lastUseLightSystemIcons = useLightSystemIcons;
      SystemChrome.setSystemUIOverlayStyle(overlayStyle);
    }

    return ValueListenableBuilder<bool>(
      valueListenable: _queueOpen,
      builder: (context, queueOpen, stage) {
        return PopScope(
          canPop: !hasDrawer(),
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop && hasDrawer()) _closeDrawer();
          },
          child: AnnotatedRegion<SystemUiOverlayStyle>(
            value: overlayStyle,
            child: Material(
              color: Colors.transparent,
              child: ValueListenableBuilder<double>(
                valueListenable: _dismissDragY,
                builder: (context, offset, child) {
                  final radius = (offset / 6).clamp(0.0, 28.0);
                  return AnimatedContainer(
                    duration: offset == 0
                        ? const Duration(milliseconds: 220)
                        : Duration.zero,
                    curve: Curves.easeOutCubic,
                    transform: Matrix4.translationValues(0, offset, 0),
                    onEnd: () {
                      if (!mounted || _dismissDragY.value != 0) return;
                      final route = ModalRoute.of(context);
                      if (route is _NowPlayingRoute) route._setDragging(false);
                    },
                    child: ClipRRect(
                      clipBehavior: radius > 0.1 ? Clip.antiAlias : Clip.none,
                      borderRadius: BorderRadius.vertical(
                        top: Radius.circular(radius),
                      ),
                      child: child,
                    ),
                  );
                },
                child: PlayerVisibility(
                    key: const Key('now_playing_fullscreen_root'),
                    position: controller.positionListenable,
                    trackId: track.id,
                    drawerOpen: hasDrawer(),
                    stage: stage!,
                    drawers: Builder(
                      builder: (context) => _ReferenceDrawerHost(
                        drawer: queueOpen
                            ? _PlayerDrawer.queue
                            : (_drawer == _PlayerDrawer.visualizer &&
                                !isClassicDefault)
                            ? _PlayerDrawer.none
                            : _drawer,
                        atmosphere: atmosphere,
                        elevatedBg: elevatedBg,
                        accent: accent,
                        track: track,
                        playback: playback,
                        positionListenable: PlayerVisibility.positionOf(
                          context,
                          controller.positionListenable,
                        ),
                        fx: fx,
                        sleepTimer: sleepTimer,
                        isFav: isFav,
                        onClose: _closeDrawer,
                        onSeek: controller.seek,
                        onToggleFavorite: toggleFavorite,
                        onToggleShuffle: () {
                          HapticFeedback.selectionClick();
                          controller.toggleShuffle();
                        },
                        onCycleQuality: () {
                          HapticFeedback.selectionClick();
                          ref.read(audioFxProvider.notifier).cycleQuality();
                        },
                        onOpenFx: () => _openDrawer(_PlayerDrawer.fx),
                        onOpenAppearance: () =>
                            _openDrawer(_PlayerDrawer.appearance),
                        onOpenArtist: () {
                          _closeDrawer();
                          _openArtistChannel(track);
                        },
                        onOpenSleep: () => _openDrawer(_PlayerDrawer.sleep),
                        onSelectQueueTrack: (item) {
                          HapticFeedback.selectionClick();
                          controller.playTrack(
                            item,
                            queue: ref.read(audioControllerProvider).queue,
                          );
                          _closeDrawer();
                        },
                        onReorderQueue: controller.reorderQueue,
                        onSelectSleepDuration: (dur) {
                          HapticFeedback.selectionClick();
                          if (dur == null) {
                            ref.read(sleepTimerProvider.notifier).cancel();
                          } else {
                            ref.read(sleepTimerProvider.notifier).start(dur);
                          }
                          _closeDrawer();
                        },
                      ),
                    ),
                ),
              ),
            ),
          ),
        );
      },
      child: Stack(
                  fit: StackFit.expand,
                  children: [
                    // Guaranteed opaque base layer so toggling Adaptive Player Theme
                    // or switching appearances never exposes the Home UI behind this route.
                    ColoredBox(
                      color: playerAppearance == MusicPlayerAppearance.classic
                          ? classicBaseCanvas
                          : const Color(0xFF07050A),
                    ),
                    if (playerAppearance == MusicPlayerAppearance.classic) ...[
                      // 0. Default App UI Theme / Adaptive Backdrop or Mixify Full-Bleed Glued Blur Backdrop
                      if (isMixify)
                        Positioned.fill(
                          child: LayoutBuilder(
                            builder: (context, bgConstraints) {
                              final bgW = bgConstraints.maxWidth;
                              final bgH = bgConstraints.maxHeight;
                              final isBgLandscape =
                                  (bgW > bgH && bgW >= 560) || bgW >= 720;
                              final heroH = math.min(bgH * 0.64, bgW * 1.14);
                              final liveNativeTexId = showMixifyVideo &&
                                      !kIsWeb &&
                                      videoState.isReady &&
                                      !videoState.isFullscreen
                                  ? videoState.nativeTextureId
                                  : null;
                              final liveVideo = showMixifyVideo &&
                                      !kIsWeb &&
                                      videoState.isReady &&
                                      !videoState.isFullscreen &&
                                      liveNativeTexId == null
                                  ? videoCtrl.videoController
                                  : null;
                              final backdropFullBlur = _mixifyLyricsOpen ||
                                  showMixifyVideo ||
                                  isBgLandscape;
                              final blurBand =
                                  GluedCoverBlurBackdrop.blurBandFor(
                                screenH: bgH,
                                heroH: showMixifyVideo ? bgH : heroH,
                                fullBlur: backdropFullBlur,
                              );
                              return Stack(
                                fit: StackFit.expand,
                                children: [
                                  if (liveNativeTexId != null)
                                    MixifyVideoBackdrop(
                                      child: Texture(
                                        textureId: liveNativeTexId,
                                      ),
                                    )
                                  else if (liveVideo != null &&
                                      liveVideo.value.isInitialized)
                                    MixifyVideoBackdrop(
                                      child: ref.read(videoSurfaceBuilderProvider)(
                                        liveVideo,
                                      ),
                                    )
                                  else
                                    MixifyTrackFade(
                                      key: const Key('classic_mixify_backdrop'),
                                      trackId: track.id,
                                      fade: mixifyFade,
                                      backdrop: true,
                                      enabled: mixifyAnimationsEnabled,
                                      blurStart: blurBand.start,
                                      blurEnd: blurBand.end,
                                      inkColor: mixifyInkColor,
                                      progressNotifier: _mixifyMorphProgress,
                                      child: GluedCoverBlurBackdrop(
                                        key: _NowPlayingRoute.mixifyBackdropKey(context),
                                        track: track,
                                        screenW: bgW,
                                        screenH: bgH,
                                        heroH: showMixifyVideo ? bgH : heroH,
                                        atmosphere: atmosphere,
                                        oldAtmosphere: _oldAtmosphere,
                                        morphProgress: _mixifyMorphProgress,
                                        fullBlur: backdropFullBlur,
                                        expressiveGlass: expressiveMixify,
                                        onDoubleTap: backdropFullBlur
                                            ? null
                                            : () => toggleFavorite(
                                                  showBurst: true,
                                                ),
                                      ),
                                    ),
                                  if (!showMixifyVideo)
                                    const _MixifyHeaderShade(),
                                ],
                              );
                            },
                          ),
                        )
                      else
                        _AdaptiveCoverBackground(
                          atmosphere: atmosphere,
                          adaptiveEnabled: playerAdaptiveColor,
                          appCanvasColor: classicBaseCanvas,
                          isDark: isDark,
                        ),
                    ],

                    if (isClassicDefault && !isVideoStageActive)
                      Positioned.fill(child: _PlayerOpeningWash(track)),

                    if (tokens.isClassic && isClassicDefault &&
                        !isVideoStageActive && !classicShowNcsVisualizer)
                      const Positioned.fill(child: ClassicArt()),

                    // 1. Main Full-Screen Player Stage (Classic / Vinyl Deck / Immersive Glass / Horizon)
                    GestureDetector(
                      behavior: HitTestBehavior.translucent,
                      onVerticalDragUpdate: (d) {
                        if (hasDrawer()) return;
                        final offset = _dismissDragY.value;
                        if (d.delta.dy > 0 || offset > 0) {
                          _dragTo((offset + d.delta.dy).clamp(0.0, 300.0));
                        }
                      },
                      onVerticalDragEnd: (d) {
                        if (hasDrawer()) return;
                        final vy = d.primaryVelocity ?? 0;
                        if (_dismissDragY.value > 110 || vy > 560) {
                          _dismissPlayer();
                        } else if (_dismissDragY.value == 0 && vy < -460) {
                          _openDrawer(_PlayerDrawer.lyrics);
                        } else {
                          _dragTo(0);
                        }
                      },
                      onVerticalDragCancel: () => _dragTo(0),
                      child: carDapMode
                          ? CarDapPlayerView(
                              track: track,
                              playback: playback,
                              controller: controller,
                              isFav: isFav,
                              onToggleFavorite: toggleFavorite,
                              onDismiss: _dismissPlayer,
                              onQueue: () => _openDrawer(_PlayerDrawer.queue),
                              onLyrics: () => _openDrawer(_PlayerDrawer.lyrics),
                              onExitCarDapMode: () => ref
                                  .read(appSettingsProvider.notifier)
                                  .setCarDapMode(false),
                              onOpenArtist: () => _openArtistChannel(track),
                            )
                          : playerAppearance == MusicPlayerAppearance.vinylDeck
                          ? VinylDeckPlayerView(
                              track: track,
                              playback: playback,
                              controller: controller,
                              fx: fx,
                              atmosphere: atmosphere,
                              adaptiveColorEnabled: playerAdaptiveColor,
                              isFav: isFav,
                              isVideoStageActive: false,
                              ncsVisualizer: ncsVisualizer,
                              showDoubleTapHeart: _showDoubleTapHeart,
                              onToggleFavorite: toggleFavorite,
                              onOpenAppearancePicker: () =>
                                  _openDrawer(_PlayerDrawer.appearance),
                              onOpenMore: () => _openDrawer(_PlayerDrawer.more),
                              onOpenLyrics: () =>
                                  _openDrawer(_PlayerDrawer.lyrics),
                              onOpenFx: () => _openDrawer(_PlayerDrawer.fx),
                              onOpenQueue: () =>
                                  _openDrawer(_PlayerDrawer.queue),
                              onOpenVisualizerSettings: () =>
                                  _openDrawer(_PlayerDrawer.visualizer),
                              onOpenArtist: () => _openArtistChannel(track),
                            )
                          : playerAppearance ==
                                  MusicPlayerAppearance.immersiveGlass
                              ? ImmersiveGlassPlayerView(
                                  track: track,
                                  playback: playback,
                                  controller: controller,
                                  fx: fx,
                                  atmosphere: atmosphere,
                                  accent: accent,
                                  isFav: isFav,
                                  isVideoStageActive: false,
                                  videoModeEnabled: false,
                                  canPlayVideo: false,
                                  ncsVisualizer: ncsVisualizer,
                                  showDoubleTapHeart: _showDoubleTapHeart,
                                  onDismiss: _dismissPlayer,
                                  onToggleFavorite: toggleFavorite,
                                  onOpenAppearancePicker: () =>
                                      _openDrawer(_PlayerDrawer.appearance),
                                  onOpenMore: () =>
                                      _openDrawer(_PlayerDrawer.more),
                                  onOpenLyrics: () =>
                                      _openDrawer(_PlayerDrawer.lyrics),
                                  onOpenFx: () => _openDrawer(_PlayerDrawer.fx),
                                  onOpenQueue: () =>
                                      _openDrawer(_PlayerDrawer.queue),
                                  onOpenVisualizerSettings: () =>
                                      _openDrawer(_PlayerDrawer.visualizer),
                                  onSelectSong: () =>
                                      unawaited(videoCtrl.switchToSong()),
                                  onSelectVideo: () =>
                                      unawaited(videoCtrl.switchToVideo()),
                                  onOpenArtist: () => _openArtistChannel(track),
                                )
                              : playerAppearance ==
                                      MusicPlayerAppearance.horizonNoir
                                  ? HorizonNoirPlayerView(
                                      track: track,
                                      playback: playback,
                                      controller: controller,
                                      fx: fx,
                                      atmosphere: atmosphere,
                                      adaptiveColorEnabled: playerAdaptiveColor,
                                      isFav: isFav,
                                      isVideoStageActive: false,
                                      showDoubleTapHeart: _showDoubleTapHeart,
                                      onDismiss: _dismissPlayer,
                                      onToggleFavorite: toggleFavorite,
                                      onOpenAppearancePicker: () =>
                                          _openDrawer(_PlayerDrawer.appearance),
                                      onOpenMore: () =>
                                          _openDrawer(_PlayerDrawer.more),
                                      onOpenLyrics: () =>
                                          _openDrawer(_PlayerDrawer.lyrics),
                                      onOpenFx: () =>
                                          _openDrawer(_PlayerDrawer.fx),
                                      onOpenQueue: () =>
                                          _openDrawer(_PlayerDrawer.queue),
                                      onOpenArtist: () =>
                                          _openArtistChannel(track),
                                    )
                                  : playerAppearance ==
                                          MusicPlayerAppearance.lumaAura
                                      ? LumaAuraPlayerView(
                                          track: track,
                                          playback: playback,
                                          controller: controller,
                                          fx: fx,
                                          atmosphere: atmosphere,
                                          adaptiveColorEnabled:
                                              playerAdaptiveColor,
                                          isFav: isFav,
                                          isVideoStageActive: false,
                                          ncsVisualizer: ncsVisualizer,
                                          showDoubleTapHeart:
                                              _showDoubleTapHeart,
                                          onDismiss: _dismissPlayer,
                                          onToggleFavorite: toggleFavorite,
                                          onOpenAppearancePicker: () =>
                                              _openDrawer(
                                                _PlayerDrawer.appearance,
                                              ),
                                          onOpenMore: () =>
                                              _openDrawer(_PlayerDrawer.more),
                                          onOpenLyrics: () =>
                                              _openDrawer(_PlayerDrawer.lyrics),
                                          onOpenFx: () =>
                                              _openDrawer(_PlayerDrawer.fx),
                                          onOpenQueue: () =>
                                              _openDrawer(_PlayerDrawer.queue),
                                          onOpenVisualizerSettings: () =>
                                              _openDrawer(
                                                _PlayerDrawer.visualizer,
                                              ),
                                          onOpenArtist: () =>
                                              _openArtistChannel(track),
                                        )
                                      : playerAppearance ==
                                              MusicPlayerAppearance.cardStack
                                          ? CardStackPlayerView(
                                              track: track,
                                              playback: playback,
                                              controller: controller,
                                              fx: fx,
                                              atmosphere: atmosphere,
                                              adaptiveColorEnabled:
                                                  playerAdaptiveColor,
                                              isFav: isFav,
                                              isVideoStageActive: false,
                                              showDoubleTapHeart:
                                                  _showDoubleTapHeart,
                                              onDismiss: _dismissPlayer,
                                              onToggleFavorite: toggleFavorite,
                                              onOpenAppearancePicker: () =>
                                                  _openDrawer(
                                                    _PlayerDrawer.appearance,
                                                  ),
                                              onOpenMore: () => _openDrawer(
                                                _PlayerDrawer.more,
                                              ),
                                              onOpenLyrics: () => _openDrawer(
                                                _PlayerDrawer.lyrics,
                                              ),
                                              onOpenFx: () =>
                                                  _openDrawer(_PlayerDrawer.fx),
                                              onOpenQueue: () => _openDrawer(
                                                _PlayerDrawer.queue,
                                              ),
                                              onOpenArtist: () =>
                                                  _openArtistChannel(track),
                                            )
                                          : playerAppearance ==
                                                  MusicPlayerAppearance.aurelia
                                              ? AureliaPlayerView(
                                                    track: track,
                                                    playback: playback,
                                                    controller: controller,
                                                    fx: fx,
                                                    atmosphere: atmosphere,
                                                    isFav: isFav,
                                                    isVideoStageActive: false,
                                                    showDoubleTapHeart:
                                                        _showDoubleTapHeart,
                                                    onDismiss: _dismissPlayer,
                                                    onToggleFavorite:
                                                        toggleFavorite,
                                                    onOpenAppearancePicker: () =>
                                                        _openDrawer(
                                                      _PlayerDrawer.appearance,
                                                    ),
                                                    onOpenMore: () => _openDrawer(
                                                      _PlayerDrawer.more,
                                                    ),
                                                    onOpenLyrics: () =>
                                                        _openDrawer(
                                                      _PlayerDrawer.lyrics,
                                                    ),
                                                    onOpenFx: () => _openDrawer(
                                                      _PlayerDrawer.fx,
                                                    ),
                                                    onOpenQueue: () =>
                                                        _openDrawer(
                                                      _PlayerDrawer.queue,
                                                    ),
                                                    onOpenArtist: () =>
                                                        _openArtistChannel(
                                                      track,
                                                    ),
                                                )
                                              : SafeArea(
                        bottom: false,
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            Column(
                              children: [
                                if (effectiveVideoModeEnabled && (!isMixify ||
                                    (expressiveMixify && !_mixifyLyricsOpen && (canPlayVideo || isVideoStageActive))))
                                  _PlayerReveal(.57, Padding(
                                    padding: const EdgeInsets.fromLTRB(
                                      14,
                                      10,
                                      14,
                                      8,
                                    ),
                                    child: Center(
                                      child: YtSongVideoTogglePill(
                                        key: const Key(
                                          'now_playing_song_video_toggle',
                                        ),
                                        mode: isVideoStageActive
                                            ? PlayerMediaMode.video
                                            : PlayerMediaMode.song,
                                        isDark: effectiveDark,
                                        accent: accent,
                                        transportColors: switchColors,
                                        videoAvailable: canPlayVideo,
                                        compact: true,
                                        onSelectSong: () {
                                          unawaited(
                                            videoCtrl.switchToSong(),
                                          );
                                        },
                                        onSelectVideo: () {
                                          unawaited(
                                            videoCtrl.switchToVideo(),
                                          );
                                        },
                                      ),
                                    ),
                                  )),

                            // Center Player Body: Full-Width Stage + Padded Meta/Pills/Scrubber/Transport
                            Expanded(
                              child: LayoutBuilder(
                                builder: (context, constraints) {
                                  final stagePosition = PlayerVisibility.positionOf(
                                    context,
                                    controller.positionListenable,
                                  );
                                  final activeStream = playback.activeStream;
                                  final showLosslessBadge =
                                      showFormatBadges &&
                                          activeStream != null &&
                                          activeStream.isLossless &&
                                          activeStream.codec.toUpperCase() ==
                                              'FLAC';
                                  final isHiResFlac =
                                      showLosslessBadge && activeStream.isHiRes;
                                  final controlsReserve =
                                      (playback.errorMessage != null
                                              ? 338.0
                                              : 310.0) +
                                          (showLosslessBadge ? 34.0 : 0.0);
                                  final fullW = constraints.maxWidth;
                                  final fullH = constraints.maxHeight;
                                  final isLandscape =
                                      (fullW > fullH && fullW >= 560) ||
                                          fullW >= 720;
                                  final isWideLandscape =
                                      isLandscape && fullW >= 900;
                                  final innerW =
                                      math.max(160.0, fullW - 40.0);
                                  final maxW =
                                      (innerW * 0.92).clamp(160.0, 356.0);
                                  final maxH =
                                      (fullH - controlsReserve)
                                          .clamp(140.0, 356.0);
                                  final expressiveTransport = MinxPalette.isExpressive(context) && !isMixify;
                                  final artSize = math.min(
                                    expressiveTransport && !isVideoStageActive ? innerW.clamp(160.0, 356.0) : maxW,
                                    maxH,
                                  );

                                  Widget transportSlot(int flex, Widget button) {
                                    if (!expressiveTransport) return button;
                                    return Expanded(
                                      flex: flex,
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(horizontal: 3),
                                        child: button,
                                      ),
                                    );
                                  }

                                  Widget buildVideoStage(Size size) {
                                    return NowPlayingVideoStage(
                                      key: ValueKey('video_stage_${track.id}'),
                                      track: track,
                                      maxWidth: size.width,
                                      maxHeight: size.height,
                                      mixifyStyle: showMixifyVideo,
                                      accent: accent,
                                      isDark: effectiveDark,
                                      isPlaying: playback.isPlaying,
                                      isAudioBuffering: playback.isBuffering,
                                      duration: playback.duration,
                                      positionListenable: stagePosition,
                                      onTogglePlayPause: controller.togglePlayPause,
                                      onSkipNext: controller.skipNext,
                                      onSkipPrevious: controller.skipPrevious,
                                      onSeek: controller.seek,
                                    );
                                  }

                                  Widget buildStageWidget({
                                    required double stageMaxW,
                                    required double stageMaxH,
                                    required double stageArtSize,
                                    required double horizontalPad,
                                  }) {
                                    return AnimatedSwitcher(
                                      duration: const Duration(
                                        milliseconds: 260,
                                      ),
                                      switchInCurve: Curves.easeOutCubic,
                                      switchOutCurve: Curves.easeInCubic,
                                      child: isVideoStageActive
                                          ? buildVideoStage(
                                              Size(stageMaxW, stageMaxH),
                                            )
                                          : (isClassicDefault &&
                                                  classicShowNcsVisualizer &&
                                                  ncsVisualizer.enabled)
                                              ? NowPlayingNcsStage(
                                                  key: const ValueKey<String>(
                                                    'ncs_visualizer_stage',
                                                  ),
                                                  track: track,
                                                  maxWidth: stageMaxW,
                                                  maxHeight: stageMaxH,
                                                  onOpenSettings: () =>
                                                      _openDrawer(
                                                    _PlayerDrawer.visualizer,
                                                  ),
                                                )
                                              : Padding(
                                                  key: const ValueKey<String>(
                                                    'song_artwork_stage',
                                                  ),
                                                  padding: EdgeInsets.symmetric(
                                                    horizontal: horizontalPad,
                                                  ),
                                                  child: Stack(
                                                    alignment: Alignment.center,
                                                    children: [
                                                      _ClassicCoverStage(
                                                        track: track,
                                                        size: stageArtSize,
                                                        showCoverCard: !isMixify,
                                                        isDark: effectiveDark,
                                                        onTogglePlayPause:
                                                            controller
                                                                .togglePlayPause,
                                                        onSkipNext:
                                                            controller.skipNext,
                                                        onSkipPrevious:
                                                            controller
                                                                .skipPrevious,
                                                        onDoubleTapFavorite:
                                                            () =>
                                                                toggleFavorite(
                                                          showBurst: true,
                                                        ),
                                                        doubleTapAction:
                                                            ref.watch(
                                                          appSettingsProvider
                                                              .select(
                                                            (s) => s
                                                                .playerDoubleTapAction,
                                                          ),
                                                        ),
                                                        swipeToSkipEnabled:
                                                            ref.watch(
                                                          appSettingsProvider
                                                              .select(
                                                            (s) => s
                                                                .playerSwipeArtworkToSkip,
                                                          ),
                                                        ),
                                                        onDoubleTapSeek:
                                                            (isRightHalf) {
                                                          if (track.isLive) {
                                                            return;
                                                          }
                                                          HapticFeedback
                                                              .selectionClick();
                                                          final step = ref
                                                              .read(
                                                                appSettingsProvider,
                                                              )
                                                              .seekStepSeconds;
                                                          final delta =
                                                              isRightHalf
                                                                  ? step
                                                                  : -step;
                                                          _triggerSeekHud(
                                                            delta,
                                                          );
                                                          unawaited(
                                                            controller
                                                                .seekByDelta(
                                                              Duration(
                                                                seconds: delta,
                                                              ),
                                                            ),
                                                          );
                                                        },
                                                      ),
                                                      // Floating double-tap seek HUD pill
                                                      IgnorePointer(
                                                        child: AnimatedOpacity(
                                                          duration:
                                                              const Duration(
                                                            milliseconds: 160,
                                                          ),
                                                          opacity:
                                                              _seekHudLabel !=
                                                                      null
                                                                  ? 1.0
                                                                  : 0.0,
                                                          child: Container(
                                                            key: const Key(
                                                              'now_playing_seek_hud',
                                                            ),
                                                            padding:
                                                                const EdgeInsets
                                                                    .symmetric(
                                                              horizontal: 14,
                                                              vertical: 8,
                                                            ),
                                                            decoration:
                                                                BoxDecoration(
                                                              color: Colors
                                                                  .black
                                                                  .withAlpha(
                                                                172,
                                                              ),
                                                              borderRadius:
                                                                  BorderRadius
                                                                      .circular(
                                                                999,
                                                              ),
                                                              border:
                                                                  Border.all(
                                                                color: accent
                                                                    .withAlpha(
                                                                  140,
                                                                ),
                                                                width: 0.9,
                                                              ),
                                                            ),
                                                            child: Text(
                                                              _seekHudLabel ??
                                                                  '',
                                                              style:
                                                                  SkiftTheme
                                                                      .mono(
                                                                color: Colors
                                                                    .white,
                                                                size: 13,
                                                                weight:
                                                                    FontWeight
                                                                        .w800,
                                                                letterSpacing:
                                                                    0.4,
                                                              ),
                                                            ),
                                                          ),
                                                        ),
                                                      ),
                                                      // Subtle double-tap heart burst
                                                      IgnorePointer(
                                                        child: AnimatedOpacity(
                                                          duration:
                                                              const Duration(
                                                            milliseconds: 180,
                                                          ),
                                                          opacity:
                                                              _showDoubleTapHeart
                                                                  ? 1.0
                                                                  : 0.0,
                                                          child: AnimatedScale(
                                                            duration:
                                                                const Duration(
                                                              milliseconds: 220,
                                                            ),
                                                            curve: Curves
                                                                .easeOutBack,
                                                            scale:
                                                                _showDoubleTapHeart
                                                                    ? 1.12
                                                                    : 0.65,
                                                            child: Container(
                                                              width: 68,
                                                              height: 68,
                                                              decoration:
                                                                  BoxDecoration(
                                                                color: Colors
                                                                    .black
                                                                    .withAlpha(
                                                                  150,
                                                                ),
                                                                shape: BoxShape
                                                                    .circle,
                                                              ),
                                                              child: Center(
                                                                child:
                                                                    _PlayerSvgGlyph(
                                                                  _PlayerGlyph
                                                                      .heartFilled,
                                                                  size: 30,
                                                                  color: accent,
                                                                ),
                                                              ),
                                                            ),
                                                          ),
                                                        ),
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                    );
                                  }

                                  final utilityPillRow = FittedBox(
                                    fit: BoxFit.scaleDown,
                                    alignment: Alignment.center,
                                    child: ConstrainedBox(
                                      constraints: BoxConstraints(
                                        minWidth: innerW,
                                      ),
                                      child: Row(
                                        mainAxisAlignment:
                                            MainAxisAlignment.spaceBetween,
                                        children: [
                                          Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              _InlineLyricsPill(
                                                key: const Key(
                                                  'now_playing_lyrics_button',
                                                ),
                                                bg: elevatedBg,
                                                border: isClassicDefaultLight &&
                                                        !adaptiveClassicButtons
                                                    ? pillBorder
                                                    : accent.withAlpha(
                                                        effectiveDark
                                                            ? 88
                                                            : 130,
                                                      ),
                                                accent: accent,
                                                textColor: effectiveDark
                                                    ? accent
                                                    : primaryInk,
                                                onTap: () => _openDrawer(
                                                  _PlayerDrawer.lyrics,
                                                ),
                                              ),
                                              const SizedBox(width: 6),
                                              _CircleMiniPill(
                                                key: const Key(
                                                  'now_playing_queue_button',
                                                ),
                                                size: 30,
                                                bg: pillBg,
                                                border: pillBorder,
                                                semanticLabel: 'Up Next queue',
                                                badgeCount:
                                                    playback.queue.length > 1
                                                        ? playback.queue.length
                                                        : null,
                                                badgeBg: accent,
                                                badgeInk: onAccent,
                                                onTap: () => _openDrawer(
                                                  _PlayerDrawer.queue,
                                                ),
                                                child: _PlayerSvgGlyph(
                                                  _PlayerGlyph.queue,
                                                  size: 13.5,
                                                  color: adaptiveClassicButtons
                                                      ? primaryInk
                                                      : (effectiveDark
                                                          ? Colors.white
                                                              .withAlpha(210)
                                                          : primaryInk),
                                                ),
                                              ),
                                              const SizedBox(width: 6),
                                              _CircleMiniPill(
                                                key: const Key(
                                                  'now_playing_fx_button',
                                                ),
                                                size: 30,
                                                bg: fx.activeMacro !=
                                                        VibeMacro.original
                                                    ? elevatedBg
                                                    : pillBg,
                                                border: fx.activeMacro !=
                                                        VibeMacro.original
                                                    ? accent.withAlpha(90)
                                                    : pillBorder,
                                                semanticLabel:
                                                    'Sound Studio FX',
                                                onTap: () => _openDrawer(
                                                  _PlayerDrawer.fx,
                                                ),
                                                child: buildInlineOrAssetSvg(
                                                  fx.activeMacro.svgAsset,
                                                  size: 14.5,
                                                  colorFilter: ColorFilter.mode(
                                                    fx.activeMacro !=
                                                            VibeMacro.original
                                                        ? accent
                                                        : (adaptiveClassicButtons
                                                            ? primaryInk
                                                            : (effectiveDark
                                                                ? Colors.white
                                                                    .withAlpha(
                                                                      205,
                                                                    )
                                                                : primaryInk)),
                                                    BlendMode.srcIn,
                                                  ),
                                                ),
                                              ),
                                              const SizedBox(width: 6),
                                              Consumer(
                                                builder: (context, ref, _) {
                                                  final isExternalOutput =
                                                      ref.watch(
                                                    audioOutputProvider.select(
                                                      (o) => o.isExternalActive,
                                                    ),
                                                  );
                                                  final outputAccent =
                                                      tokens.isMinimal
                                                          ? tokens
                                                              .resolvedMinimalAudioOutputColor(
                                                              effectiveDark
                                                                  ? Brightness
                                                                      .dark
                                                                  : Brightness
                                                                      .light,
                                                            )
                                                          : accent;
                                                  return _CircleMiniPill(
                                                    key: const Key(
                                                      'now_playing_audio_output_button',
                                                    ),
                                                    size: 30,
                                                    bg: isExternalOutput
                                                        ? elevatedBg
                                                        : pillBg,
                                                    border: isExternalOutput
                                                        ? outputAccent
                                                            .withAlpha(90)
                                                        : pillBorder,
                                                    semanticLabel:
                                                        'Audio output',
                                                    onTap: () {
                                                      HapticFeedback
                                                          .selectionClick();
                                                      ConnectDeviceSheet.show(
                                                        context,
                                                      );
                                                    },
                                                    child: TyfsIcon(
                                                      TyfsIconGlyph.cast,
                                                      size: 14.5,
                                                      color: isExternalOutput
                                                          ? outputAccent
                                                          : (adaptiveClassicButtons
                                                              ? primaryInk
                                                              : (effectiveDark
                                                                  ? Colors.white
                                                                      .withAlpha(
                                                                        205,
                                                                      )
                                                                  : primaryInk)),
                                                    ),
                                                  );
                                                },
                                              ),
                                              if (isClassicDefault &&
                                                  classicShowNcsVisualizer) ...[
                                                const SizedBox(width: 6),
                                                _CircleMiniPill(
                                                  key: const Key(
                                                    'now_playing_ncs_visualizer_button',
                                                  ),
                                                  size: 30,
                                                  bg: ncsVisualizer.enabled ||
                                                          _drawer ==
                                                              _PlayerDrawer
                                                                  .visualizer
                                                      ? elevatedBg
                                                      : pillBg,
                                                  border: ncsVisualizer
                                                              .enabled ||
                                                          _drawer ==
                                                              _PlayerDrawer
                                                                  .visualizer
                                                      ? accent.withAlpha(90)
                                                      : pillBorder,
                                                  semanticLabel:
                                                      'Visualizer settings',
                                                  onTap: () => _openDrawer(
                                                    _PlayerDrawer.visualizer,
                                                  ),
                                                  child: Icon(
                                                    Icons
                                                        .blur_circular_rounded,
                                                    size: 15,
                                                    color: ncsVisualizer
                                                                .enabled ||
                                                            _drawer ==
                                                                _PlayerDrawer
                                                                    .visualizer
                                                        ? accent
                                                        : (adaptiveClassicButtons
                                                            ? primaryInk
                                                            : (effectiveDark
                                                                ? Colors.white
                                                                    .withAlpha(
                                                                      215,
                                                                    )
                                                                : primaryInk)),
                                                  ),
                                                ),
                                              ],
                                            ],
                                          ),
                                          const SizedBox(width: 8),
                                          Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              _SleepPillTrigger(
                                                key: const Key(
                                                  'now_playing_sleep_button',
                                                ),
                                                active: sleepTimer.isActive,
                                                label: sleepTimer
                                                    .formattedRemaining,
                                                bg: sleepTimer.isActive
                                                    ? elevatedBg
                                                    : pillBg,
                                                border: sleepTimer.isActive
                                                    ? accent.withAlpha(90)
                                                    : pillBorder,
                                                iconColor: sleepTimer.isActive
                                                    ? accent
                                                    : (adaptiveClassicButtons
                                                        ? primaryInk
                                                        : (effectiveDark
                                                            ? Colors.white
                                                                .withAlpha(200)
                                                            : primaryInk)),
                                                onTap: () => _openDrawer(
                                                  _PlayerDrawer.sleep,
                                                ),
                                              ),
                                              if (showFormatBadges) ...[
                                                const SizedBox(width: 6),
                                                _QualityPillTrigger(
                                                  key: const Key(
                                                    'now_playing_quality_button',
                                                  ),
                                                  label: playback.activeStream
                                                          ?.compactBadge ??
                                                      fx.quality.shortLabel,
                                                  isHiRes: playback.activeStream
                                                          ?.isHiRes ??
                                                      (fx.quality ==
                                                          StreamQuality.hires),
                                                  isLossless: playback
                                                          .activeStream
                                                          ?.isLossless ??
                                                      fx.quality.wantsLossless,
                                                  isHq320: playback.activeStream
                                                              ?.resolvedProviderId ==
                                                          'jiosaavn' ||
                                                      fx.quality ==
                                                          StreamQuality.hq320,
                                                  isSwitching: playback
                                                      .isSwitchingQuality,
                                                  bg: pillBg,
                                                  elevatedBg: elevatedBg,
                                                  border: pillBorder,
                                                  accent: accent,
                                                  isDark: effectiveDark,
                                                  onTap: () {
                                                    HapticFeedback
                                                        .selectionClick();
                                                    QualityPickerSheet.show(
                                                      context,
                                                    );
                                                  },
                                                ),
                                              ],
                                            ],
                                          ),
                                        ],
                                      ),
                                    ),
                                  );

                                  Widget landscapeMetadata(Widget child) =>
                                      isMixify && isLandscape
                                          ? MixifyTrackFade(
                                              trackId: track.id,
                                              fade: mixifyFade,
                                              enabled: mixifyAnimationsEnabled,
                                              child: child,
                                            )
                                          : child;

                                  final controlsSection = Padding(
                                    padding: EdgeInsets.symmetric(
                                      horizontal: isLandscape ? 8 : 20,
                                    ),
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        if (showLosslessBadge) ...[
                                          const SizedBox(height: 12),
                                          _AppleLosslessBadge(
                                            key: const Key(
                                              'now_playing_lossless_badge',
                                            ),
                                            isHiRes: isHiResFlac,
                                            isDark: isDark,
                                            onTap: () {
                                              HapticFeedback.selectionClick();
                                              QualityPickerSheet.show(context);
                                            },
                                          ),
                                          const SizedBox(height: 14),
                                        ] else
                                          const SizedBox(height: 20),

                                        // 2. Title + Artist + Naked Heart Icon (no box, no "Like" text)
                                    _PlayerReveal(.38, Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 2,
                                      ),
                                      child: Row(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.center,
                                        children: [
                                          Expanded(
                                            child: landscapeMetadata(
                                              Column(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.start,
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  MarqueeText(
                                                    context.musicTitle(track.title),
                                                    key: const Key(
                                                      'now_playing_track_title',
                                                    ),
                                                    style: context
                                                        .text.headlineMedium
                                                        ?.copyWith(
                                                      fontSize: 22.5,
                                                      fontWeight: FontWeight.w700,
                                                      letterSpacing: -0.55,
                                                      height: 1.2,
                                                      color: primaryInk,
                                                    ),
                                                  ),
                                                  const SizedBox(height: 4),
                                                  Semantics(
                                                    button: true,
                                                    label:
                                                        'View artist ${context.musicArtist(track.artist)}',
                                                    child: GestureDetector(
                                                      behavior:
                                                          HitTestBehavior.opaque,
                                                      onTap: () =>
                                                          _openArtistChannel(
                                                        track,
                                                      ),
                                                      child: Row(
                                                        mainAxisSize:
                                                            MainAxisSize.min,
                                                        children: [
                                                          Flexible(
                                                            child: MarqueeText(
                                                              context.musicArtist(track.artist),
                                                              key: const Key(
                                                                'now_playing_track_artist',
                                                              ),
                                                              velocityPxPerSec:
                                                                  32.0,
                                                              style: context.text
                                                                  .bodyMedium
                                                                  ?.copyWith(
                                                                fontSize: 14,
                                                                fontWeight:
                                                                    FontWeight
                                                                        .w400,
                                                                color: mutedInk,
                                                              ),
                                                            ),
                                                          ),
                                                          const SizedBox(
                                                            width: 4,
                                                          ),
                                                          Icon(
                                                            Icons
                                                                .chevron_right_rounded,
                                                            size: 15,
                                                            color: mutedInk
                                                                .withAlpha(190),
                                                          ),
                                                        ],
                                                      ),
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 10),
                                          _NakedHeartButton(
                                            key: const Key(
                                              'now_playing_heart_button',
                                            ),
                                            isLiked: isFav,
                                            accent: accent,
                                            idleColor: adaptiveClassicButtons
                                                ? primaryInk.withAlpha(224)
                                                : (effectiveDark
                                                    ? Colors.white
                                                        .withAlpha(220)
                                                    : tokens.ink),
                                            onTap: toggleFavorite,
                                          ),
                                        ],
                                      ),
                                    )),

                                    if (!isMixify) ...[
                                      const SizedBox(height: 14),
                                      _PlayerReveal(.42, utilityPillRow),
                                    ],

                                    if (playback.errorMessage != null) ...[
                                      const SizedBox(height: 8),
                                      Text(
                                        playback.errorMessage!,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: context.text.bodySmall?.copyWith(
                                          color: tokens.danger,
                                        ),
                                      ),
                                    ],

                                    SizedBox(height: isMixify ? 16 : 14),

                                    // 3. Ultra-Thin 3px Precision Scrubber (exact web design)
                                    _PlayerReveal(.46, ValueListenableBuilder<Duration>(
                                      valueListenable: stagePosition,
                                      builder: (context, livePosition, _) {
                                        final totalMs =
                                            playback.duration.inMilliseconds;
                                        final liveProgress = totalMs > 0
                                            ? (livePosition.inMilliseconds /
                                                    totalMs)
                                                .clamp(0.0, 1.0)
                                            : 0.0;
                                        return Column(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            if (tokens.isMinxM3e)
                                              MinxM3eWavyScrubber(
                                                key: const Key(
                                                  'classic_wavy_scrubber',
                                                ),
                                                progress: liveProgress,
                                                isPlaying: playback.isPlaying,
                                                reduceMotion: ref.watch(
                                                  appSettingsProvider.select(
                                                    (s) => s.reduceMotion,
                                                  ),
                                                ),
                                                isLive: track.isLive,
                                                activeColor: track.isLive
                                                    ? tokens.coral
                                                    : MinxM3ePlayerPalette
                                                        .playFill(
                                                        context,
                                                        accent: accent,
                                                      ),
                                                trackColor: isDark
                                                    ? Colors.white.withAlpha(46)
                                                    : pillBorder,
                                                onSeekFraction: (f) {
                                                  if (totalMs > 0) {
                                                    controller.seek(
                                                      Duration(
                                                        milliseconds:
                                                            (totalMs * f)
                                                                .round(),
                                                      ),
                                                    );
                                                  }
                                                },
                                              )
                                            else
                                              _PrecisionThinScrubber(
                                                key: const Key(
                                                  'classic_wavy_scrubber',
                                                ),
                                                progress: liveProgress,
                                                positionMs:
                                                    livePosition.inMilliseconds,
                                                isPlaying: playback.isPlaying &&
                                                    !ref.watch(
                                                      appSettingsProvider
                                                          .select(
                                                        (s) => s.reduceMotion,
                                                      ),
                                                    ),
                                                isLive: track.isLive,
                                                activeColor: track.isLive
                                                    ? tokens.coral
                                                    : accent,
                                                trackColor:
                                                    adaptiveClassicButtons
                                                        ? accent.withAlpha(64)
                                                        : (effectiveDark
                                                            ? Colors.white
                                                                .withAlpha(46)
                                                            : pillBorder),
                                                thumbColor:
                                                    adaptiveClassicButtons ||
                                                            !effectiveDark
                                                        ? primaryInk
                                                        : Colors.white,
                                                onSeekFraction: (f) {
                                                  if (totalMs > 0) {
                                                    controller.seek(
                                                      Duration(
                                                        milliseconds:
                                                            (totalMs * f)
                                                                .round(),
                                                      ),
                                                    );
                                                  }
                                                },
                                              ),
                                            const SizedBox(height: 8),
                                            Row(
                                              children: [
                                                Text(
                                                  track.isLive
                                                      ? 'ON AIR'
                                                      : _formatElapsed(
                                                          livePosition,
                                                        ),
                                                  style: SkiftTheme.mono(
                                                    color: track.isLive
                                                        ? tokens.coral
                                                        : timeInk,
                                                    size: 11,
                                                    weight: FontWeight.w500,
                                                    letterSpacing: 0.1,
                                                  ),
                                                ),
                                                const Spacer(),
                                                Builder(
                                                  builder: (context) {
                                                    final showTotal = ref.watch(
                                                      appSettingsProvider
                                                          .select(
                                                        (s) => s
                                                            .playerShowTotalDuration,
                                                      ),
                                                    );
                                                    final rightTimeText =
                                                        track.isLive
                                                            ? 'LIVE'
                                                            : (showTotal
                                                                ? _formatElapsed(
                                                                    playback
                                                                        .duration,
                                                                  )
                                                                : _formatRemaining(
                                                                    livePosition,
                                                                    playback
                                                                        .duration,
                                                                  ));
                                                    return Semantics(
                                                      button: !track.isLive,
                                                      label: showTotal
                                                          ? 'Total duration $rightTimeText. Tap for time remaining.'
                                                          : 'Time remaining $rightTimeText. Tap for total duration.',
                                                      child: GestureDetector(
                                                        key: const Key(
                                                          'now_playing_duration_toggle',
                                                        ),
                                                        behavior:
                                                            HitTestBehavior
                                                                .opaque,
                                                        onTap: track.isLive
                                                            ? null
                                                            : () {
                                                                HapticFeedback
                                                                    .selectionClick();
                                                                ref
                                                                    .read(
                                                                      appSettingsProvider
                                                                          .notifier,
                                                                    )
                                                                    .togglePlayerShowTotalDuration();
                                                              },
                                                        child: Padding(
                                                          padding:
                                                              const EdgeInsets
                                                                  .symmetric(
                                                            vertical: 2,
                                                            horizontal: 2,
                                                          ),
                                                          child: Text(
                                                            rightTimeText,
                                                            style:
                                                                SkiftTheme.mono(
                                                              color: timeInk,
                                                              size: 11,
                                                              weight:
                                                                  FontWeight
                                                                      .w500,
                                                              letterSpacing:
                                                                  0.1,
                                                            ),
                                                          ),
                                                        ),
                                                      ),
                                                    );
                                                  },
                                                ),
                                              ],
                                            ),
                                          ],
                                        );
                                      },
                                    )),

                                    const SizedBox(height: 22),

                                    // 5. Spacious Borderless 5-Control Transport Row
                                    //    (Material 3 Expressive pills + morphing Play/Pause in MinX-M3E)
                                    _PlayerReveal(.50, Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.spaceBetween,
                                      children: [
                                        if (tokens.isMinxM3e)
                                          MinxM3eTonalIconButton(
                                            key: const Key(
                                              'now_playing_shuffle_button',
                                            ),
                                            size: 42,
                                            iconSize: 20,
                                            icon: Icons.shuffle_rounded,
                                            active: playback.isShuffled,
                                            fillColor: transportColors?.fill(playback.isShuffled),
                                            iconColor: transportColors?.icon(playback.isShuffled),
                                            borderColor: transportColors?.outline,
                                            accent: accent,
                                            semanticLabel: playback.isShuffled
                                                ? 'Disable shuffle'
                                                : 'Enable shuffle',
                                            onTap: controller.toggleShuffle,
                                          )
                                        else
                                          _TransportFlatButton(
                                            key: const Key(
                                              'now_playing_shuffle_button',
                                            ),
                                            active: playback.isShuffled,
                                            accent: accent,
                                            semanticLabel: playback.isShuffled
                                                ? 'Disable shuffle'
                                                : 'Enable shuffle',
                                            onTap: () {
                                              HapticFeedback.selectionClick();
                                              controller.toggleShuffle();
                                            },
                                            child: _PlayerSvgGlyph(
                                              _PlayerGlyph.shuffle,
                                              size: 20,
                                              color: playback.isShuffled
                                                  ? accent
                                                  : (adaptiveClassicButtons
                                                      ? primaryInk
                                                          .withAlpha(214)
                                                      : (isDark
                                                          ? Colors.white
                                                              .withAlpha(214)
                                                          : primaryInk)),
                                            ),
                                          ),
                                        if (tokens.isMinxM3e)
                                          transportSlot(
                                            2,
                                            MinxM3eExpressiveSkipButton(
                                              key: const Key(
                                                'now_playing_prev_button',
                                              ),
                                              width: 56,
                                              height: expressiveTransport ? 62 : 50,
                                              fillColor: expressiveTransport ? accent.withAlpha(38) : null,
                                              iconColor: expressiveTransport ? primaryInk : null,
                                              borderColor: expressiveTransport ? Colors.transparent : null,
                                              iconSize: 27,
                                              icon: Icons.skip_previous_rounded,
                                              accent: accent,
                                              semanticLabel: 'Previous track',
                                              onTap: () {
                                                HapticFeedback.selectionClick();
                                                controller.skipPrevious();
                                              },
                                            ),
                                          )
                                        else
                                          _TransportFlatButton(
                                            key: const Key(
                                              'now_playing_prev_button',
                                            ),
                                            active: false,
                                            accent: accent,
                                            semanticLabel: 'Previous track',
                                            onTap: () {
                                              HapticFeedback.selectionClick();
                                              controller.skipPrevious();
                                            },
                                            child: _PlayerSvgGlyph(
                                              _PlayerGlyph.skipPreviousSolid,
                                              size: 25,
                                              color: adaptiveClassicButtons
                                                  ? primaryInk
                                                  : (isDark
                                                      ? Colors.white
                                                          .withAlpha(238)
                                                      : primaryInk),
                                            ),
                                          ),
                                        transportSlot(
                                          3,
                                          _NeonMagentaPlayButton(
                                            key: const Key(
                                              'now_playing_play_pause',
                                            ),
                                            isPlaying: playback.isPlaying,
                                            isBuffering: playback.isBuffering,
                                            fillColor: accent,
                                            iconColor: onAccent,
                                            onTap: () {
                                              HapticFeedback.mediumImpact();
                                              controller.togglePlayPause();
                                            },
                                          ),
                                        ),
                                        if (tokens.isMinxM3e)
                                          transportSlot(
                                            2,
                                            MinxM3eExpressiveSkipButton(
                                              key: const Key(
                                                'now_playing_next_button',
                                              ),
                                              width: 56,
                                              height: expressiveTransport ? 62 : 50,
                                              fillColor: expressiveTransport ? accent.withAlpha(38) : null,
                                              iconColor: expressiveTransport ? primaryInk : null,
                                              borderColor: expressiveTransport ? Colors.transparent : null,
                                              iconSize: 27,
                                              icon: Icons.skip_next_rounded,
                                              accent: accent,
                                              semanticLabel: 'Next track',
                                              onTap: () {
                                                HapticFeedback.selectionClick();
                                                controller.skipNext();
                                              },
                                            ),
                                          )
                                        else
                                          _TransportFlatButton(
                                            key: const Key(
                                              'now_playing_next_button',
                                            ),
                                            active: false,
                                            accent: accent,
                                            semanticLabel: 'Next track',
                                            onTap: () {
                                              HapticFeedback.selectionClick();
                                              controller.skipNext();
                                            },
                                            child: _PlayerSvgGlyph(
                                              _PlayerGlyph.skipNextSolid,
                                              size: 25,
                                              color: adaptiveClassicButtons
                                                  ? primaryInk
                                                  : (isDark
                                                      ? Colors.white
                                                          .withAlpha(238)
                                                      : primaryInk),
                                            ),
                                          ),
                                        if (tokens.isMinxM3e)
                                          MinxM3eTonalIconButton(
                                            key: const Key(
                                              'now_playing_repeat_button',
                                            ),
                                            size: 42,
                                            iconSize: 20,
                                            icon: playback.repeatMode ==
                                                    PlaybackRepeatMode.one
                                                ? Icons.repeat_one_rounded
                                                : Icons.repeat_rounded,
                                            active: repeatEnabled,
                                            fillColor: transportColors?.fill(repeatEnabled),
                                            iconColor: transportColors?.icon(repeatEnabled),
                                            borderColor: transportColors?.outline,
                                            accent: accent,
                                            badge: switch (playback.repeatMode) {
                                              PlaybackRepeatMode.off => null,
                                              PlaybackRepeatMode.all => 'ALL',
                                              PlaybackRepeatMode.one => '1',
                                            },
                                            badgeIsOne: playback.repeatMode ==
                                                PlaybackRepeatMode.one,
                                            semanticLabel: switch (
                                                playback.repeatMode) {
                                              PlaybackRepeatMode.off =>
                                                'Repeat off',
                                              PlaybackRepeatMode.all =>
                                                'Repeat all',
                                              PlaybackRepeatMode.one =>
                                                'Repeat one',
                                            },
                                            onTap: controller.cycleRepeatMode,
                                          )
                                        else
                                          _TransportFlatButton(
                                            key: const Key(
                                              'now_playing_repeat_button',
                                            ),
                                            active: playback.repeatMode !=
                                                PlaybackRepeatMode.off,
                                            accent: accent,
                                            badge: switch (playback.repeatMode) {
                                              PlaybackRepeatMode.off => null,
                                              PlaybackRepeatMode.all => 'ALL',
                                              PlaybackRepeatMode.one => '1',
                                            },
                                            badgeIsOne: playback.repeatMode ==
                                                PlaybackRepeatMode.one,
                                            semanticLabel: switch (
                                                playback.repeatMode) {
                                              PlaybackRepeatMode.off =>
                                                'Repeat off',
                                              PlaybackRepeatMode.all =>
                                                'Repeat all',
                                              PlaybackRepeatMode.one =>
                                                'Repeat one',
                                            },
                                            onTap: () {
                                              HapticFeedback.selectionClick();
                                              controller.cycleRepeatMode();
                                            },
                                            child: _PlayerSvgGlyph(
                                              _PlayerGlyph.repeat,
                                              size: 20,
                                              color: playback.repeatMode !=
                                                      PlaybackRepeatMode.off
                                                  ? (playback.repeatMode ==
                                                          PlaybackRepeatMode.one
                                                      ? primaryInk
                                                      : accent)
                                                  : (adaptiveClassicButtons
                                                      ? primaryInk
                                                          .withAlpha(214)
                                                      : (effectiveDark
                                                          ? Colors.white
                                                              .withAlpha(214)
                                                          : primaryInk)),
                                            ),
                                          ),
                                      ],
                                    ), spread: true),
                                    if (!isMixify) ...[
                                      const SizedBox(height: 16),
                                      _PlayerReveal(.55, Center(
                                        child: _ClassicPlayingFromHeader(
                                          key: const Key(
                                            'classic_playing_from_header',
                                          ),
                                          track: track,
                                          primaryInk: primaryInk,
                                          mutedInk: mutedInk,
                                          isMixify: false,
                                          onTap: () => _openDrawer(
                                            _PlayerDrawer.queue,
                                          ),
                                        ),
                                      )),
                                    ],
                                    if (isMixify) ...[
                                      const SizedBox(height: 22),
                                      utilityPillRow,
                                    ],
                                      ],
                                    ),
                                  );

                                  if (isLandscape && isMixify) {
                                    final isTallLandscape = fullH >= 520;
                                    final isCompactLandscape = !isTallLandscape;
                                    final leftFlex = _mixifyLyricsOpen
                                        ? (isWideLandscape ? 42 : 45)
                                        : (isWideLandscape ? 46 : 44);
                                    final rightFlex = 100 - leftFlex;
                                    final outerPadH = isWideLandscape
                                        ? 40.0
                                        : (fullW >= 720 ? 24.0 : 16.0);
                                    final paneGap = isWideLandscape
                                        ? 42.0
                                        : (fullW >= 720 ? 28.0 : 18.0);
                                    final topClearance = fullH < 360
                                        ? 32.0
                                        : (fullH < 480 ? 38.0 : 48.0);
                                    final bottomClearance = math.max(
                                      fullH < 380 ? 6.0 : 12.0,
                                      playerPadding.bottom,
                                    );
                                    final usableH = math.max(
                                      180.0,
                                      fullH - topClearance - bottomClearance,
                                    );
                                    final leftPaneW = math.max(
                                      140.0,
                                      (fullW - outerPadH * 2 - paneGap) *
                                          (leftFlex / 100.0),
                                    );
                                    final stageMaxW = (leftPaneW - 8.0)
                                        .clamp(120.0, 460.0);
                                    final stageMaxH = (usableH - 8.0)
                                        .clamp(120.0, 460.0);
                                    final stageArtSize =
                                        math.min(stageMaxW, stageMaxH);

                                    Widget buildLandscapeMixifyControls({
                                      required bool showMiniArt,
                                      required double availH,
                                    }) {
                                      return ConstrainedBox(
                                        constraints: const BoxConstraints(
                                          maxWidth: 480,
                                        ),
                                        child: LayoutBuilder(
                                          builder: (context, ctrlBox) {
                                            return SingleChildScrollView(
                                              physics:
                                                  const ClampingScrollPhysics(),
                                              child: ConstrainedBox(
                                                constraints: BoxConstraints(
                                                  minHeight: ctrlBox.maxHeight,
                                                ),
                                                child: Center(
                                                  child: MixifyControlsSection(
                                                    track: track,
                                                    fade: mixifyFade,
                                                    animationsEnabled:
                                                        mixifyAnimationsEnabled,
                                                    adaptiveThemeEnabled:
                                                        playerAdaptiveColor,
                                                    atmosphere: atmosphere,
                                                    oldPalette:
                                                        _oldButtonPalette,
                                                    newPalette:
                                                        _newButtonPalette,
                                                    morphProgress:
                                                        _mixifyMorphProgress,
                                                    inkColor: mixifyInkColor,
                                                    playback: playback,
                                                    controller: controller,
                                                    fx: fx,
                                                    positionListenable:
                                                        stagePosition,
                                                    isFav: isFav,
                                                    accent: accent,
                                                    showFormatBadges:
                                                        showFormatBadges,
                                                    lyricsModeActive: false,
                                                    landscape: true,
                                                    compact: isCompactLandscape,
                                                    showMiniArtwork:
                                                        showMiniArt,
                                                    horizontalPadding: 0,
                                                    availableHeight: availH,
                                                    onToggleFavorite:
                                                        toggleFavorite,
                                                    onOpenArtist: () =>
                                                        _openArtistChannel(
                                                      track,
                                                    ),
                                                    onOpenLyrics: () {
                                                      HapticFeedback
                                                          .selectionClick();
                                                      setState(() {
                                                        _mixifyLyricsOpen =
                                                            !_mixifyLyricsOpen;
                                                      });
                                                    },
                                                    onOpenFx: () =>
                                                        _openDrawer(
                                                      _PlayerDrawer.fx,
                                                    ),
                                                    onOpenQueue: () =>
                                                        _openDrawer(
                                                      _PlayerDrawer.queue,
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            );
                                          },
                                        ),
                                      );
                                    }

                                    final coverDoubleTapAction = ref.watch(
                                      appSettingsProvider.select(
                                        (s) => s.playerDoubleTapAction,
                                      ),
                                    );
                                    final coverSwipeToSkip = ref.watch(
                                      appSettingsProvider.select(
                                        (s) => s.playerSwipeArtworkToSkip,
                                      ),
                                    );

                                    Widget buildLandscapeMixifyArtwork(
                                      double artPx,
                                    ) {
                                      return MixifyTrackFade(
                                        trackId: track.id,
                                        fade: mixifyFade,
                                        backdrop: true,
                                        enabled: mixifyAnimationsEnabled,
                                        inkColor: mixifyInkColor,
                                        child: Stack(
                                          alignment: Alignment.center,
                                          children: [
                                            _ClassicCoverStage(
                                              track: track,
                                              size: artPx,
                                              showCoverCard: true,
                                              isDark: true,
                                              onTogglePlayPause:
                                                  controller.togglePlayPause,
                                              onSkipNext: controller.skipNext,
                                              onSkipPrevious:
                                                  controller.skipPrevious,
                                              onDoubleTapFavorite: () =>
                                                  toggleFavorite(
                                                showBurst: true,
                                              ),
                                              doubleTapAction:
                                                  coverDoubleTapAction,
                                              swipeToSkipEnabled:
                                                  coverSwipeToSkip,
                                              onDoubleTapSeek: (isRightHalf) {
                                                if (track.isLive) return;
                                                HapticFeedback.selectionClick();
                                                final step = ref
                                                    .read(appSettingsProvider)
                                                    .seekStepSeconds;
                                                final delta =
                                                    isRightHalf ? step : -step;
                                                _triggerSeekHud(delta);
                                                unawaited(
                                                  controller.seekByDelta(
                                                    Duration(seconds: delta),
                                                  ),
                                                );
                                              },
                                            ),
                                            IgnorePointer(
                                              child: AnimatedOpacity(
                                                duration: const Duration(
                                                  milliseconds: 160,
                                                ),
                                                opacity: _seekHudLabel != null
                                                    ? 1.0
                                                    : 0.0,
                                                child: Container(
                                                  key: const Key(
                                                    'now_playing_seek_hud',
                                                  ),
                                                  padding: const EdgeInsets
                                                      .symmetric(
                                                    horizontal: 14,
                                                    vertical: 8,
                                                  ),
                                                  decoration: BoxDecoration(
                                                    color: Colors.black
                                                        .withAlpha(172),
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                      999,
                                                    ),
                                                    border: Border.all(
                                                      color: accent.withAlpha(
                                                        140,
                                                      ),
                                                      width: 0.9,
                                                    ),
                                                  ),
                                                  child: Text(
                                                    _seekHudLabel ?? '',
                                                    style: SkiftTheme.mono(
                                                      color: Colors.white,
                                                      size: 12,
                                                      weight: FontWeight.w800,
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      );
                                    }

                                    return Padding(
                                      padding: EdgeInsets.fromLTRB(
                                        outerPadH,
                                        topClearance,
                                        outerPadH,
                                        bottomClearance,
                                      ),
                                      child: Row(
                                        key: const Key(
                                          'classic_landscape_layout',
                                        ),
                                        crossAxisAlignment:
                                            CrossAxisAlignment.center,
                                        children: [
                                          Expanded(
                                            key: const Key(
                                              'classic_mixify_landscape_layout',
                                            ),
                                            flex: leftFlex,
                                            child: _mixifyLyricsOpen
                                                ? (isTallLandscape
                                                    ? Column(
                                                        mainAxisAlignment:
                                                            MainAxisAlignment
                                                                .center,
                                                        children: [
                                                          buildLandscapeMixifyArtwork(
                                                            math
                                                                .min(
                                                                  leftPaneW *
                                                                      0.64,
                                                                  usableH *
                                                                      0.40,
                                                                )
                                                                .clamp(
                                                                  110.0,
                                                                  260.0,
                                                                ),
                                                          ),
                                                          const SizedBox(
                                                            height: 18,
                                                          ),
                                                          Flexible(
                                                            child:
                                                                buildLandscapeMixifyControls(
                                                              showMiniArt:
                                                                  false,
                                                              availH: usableH *
                                                                  0.55,
                                                            ),
                                                          ),
                                                        ],
                                                      )
                                                    : Center(
                                                        child:
                                                            buildLandscapeMixifyControls(
                                                          showMiniArt:
                                                              fullH >= 340,
                                                          availH: usableH,
                                                        ),
                                                      ))
                                                : Center(
                                                    child: isVideoStageActive
                                                        ? SizedBox(
                                                            width: stageMaxW,
                                                            height: stageMaxH,
                                                            child: Center(
                                                              child:
                                                                  buildVideoStage(
                                                                Size(
                                                                  stageMaxW,
                                                                  stageMaxH,
                                                                ),
                                                              ),
                                                            ),
                                                          )
                                                        : buildLandscapeMixifyArtwork(
                                                            stageArtSize,
                                                          ),
                                                  ),
                                          ),
                                          SizedBox(width: paneGap),
                                          Expanded(
                                            flex: rightFlex,
                                            child: AnimatedSwitcher(
                                              duration: const Duration(
                                                milliseconds: 280,
                                              ),
                                              switchInCurve:
                                                  Curves.easeOutCubic,
                                              switchOutCurve:
                                                  Curves.easeInCubic,
                                              child: _mixifyLyricsOpen
                                                  ? MixifyAppleLyricsStage(
                                                      key: const ValueKey(
                                                        'mixify_landscape_lyrics_mode',
                                                      ),
                                                      track: track,
                                                      fade: mixifyFade,
                                                      adaptiveThemeEnabled:
                                                          playerAdaptiveColor,
                                                      atmosphere: atmosphere,
                                                      oldPalette:
                                                          _oldButtonPalette,
                                                      newPalette:
                                                          _newButtonPalette,
                                                      morphProgress:
                                                          _mixifyMorphProgress,
                                                      inkColor: mixifyInkColor,
                                                      positionListenable:
                                                          stagePosition,
                                                      showHeader: false,
                                                      compact:
                                                          isCompactLandscape,
                                                      onSeek: controller.seek,
                                                      onOpenMore: () =>
                                                          _openDrawer(
                                                        _PlayerDrawer.more,
                                                      ),
                                                      onOpenArtist: () =>
                                                          _openArtistChannel(
                                                        track,
                                                      ),
                                                    )
                                                  : Center(
                                                      key: const ValueKey(
                                                        'mixify_landscape_controls_mode',
                                                      ),
                                                      child:
                                                          buildLandscapeMixifyControls(
                                                        showMiniArt: false,
                                                        availH: usableH,
                                                      ),
                                                    ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    );
                                  }

                                  if (isLandscape) {
                                    final leftFlex =
                                        isWideLandscape ? 46 : 44;
                                    final rightFlex = 100 - leftFlex;
                                    final outerPadH =
                                        isWideLandscape ? 28.0 : 14.0;
                                    final paneGap =
                                        isWideLandscape ? 24.0 : 12.0;
                                    final leftPaneW =
                                        (fullW - outerPadH * 2 - paneGap) *
                                            (leftFlex / 100.0);
                                    final stageMaxW =
                                        (leftPaneW - 12.0).clamp(120.0, 420.0);
                                    final stageMaxH =
                                        (fullH - 12.0).clamp(120.0, 420.0);
                                    final stageArtSize =
                                        math.min(stageMaxW, stageMaxH);

                                    return Padding(
                                      padding: EdgeInsets.symmetric(
                                        horizontal: outerPadH,
                                      ),
                                      child: Row(
                                        key: const Key(
                                          'classic_landscape_layout',
                                        ),
                                        crossAxisAlignment:
                                            CrossAxisAlignment.center,
                                        children: [
                                          Expanded(
                                            flex: leftFlex,
                                            child: Center(
                                              child: SizedBox(
                                                width: stageMaxW,
                                                height: stageMaxH,
                                                child: Center(
                                                  child: buildStageWidget(
                                                    stageMaxW: stageMaxW,
                                                    stageMaxH: stageMaxH,
                                                    stageArtSize: stageArtSize,
                                                    horizontalPad: 6,
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ),
                                          SizedBox(width: paneGap),
                                          Expanded(
                                            flex: rightFlex,
                                            child: Center(
                                              child: ConstrainedBox(
                                                constraints:
                                                    const BoxConstraints(
                                                  maxWidth: 520,
                                                ),
                                                child: LayoutBuilder(
                                                  builder: (context, rightBox) {
                                                    return SingleChildScrollView(
                                                      physics:
                                                          const ClampingScrollPhysics(),
                                                      child: ConstrainedBox(
                                                        constraints:
                                                            BoxConstraints(
                                                          minHeight:
                                                              rightBox.maxHeight,
                                                        ),
                                                        child: Center(
                                                          child: controlsSection,
                                                        ),
                                                      ),
                                                    );
                                                  },
                                                ),
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    );
                                  }

                                  if (fullH < controlsReserve + 140) {
                                    return SingleChildScrollView(
                                      physics: const ClampingScrollPhysics(),
                                      child: Column(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          const SizedBox(height: 8),
                                          SizedBox(
                                            width: fullW,
                                            height: maxH,
                                            child: Center(
                                              child: buildStageWidget(
                                                stageMaxW: fullW,
                                                stageMaxH: maxH,
                                                stageArtSize: artSize,
                                                horizontalPad: 20,
                                              ),
                                            ),
                                          ),
                                          controlsSection,
                                          const SizedBox(height: 12),
                                        ],
                                      ),
                                    );
                                  }

                                  if (isMixify) {
                                    return Column(
                                      children: [
                                        Expanded(
                                          child: AnimatedSwitcher(
                                            duration: const Duration(
                                              milliseconds: 300,
                                            ),
                                            switchInCurve: Curves.easeOutCubic,
                                            switchOutCurve: Curves.easeInCubic,
                                            child: _mixifyLyricsOpen
                                                ? MixifyAppleLyricsStage(
                                                    key: const ValueKey(
                                                      'mixify_lyrics_mode',
                                                    ),
                                                    track: track,
                                                    fade: mixifyFade,
                                                    adaptiveThemeEnabled:
                                                        playerAdaptiveColor,
                                                    atmosphere: atmosphere,
                                                    oldPalette:
                                                        _oldButtonPalette,
                                                    newPalette:
                                                        _newButtonPalette,
                                                    morphProgress:
                                                        _mixifyMorphProgress,
                                                    inkColor: mixifyInkColor,
                                                    positionListenable:
                                                        stagePosition,
                                                    onSeek: controller.seek,
                                                    onOpenMore: () =>
                                                        _openDrawer(
                                                      _PlayerDrawer.more,
                                                    ),
                                                    onOpenArtist: () =>
                                                        _openArtistChannel(
                                                      track,
                                                    ),
                                                  )
                                                : isVideoStageActive
                                                    ? _MixifyVideoSlot(
                                                        key: const ValueKey(
                                                          'mixify_video_mode',
                                                        ),
                                                        padding: playerPadding,
                                                        builder: buildVideoStage,
                                                      )
                                                    : Center(
                                                        key: const ValueKey(
                                                          'mixify_cover_mode',
                                                        ),
                                                        child: buildStageWidget(
                                                          stageMaxW: fullW,
                                                          stageMaxH: maxH,
                                                          stageArtSize: artSize,
                                                          horizontalPad: 20,
                                                        ),
                                                      ),
                                          ),
                                        ),
                                        MixifyControlsSection(
                                          track: track,
                                          fade: mixifyFade,
                                          animationsEnabled:
                                              mixifyAnimationsEnabled,
                                          adaptiveThemeEnabled:
                                              playerAdaptiveColor,
                                          atmosphere: atmosphere,
                                          oldPalette: _oldButtonPalette,
                                          newPalette: _newButtonPalette,
                                          morphProgress: _mixifyMorphProgress,
                                          inkColor: mixifyInkColor,
                                          playback: playback,
                                          controller: controller,
                                          fx: fx,
                                          positionListenable: stagePosition,
                                          isFav: isFav,
                                          accent: accent,
                                          showFormatBadges: showFormatBadges,
                                          lyricsModeActive: _mixifyLyricsOpen,
                                          onToggleFavorite: toggleFavorite,
                                          onOpenArtist: () =>
                                              _openArtistChannel(track),
                                          onOpenLyrics: () {
                                            HapticFeedback.selectionClick();
                                            setState(() {
                                              _mixifyLyricsOpen =
                                                  !_mixifyLyricsOpen;
                                            });
                                          },
                                          onOpenFx: () =>
                                              _openDrawer(_PlayerDrawer.fx),
                                          onOpenQueue: () =>
                                              _openDrawer(_PlayerDrawer.queue),
                                        ),
                                        const SafeArea(
                                          top: false,
                                          child: SizedBox(height: 14),
                                        ),
                                      ],
                                    );
                                  }

                                  return Column(
                                    children: [
                                      const Spacer(flex: 2),
                                      // 1. Fixed-height stage slot so switching between
                                      //    Music, Video, and NCS never shifts lower controls.
                                      SizedBox(
                                        width: fullW,
                                        height: maxH,
                                        child: Center(
                                          child: buildStageWidget(
                                            stageMaxW: fullW,
                                            stageMaxH: maxH,
                                            stageArtSize: artSize,
                                            horizontalPad: 20,
                                          ),
                                        ),
                                      ),
                                      controlsSection,
                                      const Spacer(flex: 4),
                                    ],
                                  );
                                },
                              ),
                            ),

                            if (!isMixify)
                              // 6. Naked Bottom Pull-Up Handle: LYRICS + 134x4.5px pill line
                              _PlayerReveal(.57, SafeArea(
                                top: false,
                                child: Builder(
                                  builder: (context) {
                                    final sz = MediaQuery.sizeOf(context);
                                    final compactHandle = sz.width > sz.height;
                                    return GestureDetector(
                                      key: const Key(
                                        'now_playing_lyrics_handle',
                                      ),
                                      behavior: HitTestBehavior.opaque,
                                      onTap: () =>
                                          _openDrawer(_PlayerDrawer.lyrics),
                                      onVerticalDragEnd: (d) {
                                        if ((d.primaryVelocity ?? 0) < -180) {
                                          _openDrawer(_PlayerDrawer.lyrics);
                                        }
                                      },
                                      child: SizedBox(
                                        width: double.infinity,
                                        height: compactHandle ? 26 : 44,
                                        child: Column(
                                          mainAxisAlignment:
                                              MainAxisAlignment.end,
                                          children: [
                                            if (!compactHandle) ...[
                                              Text(
                                                'LYRICS',
                                                style: context.text.bodySmall
                                                    ?.copyWith(
                                                  fontSize: 10.5,
                                                  fontWeight: FontWeight.w600,
                                                  letterSpacing: 1.7,
                                                  height: 1.0,
                                                  color: adaptiveClassicButtons
                                                      ? primaryInk
                                                          .withAlpha(182)
                                                      : (isDark
                                                          ? Colors.white
                                                              .withAlpha(148)
                                                          : mutedInk),
                                                ),
                                              ),
                                              const SizedBox(height: 7),
                                            ],
                                            Container(
                                              width: 134,
                                              height: 4.5,
                                              decoration: BoxDecoration(
                                                color: adaptiveClassicButtons
                                                    ? accent.withAlpha(224)
                                                    : (isDark
                                                        ? Colors.white
                                                            .withAlpha(220)
                                                        : primaryInk
                                                            .withAlpha(140)),
                                                borderRadius:
                                                    BorderRadius.circular(999),
                                              ),
                                            ),
                                            SizedBox(
                                              height: compactHandle ? 6 : 8,
                                            ),
                                          ],
                                        ),
                                      ),
                                    );
                                  },
                                ),
                              )),
                              ],
                            ),
                            // Minimal top-right horizontal row of naked icons (Style · Appearance · More)
                            // Hidden in portrait Mixify Lyrics mode (which has its own compact Apple Music header).
                            if (!(isMixify &&
                                _mixifyLyricsOpen &&
                                !(MediaQuery.sizeOf(context).width >
                                        MediaQuery.sizeOf(context).height &&
                                    MediaQuery.sizeOf(context).width >= 560)))
                              Positioned(
                              top: 8,
                              right: 12,
                              child: _PlayerReveal(.57, ListenableBuilder(
                                listenable: _mixifyMorphProgress,
                                builder: (_, __) {
                                  final livePal = (isMixify &&
                                          adaptiveClassicButtons)
                                      ? CoverButtonPalette.lerp(
                                          _oldButtonPalette,
                                          _newButtonPalette,
                                          _mixifyMorphProgress.value,
                                        )
                                      : null;
                                  final liveAccent =
                                      livePal?.accent ?? accent;
                                  final liveTopIcon = livePal != null
                                      ? livePal.ink.withAlpha(236)
                                      : topBarIconColor;
                                  return Row(
                                key: const Key('classic_right_sidebar'),
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  _CircleMiniPill(
                                    key: const Key('now_playing_style_pill'),
                                    size: 32,
                                    bg: Colors.transparent,
                                    border: Colors.transparent,
                                    semanticLabel: 'Style',
                                    onTap: () =>
                                        _openDrawer(_PlayerDrawer.style),
                                    child: Icon(
                                      Icons.dashboard_customize_rounded,
                                      size: 18,
                                      color: (_drawer == _PlayerDrawer.style ||
                                              classicStyle !=
                                                  ClassicPlayerStyle
                                                      .defaultStyle)
                                          ? liveAccent
                                          : liveTopIcon,
                                      shadows: isMixify
                                          ? const [
                                              Shadow(
                                                color: Color(0x88000000),
                                                blurRadius: 8,
                                                offset: Offset(0, 1),
                                              ),
                                            ]
                                          : null,
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                  _CircleMiniPill(
                                    key: const Key(
                                      'classic_player_appearance_button',
                                    ),
                                    size: 32,
                                    bg: Colors.transparent,
                                    border: Colors.transparent,
                                    semanticLabel: 'Player appearance',
                                    onTap: () =>
                                        _openDrawer(_PlayerDrawer.appearance),
                                    child: Icon(
                                      Icons.style_rounded,
                                      size: 18.5,
                                      color: liveTopIcon,
                                      shadows: isMixify
                                          ? const [
                                              Shadow(
                                                color: Color(0x88000000),
                                                blurRadius: 8,
                                                offset: Offset(0, 1),
                                              ),
                                            ]
                                          : null,
                                    ),
                                  ),
                                  const SizedBox(width: 2),
                                  _CircleMiniPill(
                                    key: const Key('now_playing_more_button'),
                                    size: 32,
                                    bg: Colors.transparent,
                                    border: Colors.transparent,
                                    semanticLabel: 'Track options',
                                    onTap: () =>
                                        _openDrawer(_PlayerDrawer.more),
                                    child: _PlayerSvgGlyph(
                                      _PlayerGlyph.moreVertical,
                                      size: 18,
                                      color: liveTopIcon,
                                    ),
                                  ),
                                ],
                              );
                                },
                              )),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
    );
  }
}

class _InlineLyricsPill extends StatelessWidget {
  const _InlineLyricsPill({
    required this.bg,
    required this.border,
    required this.accent,
    required this.textColor,
    required this.onTap,
    super.key,
  });

  final Color bg;
  final Color border;
  final Color accent;
  final Color textColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        height: 30,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: border, width: 1),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _PlayerSvgGlyph(
              _PlayerGlyph.microphone,
              size: 13,
              color: accent,
            ),
            const SizedBox(width: 6),
            Text(
              'Lyrics',
              style: context.text.bodySmall?.copyWith(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.1,
                color: textColor,
                height: 1.0,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SleepPillTrigger extends StatelessWidget {
  const _SleepPillTrigger({
    required this.active,
    required this.label,
    required this.bg,
    required this.border,
    required this.iconColor,
    required this.onTap,
    super.key,
  });

  final bool active;
  final String label;
  final Color bg;
  final Color border;
  final Color iconColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: active ? 'Sleep timer $label' : 'Sleep Timer',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          height: 30,
          constraints: const BoxConstraints(minWidth: 30),
          padding: EdgeInsets.symmetric(horizontal: active ? 9 : 0),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: border, width: 1),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _PlayerSvgGlyph(
                _PlayerGlyph.moon,
                size: 13.5,
                color: iconColor,
              ),
              if (active) ...[
                const SizedBox(width: 5),
                Text(
                  label,
                  style: SkiftTheme.mono(
                    color: iconColor,
                    size: 10,
                    weight: FontWeight.w700,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _AppleLosslessBadge extends StatelessWidget {
  const _AppleLosslessBadge({
    required this.isHiRes,
    required this.isDark,
    required this.onTap,
    super.key,
  });

  final bool isHiRes;
  final bool isDark;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final tint = isDark ? Colors.white.withAlpha(195) : tokens.ink.withAlpha(200);

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 3),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            buildInlineOrAssetSvg(
              'assets/icons/apple_lossless.svg',
              size: 19,
              colorFilter: ColorFilter.mode(tint, BlendMode.srcIn),
            ),
            const SizedBox(width: 5.5),
            Text(
              isHiRes ? 'Hi-Res Lossless' : 'Lossless',
              style: context.text.labelSmall?.copyWith(
                fontSize: 11.2,
                fontWeight: FontWeight.w600,
                letterSpacing: -0.15,
                color: tint,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _QualityPillTrigger extends StatelessWidget {
  const _QualityPillTrigger({
    required this.label,
    required this.isHiRes,
    required this.isLossless,
    required this.isHq320,
    required this.isSwitching,
    required this.bg,
    required this.elevatedBg,
    required this.border,
    required this.accent,
    required this.isDark,
    required this.onTap,
    super.key,
  });

  final String label;
  final bool isHiRes;
  final bool isLossless;
  final bool isHq320;
  final bool isSwitching;
  final Color bg;
  final Color elevatedBg;
  final Color border;
  final Color accent;
  final bool isDark;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    if (tokens.isMinxM3e) {
      final highlighted = isHiRes || isLossless || isHq320;
      final tint = isHiRes
          ? tokens.sunnyYellow
          : isLossless
              ? MinxPalette.expressivePrimary(context)
              : isHq320
                  ? SkiftPalette.iceCyan
                  : MinxPalette.label(context);
      return MinxM3eExpressivePill(
        label: label,
        active: highlighted,
        accent: highlighted ? tint : null,
        height: 30,
        horizontalPadding: 11,
        fontSize: 10.2,
        semanticLabel: 'Audio quality $label',
        leading: isSwitching
            ? SizedBox(
                width: 11,
                height: 11,
                child: CircularProgressIndicator(
                  strokeWidth: 1.6,
                  color: tint,
                ),
              )
            : Icon(
                isHiRes || isLossless
                    ? Icons.high_quality_rounded
                    : Icons.graphic_eq_rounded,
                size: 14,
                color: highlighted
                    ? tint
                    : MinxM3ePlayerPalette.tonalButtonIcon(
                        context,
                        active: false,
                      ),
              ),
        onTap: onTap,
      );
    }

    final highlighted = isHiRes || isLossless || isHq320;
    final tint = isHiRes
        ? tokens.sunnyYellow
        : isLossless
            ? SkiftPalette.wordmarkLilac
            : isHq320
                ? SkiftPalette.iceCyan
                : (isDark ? Colors.white.withAlpha(210) : tokens.ink);

    return Semantics(
      button: true,
      label: 'Audio quality $label',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          height: 28,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: highlighted
                ? (isDark ? elevatedBg : tint.withAlpha(26))
                : bg,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: highlighted ? tint.withAlpha(isDark ? 125 : 165) : border,
              width: 1,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (isSwitching)
                SizedBox(
                  width: 11,
                  height: 11,
                  child: CircularProgressIndicator(
                    strokeWidth: 1.6,
                    color: tint,
                  ),
                )
              else
                buildInlineOrAssetSvg(
                  'assets/icons/jigg_quality.svg',
                  size: 13,
                  colorFilter: ColorFilter.mode(
                    highlighted ? tint : tint.withAlpha(185),
                    BlendMode.srcIn,
                  ),
                ),
              const SizedBox(width: 5),
              Text(
                label,
                style: SkiftTheme.mono(
                  color: tint,
                  size: 9.8,
                  weight: FontWeight.w800,
                  letterSpacing: 0.3,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CircleMiniPill extends StatelessWidget {
  const _CircleMiniPill({
    required this.size,
    required this.bg,
    required this.border,
    required this.semanticLabel,
    required this.onTap,
    required this.child,
    super.key,
    this.badgeCount,
    this.badgeBg,
    this.badgeInk,
  });

  final double size;
  final Color bg;
  final Color border;
  final String semanticLabel;
  final VoidCallback onTap;
  final Widget child;
  final int? badgeCount;
  final Color? badgeBg;
  final Color? badgeInk;

  @override
  Widget build(BuildContext context) {
    if (context.tokens.isMinxM3e) {
      final box = size + 4;
      final radius = BorderRadius.circular(box * 0.42);
      return RepaintBoundary(
        child: MinxM3eSpringTap(
          semanticLabel: semanticLabel,
          onTap: onTap,
          child: Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.center,
            children: [
              AnimatedContainer(
                duration: MinxM3ePlayerMotion.fast,
                curve: MinxM3ePlayerMotion.emphasizedDecelerate,
                width: box,
                height: box,
                decoration: BoxDecoration(
                  color: bg,
                  borderRadius: radius,
                  border: Border.all(color: border, width: 0.85),
                ),
                child: Center(child: child),
              ),
            if (badgeCount != null)
              Positioned(
                top: -4,
                right: -4,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 4.5,
                    vertical: 1.5,
                  ),
                  decoration: BoxDecoration(
                    color: badgeBg ?? MinxPalette.monoPillBg(context),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    badgeCount! > 99 ? '99+' : '$badgeCount',
                    style: SkiftTheme.mono(
                      color: badgeInk ?? MinxPalette.monoPillFg(context),
                      size: 8,
                      weight: FontWeight.w800,
                      letterSpacing: 0,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Semantics(
      button: true,
      label: semanticLabel,
      child: JiggTapRegion(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.center,
            children: [
              Container(
                width: size,
                height: size,
                decoration: BoxDecoration(
                  color: bg,
                  shape: BoxShape.circle,
                  border: Border.all(color: border, width: 1),
                ),
                child: Center(
                  child: JiggAnimatedChild(
                    motion: JiggMotion.elasticPop,
                    child: child,
                  ),
                ),
              ),
            if (badgeCount != null)
              Positioned(
                top: -4,
                right: -4,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 4,
                    vertical: 1.5,
                  ),
                  decoration: BoxDecoration(
                    color: badgeBg ?? SkiftPalette.neonMagenta,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    badgeCount! > 99 ? '99+' : '$badgeCount',
                    style: SkiftTheme.mono(
                      color: badgeInk ?? SkiftPalette.deepPlumInk,
                      size: 8,
                      weight: FontWeight.w800,
                      letterSpacing: 0,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
      ),
    );
  }
}

/// Naked minimal heart button (38x38, zero border/box, crisp outline or `#ED45FA` fill).
class _NakedHeartButton extends StatefulWidget {
  const _NakedHeartButton({
    required this.isLiked,
    required this.accent,
    required this.idleColor,
    required this.onTap,
    super.key,
  });

  final bool isLiked;
  final Color accent;
  final Color idleColor;
  final VoidCallback onTap;

  @override
  State<_NakedHeartButton> createState() => _NakedHeartButtonState();
}

class _NakedHeartButtonState extends State<_NakedHeartButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: widget.isLiked ? 'Unlike song' : 'Like song',
      child: JiggTapRegion(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (_) => setState(() => _pressed = true),
          onTapUp: (_) => setState(() => _pressed = false),
          onTapCancel: () => setState(() => _pressed = false),
          onTap: widget.onTap,
          child: AnimatedScale(
            duration: const Duration(milliseconds: 140),
            curve: Curves.easeOutCubic,
            scale: _pressed ? 0.86 : 1.0,
            child: SizedBox(
              width: 38,
              height: 38,
              child: Center(
                child: SuperHeartJigg(
                  isLiked: widget.isLiked,
                  burstColor: widget.accent,
                  child: _PlayerSvgGlyph(
                    widget.isLiked
                        ? _PlayerGlyph.heartFilled
                        : _PlayerGlyph.heartOutline,
                    size: 21,
                    color: widget.isLiked ? widget.accent : widget.idleColor,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Smooth wavy precision horizontal scrubber for the Classic player:
/// draws a flowing luminous sinusoidal wave across the played portion (driven
/// directly by the live audio playback clock with zero extra tickers) and a
/// quiet straight rail across the unplayed remainder.
class _PrecisionThinScrubber extends StatefulWidget {
  const _PrecisionThinScrubber({
    required this.progress,
    required this.positionMs,
    required this.isPlaying,
    required this.isLive,
    required this.activeColor,
    required this.trackColor,
    required this.thumbColor,
    required this.onSeekFraction,
    super.key,
  });

  final double progress;
  final int positionMs;
  final bool isPlaying;
  final bool isLive;
  final Color activeColor;
  final Color trackColor;
  final Color thumbColor;
  final ValueChanged<double> onSeekFraction;

  @override
  State<_PrecisionThinScrubber> createState() => _PrecisionThinScrubberState();
}

class _PrecisionThinScrubberState extends State<_PrecisionThinScrubber>
    with TickerProviderStateMixin {
  double? _dragFraction;
  late final AnimationController _waveCtrl;
  late final AnimationController _ampCtrl;
  final ValueNotifier<double> _throttledWaveNotifier = ValueNotifier<double>(0);
  late final Animation<double> _throttledWaveAnim =
      Animation<double>.fromValueListenable(_throttledWaveNotifier);
  late final Listenable _repaintListenable;
  int _lastWaveEmitUs = 0;

  @override
  void initState() {
    super.initState();
    _waveCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1600),
    )..addListener(_onWaveTick);
    _ampCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 240),
      value: widget.isPlaying && !widget.isLive ? 1.0 : 0.0,
    );
    _repaintListenable = Listenable.merge([_throttledWaveNotifier, _ampCtrl]);
    _syncWaveAnim();
  }

  void _onWaveTick() {
    final nowUs = DateTime.now().microsecondsSinceEpoch;
    if (nowUs - _lastWaveEmitUs < 41000) return; // ~24fps cap
    _lastWaveEmitUs = nowUs;
    _throttledWaveNotifier.value = _waveCtrl.value;
  }

  void _syncWaveAnim() {
    final shouldFlow = widget.isPlaying && !widget.isLive;
    if (shouldFlow) {
      if (!_waveCtrl.isAnimating) {
        _waveCtrl.repeat();
      }
      _ampCtrl.animateTo(
        _dragFraction != null ? 0.55 : 1.0,
        curve: Curves.easeOutCubic,
      );
    } else {
      if (_waveCtrl.isAnimating) {
        _waveCtrl.stop(canceled: false);
      }
      _ampCtrl.animateTo(
        widget.isLive ? 0.0 : 0.0,
        curve: Curves.easeOutCubic,
      );
    }
  }

  @override
  void didUpdateWidget(covariant _PrecisionThinScrubber oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isPlaying != widget.isPlaying ||
        oldWidget.isLive != widget.isLive) {
      _syncWaveAnim();
    }
  }

  @override
  void dispose() {
    _waveCtrl.removeListener(_onWaveTick);
    _waveCtrl.dispose();
    _ampCtrl.dispose();
    _throttledWaveNotifier.dispose();
    super.dispose();
  }

  void _update(Offset pos, double width) {
    if (widget.isLive || width <= 0) return;
    setState(() => _dragFraction = (pos.dx / width).clamp(0.0, 1.0));
  }

  @override
  Widget build(BuildContext context) {
    final pct =
        widget.isLive ? 1.0 : (_dragFraction ?? widget.progress).clamp(0.0, 1.0);
    final isDragging = _dragFraction != null && !widget.isLive;

    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (d) {
            if (widget.isLive || width <= 0) return;
            HapticFeedback.selectionClick();
            widget.onSeekFraction((d.localPosition.dx / width).clamp(0.0, 1.0));
          },
          onHorizontalDragStart: (d) {
            if (widget.isLive) return;
            HapticFeedback.selectionClick();
            _update(d.localPosition, width);
            _syncWaveAnim();
          },
          onHorizontalDragUpdate: (d) => _update(d.localPosition, width),
          onHorizontalDragEnd: (_) {
            final target = _dragFraction;
            setState(() => _dragFraction = null);
            _syncWaveAnim();
            if (target != null && !widget.isLive) {
              widget.onSeekFraction(target);
            }
          },
          onHorizontalDragCancel: () {
            setState(() => _dragFraction = null);
            _syncWaveAnim();
          },
          child: RepaintBoundary(
            child: SizedBox(
              height: 24,
              width: double.infinity,
              child: CustomPaint(
                isComplex: false,
                willChange: widget.isPlaying && !widget.isLive,
                painter: _ThinScrubberPainter(
                  progress: pct,
                  waveAnimation: _throttledWaveAnim,
                  amplitudeAnimation: _ampCtrl,
                  repaintListenable: _repaintListenable,
                  activeColor: widget.activeColor,
                  trackColor: widget.trackColor,
                  thumbColor: widget.thumbColor,
                  isDragging: isDragging,
                  isLive: widget.isLive,
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _ThinScrubberPainter extends CustomPainter {
  _ThinScrubberPainter({
    required this.progress,
    required this.waveAnimation,
    required this.amplitudeAnimation,
    required Listenable repaintListenable,
    required this.activeColor,
    required this.trackColor,
    required this.thumbColor,
    required this.isDragging,
    required this.isLive,
  }) : super(repaint: repaintListenable);

  final double progress;
  final Animation<double> waveAnimation;
  final Animation<double> amplitudeAnimation;
  final Color activeColor;
  final Color trackColor;
  final Color thumbColor;
  final bool isDragging;
  final bool isLive;

  final Path _wavePath = Path();
  final Paint _railPaint = Paint()..style = PaintingStyle.fill;
  final Paint _glowStrokePaint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 6.2
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;
  final Paint _coreStrokePaint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 2.6
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;
  final Paint _thumbFillPaint = Paint()..style = PaintingStyle.fill;
  final Paint _thumbRingPaint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.6;
  final Paint _haloPaint = Paint()..style = PaintingStyle.fill;

  @override
  void paint(Canvas canvas, Size size) {
    const inactiveTrackH = 2.8;
    final cy = size.height / 2;
    final thumbRadius = isDragging ? 7.0 : 5.5;
    final padX = isLive ? 2.0 : thumbRadius;
    final usableW = math.max(1.0, size.width - padX * 2);
    final fillX = padX + usableW * progress;
    final endX = padX + usableW;

    // Quiet straight rail for the unplayed remainder right of the thumb
    if (fillX < endX - 1.0) {
      _railPaint.color = trackColor;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTRB(
            fillX,
            cy - inactiveTrackH / 2,
            endX,
            cy + inactiveTrackH / 2,
          ),
          const Radius.circular(999),
        ),
        _railPaint,
      );
    }

    // Silky 60/120Hz GPU-driven sinusoidal wave across the played portion
    final activeLen = fillX - padX;
    if (activeLen > 1.0) {
      const wavelength = 40.0;
      const k = (math.pi * 2.0) / wavelength;
      final phase = waveAnimation.value * math.pi * 2.0;
      final ampT = amplitudeAnimation.value;
      final baseAmp = 1.15 + (2.25 * ampT);
      final taperSpan = math.min(16.0, activeLen * 0.45);

      _wavePath.reset();
      const stepPx = 3.0;
      var x = padX;
      var started = false;
      while (true) {
        final clampedX = x > fillX ? fillX : x;
        final distStart = clampedX - padX;
        final distEnd = fillX - clampedX;
        final edgeDist = math.min(distStart, distEnd);
        final env = taperSpan > 0.01
            ? (edgeDist / taperSpan).clamp(0.0, 1.0)
            : 1.0;
        final smoothEnv = env * env * (3.0 - 2.0 * env);
        final y = cy + math.sin((distStart * k) - phase) * baseAmp * smoothEnv;

        if (!started) {
          _wavePath.moveTo(clampedX, y);
          started = true;
        } else {
          _wavePath.lineTo(clampedX, y);
        }

        if (clampedX >= fillX) break;
        x += stepPx;
      }

      // Soft luminous under-stroke (pure GPU stroke, zero offscreen MaskFilter.blur)
      _glowStrokePaint.color = activeColor.withAlpha(42);
      canvas.drawPath(_wavePath, _glowStrokePaint);
      // Crisp primary wave stroke
      _coreStrokePaint.color = activeColor;
      canvas.drawPath(_wavePath, _coreStrokePaint);
    }

    if (!isLive) {
      final cx = fillX.clamp(thumbRadius, size.width - thumbRadius);
      final haloR = thumbRadius + 5.0;
      _haloPaint.color = activeColor.withAlpha(isDragging ? 72 : 42);
      canvas.drawCircle(Offset(cx, cy), haloR * 0.72, _haloPaint);
      _haloPaint.color = activeColor.withAlpha(isDragging ? 30 : 16);
      canvas.drawCircle(Offset(cx, cy), haloR, _haloPaint);
      _thumbFillPaint.color = thumbColor;
      canvas.drawCircle(Offset(cx, cy), thumbRadius, _thumbFillPaint);
      _thumbRingPaint.color = activeColor;
      canvas.drawCircle(Offset(cx, cy), thumbRadius - 0.8, _thumbRingPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _ThinScrubberPainter old) {
    return old.progress != progress ||
        old.waveAnimation != waveAnimation ||
        old.amplitudeAnimation != amplitudeAnimation ||
        old.activeColor != activeColor ||
        old.trackColor != trackColor ||
        old.thumbColor != thumbColor ||
        old.isDragging != isDragging ||
        old.isLive != isLive;
  }
}

class _TransportFlatButton extends StatefulWidget {
  const _TransportFlatButton({
    required this.active,
    required this.accent,
    required this.semanticLabel,
    required this.onTap,
    required this.child,
    super.key,
    this.badge,
    this.badgeIsOne = false,
  });

  final bool active;
  final Color accent;
  final String semanticLabel;
  final VoidCallback onTap;
  final Widget child;
  final String? badge;
  final bool badgeIsOne;

  @override
  State<_TransportFlatButton> createState() => _TransportFlatButtonState();
}

class _TransportFlatButtonState extends State<_TransportFlatButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final showBox = widget.active && widget.badge == null;
    final motion = widget.badge != null
        ? JiggMotion.fullSpin
        : (widget.semanticLabel.toLowerCase().contains('shuffle')
            ? JiggMotion.spinSpring
            : JiggMotion.elasticPop);
    return Semantics(
      button: true,
      label: widget.semanticLabel,
      child: JiggTapRegion(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (_) => setState(() => _pressed = true),
          onTapUp: (_) => setState(() => _pressed = false),
          onTapCancel: () => setState(() => _pressed = false),
          onTap: widget.onTap,
          child: AnimatedScale(
            duration: const Duration(milliseconds: 120),
            scale: _pressed ? 0.88 : 1.0,
            child: SizedBox(
              width: 44,
              height: 44,
              child: Stack(
                clipBehavior: Clip.none,
                alignment: Alignment.center,
                children: [
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 150),
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: showBox
                          ? (isDark
                              ? Colors.white.withAlpha(20)
                              : Colors.black.withAlpha(14))
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: showBox
                            ? (isDark
                                ? Colors.white.withAlpha(32)
                                : Colors.black.withAlpha(28))
                            : Colors.transparent,
                      ),
                    ),
                    child: Center(
                      child: JiggAnimatedChild(
                        motion: motion,
                        child: widget.child,
                      ),
                    ),
                  ),
                Positioned(
                  top: 4,
                  right: 0,
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 160),
                    switchInCurve: Curves.easeOutBack,
                    switchOutCurve: Curves.easeIn,
                    transitionBuilder: (child, anim) => FadeTransition(
                      opacity: anim,
                      child: ScaleTransition(scale: anim, child: child),
                    ),
                    child: widget.badge == null
                        ? const SizedBox.shrink(
                            key: ValueKey('flat_badge_none'),
                          )
                        : Container(
                            key: ValueKey('flat_badge_${widget.badge}'),
                            constraints: BoxConstraints(
                              minWidth: widget.badgeIsOne ? 14 : 21,
                              minHeight: 13,
                            ),
                            padding: EdgeInsets.symmetric(
                              horizontal: widget.badgeIsOne ? 3.8 : 3.5,
                              vertical: 1.0,
                            ),
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: widget.badgeIsOne
                                  ? (isDark
                                      ? const Color(0xFFFFE5BC)
                                      : SkiftPalette.deepPlumInk)
                                  : widget.accent,
                              borderRadius: BorderRadius.circular(
                                widget.badgeIsOne ? 999 : 4.5,
                              ),
                              border: widget.badgeIsOne && isDark
                                  ? Border.all(
                                      color: Colors.white.withAlpha(215),
                                      width: 0.6,
                                    )
                                  : null,
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withAlpha(165),
                                  blurRadius: 4,
                                  offset: const Offset(0, 1),
                                ),
                              ],
                            ),
                            child: Text(
                              widget.badge!,
                              textAlign: TextAlign.center,
                              style: SkiftTheme.mono(
                                color: widget.badgeIsOne
                                    ? (isDark
                                        ? SkiftPalette.deepPlumInk
                                        : Colors.white)
                                    : context.tokens.onAccent,
                                size: widget.badgeIsOne ? 8.6 : 7.2,
                                weight: FontWeight.w900,
                                letterSpacing: widget.badgeIsOne ? 0.0 : 0.25,
                              ).copyWith(height: 1.0),
                            ),
                          ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      ),
    );
  }
}

/// Exact 62x62 solid Neon Magenta (`#ED45FA`) hero Play/Pause circle with deep
/// plum icon and soft orchid glow.
class _NeonMagentaPlayButton extends StatefulWidget {
  const _NeonMagentaPlayButton({
    required this.isPlaying,
    required this.isBuffering,
    required this.fillColor,
    required this.iconColor,
    required this.onTap,
    super.key,
  });

  final bool isPlaying;
  final bool isBuffering;
  final Color fillColor;
  final Color iconColor;
  final VoidCallback onTap;

  @override
  State<_NeonMagentaPlayButton> createState() => _NeonMagentaPlayButtonState();
}

class _NeonMagentaPlayButtonState extends State<_NeonMagentaPlayButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    if (context.tokens.isMinxM3e) {
      return MinxM3eExpressivePlayButton(
        isPlaying: widget.isPlaying,
        isBuffering: widget.isBuffering,
        width: 72,
        elevationShadow: !MinxPalette.isExpressive(context),
        height: 62,
        iconSize: 31,
        fillColor: widget.fillColor,
        iconColor: widget.iconColor,
        onTap: widget.onTap,
      );
    }

    return Semantics(
      button: true,
      label: widget.isPlaying ? 'Pause' : 'Play',
      child: JiggTapRegion(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (_) => setState(() => _pressed = true),
          onTapUp: (_) => setState(() => _pressed = false),
          onTapCancel: () => setState(() => _pressed = false),
          onTap: widget.onTap,
          child: AnimatedScale(
            duration: const Duration(milliseconds: 130),
            curve: Curves.easeOutCubic,
            scale: _pressed ? 0.92 : 1.0,
            child: Container(
              width: 62,
              height: 62,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: widget.fillColor,
                boxShadow: [
                  BoxShadow(
                    color: widget.fillColor.withAlpha(38),
                    blurRadius: 20,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: widget.isBuffering
                  ? Padding(
                      padding: const EdgeInsets.all(19),
                      child: CircularProgressIndicator(
                        strokeWidth: 2.4,
                        color: widget.iconColor,
                      ),
                    )
                  : Center(
                      child: JiggAnimatedChild(
                        motion: JiggMotion.elasticPop,
                        child: _PlayerSvgGlyph(
                          widget.isPlaying
                              ? _PlayerGlyph.pauseSolid
                              : _PlayerGlyph.playSolid,
                          size: 26,
                          color: widget.iconColor,
                        ),
                      ),
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Full-screen slide-up drawer host matching `sp-mobile-drawer` (`#0D0C0A` obsidian
/// flat canvas, minimal 38x4 top handle, `Close ⌄` button, zero cluttered boxes).
class _ReferenceDrawerHost extends StatelessWidget {
  const _ReferenceDrawerHost({
    required this.drawer,
    required this.atmosphere,
    required this.elevatedBg,
    required this.accent,
    required this.track,
    required this.playback,
    required this.positionListenable,
    required this.fx,
    required this.sleepTimer,
    required this.isFav,
    required this.onClose,
    required this.onSeek,
    required this.onToggleFavorite,
    required this.onToggleShuffle,
    required this.onCycleQuality,
    required this.onOpenFx,
    required this.onOpenAppearance,
    required this.onOpenArtist,
    required this.onOpenSleep,
    required this.onSelectQueueTrack,
    required this.onReorderQueue,
    required this.onSelectSleepDuration,
  });

  final _PlayerDrawer drawer;
  final CoverAtmosphere atmosphere;
  final Color elevatedBg;
  final Color accent;
  final MediaTrack track;
  final PlaybackState playback;
  final ValueListenable<Duration> positionListenable;
  final AudioFxState fx;
  final SleepTimerState sleepTimer;
  final bool isFav;
  final VoidCallback onClose;
  final ValueChanged<Duration> onSeek;
  final VoidCallback onToggleFavorite;
  final VoidCallback onToggleShuffle;
  final VoidCallback onCycleQuality;
  final VoidCallback onOpenFx;
  final VoidCallback onOpenAppearance;
  final VoidCallback onOpenArtist;
  final VoidCallback onOpenSleep;
  final ValueChanged<MediaTrack> onSelectQueueTrack;
  final void Function(int oldIndex, int newIndex) onReorderQueue;
  final ValueChanged<Duration?> onSelectSleepDuration;

  @override
  Widget build(BuildContext context) {
    final isOpen = drawer != _PlayerDrawer.none;
    final isMoreOpen = drawer == _PlayerDrawer.more;
    final isAppearanceOpen = drawer == _PlayerDrawer.appearance;
    final isStyleOpen = drawer == _PlayerDrawer.style;
    final isVisualizerOpen = drawer == _PlayerDrawer.visualizer;
    final isFxOpen = drawer == _PlayerDrawer.fx;
    final isFloatingPopover = isMoreOpen ||
        isAppearanceOpen ||
        isStyleOpen ||
        isVisualizerOpen ||
        isFxOpen;
    final isBottomDrawerOpen = isOpen && !isFloatingPopover;
    final isCompactSheet =
        drawer == _PlayerDrawer.sleep || isFloatingPopover;

    final targetScrimColor = !isOpen || !isCompactSheet
        ? Colors.transparent
        : Colors.black.withAlpha(isFloatingPopover ? 22 : 145);

    return IgnorePointer(
      ignoring: !isOpen,
      child: Stack(
        fit: StackFit.expand,
        children: [
          IgnorePointer(
            ignoring: !isCompactSheet,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onClose,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                curve: Curves.easeOutCubic,
                color: targetScrimColor,
              ),
            ),
          ),
          AnimatedSlide(
            duration: MinxM3ePlayerMotion.drawer,
            curve: MinxM3ePlayerMotion.emphasizedDecelerate,
            offset: isBottomDrawerOpen ? Offset.zero : const Offset(0, 1),
            child: TickerMode(
              enabled: isBottomDrawerOpen,
              child: RepaintBoundary(
                child: switch (drawer) {
              _PlayerDrawer.none ||
              _PlayerDrawer.more ||
              _PlayerDrawer.appearance ||
              _PlayerDrawer.style ||
              _PlayerDrawer.visualizer ||
              _PlayerDrawer.fx =>
                  const SizedBox.shrink(),
              _PlayerDrawer.lyrics => _FullDrawerShell(
                  key: const Key('now_playing_lyrics_modal'),
                  atmosphere: atmosphere,
                  title: context.musicTitle(track.title),
                  subtitle: context.musicArtist(track.artist),
                  accent: accent,
                  leadingIcon: TrackArtwork(
                    imageUrl: track.artworkUrl,
                    localPath: track.localCoverPath,
                    seed: track.accentSeed,
                    size: 46,
                    radius: 10,
                    isLive: track.isLive,
                    disableFade: true,
                    fallbackVideoId: track.videoId ?? '',
                  ),
                  onClose: onClose,
                  child: LyricsStage(
                    track: track,
                    position: positionListenable.value,
                    positionListenable: positionListenable,
                    accentColor: accent,
                    onSeek: onSeek,
                  ),
                ),
              _PlayerDrawer.queue => PlayerQueueDrawer(
                  atmosphere: atmosphere,
                  accent: accent,
                  elevatedBg: elevatedBg,
                  isShuffled: playback.isShuffled,
                  onToggleShuffle: onToggleShuffle,
                  onSelectQueueTrack: onSelectQueueTrack,
                  onReorderQueue: onReorderQueue,
                  onClose: onClose,
                ),
              _PlayerDrawer.sleep => _SleepBottomPanel(
                  key: const Key('now_playing_sleep_modal'),
                  bg: elevatedBg,
                  accent: accent,
                  sleepTimer: sleepTimer,
                  onClose: onClose,
                  onSelectDuration: onSelectSleepDuration,
                ),
              },
              ),
            ),
          ),
          // Dedicated centered floating frosted-glass modal layer for Sound Presets & FX
          // Uses the same opening motion as the Appearance panel.
          SafeArea(
            child: Align(
              alignment: Alignment.center,
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 18, vertical: 18),
                child: AnimatedSwitcher(
                  duration: MinxM3ePlayerMotion.glassDuration,
                  reverseDuration: const Duration(milliseconds: 160),
                  transitionBuilder: MinxM3ePlayerMotion.glassPanel,
                  child: isFxOpen
                      ? FxConsoleFloatingModal(
                          key: const Key('now_playing_fx_modal'),
                          track: track,
                          atmosphere: atmosphere,
                          accent: accent,
                          onClose: onClose,
                        )
                      : const SizedBox.shrink(
                          key: ValueKey<String>('now_playing_fx_closed'),
                        ),
                ),
              ),
            ),
          ),
          // Dedicated top floating popover layer for More, Appearance & Artwork Studio:
          // blooms cleanly out from the top-right anchor (never slides from bottom).
          SafeArea(
            child: Align(
              alignment: Alignment.topRight,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 52, 16, 20),
                child: AnimatedSwitcher(
                  duration: MinxM3ePlayerMotion.glassDuration,
                  reverseDuration: const Duration(milliseconds: 160),
                  transitionBuilder: (child, animation) =>
                      MinxM3ePlayerMotion.glassPanel(
                    child,
                    animation,
                    alignment: Alignment.topRight,
                  ),
                  child: isMoreOpen
                      ? _TrackMorePanel(
                          key: const Key('now_playing_more_modal'),
                          bg: elevatedBg,
                          atmosphere: atmosphere,
                          accent: accent,
                          track: track,
                          fx: fx,
                          isFav: isFav,
                          sleepActive: sleepTimer.isActive,
                          sleepLabel: sleepTimer.formattedRemaining,
                          onClose: onClose,
                          onToggleFavorite: () {
                            onToggleFavorite();
                            onClose();
                          },
                          onCycleQuality: onCycleQuality,
                          onOpenFx: onOpenFx,
                          onOpenAppearance: onOpenAppearance,
                          onOpenArtist: onOpenArtist,
                          onOpenSleep: onOpenSleep,
                        )
                      : isAppearanceOpen
                          ? PlayerAppearancePanel(
                              key: const ValueKey<String>(
                                'now_playing_appearance_popover',
                              ),
                              atmosphere: atmosphere,
                              onClose: onClose,
                            )
                          : isStyleOpen
                              ? _ClassicStyleSheet(
                                  key: const ValueKey<String>(
                                    'now_playing_style_popover',
                                  ),
                                  atmosphere: atmosphere,
                                  accent: accent,
                                  onClose: onClose,
                                )
                              : const SizedBox.shrink(
                                  key: ValueKey<String>(
                                    'now_playing_more_closed',
                                  ),
                                ),
                ),
              ),
            ),
          ),
          // Dedicated centered floating Liquid Glass popover for NCS Visualizer
          // (separate Fade + expressiveSpring Scale per LIQUID_GLASS_BLUR_SKILL).
          SafeArea(
            child: Align(
              alignment: Alignment.center,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 18,
                ),
                child: AnimatedSwitcher(
                  duration: MinxM3ePlayerMotion.glassDuration,
                  reverseDuration: const Duration(milliseconds: 160),
                  transitionBuilder: MinxM3ePlayerMotion.glassPanel,
                  child: isVisualizerOpen
                      ? NcsVisualizerSettingsSheet(
                          key: const ValueKey<String>(
                            'now_playing_visualizer_floating_modal',
                          ),
                          atmosphere: atmosphere,
                          accent: accent,
                          onClose: onClose,
                        )
                      : const SizedBox.shrink(
                          key: ValueKey<String>(
                            'now_playing_visualizer_closed',
                          ),
                        ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _AdaptiveCoverBackground extends StatelessWidget {
  const _AdaptiveCoverBackground({
    required this.atmosphere,
    required this.adaptiveEnabled,
    required this.appCanvasColor,
    required this.isDark,
  });

  final CoverAtmosphere atmosphere;
  final bool adaptiveEnabled;
  final Color appCanvasColor;
  final bool isDark;

  static List<Color> _buildSmoothStops(List<Color> anchors, int count) {
    if (anchors.length < 2 || count < 2) return anchors;
    final out = <Color>[];
    for (var i = 0; i < count; i++) {
      final t = i / (count - 1);
      // Smoothstep easing prevents harsh linear kinks at midpoint stops
      final eased = t * t * (3.0 - 2.0 * t);
      final scaled = eased * (anchors.length - 1);
      final seg = scaled.floor().clamp(0, anchors.length - 2);
      final localT = scaled - seg;
      out.add(Color.lerp(anchors[seg], anchors[seg + 1], localT)!);
    }
    return out;
  }

  static const List<double> _nineStops = <double>[
    0.0,
    0.125,
    0.25,
    0.375,
    0.5,
    0.625,
    0.75,
    0.875,
    1.0,
  ];

  @override
  Widget build(BuildContext context) {
    // Always keep a solid opaque base + always keep a LinearGradient with
    // matching stop counts so BoxDecoration.lerp NEVER interpolates through a
    // transparent intermediate frame (which used to expose the Home UI behind
    // NowPlayingSheet for ~520ms on every Adaptive Player Theme toggle).
    final List<Color> anchors = adaptiveEnabled
        ? (isDark
            ? [
                atmosphere.darkTop,
                atmosphere.darkMid,
                atmosphere.darkBottom,
              ]
            : [
                atmosphere.lightTop,
                atmosphere.lightBottom,
              ])
        : [appCanvasColor, appCanvasColor];
    final gradientColors = _buildSmoothStops(anchors, _nineStops.length);

    final glowAlpha = atmosphere.isDefault ? 44 : 112;
    final glowBase = atmosphere.glowColor;

    return Stack(
      key: const Key('now_playing_adaptive_backdrop'),
      fit: StackFit.expand,
      children: [
        ColoredBox(color: appCanvasColor),
        AnimatedContainer(
          key: const Key('now_playing_backdrop_fill'),
          duration: const Duration(milliseconds: 420),
          curve: Curves.easeOutCubic,
          decoration: BoxDecoration(
            color: appCanvasColor,
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: gradientColors,
              stops: _nineStops,
            ),
          ),
        ),
        if (isDark)
          IgnorePointer(
            child: AnimatedOpacity(
              duration: const Duration(milliseconds: 420),
              curve: Curves.easeOutCubic,
              opacity: adaptiveEnabled ? 1.0 : 0.0,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    center: const Alignment(0.0, -0.38),
                    radius: 1.15,
                    colors: [
                      glowBase.withAlpha(glowAlpha),
                      glowBase.withAlpha((glowAlpha * 0.64).round()),
                      glowBase.withAlpha((glowAlpha * 0.30).round()),
                      glowBase.withAlpha((glowAlpha * 0.09).round()),
                      Colors.transparent,
                    ],
                    stops: const [0.0, 0.28, 0.56, 0.80, 1.0],
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// The same full-screen Up Next surface is used in Now Playing and BoomBox.
class PlayerQueueDrawer extends ConsumerStatefulWidget {
  const PlayerQueueDrawer({
    super.key,
    this.headerAction,
    required this.atmosphere,
    required this.accent,
    required this.elevatedBg,
    required this.isShuffled,
    required this.onToggleShuffle,
    required this.onSelectQueueTrack,
    required this.onReorderQueue,
    required this.onClose,
  });

  final CoverAtmosphere atmosphere;
  final Color accent, elevatedBg;
  final Widget? headerAction;
  final bool isShuffled;
  final VoidCallback? onToggleShuffle;
  final ValueChanged<MediaTrack> onSelectQueueTrack;
  final void Function(int oldIndex, int newIndex) onReorderQueue;
  final VoidCallback onClose;

  @override
  ConsumerState<PlayerQueueDrawer> createState() => _PlayerQueueDrawerState();

  Widget _buildDrawer(BuildContext context) {
    return _FullDrawerShell(
      key: const Key('now_playing_queue_modal'),
      atmosphere: atmosphere,
      title: 'UP NEXT',
      accent: accent,
      leadingIcon: _PlayerSvgGlyph(
        _PlayerGlyph.queue,
        size: 14,
        color: accent,
      ),
      extraAction: headerAction ?? (onToggleShuffle == null ? null : GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onToggleShuffle,
        child: Container(
          height: 28,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: isShuffled
                ? elevatedBg
                : Colors.white.withAlpha(16),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: isShuffled
                  ? accent.withAlpha(100)
                  : Colors.white.withAlpha(28),
            ),
          ),
          child: Center(
            child: Text(
              isShuffled ? 'Shuffled' : 'Shuffle',
              style: context.text.bodySmall?.copyWith(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: isShuffled
                    ? accent
                    : Colors.white.withAlpha(224),
              ),
            ),
          ),
        ),
      )),
      onClose: onClose,
      child: _UpNextTabs(
        onClose: onClose,
        accent: accent,
        onSelectTrack: onSelectQueueTrack,
        onReorderQueue: onReorderQueue,
      ),
    );
  }
}

class _PlayerQueueDrawerState extends ConsumerState<PlayerQueueDrawer> {
  @override
  void initState() {
    super.initState();
    // Let the first frame through before scanning the queue and publishing
    // any corrected durations. Both the main player and BoomBox enter here.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(ref.read(audioControllerProvider.notifier)
          .resolveMissingQueueDurations());
    });
  }

  @override
  Widget build(BuildContext context) => widget._buildDrawer(context);
}

class _FullDrawerShell extends StatelessWidget {
  const _FullDrawerShell({
    required this.atmosphere,
    required this.title,
    this.subtitle,
    required this.accent,
    required this.leadingIcon,
    required this.onClose,
    required this.child,
    super.key,
    this.extraAction,
  });

  final CoverAtmosphere atmosphere;
  final String title;
  final String? subtitle;
  final Color accent;
  final Widget leadingIcon;
  final VoidCallback onClose;
  final Widget child;
  final Widget? extraAction;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    const sheetRadius = BorderRadius.vertical(top: Radius.circular(28));
    final glowHsl = HSLColor.fromColor(atmosphere.glowColor);
    final adaptiveTopGlow = glowHsl
        .withSaturation((glowHsl.saturation * 0.65).clamp(0.10, 0.50))
        .withLightness(isDark ? 0.13 : 0.90)
        .toColor();
    final adaptiveMidTone = Color.lerp(
      isDark ? const Color(0xFF090A0E) : atmosphere.lightTop,
      isDark ? atmosphere.darkTop : atmosphere.glowColor,
      isDark ? 0.36 : 0.14,
    )!;
    final adaptiveBottomTone = Color.lerp(
      isDark ? const Color(0xFF050608) : atmosphere.lightBottom,
      atmosphere.darkBottom,
      isDark ? 0.28 : 0.08,
    )!;
    final adaptiveRimColor = Color.lerp(
      Colors.white,
      atmosphere.glowColor,
      isDark ? 0.30 : 0.16,
    )!;

    // High-opacity adaptive surface matching the frosted tint without a
    // full-screen GPU BackdropFilter blur pass on every scroll/slide frame.
    return RepaintBoundary(
      child: ClipRRect(
        borderRadius: sheetRadius,
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: sheetRadius,
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: isDark
                  ? [
                      adaptiveTopGlow.withAlpha(246),
                      adaptiveMidTone.withAlpha(250),
                      adaptiveBottomTone.withAlpha(255),
                    ]
                  : [
                      adaptiveTopGlow.withAlpha(244),
                      adaptiveMidTone.withAlpha(248),
                      adaptiveBottomTone.withAlpha(253),
                    ],
              stops: const [0.0, 0.44, 1.0],
            ),
            border: Border(
              top: BorderSide(
                color: isDark
                    ? Colors.white.withAlpha(40)
                    : Colors.white.withAlpha(180),
                width: 0.75,
              ),
            ),
          ),
          child: Stack(
              children: [
                if (subtitle != null)
                  Positioned.fill(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: RadialGradient(
                          center: const Alignment(-0.8, -0.3),
                          radius: 1.35,
                          colors: [
                            atmosphere.glowColor.withAlpha(isDark ? 58 : 32),
                            atmosphere.glowColor.withAlpha(0),
                          ],
                        ),
                      ),
                    ),
                  ),
                SafeArea(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
                    child: Column(
                      children: [
                        // Compact swipe-down grabber.
                        GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onVerticalDragEnd: (d) {
                            if ((d.primaryVelocity ?? 0) > 220) onClose();
                          },
                          child: Column(
                            children: [
                              Center(
                                child: Container(
                                  width: 38,
                                  height: 4,
                                  decoration: BoxDecoration(
                                    color: isDark
                                        ? Colors.white.withAlpha(88)
                                        : Colors.black.withAlpha(46),
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 12),
                              Row(
                                children: [
                                  if (subtitle != null) ...[
                                    leadingIcon,
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            title,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: context.text.titleMedium?.copyWith(
                                              fontWeight: FontWeight.w700,
                                              color: tokens.ink,
                                            ),
                                          ),
                                          Text(
                                            subtitle!,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: context.text.bodyMedium?.copyWith(
                                              color: tokens.ink.withAlpha(175),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ] else ...[
                                    Container(
                                      width: tokens.isMinxM3e ? 34 : 28,
                                      height: tokens.isMinxM3e ? 34 : 28,
                                      decoration: BoxDecoration(
                                        color: tokens.isMinxM3e
                                            ? MinxM3ePlayerPalette.tonalButtonFill(
                                                context,
                                                active: true,
                                                accent: accent,
                                              )
                                            : (isDark
                                                ? Colors.white.withAlpha(20)
                                                : Colors.white.withAlpha(140)),
                                        borderRadius: BorderRadius.circular(
                                          tokens.isMinxM3e ? 12 : 9,
                                        ),
                                        border: Border.all(
                                          color: isDark
                                              ? adaptiveRimColor.withAlpha(44)
                                              : tokens.border,
                                          width: 0.75,
                                        ),
                                      ),
                                      child: Center(child: leadingIcon),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Text(
                                        title,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: context.text.titleSmall?.copyWith(
                                          fontSize: tokens.isMinxM3e ? 14 : 13,
                                          fontWeight: FontWeight.w800,
                                          letterSpacing:
                                              tokens.isMinxM3e ? 0.35 : 0.65,
                                          color: isDark
                                              ? Colors.white.withAlpha(244)
                                              : tokens.ink,
                                        ),
                                      ),
                                    ),
                                  ],
                                  if (extraAction != null) ...[
                                    extraAction!,
                                    const SizedBox(width: 6),
                                  ],
                                  MinxM3eSpringTap(
                                    key: const Key(
                                      'now_playing_modal_close_button',
                                    ),
                                    semanticLabel: 'Close',
                                    onTap: onClose,
                                    child: Container(
                                      height: tokens.isMinxM3e ? 34 : 30,
                                      padding: EdgeInsets.symmetric(
                                        horizontal: tokens.isMinxM3e ? 13 : 11,
                                      ),
                                      decoration: BoxDecoration(
                                        color: tokens.isMinxM3e
                                            ? MinxM3ePlayerPalette
                                                .tonalButtonFill(
                                                context,
                                                active: false,
                                              )
                                            : (isDark
                                                ? Colors.white.withAlpha(22)
                                                : Colors.white.withAlpha(155)),
                                        borderRadius:
                                            BorderRadius.circular(999),
                                        border: Border.all(
                                          color: isDark
                                              ? adaptiveRimColor.withAlpha(48)
                                              : tokens.border,
                                          width: 0.75,
                                        ),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Text(
                                            'Close',
                                            style: context.text.bodySmall
                                                ?.copyWith(
                                              fontSize: 11.5,
                                              fontWeight: FontWeight.w700,
                                              color: isDark
                                                  ? Colors.white.withAlpha(236)
                                                  : tokens.ink,
                                            ),
                                          ),
                                          const SizedBox(width: 4),
                                          _PlayerSvgGlyph(
                                            _PlayerGlyph.chevronDown,
                                            size: 15,
                                            color: isDark
                                                ? Colors.white.withAlpha(236)
                                                : tokens.ink,
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 12),
                        Expanded(child: RepaintBoundary(child: child)),
                      ],
                    ),
                  ),
                ),
              ],
            ),
        ),
      ),
    );
  }
}

class _QueueRowTile extends StatelessWidget {
  const _QueueRowTile({
    required this.item,
    required this.idx,
    required this.isCurrent,
    required this.canReorder,
    required this.isDark,
    required this.accent,
    required this.onSelectTrack,
    this.related = false,
    this.isDragging = false,
    this.dragProgress = 0.0,
  });

  final MediaTrack item;
  final int idx;
  final bool isCurrent;
  final bool canReorder;
  final bool isDark;
  final Color accent;
  final ValueChanged<MediaTrack> onSelectTrack;
  final bool related;
  final bool isDragging;
  final double dragProgress;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final isMinx = tokens.isMinxM3e;
    final borderColor = isDragging
        ? accent.withAlpha(isDark ? 160 : 185)
        : (isCurrent
            ? accent.withAlpha(isDark ? 96 : 138)
            : (isMinx
                ? MinxM3ePlayerPalette.border(context)
                : Colors.transparent));
    final bgColor = isDragging
        ? tokens.surfaceHigh.withAlpha(isDark ? 242 : 252)
        : (isCurrent
            ? (isMinx
                ? MinxM3ePlayerPalette.tonalButtonFill(
                    context,
                    active: true,
                    accent: accent,
                  )
                : tokens.surfaceHigh)
            : (isMinx
                ? MinxM3ePlayerPalette.sheetCardFill(context)
                : Colors.transparent));

    return RepaintBoundary(
      child: Container(
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(isMinx ? 18 : 12),
          border: Border.all(
            color: borderColor,
            width: isDragging ? 1.2 : (isMinx ? 0.8 : 1.0),
          ),
          boxShadow: isDragging
              ? [
                  BoxShadow(
                    color: Colors.black.withAlpha((92 * dragProgress).round()),
                    blurRadius: 18 * dragProgress,
                    offset: Offset(0, 8 * dragProgress),
                  ),
                ]
              : null,
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(10, 8, 4, 8),
          child: Row(
            children: [
              Expanded(
                child: ReorderableDelayedDragStartListener(
                  index: idx,
                  enabled: canReorder && !isDragging,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: isDragging ? null : () => onSelectTrack(item),
                    child: Row(
                      children: [
                        TrackArtwork(
                          imageUrl: item.artworkUrl,
                          localPath: item.localCoverPath,
                          seed: item.accentSeed,
                          size: 44,
                          radius: 10,
                          isLive: item.isLive,
                          disableInnerRepaintBoundary: true,
                          disableFade: true,
                          fallbackVideoId: item.videoId ?? '',
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                context.musicTitle(item.title),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: context.text.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w700,
                                  color: isCurrent
                                      ? (isDark ? accent : tokens.ink)
                                      : tokens.ink,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                context.musicArtist(item.artist),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: context.text.bodySmall,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          item.formattedDuration,
                          style: SkiftTheme.mono(
                            color: isCurrent
                                ? (isDark ? accent : tokens.ink)
                                : tokens.inkMuted,
                            size: 10.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 2),
              if (!related) ReorderableDragStartListener(
                index: idx,
                enabled: canReorder && !isDragging,
                child: Semantics(
                  label: 'Drag to reorder ${context.musicTitle(item.title)}',
                  child: Container(
                    key: isDragging
                        ? null
                        : Key('now_playing_queue_drag_handle_$idx'),
                    width: 34,
                    height: 44,
                    alignment: Alignment.center,
                    child: Icon(
                      Icons.drag_handle_rounded,
                      size: 20,
                      color: isDragging
                          ? (isDark ? accent : tokens.ink)
                          : (isCurrent
                              ? (isDark
                                  ? accent.withAlpha(220)
                                  : tokens.ink.withAlpha(205))
                              : tokens.inkMuted
                                  .withAlpha(canReorder ? 195 : 80)),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _UpNextTabs extends ConsumerWidget {
  const _UpNextTabs({
    required this.accent,
    required this.onClose,
    required this.onSelectTrack,
    required this.onReorderQueue,
  });

  final Color accent;
  final VoidCallback onClose;
  final ValueChanged<MediaTrack> onSelectTrack;
  final void Function(int, int) onReorderQueue;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final offline = ref.watch(appSettingsProvider.select((s) => s.offlineMode));
    final snap = ref.watch(audioControllerProvider.select((s) => (
      current: s.currentTrack,
      queue: s.queue,
      index: s.queueIndex,
      seed: s.relatedSeedTrackId,
      related: s.relatedTracks,
      loading: s.isLoadingRelated,
      autoplay: s.autoplayRelated,
      repeat: s.repeatMode,
    )));
    final controller = ref.read(audioControllerProvider.notifier);
    final next = controller.upcomingRecommendation;
    final manualQueuedIds = <String>{
      for (var i = snap.index + 1; i < snap.queue.length; i++)
        if (!controller.isAutoQueuedTrack(snap.queue[i].id)) snap.queue[i].id,
    };
    final queued = manualQueuedIds.isNotEmpty;
    final available = !offline && snap.current?.isLive == false;
    final showRelated = available && (next != null ||
        (!queued && snap.autoplay && snap.repeat == PlaybackRepeatMode.off));
    final seenRelatedIds = <String>{
      if (snap.current != null) snap.current!.id,
      ...manualQueuedIds,
    };
    final seenRelatedVids = <String>{
      if ((snap.current?.videoId ?? '').isNotEmpty) snap.current!.videoId!,
    };
    final tracks = <MediaTrack>[];
    void addRelatedCandidate(MediaTrack item) {
      if (item.isLive) return;
      final vid = (item.videoId ?? '').trim();
      if (!seenRelatedIds.add(item.id)) return;
      if (vid.isNotEmpty && !seenRelatedVids.add(vid)) return;
      tracks.add(item);
    }

    if (next != null) {
      addRelatedCandidate(next);
    }
    for (var i = snap.index + 1; i < snap.queue.length; i++) {
      final item = snap.queue[i];
      if (controller.isAutoQueuedTrack(item.id)) {
        addRelatedCandidate(item);
      }
    }
    if (snap.seed == snap.current?.id) {
      for (final item in snap.related) {
        addRelatedCandidate(item);
      }
    }

    void play(MediaTrack item) {
      HapticFeedback.selectionClick();
      if (snap.queue.isEmpty) {
        unawaited(controller.playRelatedTrack(item));
      } else {
        if (!queued || snap.queue[snap.index + 1].id != item.id) {
          controller.playNext(item);
        }
        unawaited(controller.skipNext());
      }
      onClose();
    }

    final status = switch (snap.repeat) {
      PlaybackRepeatMode.one => 'Repeating this track',
      PlaybackRepeatMode.all => 'Repeating the queue',
      _ when next != null => 'Plays next',
      _ when queued => 'Queued tracks play first',
      _ when !snap.autoplay => 'Autoplay is off',
      _ => null,
    };

    return DefaultTabController(
      length: 2,
      initialIndex: showRelated ? 1 : 0,
      child: Column(
        children: [
          TabBar(
            labelColor: accent,
            unselectedLabelColor: context.tokens.inkMuted,
            indicatorColor: accent,
            tabs: const [Tab(text: 'Queue'), Tab(text: 'Related')],
          ),
          Expanded(
            child: TabBarView(
              children: [
                _ReferenceQueueList(
                  accent: accent,
                  onSelectTrack: onSelectTrack,
                  onReorderQueue: onReorderQueue,
                ),
                if (!available)
                  Center(child: Text(offline
                      ? 'Related tracks are unavailable offline.'
                      : 'Related tracks are unavailable for live streams.'))
                else if (tracks.isEmpty && !snap.loading)
                  Center(
                    child: TextButton.icon(
                      onPressed: controller.refreshRelatedTracks,
                      icon: const Icon(Icons.refresh_rounded),
                      label: const Text('No related tracks. Try again'),
                    ),
                  )
                else
                  ListView.builder(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    itemCount: tracks.length + 1,
                    itemBuilder: (context, i) {
                      if (i == 0) {
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (snap.loading) LinearProgressIndicator(color: accent),
                            if (status != null)
                              Padding(
                                padding: const EdgeInsets.fromLTRB(10, 4, 10, 10),
                                child: Text(status, style: context.text.labelLarge
                                    ?.copyWith(color: accent)),
                              ),
                          ],
                        );
                      }
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: _QueueRowTile(
                          item: tracks[i - 1],
                          idx: i - 1,
                          related: true,
                          isCurrent: i == 1 && next != null,
                          canReorder: false,
                          isDark: Theme.of(context).brightness == Brightness.dark,
                          accent: accent,
                          onSelectTrack: play,
                        ),
                      );
                    },
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ReferenceQueueList extends ConsumerWidget {
  const _ReferenceQueueList({
    required this.accent,
    required this.onSelectTrack,
    required this.onReorderQueue,
  });

  final Color accent;
  final ValueChanged<MediaTrack> onSelectTrack;
  final void Function(int oldIndex, int newIndex) onReorderQueue;

  static const MediaTrack _prototypeTrack = MediaTrack(
    id: '__proto__',
    title: 'Prototype Track',
    artist: 'Prototype Artist',
    provider: TrackProvider.ytmusic,
    durationSec: 215,
  );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final snap = ref.watch(
      audioControllerProvider.select(
        (s) => (
          queue: s.queue,
          queueIndex: s.queueIndex,
          currentTrackId: s.currentTrack?.id,
        ),
      ),
    );
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final controller = ref.read(audioControllerProvider.notifier);
    final fullQueue = snap.queue;
    final visibleIndices = <int>[
      for (var i = 0; i < fullQueue.length; i++)
        if (i <= snap.queueIndex ||
            !controller.isAutoQueuedTrack(fullQueue[i].id))
          i,
    ];
    final queue = <MediaTrack>[
      for (final i in visibleIndices) fullQueue[i],
    ];
    final canReorder = queue.length > 1;
    final private = ref.watch(discoveryProvider.select((s) => s.private));

    final seenCounts = <String, int>{};
    final itemKeys = List<ValueKey<String>>.generate(
      queue.length,
      (i) {
        final id = queue[i].id;
        final n = seenCounts[id] ?? 0;
        seenCounts[id] = n + 1;
        return ValueKey<String>('now_playing_queue_item_${id}_$n');
      },
      growable: false,
    );

    bool isQueueIndexCurrent(int idx) {
      final realIndex = visibleIndices[idx];
      if (snap.queueIndex >= 0 && snap.queueIndex < fullQueue.length) {
        return realIndex == snap.queueIndex;
      }
      return snap.currentTrackId == queue[idx].id;
    }

    return CustomScrollView(
      key: const Key('now_playing_queue_scroll_view'),
      scrollCacheExtent: const ScrollCacheExtent.pixels(180),
      physics: SkiftScrollPhysics.sheet,
      slivers: [
        SliverToBoxAdapter(
          child: Wrap(
            children: [
              TextButton.icon(
                key: const Key('queue_sessions'),
                onPressed: () => PlaybackSessionsSheet.show(context),
                icon: const Icon(Icons.history_rounded, size: 19),
                label: const Text('Listening sessions'),
                style: TextButton.styleFrom(foregroundColor: accent),
              ),
              TextButton.icon(
                key: const Key('queue_discovery'),
                onPressed: () {
                  final track = ref.read(audioControllerProvider).currentTrack;
                  DiscoverySheet.show(context, track?.isLive == true ? null : track);
                },
                icon: Icon(
                  private ? Icons.visibility_off_outlined : Icons.tune_rounded,
                  size: 19,
                ),
                label: Text(private ? 'Private listening on' : 'Discovery controls'),
                style: TextButton.styleFrom(foregroundColor: accent),
              ),
            ],
          ),
        ),
        SliverReorderableList(
          itemCount: queue.length,
          prototypeItem: Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: _QueueRowTile(
              item: _prototypeTrack,
              idx: 0,
              isCurrent: false,
              canReorder: false,
              isDark: isDark,
              accent: accent,
              onSelectTrack: onSelectTrack,
            ),
          ),
          onReorderStart: (_) => HapticFeedback.mediumImpact(),
          onReorderItem: (oldIndex, newIndex) {
            if (oldIndex == newIndex) return;
            if (oldIndex < 0 ||
                oldIndex >= visibleIndices.length ||
                newIndex < 0 ||
                newIndex >= visibleIndices.length) {
              return;
            }
            HapticFeedback.selectionClick();
            onReorderQueue(visibleIndices[oldIndex], visibleIndices[newIndex]);
          },
          proxyDecorator: (child, index, animation) {
            if (index < 0 || index >= queue.length) return child;
            final item = queue[index];
            final isCurrent = isQueueIndexCurrent(index);
            return AnimatedBuilder(
              animation: animation,
              builder: (context, _) {
                final t = Curves.easeOutCubic.transform(animation.value);
                final scale = 1.0 + (0.025 * t);
                return Transform.scale(
                  scale: scale,
                  child: Material(
                    color: Colors.transparent,
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: _QueueRowTile(
                        item: item,
                        idx: index,
                        isCurrent: isCurrent,
                        canReorder: canReorder,
                        isDark: isDark,
                        accent: accent,
                        onSelectTrack: onSelectTrack,
                        isDragging: true,
                        dragProgress: t,
                      ),
                    ),
                  ),
                );
              },
            );
          },
          itemBuilder: (context, idx) {
            final item = queue[idx];
            final isCurrent = isQueueIndexCurrent(idx);
            return Padding(
              key: itemKeys[idx],
              padding: const EdgeInsets.only(bottom: 6),
              child: _QueueRowTile(
                item: item,
                idx: idx,
                isCurrent: isCurrent,
                canReorder: canReorder,
                isDark: isDark,
                accent: accent,
                onSelectTrack: onSelectTrack,
              ),
            );
          },
        ),
      ],
    );
  }
}

class _SleepBottomPanel extends StatelessWidget {
  const _SleepBottomPanel({
    required this.bg,
    required this.accent,
    required this.sleepTimer,
    required this.onClose,
    required this.onSelectDuration,
    super.key,
  });

  final Color bg;
  final Color accent;
  final SleepTimerState sleepTimer;
  final VoidCallback onClose;
  final ValueChanged<Duration?> onSelectDuration;

  static const _options = <(String, Duration?)>[
    ('Off', null),
    ('15m', Duration(minutes: 15)),
    ('30m', Duration(minutes: 30)),
    ('45m', Duration(minutes: 45)),
    ('60m', Duration(minutes: 60)),
  ];

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Align(
      alignment: Alignment.bottomCenter,
      child: Container(
        width: double.infinity,
        decoration: BoxDecoration(
          color: bg,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
          border: Border(
            top: BorderSide(
              color: isDark ? Colors.white.withAlpha(24) : tokens.border,
            ),
          ),
        ),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    _PlayerSvgGlyph(_PlayerGlyph.moon, size: 16, color: accent),
                    const SizedBox(width: 8),
                    Text(
                      'Sleep Timer',
                      style: context.text.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const Spacer(),
                    if (sleepTimer.isActive)
                      Padding(
                        padding: const EdgeInsets.only(right: 10),
                        child: Text(
                          sleepTimer.formattedRemaining,
                          style: SkiftTheme.mono(
                            color: accent,
                            size: 11,
                            weight: FontWeight.w700,
                          ),
                        ),
                      ),
                    GestureDetector(
                      key: const Key('now_playing_modal_close_button'),
                      behavior: HitTestBehavior.opaque,
                      onTap: onClose,
                      child: Padding(
                        padding: const EdgeInsets.all(4),
                        child: _PlayerSvgGlyph(
                          _PlayerGlyph.chevronDown,
                          size: 18,
                          color: tokens.inkMuted,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Row(
                  children: _options.map((opt) {
                    final isSelected = opt.$2 == null && !sleepTimer.isActive;
                    return Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 3),
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () => onSelectDuration(opt.$2),
                          child: Container(
                            padding: const EdgeInsets.symmetric(vertical: 11),
                            decoration: BoxDecoration(
                              color: isSelected
                                  ? accent
                                  : (isDark
                                      ? Colors.white.withAlpha(14)
                                      : tokens.surface),
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(
                                color: isSelected
                                    ? accent
                                    : (isDark
                                        ? Colors.white.withAlpha(24)
                                        : tokens.border),
                              ),
                            ),
                            child: Center(
                              child: Text(
                                opt.$1,
                                style: SkiftTheme.mono(
                                  color: isSelected
                                      ? tokens.onAccent
                                      : tokens.ink,
                                  size: 11,
                                  weight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

final ui.ImageFilter _kMoreLiquidGlassBlur =
    ui.ImageFilter.blur(sigmaX: 28, sigmaY: 28);

/// Compact row inside the floating liquid-glass More popover modal.
class _MoreFloatingMenuItem extends StatefulWidget {
  const _MoreFloatingMenuItem({
    required this.icon,
    required this.label,
    required this.primaryInk,
    required this.isDark,
    required this.onTap,
    this.classicSvg,
    this.iconColor,
    this.leadingWidget,
    super.key,
  });

  final IconData icon;
  final String? classicSvg;
  final String label;
  final Color primaryInk;
  final bool isDark;
  final Color? iconColor;
  final Widget? leadingWidget;
  final VoidCallback onTap;

  @override
  State<_MoreFloatingMenuItem> createState() => _MoreFloatingMenuItemState();
}

class _MoreFloatingMenuItemState extends State<_MoreFloatingMenuItem> {
  final ValueNotifier<bool> _pressed = ValueNotifier<bool>(false);

  @override
  void dispose() {
    _pressed.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final effectiveIconColor = widget.iconColor ?? widget.primaryInk;
    final useClassicSvg = !context.tokens.isMinxM3e;

    return RepaintBoundary(
      child: Semantics(
        button: true,
        label: widget.label,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (_) => _pressed.value = true,
          onTapUp: (_) => _pressed.value = false,
          onTapCancel: () => _pressed.value = false,
          onTap: widget.onTap,
          child: ValueListenableBuilder<bool>(
            valueListenable: _pressed,
            builder: (context, isPressed, _) {
              return AnimatedScale(
                duration: MinxM3ePlayerMotion.press,
                curve: Curves.easeOutCubic,
                scale: isPressed ? 0.96 : 1.0,
                child: AnimatedContainer(
                  duration: MinxM3ePlayerMotion.press,
                  curve: Curves.easeOutCubic,
                  margin: const EdgeInsets.symmetric(horizontal: 6),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 11.5,
                  ),
                  decoration: BoxDecoration(
                    color: isPressed
                        ? (widget.isDark
                            ? Colors.white.withAlpha(32)
                            : Colors.black.withAlpha(16))
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 24,
                        height: 24,
                        child: Center(
                          child: widget.leadingWidget ??
                              (useClassicSvg && widget.classicSvg != null
                                  ? ClassicSettingsIcons.build(
                                      widget.classicSvg!,
                                      context: context,
                                      size: 20.5,
                                      color: effectiveIconColor,
                                    )
                                  : Icon(
                                      widget.icon,
                                      size: 22,
                                      color: effectiveIconColor,
                                      shadows: widget.isDark
                                          ? const [
                                              Shadow(
                                                color: Color(0x78000000),
                                                blurRadius: 6,
                                                offset: Offset(0, 1),
                                              ),
                                            ]
                                          : null,
                                    )),
                        ),
                      ),
                      const SizedBox(width: 15),
                      Expanded(
                        child: Text(
                          widget.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: context.text.bodyLarge?.copyWith(
                            color: widget.primaryInk,
                            fontSize: 15.2,
                            fontWeight: FontWeight.w600,
                            letterSpacing: -0.1,
                            height: 1.2,
                            shadows: widget.isDark
                                ? const [
                                    Shadow(
                                      color: Color(0x78000000),
                                      blurRadius: 6,
                                      offset: Offset(0, 1),
                                    ),
                                  ]
                                : null,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _ReplayJump extends ConsumerStatefulWidget {
  const _ReplayJump({
    required super.key,
    required this.videoId,
    required this.ink,
    required this.isDark,
    required this.onClose,
  });

  final String videoId;
  final Color ink;
  final bool isDark;
  final VoidCallback onClose;

  @override
  ConsumerState<_ReplayJump> createState() => _ReplayJumpState();
}

class _ReplayJumpState extends ConsumerState<_ReplayJump> {
  bool loading = false;
  String? message;

  Future<void> jump() async {
    if (loading) return;
    setState(() {
      loading = true;
      message = 'Checking YouTube...';
    });
    try {
      var peak = await ref
          .read(directYtMusicClientProvider)
          .mostReplayed(widget.videoId);
      if (!mounted) return;
      final audio = ref.read(audioControllerProvider);
      final track = audio.currentTrack;
      if (track == null || track.videoId != widget.videoId || track.isLive) return;
      if (peak == null || peak >= audio.duration) {
        setState(() => message = 'Checking synced lyrics...');
        final subscription = ref.listenManual(
          activeTrackLyricsProvider(track).future,
          (_, __) {},
        );
        final lyrics = await subscription
            .read()
            .timeout(const Duration(seconds: 6))
            .whenComplete(subscription.close);
        if (!mounted) return;
        peak = repeatedSection(lyrics.syncedLines, audio.duration,
            ref.read(lyricsOffsetMapProvider)[track.id] ?? 0);
      }
      final latest = ref.read(audioControllerProvider);
      if (latest.currentTrack?.id != track.id ||
          latest.currentTrack?.videoId != widget.videoId ||
          latest.currentTrack?.isLive != false) return;
      if (peak == null || peak >= latest.duration) {
        message = 'No replay peak available';
        return;
      }
      await ref.read(audioControllerProvider.notifier).seek(peak);
      if (mounted) widget.onClose();
    } catch (_) {
      message = 'Tap to retry jump';
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  @override
  Widget build(BuildContext context) => _MoreFloatingMenuItem(
        key: const Key('now_playing_more_good_part'),
        icon: Icons.auto_awesome_rounded,
        label: message ?? 'Jump to the good part',
        primaryInk: widget.ink,
        isDark: widget.isDark,
        onTap: jump,
      );
}

class _TrackMorePanel extends ConsumerWidget {
  const _TrackMorePanel({
    required this.bg,
    required this.atmosphere,
    required this.accent,
    required this.track,
    required this.fx,
    required this.isFav,
    required this.sleepActive,
    required this.sleepLabel,
    required this.onClose,
    required this.onToggleFavorite,
    required this.onCycleQuality,
    required this.onOpenFx,
    required this.onOpenAppearance,
    required this.onOpenArtist,
    required this.onOpenSleep,
    super.key,
  });

  final Color bg;
  final CoverAtmosphere atmosphere;
  final Color accent;
  final MediaTrack track;
  final AudioFxState fx;
  final bool isFav;
  final bool sleepActive;
  final String sleepLabel;
  final VoidCallback onClose;
  final VoidCallback onToggleFavorite;
  final VoidCallback onCycleQuality;
  final VoidCallback onOpenFx;
  final VoidCallback onOpenAppearance;
  final VoidCallback onOpenArtist;
  final VoidCallback onOpenSleep;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.tokens;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final canDownload = MusicDownloadController.canDownloadTrack(track);
    final downloadState = ref.watch(musicDownloadProvider);
    final (
      isBitPerfectActive,
      usbDirectActive,
    ) = ref.watch(
      audioEngineProvider.select(
        (t) => (t.isBitPerfectActive, t.isDirectOutput),
      ),
    );
    final emeraldTint =
        isDark ? const Color(0xFF4ADE80) : const Color(0xFF0F9D58);
    final downloadRecord = canDownload ? downloadState.recordFor(track) : null;
    final downloadTask = canDownload ? downloadState.activeTaskFor(track) : null;
    final isDownloading = downloadTask?.isInFlight == true;
    final isDownloaded = downloadRecord != null;

    final primaryInk = isDark ? Colors.white : const Color(0xFF0E1015);
    final expressiveAccent = tokens.isMinxM3e
        ? MinxM3ePlayerPalette.playFill(context, accent: accent)
        : accent;

    final screenSize = MediaQuery.sizeOf(context);
    final safePad = MediaQuery.paddingOf(context);
    final modalWidth = math.min(264.0, screenSize.width - 36.0);
    final maxModalHeight = math.max(
      220.0,
      screenSize.height - safePad.top - safePad.bottom - 88.0,
    );
    const modalRadius = BorderRadius.all(Radius.circular(16));

    return ConstrainedBox(
      constraints: BoxConstraints(
        maxWidth: modalWidth,
        maxHeight: maxModalHeight,
      ),
      child: RepaintBoundary(
        child: Container(
          width: modalWidth,
          decoration: BoxDecoration(
            borderRadius: modalRadius,
            boxShadow: [
              BoxShadow(
                color: Colors.black.withAlpha(isDark ? 96 : 26),
                blurRadius: 34,
                spreadRadius: -2,
                offset: const Offset(0, 14),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: modalRadius,
            child: BackdropFilter(
              filter: _kMoreLiquidGlassBlur,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: modalRadius,
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: isDark
                        ? [
                            const Color(0xFF222832).withAlpha(132),
                            const Color(0xFF151922).withAlpha(150),
                          ]
                        : [
                            Colors.white.withAlpha(176),
                            const Color(0xFFF5F6FA).withAlpha(192),
                          ],
                  ),
                  border: Border.all(
                    color: isDark
                        ? Colors.white.withAlpha(42)
                        : Colors.black.withAlpha(18),
                    width: 0.75,
                  ),
                ),
                child: SingleChildScrollView(
                  physics: const ClampingScrollPhysics(),
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                            _MoreFloatingMenuItem(
                              icon: isFav
                                  ? Icons.favorite_rounded
                                  : Icons.favorite_outline_rounded,
                              classicSvg: ClassicSettingsIcons.heart,
                              iconColor: isFav ? expressiveAccent : null,
                              label: isFav
                                  ? 'Remove favorite'
                                  : 'Add to favorites',
                              primaryInk: primaryInk,
                              isDark: isDark,
                              onTap: onToggleFavorite,
                            ),
                            if (!track.isLive &&
                                track.provider == TrackProvider.ytmusic &&
                                track.videoId?.length == 11)
                              _ReplayJump(
                                key: ValueKey((track.id, track.videoId)),
                                videoId: track.videoId!,
                                ink: primaryInk,
                                isDark: isDark,
                                onClose: onClose,
                              ),
                            _MoreFloatingMenuItem(
                              key: const Key('now_playing_more_artist'),
                              icon: Icons.person_rounded,
                              classicSvg: ClassicSettingsIcons.person,
                              label: 'View artist',
                              primaryInk: primaryInk,
                              isDark: isDark,
                              onTap: onOpenArtist,
                            ),
                            if (!track.isLive)
                              _MoreFloatingMenuItem(
                                key: const Key('now_playing_waveform'),
                                icon: Icons.graphic_eq_rounded,
                                classicSvg: ClassicSettingsIcons.waveform,
                                label: 'Waveform & cues',
                                primaryInk: primaryInk,
                                isDark: isDark,
                                onTap: () {
                                  WaveformPage.show(context);
                                  onClose();
                                },
                              ),
                            if (!track.isLive)
                              _MoreFloatingMenuItem(
                                key: const Key('now_playing_lyric_tools'),
                                icon: Icons.manage_search_rounded,
                                label: 'Lyric tools',
                                primaryInk: primaryInk,
                                isDark: isDark,
                                onTap: () {
                                  LyricToolsPage.show(context, track);
                                  onClose();
                                },
                              ),
                            _MoreFloatingMenuItem(
                              key: const Key('now_playing_lock_screen'),
                              icon: Icons.lock_outline_rounded,
                              label: 'Listening screen',
                              primaryInk: primaryInk,
                              isDark: isDark,
                              onTap: () {
                                ListeningScreen.show(context);
                                onClose();
                              },
                            ),
                            _MoreFloatingMenuItem(
                              key: const Key('now_playing_more_appearance'),
                              icon: Icons.style_rounded,
                              classicSvg: ClassicSettingsIcons.vinylDisc,
                              label: 'Appearance',
                              primaryInk: primaryInk,
                              isDark: isDark,
                              onTap: onOpenAppearance,
                            ),
                            _MoreFloatingMenuItem(
                              icon: Icons.equalizer_rounded,
                              classicSvg: ClassicSettingsIcons.fadersVertical,
                              label: 'Sound & FX',
                              primaryInk: primaryInk,
                              isDark: isDark,
                              onTap: onOpenFx,
                            ),
                            _MoreFloatingMenuItem(
                              icon: Icons.high_quality_rounded,
                              classicSvg: ClassicSettingsIcons.waveform,
                              label: 'Stream quality',
                              primaryInk: primaryInk,
                              isDark: isDark,
                              onTap: onCycleQuality,
                            ),
                            Consumer(
                              builder: (context, ref, _) {
                                final isExternalOutput = ref.watch(
                                  audioOutputProvider
                                      .select((o) => o.isExternalActive),
                                );
                                final outputTint = tokens.isMinimal
                                    ? tokens.resolvedMinimalAudioOutputColor(
                                        isDark
                                            ? Brightness.dark
                                            : Brightness.light,
                                      )
                                    : emeraldTint;
                                return _MoreFloatingMenuItem(
                                  key: const Key(
                                    'now_playing_more_audio_output',
                                  ),
                                  icon: isExternalOutput
                                      ? Icons.cast_connected_rounded
                                      : Icons.speaker_rounded,
                                  classicSvg: isExternalOutput
                                      ? ClassicSettingsIcons.castOutput
                                      : ClassicSettingsIcons.speakerBox,
                                  iconColor:
                                      isExternalOutput ? outputTint : null,
                                  label: 'Audio output',
                                  primaryInk: primaryInk,
                                  isDark: isDark,
                                  onTap: () {
                                    HapticFeedback.selectionClick();
                                    onClose();
                                    ConnectDeviceSheet.show(context);
                                  },
                                );
                              },
                            ),
                            _MoreFloatingMenuItem(
                              key: const Key('now_playing_more_signal_path'),
                              icon: Icons.memory_rounded,
                              classicSvg:
                                  ClassicSettingsIcons.slidersHorizontal,
                              iconColor:
                                  (isBitPerfectActive || usbDirectActive)
                                      ? emeraldTint
                                      : null,
                              label: 'Signal path',
                              primaryInk: primaryInk,
                              isDark: isDark,
                              onTap: () {
                                HapticFeedback.selectionClick();
                                onClose();
                                SignalPathSheet.show(context);
                              },
                            ),
                            _MoreFloatingMenuItem(
                              icon: Icons.bedtime_rounded,
                              classicSvg: ClassicSettingsIcons.moon,
                              iconColor: sleepActive ? expressiveAccent : null,
                              label: sleepActive
                                  ? 'Sleep ($sleepLabel)'
                                  : 'Sleep timer',
                              primaryInk: primaryInk,
                              isDark: isDark,
                              onTap: onOpenSleep,
                            ),
                            if (canDownload)
                              _MoreFloatingMenuItem(
                                key: const Key('now_playing_more_download'),
                                icon: isDownloaded
                                    ? Icons.download_done_rounded
                                    : Icons.download_for_offline_rounded,
                                classicSvg: isDownloaded
                                    ? ClassicSettingsIcons.checkCircle
                                    : ClassicSettingsIcons.downloadCircle,
                                iconColor: isDownloaded ? emeraldTint : null,
                                leadingWidget: isDownloading
                                    ? AnimatedDownloadingIcon(
                                        progress: downloadTask?.progress,
                                        color: expressiveAccent,
                                        size: 22,
                                        strokeWidth: 2.2,
                                      )
                                    : null,
                                label: isDownloading
                                    ? 'Cancel download'
                                    : isDownloaded
                                        ? 'Remove download'
                                        : 'Download',
                                primaryInk: primaryInk,
                                isDark: isDark,
                                onTap: () {
                                  HapticFeedback.selectionClick();
                                  final dlCtrl = ref
                                      .read(musicDownloadProvider.notifier);
                                  if (isDownloading && downloadTask != null) {
                                    dlCtrl.cancelDownload(downloadTask.trackId);
                                    return;
                                  }
                                  if (isDownloaded) {
                                    unawaited(
                                      dlCtrl
                                          .deleteDownload(track)
                                          .then((removed) {
                                        if (removed && context.mounted) {
                                          showTrackActionFeedback(
                                            context,
                                            'Removed "${context.musicTitle(track.title)}" from downloads.',
                                          );
                                        }
                                      }),
                                    );
                                    return;
                                  }
                                  unawaited(
                                    promptDownloadWithQualityPicker(
                                      context,
                                      ref,
                                      track,
                                    ),
                                  );
                                },
                              ),
                            if (MusicShareService.buildShareUrl(track).isNotEmpty)
                              _MoreFloatingMenuItem(
                                key: const Key('now_playing_more_copy_link'),
                                icon: Icons.link_rounded,
                                label: 'Copy link',
                                primaryInk: primaryInk,
                                isDark: isDark,
                                onTap: () => copyTrackLink(
                                  context,
                                  ref,
                                  track,
                                  onClose: onClose,
                                ),
                              ),
                            _MoreFloatingMenuItem(
                              key: const Key('now_playing_more_share'),
                              icon: Icons.ios_share_rounded,
                              classicSvg: ClassicSettingsIcons.shareUpload,
                              label: 'Share',
                              primaryInk: primaryInk,
                              isDark: isDark,
                              onTap: () async {
                                HapticFeedback.selectionClick();
                                final shareService =
                                    ref.read(musicShareServiceProvider);
                                onClose();
                                final res =
                                    await shareService.shareTrack(track);
                                if ((res.outcome ==
                                            ShareMusicOutcome
                                                .copiedToClipboard ||
                                        res.outcome ==
                                            ShareMusicOutcome.failed) &&
                                    context.mounted) {
                                  showTrackActionFeedback(
                                    context,
                                    res.feedbackMessage,
                                    isError: !res.isSuccess,
                                  );
                                }
                              },
                            ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

enum _PlayerGlyph {
  chevronDown,
  artworkFrame,
  bolt,
  moreVertical,
  heartOutline,
  heartFilled,
  microphone,
  queue,
  moon,
  alarmClock,
  shuffle,
  skipPreviousSolid,
  skipNextSolid,
  playSolid,
  pauseSolid,
  repeat,
  download,
  checkCircle,
  share,
}

/// Exact crisp vector icon painter mirroring the inline SVGs in `normal-player.js`.
class _PlayerSvgGlyph extends StatelessWidget {
  const _PlayerSvgGlyph(
    this.glyph, {
    required this.size,
    required this.color,
  });

  final _PlayerGlyph glyph;
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    if (context.tokens.isMinxM3e) {
      final iconData = switch (glyph) {
        _PlayerGlyph.chevronDown => Icons.keyboard_arrow_down_rounded,
        _PlayerGlyph.artworkFrame => Icons.photo_library_rounded,
        _PlayerGlyph.bolt => Icons.equalizer_rounded,
        _PlayerGlyph.moreVertical => Icons.more_vert_rounded,
        _PlayerGlyph.heartOutline => Icons.favorite_outline_rounded,
        _PlayerGlyph.heartFilled => Icons.favorite_rounded,
        _PlayerGlyph.microphone => Icons.lyrics_rounded,
        _PlayerGlyph.queue => Icons.queue_music_rounded,
        _PlayerGlyph.moon => Icons.bedtime_rounded,
        _PlayerGlyph.alarmClock => Icons.alarm_rounded,
        _PlayerGlyph.shuffle => Icons.shuffle_rounded,
        _PlayerGlyph.skipPreviousSolid => Icons.skip_previous_rounded,
        _PlayerGlyph.skipNextSolid => Icons.skip_next_rounded,
        _PlayerGlyph.playSolid => Icons.play_arrow_rounded,
        _PlayerGlyph.pauseSolid => Icons.pause_rounded,
        _PlayerGlyph.repeat => Icons.repeat_rounded,
        _PlayerGlyph.download => Icons.download_rounded,
        _PlayerGlyph.checkCircle => Icons.check_circle_rounded,
        _PlayerGlyph.share => Icons.ios_share_rounded,
      };
      return Icon(iconData, size: size * 1.12, color: color);
    }

    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _PlayerGlyphPainter(glyph: glyph, color: color),
      ),
    );
  }
}

class _PlayerGlyphPainter extends CustomPainter {
  const _PlayerGlyphPainter({
    required this.glyph,
    required this.color,
  });

  final _PlayerGlyph glyph;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;
    final k = s / 24.0;
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.05 * k
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final fill = Paint()
      ..color = color
      ..style = PaintingStyle.fill;

    switch (glyph) {
      case _PlayerGlyph.chevronDown:
        stroke.strokeWidth = 2.3 * k;
        final p = Path()
          ..moveTo(6 * k, 9 * k)
          ..lineTo(12 * k, 15 * k)
          ..lineTo(18 * k, 9 * k);
        canvas.drawPath(p, stroke);

      case _PlayerGlyph.artworkFrame:
        stroke.strokeWidth = 2.1 * k;
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(2 * k, 4 * k, 20 * k, 16 * k),
            Radius.circular(2.8 * k),
          ),
          stroke,
        );
        final tri = Path()
          ..moveTo(10 * k, 9 * k)
          ..lineTo(15.5 * k, 12 * k)
          ..lineTo(10 * k, 15 * k)
          ..close();
        canvas.drawPath(tri, fill);

      case _PlayerGlyph.bolt:
        stroke.strokeWidth = 2.2 * k;
        final bolt = Path()
          ..moveTo(13 * k, 2 * k)
          ..lineTo(3 * k, 14 * k)
          ..lineTo(12 * k, 14 * k)
          ..lineTo(11 * k, 22 * k)
          ..lineTo(21 * k, 10 * k)
          ..lineTo(12 * k, 10 * k)
          ..close();
        canvas.drawPath(bolt, stroke);

      case _PlayerGlyph.moreVertical:
        canvas.drawCircle(Offset(12 * k, 5 * k), 1.9 * k, fill);
        canvas.drawCircle(Offset(12 * k, 12 * k), 1.9 * k, fill);
        canvas.drawCircle(Offset(12 * k, 19 * k), 1.9 * k, fill);

      case _PlayerGlyph.heartOutline:
      case _PlayerGlyph.heartFilled:
        final heart = Path()
          ..moveTo(12 * k, 20.6 * k)
          ..cubicTo(
            12 * k,
            20.6 * k,
            3 * k,
            14.8 * k,
            3 * k,
            8.7 * k,
          )
          ..cubicTo(
            3 * k,
            5.4 * k,
            5.5 * k,
            3.3 * k,
            8.2 * k,
            3.3 * k,
          )
          ..cubicTo(
            10.0 * k,
            3.3 * k,
            11.3 * k,
            4.3 * k,
            12 * k,
            5.7 * k,
          )
          ..cubicTo(
            12.7 * k,
            4.3 * k,
            14.0 * k,
            3.3 * k,
            15.8 * k,
            3.3 * k,
          )
          ..cubicTo(
            18.5 * k,
            3.3 * k,
            21 * k,
            5.4 * k,
            21 * k,
            8.7 * k,
          )
          ..cubicTo(
            21 * k,
            14.8 * k,
            12 * k,
            20.6 * k,
            12 * k,
            20.6 * k,
          )
          ..close();
        if (glyph == _PlayerGlyph.heartFilled) {
          canvas.drawPath(heart, fill);
        } else {
          stroke.strokeWidth = 1.95 * k;
          canvas.drawPath(heart, stroke);
        }

      case _PlayerGlyph.microphone:
        stroke.strokeWidth = 2.0 * k;
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(9 * k, 1.5 * k, 6 * k, 11.5 * k),
            Radius.circular(3 * k),
          ),
          stroke,
        );
        canvas.drawArc(
          Rect.fromLTRB(5 * k, 5.5 * k, 19 * k, 18.5 * k),
          0.0,
          math.pi,
          false,
          stroke,
        );
        canvas.drawLine(Offset(12 * k, 18.5 * k), Offset(12 * k, 22.5 * k), stroke);
        canvas.drawLine(Offset(8.5 * k, 22.5 * k), Offset(15.5 * k, 22.5 * k), stroke);

      case _PlayerGlyph.queue:
        stroke.strokeWidth = 2.05 * k;
        canvas.drawLine(Offset(8 * k, 6 * k), Offset(21 * k, 6 * k), stroke);
        canvas.drawLine(Offset(8 * k, 12 * k), Offset(21 * k, 12 * k), stroke);
        canvas.drawLine(Offset(8 * k, 18 * k), Offset(21 * k, 18 * k), stroke);
        canvas.drawCircle(Offset(3.5 * k, 6 * k), 1.15 * k, fill);
        canvas.drawCircle(Offset(3.5 * k, 12 * k), 1.15 * k, fill);
        canvas.drawCircle(Offset(3.5 * k, 18 * k), 1.15 * k, fill);

      case _PlayerGlyph.moon:
        stroke.strokeWidth = 2.0 * k;
        final moon = Path()
          ..moveTo(20.5 * k, 13.0 * k)
          ..arcToPoint(
            Offset(11.0 * k, 3.5 * k),
            radius: Radius.circular(8.8 * k),
            largeArc: true,
            clockwise: true,
          )
          ..arcToPoint(
            Offset(20.5 * k, 13.0 * k),
            radius: Radius.circular(6.8 * k),
            clockwise: false,
          )
          ..close();
        canvas.drawPath(moon, stroke);

      case _PlayerGlyph.alarmClock:
        stroke.strokeWidth = 2.0 * k;
        canvas.drawCircle(Offset(12 * k, 13 * k), 7.6 * k, stroke);
        final hands = Path()
          ..moveTo(12 * k, 9 * k)
          ..lineTo(12 * k, 13 * k)
          ..lineTo(14.5 * k, 15 * k);
        canvas.drawPath(hands, stroke);
        canvas.drawLine(Offset(5 * k, 3.2 * k), Offset(2.2 * k, 6 * k), stroke);
        canvas.drawLine(Offset(19 * k, 3.2 * k), Offset(21.8 * k, 6 * k), stroke);

      case _PlayerGlyph.shuffle:
        stroke.strokeWidth = 2.0 * k;
        final a1 = Path()
          ..moveTo(16 * k, 3 * k)
          ..lineTo(21 * k, 3 * k)
          ..lineTo(21 * k, 8 * k);
        canvas.drawPath(a1, stroke);
        canvas.drawLine(Offset(4 * k, 20 * k), Offset(21 * k, 3 * k), stroke);
        final a2 = Path()
          ..moveTo(21 * k, 16 * k)
          ..lineTo(21 * k, 21 * k)
          ..lineTo(16 * k, 21 * k);
        canvas.drawPath(a2, stroke);
        canvas.drawLine(Offset(15 * k, 15 * k), Offset(21 * k, 21 * k), stroke);
        canvas.drawLine(Offset(4 * k, 4 * k), Offset(9 * k, 9 * k), stroke);

      case _PlayerGlyph.skipPreviousSolid:
        final tri = Path()
          ..moveTo(19 * k, 20 * k)
          ..lineTo(9 * k, 12 * k)
          ..lineTo(19 * k, 4 * k)
          ..close();
        canvas.drawPath(tri, fill);
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(5 * k, 4 * k, 2.6 * k, 16 * k),
            Radius.circular(1 * k),
          ),
          fill,
        );

      case _PlayerGlyph.skipNextSolid:
        final tri = Path()
          ..moveTo(5 * k, 4 * k)
          ..lineTo(15 * k, 12 * k)
          ..lineTo(5 * k, 20 * k)
          ..close();
        canvas.drawPath(tri, fill);
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(16.4 * k, 4 * k, 2.6 * k, 16 * k),
            Radius.circular(1 * k),
          ),
          fill,
        );

      case _PlayerGlyph.playSolid:
        final tri = Path()
          ..moveTo(7 * k, 4.5 * k)
          ..lineTo(20 * k, 12 * k)
          ..lineTo(7 * k, 19.5 * k)
          ..close();
        canvas.drawPath(tri, fill);

      case _PlayerGlyph.pauseSolid:
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(6.2 * k, 4.5 * k, 4.1 * k, 15 * k),
            Radius.circular(1.2 * k),
          ),
          fill,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(13.7 * k, 4.5 * k, 4.1 * k, 15 * k),
            Radius.circular(1.2 * k),
          ),
          fill,
        );

      case _PlayerGlyph.repeat:
        stroke.strokeWidth = 2.0 * k;
        final top = Path()
          ..moveTo(3 * k, 11 * k)
          ..lineTo(3 * k, 9 * k)
          ..quadraticBezierTo(3 * k, 5 * k, 7 * k, 5 * k)
          ..lineTo(21 * k, 5 * k);
        canvas.drawPath(top, stroke);
        final topArr = Path()
          ..moveTo(17 * k, 1.5 * k)
          ..lineTo(21 * k, 5 * k)
          ..lineTo(17 * k, 8.5 * k);
        canvas.drawPath(topArr, stroke);
        final bot = Path()
          ..moveTo(21 * k, 13 * k)
          ..lineTo(21 * k, 15 * k)
          ..quadraticBezierTo(21 * k, 19 * k, 17 * k, 19 * k)
          ..lineTo(3 * k, 19 * k);
        canvas.drawPath(bot, stroke);
        final botArr = Path()
          ..moveTo(7 * k, 15.5 * k)
          ..lineTo(3 * k, 19 * k)
          ..lineTo(7 * k, 22.5 * k);
        canvas.drawPath(botArr, stroke);

      case _PlayerGlyph.download:
        stroke.strokeWidth = 2.0 * k;
        canvas.drawLine(Offset(12 * k, 3.5 * k), Offset(12 * k, 15 * k), stroke);
        final head = Path()
          ..moveTo(7.5 * k, 10.8 * k)
          ..lineTo(12 * k, 15.3 * k)
          ..lineTo(16.5 * k, 10.8 * k);
        canvas.drawPath(head, stroke);
        final tray = Path()
          ..moveTo(4.5 * k, 16 * k)
          ..lineTo(4.5 * k, 19 * k)
          ..quadraticBezierTo(4.5 * k, 20.5 * k, 6 * k, 20.5 * k)
          ..lineTo(18 * k, 20.5 * k)
          ..quadraticBezierTo(19.5 * k, 20.5 * k, 19.5 * k, 19 * k)
          ..lineTo(19.5 * k, 16 * k);
        canvas.drawPath(tray, stroke);

      case _PlayerGlyph.checkCircle:
        stroke.strokeWidth = 2.0 * k;
        canvas.drawCircle(Offset(12 * k, 12 * k), 8.5 * k, stroke);
        final check = Path()
          ..moveTo(8.3 * k, 12.2 * k)
          ..lineTo(11.0 * k, 14.9 * k)
          ..lineTo(16.0 * k, 9.5 * k);
        canvas.drawPath(check, stroke);

      case _PlayerGlyph.share:
        stroke.strokeWidth = 2.0 * k;
        final left = Offset(6 * k, 12 * k);
        final topRight = Offset(17.8 * k, 6 * k);
        final bottomRight = Offset(17.8 * k, 18 * k);
        canvas.drawLine(
          Offset(8.3 * k, 10.8 * k),
          Offset(15.5 * k, 7.2 * k),
          stroke,
        );
        canvas.drawLine(
          Offset(8.3 * k, 13.2 * k),
          Offset(15.5 * k, 16.8 * k),
          stroke,
        );
        canvas.drawCircle(left, 2.7 * k, stroke);
        canvas.drawCircle(topRight, 2.7 * k, stroke);
        canvas.drawCircle(bottomRight, 2.7 * k, stroke);
    }
  }

  @override
  bool shouldRepaint(covariant _PlayerGlyphPainter old) {
    return old.glyph != glyph || old.color != color;
  }
}

/// The controls have already taken their natural height in the parent Column.
/// Paint under the status bar and slightly behind the title without moving
/// either the controls or their hit targets.
class _MixifyVideoSlot extends StatelessWidget {
  const _MixifyVideoSlot({
    super.key,
    required this.padding,
    required this.builder,
  });

  final EdgeInsets padding;
  final Widget Function(Size) builder;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final height = constraints.maxHeight + padding.top;
        final overlap = math.min(44.0, height * 0.08);
        final size = Size(
          constraints.maxWidth + padding.horizontal,
          height + overlap,
        );
        return Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned(
              top: -padding.top,
              left: -padding.left,
              width: size.width,
              height: size.height,
              child: MediaQuery(
                data: MediaQuery.of(context).copyWith(padding: padding),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    builder(size),
                    const _MixifyHeaderShade(),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _MixifyHeaderShade extends StatelessWidget {
  const _MixifyHeaderShade();

  @override
  Widget build(BuildContext context) {
    return const Positioned(
      top: 0,
      left: 0,
      right: 0,
      height: 132,
      child: IgnorePointer(
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0x76000000), Color(0x2A000000), Colors.transparent],
              stops: [0, 0.52, 1],
            ),
          ),
        ),
      ),
    );
  }
}

/// Compact `PLAYING FROM <album>` header displayed in both Classic player
/// styles (Default and Mixify).
class _ClassicPlayingFromHeader extends StatelessWidget {
  const _ClassicPlayingFromHeader({
    required this.track,
    required this.primaryInk,
    required this.mutedInk,
    required this.isMixify,
    required this.onTap,
    super.key,
  });

  final MediaTrack track;
  final Color primaryInk;
  final Color mutedInk;
  final bool isMixify;
  final VoidCallback onTap;

  String _resolveOrigin(BuildContext context) {
    final album = track.album.trim();
    if (album.isNotEmpty) return album;
    if (track.isLive || track.provider == TrackProvider.radio) {
      return 'Live Radio';
    }
    if (track.provider == TrackProvider.local) return 'Local Library';
    final artist = track.artist.trim();
    if (artist.isNotEmpty) return context.musicArtist(artist);
    return 'Up Next';
  }

  @override
  Widget build(BuildContext context) {
    final origin = _resolveOrigin(context);
    final shadows = isMixify
        ? const [
            Shadow(
              color: Color(0x88000000),
              blurRadius: 8,
              offset: Offset(0, 1),
            ),
          ]
        : null;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: isMixify
              ? Colors.white.withAlpha(18)
              : primaryInk.withAlpha(12),
          borderRadius: BorderRadius.circular(999),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            context.tokens.isClassic && !isMixify ? const ClassicBloom(size: 16)
                : Icon(
              Icons.album_rounded,
              size: 12,
              color: mutedInk,
            ),
            const SizedBox(width: 5),
            Flexible(
              child: Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: 'Playing from ',
                      style: context.text.labelSmall?.copyWith(
                        color: mutedInk,
                        fontSize: 10.8,
                        fontWeight: FontWeight.w500,
                        shadows: shadows,
                      ),
                    ),
                    TextSpan(
                      text: origin,
                      style: context.text.labelSmall?.copyWith(
                        color: primaryInk.withAlpha(224),
                        fontSize: 10.8,
                        fontWeight: FontWeight.w600,
                        shadows: shadows,
                      ),
                    ),
                  ],
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Lightweight Classic player cover stage (replaces the removed Vinyl/Artwork
/// Studio stage). In Default style renders the rounded album cover card with
/// drop shadow; in Mixify style acts as a transparent interactive hero surface
/// over [GluedCoverBlurBackdrop].
class _ClassicCoverStage extends StatefulWidget {
  const _ClassicCoverStage({
    required this.track,
    required this.size,
    required this.showCoverCard,
    required this.isDark,
    required this.onTogglePlayPause,
    required this.onSkipNext,
    required this.onSkipPrevious,
    required this.onDoubleTapFavorite,
    required this.doubleTapAction,
    required this.swipeToSkipEnabled,
    required this.onDoubleTapSeek,
  });

  final MediaTrack track;
  final double size;
  final bool showCoverCard;
  final bool isDark;
  final VoidCallback onTogglePlayPause;
  final VoidCallback onSkipNext;
  final VoidCallback onSkipPrevious;
  final VoidCallback onDoubleTapFavorite;
  final PlayerDoubleTapAction doubleTapAction;
  final bool swipeToSkipEnabled;
  final void Function(bool isRightHalf) onDoubleTapSeek;

  @override
  State<_ClassicCoverStage> createState() => _ClassicCoverStageState();
}

class _ClassicCoverStageState extends State<_ClassicCoverStage> {
  double _dragDx = 0;

  void _handleDoubleTapDown(TapDownDetails details) {
    switch (widget.doubleTapAction) {
      case PlayerDoubleTapAction.favorite:
        widget.onDoubleTapFavorite();
      case PlayerDoubleTapAction.seek:
        widget.onDoubleTapSeek(details.localPosition.dx >= widget.size * 0.5);
      case PlayerDoubleTapAction.playPause:
        widget.onTogglePlayPause();
      case PlayerDoubleTapAction.off:
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final expressive = MinxPalette.isExpressive(context);
    final radius = expressive ? 28.0 : 18.0;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onDoubleTapDown: _handleDoubleTapDown,
      onDoubleTap: () {},
      onHorizontalDragUpdate: widget.swipeToSkipEnabled
          ? (d) => setState(() => _dragDx = (_dragDx + d.delta.dx).clamp(-90.0, 90.0))
          : null,
      onHorizontalDragEnd: widget.swipeToSkipEnabled
          ? (d) {
              final vx = d.primaryVelocity ?? 0;
              if (_dragDx < -44 || vx < -420) {
                HapticFeedback.selectionClick();
                widget.onSkipNext();
              } else if (_dragDx > 44 || vx > 420) {
                HapticFeedback.selectionClick();
                widget.onSkipPrevious();
              }
              setState(() => _dragDx = 0);
            }
          : null,
      onHorizontalDragCancel:
          _dragDx != 0 ? () => setState(() => _dragDx = 0) : null,
      child: widget.showCoverCard
          ? Transform.translate(
              offset: Offset(_dragDx * 0.35, 0),
              child: FullPlayerCoverSlot(
                borderRadius: radius,
                child: Container(
                  key: const Key('classic_default_cover_card'),
                  width: widget.size,
                  height: widget.size,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(radius),
                    boxShadow: expressive ? null : [
                      BoxShadow(
                        color: Colors.black.withAlpha(widget.isDark ? 128 : 54),
                        blurRadius: 32,
                        spreadRadius: -4,
                        offset: const Offset(0, 16),
                      ),
                    ],
                  ),
                  child: TrackArtwork(
                    imageUrl: widget.track.artworkUrl,
                    localPath: widget.track.localCoverPath,
                    seed: widget.track.accentSeed,
                    size: widget.size,
                    radius: radius,
                    isLive: widget.track.isLive,
                  ),
                ),
              ),
            )
          : SizedBox(
              key: const Key('classic_mixify_hero_surface'),
              width: widget.size,
              height: widget.size,
            ),
    );
  }
}

/// Floating frosted-glass Style picker popover for Classic player
/// (`Default` vs `Mixify`).
class _ClassicStyleSheet extends ConsumerWidget {
  const _ClassicStyleSheet({
    required this.atmosphere,
    required this.accent,
    required this.onClose,
    super.key,
  });

  final CoverAtmosphere atmosphere;
  final Color accent;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final current = ref.watch(
      appSettingsProvider.select((s) => s.classicPlayerStyle),
    );
    const modalRadius = BorderRadius.all(Radius.circular(16));
    final screenSize = MediaQuery.sizeOf(context);
    final safePad = MediaQuery.paddingOf(context);
    final usableH = screenSize.height - safePad.top - safePad.bottom;
    final modalWidth = math.min(400.0, screenSize.width - 36.0);
    final maxModalHeight = math.max(
      260.0,
      math.min(math.min(usableH * 0.84, 650.0), usableH - 40.0),
    );

    final fg = isDark ? Colors.white : const Color(0xFF0E1015);
    final muted =
        isDark ? Colors.white.withAlpha(162) : const Color(0xFF565863);
    final hairline =
        isDark ? Colors.white.withAlpha(24) : Colors.black.withAlpha(18);
    final baseTheme = Theme.of(context);

    return ConstrainedBox(
      constraints: BoxConstraints(
        maxWidth: modalWidth,
        maxHeight: maxModalHeight,
      ),
      child: RepaintBoundary(
        child: Container(
          key: const Key('now_playing_style_modal'),
          width: modalWidth,
          decoration: BoxDecoration(
            borderRadius: modalRadius,
            boxShadow: [
              BoxShadow(
                color: Colors.black.withAlpha(isDark ? 96 : 26),
                blurRadius: 34,
                spreadRadius: -2,
                offset: const Offset(0, 14),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: modalRadius,
            child: BackdropFilter(
              filter: ui.ImageFilter.blur(sigmaX: 28, sigmaY: 28),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: modalRadius,
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: isDark
                        ? [
                            const Color(0xFF222832).withAlpha(132),
                            const Color(0xFF151922).withAlpha(150),
                          ]
                        : [
                            Colors.white.withAlpha(176),
                            const Color(0xFFF5F6FA).withAlpha(192),
                          ],
                  ),
                  border: Border.all(
                    color: isDark
                        ? Colors.white.withAlpha(42)
                        : Colors.black.withAlpha(18),
                    width: 0.75,
                  ),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(
                      child: SingleChildScrollView(
                        physics: const ClampingScrollPhysics(),
                        padding: const EdgeInsets.fromLTRB(18, 20, 18, 16),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            SizedBox(
                              width: double.infinity,
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    'Style',
                                    textAlign: TextAlign.center,
                                    style: baseTheme.textTheme.titleLarge
                                        ?.copyWith(
                                      color: fg,
                                      fontWeight: FontWeight.w600,
                                      fontSize: 18.5,
                                      letterSpacing: -0.25,
                                    ),
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    current.subtitle,
                                    textAlign: TextAlign.center,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style:
                                        baseTheme.textTheme.bodySmall?.copyWith(
                                      color: muted,
                                      fontSize: 12.5,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 16),
                            Row(
                              children: [
                                for (final style
                                    in ClassicPlayerStyle.values) ...[
                                  if (style != ClassicPlayerStyle.values.first)
                                    const SizedBox(width: 10),
                                  Expanded(
                                    child: _ClassicStyleOptionCard(
                                      key: Key(
                                        'classic_style_option_${style.id}',
                                      ),
                                      style: style,
                                      selected: current == style,
                                      accent: accent,
                                      fg: fg,
                                      muted: muted,
                                      hairline: hairline,
                                      isDark: isDark,
                                      onTap: () {
                                        HapticFeedback.selectionClick();
                                        unawaited(
                                          ref
                                              .read(
                                                appSettingsProvider.notifier,
                                              )
                                              .setClassicPlayerStyle(style),
                                        );
                                      },
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                    Divider(
                      height: 0.65,
                      thickness: 0.65,
                      color: hairline,
                    ),
                    Material(
                      type: MaterialType.transparency,
                      child: InkWell(
                        key: const Key('classic_style_close_button'),
                        splashColor: fg.withAlpha(20),
                        highlightColor: fg.withAlpha(12),
                        onTap: () {
                          HapticFeedback.selectionClick();
                          onClose();
                        },
                        child: SizedBox(
                          width: double.infinity,
                          height: 52,
                          child: Center(
                            child: Text(
                              'Done',
                              style: baseTheme.textTheme.titleMedium?.copyWith(
                                color: fg,
                                fontSize: 16.5,
                                fontWeight: FontWeight.w600,
                                letterSpacing: -0.1,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ClassicStyleOptionCard extends StatelessWidget {
  const _ClassicStyleOptionCard({
    required this.style,
    required this.selected,
    required this.accent,
    required this.fg,
    required this.muted,
    required this.hairline,
    required this.isDark,
    required this.onTap,
    super.key,
  });

  final ClassicPlayerStyle style;
  final bool selected;
  final Color accent;
  final Color fg;
  final Color muted;
  final Color hairline;
  final bool isDark;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isMixify = style == ClassicPlayerStyle.mixify;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOutCubic,
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          color: selected
              ? accent.withAlpha(isDark ? 30 : 22)
              : (isDark
                  ? Colors.white.withAlpha(10)
                  : Colors.black.withAlpha(6)),
          border: Border.all(
            color: selected ? accent.withAlpha(isDark ? 165 : 150) : hairline,
            width: selected ? 1.3 : 0.85,
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Mini layout thumbnail preview
            Container(
              height: 82,
              width: double.infinity,
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(11),
                color: isMixify
                    ? const Color(0xFF141824)
                    : (isDark
                        ? const Color(0xFF141219)
                        : const Color(0xFFECEEF4)),
                border: Border.all(color: hairline, width: 0.7),
              ),
              child: isMixify
                  ? Stack(
                      fit: StackFit.expand,
                      children: [
                        Positioned(
                          top: 0,
                          left: 0,
                          right: 0,
                          height: 52,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                                colors: [
                                  accent.withAlpha(185),
                                  const Color(0xFF4F46E5).withAlpha(165),
                                ],
                              ),
                            ),
                          ),
                        ),
                        Positioned.fill(
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [
                                  Colors.transparent,
                                  const Color(0xFF12141E).withAlpha(220),
                                  const Color(0xFF0B0D14),
                                ],
                                stops: const [0.34, 0.70, 1.0],
                              ),
                            ),
                          ),
                        ),
                        Positioned(
                          left: 8,
                          right: 8,
                          bottom: 8,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Container(
                                height: 4,
                                width: 42,
                                decoration: BoxDecoration(
                                  color: Colors.white.withAlpha(220),
                                  borderRadius: BorderRadius.circular(2),
                                ),
                              ),
                              const SizedBox(height: 5),
                              Container(
                                height: 2.5,
                                width: double.infinity,
                                decoration: BoxDecoration(
                                  color: Colors.white.withAlpha(90),
                                  borderRadius: BorderRadius.circular(2),
                                ),
                              ),
                              const SizedBox(height: 6),
                              Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Container(
                                    width: 11,
                                    height: 11,
                                    decoration: const BoxDecoration(
                                      color: Colors.white,
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    )
                  : Padding(
                      padding: const EdgeInsets.all(8),
                      child: Column(
                        children: [
                          Container(
                            width: 34,
                            height: 34,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(6),
                              gradient: LinearGradient(
                                colors: [
                                  accent.withAlpha(165),
                                  accent.withAlpha(85),
                                ],
                              ),
                            ),
                          ),
                          const Spacer(),
                          Container(
                            height: 3,
                            width: 44,
                            decoration: BoxDecoration(
                              color: fg.withAlpha(140),
                              borderRadius: BorderRadius.circular(2),
                            ),
                          ),
                          const SizedBox(height: 5),
                          Container(
                            width: 10,
                            height: 10,
                            decoration: BoxDecoration(
                              color: accent,
                              shape: BoxShape.circle,
                            ),
                          ),
                        ],
                      ),
                    ),
            ),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Flexible(
                  child: Text(
                    style.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.text.labelLarge?.copyWith(
                      color: selected ? accent : fg,
                      fontWeight: FontWeight.w700,
                      fontSize: 12.8,
                    ),
                  ),
                ),
                if (selected) ...[
                  const SizedBox(width: 4),
                  Icon(Icons.check_circle_rounded, size: 13.5, color: accent),
                ],
              ],
            ),
            const SizedBox(height: 2),
            Text(
              style.subtitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: context.text.bodySmall?.copyWith(
                color: muted,
                fontSize: 10.2,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
