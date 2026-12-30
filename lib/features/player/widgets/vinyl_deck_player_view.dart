import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/models/music_style.dart';
import '../../../core/audio/audio_engine_ffi.dart';
import '../../../core/audio/audio_output_service.dart';
import '../../../core/audio/skift_audio_controller.dart';
import '../../../core/models/audio_fx_state.dart';
import '../../../core/models/lyrics_document.dart';
import '../../../core/models/media_track.dart';
import '../../../core/models/player_appearance.dart';
import '../../../core/providers/skift_providers.dart';
import '../../../core/services/window_focus_service.dart';
import '../../../core/theme/cover_color_extractor.dart';
import '../../../core/theme/skift_theme.dart';
import '../../../shared/widgets/inline_svg_icons.dart';
import '../../../shared/widgets/jigg_icon.dart';
import '../../../shared/widgets/marquee_text.dart';
import '../../../shared/widgets/minx_m3e_player_kit.dart';
import '../../../shared/widgets/track_artwork.dart';
import '../../../shared/widgets/tyfs_icons.dart';
import '../../visualizer/ncs_visualizer_state.dart';
import '../../visualizer/widgets/now_playing_ncs_stage.dart';
import 'ambient_artwork_mesh.dart';
import 'connect_device_sheet.dart';
import 'signal_path_sheet.dart';
import 'video_stage.dart';
import 'player_wave_math.dart';
import 'player_artwork_boundary.dart';
import 'vinyl_cadence.dart';
import 'vinyl_spectrum.dart';
import 'vinyl_design_studio_modal.dart';
import 'vinyl_disc_designs_painter.dart';
import '../player_visibility.dart';
import 'vinyl_player_svg_icons.dart';

/// Full-screen Vinyl Deck music player appearance:
/// - Deep obsidian canvas with sweeping luminous neon ribbons
/// - Edge-cropped glossy 12" vinyl with micro-grooves, stationary specular
///   sheen, rotating center album artwork, and neon stylus rim glow
/// - Animated brushed-metal tonearm + counterweight + headshell with contact flare
/// - Right-side floating frosted-glass 6-action sidebar pill (spin lock, more,
///   favorite, rewind 10s, play/pause, forward 10s)
/// - Playing-from context pill, live synced lyric preview line, animated bar
///   visualizer + glowing scrubber, real stream telemetry, neon-ring play/pause,
///   3-slot frosted glass bottom dock, and Hi-Res Lossless footer badge
class VinylDeckPlayerView extends ConsumerStatefulWidget {
  const VinylDeckPlayerView({
    required this.track,
    required this.playback,
    required this.controller,
    required this.fx,
    required this.atmosphere,
    required this.adaptiveColorEnabled,
    required this.isFav,
    required this.isVideoStageActive,
    required this.ncsVisualizer,
    required this.showDoubleTapHeart,
    required this.onToggleFavorite,
    required this.onOpenAppearancePicker,
    required this.onOpenMore,
    required this.onOpenLyrics,
    required this.onOpenFx,
    required this.onOpenQueue,
    required this.onOpenVisualizerSettings,
    this.onOpenArtist,
    super.key,
  });

  final MediaTrack track;
  final PlaybackState playback;
  final SkiftAudioController controller;
  final AudioFxState fx;
  final CoverAtmosphere atmosphere;
  final bool adaptiveColorEnabled;
  final bool isFav;
  final bool isVideoStageActive;
  final NcsVisualizerSettings ncsVisualizer;
  final bool showDoubleTapHeart;
  final void Function({bool showBurst}) onToggleFavorite;
  final VoidCallback onOpenAppearancePicker;
  final VoidCallback onOpenMore;
  final VoidCallback onOpenLyrics;
  final VoidCallback onOpenFx;
  final VoidCallback onOpenQueue;
  final VoidCallback onOpenVisualizerSettings;
  final VoidCallback? onOpenArtist;

  @override
  ConsumerState<VinylDeckPlayerView> createState() =>
      _VinylDeckPlayerViewState();
}

class _VinylArtistChevron extends StatelessWidget {
  const _VinylArtistChevron({required this.size, required this.color});

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(painter: _VinylArtistChevronPainter(color)),
    );
  }
}

class _VinylArtistChevronPainter extends CustomPainter {
  const _VinylArtistChevronPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final path = Path()
      ..moveTo(size.width * 0.35, size.height * 0.22)
      ..lineTo(size.width * 0.68, size.height * 0.5)
      ..lineTo(size.width * 0.35, size.height * 0.78);
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _VinylArtistChevronPainter oldDelegate) =>
      oldDelegate.color != color;
}

class _VinylDeckPlayerViewState extends ConsumerState<VinylDeckPlayerView>
    with TickerProviderStateMixin, WidgetsBindingObserver {
  static const double _secondsPerScratchRevolution = 5.0;
  final _cadence = VinylCadence();
  final _sidebarGeometry = _SidebarGeometry();
  bool _stageVisible = true;
  double _sidebarPhase = 0;

  ui.Image? _meshImage;
  String _meshTrackKey = '';

  late final Ticker _masterTicker;
  late final AnimationController _tonearmController;
  late final AnimationController _sidebarController;
  late final CurvedAnimation _sidebarAnimation;
  final _sidebarPulse = ValueNotifier<double>(0);
  bool _sidebarExpanded = true;
  final _discAnchor = DiscPlaybackAnchor();
  VinylSpectrum? _spectrum;

  VinylSpectrum _spectrumFor(int seed) {
    final current = _spectrum;
    if (current != null && current.seed == seed) return current;
    return _spectrum = VinylSpectrum(seed);
  }
  final ValueNotifier<double> _discAngleNotifier = ValueNotifier<double>(0.0);
  final ValueNotifier<double> _tonearmSpinNotifier = ValueNotifier<double>(0.0);
  final ValueNotifier<double> _throttledDriftNotifier = ValueNotifier<double>(0.0);
  final ValueNotifier<double> _throttledVizNotifier = ValueNotifier<double>(0.0);
  final ValueNotifier<int> _lyricsClockNotifier = ValueNotifier<int>(0);
  late final Animation<double> _throttledVizAnimation =
      Animation<double>.fromValueListenable(_throttledVizNotifier);
  final ValueNotifier<double> _scratchProgressNotifier =
      ValueNotifier<double>(-1.0);
  final ValueNotifier<double> _scratchImpulseNotifier =
      ValueNotifier<double>(0.0);
  double _vizPhase = 0.0;
  double _driftPhase = 0.0;
  bool _cachedSpinEnabled = true;
  bool _cachedReduceMotion = false;
  bool _cachedAtmosphereFx = true;
  bool _cachedHasArcLyrics = false;
  VinylDeckSpeed _cachedDeckSpeed = VinylDeckSpeed.drift;
  bool _isAppForeground = true;
  bool _hasWindowFocus = true;

  double _angularVelocity = 0.0;
  bool _isScratching = false;
  double _lastTouchAngle = 0.0;
  double _accumulatedScratchRadians = 0.0;
  Duration _scratchStartPosition = Duration.zero;

  bool get _canAnimate => _stageVisible && _isAppForeground && _hasWindowFocus;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final life = WidgetsBinding.instance.lifecycleState;
    _isAppForeground = life == null || life == AppLifecycleState.resumed;
    _hasWindowFocus = AppWindowFocus.instance.hasFocus;
    AppWindowFocus.instance.hasFocusListenable
        .addListener(_onWindowFocusChanged);
    _masterTicker = createTicker(_onMasterTick);
    _tonearmController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 520),
      value: widget.playback.isPlaying ? 1.0 : 0.0,
    );
    final initialSettings = ref.read(appSettingsProvider);
    _cachedAtmosphereFx = initialSettings.vinylDeckAtmosphereFx;
    _sidebarExpanded = initialSettings.vinylDeckSidebarExpanded;
    _sidebarController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 340),
      reverseDuration: const Duration(milliseconds: 280),
      value: _sidebarExpanded ? 1.0 : 0.0,
    );
    _sidebarAnimation = CurvedAnimation(
      parent: _sidebarController,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    );
    _loadMeshFor(widget.track);
  }

  void _loadMeshFor(MediaTrack track) {
    final key = AmbientArtworkMeshGenerator.cacheKeyFor(track);
    _meshTrackKey = key;
    final cached = AmbientArtworkMeshGenerator.peekCached(track);
    if (cached != null) {
      _meshImage = cached;
      return;
    }
    unawaited(
      AmbientArtworkMeshGenerator.resolve(track).then((img) {
        if (!mounted || _meshTrackKey != key || img == null) return;
        setState(() => _meshImage = img);
      }),
    );
  }

  void _onWindowFocusChanged() {
    final nextFocus = AppWindowFocus.instance.hasFocus;
    if (nextFocus == _hasWindowFocus) return;
    _hasWindowFocus = nextFocus;
    _syncAnimations(
      _cachedSpinEnabled,
      _cachedReduceMotion,
      _cachedDeckSpeed,
      _cachedAtmosphereFx,
      _cachedHasArcLyrics,
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final nextForeground = state == AppLifecycleState.resumed;
    if (nextForeground == _isAppForeground) return;
    _isAppForeground = nextForeground;
    _syncAnimations(
      _cachedSpinEnabled,
      _cachedReduceMotion,
      _cachedDeckSpeed,
      _cachedAtmosphereFx,
      _cachedHasArcLyrics,
    );
  }

  @override
  void didUpdateWidget(covariant VinylDeckPlayerView oldWidget) {
    super.didUpdateWidget(oldWidget);
    final nextMeshKey = AmbientArtworkMeshGenerator.cacheKeyFor(widget.track);
    if (nextMeshKey != _meshTrackKey) {
      _loadMeshFor(widget.track);
    }
    final playing = widget.playback.isPlaying;
    if (playing != oldWidget.playback.isPlaying) {
      if (playing) {
        _tonearmController.forward();
      } else {
        _tonearmController.reverse();
      }
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    AppWindowFocus.instance.hasFocusListenable
        .removeListener(_onWindowFocusChanged);
    _masterTicker.dispose();
    _tonearmController.dispose();
    _sidebarAnimation.dispose();
    _sidebarController.dispose();
    _sidebarPulse.dispose();
    _discAngleNotifier.dispose();
    _tonearmSpinNotifier.dispose();
    _throttledDriftNotifier.dispose();
    _throttledVizNotifier.dispose();
    _lyricsClockNotifier.dispose();
    _scratchProgressNotifier.dispose();
    _scratchImpulseNotifier.dispose();
    super.dispose();
  }

  void _setSidebarExpanded(bool expanded) {
    if (_sidebarExpanded == expanded) return;
    HapticFeedback.selectionClick();
    _sidebarExpanded = expanded;
    unawaited(
      ref
          .read(appSettingsProvider.notifier)
          .setVinylDeckSidebarExpanded(expanded),
    );
    if (_cachedReduceMotion) {
      _sidebarController.value = expanded ? 1.0 : 0.0;
    } else if (expanded) {
      _sidebarController.forward();
    } else {
      _sidebarController.reverse();
    }
  }

  void _toggleSidebar() => _setSidebarExpanded(!_sidebarExpanded);

  Color _resolveNeonAccent({
    required bool isMinimal,
    required SkiftThemeTokens tokens,
  }) {
    // Adaptive Player Theme always takes priority over Minimal Theme so enabling
    // Adaptive Player Theme visibly adapts Vinyl Deck glow & backdrop to cover art.
    if (widget.adaptiveColorEnabled && !widget.atmosphere.isDefault) {
      final hsl = HSLColor.fromColor(widget.atmosphere.glowColor);
      if (hsl.saturation >= 0.07) {
        return HSLColor.fromAHSL(
          1.0,
          hsl.hue,
          (hsl.saturation * 1.28).clamp(0.68, 0.96),
          0.60,
        ).toColor();
      }
      final topHsl = HSLColor.fromColor(widget.atmosphere.darkTop);
      if (topHsl.saturation >= 0.06) {
        return HSLColor.fromAHSL(
          1.0,
          topHsl.hue,
          (topHsl.saturation * 1.3).clamp(0.55, 0.90),
          0.62,
        ).toColor();
      }
      return const Color(0xFFE6E8F2);
    }
    if (isMinimal) return const Color(0xFFFFFFFF);
    return tokens.accent;
  }

  double _targetMotorOmega(
    bool spinEnabled,
    bool reduceMotion,
    VinylDeckSpeed deckSpeed,
  ) {
    if (!spinEnabled || reduceMotion || !widget.playback.isPlaying) {
      return 0.0;
    }
    final speedMul = widget.track.isLive
        ? 1.0
        : (widget.fx.masterBypass ? 1.0 : widget.fx.speed).clamp(0.5, 2.0);
    return 2 * math.pi * deckSpeed.revolutionsPerSecond * speedMul;
  }

  void _syncAnimations(
    bool spinEnabled,
    bool reduceMotion,
    VinylDeckSpeed deckSpeed,
    bool atmosphereFxEnabled,
    bool hasArcLyrics,
  ) {
    _cachedSpinEnabled = spinEnabled;
    _cachedReduceMotion = reduceMotion;
    _cachedDeckSpeed = deckSpeed;
    _cachedAtmosphereFx = atmosphereFxEnabled;
    _cachedHasArcLyrics = hasArcLyrics;
    if (!widget.playback.isPlaying || reduceMotion) _angularVelocity = 0;
    if (reduceMotion) _scratchImpulseNotifier.value = 0;
    if (_needsMaster) {
      if (!_masterTicker.isActive) {
        _cadence.reset();
        _masterTicker.start();
      }
    } else if (_masterTicker.isActive) {
      _masterTicker.stop();
    }
  }

  bool get _needsMaster =>
      _canAnimate &&
      !_cachedReduceMotion &&
      (widget.playback.isPlaying ||
          (!_isScratching && _scratchImpulseNotifier.value != 0));

  void _onMasterTick(Duration elapsed) {
    if (!_needsMaster) {
      _masterTicker.stop();
      return;
    }
    final tick = _cadence.advance(elapsed);
    if (tick == null) return;
    final dt = tick.seconds;
    // Finger movement writes directly to the angle and tonearm notifiers.
    // Only the residual kick is driven by the scheduler after release.
    if (!_isScratching && _scratchImpulseNotifier.value != 0) {
      final kick = _scratchImpulseNotifier.value * math.exp(-10 * dt);
      _scratchImpulseNotifier.value = kick.abs() > 0.0005 ? kick : 0;
    }
    if (!widget.playback.isPlaying) {
      if (!_needsMaster) _masterTicker.stop();
      return;
    }

    final special = widget.isVideoStageActive || widget.ncsVisualizer.enabled;
    if (!special && !_isScratching) {
      final target = _targetMotorOmega(
        _cachedSpinEnabled, _cachedReduceMotion, _cachedDeckSpeed,
      );
      final damping = target > 0 ? 5.2 : 3.2;
      _angularVelocity +=
          (target - _angularVelocity) * (1 - math.exp(-damping * dt));
      if (target == 0 && _angularVelocity.abs() < 0.015) {
        _angularVelocity = 0;
      }
      if (_angularVelocity != 0) {
        _discAngleNotifier.value =
            (_discAngleNotifier.value + _angularVelocity * dt) % (2 * math.pi * 1000);
      }
    }

    _vizPhase = (_vizPhase + dt / 1.6) % 1.0;
    if (tick.visualizer) {
      _throttledVizNotifier.value = _vizPhase;
      if (_cachedHasArcLyrics && !special) {
        _lyricsClockNotifier.value =
            SchedulerBinding.instance.currentSystemFrameTimeStamp.inMicroseconds;
      }
    }

    final drift = _cachedAtmosphereFx && !special;
    if (drift) _driftPhase = (_driftPhase + dt / 28) % 1.0;
    _sidebarPhase = (_sidebarPhase + dt / 3.5) % 1.0;
    if (tick.ambient) {
      if (drift) _throttledDriftNotifier.value = _driftPhase;
      _tonearmSpinNotifier.value = _discAngleNotifier.value;
      _sidebarPulse.value = 1 - (_sidebarPhase * 2 - 1).abs();
    }
  }

  static double _unwrapAngleDelta(double current, double previous) {
    var delta = current - previous;
    while (delta > math.pi) {
      delta -= 2 * math.pi;
    }
    while (delta < -math.pi) {
      delta += 2 * math.pi;
    }
    return delta;
  }

  String _formatClock(Duration d) {
    final totalSec = d.inSeconds.clamp(0, 35999);
    final mins = totalSec ~/ 60;
    final secs = totalSec % 60;
    return '$mins:${secs.toString().padLeft(2, '0')}';
  }

  ({String tag, String label}) _buildDeckContextPill({
    required VinylDeckSpeed deckSpeed,
    required bool spinEnabled,
  }) {
    final t = widget.track;
    if (t.isLive) {
      return (
        tag: 'ON AIR',
        label: t.artist.isNotEmpty ? context.musicArtist(t.artist) : context.musicTitle(t.title),
      );
    }

    final queue = widget.playback.queue;
    final idx = widget.playback.queueIndex;
    if (queue.length > 1 && idx >= 0 && idx + 1 < queue.length) {
      final next = queue[idx + 1];
      final nextLabel = next.artist.trim().isNotEmpty
          ? '${context.musicTitle(next.title)} · ${context.musicArtist(next.artist)}'
          : context.musicTitle(next.title);
      return (tag: 'UP NEXT', label: nextLabel);
    }

    final album = t.album.trim();
    if (album.isNotEmpty && album.toLowerCase() != t.title.trim().toLowerCase()) {
      return (tag: 'ALBUM', label: album);
    }

    if (queue.length > 1 && idx >= 0) {
      return (tag: 'QUEUE', label: 'Track ${idx + 1} of ${queue.length}');
    }

    return (
      tag: 'ON DECK',
      label: spinEnabled
          ? '${deckSpeed.rpmLabel} · ${deckSpeed.caption}'
          : 'Platter Locked',
    );
  }

  String _buildStreamTelemetryLine(AudioEngineTelemetry telemetry) {
    return formatDynamicAudioSpecRow(
      telemetry,
      activeStream: widget.playback.activeStream,
      track: widget.track,
      quality: widget.fx.quality,
    );
  }

  bool _isLosslessOrHiRes() {
    final stream = widget.playback.activeStream;
    if (stream != null) {
      return stream.isHiRes || stream.isLossless;
    }
    return widget.fx.quality == StreamQuality.hires ||
        widget.fx.quality == StreamQuality.lossless;
  }

  String _buildFooterBadgeLabel(AudioEngineTelemetry telemetry) {
    return formatOutputPathLabel(telemetry);
  }

  @override
  Widget build(BuildContext context) {
    final vinylCfg = ref.watch(
      appSettingsProvider.select(
        (s) => (
          minimalColorScheme: s.minimalColorScheme,
          vinylDeckSpinEnabled: s.vinylDeckSpinEnabled,
          vinylDeckFullCover: s.vinylDeckFullCover,
          vinylDeckAtmosphereFx: s.vinylDeckAtmosphereFx,
          vinylDeckBackgroundStyle: s.vinylDeckBackgroundStyle,
          vinylDeckFlashingLyrics: s.vinylDeckFlashingLyrics,
          vinylDeckReduceGlow: s.vinylDeckReduceGlow,
          showVisualizer: s.vinylDeckShowVisualizer,
          vinylDeckSpeed: s.vinylDeckSpeed,
          vinylTonearmStyle: s.vinylTonearmStyle,
          vinylDiscDesign: s.vinylDeckDiscDesign,
          customMediaPath: s.vinylDeckCustomMediaPath,
          customMediaKind: s.vinylDeckCustomMediaKind,
          customMediaOpacity: s.vinylDeckCustomMediaOpacity,
          customMediaSpins: s.vinylDeckCustomMediaSpins,
          customMediaRevision: s.vinylDeckCustomMediaRevision,
          showFormatBadges: s.miscShowAudioFormatBadges,
          reduceMotion: s.reduceMotion,
        ),
      ),
    );
    final rawMinimal = context.tokens.isMinimal || vinylCfg.minimalColorScheme;
    // When Adaptive Player Theme is enabled, honor cover-art adaptation instead
    // of letting Minimal Monochrome override the Vinyl Deck palette.
    final isMinimal = rawMinimal && !widget.adaptiveColorEnabled;
    final spinEnabled = vinylCfg.vinylDeckSpinEnabled;
    final fullCoverEnabled = vinylCfg.vinylDeckFullCover;
    final atmosphereFxEnabled = vinylCfg.vinylDeckAtmosphereFx;
    final bgStyle = vinylCfg.vinylDeckBackgroundStyle;
    final liquidGlassBg = bgStyle.isGlass;
    final flashingLyricsEnabled = vinylCfg.vinylDeckFlashingLyrics;
    final reduceGlow = vinylCfg.vinylDeckReduceGlow;
    final glowScale = resolveVinylDeckGlowScale(reduceGlow: reduceGlow);
    final deckSpeed = vinylCfg.vinylDeckSpeed;
    final tonearmStyle = vinylCfg.vinylTonearmStyle;
    final discDesign = vinylCfg.vinylDiscDesign;
    final reduceMotion = vinylCfg.reduceMotion;
    final playerVolume = ref.watch(
      audioControllerProvider.select((s) => s.playerVolume),
    );
    // Watch only static display fields of AudioEngineTelemetry so 1 Hz native
    // counters (`framesDelivered`, `feedbackHz`, etc.) never rebuild the whole deck.
    ref.watch(
      audioEngineProvider.select(
        (t) => (
          t.outputMode,
          t.deviceName,
          t.codecName,
          t.sourceSampleRate,
          t.sourceBitDepth,
          t.bitrateKbps,
          t.outputSampleRate,
          t.outputBitDepth,
          t.isBitPerfectActive,
          t.bitPerfectEnabled,
          t.isHardwareVolume,
          t.hardwareVolumeSupported,
          t.hardwareVolumePercent,
        ),
      ),
    );
    final audioTelemetry = ref.read(audioEngineProvider);
    final audioEngineCtrl = ref.read(audioEngineProvider.notifier);
    final vinylLyricsDoc =
        ref.watch(activeTrackLyricsProvider(widget.track)).valueOrNull;
    final hasVinylArcLyrics = flashingLyricsEnabled &&
        hasDisplayableVinylLyrics(
          vinylLyricsDoc,
          isLive: widget.track.isLive,
        );
    final tokens = context.tokens;
    final neonAccent = _resolveNeonAccent(isMinimal: isMinimal, tokens: tokens);
    final neonSoft = isMinimal
        ? const Color(0xFFF2F2F7)
        : Color.lerp(neonAccent, Colors.white, 0.36)!;
    final neonDeep = isMinimal
        ? const Color(0xFF282830)
        : (widget.adaptiveColorEnabled && !widget.atmosphere.isDefault
            ? Color.lerp(widget.atmosphere.darkTop, neonAccent, 0.32)!
            : Color.lerp(neonAccent, tokens.canvas, 0.64)!);

    _stageVisible = TickerMode.valuesOf(context).enabled;
    final resumedAngle = _discAnchor.update(
      visible: _stageVisible,
      trackId: widget.track.id,
      position: widget.controller.positionListenable.value,
      angle: _discAngleNotifier.value,
      radiansPerSecond: spinEnabled && !reduceMotion
          ? 2 * math.pi * deckSpeed.revolutionsPerSecond
          : 0.0,
    );
    if (resumedAngle != null) {
      _discAngleNotifier.value = resumedAngle;
      _tonearmSpinNotifier.value = resumedAngle;
      _cadence.reset();
      _angularVelocity = _targetMotorOmega(
        spinEnabled, reduceMotion, deckSpeed,
      );
    }

    _syncAnimations(
      spinEnabled,
      reduceMotion,
      deckSpeed,
      atmosphereFxEnabled,
      hasVinylArcLyrics,
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final fullW = constraints.maxWidth;
        final fullH = constraints.maxHeight;
        final mediaPad = MediaQuery.paddingOf(context);
        final safeTop = mediaPad.top;
        final safeBottom = mediaPad.bottom;
        final safeLeft = mediaPad.left;
        final safeRight = mediaPad.right;
        final isSplitLayout = fullW > fullH || fullW >= 600;
        final isCompactHeight = fullH < 700;
        final isTinyHeight = fullH < 640;
        final isShortLandscape = isSplitLayout && fullH < 430;
        final usableW = math.max(1.0, fullW - safeLeft - safeRight);
        final usableH = math.max(1.0, fullH - safeTop - safeBottom);

        // Responsive turntable geometry:
        // - Landscape / Wide mobile: FULL uncropped vinyl disc centered in the
        //   left half, with all controls ergonomically arranged on the right.
        // - Portrait mobile: Iconic edge-cropped top vinyl with adaptive scaling
        //   down to compact 320x568 / 360x640 screens without overflow.
        final double leftPaneW;
        final double discDiameter;
        final double discRadius;
        final Offset discCenter;
        final Offset pivotCenter;
        final double? arcLeftLimit;
        final double? arcRightLimit;

        final expandVinyl = !vinylCfg.showFormatBadges;
        final sidebarCompact = isShortLandscape || isCompactHeight;
        final sidebarWidth = sidebarCompact ? 52.0 : 56.0;
        final sidebarHeight = sidebarCompact ? 218.0 : 290.0;
        final showSpecialStage =
            widget.isVideoStageActive || widget.ncsVisualizer.enabled;
        final double splitPaneGap;
        final double splitSidebarClearance;
        final double portraitTopIconsRight;
        final double portraitHorizPad;
        final double portraitConsoleRightInset;
        final double armScale;
        final double sidebarTop;

        if (isSplitLayout) {
          final isLandscape = fullW > fullH;
          portraitTopIconsRight = 14.0;
          portraitHorizPad = 20.0;
          portraitConsoleRightInset = 20.0;
          splitPaneGap =
              usableW >= 900 ? 28.0 : (usableW >= 680 ? 20.0 : 14.0);
          splitSidebarClearance =
              showSpecialStage ? 18.0 : (usableW >= 760 ? 74.0 : 66.0);
          leftPaneW = isLandscape
              ? (usableW * 0.47).clamp(
                  180.0,
                  math.min(usableW * 0.50, 620.0),
                )
              : (usableW * 0.48).clamp(180.0, usableW * 0.50);
          final discLeftPad = isShortLandscape
              ? 10.0
              : (usableW >= 900 ? 28.0 : (leftPaneW < 340 ? 14.0 : 18.0));
          final tonearmRightRoom = isShortLandscape
              ? 34.0
              : (usableW >= 900 ? 66.0 : (leftPaneW < 340 ? 40.0 : 50.0));
          final discTopPad = isShortLandscape ? 10.0 : 24.0;
          final discBottomPad = hasVinylArcLyrics
              ? (isShortLandscape ? 30.0 : 44.0)
              : (isShortLandscape ? 12.0 : 24.0);
          final maxDiamW = math.max(
            120.0,
            leftPaneW - discLeftPad - tonearmRightRoom,
          );
          final maxDiamH = math.max(
            120.0,
            usableH - discTopPad - discBottomPad,
          );
          final rawDiam = math.min(maxDiamW, maxDiamH);
          discDiameter = (expandVinyl ? rawDiam : rawDiam * 0.96).clamp(
            120.0,
            expandVinyl ? 560.0 : 520.0,
          );
          discRadius = discDiameter / 2.0;
          armScale = resolveVinylTonearmScale(discRadius);
          final pivotOuterR = 33.0 * armScale;
          final cwTop = 52.0 * armScale;
          final cwRight = 29.0 * armScale;
          final usableDiscBandW =
              math.max(1.0, leftPaneW - discLeftPad - tonearmRightRoom);
          final usableDiscBandH =
              math.max(1.0, usableH - discTopPad - discBottomPad);
          discCenter = Offset(
            safeLeft + discLeftPad + usableDiscBandW * 0.5,
            safeTop + discTopPad + usableDiscBandH * 0.5,
          );
          final maxPivotX =
              safeLeft + leftPaneW - math.max(pivotOuterR, cwRight) - 4.0;
          final minPivotX = math.min(
            maxPivotX,
            discCenter.dx + discRadius * 0.78,
          );
          final desiredPivotX = discCenter.dx + discRadius * 1.06;
          final minPivotY =
              safeTop + cwTop + (isShortLandscape ? 2.0 : 8.0);
          pivotCenter = Offset(
            desiredPivotX.clamp(minPivotX, maxPivotX),
            math.max(minPivotY, discCenter.dy - discRadius * 0.64),
          );
          arcLeftLimit = safeLeft + 12.0;
          arcRightLimit = safeLeft + leftPaneW - 4.0;
          sidebarTop = safeTop + 4.0;
        } else {
          leftPaneW = fullW;
          splitPaneGap = 0.0;
          splitSidebarClearance = 0.0;
          portraitTopIconsRight = fullW >= 410 ? 18.0 : 14.0;
          portraitHorizPad =
              fullW < 350 ? 14.0 : (fullW >= 480 ? 28.0 : 20.0);
          final portraitConsoleMaxW =
              math.min(520.0, fullW - portraitHorizPad * 2.0);
          portraitConsoleRightInset =
              math.max(portraitHorizPad, (fullW - portraitConsoleMaxW) * 0.5);
          final topIconsBottom = safeTop + 46.0;
          final topIconsLeft = fullW - portraitTopIconsRight - 122.0;

          // Compute exact lower-console top & scrubber Y from active sections so
          // the vinyl disc, curved lyrics, and right sidebar never collide on any
          // portrait phone or large phablet height.
          final headerBlockH =
              isTinyHeight ? 72.0 : (isCompactHeight ? 80.0 : 90.0);
          final scrubberGap =
              isTinyHeight ? 7.0 : (isCompactHeight ? 10.0 : 14.0);
          final vizBlockH = vinylCfg.showVisualizer
              ? ((isTinyHeight ? 24.0 : (isCompactHeight ? 32.0 : 38.0)) + 6.0)
              : 0.0;
          const scrubberH = 26.0;
          final telemetryBlockH = vinylCfg.showFormatBadges
              ? ((isTinyHeight ? 4.0 : (isCompactHeight ? 6.0 : 8.0)) + 20.0)
              : 0.0;
          final consoleGap =
              isTinyHeight ? 7.0 : (isCompactHeight ? 10.0 : 14.0);
          final consoleRowH = showSpecialStage
              ? (isTinyHeight ? 52.0 : (isCompactHeight ? 58.0 : 64.0))
              : ((isTinyHeight || fullW < 350) ? 62.0 : 68.0);
          final navGap =
              isTinyHeight ? 8.0 : (isCompactHeight ? 12.0 : 16.0);
          final navH = isTinyHeight ? 38.0 : 44.0;
          final footerBlockH = vinylCfg.showFormatBadges
              ? ((isTinyHeight ? 5.0 : (isCompactHeight ? 8.0 : 10.0)) + 24.0)
              : 0.0;
          final consoleBottomInset = math.max(8.0, safeBottom + 4.0);
          final actualConsoleH = headerBlockH +
              scrubberGap +
              vizBlockH +
              scrubberH +
              telemetryBlockH +
              consoleGap +
              consoleRowH +
              navGap +
              navH +
              footerBlockH;
          final consoleTopY = fullH - consoleBottomInset - actualConsoleH;
          final scrubberTopY =
              consoleTopY + headerBlockH + scrubberGap + vizBlockH;
          final lyricsReserve =
              hasVinylArcLyrics ? (isCompactHeight ? 28.0 : 34.0) : 12.0;
          final availableVinylH =
              math.max(140.0, (consoleTopY - lyricsReserve) - safeTop);

          final discCenterX = fullW * (fullW >= 410 ? 0.098 : 0.114);
          final maxRadiusBySidebar = math.max(
            60.0,
            (fullW - sidebarWidth - 22.0) - discCenterX,
          );
          final maxDiameterByWidth = fullW * (expandVinyl ? 1.42 : 1.34);
          final maxDiameterByHeight =
              availableVinylH * (expandVinyl ? 1.30 : 1.24);
          var resolvedDiameter = math
              .min(
                maxRadiusBySidebar * 2.0,
                math.min(maxDiameterByWidth, maxDiameterByHeight),
              )
              .clamp(120.0, 680.0);
          var resolvedRadius = resolvedDiameter / 2.0;
          var maxCenterY = consoleTopY - lyricsReserve - resolvedRadius;
          var minCenterY =
              safeTop + resolvedRadius * (expandVinyl ? 0.40 : 0.44);
          var resolvedCenterY = maxCenterY
              .clamp(minCenterY, math.max(minCenterY, maxCenterY))
              .toDouble();

          // Keep the vinyl outer rim cleanly clear of the top-right utility icons
          // (Vinyl Design Studio / Appearance / More) on standard & larger phones.
          final dyAtTopIcons = topIconsBottom - resolvedCenterY;
          if (fullW >= 385 && dyAtTopIcons.abs() < resolvedRadius) {
            final maxDxAtIcons = math.max(
              40.0,
              (topIconsLeft - 8.0) - discCenterX,
            );
            final maxRadiusForIcons = math.sqrt(
              maxDxAtIcons * maxDxAtIcons + dyAtTopIcons * dyAtTopIcons,
            );
            if (resolvedRadius > maxRadiusForIcons &&
                maxRadiusForIcons >= 150.0) {
              resolvedRadius = maxRadiusForIcons;
              resolvedDiameter = resolvedRadius * 2.0;
              maxCenterY = consoleTopY - lyricsReserve - resolvedRadius;
              minCenterY =
                  safeTop + resolvedRadius * (expandVinyl ? 0.40 : 0.44);
              resolvedCenterY = maxCenterY
                  .clamp(minCenterY, math.max(minCenterY, maxCenterY))
                  .toDouble();
            }
          }

          discDiameter = resolvedDiameter;
          discRadius = resolvedRadius;
          discCenter = Offset(discCenterX, resolvedCenterY);

          armScale = resolveVinylTonearmScale(discRadius);
          final pivotOuterR = 33.0 * armScale;
          final cwTop = 52.0 * armScale;
          final cwRight = 29.0 * armScale;
          final pivotRightMargin = math.max(
            pivotOuterR + 8.0,
            cwRight + 10.0,
          );
          final maxPivotX = fullW - pivotOuterR - 6.0;
          final minPivotX = math.min(
            maxPivotX,
            discCenter.dx + discRadius * 0.84,
          );
          final minPivotY =
              topIconsBottom + cwTop + (isTinyHeight ? 2.0 : 10.0);
          final maxPivotY = math.max(
            minPivotY,
            discCenter.dy - (isTinyHeight ? 16.0 : 32.0),
          );
          final desiredPivotY = math.max(
            minPivotY,
            math.min(
              discCenter.dy - discRadius * 0.34,
              safeTop + usableH * 0.165,
            ),
          );
          pivotCenter = Offset(
            (fullW - pivotRightMargin).clamp(minPivotX, maxPivotX),
            desiredPivotY.clamp(minPivotY, maxPivotY),
          );
          arcLeftLimit = null;
          arcRightLimit = null;

          // Position right-edge sidebar cleanly between the tonearm gimbal base
          // above and the scrubber row below across all portrait heights.
          final minSidebarTop = math.max(
            safeTop + 96.0,
            pivotCenter.dy +
                pivotOuterR +
                (isTinyHeight ? 10.0 : (isCompactHeight ? 18.0 : 24.0)),
          );
          final maxSidebarTop = math.max(
            minSidebarTop,
            scrubberTopY -
                sidebarHeight -
                (isTinyHeight ? 4.0 : (isCompactHeight ? 6.0 : 12.0)),
          );
          final desiredSidebarTop = scrubberTopY -
              sidebarHeight -
              (isTinyHeight ? 6.0 : (isCompactHeight ? 8.0 : 18.0));
          sidebarTop = desiredSidebarTop
              .clamp(minSidebarTop, maxSidebarTop)
              .toDouble();
        }

        // Shared lower-console widgets reused across Portrait & Left-Vinyl Split layouts
        Widget buildVisualizerAndScrubber({required double vizHeight}) {
          return Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (vinylCfg.showVisualizer) ...[
                RepaintBoundary(
                  key: const Key('vinyl_sonic_visualizer'),
                  child: SizedBox(
                    height: vizHeight,
                    width: double.infinity,
                    child: CustomPaint(
                      painter: _VinylCenterVisualizerPainter(
                        pulseAnimation: _throttledVizAnimation,
                        spectrum: _spectrumFor(
                          widget.track.id.hashCode ^ widget.track.accentSeed,
                        ),
                        isPlaying: widget.playback.isPlaying && !reduceMotion,
                        neonAccent: neonAccent,
                        neonSoft: neonSoft,
                        isMinimal: isMinimal,
                        glowScale: glowScale,
                      ),
                    ),
                  ),
                ),
                SizedBox(height: isShortLandscape ? 3 : 6),
              ],
              RepaintBoundary(
                child: ValueListenableBuilder<Duration>(
                  valueListenable: PlayerVisibility.positionOf(
                    context,
                    widget.controller.positionListenable,
                  ),
                  builder: (context, livePos, _) {
                    final totalMs = widget.playback.duration.inMilliseconds;
                    final progress = totalMs > 0
                        ? (livePos.inMilliseconds / totalMs).clamp(0.0, 1.0)
                        : 0.0;
                    return Row(
                      children: [
                        ConstrainedBox(
                          constraints: const BoxConstraints(minWidth: 36),
                          child: Text(
                            widget.track.isLive
                                ? 'ON AIR'
                                : _formatClock(livePos),
                            style: SkiftTheme.mono(
                              color: Colors.white.withAlpha(182),
                              size: 11,
                              weight: FontWeight.w500,
                            ),
                          ),
                        ),
                        Expanded(
                          child: context.tokens.isMinxM3e
                              ? Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                  ),
                                  child: MinxM3eWavyScrubber(
                                    key: const Key('vinyl_neon_scrubber'),
                                    progress:
                                        widget.track.isLive ? 1.0 : progress,
                                    isLive: widget.track.isLive,
                                    isPlaying: widget.playback.isPlaying,
                                    reduceMotion: reduceMotion,
                                    activeColor: MinxM3ePlayerPalette.playFill(
                                      context,
                                      accent: neonAccent,
                                      forceDark: true,
                                    ),
                                    trackColor: Colors.white.withAlpha(46),
                                    forceDark: true,
                                    height: 26,
                                    onSeekFraction: (f) {
                                      if (totalMs > 0) {
                                        unawaited(
                                          widget.controller.seek(
                                            Duration(
                                              milliseconds:
                                                  (totalMs * f).round(),
                                            ),
                                          ),
                                        );
                                      }
                                    },
                                  ),
                                )
                              : _NeonGlowScrubber(
                                  key: const Key('vinyl_neon_scrubber'),
                                  progress:
                                      widget.track.isLive ? 1.0 : progress,
                                  isLive: widget.track.isLive,
                                  isPlaying: widget.playback.isPlaying &&
                                      !reduceMotion,
                                  waveAnimation: _throttledVizAnimation,
                                  neonAccent: neonAccent,
                                  neonSoft: neonSoft,
                                  glowScale: glowScale,
                                  onSeekFraction: (f) {
                                    if (totalMs > 0) {
                                      unawaited(
                                        widget.controller.seek(
                                          Duration(
                                            milliseconds:
                                                (totalMs * f).round(),
                                          ),
                                        ),
                                      );
                                    }
                                  },
                                ),
                        ),
                        ConstrainedBox(
                          constraints: const BoxConstraints(minWidth: 36),
                          child: Builder(
                            builder: (context) {
                              final showTotal = ref.watch(
                                appSettingsProvider.select(
                                  (s) => s.playerShowTotalDuration,
                                ),
                              );
                              final remSec = (widget.playback.duration.inSeconds -
                                      livePos.inSeconds)
                                  .clamp(0, 35999);
                              final rightText = widget.track.isLive
                                  ? 'LIVE'
                                  : (showTotal
                                      ? _formatClock(widget.playback.duration)
                                      : '-${_formatClock(Duration(seconds: remSec))}');
                              return GestureDetector(
                                key: const Key('vinyl_duration_toggle'),
                                behavior: HitTestBehavior.opaque,
                                onTap: widget.track.isLive
                                    ? null
                                    : () {
                                        HapticFeedback.selectionClick();
                                        ref
                                            .read(appSettingsProvider.notifier)
                                            .togglePlayerShowTotalDuration();
                                      },
                                child: Text(
                                  rightText,
                                  textAlign: TextAlign.right,
                                  style: SkiftTheme.mono(
                                    color: Colors.white.withAlpha(182),
                                    size: 11,
                                    weight: FontWeight.w500,
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
            ],
          );
        }

        Widget buildStreamTelemetry() {
          const emerald = Color(0xFF4ADE80);
          final bitPerfectActive = audioTelemetry.isBitPerfectActive;
          return Center(
            child: GestureDetector(
              key: const Key('vinyl_stream_telemetry_row'),
              behavior: HitTestBehavior.opaque,
              onTap: () {
                HapticFeedback.selectionClick();
                SignalPathSheet.show(context);
              },
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (bitPerfectActive) ...[
                      VinylPlayerSvgIcon(
                        VinylPlayerGlyph.bitPerfect,
                        key: const Key('vinyl_bit_perfect_spec_icon'),
                        color: emerald,
                        size: 13.5,
                        glowColor: glowScale > 0.05 ? emerald : null,
                        glowBlur: 6 * (0.45 + 0.55 * glowScale),
                      ),
                      const SizedBox(width: 6),
                    ] else ...[
                      VinylPlayerSvgIcon(
                        VinylPlayerGlyph.audioPulse,
                        color: Colors.white.withAlpha(168),
                        size: 13,
                      ),
                      const SizedBox(width: 6),
                    ],
                    Flexible(
                      child: Text(
                        _buildStreamTelemetryLine(audioTelemetry),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: context.text.bodySmall?.copyWith(
                          fontSize: 11,
                          letterSpacing: 0.15,
                          color: bitPerfectActive
                              ? Colors.white.withAlpha(224)
                              : Colors.white.withAlpha(158),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        }

        Widget buildShuffleButton({double buttonWidth = 46}) {
          return _VinylTransportButton(
            key: const Key('now_playing_shuffle_button'),
            semanticLabel: widget.playback.isShuffled
                ? 'Disable shuffle'
                : 'Enable shuffle',
            active: widget.playback.isShuffled,
            accent: neonAccent,
            width: buttonWidth,
            onTap: () {
              HapticFeedback.selectionClick();
              widget.controller.toggleShuffle();
            },
            child: VinylPlayerSvgIcon(
              VinylPlayerGlyph.shuffle,
              size: isShortLandscape ? 20 : 21,
              color: widget.playback.isShuffled
                  ? neonSoft
                  : Colors.white.withAlpha(212),
              glowColor: widget.playback.isShuffled
                  ? neonAccent.withAlpha((125 * glowScale).round())
                  : null,
              glowBlur: widget.playback.isShuffled ? 10 * glowScale : 0,
            ),
          );
        }

        Widget buildRepeatButton({double buttonWidth = 46}) {
          return _VinylRepeatButton(
            key: const Key('now_playing_repeat_button'),
            repeatMode: widget.playback.repeatMode,
            accent: neonAccent,
            accentSoft: neonSoft,
            isMinimal: isMinimal,
            glowScale: glowScale,
            compact: isShortLandscape,
            width: buttonWidth,
            onTap: () {
              HapticFeedback.selectionClick();
              widget.controller.cycleRepeatMode();
            },
          );
        }

        Widget buildPrimaryTransport({
          required double playSize,
          required double skipSize,
        }) {
          return Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              buildShuffleButton(),
              _VinylTransportButton(
                key: const Key('now_playing_prev_button'),
                semanticLabel: 'Previous track',
                active: false,
                accent: neonAccent,
                onTap: () {
                  HapticFeedback.selectionClick();
                  widget.controller.skipPrevious();
                },
                child: VinylPlayerSvgIcon(
                  VinylPlayerGlyph.skipPrevious,
                  size: skipSize,
                  color: Colors.white,
                ),
              ),
              _VinylNeonRingPlayButton(
                key: const Key('now_playing_play_pause'),
                isPlaying: widget.playback.isPlaying,
                isBuffering: widget.playback.isBuffering,
                neonAccent: neonAccent,
                neonSoft: neonSoft,
                isMinimal: isMinimal,
                glowScale: glowScale,
                size: playSize,
                onTap: () {
                  HapticFeedback.mediumImpact();
                  widget.controller.togglePlayPause();
                },
              ),
              _VinylTransportButton(
                key: const Key('now_playing_next_button'),
                semanticLabel: 'Next track',
                active: false,
                accent: neonAccent,
                onTap: () {
                  HapticFeedback.selectionClick();
                  widget.controller.skipNext();
                },
                child: VinylPlayerSvgIcon(
                  VinylPlayerGlyph.skipNext,
                  size: skipSize,
                  color: Colors.white,
                ),
              ),
              buildRepeatButton(),
            ],
          );
        }

        // Portrait Vinyl Deck console row: Mechanical Volume Fader (with Fixed
        // 100% Bit-Perfect lock or UAC 2.0 Feature Unit hardware volume routing)
        // + dedicated Bit-Perfect & Signal Path / USB DAC hardware pills flanked by Shuffle & Repeat.
        Widget buildTurntableConsoleRow({required bool compact}) {
          final sideBtnW = fullW < 350 ? 36.0 : 42.0;
          return Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              buildShuffleButton(buttonWidth: sideBtnW),
              SizedBox(width: fullW < 350 ? 4 : 6),
              Expanded(
                child: _VinylTurntableDeckStrip(
                  key: const Key('vinyl_turntable_console_strip'),
                  volume: playerVolume,
                  telemetry: audioTelemetry,
                  neonAccent: neonAccent,
                  neonSoft: neonSoft,
                  isMinimal: isMinimal,
                  glowScale: glowScale,
                  compact: compact,
                  onVolumeChanged: (nextVol) {
                    unawaited(widget.controller.setPlayerVolume(nextVol));
                  },
                  onHardwareVolumeChanged: (percent) {
                    audioEngineCtrl.setHardwareVolume(percent);
                  },
                  onToggleMute: () {
                    HapticFeedback.selectionClick();
                    unawaited(widget.controller.toggleMute());
                  },
                ),
              ),
              SizedBox(width: fullW < 350 ? 4 : 6),
              buildRepeatButton(buttonWidth: sideBtnW),
            ],
          );
        }

        Widget buildFooterBadge() {
          return Center(
            child: _AudioOutputFooterPill(
              key: const Key('vinyl_hires_footer_badge'),
              telemetry: audioTelemetry,
              label: _buildFooterBadgeLabel(audioTelemetry),
              isLosslessOrHiRes: _isLosslessOrHiRes(),
              glowScale: glowScale,
              onTap: () {
                HapticFeedback.selectionClick();
                SignalPathSheet.show(context);
              },
            ),
          );
        }

        return Stack(
          key: const Key('vinyl_deck_player_root'),
          fit: StackFit.expand,
          children: [
            // 0a. Standalone Clear/Frosted Liquid Glass Backdrop:
            //     Blur is baked ONCE inside a static RepaintBoundary via ImageFiltered
            //     (zero per-frame full-screen BackdropFilter GPU blur passes!) and
            //     drifted smoothly via hardware Transform.translate at ~0.05ms/frame.
            if (liquidGlassBg)
              Positioned.fill(
                child: ClipRect(
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      // Standalone living background canvas with one-time cached optical blur
                      Positioned.fill(
                        child: KeyedSubtree(
                          key: const Key('vinyl_clear_liquid_glass_canvas'),
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              ColoredBox(
                                color: Color.lerp(
                                  const Color(0xFF090B10),
                                  neonDeep,
                                  0.48,
                                )!,
                              ),
                              // Pre-baked 32x32 CPU mesh texture (1 bilinear draw call,
                              // zero ImageFiltered blur FBO & zero stacked full-screen RadialGradients).
                              Positioned.fill(
                                child: RepaintBoundary(
                                  child: Stack(
                                    fit: StackFit.expand,
                                    children: [
                                      CustomPaint(
                                        key: const Key(
                                          'vinyl_clear_liquid_glass_blur',
                                        ),
                                        painter: AmbientMeshBackdropPainter(
                                          meshImage: _meshImage,
                                          seamY: 0,
                                          fallbackTop: widget.adaptiveColorEnabled &&
                                                  !widget.atmosphere.isDefault
                                              ? widget.atmosphere.glowColor
                                              : neonAccent.withAlpha(110),
                                          fallbackBottom: neonDeep,
                                        ),
                                      ),
                                      ColoredBox(
                                        color: Colors.black.withAlpha(
                                          bgStyle.canvasScrimAlpha,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      // Static Liquid Glass optical tint & specular sheen (painted ONCE)
                      Positioned.fill(
                        child: RepaintBoundary(
                          child: DecoratedBox(
                            key: const Key('vinyl_clear_liquid_glass_backdrop'),
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                                colors: [
                                  Colors.white.withAlpha(bgStyle.topAlpha),
                                  (isMinimal
                                          ? const Color(0xFF0E1114)
                                          : Color.lerp(
                                              const Color(0xFF0E1114),
                                              neonAccent,
                                              0.14,
                                            )!)
                                      .withAlpha(bgStyle.bodyAlpha),
                                  Colors.white.withAlpha(bgStyle.bottomAlpha),
                                ],
                                stops: const [0.0, 0.52, 1.0],
                              ),
                            ),
                            child: KeyedSubtree(
                              key: Key('vinyl_bg_style_${bgStyle.id}'),
                              child: Stack(
                                fit: StackFit.expand,
                                children: [
                                  // Top specular liquid glass highlight sheen
                                  IgnorePointer(
                                    child: DecoratedBox(
                                      decoration: BoxDecoration(
                                        gradient: LinearGradient(
                                          begin: Alignment.topCenter,
                                          end: Alignment.bottomCenter,
                                          colors: [
                                            Colors.white.withAlpha(
                                              bgStyle.specularAlpha,
                                            ),
                                            Colors.transparent,
                                          ],
                                          stops: const [0.0, 0.28],
                                        ),
                                      ),
                                    ),
                                  ),
                                  // Subtle vinyl-centered luminous refractive aura
                                  IgnorePointer(
                                    child: DecoratedBox(
                                      decoration: BoxDecoration(
                                        gradient: RadialGradient(
                                          center: Alignment(
                                            ((discCenter.dx /
                                                            math.max(
                                                              1.0,
                                                              fullW,
                                                            )) *
                                                        2.0 -
                                                    1.0)
                                                .clamp(-1.0, 1.0),
                                            ((discCenter.dy /
                                                            math.max(
                                                              1.0,
                                                              fullH,
                                                            )) *
                                                        2.0 -
                                                    1.0)
                                                .clamp(-1.0, 1.0),
                                          ),
                                          radius: 0.95,
                                          colors: [
                                            neonAccent.withAlpha(
                                              (26 * glowScale)
                                                  .round()
                                                  .clamp(8, 30),
                                            ),
                                            Colors.transparent,
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                  IgnorePointer(
                                    child: DecoratedBox(
                                      decoration: BoxDecoration(
                                        gradient: LinearGradient(
                                          begin: Alignment.topCenter,
                                          end: Alignment.bottomCenter,
                                          colors: [
                                            Colors.transparent,
                                            Colors.black.withAlpha(56),
                                          ],
                                          stops: const [0.60, 1.0],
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
                      if (atmosphereFxEnabled &&
                          !reduceMotion &&
                          !showSpecialStage)
                        Positioned.fill(
                          child: IgnorePointer(
                            child: CustomPaint(
                              painter: _VinylNostalgicGlintsPainter(
                                driftAnimation: _throttledDriftNotifier,
                                neonAccent: neonAccent,
                                isMinimal: isMinimal,
                                glowScale: glowScale,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              )
            else ...[
              Positioned.fill(
                child: ClipRect(
                  key: const Key('vinyl_nostalgic_backdrop'),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      // Static darkroom base fill
                      ColoredBox(
                        color: widget.adaptiveColorEnabled &&
                                !widget.atmosphere.isDefault
                            ? widget.atmosphere.darkBottom
                            : (isMinimal
                                ? const Color(0xFF060608)
                                : const Color(0xFF07050A)),
                      ),
                      // Oversized pre-baked gradient texture gliding seamlessly via hardware Transform
                      ValueListenableBuilder<double>(
                        valueListenable: _throttledDriftNotifier,
                        builder: (context, driftValue, child) {
                          final animate = atmosphereFxEnabled &&
                              !reduceMotion &&
                              !showSpecialStage;
                          final theta = animate
                              ? driftValue * math.pi * 2.0
                              : 0.75;
                          final dx = animate ? math.cos(theta) * 26.0 : 0.0;
                          final dy = animate ? math.sin(theta) * 20.0 : 0.0;
                          return Transform.translate(
                            offset: Offset(dx, dy),
                            child: child,
                          );
                        },
                        child: Transform.scale(
                          scale: 1.18,
                          child: RepaintBoundary(
                            child: CustomPaint(
                              painter: _VinylNostalgicGradientTexturePainter(
                                neonAccent: neonAccent,
                                neonDeep: neonDeep,
                                discCenter: discCenter,
                                discRadius: discRadius,
                                isMinimal: isMinimal,
                                glowScale: glowScale,
                                adaptiveAtmosphere:
                                    widget.adaptiveColorEnabled &&
                                            !widget.atmosphere.isDefault
                                        ? widget.atmosphere
                                        : null,
                              ),
                            ),
                          ),
                        ),
                      ),
                      // Ultra-lightweight seamless anamorphic wisps & 4-point vintage glints
                      // (no full-screen RepaintBoundary FBO: avoids a 10+ MB animated bitmap cache)
                      if (atmosphereFxEnabled &&
                          !reduceMotion &&
                          !showSpecialStage)
                        CustomPaint(
                          painter: _VinylNostalgicGlintsPainter(
                            driftAnimation: _throttledDriftNotifier,
                            neonAccent: neonAccent,
                            isMinimal: isMinimal,
                            glowScale: glowScale,
                          ),
                        ),
                    ],
                  ),
                ),
              ),

              // 0b. Static Cached 35mm Film Grain, Acoustic Rings, Vinyl Rim Halo & Darkroom Vignette
              //     (paints once per theme/size change -> 0.0ms per-frame cost; 1:1 aligned to discCenter)
              Positioned.fill(
                child: IgnorePointer(
                  child: RepaintBoundary(
                    key: const Key('vinyl_nostalgic_film_overlay'),
                    child: CustomPaint(
                      painter: _VinylNostalgicFilmOverlayPainter(
                        neonAccent: neonAccent,
                        discCenter: discCenter,
                        discRadius: discRadius,
                        isMinimal: isMinimal,
                        glowScale: glowScale,
                        adaptiveAtmosphere: widget.adaptiveColorEnabled &&
                                !widget.atmosphere.isDefault
                            ? widget.atmosphere
                            : null,
                      ),
                    ),
                  ),
                ),
              ),
            ],

            // 1. Interactive Vinyl Turntable + Tonearm (full-disc left in split, edge-cropped top in portrait)
            if (!showSpecialStage)
              Positioned.fill(
                child: _EdgeVinylTurntableLayer(
                  track: widget.track,
                  viewportSize: Size(fullW, fullH),
                  discCenter: discCenter,
                  discRadius: discRadius,
                  pivotCenter: pivotCenter,
                  armScale: armScale,
                  neonAccent: neonAccent,
                  neonSoft: neonSoft,
                  isMinimal: isMinimal,
                  glowScale: glowScale,
                  fullCoverEnabled: fullCoverEnabled,
                  discDesign: discDesign,
                  customMediaPath: vinylCfg.customMediaPath,
                  customMediaKind: vinylCfg.customMediaKind,
                  customMediaOpacity: vinylCfg.customMediaOpacity,
                  customMediaSpins: vinylCfg.customMediaSpins,
                  customMediaRevision: vinylCfg.customMediaRevision,
                  reduceMotion: reduceMotion,
                  isFullDisc: isSplitLayout,
                  angleNotifier: _discAngleNotifier,
                  tonearmSpinNotifier: _tonearmSpinNotifier,
                  tonearmAnimation: _tonearmController,
                  tonearmStyle: tonearmStyle,
                  positionListenable: PlayerVisibility.positionOf(
                    context,
                    widget.controller.positionListenable,
                  ),
                  durationMs: widget.playback.duration.inMilliseconds,
                  scratchProgressListenable: _scratchProgressNotifier,
                  scratchImpulseListenable: _scratchImpulseNotifier,
                  isPlaying: widget.playback.isPlaying,
                  showDoubleTapHeart: widget.showDoubleTapHeart,
                  onTapTogglePlay: () {
                    HapticFeedback.selectionClick();
                    widget.controller.togglePlayPause();
                  },
                  onDoubleTapFavorite: () =>
                      widget.onToggleFavorite(showBurst: true),
                  onScratchStart: (localPos) {
                    if (widget.track.isLive) return;
                    _isScratching = true;
                    _angularVelocity = 0.0;
                    _accumulatedScratchRadians = 0.0;
                    _scratchStartPosition =
                        widget.controller.positionListenable.value;
                    final durMs = widget.playback.duration.inMilliseconds;
                    _scratchProgressNotifier.value = durMs > 0
                        ? (_scratchStartPosition.inMilliseconds / durMs)
                            .clamp(0.0, 1.0)
                        : 0.0;
                    _scratchImpulseNotifier.value = 0.0;
                    _lastTouchAngle = math.atan2(
                      localPos.dy - discCenter.dy,
                      localPos.dx - discCenter.dx,
                    );
                    HapticFeedback.selectionClick();
                  },
                  onScratchUpdate: (localPos) {
                    if (!_isScratching || widget.track.isLive) return;
                    final angle = math.atan2(
                      localPos.dy - discCenter.dy,
                      localPos.dx - discCenter.dx,
                    );
                    final delta = _unwrapAngleDelta(
                      angle,
                      _lastTouchAngle,
                    );
                    _lastTouchAngle = angle;
                    _accumulatedScratchRadians += delta;
                    _discAngleNotifier.value =
                        (_discAngleNotifier.value + delta) % (2 * math.pi * 1000);
                    _tonearmSpinNotifier.value = _discAngleNotifier.value;
                    final durMs = widget.playback.duration.inMilliseconds;
                    if (durMs > 0) {
                      final deltaSec = (_accumulatedScratchRadians /
                              (2 * math.pi)) *
                          _secondsPerScratchRevolution;
                      final targetMs = (_scratchStartPosition.inMilliseconds +
                              (deltaSec * 1000).round())
                          .clamp(0, durMs);
                      _scratchProgressNotifier.value = targetMs / durMs;
                    }
                    _scratchImpulseNotifier.value =
                        (_scratchImpulseNotifier.value * 0.6 + delta * 0.35)
                            .clamp(-0.06, 0.06);
                  },
                  onScratchEnd: () {
                    if (!_isScratching) return;
                    _isScratching = false;
                    _scratchProgressNotifier.value = -1.0;
                    final durMs = widget.playback.duration.inMilliseconds;
                    if (!widget.track.isLive &&
                        durMs > 0 &&
                        _accumulatedScratchRadians.abs() > 0.06) {
                      final deltaSec = (_accumulatedScratchRadians /
                              (2 * math.pi)) *
                          _secondsPerScratchRevolution;
                      final targetMs = (_scratchStartPosition.inMilliseconds +
                              (deltaSec * 1000).round())
                          .clamp(0, durMs);
                      unawaited(
                        widget.controller.seek(Duration(milliseconds: targetMs)),
                      );
                    }
                    _syncAnimations(
                      spinEnabled,
                      reduceMotion,
                      deckSpeed,
                      atmosphereFxEnabled,
                      hasVinylArcLyrics,
                    );
                  },
                ),
              ),

            // 1b. Curved Flashing Lyrics swinging smoothly along the bottom vinyl arc
            //     (disabled automatically for instrumental tracks or when no lyrics exist)
            if (!showSpecialStage && hasVinylArcLyrics)
              Positioned.fill(
                child: _CurvedVinylArcLyrics(
                  key: const Key('vinyl_lyrics_preview_row'),
                  track: widget.track,
                  isPlaying: widget.playback.isPlaying,
                  playbackRate: widget.track.isLive
                      ? 1.0
                      : (widget.fx.masterBypass ? 1.0 : widget.fx.speed)
                          .clamp(0.5, 2.0),
                  discCenter: discCenter,
                  discRadius: discRadius,
                  arcLeftLimit: arcLeftLimit,
                  arcRightLimit: arcRightLimit,
                  positionListenable: PlayerVisibility.positionOf(
                    context,
                    widget.controller.positionListenable,
                  ),
                  masterLyricsTick: _lyricsClockNotifier,
                  angleNotifier: _discAngleNotifier,
                  tonearmSpinNotifier: _tonearmSpinNotifier,
                  tonearmAnimation: _tonearmController,
                  neonAccent: neonAccent,
                  neonSoft: neonSoft,
                  isMinimal: isMinimal,
                  glowScale: glowScale,
                  reduceMotion: reduceMotion,
                  isCompact:
                      isCompactHeight || isShortLandscape || discRadius < 160.0,
                  onTap: widget.onOpenLyrics,
                ),
              ),

            // 2. Top-Right Utility Icons (Portrait only — Split layout integrates them in right console header)
            if (!isSplitLayout)
              Positioned(
                right: portraitTopIconsRight,
                top: safeTop + 6,
                height: 40,
                child: RepaintBoundary(
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _VinylTopIconButton(
                        key: const Key('vinyl_design_studio_button'),
                        semanticLabel: 'Vinyl design studio',
                        onTap: () => VinylDesignStudioSheet.show(
                          context,
                          accent: neonAccent,
                        ),
                        child: Icon(
                          Icons.album_rounded,
                          size: 21,
                          color: (discDesign != VinylDiscDesign.obsidianMaster ||
                                  vinylCfg.customMediaKind !=
                                      VinylCustomMediaKind.none)
                              ? neonSoft
                              : Colors.white,
                        ),
                      ),
                      const SizedBox(width: 4),
                      _VinylTopIconButton(
                        key: const Key('vinyl_player_appearance_button'),
                        semanticLabel: 'Player appearance',
                        onTap: widget.onOpenAppearancePicker,
                        child: const Icon(
                          Icons.style_rounded,
                          size: 21,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(width: 4),
                      _VinylTopIconButton(
                        key: const Key('now_playing_more_button'),
                        semanticLabel: 'Track options',
                        onTap: widget.onOpenMore,
                        child: const VinylPlayerSvgIcon(
                          VinylPlayerGlyph.moreVert,
                          size: 22,
                          color: Colors.white,
                        ),
                      ),
                    ],
                  ),
                ),
              ),

            // 3. Optional Video or NCS Stage overlay if user activates them
            if (showSpecialStage)
              Positioned(
                left: isSplitLayout ? safeLeft + 18 : 16,
                right: isSplitLayout ? (fullW - (safeLeft + leftPaneW) + 8) : 16,
                top: safeTop + (isSplitLayout ? 14 : 56),
                height: isSplitLayout
                    ? (usableH - 28).clamp(160.0, 420.0)
                    : (fullH * 0.36).clamp(160.0, 320.0),
                child: Center(
                  child: widget.isVideoStageActive
                      ? NowPlayingVideoStage(
                          key: ValueKey<String>(
                            'vinyl_video_stage_${widget.track.id}',
                          ),
                          track: widget.track,
                          maxWidth: isSplitLayout ? (leftPaneW - 26) : (fullW - 32),
                          maxHeight: isSplitLayout
                              ? (usableH - 28).clamp(160.0, 420.0)
                              : (fullH * 0.36).clamp(160.0, 320.0),
                          accent: neonAccent,
                          isDark: true,
                          isPlaying: widget.playback.isPlaying,
                          isAudioBuffering: widget.playback.isBuffering,
                          duration: widget.playback.duration,
                          positionListenable: PlayerVisibility.positionOf(
                            context,
                            widget.controller.positionListenable,
                          ),
                          onTogglePlayPause: widget.controller.togglePlayPause,
                          onSkipNext: widget.controller.skipNext,
                          onSkipPrevious: widget.controller.skipPrevious,
                          onSeek: widget.controller.seek,
                        )
                      : NowPlayingNcsStage(
                          key: const ValueKey<String>('vinyl_ncs_stage'),
                          track: widget.track,
                          maxWidth: isSplitLayout ? (leftPaneW - 26) : (fullW - 32),
                          maxHeight: isSplitLayout
                              ? (usableH - 28).clamp(160.0, 420.0)
                              : (fullH * 0.36).clamp(160.0, 320.0),
                          onOpenSettings: widget.onOpenVisualizerSettings,
                        ),
                ),
              ),

            // 4. Responsive Controls Console:
            //    - Landscape / Wide mobile: Full controls deck docked on the right side
            //      beside the full spinning vinyl disc on the left.
            //    - Portrait mobile: Lower console stacked cleanly below the vinyl disc.
            if (isSplitLayout)
              Positioned(
                key: const Key('vinyl_deck_split_layout'),
                left: safeLeft + leftPaneW + splitPaneGap,
                right: safeRight + splitSidebarClearance,
                top: safeTop + 6,
                bottom: math.max(6.0, safeBottom + 4.0),
                child: RepaintBoundary(
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 520),
                      child: SingleChildScrollView(
                        physics: const BouncingScrollPhysics(),
                        child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Compact top utility bar (Context Pill + Appearance; Spin/Fav/More live
                        // exclusively on the right-edge sidebar when turntable mode is active)
                        Row(
                          children: [
                            Expanded(
                              child: Align(
                                alignment: Alignment.centerLeft,
                                child: Builder(
                                  builder: (_) {
                                    final pill = _buildDeckContextPill(
                                      deckSpeed: deckSpeed,
                                      spinEnabled: spinEnabled,
                                    );
                                    return _PlayingFromPill(
                                      key: const Key('vinyl_playing_from_pill'),
                                      tag: pill.tag,
                                      label: pill.label,
                                      accent: neonSoft,
                                      onTap: widget.onOpenQueue,
                                    );
                                  },
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            if (showSpecialStage) ...[
                              _VinylTopIconButton(
                                key: const Key('vinyl_sidebar_spin_toggle'),
                                semanticLabel: spinEnabled
                                    ? 'Lock vinyl rotation'
                                    : 'Enable vinyl rotation',
                                onTap: () {
                                  unawaited(
                                    ref
                                        .read(appSettingsProvider.notifier)
                                        .setVinylDeckSpinEnabled(!spinEnabled),
                                  );
                                },
                                child: VinylPlayerSvgIcon(
                                  spinEnabled
                                      ? VinylPlayerGlyph.spinActive
                                      : VinylPlayerGlyph.spinLocked,
                                  size: 19,
                                  color: spinEnabled
                                      ? Colors.white.withAlpha(232)
                                      : Colors.white.withAlpha(142),
                                ),
                              ),
                              _VinylTopIconButton(
                                key: const Key('vinyl_sidebar_favorite_button'),
                                semanticLabel: widget.isFav
                                    ? 'Remove from favorites'
                                    : 'Add to favorites',
                                onTap: () => widget.onToggleFavorite(),
                                child: SuperHeartJigg(
                                  isLiked: widget.isFav,
                                  burstColor: neonAccent,
                                  child: VinylPlayerSvgIcon(
                                    widget.isFav
                                        ? VinylPlayerGlyph.heartFilled
                                        : VinylPlayerGlyph.heartOutline,
                                    size: 19,
                                    color: widget.isFav
                                        ? neonAccent
                                        : neonSoft.withAlpha(232),
                                    glowColor: neonAccent.withAlpha(
                                      ((widget.isFav ? 190 : 110) * glowScale)
                                          .round(),
                                    ),
                                    glowBlur:
                                        (widget.isFav ? 11 : 7) * glowScale,
                                    animateOnTap: false,
                                  ),
                                ),
                              ),
                            ],
                            _VinylTopIconButton(
                              key: const Key('vinyl_design_studio_button'),
                              semanticLabel: 'Vinyl design studio',
                              onTap: () => VinylDesignStudioSheet.show(
                                context,
                                accent: neonAccent,
                              ),
                              child: Icon(
                                Icons.album_rounded,
                                size: 20,
                                color: (discDesign !=
                                            VinylDiscDesign.obsidianMaster ||
                                        vinylCfg.customMediaKind !=
                                            VinylCustomMediaKind.none)
                                    ? neonSoft
                                    : Colors.white,
                              ),
                            ),
                            _VinylTopIconButton(
                              key: const Key('vinyl_player_appearance_button'),
                              semanticLabel: 'Player appearance',
                              onTap: widget.onOpenAppearancePicker,
                              child: const Icon(
                                Icons.style_rounded,
                                size: 20,
                                color: Colors.white,
                              ),
                            ),
                            if (showSpecialStage)
                              _VinylTopIconButton(
                                key: const Key('now_playing_more_button'),
                                semanticLabel: 'Track options',
                                onTap: widget.onOpenMore,
                                child: const VinylPlayerSvgIcon(
                                  VinylPlayerGlyph.moreVert,
                                  size: 20,
                                  color: Colors.white,
                                ),
                              ),
                          ],
                        ),
                        SizedBox(height: isShortLandscape ? 6 : 10),
                        MarqueeText(
                          context.musicTitle(widget.track.title),
                          enabled: widget.playback.isPlaying && !_cachedReduceMotion,
                          key: const Key('now_playing_track_title'),
                          style: context.text.headlineMedium?.copyWith(
                            fontSize: isShortLandscape ? 19 : 22,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.25,
                            height: 1.14,
                            color: Colors.white,
                          ),
                        ),
                        const SizedBox(height: 2),
                        GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: widget.onOpenArtist,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Flexible(
                                child: MarqueeText(
                                  context.musicArtist(widget.track.artist),
                                  enabled: widget.playback.isPlaying && !_cachedReduceMotion,
                                  key: const Key('now_playing_track_artist'),
                                  velocityPxPerSec: 32.0,
                                  style: context.text.bodyMedium?.copyWith(
                                    fontSize: isShortLandscape ? 12.5 : 14.0,
                                    fontWeight: FontWeight.w400,
                                    color: Colors.white.withAlpha(178),
                                  ),
                                ),
                              ),
                              if (widget.onOpenArtist != null) ...[
                                const SizedBox(width: 4),
                                _VinylArtistChevron(
                                  size: isShortLandscape ? 12 : 13,
                                  color: Colors.white.withAlpha(155),
                                ),
                              ],
                            ],
                          ),
                        ),
                        if (widget.playback.errorMessage != null) ...[
                          const SizedBox(height: 4),
                          Text(
                            widget.playback.errorMessage!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: context.text.bodySmall?.copyWith(
                              color: SkiftPalette.coralRed,
                            ),
                          ),
                        ],
                        SizedBox(height: isShortLandscape ? 6 : 10),
                        buildVisualizerAndScrubber(
                          vizHeight: isShortLandscape ? 22 : 28,
                        ),
                        if (vinylCfg.showFormatBadges) ...[
                          SizedBox(height: isShortLandscape ? 3 : 6),
                          buildStreamTelemetry(),
                        ],
                        SizedBox(height: isShortLandscape ? 6 : 10),
                        if (showSpecialStage)
                          buildPrimaryTransport(
                            playSize: isShortLandscape ? 48 : 56,
                            skipSize: isShortLandscape ? 24 : 26,
                          )
                        else
                          buildTurntableConsoleRow(compact: isShortLandscape),
                        SizedBox(height: isShortLandscape ? 4 : 8),
                        _VinylBottomNavBar(
                          key: const Key('vinyl_bottom_dock'),
                          track: widget.track,
                          fxActive: widget.fx.activeMacro != VibeMacro.original,
                          neonAccent: neonAccent,
                          neonSoft: neonSoft,
                          glowScale: glowScale,
                          height: isShortLandscape ? 36 : 42,
                          onOpenLyrics: widget.onOpenLyrics,
                          onOpenFx: widget.onOpenFx,
                          onOpenQueue: widget.onOpenQueue,
                        ),
                        if (vinylCfg.showFormatBadges) ...[
                          SizedBox(height: isShortLandscape ? 2 : 6),
                          buildFooterBadge(),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
          )
            else
              Positioned(
                left: portraitHorizPad,
                right: portraitHorizPad,
                bottom: math.max(8.0, safeBottom + 4.0),
                child: RepaintBoundary(
                  child: Align(
                    alignment: Alignment.bottomCenter,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 520),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // Leave clear breathing room on the right for the floating sidebar pill;
                          // swipe horizontally on title/artist to skip Previous / Next track.
                          Padding(
                            padding: EdgeInsets.only(
                              right: math.max(
                                fullW < 350 ? 48.0 : 54.0,
                                (sidebarWidth + 16.0) -
                                    portraitConsoleRightInset,
                              ),
                            ),
                      child: GestureDetector(
                        behavior: HitTestBehavior.translucent,
                        onHorizontalDragEnd: (details) {
                          final vx = details.primaryVelocity ?? 0.0;
                          if (vx < -260) {
                            HapticFeedback.selectionClick();
                            widget.controller.skipNext();
                          } else if (vx > 260) {
                            HapticFeedback.selectionClick();
                            widget.controller.skipPrevious();
                          }
                        },
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            MarqueeText(
                              context.musicTitle(widget.track.title),
                              enabled: widget.playback.isPlaying && !_cachedReduceMotion,
                              key: const Key('now_playing_track_title'),
                              style: context.text.headlineMedium?.copyWith(
                                fontSize: isTinyHeight
                                    ? 19
                                    : (isCompactHeight ? 21 : 24),
                                fontWeight: FontWeight.w700,
                                letterSpacing: 0.3,
                                height: 1.15,
                                color: Colors.white,
                              ),
                            ),
                            const SizedBox(height: 3),
                            GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTap: widget.onOpenArtist,
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Flexible(
                                    child: MarqueeText(
                                      context.musicArtist(widget.track.artist),
                                      enabled: widget.playback.isPlaying && !_cachedReduceMotion,
                                      key: const Key('now_playing_track_artist'),
                                      velocityPxPerSec: 32.0,
                                      style: context.text.bodyMedium?.copyWith(
                                        fontSize: isTinyHeight
                                            ? 12.5
                                            : (isCompactHeight ? 13.5 : 14.5),
                                        fontWeight: FontWeight.w400,
                                        color: Colors.white.withAlpha(178),
                                      ),
                                    ),
                                  ),
                                  if (widget.onOpenArtist != null) ...[
                                    const SizedBox(width: 4),
                                    _VinylArtistChevron(
                                      size: isTinyHeight ? 12 : 13,
                                      color: Colors.white.withAlpha(155),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                            SizedBox(
                              height:
                                  isTinyHeight ? 6 : (isCompactHeight ? 8 : 11),
                            ),
                            // Vinyl deck context / Up Next glass pill
                            Builder(
                              builder: (_) {
                                final pill = _buildDeckContextPill(
                                  deckSpeed: deckSpeed,
                                  spinEnabled: spinEnabled,
                                );
                                return _PlayingFromPill(
                                  key: const Key('vinyl_playing_from_pill'),
                                  tag: pill.tag,
                                  label: pill.label,
                                  accent: neonSoft,
                                  onTap: widget.onOpenQueue,
                                );
                              },
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (widget.playback.errorMessage != null) ...[
                      const SizedBox(height: 6),
                      Text(
                        widget.playback.errorMessage!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: context.text.bodySmall?.copyWith(
                          color: SkiftPalette.coralRed,
                        ),
                      ),
                    ],
                    SizedBox(
                      height: isTinyHeight ? 7 : (isCompactHeight ? 10 : 14),
                    ),
                    buildVisualizerAndScrubber(
                      vizHeight: isTinyHeight ? 24 : (isCompactHeight ? 32 : 38),
                    ),
                    if (vinylCfg.showFormatBadges) ...[
                      SizedBox(
                        height: isTinyHeight ? 4 : (isCompactHeight ? 6 : 8),
                      ),
                      buildStreamTelemetry(),
                    ],
                    SizedBox(
                      height: isTinyHeight ? 7 : (isCompactHeight ? 10 : 14),
                    ),
                    if (showSpecialStage)
                      buildPrimaryTransport(
                        playSize:
                            isTinyHeight ? 52 : (isCompactHeight ? 58 : 64),
                        skipSize: isTinyHeight ? 25 : 28,
                      )
                    else
                      buildTurntableConsoleRow(
                        compact: isTinyHeight || fullW < 350,
                      ),
                    SizedBox(
                      height: isTinyHeight ? 8 : (isCompactHeight ? 12 : 16),
                    ),
                    _VinylBottomNavBar(
                      key: const Key('vinyl_bottom_dock'),
                      track: widget.track,
                      fxActive: widget.fx.activeMacro != VibeMacro.original,
                      neonAccent: neonAccent,
                      neonSoft: neonSoft,
                      glowScale: glowScale,
                      height: isTinyHeight ? 38 : 44,
                      onOpenLyrics: widget.onOpenLyrics,
                      onOpenFx: widget.onOpenFx,
                      onOpenQueue: widget.onOpenQueue,
                    ),
                    if (vinylCfg.showFormatBadges) ...[
                      SizedBox(
                        height: isTinyHeight ? 5 : (isCompactHeight ? 8 : 10),
                      ),
                      buildFooterBadge(),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),

            // Subtle fixed top scrim keeps status-bar icons locked & legible
            // regardless of bright/dark pixels rotating underneath on the vinyl.
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: safeTop + 26.0,
              child: const IgnorePointer(
                child: DecoratedBox(
                  key: Key('vinyl_status_bar_scrim'),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Color(0xB8000000),
                        Color(0x52000000),
                        Color(0x00000000),
                      ],
                      stops: [0.0, 0.58, 1.0],
                    ),
                  ),
                ),
              ),
            ),

            // 5. Right-Edge Connected Liquid-Glass Sidebar Controls (Portrait & Landscape)
            if (!showSpecialStage)
              Positioned(
                right: 0,
                top: isSplitLayout ? safeTop + 4.0 : sidebarTop,
                bottom: isSplitLayout ? safeBottom + 4.0 : null,
                child: Align(
                  alignment: Alignment.centerRight,
                  child: AnimatedBuilder(
                    animation: _sidebarAnimation,
                    builder: (context, sidebarChild) {
                      final t = _sidebarAnimation.value.clamp(0.0, 1.0);
                      final dockW = sidebarWidth;
                      // Slide dock flush so when collapsed (t == 0), only the
                      // sculpted center bump rim remains peeking cleanly at right: 0.
                      final collapsedPeek = sidebarCompact ? 16.0 : 18.0;
                      final maxSlide = dockW - collapsedPeek;
                      final slideOffset = (1.0 - t) * maxSlide;
                      final hitW = dockW;
                      return GestureDetector(
                        behavior: HitTestBehavior.translucent,
                        onHorizontalDragEnd: (details) {
                          final vx = details.primaryVelocity ?? 0.0;
                          if (vx > 160) {
                            _setSidebarExpanded(false);
                          } else if (vx < -160) {
                            _setSidebarExpanded(true);
                          }
                        },
                        child: SizedBox(
                          width: hitW,
                          child: Stack(
                            alignment: Alignment.centerRight,
                            children: [
                              // Full S-curve dock sliding smoothly to/from right bezel.
                              IgnorePointer(
                                ignoring: t < 0.25,
                                child: Transform.translate(
                                  offset: Offset(slideOffset, 0),
                                  child: Opacity(
                                    opacity: (0.28 + t * 0.72).clamp(0.0, 1.0),
                                    child: sidebarChild,
                                  ),
                                ),
                              ),
                              // When collapsed, make the entire peeking edge strip
                              // effortlessly tappable to expand the sidebar smoothly.
                              if (!_sidebarExpanded || t < 0.25)
                                Positioned(
                                  right: 0,
                                  top: 0,
                                  bottom: 0,
                                  width: sidebarCompact ? 32.0 : 38.0,
                                  child: GestureDetector(
                                    key: const Key(
                                      'vinyl_sidebar_collapsed_expand_zone',
                                    ),
                                    behavior: HitTestBehavior.opaque,
                                    onTap: () => _setSidebarExpanded(true),
                                  ),
                                ),
                              // Curved luminous indicator hugging the exact center bump
                              // of the dock contour, positioned directly at slideOffset
                              // so its hit box always matches the painted curve.
                              Positioned(
                                left: slideOffset,
                                child: Semantics(
                                  button: true,
                                  label: _sidebarExpanded
                                      ? 'Hide sidebar controls'
                                      : 'Show sidebar controls',
                                  child: GestureDetector(
                                    key: const Key(
                                      'vinyl_sidebar_toggle_handle',
                                    ),
                                    behavior: HitTestBehavior.opaque,
                                    onTap: _toggleSidebar,
                                    child: SizedBox(
                                      width: sidebarCompact ? 22.0 : 24.0,
                                      height: sidebarCompact ? 64.0 : 80.0,
                                      child: RepaintBoundary(
                                        child: CustomPaint(
                                          painter: _SidebarCurvedHandlePainter(
                                            bumpDepth: 6.5,
                                            neonAccent: neonAccent,
                                            pulseListenable:
                                                _sidebarPulse,
                                            geometry: _sidebarGeometry,
                                            reduceMotion: _cachedReduceMotion,
                                            collapsedFactor: 1.0 - t,
                                            glowScale: glowScale,
                                          ),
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
                    },
                    child: _VinylSidebarControls(
                      geometry: _sidebarGeometry,
                    key: const Key('vinyl_sidebar_controls'),
                    compact: sidebarCompact,
                    spinEnabled: spinEnabled,
                    isFav: widget.isFav,
                    isPlaying: widget.playback.isPlaying,
                    isBuffering: widget.playback.isBuffering,
                    isLive: widget.track.isLive,
                    isMinimal: isMinimal,
                    neonAccent: neonAccent,
                    neonSoft: neonSoft,
                    glowScale: glowScale,
                    onToggleSpin: () {
                      HapticFeedback.selectionClick();
                      unawaited(
                        ref
                            .read(appSettingsProvider.notifier)
                            .setVinylDeckSpinEnabled(!spinEnabled),
                      );
                    },
                    onOpenMore: widget.onOpenMore,
                    onToggleFavorite: () => widget.onToggleFavorite(),
                    onSkipPrevious: () {
                      HapticFeedback.selectionClick();
                      widget.controller.skipPrevious();
                    },
                    onTogglePlayPause: () {
                      HapticFeedback.mediumImpact();
                      widget.controller.togglePlayPause();
                    },
                    onSkipNext: () {
                      HapticFeedback.selectionClick();
                      widget.controller.skipNext();
                    },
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

/// Resolves the proportional tonearm hardware scale factor from the vinyl disc
/// radius so the counterweight, gimbal base, and headshell remain balanced
/// across compact phones, tall flagship displays, tablets, and desktop layouts.
@visibleForTesting
double resolveVinylTonearmScale(double discRadius) =>
    (discRadius / 255.0).clamp(0.72, 1.08);

/// Resolves the global Vinyl Deck glow multiplier for neon rim, stylus flare,
/// backdrop lamp pools, glints, visualizer bloom, scrubber, and control accents.
@visibleForTesting
double resolveVinylDeckGlowScale({required bool reduceGlow}) =>
    reduceGlow ? 0.28 : 1.0;

/// Snaps a dragged fine-grain volume level into `[0.0, 1.0]` (0%..100%) at 1%
/// precision.
@visibleForTesting
double snapVinylFineVolume(double raw) {
  final clamped = raw.clamp(0.0, 1.0);
  return (clamped * 100.0).round() / 100.0;
}

/// Evaluates a strictly 1-periodic smooth position & opacity for a nostalgic
/// Vinyl Deck light element over normalized loop progress `t` in `[0.0, 1.0]`.
///
/// Guarantees `f(0.0) == f(1.0)` and smooth continuous velocity across the loop
/// seam so the animation never jumps, stutters, or visibly restarts.
@visibleForTesting
({double x, double y, double opacity}) evalSeamlessNostalgicMote({
  required double t,
  required double baseX,
  required double baseY,
  required double driftX,
  required double driftY,
  required double phase,
  required int harmonicX,
  required int harmonicY,
  required int twinkleHarmonic,
}) {
  final theta = t * math.pi * 2.0;
  final x = baseX + math.sin(theta * harmonicX + phase) * driftX;
  final y = baseY + math.cos(theta * harmonicY + phase * 1.3) * driftY;
  final twinkle =
      0.24 + 0.76 * (0.5 + 0.5 * math.sin(theta * twinkleHarmonic + phase));
  return (x: x, y: y, opacity: twinkle);
}

/// Pre-baked static GPU gradient texture (painted ONCE per theme/size change)
/// that drifts smoothly via hardware `Transform.translate` at ~0.05ms/frame
/// instead of re-rasterizing 6 full-screen gradients every frame.
class _VinylNostalgicGradientTexturePainter extends CustomPainter {
  const _VinylNostalgicGradientTexturePainter({
    required this.neonAccent,
    required this.neonDeep,
    required this.discCenter,
    required this.discRadius,
    this.isMinimal = false,
    this.glowScale = 1.0,
    this.adaptiveAtmosphere,
  });

  final Color neonAccent;
  final Color neonDeep;
  final Offset discCenter;
  final double discRadius;
  final bool isMinimal;
  final double glowScale;
  final CoverAtmosphere? adaptiveAtmosphere;

  static const Color _kSilverIvory = Color(0xFFECE9E2);

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final adaptive = adaptiveAtmosphere;

    final lampWarm = adaptive != null
        ? Color.lerp(adaptive.glowColor, neonAccent, 0.45)!
        : (isMinimal
            ? _kSilverIvory
            : Color.lerp(Colors.white, neonAccent, 0.65)!);
    final memoryTone = adaptive != null
        ? Color.lerp(adaptive.darkTop, neonAccent, 0.52)!
        : (isMinimal
            ? const Color(0xFFB5B2AA)
            : Color.lerp(neonAccent, neonDeep, 0.35)!);
    final duskTint = adaptive != null
        ? Color.lerp(adaptive.darkMid, neonDeep, 0.55)!
        : (isMinimal ? const Color(0xFF6B6A6E) : neonDeep);
    final deepRoom = adaptive != null
        ? Color.lerp(adaptive.darkTop, const Color(0xFF0A090E), 0.28)!
        : (isMinimal
            ? const Color(0xFF0A0A0C)
            : Color.lerp(const Color(0xFF0C0A09), neonDeep, 0.42)!);

    // 1. Warm darkroom base gradient
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [
            deepRoom,
            adaptive != null
                ? adaptive.darkMid
                : (isMinimal
                    ? const Color(0xFF060608)
                    : const Color(0xFF090709)),
            adaptive != null
                ? adaptive.darkBottom
                : const Color(0xFF040305),
          ],
          stops: const [0.0, 0.50, 1.0],
        ).createShader(rect),
    );

    final aspect = size.width / math.max(1.0, size.height);
    final isLandscape = aspect > 1.15;
    // Flutter's RadialGradient scales radius by rect.shortestSide, which shrinks
    // dramatically in wide landscape viewports; expand proportionally to cover
    // both the left turntable stage and right console cleanly edge-to-edge.
    final radialSpan = isLandscape ? (aspect * 0.72).clamp(1.0, 1.85) : 1.0;

    // 2. Upper-right dreamy studio lamp glow pool
    canvas.drawRect(
      rect,
      Paint()
        ..shader = RadialGradient(
          center: isLandscape
              ? const Alignment(0.46, -0.28)
              : const Alignment(0.64, -0.32),
          radius: 0.96 * radialSpan,
          colors: [
            lampWarm.withAlpha(((isMinimal ? 30 : 72) * glowScale).round()),
            memoryTone.withAlpha(((isMinimal ? 16 : 36) * glowScale).round()),
            Colors.transparent,
          ],
          stops: const [0.0, 0.44, 1.0],
        ).createShader(rect),
    );

    // 3. Lower-right 35mm vintage light-leak wash
    canvas.drawRect(
      rect,
      Paint()
        ..shader = RadialGradient(
          center: isLandscape
              ? const Alignment(0.72, 0.68)
              : const Alignment(0.76, 0.70),
          radius: 0.84 * radialSpan,
          colors: [
            memoryTone.withAlpha(((isMinimal ? 22 : 58) * glowScale).round()),
            lampWarm.withAlpha(((isMinimal ? 10 : 28) * glowScale).round()),
            Colors.transparent,
          ],
          stops: const [0.0, 0.46, 1.0],
        ).createShader(rect),
    );

    // 4. Subtle lower-left / vinyl-stage ambient dusk wash
    canvas.drawRect(
      rect,
      Paint()
        ..shader = RadialGradient(
          center: isLandscape
              ? const Alignment(-0.52, 0.08)
              : const Alignment(-0.62, 0.44),
          radius: 0.92 * radialSpan,
          colors: [
            (isLandscape ? memoryTone : duskTint)
                .withAlpha(((isMinimal ? 20 : 46) * glowScale).round()),
            duskTint.withAlpha(((isMinimal ? 10 : 22) * glowScale).round()),
            Colors.transparent,
          ],
          stops: const [0.0, 0.48, 1.0],
        ).createShader(rect),
    );

    // 5. Soft diagonal window-curtain light shafts
    canvas.save();
    canvas.translate(
      size.width * (isLandscape ? 0.68 : 0.78),
      size.height * (isLandscape ? 0.24 : 0.16),
    );
    canvas.rotate(0.54);
    for (var i = 0; i < 2; i++) {
      final offsetX = i == 0 ? -42.0 : 48.0;
      final beamW = i == 0 ? size.width * 0.34 : size.width * 0.22;
      final shaftRect = Rect.fromCenter(
        center: Offset(offsetX, size.height * 0.18),
        width: beamW,
        height: math.max(size.height, size.width) * 1.15,
      );
      final alpha = (((i == 0 ? 22 : 16) * (isMinimal ? 0.52 : 1.0)) *
              glowScale)
          .round();
      canvas.drawRect(
        shaftRect,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.centerLeft,
            end: Alignment.centerRight,
            colors: [
              Colors.transparent,
              lampWarm.withAlpha(alpha),
              Colors.transparent,
            ],
            stops: const [0.0, 0.5, 1.0],
          ).createShader(shaftRect),
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(
    covariant _VinylNostalgicGradientTexturePainter oldDelegate,
  ) {
    return oldDelegate.neonAccent != neonAccent ||
        oldDelegate.neonDeep != neonDeep ||
        oldDelegate.discCenter != discCenter ||
        oldDelegate.discRadius != discRadius ||
        oldDelegate.isMinimal != isMinimal ||
        oldDelegate.glowScale != glowScale ||
        oldDelegate.adaptiveAtmosphere?.darkTop != adaptiveAtmosphere?.darkTop ||
        oldDelegate.adaptiveAtmosphere?.glowColor !=
            adaptiveAtmosphere?.glowColor;
  }
}

/// Ultra-lightweight seamless nostalgic cinema light artifacts (3 anamorphic
/// wisps + 4 diagonal beam streaks + 5 tapered 4-point optical glints):
/// ZERO `MaskFilter.blur` and ZERO per-frame `createShader` allocations so
/// frame paint time stays under 0.15ms on mobile GPUs.
class _VinylNostalgicGlintsPainter extends CustomPainter {
  _VinylNostalgicGlintsPainter({
    required this.driftAnimation,
    required this.neonAccent,
    required this.isMinimal,
    this.glowScale = 1.0,
  }) : super(repaint: driftAnimation);

  final ValueListenable<double> driftAnimation;
  final Color neonAccent;
  final bool isMinimal;
  final double glowScale;

  static const Color _kSilverIvory = Color(0xFFECE9E2);

  final Paint _strokePaint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round;
  final Paint _fillPaint = Paint()..style = PaintingStyle.fill;
  final Path _diamondPath = Path();

  @override
  void paint(Canvas canvas, Size size) {
    final t = driftAnimation.value;
    final tint = isMinimal
        ? _kSilverIvory
        : Color.lerp(Colors.white, neonAccent, 0.68)!;

    // 1. Three seamless elongated anamorphic lens wisps (pure solid alpha strokes)
    const wisps = <({
      double fx,
      double fy,
      double len,
      double angle,
      double dx,
      double dy,
      double phase,
    })>[
      (fx: 0.78, fy: 0.22, len: 68, angle: -0.44, dx: 22, dy: 14, phase: 0.3),
      (fx: 0.68, fy: 0.48, len: 82, angle: -0.38, dx: 26, dy: 15, phase: 2.1),
      (fx: 0.84, fy: 0.68, len: 60, angle: -0.46, dx: 18, dy: 16, phase: 4.0),
    ];

    for (final w in wisps) {
      final m = evalSeamlessNostalgicMote(
        t: t,
        baseX: size.width * w.fx,
        baseY: size.height * w.fy,
        driftX: w.dx,
        driftY: w.dy,
        phase: w.phase,
        harmonicX: 1,
        harmonicY: 1,
        twinkleHarmonic: 2,
      );
      final alpha = ((isMinimal ? 38 : 54) * m.opacity * glowScale).round();
      if (alpha <= 3) continue;

      final cosA = math.cos(w.angle);
      final sinA = math.sin(w.angle);
      final halfL = w.len * 0.5;
      final ox = cosA * halfL;
      final oy = sinA * halfL;

      _strokePaint
        ..strokeWidth = 4.2
        ..color = tint.withAlpha((alpha * 0.22).round());
      canvas.drawLine(
        Offset(m.x - ox, m.y - oy),
        Offset(m.x + ox, m.y + oy),
        _strokePaint,
      );
      _strokePaint
        ..strokeWidth = 1.15
        ..color = Colors.white.withAlpha((alpha * 0.75).round());
      canvas.drawLine(
        Offset(m.x - ox * 0.65, m.y - oy * 0.65),
        Offset(m.x + ox * 0.65, m.y + oy * 0.65),
        _strokePaint,
      );
    }

    // 2. Four diagonal projector-beam light streaks
    const streaks = <({
      double fx,
      double fy,
      double len,
      double phase,
    })>[
      (fx: 0.28, fy: 0.18, len: 16, phase: 0.8),
      (fx: 0.86, fy: 0.34, len: 20, phase: 2.3),
      (fx: 0.56, fy: 0.62, len: 18, phase: 3.9),
      (fx: 0.22, fy: 0.76, len: 15, phase: 5.2),
    ];
    const cosS = 0.847255; // cos(-0.56)
    const sinS = -0.531186; // sin(-0.56)
    for (final s in streaks) {
      final m = evalSeamlessNostalgicMote(
        t: t,
        baseX: size.width * s.fx,
        baseY: size.height * s.fy,
        driftX: 16,
        driftY: 18,
        phase: s.phase,
        harmonicX: 1,
        harmonicY: 1,
        twinkleHarmonic: 2,
      );
      final alpha = ((isMinimal ? 48 : 66) * m.opacity * glowScale).round();
      if (alpha <= 3) continue;
      final dx = cosS * s.len * 0.5;
      final dy = sinS * s.len * 0.5;
      _strokePaint
        ..strokeWidth = 1.1
        ..color = tint.withAlpha(alpha);
      canvas.drawLine(
        Offset(m.x - dx, m.y - dy),
        Offset(m.x + dx, m.y + dy),
        _strokePaint,
      );
    }

    // 3. Five tapered 4-point vintage optical starlight glints (reused Path)
    const glints = <({
      double fx,
      double fy,
      double arm,
      double phase,
      int tw,
    })>[
      (fx: 0.82, fy: 0.16, arm: 5.2, phase: 0.5, tw: 2),
      (fx: 0.64, fy: 0.36, arm: 4.4, phase: 1.8, tw: 1),
      (fx: 0.90, fy: 0.54, arm: 4.8, phase: 3.1, tw: 2),
      (fx: 0.36, fy: 0.68, arm: 4.2, phase: 4.4, tw: 1),
      (fx: 0.76, fy: 0.80, arm: 5.0, phase: 5.5, tw: 2),
    ];
    for (final g in glints) {
      final m = evalSeamlessNostalgicMote(
        t: t,
        baseX: size.width * g.fx,
        baseY: size.height * g.fy,
        driftX: 12,
        driftY: 14,
        phase: g.phase,
        harmonicX: 1,
        harmonicY: 1,
        twinkleHarmonic: g.tw,
      );
      final alpha = ((isMinimal ? 72 : 102) * m.opacity * glowScale).round();
      if (alpha <= 4) continue;
      final arm = g.arm * (0.72 + 0.28 * m.opacity);
      final waist = arm * 0.17;
      _diamondPath
        ..reset()
        ..moveTo(m.x, m.y - arm)
        ..quadraticBezierTo(m.x + waist, m.y - waist, m.x + arm, m.y)
        ..quadraticBezierTo(m.x + waist, m.y + waist, m.x, m.y + arm)
        ..quadraticBezierTo(m.x - waist, m.y + waist, m.x - arm, m.y)
        ..quadraticBezierTo(m.x - waist, m.y - waist, m.x, m.y - arm)
        ..close();
      _fillPaint.color = tint.withAlpha((alpha * 0.24).round());
      canvas.drawCircle(Offset(m.x, m.y), arm * 1.1, _fillPaint);
      _fillPaint.color = Colors.white.withAlpha(alpha);
      canvas.drawPath(_diamondPath, _fillPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _VinylNostalgicGlintsPainter oldDelegate) {
    return oldDelegate.neonAccent != neonAccent ||
        oldDelegate.isMinimal != isMinimal ||
        oldDelegate.glowScale != glowScale;
  }
}

/// Static GPU-cached 35mm analog film grain, subtle concentric acoustic rings,
/// and intimate darkroom edge vignette layered cleanly over the moving backdrop.
class _VinylNostalgicFilmOverlayPainter extends CustomPainter {
  const _VinylNostalgicFilmOverlayPainter({
    required this.neonAccent,
    required this.discCenter,
    required this.discRadius,
    this.isMinimal = false,
    this.glowScale = 1.0,
    this.adaptiveAtmosphere,
  });

  final Color neonAccent;
  final Offset discCenter;
  final double discRadius;
  final bool isMinimal;
  final double glowScale;
  final CoverAtmosphere? adaptiveAtmosphere;

  static const Color _kSilverIvory = Color(0xFFECE9E2);

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final aspect = size.width / math.max(1.0, size.height);
    final isLandscape = aspect > 1.15;
    final filmScale = 0.45 + 0.55 * glowScale;
    final ringTint = isMinimal
        ? _kSilverIvory
        : Color.lerp(Colors.white, neonAccent, 0.68)!;
    final haloWarm = adaptiveAtmosphere != null
        ? Color.lerp(adaptiveAtmosphere!.glowColor, neonAccent, 0.45)!
        : ringTint;

    // 0. Static 1:1 soft warm halo locked directly to discCenter (never shifted by backdrop drift/scale)
    final rimR = discRadius * (isLandscape ? 1.24 : 1.26);
    canvas.drawCircle(
      discCenter,
      rimR,
      Paint()
        ..shader = RadialGradient(
          colors: [
            Colors.transparent,
            haloWarm.withAlpha(((isLandscape ? 18 : 24) * filmScale).round()),
            Colors.transparent,
          ],
          stops: const [0.76, 0.88, 1.0],
        ).createShader(Rect.fromCircle(center: discCenter, radius: rimR)),
    );

    // 1. Whisper-subtle concentric acoustic resonance rings around the platter
    final ringRadii = <double>[
      discRadius * 1.15,
      discRadius * 1.36,
      discRadius * 1.62,
      discRadius * 1.94,
    ];
    for (var i = 0; i < ringRadii.length; i++) {
      final alpha = (((isMinimal ? 11 : 15) - (i * 3)) * filmScale)
          .round()
          .clamp(3, 20);
      canvas.drawCircle(
        discCenter,
        ringRadii[i],
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = i == 0 ? 0.95 : 0.72
          ..color = ringTint.withAlpha(alpha),
      );
    }

    // 2. Authentic 35mm analog film grain (batched deterministic static points)
    final rng = math.Random(19740912);
    final warmGrain = <Offset>[];
    final shadowGrain = <Offset>[];
    const grainCount = 420;
    for (var i = 0; i < grainCount; i++) {
      final gx = rng.nextDouble() * size.width;
      final gy = rng.nextDouble() * size.height;
      if (i % 3 == 0) {
        shadowGrain.add(Offset(gx, gy));
      } else {
        warmGrain.add(Offset(gx, gy));
      }
    }
    canvas.drawPoints(
      ui.PointMode.points,
      warmGrain,
      Paint()
        ..color = (isMinimal ? _kSilverIvory : const Color(0xFFFFEED6))
            .withAlpha(isMinimal ? 14 : 17)
        ..strokeWidth = 1.05
        ..strokeCap = StrokeCap.square,
    );
    canvas.drawPoints(
      ui.PointMode.points,
      shadowGrain,
      Paint()
        ..color = Colors.black.withAlpha(24)
        ..strokeWidth = 1.05
        ..strokeCap = StrokeCap.square,
    );

    // 3. Intimate darkroom edge vignette framing the vinyl & typography
    //    In landscape, use a true elliptical full-viewport vignette so all 4
    //    edges frame symmetrically instead of crushing the left vinyl stage.
    final vignetteColor = const Color(0xFF030204).withAlpha(
      isLandscape ? 108 : 146,
    );
    if (isLandscape) {
      final halfH = size.height * 0.5;
      final vignetteR = halfH * 1.48;
      canvas.save();
      canvas.translate(size.width * 0.5, halfH);
      canvas.scale(aspect, 1.0);
      final unitRect = Rect.fromCenter(
        center: Offset.zero,
        width: size.height,
        height: size.height,
      );
      canvas.drawRect(
        unitRect,
        Paint()
          ..shader = RadialGradient(
            center: Alignment.center,
            radius: vignetteR / math.max(1.0, size.height),
            colors: [
              Colors.transparent,
              Colors.transparent,
              vignetteColor,
            ],
            stops: const [0.0, 0.62, 1.0],
          ).createShader(unitRect),
      );
      canvas.restore();
    } else {
      canvas.drawRect(
        rect,
        Paint()
          ..shader = RadialGradient(
            center: const Alignment(0.12, -0.08),
            radius: 1.05,
            colors: [
              Colors.transparent,
              Colors.transparent,
              vignetteColor,
            ],
            stops: const [0.0, 0.56, 1.0],
          ).createShader(rect),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _VinylNostalgicFilmOverlayPainter oldDelegate) {
    return oldDelegate.neonAccent != neonAccent ||
        oldDelegate.discCenter != discCenter ||
        oldDelegate.discRadius != discRadius ||
        oldDelegate.isMinimal != isMinimal ||
        oldDelegate.glowScale != glowScale ||
        oldDelegate.adaptiveAtmosphere?.glowColor !=
            adaptiveAtmosphere?.glowColor;
  }
}

/// Interactive edge-cropped vinyl disc + circular artwork + brushed tonearm layer.
class _EdgeVinylTurntableLayer extends StatelessWidget {
  const _EdgeVinylTurntableLayer({
    required this.track,
    required this.viewportSize,
    required this.discCenter,
    required this.discRadius,
    required this.pivotCenter,
    this.armScale = 1.0,
    required this.neonAccent,
    required this.neonSoft,
    required this.isMinimal,
    this.glowScale = 1.0,
    required this.fullCoverEnabled,
    this.discDesign = VinylDiscDesign.obsidianMaster,
    this.customMediaPath = '',
    this.customMediaKind = VinylCustomMediaKind.none,
    this.customMediaOpacity = 0.86,
    this.customMediaSpins = true,
    this.customMediaRevision = 0,
    this.reduceMotion = false,
    this.isFullDisc = false,
    required this.angleNotifier,
    this.tonearmSpinNotifier,
    required this.tonearmAnimation,
    required this.tonearmStyle,
    required this.positionListenable,
    required this.durationMs,
    required this.scratchProgressListenable,
    required this.scratchImpulseListenable,
    required this.isPlaying,
    required this.showDoubleTapHeart,
    required this.onTapTogglePlay,
    required this.onDoubleTapFavorite,
    required this.onScratchStart,
    required this.onScratchUpdate,
    required this.onScratchEnd,
  });

  final MediaTrack track;
  final Size viewportSize;
  final Offset discCenter;
  final double discRadius;
  final Offset pivotCenter;
  final double armScale;
  final Color neonAccent;
  final Color neonSoft;
  final bool isMinimal;
  final double glowScale;
  final bool fullCoverEnabled;
  final VinylDiscDesign discDesign;
  final String customMediaPath;
  final VinylCustomMediaKind customMediaKind;
  final double customMediaOpacity;
  final bool customMediaSpins;
  final int customMediaRevision;
  final bool reduceMotion;
  final bool isFullDisc;
  final ValueListenable<double> angleNotifier;
  final ValueListenable<double>? tonearmSpinNotifier;
  final Animation<double> tonearmAnimation;
  final VinylTonearmStyle tonearmStyle;
  final ValueListenable<Duration> positionListenable;
  final int durationMs;
  final ValueListenable<double> scratchProgressListenable;
  final ValueListenable<double> scratchImpulseListenable;
  final bool isPlaying;
  final bool showDoubleTapHeart;
  final VoidCallback onTapTogglePlay;
  final VoidCallback onDoubleTapFavorite;
  final ValueChanged<Offset> onScratchStart;
  final ValueChanged<Offset> onScratchUpdate;
  final VoidCallback onScratchEnd;

  @override
  Widget build(BuildContext context) {
    final labelRadius = discRadius * 0.515;
    final artRadius = fullCoverEnabled ? (discRadius - 2.0) : labelRadius;
    final hasCustomOuterMedia = !fullCoverEnabled &&
        customMediaKind != VinylCustomMediaKind.none &&
        customMediaPath.trim().isNotEmpty;
    final needsOverlayGrooves = fullCoverEnabled ||
        hasCustomOuterMedia ||
        discDesign != VinylDiscDesign.obsidianMaster;
    final hitRect = Rect.fromCircle(center: discCenter, radius: discRadius);
    final viewportRect = Offset.zero & viewportSize;

    // Crop disc RepaintBoundary FBOs tightly to the visible disc + shadow/aura rect
    // instead of allocating 2x full-screen (~20 MB) RGBA8888 layers.
    final rawBaseRect = Rect.fromCircle(
      center: discCenter,
      radius: discRadius * 1.24 + 38.0,
    );
    final baseRect = rawBaseRect.intersect(viewportRect);
    final safeBaseRect =
        (baseRect.width > 1 && baseRect.height > 1) ? baseRect : viewportRect;

    final rawOverlayRect = Rect.fromCircle(
      center: discCenter,
      radius: needsOverlayGrooves ? (discRadius + 16.0) : (labelRadius + 12.0),
    );
    final overlayRect = rawOverlayRect.intersect(viewportRect);
    final safeOverlayRect = (overlayRect.width > 1 && overlayRect.height > 1)
        ? overlayRect
        : viewportRect;

    // Tightly bounded static tonearm texture rotated purely on the GPU via Transform.rotate
    // (0 CustomPainter repaints/sec during steady playback vs 20-30 full-screen FBO paints/sec).
    const grooveAngle = 0.62;
    final grooveRadius = discRadius * 0.90;
    final engagedTip = discCenter +
        Offset(
          grooveRadius * math.cos(grooveAngle),
          grooveRadius * math.sin(grooveAngle),
        );
    final armPad = 76.0 * math.max(1.0, armScale);
    final armMinX = math.min(pivotCenter.dx, engagedTip.dx) - armPad;
    final armMaxX = math.max(pivotCenter.dx, engagedTip.dx) + armPad;
    final armMinY = math.min(pivotCenter.dy, engagedTip.dy) - armPad;
    final armMaxY = math.max(pivotCenter.dy, engagedTip.dy) + armPad;
    final armRect = Rect.fromLTRB(armMinX, armMinY, armMaxX, armMaxY);
    final localArmPivot = pivotCenter - armRect.topLeft;
    final armSpinListenable = tonearmSpinNotifier ?? angleNotifier;
    // Phase-locked to 10fps armSpinListenable (reads positionListenable.value on each
    // master tick without triggering extra off-cadence frames on ExoPlayer position ticks).
    final armTransformListenable = Listenable.merge([
      tonearmAnimation,
      armSpinListenable,
      scratchProgressListenable,
      scratchImpulseListenable,
    ]);

    return Stack(
      clipBehavior: Clip.none,
      children: [
        // 1a. Drop shadow + machined platter lip + outer neon bloom + selected vinyl pressing base
        Positioned.fromRect(
          rect: safeBaseRect,
          child: IgnorePointer(
            child: PlayerArtworkBoundary(
              child: CustomPaint(
                key: Key('vinyl_deck_design_${discDesign.id}'),
                painter: _EdgeVinylDiscPainter(
                  center: discCenter - safeBaseRect.topLeft,
                  radius: discRadius,
                  labelRadius: labelRadius,
                  neonAccent: neonAccent,
                  neonSoft: neonSoft,
                  isMinimal: isMinimal,
                  glowScale: glowScale,
                  tonearmAnimation: tonearmAnimation,
                  renderOverlayOnly: false,
                  fullCoverMode: fullCoverEnabled,
                  discDesign: discDesign,
                  hasCustomOuterMedia: hasCustomOuterMedia,
                  isFullDisc: isFullDisc,
                ),
              ),
            ),
          ),
        ),

        // 1b. Optional stationary custom outer-vinyl image/video (only when user chose Fixed)
        if (hasCustomOuterMedia && !customMediaSpins)
          Positioned(
            left: discCenter.dx - discRadius,
            top: discCenter.dy - discRadius,
            width: discRadius * 2,
            height: discRadius * 2,
            child: IgnorePointer(
              child: RepaintBoundary(
                child: VinylOuterMediaLayer(
                  filePath: customMediaPath,
                  kind: customMediaKind,
                  revision: customMediaRevision,
                  diameter: discRadius * 2,
                  outerRadius: discRadius - 2.0,
                  innerRadius: labelRadius + 2.0,
                  opacity: customMediaOpacity,
                  isPlaying: isPlaying,
                  reduceMotion: reduceMotion,
                ),
              ),
            ),
          ),

        // 2. Rotating full vinyl assembly: rotating design wax texture + optional spinning
        //    custom outer image/video (outer ring only) + pressed center album artwork label +
        //    rotating physical wax details (run-out spiral, matrix etchings, dust, strobe dots).
        Positioned(
          left: discCenter.dx - (discRadius + 6.0),
          top: discCenter.dy - (discRadius + 6.0),
          width: (discRadius + 6.0) * 2,
          height: (discRadius + 6.0) * 2,
          child: IgnorePointer(
            child: ValueListenableBuilder<double>(
              valueListenable: angleNotifier,
              builder: (context, angle, child) {
                return Transform.rotate(
                  key: const Key('vinyl_deck_rotation'),
                  angle: angle,
                  child: child,
                );
              },
              child: RepaintBoundary(
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    // Rotating physical wax textures (for procedural designs) + Technics strobe dots
                    Positioned.fill(
                      child: CustomPaint(
                        painter: _RotatingVinylWaxDetailPainter(
                          discRadius: discRadius,
                          labelRadius: labelRadius,
                          fullCoverMode: fullCoverEnabled,
                          discDesign: discDesign,
                          neonAccent: neonAccent,
                          neonSoft: neonSoft,
                          seed: track.id.hashCode ^ track.accentSeed,
                        ),
                      ),
                    ),
                    // Bundled compressed WebP picture-disc outer ring (Prism, Anime, Audiophile, Cyberpunk, Gamer RGB)
                    if (!fullCoverEnabled &&
                        !hasCustomOuterMedia &&
                        discDesign.hasArtworkAsset)
                      VinylDesignArtworkRingLayer(
                        design: discDesign,
                        diameter: discRadius * 2,
                        outerRadius: discRadius - 2.0,
                        innerRadius: labelRadius + 2.0,
                      ),
                    // Optional spinning custom outer-vinyl image/video (strictly outer ring, never center)
                    if (hasCustomOuterMedia && customMediaSpins)
                      VinylOuterMediaLayer(
                        filePath: customMediaPath,
                        kind: customMediaKind,
                        revision: customMediaRevision,
                        diameter: discRadius * 2,
                        outerRadius: discRadius - 2.0,
                        innerRadius: labelRadius + 2.0,
                        opacity: customMediaOpacity,
                        isPlaying: isPlaying,
                        reduceMotion: reduceMotion,
                      ),
                    // Rotating circular album artwork (pressed paper LP label or full-cover disc)
                    SizedBox(
                      width: artRadius * 2,
                      height: artRadius * 2,
                      child: Container(
                        key: fullCoverEnabled
                            ? const Key('vinyl_deck_full_cover_art')
                            : const Key('vinyl_deck_label_cover_art'),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: fullCoverEnabled
                              ? null
                              : Border.all(
                                  color: Colors.black.withAlpha(232),
                                  width: 2.0,
                                ),
                          boxShadow: fullCoverEnabled
                              ? null
                              : [
                                  BoxShadow(
                                    color: Colors.black.withAlpha(210),
                                    blurRadius: 12,
                                    spreadRadius: 0.5,
                                  ),
                                ],
                        ),
                        child: ClipOval(
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              // Subtle 1.03x bleed keeps landscape YT & square covers flush to the circular rim
                              Transform.scale(
                                scale: 1.03,
                                alignment: Alignment.center,
                                child: TrackArtwork(
                                  imageUrl: track.artworkUrl,
                                  localPath: track.localCoverPath,
                                  seed: track.accentSeed,
                                  size: artRadius * 2,
                                  radius: artRadius,
                                  isLive: track.isLive,
                                  cropYoutubeLetterbox: true,
                                  disableOuterClip: true,
                                ),
                              ),
                              // Matte litho paper warmth + subtle edge ink wear on pressed label
                              DecoratedBox(
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  gradient: RadialGradient(
                                    center: const Alignment(0.18, -0.22),
                                    radius: 0.96,
                                    colors: [
                                      const Color(0xFFFFF7E8)
                                          .withAlpha(fullCoverEnabled ? 8 : 14),
                                      Colors.transparent,
                                      Colors.black
                                          .withAlpha(fullCoverEnabled ? 72 : 48),
                                    ],
                                    stops: const [0.0, 0.64, 1.0],
                                  ),
                                ),
                              ),
                            ],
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

        // 2b. Stationary optical overlay: pressed label rings, machined steel spindle,
        // and translucent grooves + bowtie sheen + inline edge border over custom/collector discs
        Positioned.fromRect(
          rect: safeOverlayRect,
          child: IgnorePointer(
            child: PlayerArtworkBoundary(
              child: CustomPaint(
                key: const Key('vinyl_deck_realism_overlay'),
                painter: _EdgeVinylDiscPainter(
                  center: discCenter - safeOverlayRect.topLeft,
                  radius: discRadius,
                  labelRadius: labelRadius,
                  neonAccent: neonAccent,
                  neonSoft: neonSoft,
                  isMinimal: isMinimal,
                  glowScale: glowScale,
                  tonearmAnimation: tonearmAnimation,
                  renderOverlayOnly: true,
                  fullCoverMode: fullCoverEnabled,
                  discDesign: discDesign,
                  hasCustomOuterMedia: hasCustomOuterMedia,
                ),
              ),
            ),
          ),
        ),

        // 2c. Live GPU-rotated orbiting crimson & molten-amber groove light trails
        //     for Neon edition (0 CustomPainter repaints/sec during playback, strictly outer ring)
        if (discDesign == VinylDiscDesign.neonGrooves &&
            !fullCoverEnabled &&
            !hasCustomOuterMedia)
          Positioned(
            left: discCenter.dx - discRadius,
            top: discCenter.dy - discRadius,
            width: discRadius * 2,
            height: discRadius * 2,
            child: IgnorePointer(
              child: NeonGrooveLiveTrailsLayer(
                key: const Key('vinyl_neon_grooves_live_trails'),
                phaseListenable: angleNotifier,
                discRadius: discRadius,
                labelRadius: labelRadius,
                reduceMotion: reduceMotion,
              ),
            ),
          ),

        // 3. Interactive platter gesture area (tap play/pause, double-tap like, drag scratch)
        Positioned.fromRect(
          rect: hitRect,
          child: GestureDetector(
            key: const Key('vinyl_deck_disc_touch_area'),
            behavior: HitTestBehavior.translucent,
            onTap: onTapTogglePlay,
            onDoubleTap: onDoubleTapFavorite,
            onPanStart: (d) =>
                onScratchStart(d.localPosition + hitRect.topLeft),
            onPanUpdate: (d) =>
                onScratchUpdate(d.localPosition + hitRect.topLeft),
            onPanEnd: (_) => onScratchEnd(),
            onPanCancel: onScratchEnd,
          ),
        ),

        // 4. Brushed metallic tonearm + counterweight + headshell + stylus neon contact flare
        //    Painted ONCE into a compact RepaintBoundary and rotated on the GPU via Transform.rotate.
        Positioned.fromRect(
          rect: armRect,
          child: IgnorePointer(
            key: const Key('vinyl_deck_tonearm_layer'),
            child: ListenableBuilder(
              listenable: armTransformListenable,
              builder: (context, child) {
                final engageProgress =
                    Curves.easeOutCubic.transform(tonearmAnimation.value);
                final scratchProg = scratchProgressListenable.value;
                final grooveProgress = scratchProg >= 0.0
                    ? scratchProg.clamp(0.0, 1.0)
                    : (durationMs > 0
                        ? (positionListenable.value.inMilliseconds / durationMs)
                            .clamp(0.0, 1.0)
                        : 0.0);
                final parkAngle = (1.0 - engageProgress) * -0.18;
                final grooveSweep = engageProgress * (grooveProgress * 0.24);
                final spinMicroTrack =
                    engageProgress * math.sin(armSpinListenable.value) * 0.009;
                final scratchKick =
                    engageProgress * scratchImpulseListenable.value;
                final totalArmAngle =
                    parkAngle + grooveSweep + spinMicroTrack + scratchKick;
                return Transform.rotate(
                  angle: totalArmAngle,
                  alignment: Alignment.topLeft,
                  origin: localArmPivot,
                  child: child,
                );
              },
              child: PlayerArtworkBoundary(
                child: CustomPaint(
                  key: const Key('vinyl_deck_tonearm_paint'),
                  painter: _EdgeTonearmPainter(
                    pivotCenter: localArmPivot,
                    discCenter: discCenter - armRect.topLeft,
                    discRadius: discRadius,
                    armScale: armScale,
                    tonearmAnimation: tonearmAnimation,
                    tonearmStyle: tonearmStyle,
                    scratchImpulseListenable: scratchImpulseListenable,
                    neonAccent: neonAccent,
                    neonSoft: neonSoft,
                    glowScale: glowScale,
                  ),
                ),
              ),
            ),
          ),
        ),

        // 5. Double-tap heart burst feedback centered over visible disc area
        Positioned(
          left: (isFullDisc ? discCenter.dx : discCenter.dx + discRadius * 0.25) -
              34,
          top: discCenter.dy - 34,
          width: 68,
          height: 68,
          child: IgnorePointer(
            child: AnimatedOpacity(
              duration: const Duration(milliseconds: 180),
              opacity: showDoubleTapHeart ? 1.0 : 0.0,
              child: AnimatedScale(
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeOutBack,
                scale: showDoubleTapHeart ? 1.15 : 0.65,
                child: Container(
                  decoration: BoxDecoration(
                    color: Colors.black.withAlpha(155),
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: neonAccent.withAlpha((110 + 70 * glowScale).round()),
                      width: 1.5,
                    ),
                  ),
                  child: Center(
                    child: VinylPlayerSvgIcon(
                      VinylPlayerGlyph.heartFilled,
                      size: 32,
                      color: neonAccent,
                      glowColor: neonAccent.withAlpha((165 * glowScale).round()),
                      glowBlur: 14 * glowScale,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Audiophile 180g heavyweight 12" vinyl disc painter with modulated micro-grooves,
/// mirror dead-wax run-out band, multi-layer bowtie anisotropic sheen, machined
/// double-hairline luxury inline edge border, embossed label press rings, and a
/// 3D brushed stainless-steel turntable spindle.
class _EdgeVinylDiscPainter extends CustomPainter {
  _EdgeVinylDiscPainter({
    required this.center,
    required this.radius,
    required this.labelRadius,
    required this.neonAccent,
    required this.neonSoft,
    required this.tonearmAnimation,
    this.isMinimal = false,
    this.glowScale = 1.0,
    this.renderOverlayOnly = false,
    this.fullCoverMode = false,
    this.discDesign = VinylDiscDesign.obsidianMaster,
    this.hasCustomOuterMedia = false,
    this.isFullDisc = false,
  }) : super(
          repaint: (renderOverlayOnly &&
                  !fullCoverMode &&
                  !hasCustomOuterMedia &&
                  discDesign == VinylDiscDesign.obsidianMaster)
              ? null
              : tonearmAnimation,
        );

  final Offset center;
  final double radius;
  final double labelRadius;
  final Color neonAccent;
  final Color neonSoft;
  final Animation<double> tonearmAnimation;
  final bool isMinimal;
  final double glowScale;
  final bool renderOverlayOnly;
  final bool fullCoverMode;
  final VinylDiscDesign discDesign;
  final bool hasCustomOuterMedia;
  final bool isFullDisc;

  bool get _needsOverlayGrooves =>
      fullCoverMode ||
      hasCustomOuterMedia ||
      discDesign != VinylDiscDesign.obsidianMaster;

  double get glowIntensity => (0.55 + (tonearmAnimation.value * 0.45)) * glowScale;

  void _paintLuxuryInlineEdge(Canvas canvas, Rect discRect) {
    final rimBandWidth = (radius * 0.056).clamp(9.5, 14.0);
    final outerInlineR = radius - rimBandWidth * 0.62;
    final innerInlineR = radius - rimBandWidth * 0.86;
    final channelR = radius - rimBandWidth * 0.98;

    // In full-cover mode, lay a sleek smoked-obsidian bezel strip under the inline
    // border so the machined edge reads like high-end vinyl over any album artwork.
    if (fullCoverMode) {
      canvas.drawCircle(
        center,
        radius - rimBandWidth * 0.5,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = rimBandWidth
          ..color = const Color(0xCC060609),
      );
    }

    // 1. Raised heavyweight 180g groove-guard bevel shoulder
    final guardRect = Rect.fromCircle(center: center, radius: radius - 2.0);
    canvas.drawCircle(
      center,
      radius - rimBandWidth * 0.46,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = rimBandWidth * 0.88
        ..shader = SweepGradient(
          colors: [
            Colors.white.withAlpha(18),
            Colors.white.withAlpha(42),
            Colors.white.withAlpha(10),
            Colors.black.withAlpha(90),
            Colors.white.withAlpha(14),
            Colors.white.withAlpha(32),
            Colors.black.withAlpha(75),
            Colors.white.withAlpha(18),
          ],
          stops: const [0.0, 0.14, 0.28, 0.44, 0.58, 0.72, 0.88, 1.0],
          transform: const GradientRotation(-0.68),
        ).createShader(guardRect),
    );

    // 2. Deep recessed micro-channel separating playing grooves from the inline border
    canvas.drawCircle(
      center,
      channelR,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2
        ..color = Colors.black.withAlpha(215),
    );
    // Faint bright inner cliff catching light on the groove-side lip
    canvas.drawCircle(
      center,
      channelR - 1.2,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.7
        ..color = Colors.white.withAlpha(34),
    );

    // 3. Primary machined luxury inline border (design-matched metal + accent kiss)
    final designPalette = resolveVinylDesignOpticalPalette(
      design: discDesign,
      neonSoft: neonSoft,
      isMinimal: isMinimal,
    );
    final accentTint = designPalette.rimAccent;
    final inlineOuterRect = Rect.fromCircle(center: center, radius: outerInlineR);
    canvas.drawCircle(
      center,
      outerInlineR,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.45
        ..shader = SweepGradient(
          colors: [
            const Color(0xFF424552).withAlpha(165),
            Colors.white.withAlpha(215),
            accentTint.withAlpha(235),
            const Color(0xFF7D8294).withAlpha(170),
            const Color(0xFF282A33).withAlpha(145),
            Colors.white.withAlpha(165),
            const Color(0xFF6B7080).withAlpha(155),
            const Color(0xFF424552).withAlpha(165),
          ],
          stops: const [0.0, 0.10, 0.20, 0.34, 0.50, 0.64, 0.80, 1.0],
          transform: const GradientRotation(-0.52),
        ).createShader(inlineOuterRect),
    );

    // Soft dark shadow tuck directly inside the primary inline border for crisp inlay relief
    canvas.drawCircle(
      center,
      outerInlineR - 1.15,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.9
        ..color = Colors.black.withAlpha(170),
    );

    // 4. Twin inner precision pinstripe (double-inlaid watchmaker rim)
    final inlineInnerRect = Rect.fromCircle(center: center, radius: innerInlineR);
    canvas.drawCircle(
      center,
      innerInlineR,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.85
        ..shader = SweepGradient(
          colors: [
            Colors.white.withAlpha(36),
            Colors.white.withAlpha(135),
            accentTint.withAlpha(145),
            Colors.white.withAlpha(32),
            Colors.white.withAlpha(22),
            Colors.white.withAlpha(96),
            Colors.white.withAlpha(36),
          ],
          stops: const [0.0, 0.12, 0.22, 0.38, 0.55, 0.68, 1.0],
          transform: const GradientRotation(-0.48),
        ).createShader(inlineInnerRect),
    );

    // 5. Outer 3D chamfered 180g PVC vinyl lip highlight
    canvas.drawCircle(
      center,
      radius - 1.2,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6
        ..shader = SweepGradient(
          colors: [
            Colors.white.withAlpha(32),
            const Color(0xFFFFF8EC).withAlpha(142),
            Colors.white.withAlpha(50),
            Colors.black.withAlpha(155),
            Colors.white.withAlpha(28),
            const Color(0xFFDDE6F8).withAlpha(96),
            Colors.white.withAlpha(32),
          ],
          stops: const [0.0, 0.14, 0.30, 0.52, 0.68, 0.82, 1.0],
          transform: const GradientRotation(-0.62),
        ).createShader(discRect),
    );

    // 6. Subtle natural room-light & stylus-lamp rim bounce on the beveled PVC edge
    //    (restrained photographic bounce instead of an artificial bright neon ring)
    final rimBounceColor = isMinimal
        ? const Color(0xFFEBE8E0)
        : Color.lerp(const Color(0xFFFFEED6), neonSoft, 0.52)!;
    canvas.drawCircle(
      center,
      radius - 0.5,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5.2 * (0.55 + 0.45 * glowScale)
        ..strokeCap = StrokeCap.round
        ..shader = SweepGradient(
          colors: [
            Colors.transparent,
            neonAccent.withAlpha((18 * glowIntensity).round()),
            rimBounceColor.withAlpha((40 * glowIntensity).round()),
            neonAccent.withAlpha((24 * glowIntensity).round()),
            Colors.transparent,
          ],
          stops: const [0.0, 0.08, 0.17, 0.28, 0.42],
          transform: const GradientRotation(-0.45),
        ).createShader(discRect),
    );
    canvas.drawCircle(
      center,
      radius - 0.5,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.35
        ..strokeCap = StrokeCap.round
        ..shader = SweepGradient(
          colors: [
            Colors.transparent,
            rimBounceColor.withAlpha((82 * glowIntensity).round()),
            const Color(0xFFFFFAF0).withAlpha((155 * glowIntensity).round()),
            rimBounceColor.withAlpha((74 * glowIntensity).round()),
            Colors.transparent,
          ],
          stops: const [0.0, 0.10, 0.18, 0.27, 0.39],
          transform: const GradientRotation(-0.42),
        ).createShader(discRect),
    );
  }

  void _paintGroovesAndOpticalSheen(Canvas canvas, Rect discRect) {
    final rimReserve = (radius * 0.058).clamp(10.5, 15.0);
    final deadWaxWidth = fullCoverMode ? 0.0 : (radius * 0.076).clamp(12.0, 18.5);
    final grooveStart = fullCoverMode
        ? 22.0
        : (labelRadius + 3.0 + deadWaxWidth);
    final grooveEnd = radius - rimReserve;
    final designPalette = resolveVinylDesignOpticalPalette(
      design: discDesign,
      neonSoft: neonSoft,
      isMinimal: isMinimal,
    );
    final translucentMedia =
        fullCoverMode || hasCustomOuterMedia || discDesign != VinylDiscDesign.obsidianMaster;

    // Mirror-smooth dead-wax run-out band around the center label (classic 180g vinyl)
    if (!fullCoverMode && deadWaxWidth > 4.0) {
      final runOutOuter = labelRadius + 3.0 + deadWaxWidth;
      canvas.drawCircle(
        center,
        labelRadius + 3.0 + deadWaxWidth * 0.5,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = deadWaxWidth
          ..color = hasCustomOuterMedia
              ? const Color(0x52050507)
              : designPalette.deadWaxColor,
      );
      // Mirror gloss sheen specifically across the smooth dead-wax ring
      canvas.drawCircle(
        center,
        labelRadius + 3.0 + deadWaxWidth * 0.5,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = deadWaxWidth - 1.0
          ..shader = SweepGradient(
            colors: [
              Colors.transparent,
              const Color(0xFFFFF8EE).withAlpha(24),
              Colors.transparent,
              Colors.transparent,
              const Color(0xFFDCE6FA).withAlpha(18),
              Colors.transparent,
            ],
            stops: const [0.0, 0.12, 0.24, 0.55, 0.65, 0.78],
            transform: const GradientRotation(-0.60),
          ).createShader(
            Rect.fromCircle(center: center, radius: runOutOuter),
          ),
      );
      // Crisp shoulder where music grooves end into mirror dead wax
      canvas.drawCircle(
        center,
        runOutOuter,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2
          ..color = Colors.black.withAlpha(hasCustomOuterMedia ? 135 : 210),
      );
      canvas.drawCircle(
        center,
        runOutOuter + 0.9,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.55
          ..color = const Color(0xFFFFF8EE).withAlpha(32),
      );
    }

    // Neon Grooves edition uses its bespoke pitch-black darkroom cyan micro-grooves
    // (skipping generic white softbox wash so crimson/amber trails & cyan reflection pop)
    if (discDesign == VinylDiscDesign.neonGrooves &&
        !fullCoverMode &&
        !hasCustomOuterMedia) {
      paintNeonGroovesCyanMicroGrooves(
        canvas: canvas,
        center: center,
        radius: radius,
        labelRadius: labelRadius,
      );
      return;
    }

    // High-density LP groove topography with musical loudness modulation
    final grooveCount = translucentMedia ? 96 : 138;
    final step = (grooveEnd - grooveStart) / grooveCount;
    final groovePaint = Paint()..style = PaintingStyle.stroke;

    for (var i = 0; i < grooveCount; i++) {
      final r = grooveStart + i * step;
      final norm = i / grooveCount;
      final isTrackGap = (norm - 0.21).abs() < 0.010 ||
          (norm - 0.45).abs() < 0.011 ||
          (norm - 0.68).abs() < 0.010 ||
          (norm - 0.87).abs() < 0.008;
      final isTrackShoulder = !isTrackGap &&
          ((norm - 0.21).abs() < 0.019 ||
              (norm - 0.45).abs() < 0.020 ||
              (norm - 0.68).abs() < 0.019 ||
              (norm - 0.87).abs() < 0.016);

      if (isTrackGap) {
        groovePaint
          ..color = designPalette.grooveDark.withAlpha(
            translucentMedia ? 92 : 205,
          )
          ..strokeWidth = 1.9;
      } else if (isTrackShoulder) {
        groovePaint
          ..color = designPalette.grooveLight.withAlpha(
            translucentMedia ? 26 : 34,
          )
          ..strokeWidth = 0.55;
      } else {
        final macroDynamics = 0.5 +
            0.32 * math.sin(norm * 23.0 + 0.4) +
            0.18 * math.cos(norm * 51.0 - 0.8);
        final microMod = 0.5 + 0.5 * math.sin(i * 1.13) * math.cos(i * 0.41);
        final mod = (macroDynamics * 0.65 + microMod * 0.35).clamp(0.0, 1.0);
        if (i.isEven) {
          final alpha = translucentMedia
              ? (10 + (mod * 18).round())
              : (8 + (mod * 22).round());
          groovePaint
            ..color = designPalette.grooveLight.withAlpha(alpha)
            ..strokeWidth = 0.40 + mod * 0.26;
        } else {
          final alpha = translucentMedia
              ? (18 + (mod * 24).round())
              : (46 + (mod * 52).round());
          groovePaint
            ..color = designPalette.grooveDark.withAlpha(alpha)
            ..strokeWidth = 0.48;
        }
      }
      canvas.drawCircle(center, r, groovePaint);
    }

    // Photographic 3-axis studio lighting reflections (stationary while wax turns underneath)
    canvas.save();
    if (!fullCoverMode && _needsOverlayGrooves) {
      // Clip optical sheen strictly to the outer vinyl ring so center cover art stays pristine
      final outerAnnulus = Path()
        ..fillType = PathFillType.evenOdd
        ..addOval(discRect)
        ..addOval(Rect.fromCircle(center: center, radius: labelRadius + 2.0));
      canvas.clipPath(outerAnnulus);
    } else {
      canvas.clipPath(Path()..addOval(discRect));
    }

    // Layer A: Broad overhead warm-white softbox key-light bowtie sweep
    final primarySheen = Paint()
      ..shader = SweepGradient(
        center: Alignment.center,
        startAngle: 0.0,
        endAngle: math.pi * 2,
        colors: [
          Colors.transparent,
          const Color(0xFFFFF9F0).withAlpha(fullCoverMode ? 10 : 14),
          const Color(0xFFFFF8EC).withAlpha(fullCoverMode ? 42 : 68),
          const Color(0xFFFFF9F0).withAlpha(fullCoverMode ? 12 : 18),
          Colors.transparent,
          Colors.transparent,
          const Color(0xFFE6EEFF).withAlpha(fullCoverMode ? 10 : 16),
          const Color(0xFFEDF3FF).withAlpha(fullCoverMode ? 32 : 48),
          const Color(0xFFE6EEFF).withAlpha(fullCoverMode ? 8 : 12),
          Colors.transparent,
        ],
        stops: const [0.0, 0.045, 0.11, 0.185, 0.26, 0.535, 0.595, 0.65, 0.715, 0.79],
        transform: const GradientRotation(-0.64),
      ).createShader(discRect);
    canvas.drawCircle(center, radius, primarySheen);

    // Layer B: Tight specular filament + authentic subtle vinyl micro-diffraction dispersion
    final glintCool = isMinimal
        ? const Color(0xFFE6E8F0)
        : const Color(0xFFCDE2FF);
    final glintWarm = isMinimal
        ? const Color(0xFFDCDCE4)
        : const Color(0xFFFFDFC0);
    final secondarySheen = Paint()
      ..shader = SweepGradient(
        center: Alignment.center,
        startAngle: 0.0,
        endAngle: math.pi * 2,
        colors: [
          Colors.transparent,
          glintCool.withAlpha(fullCoverMode ? 10 : 18),
          const Color(0xFFFFFFFF).withAlpha(fullCoverMode ? 30 : 48),
          glintWarm.withAlpha(fullCoverMode ? 10 : 16),
          Colors.transparent,
          Colors.transparent,
          glintCool.withAlpha(fullCoverMode ? 8 : 14),
          const Color(0xFFF6F8FF).withAlpha(fullCoverMode ? 18 : 30),
          glintWarm.withAlpha(fullCoverMode ? 6 : 10),
          Colors.transparent,
        ],
        stops: const [0.0, 0.095, 0.114, 0.135, 0.165, 0.62, 0.640, 0.655, 0.672, 0.70],
        transform: const GradientRotation(-0.59),
      ).createShader(discRect);
    canvas.drawCircle(center, radius, secondarySheen);

    // Layer C: Soft off-axis tungsten room lamp catchlight for 3D camera-lens depth
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..shader = SweepGradient(
          colors: [
            Colors.transparent,
            const Color(0xFFFFE4C2).withAlpha(fullCoverMode ? 8 : 15),
            Colors.transparent,
          ],
          stops: const [0.30, 0.37, 0.44],
          transform: const GradientRotation(-0.55),
        ).createShader(discRect),
    );

    // Layer D: Radial Fresnel depth falloff so wax has deep satin dimensionality
    if (!fullCoverMode) {
      canvas.drawCircle(
        center,
        radius,
        Paint()
          ..shader = RadialGradient(
            colors: [
              Colors.transparent,
              Colors.transparent,
              Colors.black.withAlpha(hasCustomOuterMedia ? 64 : 96),
            ],
            stops: const [0.0, 0.76, 1.0],
          ).createShader(discRect),
      );
      // Mask center label well cleanly ONLY on the base pass (overlay pass uses annular clip!)
      if (!renderOverlayOnly) {
        canvas.drawCircle(
          center,
          labelRadius + 2.5,
          Paint()..color = const Color(0xFF070609),
        );
      }
    }

    canvas.restore();
  }

  void _paintCenterLabelDetailsAndSpindle(Canvas canvas) {
    if (!fullCoverMode) {
      // Stationary overhead studio softbox falloff across the rotating matte paper label
      final labelRect = Rect.fromCircle(center: center, radius: labelRadius);
      canvas.drawCircle(
        center,
        labelRadius,
        Paint()
          ..shader = RadialGradient(
            center: const Alignment(-0.32, -0.36),
            radius: 1.05,
            colors: [
              const Color(0xFFFFFAF0).withAlpha(24),
              Colors.transparent,
              Colors.black.withAlpha(62),
            ],
            stops: const [0.0, 0.56, 1.0],
          ).createShader(labelRect),
      );

      // Recessed paper-label outer step-down bevel & directional key-light rim
      canvas.drawCircle(
        center,
        labelRadius + 0.9,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.8
          ..color = Colors.black.withAlpha(215),
      );
      canvas.drawCircle(
        center,
        labelRadius - 0.9,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.9
          ..shader = SweepGradient(
            colors: [
              const Color(0xFFFFF8EC).withAlpha(88),
              Colors.white.withAlpha(18),
              Colors.black.withAlpha(95),
              Colors.white.withAlpha(48),
              const Color(0xFFFFF8EC).withAlpha(88),
            ],
            transform: const GradientRotation(-0.7),
          ).createShader(labelRect),
      );

      // Authentic 12" LP embossed deep-groove pressing-die ring (3D shadow + highlight lip)
      final pressRingR = labelRadius * 0.36;
      canvas.drawCircle(
        center + const Offset(0.5, 0.7),
        pressRingR,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6
          ..color = Colors.black.withAlpha(115),
      );
      canvas.drawCircle(
        center - const Offset(0.4, 0.5),
        pressRingR - 0.9,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.85
          ..color = const Color(0xFFFFF8EC).withAlpha(48),
      );
      // Secondary faint outer stamper ring
      final outerStampR = labelRadius * 0.76;
      canvas.drawCircle(
        center,
        outerStampR,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.75
          ..color = Colors.black.withAlpha(42),
      );
    }

    // Precision CNC-machined stainless-steel turntable spindle & raw paper hole bevel
    final wellRadius = fullCoverMode ? 10.5 : 9.4;
    final collarRadius = fullCoverMode ? 7.2 : 6.4;
    final pinRadius = fullCoverMode ? 3.8 : 3.5;

    // Tiny raw punched paper fiber rim around the spindle hole
    if (!fullCoverMode) {
      canvas.drawCircle(
        center,
        wellRadius + 1.1,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2
          ..color = const Color(0xFFE8DFCE).withAlpha(56),
      );
    }

    // 1. Dark recessed center-hole shadow well (pure RadialGradient, zero blur FBO)
    final wellShadowCenter = center + const Offset(0.9, 1.4);
    final wellShadowR = wellRadius + 5.5;
    canvas.drawCircle(
      wellShadowCenter,
      wellShadowR,
      Paint()
        ..shader = RadialGradient(
          colors: [
            Colors.black.withAlpha(195),
            Colors.black.withAlpha(92),
            Colors.transparent,
          ],
          stops: const [0.55, 0.78, 1.0],
        ).createShader(
          Rect.fromCircle(center: wellShadowCenter, radius: wellShadowR),
        ),
    );
    canvas.drawCircle(
      center,
      wellRadius,
      Paint()..color = const Color(0xFF07070A),
    );
    canvas.drawCircle(
      center,
      wellRadius - 0.5,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.9
        ..color = Colors.white.withAlpha(58),
    );

    // 2. Brushed stainless-steel chamfered collar
    final collarRect = Rect.fromCircle(center: center, radius: collarRadius);
    canvas.drawCircle(
      center,
      collarRadius,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color(0xFFF6F7FC),
            Color(0xFFA6ACBE),
            Color(0xFF383C48),
            Color(0xFFD5DAE8),
          ],
          stops: [0.0, 0.35, 0.72, 1.0],
        ).createShader(collarRect),
    );
    canvas.drawCircle(
      center,
      collarRadius - 0.4,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.8
        ..color = Colors.white.withAlpha(168),
    );

    // 3. Tapered solid steel center spindle pin with 3D specular crown
    final pinShadowCenter = center + const Offset(1.0, 1.3);
    final pinShadowR = pinRadius + 2.8;
    canvas.drawCircle(
      pinShadowCenter,
      pinShadowR,
      Paint()
        ..shader = RadialGradient(
          colors: [
            Colors.black.withAlpha(185),
            Colors.transparent,
          ],
          stops: const [0.42, 1.0],
        ).createShader(
          Rect.fromCircle(center: pinShadowCenter, radius: pinShadowR),
        ),
    );
    final pinRect = Rect.fromCircle(center: center, radius: pinRadius);
    canvas.drawCircle(
      center,
      pinRadius,
      Paint()
        ..shader = const RadialGradient(
          center: Alignment(-0.38, -0.42),
          radius: 0.95,
          colors: [
            Color(0xFFFFFFFF),
            Color(0xFFC2C7D6),
            Color(0xFF424654),
          ],
          stops: [0.0, 0.48, 1.0],
        ).createShader(pinRect),
    );
  }

  @override
  void paint(Canvas canvas, Size size) {
    final discRect = Rect.fromCircle(center: center, radius: radius);

    if (renderOverlayOnly) {
      if (_needsOverlayGrooves) {
        _paintGroovesAndOpticalSheen(canvas, discRect);
        _paintLuxuryInlineEdge(canvas, discRect);
      }
      _paintCenterLabelDetailsAndSpindle(canvas);
      return;
    }

    // Soft outer ambient neon aura concentrated at the bottom-right rim (stylus side)
    final rimGlowCenter = center + Offset(radius * 0.68, radius * 0.54);
    canvas.drawCircle(
      rimGlowCenter,
      radius * 0.45,
      Paint()
        ..shader = RadialGradient(
          colors: [
            neonAccent.withAlpha((148 * glowIntensity).round()),
            neonAccent.withAlpha((52 * glowIntensity).round()),
            Colors.transparent,
          ],
          stops: const [0.0, 0.46, 1.0],
        ).createShader(
          Rect.fromCircle(center: rimGlowCenter, radius: radius * 0.45),
        ),
    );

    // Deep studio drop shadow + tight contact ambient occlusion under platter
    // Pure GPU RadialGradient shadows scaled proportionally to disc radius so
    // full-disc landscape view never develops a banded halo or clipped shadow edge.
    final deepShadowCenter = isFullDisc
        ? center + Offset(radius * 0.02, radius * 0.045)
        : center + const Offset(7, 14);
    final deepShadowR = isFullDisc ? radius * 1.15 : radius + 34.0;
    canvas.drawCircle(
      deepShadowCenter,
      deepShadowR,
      Paint()
        ..shader = RadialGradient(
          colors: [
            Colors.black.withAlpha(isFullDisc ? 190 : 205),
            Colors.black.withAlpha(isFullDisc ? 148 : 170),
            Colors.black.withAlpha(isFullDisc ? 64 : 80),
            Colors.black.withAlpha(isFullDisc ? 18 : 24),
            Colors.transparent,
          ],
          stops: isFullDisc
              ? const [0.0, 0.78, 0.86, 0.93, 1.0]
              : const [0.0, 0.74, 0.85, 0.93, 1.0],
        ).createShader(
          Rect.fromCircle(center: deepShadowCenter, radius: deepShadowR),
        ),
    );
    final contactShadowCenter = isFullDisc
        ? center + Offset(radius * 0.01, radius * 0.024)
        : center + const Offset(2, 5);
    final contactShadowR = isFullDisc ? radius * 1.055 : radius + 12.0;
    canvas.drawCircle(
      contactShadowCenter,
      contactShadowR,
      Paint()
        ..shader = RadialGradient(
          colors: [
            Colors.black.withAlpha(isFullDisc ? 172 : 190),
            Colors.black.withAlpha(isFullDisc ? 68 : 95),
            Colors.transparent,
          ],
          stops: isFullDisc
              ? const [0.85, 0.93, 1.0]
              : const [0.84, 0.94, 1.0],
        ).createShader(
          Rect.fromCircle(center: contactShadowCenter, radius: contactShadowR),
        ),
    );

    // Machined brushed-aluminum turntable platter bevel peeking beneath the record
    final platterR = radius + 3.0;
    canvas.drawCircle(
      center,
      platterR,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4.6
        ..shader = const SweepGradient(
          colors: [
            Color(0xFF1A1C22),
            Color(0xFF7D8394),
            Color(0xFF2B2E38),
            Color(0xFF101116),
            Color(0xFF565B6C),
            Color(0xFF1A1C22),
          ],
          stops: [0.0, 0.16, 0.32, 0.54, 0.74, 1.0],
          transform: GradientRotation(-0.65),
        ).createShader(Rect.fromCircle(center: center, radius: platterR)),
    );
    // Crisp dark shadow seam between aluminum platter and 180g PVC vinyl edge
    canvas.drawCircle(
      center,
      radius + 0.6,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4
        ..color = Colors.black.withAlpha(220),
    );

    // In full-cover mode, rotating artwork sits on top of this base disc; stop here
    // and let the overlay pass paint grooves, bowtie sheen, inline border & spindle.
    if (fullCoverMode) {
      canvas.drawCircle(center, radius, Paint()..color = const Color(0xFF07070A));
      return;
    }

    // Base vinyl wax pressing body (180g Obsidian / Liquid Marble / 24K Master / Hologram Prism)
    paintVinylDesignBaseWax(
      canvas: canvas,
      center: center,
      radius: radius,
      labelRadius: labelRadius,
      discRect: discRect,
      design: discDesign,
      neonAccent: neonAccent,
      neonSoft: neonSoft,
      isMinimal: isMinimal,
    );

    // When custom outer media or a textured collector design is active, grooves & sheen
    // are painted in the stationary overlay pass (Layer 2b) ON TOP of rotating wax/media.
    if (!_needsOverlayGrooves) {
      _paintGroovesAndOpticalSheen(canvas, discRect);
      _paintLuxuryInlineEdge(canvas, discRect);
    }
  }

  @override
  bool shouldRepaint(covariant _EdgeVinylDiscPainter oldDelegate) {
    return oldDelegate.center != center ||
        oldDelegate.radius != radius ||
        oldDelegate.labelRadius != labelRadius ||
        oldDelegate.neonAccent != neonAccent ||
        oldDelegate.neonSoft != neonSoft ||
        oldDelegate.isMinimal != isMinimal ||
        oldDelegate.glowScale != glowScale ||
        oldDelegate.fullCoverMode != fullCoverMode ||
        oldDelegate.discDesign != discDesign ||
        oldDelegate.hasCustomOuterMedia != hasCustomOuterMedia ||
        oldDelegate.isFullDisc != isFullDisc ||
        oldDelegate.renderOverlayOnly != renderOverlayOnly ||
        oldDelegate.tonearmAnimation != tonearmAnimation;
  }
}

/// Physical surface cues that physically ROTATE with the spinning vinyl record
/// (painted once into the rotating RepaintBoundary — zero per-frame CPU cost):
/// - Technics-style cast-aluminum platter strobe dots along the outer rim
/// - Collector wax textures (Liquid Marble swirls, 24K gold grain, Prism fans)
/// - True Archimedean dead-wax run-out spiral + hand-etched mastering matrix marks
/// - Microscopic vinyl dust motes & ultra-faint curved sleeve-removal hairlines
class _RotatingVinylWaxDetailPainter extends CustomPainter {
  const _RotatingVinylWaxDetailPainter({
    required this.discRadius,
    required this.labelRadius,
    required this.fullCoverMode,
    required this.discDesign,
    required this.neonAccent,
    required this.neonSoft,
    required this.seed,
  });

  final double discRadius;
  final double labelRadius;
  final bool fullCoverMode;
  final VinylDiscDesign discDesign;
  final Color neonAccent;
  final Color neonSoft;
  final int seed;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width * 0.5, size.height * 0.5);
    final rng = math.Random(seed ^ 0x51A7B3);

    // 1. Rotating Technics SL-1200 machined aluminum platter strobe dots along outer bevel
    final strobeR = discRadius + 3.0;
    const dotCount = 120;
    final strobePaint = Paint()..style = PaintingStyle.fill;
    for (var i = 0; i < dotCount; i++) {
      final theta = (i / dotCount) * math.pi * 2.0;
      final isMajor = i % 3 == 0;
      final dx = center.dx + strobeR * math.cos(theta);
      final dy = center.dy + strobeR * math.sin(theta);
      strobePaint.color =
          const Color(0xFFDCE2F0).withAlpha(isMajor ? 148 : 82);
      canvas.drawCircle(Offset(dx, dy), isMajor ? 1.15 : 0.72, strobePaint);
    }

    // 2. Design-specific rotating wax texture (procedural pressings only; image-backed pressings use WebP ring layer)
    if (!fullCoverMode) {
      if (!discDesign.hasArtworkAsset) {
        paintVinylDesignRotatingTexture(
          canvas: canvas,
          center: center,
          discRadius: discRadius,
          labelRadius: labelRadius,
          design: discDesign,
          neonAccent: neonAccent,
          neonSoft: neonSoft,
          seed: seed,
        );
      }

      // 3. True Archimedean dead-wax run-out spiral + locked inner groove
      final deadWaxWidth = (discRadius * 0.076).clamp(12.0, 18.5);
      final rOuter = labelRadius + 3.0 + deadWaxWidth * 0.88;
      final rInner = labelRadius + 4.8;
      final spiralPath = Path();
      const steps = 64;
      const turns = 1.65;
      for (var i = 0; i <= steps; i++) {
        final t = i / steps;
        final a = t * turns * math.pi * 2.0 + 0.4;
        final r = rOuter + (rInner - rOuter) * t;
        final px = center.dx + r * math.cos(a);
        final py = center.dy + r * math.sin(a);
        if (i == 0) {
          spiralPath.moveTo(px, py);
        } else {
          spiralPath.lineTo(px, py);
        }
      }
      canvas.drawPath(
        spiralPath,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.6
          ..color = const Color(0xFFFFF8EC).withAlpha(30),
      );
      // Locked eccentric run-out circle
      canvas.drawCircle(
        center,
        rInner,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.55
          ..color = Colors.white.withAlpha(22),
      );

      // Hand-etched mastering matrix ticks in the dead-wax band
      final etchR = labelRadius + 3.0 + deadWaxWidth * 0.50;
      final etchPaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.55
        ..strokeCap = StrokeCap.round
        ..color = Colors.white.withAlpha(24);
      for (var k = 0; k < 14; k++) {
        final a = 1.15 + k * 0.042;
        final r0 = etchR - (k.isEven ? 1.2 : 0.7);
        final r1 = etchR + (k % 3 == 0 ? 1.4 : 0.9);
        canvas.drawLine(
          Offset(center.dx + r0 * math.cos(a), center.dy + r0 * math.sin(a)),
          Offset(
            center.dx + r1 * math.cos(a + 0.015),
            center.dy + r1 * math.sin(a + 0.015),
          ),
          etchPaint,
        );
      }
    }

    // 4. Ultra-faint curved sleeve-removal hairline scuffs (only visible in real camera close-ups)
    final scuffPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.45
      ..strokeCap = StrokeCap.round;
    for (var s = 0; s < 4; s++) {
      final r = (fullCoverMode ? discRadius * 0.30 : labelRadius + 18.0) +
          rng.nextDouble() *
              math.max(10.0, discRadius - (fullCoverMode ? discRadius * 0.38 : labelRadius + 32.0));
      final startA = rng.nextDouble() * math.pi * 2.0;
      final sweepA = 0.14 + rng.nextDouble() * 0.22;
      scuffPaint.color = const Color(0xFFFFF8EE)
          .withAlpha(fullCoverMode ? 12 : (14 + rng.nextInt(10)));
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: r),
        startA,
        sweepA,
        false,
        scuffPaint,
      );
    }

    // 5. Microscopic real-world vinyl dust specks orbiting naturally with the platter
    final dustPaint = Paint()..style = PaintingStyle.fill;
    final dustCount = fullCoverMode ? 18 : 34;
    final minDustR = fullCoverMode ? 18.0 : (labelRadius + 6.0);
    final maxDustR = discRadius - 10.0;
    for (var i = 0; i < dustCount; i++) {
      final a = rng.nextDouble() * math.pi * 2.0;
      final r = minDustR + math.sqrt(rng.nextDouble()) * math.max(4.0, maxDustR - minDustR);
      final dx = center.dx + r * math.cos(a);
      final dy = center.dy + r * math.sin(a);
      final sz = 0.45 + rng.nextDouble() * 0.72;
      dustPaint.color = const Color(0xFFF4F1EA)
          .withAlpha((fullCoverMode ? 22 : 34) + rng.nextInt(42));
      canvas.drawCircle(Offset(dx, dy), sz, dustPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _RotatingVinylWaxDetailPainter oldDelegate) {
    return oldDelegate.discRadius != discRadius ||
        oldDelegate.labelRadius != labelRadius ||
        oldDelegate.fullCoverMode != fullCoverMode ||
        oldDelegate.discDesign != discDesign ||
        oldDelegate.neonAccent != neonAccent ||
        oldDelegate.neonSoft != neonSoft ||
        oldDelegate.seed != seed;
  }
}

/// Brushed metallic S/J tonearm, machined pivot hub, matte-black cartridge,
/// and glowing neon stylus flare at the vinyl contact point.
class _EdgeTonearmPainter extends CustomPainter {
  _EdgeTonearmPainter({
    required this.pivotCenter,
    required this.discCenter,
    required this.discRadius,
    this.armScale = 1.0,
    required this.tonearmAnimation,
    this.tonearmStyle = VinylTonearmStyle.brushedS,
    required this.scratchImpulseListenable,
    required this.neonAccent,
    required this.neonSoft,
    this.glowScale = 1.0,
  }) : super(
          repaint: Listenable.merge([
            tonearmAnimation,
            scratchImpulseListenable,
          ]),
        );

  final Offset pivotCenter;
  final Offset discCenter;
  final double discRadius;
  final double armScale;
  final Animation<double> tonearmAnimation;
  final VinylTonearmStyle tonearmStyle;
  final ValueListenable<double> scratchImpulseListenable;
  final Color neonAccent;
  final Color neonSoft;
  final double glowScale;

  @override
  void paint(Canvas canvas, Size size) {
    final engageProgress =
        Curves.easeOutCubic.transform(tonearmAnimation.value);
    // Long sweeping tonearm matching reference proportions, with stylus resting
    // slightly inside the vinyl grooves (90% radius at 0.62 rad) and clearing
    // the lower curved lyrics arc below.
    // Rotation around pivotCenter is handled on the GPU by the parent Transform.rotate.
    const grooveAngle = 0.62;
    final grooveRadius = discRadius * 0.90;
    final engagedTip = discCenter +
        Offset(
          grooveRadius * math.cos(grooveAngle),
          grooveRadius * math.sin(grooveAngle),
        );

    final armVector = engagedTip - pivotCenter;
    final headshellBase =
        engagedTip + Offset(20.0 * armScale, -22.0 * armScale);
    // Geometry varies cleanly per tonearm style:
    // - Silver S-Arm: sweeping studio S-curve
    // - Carbon Blade: razor-straight audiophile carbon wand
    // - Gold J-Arm: pronounced vintage Technics/Luxman J-curve
    final midBend = switch (tonearmStyle) {
      VinylTonearmStyle.brushedS => pivotCenter +
          Offset(
            armVector.dx * 0.56 + 22.0 * armScale,
            armVector.dy * 0.78 + 4.0 * armScale,
          ),
      VinylTonearmStyle.carbonStraight =>
        Offset.lerp(pivotCenter, headshellBase, 0.52)!,
      VinylTonearmStyle.champagneStudio => pivotCenter +
          Offset(
            armVector.dx * 0.36 + 34.0 * armScale,
            armVector.dy * 0.84 + 10.0 * armScale,
          ),
    };

    // 1. Soft multi-pass feathered tonearm cast shadow (0 offscreen MaskFilter.blur FBOs;
    //    6 smooth quadratic-falloff layers look soft & natural with zero GPU FBO churn)
    final ambientShadowPath = Path()
      ..moveTo(pivotCenter.dx + 4 * armScale, pivotCenter.dy + 11 * armScale)
      ..quadraticBezierTo(
        midBend.dx + 6 * armScale,
        midBend.dy + 13 * armScale,
        headshellBase.dx + 5 * armScale,
        headshellBase.dy + 11 * armScale,
      );
    final contactShadowPath = Path()
      ..moveTo(pivotCenter.dx + 2 * armScale, pivotCenter.dy + 6 * armScale)
      ..quadraticBezierTo(
        midBend.dx + 3 * armScale,
        midBend.dy + 7 * armScale,
        headshellBase.dx + 3 * armScale,
        headshellBase.dy + 6 * armScale,
      );
    for (final (width, alpha) in const [
      (34.0, 9),
      (27.0, 13),
      (21.0, 17),
      (16.0, 22),
    ]) {
      canvas.drawPath(
        ambientShadowPath,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = width * armScale
          ..strokeCap = StrokeCap.round
          ..color = Colors.black.withAlpha(alpha),
      );
    }
    for (final (width, alpha) in const [
      (13.0, 26),
      (9.0, 34),
    ]) {
      canvas.drawPath(
        contactShadowPath,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = width * armScale
          ..strokeCap = StrokeCap.round
          ..color = Colors.black.withAlpha(alpha),
      );
    }

    // 2. Knurled counterweight cylinder + tracking-force calibration dial behind pivot
    const localTailEnd = Offset(17.0, -48.0);
    final tailAngle = math.atan2(localTailEnd.dy, localTailEnd.dx);
    final weightColors = switch (tonearmStyle) {
      VinylTonearmStyle.brushedS => const [
          Color(0xFF2B2D35),
          Color(0xFFE6EAF5),
          Color(0xFF9398A8),
          Color(0xFF22242B),
        ],
      VinylTonearmStyle.carbonStraight => const [
          Color(0xFF141519),
          Color(0xFF3E414C),
          Color(0xFF1A1C22),
          Color(0xFF0A0B0E),
        ],
      VinylTonearmStyle.champagneStudio => const [
          Color(0xFF5C4114),
          Color(0xFFF9E2A8),
          Color(0xFFC2923E),
          Color(0xFF3E2B0C),
        ],
    };
    canvas.save();
    canvas.translate(pivotCenter.dx, pivotCenter.dy);
    canvas.scale(armScale);
    // Counterweight rear shaft
    canvas.drawLine(
      Offset.zero,
      localTailEnd,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 6.2
        ..strokeCap = StrokeCap.round
        ..shader = LinearGradient(colors: weightColors)
            .createShader(Rect.fromPoints(Offset.zero, localTailEnd)),
    );
    // Machined knurled counterweight drum & tracking-force ring
    canvas.save();
    canvas.rotate(tailAngle);
    final cwDrum = RRect.fromRectAndRadius(
      const Rect.fromLTWH(20.0, -10.5, 22.0, 21.0),
      const Radius.circular(3.0),
    );
    canvas.drawRRect(
      cwDrum.shift(const Offset(2, 4)),
      Paint()..color = Colors.black.withAlpha(110),
    );
    canvas.drawRRect(
      cwDrum,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: weightColors,
          stops: const [0.0, 0.28, 0.68, 1.0],
        ).createShader(cwDrum.outerRect),
    );
    // Fine knurling grooves across counterweight barrel
    final knurlPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.75
      ..color = Colors.black.withAlpha(95);
    for (var kx = 24.0; kx <= 38.0; kx += 2.6) {
      canvas.drawLine(Offset(kx, -9.5), Offset(kx, 9.5), knurlPaint);
    }
    // Black calibrated tracking-force dial ring at front of counterweight
    final dialRing = RRect.fromRectAndRadius(
      const Rect.fromLTWH(16.0, -9.5, 5.5, 19.0),
      const Radius.circular(1.4),
    );
    canvas.drawRRect(dialRing, Paint()..color = const Color(0xFF101116));
    canvas.drawRRect(
      dialRing,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.7
        ..color = Colors.white.withAlpha(78),
    );
    // Micro white tracking-force ticks on dial ring
    final tickP = Paint()
      ..color = Colors.white.withAlpha(165)
      ..strokeWidth = 0.8;
    for (var ty = -6.0; ty <= 6.0; ty += 3.0) {
      canvas.drawLine(Offset(17.2, ty), Offset(20.2, ty), tickP);
    }
    canvas.restore();
    canvas.restore();

    // 3. Tonearm wand tube (Brushed Silver, Matte Carbon Blade, or Vintage Champagne Gold)
    final armPath = Path()
      ..moveTo(pivotCenter.dx, pivotCenter.dy)
      ..quadraticBezierTo(
        midBend.dx,
        midBend.dy,
        headshellBase.dx,
        headshellBase.dy,
      );
    final armBounds = Rect.fromPoints(pivotCenter, headshellBase).inflate(20);
    final tubeColors = switch (tonearmStyle) {
      VinylTonearmStyle.brushedS => const [
          Color(0xFF3E404A),
          Color(0xFFECEFF8),
          Color(0xFF8C909E),
          Color(0xFF282930),
        ],
      VinylTonearmStyle.carbonStraight => const [
          Color(0xFF15161B),
          Color(0xFF363942),
          Color(0xFF1D1F26),
          Color(0xFF0C0D10),
        ],
      VinylTonearmStyle.champagneStudio => const [
          Color(0xFF6A4C18),
          Color(0xFFFFE7A8),
          Color(0xFFC59643),
          Color(0xFF4D350E),
        ],
    };
    canvas.drawPath(
      armPath,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth =
            (tonearmStyle == VinylTonearmStyle.carbonStraight ? 7.0 : 8.2) *
                armScale
        ..strokeCap = StrokeCap.round
        ..shader = LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: tubeColors,
          stops: const [0.0, 0.34, 0.72, 1.0],
        ).createShader(armBounds),
    );
    // Crisp specular ridge highlight along wand
    canvas.drawPath(
      armPath,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth =
            (tonearmStyle == VinylTonearmStyle.carbonStraight ? 1.2 : 1.7) *
                armScale
        ..strokeCap = StrokeCap.round
        ..color = switch (tonearmStyle) {
          VinylTonearmStyle.brushedS => Colors.white.withAlpha(195),
          VinylTonearmStyle.carbonStraight => const Color(0xFFE0B354).withAlpha(135),
          VinylTonearmStyle.champagneStudio => const Color(0xFFFFF4D2).withAlpha(220),
        },
    );
    // Gold titanium locking collar near headshell on Carbon Blade & Gold J-Arm
    if (tonearmStyle != VinylTonearmStyle.brushedS) {
      final collarPt = Offset.lerp(midBend, headshellBase, 0.84)!;
      canvas.drawCircle(
        collarPt,
        5.0 * armScale,
        Paint()
          ..color = tonearmStyle == VinylTonearmStyle.carbonStraight
              ? const Color(0xFFD9A94C)
              : const Color(0xFFF6D98E),
      );
    }

    // 4. Realistic Technics-style warm stylus target-lamp illumination on the grooves
    if (engageProgress > 0.05) {
      final scratchBoost =
          (scratchImpulseListenable.value.abs() * 10.0).clamp(0.0, 0.45);
      final lampColor = Color.lerp(const Color(0xFFFFF3DC), neonSoft, 0.32)!;
      final flareAlpha =
          (145 * engageProgress * (glowScale + scratchBoost)).round().clamp(0, 220);
      final flareRadius =
          28.0 * armScale * (0.65 + 0.35 * glowScale + scratchBoost * 0.35);
      canvas.drawCircle(
        engagedTip + Offset(1 * armScale, 4 * armScale),
        flareRadius,
        Paint()
          ..shader = RadialGradient(
            colors: [
              lampColor.withAlpha(flareAlpha),
              neonAccent.withAlpha((flareAlpha * 0.36).round()),
              Colors.transparent,
            ],
            stops: const [0.0, 0.44, 1.0],
          ).createShader(
            Rect.fromCircle(
              center: engagedTip + Offset(1 * armScale, 4 * armScale),
              radius: flareRadius,
            ),
          ),
      );
    }

    // 5. Perforated audiophile headshell + SME bayonet locking nut + visible cartridge,
    //    silver cantilever, diamond stylus tip, mounting screws & chrome cueing finger-lift
    final tipAngle = math.atan2(
      engagedTip.dy - headshellBase.dy,
      engagedTip.dx - headshellBase.dx,
    );
    canvas.save();
    canvas.translate(engagedTip.dx, engagedTip.dy);
    canvas.rotate(tipAngle);
    canvas.scale(armScale);

    // Knurled SME bayonet locking collar joining S-tube to headshell
    final collarRect = RRect.fromRectAndRadius(
      const Rect.fromLTWH(-43.5, -5.8, 9.5, 11.6),
      const Radius.circular(1.8),
    );
    canvas.drawRRect(
      collarRect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color(0xFF434754),
            Color(0xFFF2F5FC),
            Color(0xFF7B8090),
            Color(0xFF1F2128),
          ],
        ).createShader(collarRect.outerRect),
    );
    final collarKnurl = Paint()
      ..color = Colors.black.withAlpha(115)
      ..strokeWidth = 0.7;
    for (var cx = -41.5; cx <= -35.5; cx += 2.0) {
      canvas.drawLine(Offset(cx, -5.2), Offset(cx, 5.2), collarKnurl);
    }

    // Curved brushed-chrome cueing finger-lift hook extending from outer side of headshell
    final liftPath = Path()
      ..moveTo(-12, -10.5)
      ..quadraticBezierTo(-2, -15.5, 6, -19.0);
    canvas.drawPath(
      liftPath.shift(const Offset(1.5, 3.0)),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4
        ..strokeCap = StrokeCap.round
        ..color = Colors.black.withAlpha(110),
    );
    canvas.drawPath(
      liftPath,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.1
        ..strokeCap = StrokeCap.round
        ..color = const Color(0xFFDCE1EE),
    );
    canvas.drawPath(
      liftPath,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.8
        ..strokeCap = StrokeCap.round
        ..color = Colors.white.withAlpha(220),
    );

    // Soft zero-FBO radial oval shadow beneath headshell & cartridge
    final headShadowRect = Rect.fromCenter(
      center: const Offset(-9, 6.5),
      width: 62,
      height: 36,
    );
    canvas.drawOval(
      headShadowRect,
      Paint()
        ..shader = RadialGradient(
          colors: [
            Colors.black.withAlpha(112),
            Colors.black.withAlpha(42),
            Colors.transparent,
          ],
          stops: const [0.0, 0.55, 1.0],
        ).createShader(headShadowRect),
    );

    // Exposed silver cantilever & diamond stylus tip touching the vinyl groove
    canvas.drawLine(
      const Offset(8.0, 0.0),
      const Offset(14.5, 0.0),
      Paint()
        ..color = const Color(0xFFE6EAF5)
        ..strokeWidth = 1.25
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawCircle(
      const Offset(14.8, 0.0),
      1.6,
      Paint()..color = const Color(0xFFFFF8EC),
    );

    // Anodized matte-obsidian headshell body
    final cartridgeRect = RRect.fromRectAndRadius(
      const Rect.fromLTWH(-34, -11.5, 44, 23),
      const Radius.circular(4.2),
    );
    canvas.drawRRect(
      cartridgeRect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color(0xFF343640),
            Color(0xFF15161C),
            Color(0xFF07070B),
          ],
          stops: [0.0, 0.45, 1.0],
        ).createShader(cartridgeRect.outerRect),
    );
    // Top specular chamfer + crisp anodized edge
    canvas.drawRRect(
      cartridgeRect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.95
        ..color = Colors.white.withAlpha(64),
    );
    // Machined audiophile weight-reduction slots & twin stainless mounting bolt heads
    final slotPaint = Paint()..color = const Color(0xFF040407);
    for (final sy in const [-5.2, 5.2]) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset(-22.0, sy), width: 11.5, height: 2.4),
          const Radius.circular(1.2),
        ),
        slotPaint,
      );
      // Stainless cartridge mounting screw head
      final screwCenter = Offset(-6.5, sy);
      canvas.drawCircle(
        screwCenter,
        2.3,
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFFF5F7FC), Color(0xFF6B7080)],
          ).createShader(Rect.fromCircle(center: screwCenter, radius: 2.3)),
      );
      canvas.drawLine(
        Offset(screwCenter.dx - 1.3, screwCenter.dy),
        Offset(screwCenter.dx + 1.3, screwCenter.dy),
        Paint()
          ..color = const Color(0xFF1B1D24)
          ..strokeWidth = 0.7,
      );
    }
    // Warm-white / accent stylus underside reflection along cartridge lip
    canvas.drawLine(
      const Offset(-18, 10.6),
      const Offset(8, 10.6),
      Paint()
        ..color = Color.lerp(const Color(0xFFFFF2D8), neonSoft, 0.45)!
            .withAlpha((155 * engageProgress * glowScale).round())
        ..strokeWidth = 1.6
        ..strokeCap = StrokeCap.round,
    );
    canvas.restore();

    // 6. Sleek minimalist machined gimbal base matched to the active arm finish
    canvas.save();
    canvas.translate(pivotCenter.dx, pivotCenter.dy);
    canvas.scale(armScale);
    const outerPivotR = 33.0;
    const pivotShadowCenter = Offset(0, 6);
    const pivotShadowR = outerPivotR + 15.0;
    canvas.drawCircle(
      pivotShadowCenter,
      pivotShadowR,
      Paint()
        ..shader = RadialGradient(
          colors: [
            Colors.black.withAlpha(185),
            Colors.black.withAlpha(78),
            Colors.transparent,
          ],
          stops: const [0.54, 0.78, 1.0],
        ).createShader(
          Rect.fromCircle(center: pivotShadowCenter, radius: pivotShadowR),
        ),
    );

    final (
      List<Color> baseColors,
      Color rimColor,
      Color wellStrokeColor,
      List<Color> yokeColors,
      Color yokeRimColor,
      Color pinColor,
      List<Color> capColors,
      Color capRimColor,
      List<Color> screwColors,
    ) = switch (tonearmStyle) {
      VinylTonearmStyle.brushedS => (
          const [Color(0xFF424652), Color(0xFF1E2028), Color(0xFF0E0F14)],
          Colors.white.withAlpha(115),
          Colors.white.withAlpha(46),
          const [Color(0xFF6B7080), Color(0xFF2D303A), Color(0xFF181A20)],
          Colors.white.withAlpha(108),
          const Color(0xFFEAEEF8),
          const [
            Color(0xFF6F7482),
            Color(0xFFF2F5FC),
            Color(0xFF8A8F9E),
            Color(0xFF3E414C),
            Color(0xFFDDE2EE),
            Color(0xFF6F7482),
          ],
          Colors.white.withAlpha(165),
          const [Color(0xFFFFFFFF), Color(0xFF8E94A6)],
        ),
      VinylTonearmStyle.carbonStraight => (
          const [Color(0xFF262830), Color(0xFF121318), Color(0xFF08090C)],
          const Color(0xFFD9A94C).withAlpha(165),
          const Color(0xFFD9A94C).withAlpha(72),
          const [Color(0xFF383B45), Color(0xFF18191F), Color(0xFF0C0D11)],
          const Color(0xFFD9A94C).withAlpha(120),
          const Color(0xFFE0B354),
          const [
            Color(0xFF22242C),
            Color(0xFF4E5260),
            Color(0xFF262832),
            Color(0xFF111216),
            Color(0xFF3C404C),
            Color(0xFF22242C),
          ],
          const Color(0xFFE0B354).withAlpha(175),
          const [Color(0xFFF5D487), Color(0xFF8C6924)],
        ),
      VinylTonearmStyle.champagneStudio => (
          const [Color(0xFF564122), Color(0xFF261C0D), Color(0xFF120D06)],
          const Color(0xFFF6DC9A).withAlpha(185),
          const Color(0xFFEBC974).withAlpha(96),
          const [Color(0xFF8C6B32), Color(0xFF4A3615), Color(0xFF281C0A)],
          const Color(0xFFF8E3AC).withAlpha(165),
          const Color(0xFFFFEAB5),
          const [
            Color(0xFF8F6C2E),
            Color(0xFFFFEAB0),
            Color(0xFFC99B45),
            Color(0xFF5E4316),
            Color(0xFFF3D487),
            Color(0xFF8F6C2E),
          ],
          const Color(0xFFFFF1C7).withAlpha(195),
          const [Color(0xFFFFF5D6), Color(0xFFA07529)],
        ),
    };

    // Outer satin circular baseplate with chamfered hairline bezel
    canvas.drawCircle(
      Offset.zero,
      outerPivotR,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-0.28, -0.32),
          colors: baseColors,
        ).createShader(
          Rect.fromCircle(center: Offset.zero, radius: outerPivotR),
        ),
    );
    canvas.drawCircle(
      Offset.zero,
      outerPivotR - 0.65,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.15
        ..color = rimColor,
    );

    // Recessed inner bearing well + hairline bevel
    const wellR = 23.0;
    canvas.drawCircle(
      Offset.zero,
      wellR,
      Paint()..color = Colors.black.withAlpha(92),
    );
    canvas.drawCircle(
      Offset.zero,
      wellR,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.85
        ..color = wellStrokeColor,
    );

    // Slim dual-axis gimbal yoke bridge with flush bearing pins
    canvas.save();
    canvas.rotate(tailAngle + math.pi * 0.5);
    final yokeRect = RRect.fromRectAndRadius(
      Rect.fromCenter(center: Offset.zero, width: 34.0, height: 10.5),
      const Radius.circular(5.25),
    );
    canvas.drawRRect(
      yokeRect.shift(const Offset(0, 2.0)),
      Paint()..color = Colors.black.withAlpha(115),
    );
    canvas.drawRRect(
      yokeRect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: yokeColors,
        ).createShader(yokeRect.outerRect),
    );
    canvas.drawRRect(
      yokeRect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.75
        ..color = yokeRimColor,
    );
    for (final sx in const [-12.5, 12.5]) {
      canvas.drawCircle(
        Offset(sx, 0),
        2.5,
        Paint()..color = const Color(0xFF0A0B0F),
      );
      canvas.drawCircle(
        Offset(sx, 0),
        1.55,
        Paint()..color = pinColor,
      );
    }
    canvas.restore();

    // Brushed conical center cap + flush precision pivot screw
    const capR = 12.5;
    canvas.drawCircle(
      const Offset(0, 1.5),
      capR + 1.0,
      Paint()..color = Colors.black.withAlpha(95),
    );
    canvas.drawCircle(
      Offset.zero,
      capR,
      Paint()
        ..shader = SweepGradient(
          colors: capColors,
        ).createShader(Rect.fromCircle(center: Offset.zero, radius: capR)),
    );
    canvas.drawCircle(
      Offset.zero,
      capR - 0.4,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.85
        ..color = capRimColor,
    );
    // Subtle machined inner groove ring
    canvas.drawCircle(
      Offset.zero,
      capR * 0.62,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.55
        ..color = Colors.black.withAlpha(80),
    );
    // Flush center bearing screw
    canvas.drawCircle(
      Offset.zero,
      3.4,
      Paint()..color = const Color(0xFF101116),
    );
    canvas.drawCircle(
      Offset.zero,
      2.2,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-0.35, -0.35),
          colors: screwColors,
        ).createShader(Rect.fromCircle(center: Offset.zero, radius: 2.2)),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _EdgeTonearmPainter oldDelegate) {
    return oldDelegate.pivotCenter != pivotCenter ||
        oldDelegate.discCenter != discCenter ||
        oldDelegate.discRadius != discRadius ||
        oldDelegate.armScale != armScale ||
        oldDelegate.neonAccent != neonAccent ||
        oldDelegate.neonSoft != neonSoft ||
        oldDelegate.glowScale != glowScale ||
        oldDelegate.tonearmStyle != tonearmStyle ||
        oldDelegate.tonearmAnimation != tonearmAnimation ||
        oldDelegate.scratchImpulseListenable != scratchImpulseListenable;
  }
}

/// Right-edge bezel-connected liquid-glass sidebar dock:
/// Molded seamlessly into the phone's right edge with smooth concave top/bottom
/// S-curve fillets, frosted glass refraction, neon-tinted inner rim specular,
/// and 6 tactile spring-animated controls.
class _VinylSidebarControls extends StatelessWidget {
  const _VinylSidebarControls({
    required this.geometry,
    required this.spinEnabled,
    required this.isFav,
    required this.isPlaying,
    this.isBuffering = false,
    required this.isLive,
    required this.isMinimal,
    required this.neonAccent,
    required this.neonSoft,
    this.glowScale = 1.0,
    this.compact = false,
    required this.onToggleSpin,
    required this.onOpenMore,
    required this.onToggleFavorite,
    required this.onSkipPrevious,
    required this.onTogglePlayPause,
    required this.onSkipNext,
    super.key,
  });

  final bool spinEnabled;
  final bool isFav;
  final bool isPlaying;
  final bool isBuffering;
  final bool isLive;
  final bool isMinimal;
  final Color neonAccent;
  final Color neonSoft;
  final double glowScale;
  final bool compact;
  final VoidCallback onToggleSpin;
  final VoidCallback onOpenMore;
  final VoidCallback onToggleFavorite;
  final VoidCallback onSkipPrevious;
  final VoidCallback onTogglePlayPause;
  final VoidCallback onSkipNext;

  final _SidebarGeometry geometry;
  static const double _centerBumpDepth = 6.5;

  @override
  Widget build(BuildContext context) {
    final flareHeight = compact ? 14.0 : 28.0;
    final itemH = compact ? 29.0 : 35.0;
    final iconSz = compact ? 18.0 : 20.0;
    return RepaintBoundary(
      child: CustomPaint(
        foregroundPainter: _EdgeDockContourPainter(
          geometry: geometry,
          flareHeight: flareHeight,
          bumpDepth: _centerBumpDepth,
          neonAccent: neonAccent,
          neonSoft: neonSoft,
          glowScale: glowScale,
        ),
        child: ClipPath(
          clipper: _EdgeDockClipper(
            geometry: geometry,
            flareHeight: flareHeight,
            bumpDepth: _centerBumpDepth,
          ),
          child: Stack(
            children: [
              Positioned.fill(
                child: RepaintBoundary(
                  child: Stack(
                    children: [
                      Positioned.fill(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: [
                                (isMinimal
                                        ? const Color(0xFF1A1D24)
                                        : Color.lerp(
                                            const Color(0xFF1A1E28),
                                            neonAccent,
                                            0.16,
                                          )!)
                                    .withAlpha(206),
                                (isMinimal
                                        ? const Color(0xFF0E1116)
                                        : Color.lerp(
                                            const Color(0xFF0E1118),
                                            neonAccent,
                                            0.14,
                                          )!)
                                    .withAlpha(218),
                                const Color(0xFF0A0C12).withAlpha(208),
                              ],
                              stops: const [0.0, 0.52, 1.0],
                            ),
                          ),
                        ),
                      ),
                      // Top & inner-edge liquid glass specular highlight sheen
                      Positioned.fill(
                        child: IgnorePointer(
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [
                                    Colors.white.withAlpha(38),
                                    Colors.transparent,
                                    Colors.white.withAlpha(14),
                                  ],
                                  stops: const [0.0, 0.36, 1.0],
                                ),
                              ),
                            ),
                          ),
                        ),
                        Positioned.fill(
                          child: IgnorePointer(
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  begin: Alignment.centerLeft,
                                  end: Alignment.centerRight,
                                  colors: [
                                    Colors.white.withAlpha(30),
                                    Colors.transparent,
                                    Colors.black.withAlpha(28),
                                  ],
                                  stops: const [0.0, 0.38, 1.0],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              Container(
                  width: compact ? 52 : 56,
                  padding: EdgeInsets.fromLTRB(
                    compact ? 9 : 11,
                    flareHeight + (compact ? 2 : 4),
                    3,
                    flareHeight + (compact ? 2 : 4),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                // 1. Vinyl Spin Lock / Toggle
                _SidebarActionItem(
                  key: const Key('vinyl_sidebar_spin_toggle'),
                  semanticLabel: spinEnabled
                      ? 'Lock vinyl rotation'
                      : 'Enable vinyl rotation',
                  glowColor: neonAccent,
                  height: itemH,
                  onTap: onToggleSpin,
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 220),
                    transitionBuilder: (child, anim) => ScaleTransition(
                      scale: Tween<double>(begin: 0.82, end: 1.0).animate(anim),
                      child: FadeTransition(opacity: anim, child: child),
                    ),
                    child: VinylPlayerSvgIcon(
                      spinEnabled
                          ? VinylPlayerGlyph.spinActive
                          : VinylPlayerGlyph.spinLocked,
                      key: ValueKey<bool>(spinEnabled),
                      size: iconSz,
                      color: spinEnabled
                          ? Colors.white.withAlpha(234)
                          : Colors.white.withAlpha(146),
                    ),
                  ),
                ),
                const SizedBox(height: 1),
                // 2. More Options (...)
                _SidebarActionItem(
                  key: const Key('vinyl_sidebar_more_button'),
                  semanticLabel: 'More track options',
                  glowColor: neonAccent,
                  height: itemH,
                  onTap: onOpenMore,
                  child: VinylPlayerSvgIcon(
                    VinylPlayerGlyph.moreHoriz,
                    size: iconSz,
                    color: Colors.white.withAlpha(224),
                  ),
                ),
                const SizedBox(height: 1),
                // 3. Favorite Heart with luminous neon glow & super jigg pop
                _SidebarActionItem(
                  key: const Key('vinyl_sidebar_favorite_button'),
                  semanticLabel:
                      isFav ? 'Remove from favorites' : 'Add to favorites',
                  glowColor: neonAccent,
                  height: itemH,
                  onTap: onToggleFavorite,
                  child: SuperHeartJigg(
                    isLiked: isFav,
                    burstColor: neonAccent,
                    child: VinylPlayerSvgIcon(
                      isFav
                          ? VinylPlayerGlyph.heartFilled
                          : VinylPlayerGlyph.heartOutline,
                      size: iconSz,
                      color: isFav ? neonAccent : neonSoft.withAlpha(236),
                      glowColor: neonAccent.withAlpha(
                        ((isFav ? 195 : 118) * glowScale).round(),
                      ),
                      glowBlur: (isFav ? 12 : 8) * glowScale,
                      animateOnTap: false,
                    ),
                  ),
                ),
                // Hair-thin luminous separator aligned cleanly with the center edge bump
                Padding(
                  padding: EdgeInsets.symmetric(vertical: compact ? 3 : 5),
                  child: Container(
                    width: 24,
                    height: 0.9,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [
                          neonSoft.withAlpha((55 + 100 * glowScale).round()),
                          Colors.white.withAlpha(88),
                          Colors.transparent,
                        ],
                        stops: const [0.0, 0.48, 1.0],
                      ),
                    ),
                  ),
                ),
                // 4. Previous Track
                _SidebarActionItem(
                  key: const Key('vinyl_sidebar_prev_button'),
                  semanticLabel: 'Previous track',
                  glowColor: neonAccent,
                  height: itemH,
                  onTap: onSkipPrevious,
                  child: VinylPlayerSvgIcon(
                    VinylPlayerGlyph.skipPrevious,
                    size: iconSz - 0.5,
                    color: Colors.white.withAlpha(232),
                  ),
                ),
                const SizedBox(height: 1),
                // 5. Play / Pause with smooth morph
                if (context.tokens.isMinxM3e)
                  MinxM3eExpressivePlayButton(
                    key: const Key('vinyl_sidebar_play_pause_button'),
                    isPlaying: isPlaying,
                    isBuffering: isBuffering,
                    width: 38,
                    height: itemH,
                    iconSize: iconSz + 2,
                    fillColor: neonAccent.withAlpha(224),
                    iconColor: MinxM3ePlayerPalette.playIcon(
                      context,
                      fillColor: neonAccent,
                      forceDark: true,
                    ),
                    elevationShadow: false,
                    forceDark: true,
                    onTap: onTogglePlayPause,
                  )
                else
                  _SidebarActionItem(
                    key: const Key('vinyl_sidebar_play_pause_button'),
                    semanticLabel: isPlaying ? 'Pause' : 'Play',
                    glowColor: neonAccent,
                    height: itemH,
                    onTap: onTogglePlayPause,
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 190),
                      transitionBuilder: (child, anim) => ScaleTransition(
                        scale:
                            Tween<double>(begin: 0.78, end: 1.0).animate(anim),
                        child: FadeTransition(opacity: anim, child: child),
                      ),
                      child: isBuffering
                          ? SizedBox(
                              key: const ValueKey<String>('loading'),
                              width: iconSz - 2,
                              height: iconSz - 2,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.0,
                                color: Colors.white.withAlpha(244),
                              ),
                            )
                          : VinylPlayerSvgIcon(
                              isPlaying
                                  ? VinylPlayerGlyph.pause
                                  : VinylPlayerGlyph.play,
                              key: ValueKey<bool>(isPlaying),
                              size: iconSz,
                              color: Colors.white.withAlpha(244),
                            ),
                    ),
                  ),
                const SizedBox(height: 1),
                // 6. Next Track
                _SidebarActionItem(
                  key: const Key('vinyl_sidebar_next_button'),
                  semanticLabel: 'Next track',
                  glowColor: neonAccent,
                  height: itemH,
                  onTap: onSkipNext,
                  child: VinylPlayerSvgIcon(
                    VinylPlayerGlyph.skipNext,
                    size: iconSz - 0.5,
                    color: Colors.white.withAlpha(238),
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
}

/// One handle and dock per deck. Never close the path used for the open rim.
class _SidebarGeometry {
  (Size, double, double)? _dockKey;
  late ({Path open, Path closed}) _dock;
  (Size, double)? _handleKey;
  late (Path, ui.PathMetric?) _handle;

  ({Path open, Path closed}) dock(Size size, double flare, double depth) {
    final key = (size, flare, depth);
    if (_dockKey != key) {
      final open = _buildEdgeDockOpenCurve(size, flare, depth);
      _dock = (open: open, closed: Path.from(open)..close());
      _dockKey = key;
    }
    return _dock;
  }

  (Path, ui.PathMetric?) handle(Size size, double depth) {
    final key = (size, depth);
    if (_handleKey != key) {
      final mid = size.height / 2;
      final half = math.min(20.0, math.max(12.0, size.height * 0.25));
      final arc = Path()
        ..moveTo(depth, mid - half)
        ..cubicTo(depth, mid - half * 0.42, 0, mid - half * 0.45, 0, mid)
        ..cubicTo(0, mid + half * 0.45, depth, mid + half * 0.42, depth, mid + half);
      _handle = (arc, arc.computeMetrics().firstOrNull);
      _handleKey = key;
    }
    return _handle;
  }
}

/// Builds the open liquid-glass edge contour with smooth bezel S-curve fillets
/// at top/bottom and a sculpted center bump aligned dead-center with the divider.
Path _buildEdgeDockOpenCurve(Size size, double flare, double bumpDepth) {
  final w = size.width;
  final h = size.height;
  final f = flare.clamp(8.0, h * 0.24);
  final shoulder = f + 16.0;
  final spineX = bumpDepth.clamp(0.0, w * 0.25);
  final midY = h * 0.5;
  final bumpHalf = math.min(20.0, math.max(8.0, (midY - shoulder) * 0.42));

  return Path()
    ..moveTo(w, 0)
    // Top concave-to-convex liquid merge from right bezel
    ..cubicTo(
      w,
      f * 0.62,
      spineX,
      f * 0.42,
      spineX,
      shoulder,
    )
    // Upper inner spine down to center bump entry
    ..lineTo(spineX, midY - bumpHalf)
    // Smooth sculpted center bump crest aligned with horizontal divider (y = midY)
    ..cubicTo(
      spineX,
      midY - bumpHalf * 0.42,
      0,
      midY - bumpHalf * 0.45,
      0,
      midY,
    )
    ..cubicTo(
      0,
      midY + bumpHalf * 0.45,
      spineX,
      midY + bumpHalf * 0.42,
      spineX,
      midY + bumpHalf,
    )
    // Lower inner spine down to bottom bezel fillet
    ..lineTo(spineX, h - shoulder)
    // Bottom convex-to-concave liquid merge back into right bezel
    ..cubicTo(
      spineX,
      h - f * 0.42,
      w,
      h - f * 0.62,
      w,
      h,
    );
}

/// Draws a moving neon tracer animation gliding along the exact center bump
/// contour of [_buildEdgeDockOpenCurve] so the hide/show indicator looks
/// molded natively into the liquid-glass sidebar and stays crisp even when
/// Reduce Glow is enabled.
class _SidebarCurvedHandlePainter extends CustomPainter {
  final _SidebarGeometry geometry;
  _SidebarCurvedHandlePainter({
    required this.geometry,
    required this.bumpDepth,
    required this.neonAccent,
    required this.pulseListenable,
    required this.reduceMotion,
    required this.collapsedFactor,
    required this.glowScale,
  }) : super(repaint: pulseListenable);

  final double bumpDepth;
  final Color neonAccent;
  final ValueListenable<double> pulseListenable;
  final bool reduceMotion;
  final double collapsedFactor;
  final double glowScale;

  @override
  void paint(Canvas canvas, Size size) {
    final pulse = reduceMotion
        ? 0.55
        : Curves.easeInOutSine.transform(pulseListenable.value.clamp(0.0, 1.0));
    final (arc, metric) = geometry.handle(size, bumpDepth);

    // Subtle full-curve neon guide rail so the grab curve stays legible.
    canvas.drawPath(
      arc,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.15
        ..strokeCap = StrokeCap.round
        ..color = Color.lerp(Colors.white, neonAccent, 0.45)!
            .withValues(alpha: 0.26 + collapsedFactor * 0.16),
    );

    if (metric == null) return;
    final totalLen = metric.length;
    if (totalLen <= 0.1) return;

    // Moving neon segment gliding smoothly along the curve (0.0 -> 1.0 -> 0.0).
    final segLen = totalLen * (0.34 + collapsedFactor * 0.10);
    final travel = math.max(0.0, totalLen - segLen);
    final start = (pulse.clamp(0.0, 1.0)) * travel;
    final end = (start + segLen).clamp(0.0, totalLen);
    final movingArc = metric.extractPath(start, end);

    final midPt = start + (end - start) * 0.5;
    final headPos = metric.getTangentForOffset(start)?.position ?? Offset.zero;
    final tailPos = metric.getTangentForOffset(end)?.position ?? Offset(0, size.height);
    final centerPos = metric.getTangentForOffset(midPt)?.position ??
        Offset(0, size.height / 2);

    // Zero-FBO feathered neon outer halo (2 pure GPU strokes, zero MaskFilter.blur).
    final glowBoost = 0.68 + 0.32 * glowScale.clamp(0.0, 1.0);
    canvas.drawPath(
      movingArc,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 7.6
        ..strokeCap = StrokeCap.round
        ..color = neonAccent.withValues(alpha: 0.22 * glowBoost),
    );
    canvas.drawPath(
      movingArc,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4.6
        ..strokeCap = StrokeCap.round
        ..color = neonAccent.withValues(alpha: 0.44 * glowBoost),
    );

    // Tight colored neon tube sheath.
    canvas.drawPath(
      movingArc,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.6
        ..strokeCap = StrokeCap.round
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            neonAccent.withValues(alpha: 0.12),
            neonAccent,
            neonAccent.withValues(alpha: 0.12),
          ],
          stops: const [0.0, 0.5, 1.0],
        ).createShader(
          Rect.fromPoints(
            Offset(
              math.min(headPos.dx, tailPos.dx) - 2,
              math.min(headPos.dy, tailPos.dy) - 2,
            ),
            Offset(
              math.max(headPos.dx, tailPos.dx) + 2,
              math.max(headPos.dy, tailPos.dy) + 2,
            ),
          ),
        ),
    );

    // Crisp white-hot moving core so it pops even with Reduce Glow enabled.
    canvas.drawPath(
      movingArc,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.35
        ..strokeCap = StrokeCap.round
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Colors.white.withValues(alpha: 0.0),
            Colors.white.withValues(alpha: 0.96),
            Colors.white.withValues(alpha: 0.0),
          ],
          stops: const [0.0, 0.5, 1.0],
        ).createShader(
          Rect.fromCenter(
            center: centerPos,
            width: bumpDepth + 4,
            height: math.max(8.0, (tailPos.dy - headPos.dy).abs() + 2),
          ),
        ),
    );
  }

  @override
  bool shouldRepaint(covariant _SidebarCurvedHandlePainter oldDelegate) =>
      oldDelegate.pulseListenable != pulseListenable ||
      oldDelegate.reduceMotion != reduceMotion ||
      oldDelegate.collapsedFactor != collapsedFactor ||
      oldDelegate.neonAccent != neonAccent ||
      oldDelegate.glowScale != glowScale ||
      oldDelegate.bumpDepth != bumpDepth;
}

/// Clips the frosted backdrop cleanly to the bezel-connected liquid-glass contour.
class _EdgeDockClipper extends CustomClipper<Path> {
  final _SidebarGeometry geometry;
  const _EdgeDockClipper({
    required this.geometry,
    required this.flareHeight,
    required this.bumpDepth,
  });

  final double flareHeight;
  final double bumpDepth;

  @override
  Path getClip(Size size) =>
      geometry.dock(size, flareHeight, bumpDepth).closed;

  @override
  bool shouldReclip(covariant _EdgeDockClipper oldClipper) =>
      oldClipper.flareHeight != flareHeight ||
      oldClipper.bumpDepth != bumpDepth;
}

/// Paints the razor-crisp liquid-glass specular rim along the open curved edge
/// (never drawing a hard seam on the right bezel edge) plus a soft neon glow
/// peaking cleanly at the center bump aligned with the divider.
class _EdgeDockContourPainter extends CustomPainter {
  final _SidebarGeometry geometry;
  const _EdgeDockContourPainter({
    required this.geometry,
    required this.flareHeight,
    required this.bumpDepth,
    required this.neonAccent,
    required this.neonSoft,
    this.glowScale = 1.0,
  });

  final double flareHeight;
  final double bumpDepth;
  final Color neonAccent;
  final Color neonSoft;
  final double glowScale;

  @override
  void paint(Canvas canvas, Size size) {
    final openCurve = geometry.dock(size, flareHeight, bumpDepth).open;
    final rect = Offset.zero & size;
    final midY = size.height * 0.5;

    // Subtle diffused neon aura hugging the inner curve & center bump (layered GPU strokes)
    canvas.drawPath(
      openCurve,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 8.4 * (0.55 + 0.45 * glowScale)
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Colors.transparent,
            neonAccent.withAlpha((18 * glowScale).round()),
            neonSoft.withAlpha((42 * glowScale).round()),
            neonAccent.withAlpha((18 * glowScale).round()),
            Colors.transparent,
          ],
          stops: const [0.02, 0.24, 0.50, 0.76, 0.98],
        ).createShader(rect),
    );
    canvas.drawPath(
      openCurve,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.4
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Colors.transparent,
            neonAccent.withAlpha((46 * glowScale).round()),
            neonSoft.withAlpha((110 * glowScale).round()),
            neonAccent.withAlpha((46 * glowScale).round()),
            Colors.transparent,
          ],
          stops: const [0.02, 0.24, 0.50, 0.76, 0.98],
        ).createShader(rect),
    );

    // Crisp liquid-glass specular rim filament fading smoothly into the bezel
    canvas.drawPath(
      openCurve,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.15
        ..strokeCap = StrokeCap.round
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Colors.transparent,
            Colors.white.withAlpha(118),
            Color.lerp(Colors.white, neonSoft, 0.45)!
                .withAlpha((125 + 95 * glowScale).round()),
            Colors.white.withAlpha(108),
            Colors.transparent,
          ],
          stops: const [0.01, 0.20, 0.50, 0.80, 0.99],
        ).createShader(rect),
    );

    // Subtle luminous bead gleam right at the bump crest aligned with the divider
    final beadCenter = Offset(0.8, midY);
    final beadR = 7.5 * (0.55 + 0.45 * glowScale);
    canvas.drawCircle(
      beadCenter,
      beadR,
      Paint()
        ..shader = RadialGradient(
          colors: [
            neonSoft.withAlpha((95 * glowScale).round()),
            Colors.transparent,
          ],
        ).createShader(Rect.fromCircle(center: beadCenter, radius: beadR)),
    );
    canvas.drawCircle(
      Offset(0.8, midY),
      1.35,
      Paint()..color = Colors.white.withAlpha((140 + 75 * glowScale).round()),
    );
  }

  @override
  bool shouldRepaint(covariant _EdgeDockContourPainter oldDelegate) =>
      oldDelegate.flareHeight != flareHeight ||
      oldDelegate.bumpDepth != bumpDepth ||
      oldDelegate.neonAccent != neonAccent ||
      oldDelegate.neonSoft != neonSoft ||
      oldDelegate.glowScale != glowScale;
}

class _SidebarActionItem extends StatefulWidget {
  const _SidebarActionItem({
    required this.semanticLabel,
    required this.child,
    required this.onTap,
    required this.glowColor,
    this.height = 35,
    super.key,
  });

  final String semanticLabel;
  final Widget child;
  final VoidCallback? onTap;
  final Color glowColor;
  final double height;

  @override
  State<_SidebarActionItem> createState() => _SidebarActionItemState();
}

class _SidebarActionItemState extends State<_SidebarActionItem> {
  bool _pressed = false;

  void _setPressed(bool next) {
    if (_pressed == next || widget.onTap == null) return;
    setState(() => _pressed = next);
  }

  @override
  Widget build(BuildContext context) {
    if (context.tokens.isMinxM3e) {
      return RepaintBoundary(
        child: JiggTapRegion(
          enabled: widget.onTap != null,
          child: MinxM3eSpringTap(
            semanticLabel: widget.semanticLabel,
            enabled: widget.onTap != null,
            pressedScale: 0.86,
            onTap: widget.onTap,
            child: Container(
              width: 38,
              height: widget.height,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(13),
                color: Colors.white.withAlpha(14),
              ),
              child: Center(child: widget.child),
            ),
          ),
        ),
      );
    }
    return Semantics(
      button: true,
      label: widget.semanticLabel,
      child: JiggTapRegion(
        enabled: widget.onTap != null,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (_) => _setPressed(true),
          onTapUp: (_) => _setPressed(false),
          onTapCancel: () => _setPressed(false),
          onTap: widget.onTap,
          child: AnimatedScale(
            scale: _pressed ? 0.84 : 1.0,
            duration: const Duration(milliseconds: 120),
            curve: Curves.easeOutCubic,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 140),
              curve: Curves.easeOutCubic,
              width: 38,
              height: widget.height,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: _pressed
                    ? widget.glowColor.withAlpha(42)
                    : Colors.transparent,
              ),
              child: Center(child: widget.child),
            ),
          ),
        ),
      ),
    );
  }
}

class _VinylTopIconButton extends StatelessWidget {
  const _VinylTopIconButton({
    required this.semanticLabel,
    required this.onTap,
    required this.child,
    super.key,
  });

  final String semanticLabel;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (context.tokens.isMinxM3e) {
      return RepaintBoundary(
        child: JiggTapRegion(
          child: MinxM3eSpringTap(
            semanticLabel: semanticLabel,
            onTap: () {
              HapticFeedback.selectionClick();
              onTap();
            },
            child: Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: Colors.white.withAlpha(22),
                borderRadius: BorderRadius.circular(15),
                border: Border.all(
                  color: Colors.white.withAlpha(38),
                  width: 0.8,
                ),
              ),
              child: Center(child: child),
            ),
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
          onTap: () {
            HapticFeedback.selectionClick();
            onTap();
          },
          child: SizedBox(
            width: 38,
            height: 38,
            child: Center(child: child),
          ),
        ),
      ),
    );
  }
}

class _PlayingFromPill extends StatelessWidget {
  const _PlayingFromPill({
    required this.tag,
    required this.label,
    required this.accent,
    required this.onTap,
    super.key,
  });

  final String tag;
  final String label;
  final Color accent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: Colors.white.withAlpha(14),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: Colors.white.withAlpha(26),
            width: 0.8,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            VinylPlayerSvgIcon(
              VinylPlayerGlyph.audioPulse,
              color: accent,
              size: 13,
            ),
            const SizedBox(width: 6.5),
            Text(
              tag,
              style: SkiftTheme.mono(
                color: accent.withAlpha(235),
                size: 9.5,
                weight: FontWeight.w700,
                letterSpacing: 0.75,
              ),
            ),
            Container(
              width: 1,
              height: 10,
              margin: const EdgeInsets.symmetric(horizontal: 7),
              color: Colors.white.withAlpha(38),
            ),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: context.text.bodySmall?.copyWith(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w500,
                  color: Colors.white.withAlpha(212),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Returns `true` only when [doc] carries timed synced vocal lyrics that should
/// be flashed along the bottom curve of the Vinyl Deck disc. Instrumental
/// tracks, plain-text-only lyrics, live broadcasts, unresolved loading states,
/// and missing lyrics disable the curved flashing lyrics arc completely.
@visibleForTesting
bool hasDisplayableVinylLyrics(
  LyricsDocument? doc, {
  bool isLive = false,
}) {
  if (isLive || doc == null || !doc.found || doc.instrumental) {
    return false;
  }
  return doc.hasSynced;
}

/// Resolves the active timed lyric line for the Vinyl Deck curved arc at
/// [position].
///
/// Returns `null` during the song intro before the first line's timestamp,
/// when idle at `0:00` before playback begins, during instrumental breaks, or
/// when [doc] has no synced vocal lyrics — ensuring the first lyric never
/// appears by default before it actually plays.
@visibleForTesting
({int index, LyricLine line})? resolveActiveVinylLyricLine({
  required LyricsDocument? doc,
  required Duration position,
  required bool isPlaying,
  int offsetMs = 0,
  bool isLive = false,
}) {
  if (!hasDisplayableVinylLyrics(doc, isLive: isLive)) return null;
  if (!isPlaying && position <= Duration.zero) return null;

  final validDoc = doc!;
  final effectiveMs = position.inMilliseconds - offsetMs + 30;
  final idx = LyricsDocument.activeIndexForLines(
    validDoc.syncedLines,
    effectiveMs,
  );
  if (idx < 0 || idx >= validDoc.syncedLines.length) return null;

  final line = validDoc.syncedLines[idx];
  if (line.isInstrumental || line.text.trim().isEmpty) return null;
  return (index: idx, line: line);
}

/// Resolves the intact curved lyric string and highlighted rune prefix for the
/// Vinyl Deck flashing lyrics arc.
///
/// Preserves exact inter-token spacing so syllable-synced lines (e.g.
/// `["e", "nough "]` or `["Fire", "star", "ter"]`) highlight smoothly syllable
/// by syllable without ever splitting words with artificial spaces, while
/// standard line-synced lines highlight the entire active line (including text
/// after commas).
@visibleForTesting
({String fullText, int activeRuneCount, String primary, String trailing})
resolveVinylCurvedLyricSegments({
  required LyricLine line,
  required int activeIndex,
  required int effectiveMs,
}) {
  if (line.hasWords && activeIndex >= 0) {
    final words = line.words;
    final hasEmbeddedSpacing =
        words.any((w) => w.text.contains(RegExp(r'\s')));
    final rawConcat = words.map((w) => w.text).join();
    final normalizedLine = line.text.replaceAll(RegExp(r'\s+'), ' ').trim();
    final needsSyntheticSpaces = !hasEmbeddedSpacing &&
        words.length > 1 &&
        rawConcat.trim().toLowerCase() != normalizedLine.toLowerCase();

    var lastSpokenIdx = -1;
    for (var i = 0; i < words.length; i++) {
      if (effectiveMs >= words[i].start.inMilliseconds) {
        lastSpokenIdx = i;
      }
    }

    final primaryBuf = StringBuffer();
    final trailingBuf = StringBuffer();
    for (var i = 0; i < words.length; i++) {
      final rawToken = words[i].text.replaceAll(RegExp(r'\s+'), ' ');
      final token = needsSyntheticSpaces
          ? (i < words.length - 1 ? '${rawToken.trim()} ' : rawToken.trim())
          : rawToken;
      if (i <= lastSpokenIdx) {
        primaryBuf.write(token);
      } else {
        trailingBuf.write(token);
      }
    }

    final rawPrimary = primaryBuf.toString();
    final rawTrailing = trailingBuf.toString();
    final combinedRaw = '$rawPrimary$rawTrailing';
    final leadingTrimmed = combinedRaw.trimLeft();
    final leadingCut = combinedRaw.length - leadingTrimmed.length;
    final fullText = leadingTrimmed.trimRight();

    if (fullText.isEmpty) {
      final fallback = line.text.trim();
      return (
        fullText: fallback,
        activeRuneCount: fallback.runes.length,
        primary: fallback,
        trailing: '',
      );
    }

    final adjustedPrimary = leadingCut > 0
        ? (rawPrimary.length > leadingCut
            ? rawPrimary.substring(leadingCut)
            : '')
        : rawPrimary;
    final activeRunes =
        adjustedPrimary.runes.length.clamp(0, fullText.runes.length);
    return (
      fullText: fullText,
      activeRuneCount: activeRunes,
      primary: adjustedPrimary.trim(),
      trailing: rawTrailing.trim(),
    );
  }

  final text = line.text.trim();
  return (
    fullText: text,
    activeRuneCount: text.runes.length,
    primary: text,
    trailing: '',
  );
}

/// Resolved timing & rune span for a single word or syllable along the Vinyl Deck
/// curved kinetic lyrics arc.
@visibleForTesting
class VinylCurvedWordSpan {
  const VinylCurvedWordSpan({
    required this.wordIndex,
    required this.startRune,
    required this.endRune,
    required this.startMs,
    required this.endMs,
  });

  final int wordIndex;
  final int startRune;
  final int endRune;
  final int startMs;
  final int endMs;

  int get runeLength => math.max(1, endRune - startRune);
  int get durationMs => math.max(90, endMs - startMs);
  bool get isSustained => durationMs >= 460;
}

/// Continuous motion-graphics kinetic state evaluated per glyph along the arc.
@visibleForTesting
class VinylGlyphKineticState {
  const VinylGlyphKineticState({
    required this.fill,
    required this.impact,
    required this.hotness,
    required this.radialLiftPx,
    required this.scale,
    required this.tiltRad,
    required this.shimmer,
  });

  final double fill;
  final double impact;
  final double hotness;
  final double radialLiftPx;
  final double scale;
  final double tiltRad;
  final double shimmer;
}

/// Resolves intact curved lyric text and exact per-word/syllable rune ranges &
/// millisecond intervals for smooth kinetic rendering.
@visibleForTesting
({
  String fullText,
  bool hasWordSync,
  List<VinylCurvedWordSpan> spans,
  int lineStartMs,
  int lineEndMs,
}) resolveVinylCurvedWordSpans({
  required LyricLine line,
  required int activeIndex,
  int? nextLineStartMs,
}) {
  final lineStartMs = line.timestamp.inMilliseconds;
  final rawLineEnd = line.endTime?.inMilliseconds ??
      ((nextLineStartMs != null && nextLineStartMs > lineStartMs)
          ? nextLineStartMs
          : lineStartMs + 3200);
  final lineEndMs = rawLineEnd.clamp(lineStartMs + 600, lineStartMs + 9500);

  if (line.hasWords && activeIndex >= 0) {
    final words = line.words;
    final hasEmbeddedSpacing =
        words.any((w) => w.text.contains(RegExp(r'\s')));
    final rawConcat = words.map((w) => w.text).join();
    final normalizedLine = line.text.replaceAll(RegExp(r'\s+'), ' ').trim();
    final needsSyntheticSpaces = !hasEmbeddedSpacing &&
        words.length > 1 &&
        rawConcat.trim().toLowerCase() != normalizedLine.toLowerCase();

    final tokens = <String>[];
    final combinedBuf = StringBuffer();
    for (var i = 0; i < words.length; i++) {
      final rawToken = words[i].text.replaceAll(RegExp(r'\s+'), ' ');
      final token = needsSyntheticSpaces
          ? (i < words.length - 1 ? '${rawToken.trim()} ' : rawToken.trim())
          : rawToken;
      tokens.add(token);
      combinedBuf.write(token);
    }

    final combinedRaw = combinedBuf.toString();
    final leadingTrimmed = combinedRaw.trimLeft();
    final leadingCutRunes =
        combinedRaw.substring(0, combinedRaw.length - leadingTrimmed.length).runes.length;
    final fullText = leadingTrimmed.trimRight();
    final totalRunes = fullText.runes.length;

    if (totalRunes == 0) {
      final fallback = line.text.trim();
      return (
        fullText: fallback,
        hasWordSync: false,
        spans: const <VinylCurvedWordSpan>[],
        lineStartMs: lineStartMs,
        lineEndMs: lineEndMs,
      );
    }

    final spans = <VinylCurvedWordSpan>[];
    var rawCursor = 0;
    for (var i = 0; i < words.length; i++) {
      final tokenRunes = tokens[i].runes.length;
      final startRune = (rawCursor - leadingCutRunes).clamp(0, totalRunes);
      rawCursor += tokenRunes;
      final endRune = (rawCursor - leadingCutRunes).clamp(startRune, totalRunes);
      if (endRune <= startRune) continue;

      final wStart = words[i].start.inMilliseconds;
      final rawEnd = words[i].end.inMilliseconds;
      int wEnd;
      if (rawEnd > wStart + 35) {
        wEnd = rawEnd;
      } else if (i + 1 < words.length &&
          words[i + 1].start.inMilliseconds > wStart) {
        final gap = words[i + 1].start.inMilliseconds - wStart;
        wEnd = wStart + gap.clamp(110, 900);
      } else if (lineEndMs > wStart) {
        wEnd = wStart + (lineEndMs - wStart).clamp(160, 1200);
      } else {
        wEnd = wStart + 360;
      }

      spans.add(
        VinylCurvedWordSpan(
          wordIndex: i,
          startRune: startRune,
          endRune: endRune,
          startMs: wStart,
          endMs: math.max(wStart + 90, wEnd),
        ),
      );
    }

    if (spans.isNotEmpty) {
      return (
        fullText: fullText,
        hasWordSync: true,
        spans: spans,
        lineStartMs: spans.first.startMs,
        lineEndMs: math.max(lineEndMs, spans.last.endMs),
      );
    }
  }

  return (
    fullText: line.text.trim(),
    hasWordSync: false,
    spans: const <VinylCurvedWordSpan>[],
    lineStartMs: lineStartMs,
    lineEndMs: lineEndMs,
  );
}

/// Evaluates the continuous spring-kinetic state of a single rune inside a
/// word/syllable-synced lyric at [effectiveMs].
@visibleForTesting
VinylGlyphKineticState evalVinylWordGlyphKinetic({
  required int runeIndex,
  required VinylCurvedWordSpan span,
  required int effectiveMs,
  required bool reduceMotion,
}) {
  final dt = effectiveMs - span.startMs;

  // Upcoming word: subtle anticipation coil right before syllable strike
  if (dt < 0) {
    if (reduceMotion || dt < -75) {
      return VinylGlyphKineticState(
        fill: 0.0,
        impact: 0.0,
        hotness: 0.0,
        radialLiftPx: 0.0,
        scale: reduceMotion ? 1.0 : 0.94,
        tiltRad: 0.0,
        shimmer: 0.0,
      );
    }
    final anticipation = (1.0 - ((-dt) / 75.0)).clamp(0.0, 1.0);
    final easeAnt = anticipation * anticipation;
    return VinylGlyphKineticState(
      fill: 0.0,
      impact: 0.0,
      hotness: 0.0,
      radialLiftPx: -0.75 * easeAnt,
      scale: 0.94 + 0.025 * easeAnt,
      tiltRad: 0.015 * easeAnt,
      shimmer: 0.0,
    );
  }

  final dur = span.durationMs.toDouble();
  final rawProgress = dt / dur;

  // Active word: liquid sub-character light sweep + elastic spring punch + sustained shimmer
  if (rawProgress <= 1.0) {
    final p = rawProgress.clamp(0.0, 1.0);
    final smoothP = p * p * (3.0 - 2.0 * p);
    final vocalP = p * 0.80 + smoothP * 0.20;
    final n = span.runeLength.toDouble();
    final localIdx = (runeIndex - span.startRune).clamp(0, span.runeLength - 1);
    final feather = math.min(1.65, math.max(0.85, n * 0.35));
    final head = vocalP * (n + feather);
    final linearFill = ((head - localIdx) / feather).clamp(0.0, 1.0);
    final liquidFill = linearFill * linearFill * (3.0 - 2.0 * linearFill);

    if (reduceMotion) {
      return VinylGlyphKineticState(
        fill: liquidFill,
        impact: liquidFill,
        hotness: liquidFill,
        radialLiftPx: 0.0,
        scale: 1.0,
        tiltRad: 0.0,
        shimmer: 0.0,
      );
    }

    final glyphAge = (head - localIdx).clamp(0.0, 6.0);
    final attackT = (glyphAge / 1.45).clamp(0.0, 1.0);
    final overshoot =
        math.sin(attackT * math.pi) * math.exp(-attackT * 1.45) * liquidFill;
    final phraseEnv = math.sin(p * math.pi).clamp(0.0, 1.0);
    final shimmer = (span.isSustained && p > 0.16)
        ? (0.5 + 0.5 * math.sin(((p - 0.16) / 0.84) * math.pi * 3.0)) *
            phraseEnv *
            liquidFill
        : 0.0;

    final impact =
        (liquidFill * (0.72 + 0.28 * phraseEnv) + overshoot * 0.38).clamp(0.0, 1.18);
    final hotness = (liquidFill * (0.86 + 0.14 * shimmer)).clamp(0.0, 1.0);
    final lift = 3.35 * liquidFill +
        1.55 * overshoot +
        (span.isSustained ? 1.15 * shimmer : 0.0);
    final scale = 0.94 + 0.145 * liquidFill + 0.068 * overshoot + 0.028 * shimmer;
    final tilt = -0.054 * overshoot;

    return VinylGlyphKineticState(
      fill: liquidFill,
      impact: impact,
      hotness: hotness,
      radialLiftPx: lift,
      scale: scale,
      tiltRad: tilt,
      shimmer: shimmer,
    );
  }

  // Spoken word: smooth exponential cooldown from peak brilliance into crisp resting presence
  final afterMs = (effectiveMs - span.endMs).toDouble();
  final cooldown = math.exp(-afterMs / 215.0).clamp(0.0, 1.0);
  if (reduceMotion) {
    return VinylGlyphKineticState(
      fill: 1.0,
      impact: cooldown * 0.4,
      hotness: cooldown * 0.75,
      radialLiftPx: 0.0,
      scale: 1.0,
      tiltRad: 0.0,
      shimmer: 0.0,
    );
  }

  return VinylGlyphKineticState(
    fill: 1.0,
    impact: cooldown * 0.72,
    hotness: cooldown * 0.86,
    radialLiftPx: 0.75 + 2.60 * cooldown,
    scale: 1.02 + 0.075 * cooldown,
    tiltRad: 0.0,
    shimmer: 0.0,
  );
}

/// Evaluates an ambient roving phrase sheen for standard line-synced lyrics
/// (tracks without word-level timestamps) so curved lines still feel alive.
@visibleForTesting
VinylGlyphKineticState evalVinylLineSyncGlyphKinetic({
  required int runeIndex,
  required int totalRunes,
  required int lineStartMs,
  required int lineEndMs,
  required int effectiveMs,
  required bool reduceMotion,
}) {
  if (reduceMotion || totalRunes <= 0) {
    return const VinylGlyphKineticState(
      fill: 1.0,
      impact: 0.35,
      hotness: 0.35,
      radialLiftPx: 0.0,
      scale: 1.0,
      tiltRad: 0.0,
      shimmer: 0.0,
    );
  }

  final spanMs = math.max(600, lineEndMs - lineStartMs).toDouble();
  final phraseP = ((effectiveMs - lineStartMs) / spanMs).clamp(0.0, 1.0);
  final sheenCenter = phraseP * (totalRunes + 4.0) - 2.0;
  final dist = runeIndex - sheenCenter;
  const sigma = 3.4;
  final wave = math.exp(-(dist * dist) / (2.0 * sigma * sigma));

  return VinylGlyphKineticState(
    fill: 1.0,
    impact: 0.25 + 0.65 * wave,
    hotness: 0.22 + 0.74 * wave,
    radialLiftPx: 0.6 + 2.1 * wave,
    scale: 1.0 + 0.055 * wave,
    tiltRad: -0.022 * wave * (dist >= 0 ? 1.0 : -0.4),
    shimmer: wave * 0.45,
  );
}

/// Lightweight glyph timing metadata along a pre-baked curved lyric arc.
/// Actual rotated text rendering is baked ONCE per lyric line into two GPU
/// `ui.Image` textures (`mutedImage` + `litImage`) so playback incurs ZERO
/// per-frame `TextPainter.paint()` calls and ZERO Skia glyph-atlas thrashing.
class _CurvedGlyph {
  const _CurvedGlyph({
    required this.width,
    required this.runeIndex,
    required this.wordSpanIndex,
    this.isSpace = false,
  });

  final double width;
  final int runeIndex;
  final int wordSpanIndex;
  final bool isSpace;
}

class _MeasuredCurvedLine {
  const _MeasuredCurvedLine({
    required this.cacheKey,
    required this.rows,
    required this.hasWordSync,
    required this.spans,
    required this.totalRunes,
    required this.lineStartMs,
    required this.lineEndMs,
  });

  final int cacheKey;
  final List<_MeasuredCurvedRow> rows;
  final bool hasWordSync;
  final List<VinylCurvedWordSpan> spans;
  final int totalRunes;
  final int lineStartMs;
  final int lineEndMs;

  void dispose() {
    for (final row in rows) {
      row.dispose();
    }
  }
}

class _MeasuredCurvedRow {
  const _MeasuredCurvedRow({
    required this.glyphs,
    required this.totalWidth,
    required this.lineHeight,
    required this.startRune,
    required this.endRune,
    required this.bakedRadius,
    required this.baseCenterTheta,
    required this.baseStartTheta,
    required this.baseEndTheta,
    required this.effectiveArc,
    required this.arcScale,
    required this.minSafeTheta,
    required this.maxSafeTheta,
    required this.localBounds,
    required this.mutedImage,
    required this.litImage,
  });

  final List<_CurvedGlyph> glyphs;
  final double totalWidth;
  final double lineHeight;
  final int startRune;
  final int endRune;
  final double bakedRadius;
  final double baseCenterTheta;
  final double baseStartTheta;
  final double baseEndTheta;
  final double effectiveArc;
  final double arcScale;
  final double minSafeTheta;
  final double maxSafeTheta;
  final Rect localBounds;
  final ui.Image? mutedImage;
  final ui.Image? litImage;

  void dispose() {
    mutedImage?.dispose();
    litImage?.dispose();
  }
}

/// Live kinetic flashing lyrics curving smoothly along the bottom rim of the
/// vinyl disc with 60/120fps interpolated word/syllable timing, liquid sub-glyph
/// light sweeps, spring lift/scale accents, and a traveling vocal playhead comet.
class _CurvedVinylArcLyrics extends ConsumerStatefulWidget {
  const _CurvedVinylArcLyrics({
    required this.track,
    required this.isPlaying,
    this.playbackRate = 1.0,
    required this.discCenter,
    required this.discRadius,
    this.arcLeftLimit,
    this.arcRightLimit,
    required this.positionListenable,
    required this.masterLyricsTick,
    required this.angleNotifier,
    this.tonearmSpinNotifier,
    required this.tonearmAnimation,
    required this.neonAccent,
    required this.neonSoft,
    required this.isMinimal,
    this.glowScale = 1.0,
    required this.reduceMotion,
    required this.isCompact,
    required this.onTap,
    super.key,
  });

  final MediaTrack track;
  final bool isPlaying;
  final double playbackRate;
  final Offset discCenter;
  final double discRadius;
  final double? arcLeftLimit;
  final double? arcRightLimit;
  final ValueListenable<Duration> positionListenable;
  final ValueListenable<int> masterLyricsTick;
  final ValueListenable<double> angleNotifier;
  final ValueListenable<double>? tonearmSpinNotifier;
  final Animation<double> tonearmAnimation;
  final Color neonAccent;
  final Color neonSoft;
  final bool isMinimal;
  final double glowScale;
  final bool reduceMotion;
  final bool isCompact;
  final VoidCallback onTap;

  @override
  ConsumerState<_CurvedVinylArcLyrics> createState() =>
      _CurvedVinylArcLyricsState();
}

class _CurvedVinylArcLyricsState extends ConsumerState<_CurvedVinylArcLyrics> {
  final _transitionCtrl = ValueNotifier<double>(1);
  int? _transitionStartUs;
  final ValueNotifier<int> _lineRevision = ValueNotifier<int>(0);
  late Listenable _mergedAnimation;
  _MeasuredCurvedLine? _currentLine;
  _MeasuredCurvedLine? _outgoingLine;
  _MeasuredCurvedLine? _upcoming;
  Record? _textureInputs;
  int? _lookaheadFrom;
  int? _queuedIndex;
  bool _warmScheduled = false;
  bool _visible = true;
  bool _snapToPosition = false;
  LyricsDocument? _latestDoc;
  int _latestOffsetMs = 0;
  double _latestFontSize = 14.0;
  double _latestSafeArcPx = 180.0;
  double _latestArcRadius = 180.0;
  double _latestLeftBound = 18.0;
  double _latestRightBound = 320.0;
  double _latestDpr = 2.0;

  // High-resolution interpolated playback clock anchored to positionListenable
  // (driven purely by parent phase-locked masterLyricsTick — zero extra Ticker!)
  int _anchorPositionMs = 0;
  final Stopwatch _anchorWatch = Stopwatch();
  int _outgoingFrozenEffectiveMs = 0;

  @override
  void initState() {
    super.initState();
    widget.masterLyricsTick.addListener(_advanceTransition);
    _anchorPositionMs = widget.positionListenable.value.inMilliseconds;
    if (widget.isPlaying) {
      _anchorWatch.start();
    }
    _mergedAnimation = _buildMergedAnimation();
    widget.positionListenable.addListener(_onPositionChanged);
  }

  Listenable _buildMergedAnimation() => Listenable.merge([
        widget.tonearmAnimation,
        _lineRevision,
        widget.masterLyricsTick,
      ]);

  int _readSmoothEffectiveMs() {
    var baseMs = _anchorPositionMs;
    if (widget.isPlaying && _anchorWatch.isRunning) {
      final elapsedMs = _anchorWatch.elapsedMilliseconds;
      if (elapsedMs > 0) {
        // Clamp extrapolation so buffering pauses never overshoot ahead of audio
        baseMs += (elapsedMs * widget.playbackRate).round().clamp(0, 260);
      }
    }
    return baseMs - _latestOffsetMs + 30;
  }

  void _onPositionChanged() {
    if (!mounted) return;
    final pos = widget.positionListenable.value;
    _anchorPositionMs = pos.inMilliseconds;
    _anchorWatch.reset();
    if (widget.isPlaying) {
      _anchorWatch.start();
    }
    _updateLyricsForPosition(pos);
    // When paused/seeking, force an immediate repaint; during playback the
    // parent phase-locked masterLyricsTick drives repaints on exact cadence.
    if (!widget.isPlaying) {
      _lineRevision.value++;
    }
  }

  @override
  void didUpdateWidget(covariant _CurvedVinylArcLyrics oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.positionListenable != widget.positionListenable) {
      oldWidget.positionListenable.removeListener(_onPositionChanged);
      widget.positionListenable.addListener(_onPositionChanged);
      _snapToPosition = true;
      _finishTransition();
      _anchorPositionMs = widget.positionListenable.value.inMilliseconds;
      _anchorWatch.reset();
    }
    if (oldWidget.masterLyricsTick != widget.masterLyricsTick) {
      oldWidget.masterLyricsTick.removeListener(_advanceTransition);
      widget.masterLyricsTick.addListener(_advanceTransition);
      _finishTransition();
    }
    if (oldWidget.angleNotifier != widget.angleNotifier ||
        oldWidget.tonearmAnimation != widget.tonearmAnimation ||
        oldWidget.masterLyricsTick != widget.masterLyricsTick) {
      _mergedAnimation = _buildMergedAnimation();
    }
    if (oldWidget.isPlaying != widget.isPlaying) {
      _anchorPositionMs = widget.positionListenable.value.inMilliseconds;
      _anchorWatch.reset();
      if (widget.isPlaying) {
        _anchorWatch.start();
      } else {
        _anchorWatch.stop();
      }
    }
    if (!widget.isPlaying || widget.reduceMotion) _finishTransition();
  }

  @override
  void dispose() {
    _anchorWatch.stop();
    widget.positionListenable.removeListener(_onPositionChanged);
    widget.masterLyricsTick.removeListener(_advanceTransition);
    _discardUpcoming();
    _lineRevision.dispose();
    _transitionCtrl.dispose();
    _outgoingLine?.dispose();
    _currentLine?.dispose();
    super.dispose();
  }

  ui.Image? _bakeArcTexture({
    required List<({TextPainter? painter, double theta})> entries,
    required double radius,
    required double arcScale,
    required Rect localBounds,
    required double dpr,
  }) {
    final pixelW = (localBounds.width * dpr).ceil().clamp(2, 1024);
    final pixelH = (localBounds.height * dpr).ceil().clamp(2, 512);
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    canvas.scale(dpr, dpr);
    canvas.translate(-localBounds.left, -localBounds.top);

    for (final e in entries) {
      final tp = e.painter;
      if (tp == null) continue;
      final x = radius * math.cos(e.theta);
      final y = radius * math.sin(e.theta);
      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(e.theta - math.pi / 2);
      if ((arcScale - 1.0).abs() > 0.004) {
        canvas.scale(arcScale, arcScale);
      }
      tp.paint(canvas, Offset(-tp.width * 0.5, -tp.height * 0.5));
      canvas.restore();
    }

    final picture = recorder.endRecording();
    try {
      return picture.toImageSync(pixelW, pixelH);
    } catch (_) {
      return null;
    } finally {
      picture.dispose();
    }
  }

  _MeasuredCurvedRow _measureRow({
    required String text,
    required int runeOffset,
    required List<VinylCurvedWordSpan> spans,
    required double fontSize,
    required double rowRadius,
    required Color glowColor,
    required Color softColor,
  }) {
    final glyphs = <_CurvedGlyph>[];
    final tempMuted = <TextPainter?>[];
    final tempLit = <TextPainter?>[];
    var totalW = 0.0;
    var maxH = fontSize * 1.24;
    final gs = widget.glowScale;

    final mutedStyle = TextStyle(
      fontSize: fontSize,
      fontWeight: FontWeight.w500,
      letterSpacing: 0.28,
      color: Colors.white.withAlpha(118),
      shadows: [
        Shadow(
          color: Colors.black.withAlpha(125),
          offset: const Offset(0, 1.0),
          blurRadius: 1.5,
        ),
      ],
    );
    final litColor = Color.lerp(
      Colors.white,
      softColor,
      widget.isMinimal ? 0.10 : 0.20,
    )!;
    final litStyle = TextStyle(
      fontSize: fontSize,
      fontWeight: FontWeight.w700,
      letterSpacing: 0.28,
      color: litColor,
      shadows: gs > 0.05
          ? [
              Shadow(
                color: glowColor.withAlpha(
                  ((widget.isMinimal ? 110 : 185) * gs).round(),
                ),
                blurRadius: 3.5 * (0.45 + 0.55 * gs),
              ),
            ]
          : null,
    );

    final runes = text.runes.toList(growable: false);
    final spaceAdvance = fontSize * 0.34 + 0.60;
    var spanCursor = 0;
    for (var i = 0; i < runes.length; i++) {
      final globalRune = runeOffset + i;
      while (spanCursor < spans.length &&
          globalRune >= spans[spanCursor].endRune) {
        spanCursor++;
      }
      final spanIdx = (spanCursor < spans.length &&
              globalRune >= spans[spanCursor].startRune &&
              globalRune < spans[spanCursor].endRune)
          ? spanCursor
          : -1;

      final rune = runes[i];
      if (rune == 0x20) {
        glyphs.add(
          _CurvedGlyph(
            width: spaceAdvance,
            runeIndex: globalRune,
            wordSpanIndex: spanIdx,
            isSpace: true,
          ),
        );
        tempMuted.add(null);
        tempLit.add(null);
        totalW += spaceAdvance;
        continue;
      }

      final ch = String.fromCharCode(rune);
      final mutedTp = TextPainter(
        text: TextSpan(text: ch, style: mutedStyle),
        textDirection: TextDirection.ltr,
      )..layout();
      final litTp = TextPainter(
        text: TextSpan(text: ch, style: litStyle),
        textDirection: TextDirection.ltr,
      )..layout();

      final advance = math.max(mutedTp.width, litTp.width) + 0.60;
      if (litTp.height > maxH) maxH = litTp.height;
      glyphs.add(
        _CurvedGlyph(
          width: advance,
          runeIndex: globalRune,
          wordSpanIndex: spanIdx,
        ),
      );
      tempMuted.add(mutedTp);
      tempLit.add(litTp);
      totalW += advance;
    }

    // Compute arc geometry around discCenter (0, 0 in local baked coordinates)
    final safeRadius = math.max(40.0, rowRadius);
    final maxSafeTheta = math.acos(
      ((_latestLeftBound - widget.discCenter.dx) / safeRadius)
          .clamp(-0.96, 0.96),
    );
    final minSafeTheta = math.max(
      math.acos(
        ((_latestRightBound - widget.discCenter.dx) / safeRadius)
            .clamp(-0.96, 0.96),
      ),
      0.82,
    );
    final safeSpan = math.max(0.20, maxSafeTheta - minSafeTheta);
    final safeCenter = (minSafeTheta + maxSafeTheta) * 0.5;
    final rawArc = totalW / safeRadius;
    final arcScale = rawArc > safeSpan ? math.max(0.84, safeSpan / rawArc) : 1.0;
    final effectiveArc = rawArc * arcScale;
    final halfArc = effectiveArc * 0.5;
    final baseStartTheta = safeCenter + halfArc;
    final baseEndTheta = safeCenter - halfArc;

    // Bake muted & lit curved text into 2 tiny GPU images ONCE, then dispose all TextPainters
    var minX = double.infinity;
    var maxX = -double.infinity;
    var minY = double.infinity;
    var maxY = -double.infinity;
    final mutedEntries = <({TextPainter? painter, double theta})>[];
    final litEntries = <({TextPainter? painter, double theta})>[];

    var cursorTheta = baseStartTheta;
    for (var i = 0; i < glyphs.length; i++) {
      final g = glyphs[i];
      final stepArc = (g.width * arcScale) / safeRadius;
      final theta = cursorTheta - stepArc * 0.5;
      cursorTheta -= stepArc;
      if (!g.isSpace) {
        final gx = safeRadius * math.cos(theta);
        final gy = safeRadius * math.sin(theta);
        if (gx < minX) minX = gx;
        if (gx > maxX) maxX = gx;
        if (gy < minY) minY = gy;
        if (gy > maxY) maxY = gy;
        mutedEntries.add((painter: tempMuted[i], theta: theta));
        litEntries.add((painter: tempLit[i], theta: theta));
      }
    }

    ui.Image? mutedImage;
    ui.Image? litImage;
    Rect localBounds = Rect.zero;
    if (minX.isFinite && maxX.isFinite && minY.isFinite && maxY.isFinite) {
      final pad = maxH * 1.15 + 10.0;
      localBounds = Rect.fromLTRB(
        minX - pad,
        minY - pad,
        maxX + pad,
        maxY + pad,
      );
      mutedImage = _bakeArcTexture(
        entries: mutedEntries,
        radius: safeRadius,
        arcScale: arcScale,
        localBounds: localBounds,
        dpr: _latestDpr,
      );
      litImage = _bakeArcTexture(
        entries: litEntries,
        radius: safeRadius,
        arcScale: arcScale,
        localBounds: localBounds,
        dpr: _latestDpr,
      );
    }

    for (final tp in tempMuted) {
      tp?.dispose();
    }
    for (final tp in tempLit) {
      tp?.dispose();
    }

    return _MeasuredCurvedRow(
      glyphs: glyphs,
      totalWidth: totalW,
      lineHeight: maxH,
      startRune: runeOffset,
      endRune: runeOffset + runes.length,
      bakedRadius: safeRadius,
      baseCenterTheta: safeCenter,
      baseStartTheta: baseStartTheta,
      baseEndTheta: baseEndTheta,
      effectiveArc: effectiveArc,
      arcScale: arcScale,
      minSafeTheta: minSafeTheta,
      maxSafeTheta: maxSafeTheta,
      localBounds: localBounds,
      mutedImage: mutedImage,
      litImage: litImage,
    );
  }

  _MeasuredCurvedLine _measureLine({
    required int cacheKey,
    required String fullText,
    required bool hasWordSync,
    required List<VinylCurvedWordSpan> spans,
    required int lineStartMs,
    required int lineEndMs,
    required double fontSize,
    required double maxArcPx,
    required Color glowColor,
    required Color softColor,
  }) {
    final full = fullText.trim();
    final trimmed =
        full.length > 96 ? '${full.substring(0, 95).trimRight()}…' : full;
    final totalRunes = trimmed.runes.length;

    // Fast single-TextPainter width probe to pick an optimal font size while
    // always keeping curved lyrics on a single flowing line along the vinyl.
    final probe = TextPainter(
      text: TextSpan(
        text: trimmed,
        style: TextStyle(
          fontSize: fontSize,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.28,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final estSingleWidth = probe.width + totalRunes * 0.60;
    probe.dispose();

    final double resolvedFontSize;
    if (estSingleWidth <= maxArcPx) {
      resolvedFontSize = fontSize;
    } else if (estSingleWidth <= maxArcPx * 1.18) {
      resolvedFontSize = fontSize * (maxArcPx / estSingleWidth).clamp(0.86, 1.0);
    } else {
      // Longer lyrics stay legible at ~0.88x and glide smoothly along the
      // bottom vinyl arc in a single continuous line synced to playback.
      resolvedFontSize = (fontSize * 0.88).clamp(11.2, 13.8);
    }

    final single = _measureRow(
      text: trimmed,
      runeOffset: 0,
      spans: spans,
      fontSize: resolvedFontSize,
      rowRadius: _latestArcRadius,
      glowColor: glowColor,
      softColor: softColor,
    );
    return _MeasuredCurvedLine(
      cacheKey: cacheKey,
      rows: [single],
      hasWordSync: hasWordSync,
      spans: spans,
      totalRunes: totalRunes,
      lineStartMs: lineStartMs,
      lineEndMs: lineEndMs,
    );
  }

  void _finishTransition() {
    if (_transitionStartUs == null) return;
    _transitionStartUs = null;
    _transitionCtrl.value = 1;
    _lineRevision.value++;
    _outgoingLine?.dispose();
    _outgoingLine = null;
  }

  void _advanceTransition() {
    final start = _transitionStartUs;
    if (start == null) return;
    final elapsed = widget.masterLyricsTick.value - start;
    if (elapsed >= 520000) {
      _finishTransition();
    } else {
      _transitionCtrl.value = (elapsed / 520000).clamp(0.0, 1.0);
    }
  }

  void _discardUpcoming() {
    _lookaheadFrom = null;
    _queuedIndex = null;
    _upcoming?.dispose();
    _upcoming = null;
  }

  _MeasuredCurvedLine? _prepare(int index) {
    final lines = _latestDoc!.syncedLines;
    final resolved = resolveVinylCurvedWordSpans(
      line: lines[index],
      activeIndex: index,
      nextLineStartMs: index + 1 < lines.length
          ? lines[index + 1].timestamp.inMilliseconds
          : null,
    );
    if (resolved.fullText.isEmpty) return null;
    return _measureLine(
      cacheKey: index,
      fullText: resolved.fullText,
      hasWordSync: resolved.hasWordSync,
      spans: resolved.spans,
      lineStartMs: resolved.lineStartMs,
      lineEndMs: resolved.lineEndMs,
      fontSize: _latestFontSize,
      maxArcPx: _latestSafeArcPx,
      glowColor: widget.neonAccent,
      softColor: widget.neonSoft,
    );
  }

  // Coalesce seeks into one post-frame job. The callback only reads the
  // latest target, so obsolete jobs never own a texture or an old document.
  void _queueUpcoming(int? index) {
    if (index == null) {
      _discardUpcoming();
      return;
    }
    if (_upcoming?.cacheKey == index || _queuedIndex == index) return;
    _discardUpcoming();
    _queuedIndex = index;
    if (_warmScheduled) return;
    _warmScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _warmScheduled = false;
      final target = _queuedIndex;
      _queuedIndex = null;
      if (!mounted || !_visible || !widget.isPlaying || target == null) return;
      _upcoming = _prepare(target);
    });
  }

  void _updateLyricsForPosition(Duration pos) {
    final doc = _latestDoc;
    final lines = doc?.syncedLines ?? const <LyricLine>[];
    final valid = hasDisplayableVinylLyrics(doc, isLive: widget.track.isLive);
    final index = valid && (widget.isPlaying || pos > Duration.zero)
        ? LyricsDocument.activeIndexForLines(
            lines, pos.inMilliseconds - _latestOffsetMs + 30,
          )
        : -1;
    bool displayable(int i) =>
        !lines[i].isInstrumental && lines[i].text.trim().isNotEmpty;
    final active = index >= 0 && displayable(index) ? index : null;
    if (_currentLine?.cacheKey != active) {
      final next = active == null
          ? null
          : _upcoming?.cacheKey == active
              ? _upcoming
              : _prepare(active);
      if (identical(next, _upcoming)) _upcoming = null;
      _finishTransition();
      if (widget.isPlaying && _visible && !_snapToPosition && !widget.reduceMotion) {
        _outgoingLine = _currentLine;
        _outgoingFrozenEffectiveMs = _readSmoothEffectiveMs();
        _transitionStartUs = SchedulerBinding.instance.currentSystemFrameTimeStamp.inMicroseconds;
        _transitionCtrl.value = 0;
      } else {
        _currentLine?.dispose();
      }
      _currentLine = next;
      _lineRevision.value++;
    }
    if (!valid || !_visible || !widget.isPlaying) {
      _discardUpcoming();
      return;
    }
    // Skip long instrumental gaps only once per position index.
    if (_lookaheadFrom == index) return;
    var nextIndex = index + 1;
    while (nextIndex < lines.length && !displayable(nextIndex)) {
      nextIndex++;
    }
    _queueUpcoming(nextIndex < lines.length ? nextIndex : null);
    _lookaheadFrom = index;
  }

  @override
  Widget build(BuildContext context) {
    final lyricsAsync = ref.watch(activeTrackLyricsProvider(widget.track));
    final offsetMs = ref.watch(
      lyricsOffsetMapProvider.select((m) => m[widget.track.id] ?? 0),
    );
    final fontSize = widget.isCompact ? 12.5 : 14.0;
    final arcRadius = widget.discRadius + (widget.isCompact ? 13.5 : 15.5);
    final screenW = MediaQuery.sizeOf(context).width;
    final leftBound = widget.arcLeftLimit ?? 18.0;
    final rightBound = widget.arcRightLimit ?? (screenW - 68.0);
    // Compute exact visible safe angular window between left margin
    // and right margin (cleanly before sidebar / right console & below tonearm)
    final cosMax =
        ((leftBound - widget.discCenter.dx) / arcRadius).clamp(-0.96, 0.96);
    final maxSafeTheta = math.acos(cosMax);
    final cosMin =
        ((rightBound - widget.discCenter.dx) / arcRadius).clamp(-0.96, 0.96);
    final minSafeTheta = math.max(math.acos(cosMin), 0.82);
    final safeArcPx =
        math.max(110.0, (maxSafeTheta - minSafeTheta - 0.06) * arcRadius);

    // Hit band positioned smoothly over the lower curved lyric arc
    final tapBandTop =
        (widget.discCenter.dy + arcRadius * 0.56).clamp(0.0, 9999.0);
    final tapBandHeight = (arcRadius * 0.52).clamp(48.0, 132.0);
    final tapBandWidth = (rightBound - leftBound).clamp(60.0, screenW);

    _latestDoc = lyricsAsync.valueOrNull;
    _latestOffsetMs = offsetMs;
    _latestFontSize = fontSize;
    _latestSafeArcPx = safeArcPx;
    _latestArcRadius = arcRadius;
    _latestLeftBound = leftBound;
    _latestRightBound = rightBound;
    _latestDpr = math.min(MediaQuery.devicePixelRatioOf(context), 2.0);
    _visible = TickerMode.valuesOf(context).enabled;
    final inputs = (
      widget.track.id, _latestDoc, fontSize, safeArcPx, arcRadius, leftBound,
      rightBound, widget.discCenter.dx, _latestDpr, widget.neonAccent,
      widget.neonSoft, widget.isMinimal, widget.glowScale,
    );
    if (_textureInputs != inputs) {
      _snapToPosition = _snapToPosition || _textureInputs != null;
      _textureInputs = inputs;
      _discardUpcoming();
      _finishTransition();
      _currentLine?.dispose();
      _currentLine = null;
    }
    if (!_visible) _finishTransition();
    final currentPosMs = widget.positionListenable.value.inMilliseconds;
    if (currentPosMs != _anchorPositionMs) {
      _anchorPositionMs = currentPosMs;
      _anchorWatch.reset();
      if (widget.isPlaying) {
        _anchorWatch.start();
      }
    }
    _updateLyricsForPosition(widget.positionListenable.value);
    _snapToPosition = false;

    // Tight horizontal band enclosing only the lower curved lyric arc (~7x smaller
    // animated RepaintBoundary FBO than Positioned.fill full-screen).
    final screenH = MediaQuery.sizeOf(context).height;
    final paintBandTop =
        (widget.discCenter.dy + arcRadius * 0.34 - 38.0).clamp(0.0, screenH);
    final paintBandBottom =
        (widget.discCenter.dy + arcRadius + 82.0).clamp(paintBandTop + 40.0, screenH);
    final paintBandHeight = math.max(40.0, paintBandBottom - paintBandTop);

    return Stack(
      fit: StackFit.expand,
      children: [
        Positioned(
          left: 0,
          right: 0,
          top: paintBandTop,
          height: paintBandHeight,
          child: IgnorePointer(
            child: RepaintBoundary(
              child: CustomPaint(
                painter: _CurvedArcLyricsPainter(
                  repaint: _mergedAnimation,
                  discCenter: Offset(
                    widget.discCenter.dx,
                    widget.discCenter.dy - paintBandTop,
                  ),
                  arcRadius: arcRadius,
                  arcLeftLimit: leftBound,
                  arcRightLimit: rightBound,
                  angleNotifier: widget.angleNotifier,
                  tonearmAnimation: widget.tonearmAnimation,
                  transitionCtrl: _transitionCtrl,
                  reduceMotion: widget.reduceMotion,
                  glowScale: widget.glowScale,
                  readEffectiveMs: _readSmoothEffectiveMs,
                  readOutgoingEffectiveMs: () => _outgoingFrozenEffectiveMs,
                  readCurrentLine: () => _currentLine,
                  readOutgoingLine: () =>
                      _transitionCtrl.value < 0.99 ? _outgoingLine : null,
                  neonAccent: widget.neonAccent,
                  neonSoft: widget.neonSoft,
                  isMinimal: widget.isMinimal,
                ),
              ),
            ),
          ),
        ),
        // Tappable curved arc hit zone (leaves right sidebar / console untouched)
        Positioned(
          left: leftBound,
          width: tapBandWidth,
          top: tapBandTop,
          height: tapBandHeight,
          child: Semantics(
            button: true,
            label: 'Open synced lyrics',
            child: GestureDetector(
              behavior: HitTestBehavior.translucent,
              onTap: () {
                HapticFeedback.selectionClick();
                widget.onTap();
              },
            ),
          ),
        ),
      ],
    );
  }
}

/// Flagship motion-graphics curved lyric renderer:
/// - True pixel-accurate liquid light sweep through every curved letter via
///   local-space `clipRect` (zero per-glyph `saveLayer`, zero per-frame layout)
/// - Spring-damped outward radial lift, micro-scale punch, forward kinetic lean,
///   and harmonic sustained-note vocal shimmer
/// - Staggered per-glyph entrance cascade & smooth counter-clockwise exit
/// - Live vocal progress energy rail, backlit playhead halo, tapered comet tail,
///   and 4-point optical glint riding the active syllable along the vinyl arc
class _CurvedArcLyricsPainter extends CustomPainter {
  _CurvedArcLyricsPainter({
    required Listenable repaint,
    required this.discCenter,
    required this.arcRadius,
    required this.arcLeftLimit,
    required this.arcRightLimit,
    required this.angleNotifier,
    required this.tonearmAnimation,
    required this.transitionCtrl,
    required this.reduceMotion,
    required this.glowScale,
    required this.readEffectiveMs,
    required this.readOutgoingEffectiveMs,
    required this.readCurrentLine,
    required this.readOutgoingLine,
    required this.neonAccent,
    required this.neonSoft,
    required this.isMinimal,
  }) : super(repaint: repaint);

  final Offset discCenter;
  final double arcRadius;
  final double arcLeftLimit;
  final double arcRightLimit;
  final ValueListenable<double> angleNotifier;
  final Animation<double> tonearmAnimation;
  final ValueListenable<double> transitionCtrl;
  final bool reduceMotion;
  final double glowScale;
  final int Function() readEffectiveMs;
  final int Function() readOutgoingEffectiveMs;
  final _MeasuredCurvedLine? Function() readCurrentLine;
  final _MeasuredCurvedLine? Function() readOutgoingLine;
  final Color neonAccent;
  final Color neonSoft;
  final bool isMinimal;

  final Path _sparkPath = Path();
  final Path _wedgePath = Path();
  final Paint _arcPaint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round;
  final Paint _fillPaint = Paint()..style = PaintingStyle.fill;
  final Paint _imagePaint = Paint()..filterQuality = FilterQuality.low;

  void _paintMicroSpark(
    Canvas canvas,
    Offset pos,
    double arm,
    double alphaFactor,
  ) {
    if (arm <= 0.8 || alphaFactor <= 0.04) return;
    final waist = arm * 0.22;
    _sparkPath
      ..reset()
      ..moveTo(pos.dx, pos.dy - arm)
      ..quadraticBezierTo(pos.dx + waist, pos.dy - waist, pos.dx + arm, pos.dy)
      ..quadraticBezierTo(pos.dx + waist, pos.dy + waist, pos.dx, pos.dy + arm)
      ..quadraticBezierTo(pos.dx - waist, pos.dy + waist, pos.dx - arm, pos.dy)
      ..quadraticBezierTo(pos.dx - waist, pos.dy - waist, pos.dx, pos.dy - arm)
      ..close();
    _fillPaint.color = (isMinimal ? Colors.white : neonSoft)
        .withAlpha((72 * alphaFactor).round());
    canvas.drawCircle(pos, arm * 1.15, _fillPaint);
    _fillPaint.color = Colors.white.withAlpha((230 * alphaFactor).round());
    canvas.drawPath(_sparkPath, _fillPaint);
  }

  void _paintCurvedRow({
    required Canvas canvas,
    required Size size,
    required _MeasuredCurvedLine line,
    required _MeasuredCurvedRow row,
    required int rowIndex,
    required double radius,
    required double swingOffset,
    required double slideOffset,
    required double opacity,
    required double entranceProgress,
    required double flashBoost,
    required int effectiveMs,
    required bool isOutgoing,
  }) {
    if (opacity <= 0.01 || row.glyphs.isEmpty || radius <= 1.0) return;

    final bakedR = row.bakedRadius;
    final halfArc = row.effectiveArc * 0.5;
    final minCenter = row.minSafeTheta + halfArc;
    final maxCenter = row.maxSafeTheta - halfArc;
    final isFlowingSingleLine = minCenter > maxCenter;
    final double clampedBaseCenter;
    if (!isFlowingSingleLine) {
      clampedBaseCenter =
          (row.baseCenterTheta + swingOffset).clamp(minCenter, maxCenter);
    } else {
      // Smoothly glide long single-line lyric from start -> end along the
      // vinyl curve synced to the line's own playback window.
      final durMs = math.max(1, line.lineEndMs - line.lineStartMs);
      final rawProgress = ((effectiveMs - line.lineStartMs) / durMs)
          .clamp(0.0, 1.0);
      final eased = Curves.easeInOutSine.transform(rawProgress);
      final startCenter = row.maxSafeTheta - halfArc;
      final endCenter = row.minSafeTheta + halfArc;
      final glideCenter = startCenter + (endCenter - startCenter) * eased;
      clampedBaseCenter = glideCenter + swingOffset * 0.25;
    }
    final rotDelta = (clampedBaseCenter - row.baseCenterTheta) + slideOffset;
    final rowStartTheta = row.baseStartTheta + rotDelta;
    final rowEndTheta = row.baseEndTheta + rotDelta;

    // 1. Evaluate live vocal playhead angle (pure math, 0 allocations, 0 text draws)
    double? playheadTheta;
    double playheadEnergy = 0.0;
    double? lastSweptTheta;
    var anyFillInRow = false;
    var allFilledInRow = true;

    var scanTheta = row.baseStartTheta;
    final glyphCount = row.glyphs.length;
    for (var i = 0; i < glyphCount; i++) {
      final glyph = row.glyphs[i];
      final stepArc = (glyph.width * row.arcScale) / bakedR;
      final glyphLeftTheta = scanTheta;
      final glyphCenterTheta = scanTheta - stepArc * 0.5;
      scanTheta -= stepArc;

      final VinylGlyphKineticState k;
      if (line.hasWordSync &&
          glyph.wordSpanIndex >= 0 &&
          glyph.wordSpanIndex < line.spans.length) {
        k = evalVinylWordGlyphKinetic(
          runeIndex: glyph.runeIndex,
          span: line.spans[glyph.wordSpanIndex],
          effectiveMs: effectiveMs,
          reduceMotion: reduceMotion || isOutgoing,
        );
      } else if (line.hasWordSync) {
        final prevSpanIdx = i > 0 ? row.glyphs[i - 1].wordSpanIndex : -1;
        final isSpokenSpace = prevSpanIdx >= 0 &&
            prevSpanIdx < line.spans.length &&
            effectiveMs >= line.spans[prevSpanIdx].endMs;
        k = VinylGlyphKineticState(
          fill: isSpokenSpace ? 1.0 : 0.0,
          impact: 0.0,
          hotness: 0.0,
          radialLiftPx: 0.0,
          scale: 1.0,
          tiltRad: 0.0,
          shimmer: 0.0,
        );
      } else {
        k = evalVinylLineSyncGlyphKinetic(
          runeIndex: glyph.runeIndex,
          totalRunes: line.totalRunes,
          lineStartMs: line.lineStartMs,
          lineEndMs: line.lineEndMs,
          effectiveMs: effectiveMs,
          reduceMotion: reduceMotion || isOutgoing,
        );
      }

      if (k.fill > 0.01) {
        anyFillInRow = true;
        lastSweptTheta = glyphLeftTheta - stepArc * k.fill;
      }
      if (k.fill < 0.99) {
        allFilledInRow = false;
      }
      if (line.hasWordSync && k.fill > 0.01 && k.fill < 0.995) {
        playheadTheta = glyphLeftTheta - stepArc * k.fill;
        playheadEnergy = math.max(playheadEnergy, k.impact);
      } else if (line.hasWordSync &&
          k.hotness > 0.40 &&
          playheadTheta == null) {
        playheadEnergy = math.max(playheadEnergy, k.impact);
      }
      if (!line.hasWordSync && k.hotness > playheadEnergy) {
        playheadEnergy = k.hotness;
        playheadTheta = glyphCenterTheta;
      }
    }

    if (line.hasWordSync &&
        playheadTheta == null &&
        anyFillInRow &&
        !allFilledInRow) {
      playheadTheta = lastSweptTheta;
    }

    // World-space playhead angle (accounting for swing + slide rotation)
    final worldPlayheadTheta =
        playheadTheta != null ? (playheadTheta + rotDelta) : null;
    final worldLastSweptTheta =
        lastSweptTheta != null ? (lastSweptTheta + rotDelta) : null;

    // 2. Entrance light-sweep flare
    if (!isOutgoing && flashBoost > 0.02 && glowScale > 0.05) {
      final sweepArc = (row.effectiveArc * 0.42).clamp(0.10, 0.36);
      final sweepCenter = ui.lerpDouble(
        rowStartTheta - sweepArc * 0.2,
        rowEndTheta + sweepArc * 0.2,
        Curves.easeOutCubic.transform(entranceProgress),
      )!;
      final glowRect = Rect.fromCircle(center: discCenter, radius: bakedR);
      _arcPaint
        ..strokeWidth = 13.0
        ..color = (isMinimal ? Colors.white : neonSoft).withAlpha(
          ((isMinimal ? 24 : 44) * flashBoost * opacity * glowScale).round(),
        );
      canvas.drawArc(
        glowRect,
        sweepCenter - sweepArc * 0.5,
        sweepArc,
        false,
        _arcPaint,
      );
    }

    // 3. Inner vocal progress energy rail
    if (!isOutgoing && line.hasWordSync && rowIndex == 0) {
      final railR = bakedR - 9.5;
      final railRect = Rect.fromCircle(center: discCenter, radius: railR);
      _arcPaint
        ..strokeWidth = 1.2
        ..color = Colors.white.withAlpha((24 * opacity).round());
      canvas.drawArc(railRect, rowEndTheta, row.effectiveArc, false, _arcPaint);

      final railHead = worldPlayheadTheta ??
          (allFilledInRow ? rowEndTheta : worldLastSweptTheta);
      if (railHead != null && rowStartTheta > railHead + 0.004) {
        final sweptArc =
            (rowStartTheta - railHead).clamp(0.0, row.effectiveArc);
        if (glowScale > 0.05) {
          _arcPaint
            ..strokeWidth = 5.4
            ..color = (isMinimal ? Colors.white : neonAccent).withAlpha(
              ((isMinimal ? 26 : 52) * opacity * glowScale).round(),
            );
          canvas.drawArc(railRect, railHead, sweptArc, false, _arcPaint);
        }
        _arcPaint
          ..strokeWidth = 1.55
          ..color = (isMinimal ? Colors.white : neonSoft)
              .withAlpha((185 * opacity).round());
        canvas.drawArc(railRect, railHead, sweptArc, false, _arcPaint);
      }
    }

    // 4. Backlit phosphor halo, comet tail & micro-glint (zero shader allocations)
    if (!isOutgoing && worldPlayheadTheta != null && glowScale > 0.05) {
      final pTheta = worldPlayheadTheta.clamp(rowEndTheta, rowStartTheta);
      final px = discCenter.dx + bakedR * math.cos(pTheta);
      final py = discCenter.dy + bakedR * math.sin(pTheta);
      final energy = (0.55 + 0.45 * playheadEnergy).clamp(0.0, 1.15);

      if (px >= arcLeftLimit - 10 && px <= arcRightLimit + 18) {
        final maxTail = (rowStartTheta - pTheta).clamp(0.0, 0.17);
        if (maxTail > 0.015) {
          final tailRect = Rect.fromCircle(center: discCenter, radius: bakedR);
          _arcPaint
            ..strokeWidth = 11.5
            ..color = (isMinimal ? Colors.white : neonAccent).withAlpha(
              ((isMinimal ? 14 : 26) * opacity * glowScale * energy).round(),
            );
          canvas.drawArc(tailRect, pTheta, maxTail, false, _arcPaint);
          _arcPaint
            ..strokeWidth = 8.5
            ..color = (isMinimal ? Colors.white : neonSoft).withAlpha(
              ((isMinimal ? 24 : 44) * opacity * glowScale * energy).round(),
            );
          canvas.drawArc(tailRect, pTheta, maxTail * 0.55, false, _arcPaint);
        }

        final haloR = 22.0 * (0.72 + 0.28 * glowScale) * (0.9 + 0.18 * energy);
        final haloCenter = Offset(px, py);
        _fillPaint.color = (isMinimal ? Colors.white : neonAccent).withAlpha(
          ((isMinimal ? 12 : 24) * opacity * glowScale * energy).round(),
        );
        canvas.drawCircle(haloCenter, haloR, _fillPaint);
        _fillPaint.color = (isMinimal ? Colors.white : neonSoft).withAlpha(
          ((isMinimal ? 24 : 48) * opacity * glowScale * energy).round(),
        );
        canvas.drawCircle(haloCenter, haloR * 0.54, _fillPaint);

        if (!reduceMotion && line.hasWordSync && rowIndex == 0) {
          final railR = bakedR - 9.5;
          final sx = discCenter.dx + railR * math.cos(pTheta);
          final sy = discCenter.dy + railR * math.sin(pTheta);
          _paintMicroSpark(
            canvas,
            Offset(sx, sy),
            (3.4 + 2.0 * playheadEnergy).clamp(2.4, 5.8),
            opacity * glowScale * energy.clamp(0.0, 1.0),
          );
        }
      }
    }

    // 5. Render pre-baked curved lyric GPU textures (ZERO per-frame TextPainter
    //    draws, ZERO Skia glyph-atlas thrashing, ZERO canvas.saveLayer FBOs!)
    final mutedImg = row.mutedImage;
    final litImg = row.litImage;
    if (mutedImg == null || litImg == null || row.localBounds.isEmpty) return;

    final srcRect = Rect.fromLTWH(
      0,
      0,
      mutedImg.width.toDouble(),
      mutedImg.height.toDouble(),
    );
    final radialDelta = radius - bakedR;
    final dstRect = row.localBounds.shift(Offset(0, radialDelta));
    _imagePaint.color = Color.fromARGB(
      (opacity * 255).round().clamp(0, 255),
      255,
      255,
      255,
    );

    canvas.save();
    canvas.translate(discCenter.dx, discCenter.dy);
    if (isFlowingSingleLine) {
      final safeClipR = bakedR + row.lineHeight * 3.0 + 48.0;
      final safeClipRect = Rect.fromCircle(center: Offset.zero, radius: safeClipR);
      final clipMin = row.minSafeTheta - 0.04;
      final clipMax = row.maxSafeTheta + 0.04;
      _wedgePath
        ..reset()
        ..moveTo(0, 0)
        ..arcTo(safeClipRect, clipMin, clipMax - clipMin, false)
        ..close();
      canvas.clipPath(_wedgePath);
    }
    canvas.rotate(rotDelta);

    if (!line.hasWordSync || allFilledInRow) {
      // Standard line-synced lyric or fully-sung word-synced row: single GPU quad!
      canvas.drawImageRect(litImg, srcRect, dstRect, _imagePaint);
    } else if (!anyFillInRow) {
      // Unsung upcoming word-synced row: single muted GPU quad!
      canvas.drawImageRect(mutedImg, srcRect, dstRect, _imagePaint);
    } else {
      // Live liquid word-sweep: muted base quad + angularly clipped lit quad!
      canvas.drawImageRect(mutedImg, srcRect, dstRect, _imagePaint);
      final sweepEnd = (playheadTheta ?? lastSweptTheta ?? row.baseStartTheta)
          .clamp(row.baseEndTheta - 0.08, row.baseStartTheta + 0.08);
      final startA = row.baseStartTheta + 0.08;
      if (startA > sweepEnd + 0.001) {
        final wedgeR = bakedR + row.lineHeight * 3.0 + 40.0;
        final wedgeRect = Rect.fromCircle(center: Offset.zero, radius: wedgeR);
        _wedgePath
          ..reset()
          ..moveTo(0, 0)
          ..arcTo(wedgeRect, sweepEnd, startA - sweepEnd, false)
          ..close();
        canvas.save();
        canvas.clipPath(_wedgePath);
        canvas.drawImageRect(litImg, srcRect, dstRect, _imagePaint);
        canvas.restore();
      }
    }

    canvas.restore();
  }

  void _paintCurvedLine({
    required Canvas canvas,
    required Size size,
    required _MeasuredCurvedLine line,
    required double radius,
    required double swingOffset,
    required double slideOffset,
    required double opacity,
    required double entranceProgress,
    required double flashBoost,
    required int effectiveMs,
    required bool isOutgoing,
  }) {
    if (line.rows.isEmpty) return;
    for (var i = 0; i < line.rows.length; i++) {
      final row = line.rows[i];
      final rowRadius = radius + (i * (row.lineHeight + 5.5));
      _paintCurvedRow(
        canvas: canvas,
        size: size,
        line: line,
        row: row,
        rowIndex: i,
        radius: rowRadius,
        swingOffset: swingOffset,
        slideOffset: slideOffset,
        opacity: opacity,
        entranceProgress: entranceProgress,
        flashBoost: i == 0 ? flashBoost : flashBoost * 0.65,
        effectiveMs: effectiveMs,
        isOutgoing: isOutgoing,
      );
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    final discAngle = angleNotifier.value;
    final motionFactor = reduceMotion ? 0.0 : tonearmAnimation.value;
    final rawTransition = transitionCtrl.value.clamp(0.0, 1.0);
    final transitionProgress = Curves.easeOutCubic.transform(rawTransition);
    final currentLine = readCurrentLine();
    final outgoingLine = readOutgoingLine();

    // Organic curved swing synced smoothly with the vinyl's live angle
    final swingRad = (math.sin(discAngle * 0.85) * 0.036 +
            math.sin(discAngle * 0.42) * 0.014) *
        motionFactor;
    final radialBreath = math.sin(discAngle * 1.7) * 1.5 * motionFactor;
    final liveRadius = arcRadius + radialBreath;

    // Outgoing lyric releases smoothly counter-clockwise along the curve & dissolves
    if (outgoingLine != null && transitionProgress < 0.99) {
      final outFade = math.pow(1.0 - transitionProgress, 1.55).toDouble();
      final outSlide = -0.072 * transitionProgress;
      _paintCurvedLine(
        canvas: canvas,
        size: size,
        line: outgoingLine,
        radius: liveRadius - (3.8 * transitionProgress),
        swingOffset: swingRad,
        slideOffset: outSlide,
        opacity: outFade,
        entranceProgress: 1.0,
        flashBoost: 0.0,
        effectiveMs: readOutgoingEffectiveMs(),
        isOutgoing: true,
      );
    }

    // Incoming/active lyric cascades in along the bottom curve with liquid word-sync
    if (currentLine != null) {
      final inSlide = 0.068 * (1.0 - transitionProgress);
      final flashBoost = (1.0 - rawTransition) * (1.0 - rawTransition);
      _paintCurvedLine(
        canvas: canvas,
        size: size,
        line: currentLine,
        radius: liveRadius + (2.4 * (1.0 - transitionProgress)),
        swingOffset: swingRad,
        slideOffset: inSlide,
        opacity: Curves.easeOut.transform(rawTransition).clamp(0.0, 1.0),
        entranceProgress: rawTransition,
        flashBoost: flashBoost,
        effectiveMs: readEffectiveMs(),
        isOutgoing: false,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _CurvedArcLyricsPainter oldDelegate) {
    return oldDelegate.discCenter != discCenter ||
        oldDelegate.arcRadius != arcRadius ||
        oldDelegate.arcLeftLimit != arcLeftLimit ||
        oldDelegate.arcRightLimit != arcRightLimit ||
        oldDelegate.angleNotifier != angleNotifier ||
        oldDelegate.tonearmAnimation != tonearmAnimation ||
        oldDelegate.transitionCtrl != transitionCtrl ||
        oldDelegate.reduceMotion != reduceMotion ||
        oldDelegate.glowScale != glowScale ||
        oldDelegate.neonAccent != neonAccent ||
        oldDelegate.neonSoft != neonSoft ||
        oldDelegate.isMinimal != isMinimal;
  }
}

/// Flagship "Atelier Sonic Horizon" 5-layer acoustic visualizer — zero-allocation
/// mobile-optimized renderer (cached GPU shaders, 40 crisp hardware `drawLine`
/// capsules instead of 146 `drawRRect` calls, zero per-frame `MaskFilter.blur`).
class _VinylCenterVisualizerPainter extends CustomPainter {
  _VinylCenterVisualizerPainter({
    required this.pulseAnimation,
    required this.spectrum,
    required this.isPlaying,
    required this.neonAccent,
    required this.neonSoft,
    this.isMinimal = false,
    this.glowScale = 1.0,
  }) : super(repaint: pulseAnimation);

  static const int _barCount = VinylSpectrum.count;

  final Animation<double> pulseAnimation;
  final VinylSpectrum spectrum;
  final bool isPlaying;
  final Color neonAccent;
  final Color neonSoft;
  final bool isMinimal;
  final double glowScale;

  final Float32List _heights = Float32List(_barCount);
  final Float32List _peakHeights = Float32List(_barCount);
  final Path _ribbonPath = Path();

  // Cached size-dependent GPU shaders (allocated once on resize, 0/frame after)
  Size? _cachedSize;
  late Paint _upperBarPaint;
  late Paint _reflectBarPaint;
  late Paint _ribbonAuraPaint;
  late Paint _ribbonCorePaint;
  late Paint _horizonLinePaint;
  late Paint _bloomPaint;
  final Paint _mutedLinePaint = Paint()..strokeCap = StrokeCap.round;

  void _ensureShaders(Size size) {
    if (_cachedSize == size) return;
    _cachedSize = size;
    final horizonY = size.height * 0.72;
    final reflectMaxH = math.max(2.0, size.height - horizonY - 1.0);
    final peakWhite = isMinimal
        ? Colors.white
        : Color.lerp(neonSoft, Colors.white, 0.65)!;
    final baseAccent = isMinimal ? const Color(0xFFD4D4DC) : neonAccent;
    final softAccent = isMinimal ? const Color(0xFFF5F5FA) : neonSoft;

    final upperRect = Rect.fromLTWH(0, 0, size.width, horizonY);
    _upperBarPaint = Paint()
      ..strokeCap = StrokeCap.round
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [peakWhite, softAccent, baseAccent],
        stops: const [0.0, 0.38, 1.0],
      ).createShader(upperRect);

    final reflectRect = Rect.fromLTWH(0, horizonY, size.width, reflectMaxH + 2);
    final reflectScale = 0.45 + 0.55 * glowScale;
    _reflectBarPaint = Paint()
      ..strokeCap = StrokeCap.round
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          baseAccent.withAlpha(((isMinimal ? 54 : 84) * reflectScale).round()),
          baseAccent.withAlpha(0),
        ],
      ).createShader(reflectRect);

    final horizRect = Rect.fromLTWH(0, 0, size.width, horizonY + 2);
    _ribbonAuraPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.2
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..shader = LinearGradient(
        colors: [
          Colors.transparent,
          baseAccent.withAlpha(((isMinimal ? 26 : 52) * glowScale).round()),
          softAccent.withAlpha(((isMinimal ? 42 : 76) * glowScale).round()),
          baseAccent.withAlpha(((isMinimal ? 26 : 52) * glowScale).round()),
          Colors.transparent,
        ],
        stops: const [0.0, 0.22, 0.50, 0.78, 1.0],
      ).createShader(horizRect);

    _ribbonCorePaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.05
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..shader = LinearGradient(
        colors: [
          Colors.transparent,
          softAccent.withAlpha(isMinimal ? 60 : 94),
          peakWhite.withAlpha(isMinimal ? 112 : 150),
          softAccent.withAlpha(isMinimal ? 60 : 94),
          Colors.transparent,
        ],
        stops: const [0.0, 0.24, 0.50, 0.76, 1.0],
      ).createShader(horizRect);

    _horizonLinePaint = Paint()
      ..strokeWidth = 0.85
      ..shader = LinearGradient(
        colors: [
          Colors.transparent,
          softAccent.withAlpha(isMinimal ? 58 : 86),
          peakWhite.withAlpha(isMinimal ? 118 : 145),
          softAccent.withAlpha(isMinimal ? 58 : 86),
          Colors.transparent,
        ],
        stops: const [0.0, 0.22, 0.50, 0.78, 1.0],
      ).createShader(Rect.fromLTWH(0, horizonY - 0.5, size.width, 1.0));

    final bloomRect = Rect.fromCenter(
      center: Offset(size.width * 0.5, horizonY - 1.5),
      width: size.width * 0.74,
      height: size.height * 1.12,
    );
    _bloomPaint = Paint()
      ..shader = RadialGradient(
        colors: [
          baseAccent.withAlpha(((isMinimal ? 34 : 68) * glowScale).round()),
          softAccent.withAlpha(((isMinimal ? 10 : 20) * glowScale).round()),
          Colors.transparent,
        ],
        stops: const [0.0, 0.46, 1.0],
      ).createShader(bloomRect);
  }


  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 2 || size.height <= 4) return;
    _ensureShaders(size);

    final t = pulseAnimation.value;
    final horizonY = size.height * 0.72;
    final upperMaxH = math.max(4.0, horizonY - 4.0);
    final reflectMaxH = math.max(2.0, size.height - horizonY - 1.0);
    final slotW = size.width / _barCount;
    final barW = (slotW * 0.44).clamp(1.9, 3.4);
    final peakWhite = isMinimal
        ? Colors.white
        : Color.lerp(neonSoft, Colors.white, 0.65)!;

    if (isPlaying) {
      spectrum.sample(t, _heights, _peakHeights);
    } else {
      _heights.setAll(0, spectrum.resting);
    }

    // 1. Cached soft ambient glow behind horizon center
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(size.width * 0.5, horizonY - 1.5),
        width: size.width * 0.74,
        height: size.height * 1.12,
      ),
      _bloomPaint,
    );

    // 2. Dual silky harmonic spline ribbon (reused Path, zero allocations)
    _ribbonPath.reset();
    var prevX = 0.0, prevY = 0.0;
    for (var i = 0; i < _barCount; i += 2) {
      final cx = i * slotW + slotW * 0.5;
      final y = horizonY -
          (_heights[i] * upperMaxH * 0.72) * spectrum.ribbon[i] -
          1.0;
      if (i == 0) {
        _ribbonPath.moveTo(cx, y);
      } else {
        _ribbonPath.quadraticBezierTo(
          prevX,
          prevY,
          (prevX + cx) * 0.5,
          (prevY + y) * 0.5,
        );
      }
      prevX = cx;
      prevY = y;
    }
    _ribbonPath.lineTo(size.width, horizonY);
    canvas.drawPath(_ribbonPath, _ribbonAuraPaint);
    canvas.drawPath(_ribbonPath, _ribbonCorePaint);

    // 3, 4, 5. Hardware capsule lines (upper bars + mirror reflections + floating peak caps)
    _upperBarPaint.strokeWidth = barW;
    _reflectBarPaint.strokeWidth = barW;
    _mutedLinePaint.strokeWidth = barW;

    for (var i = 0; i < _barCount; i++) {
      final norm = i / (_barCount - 1);
      final dist = (norm - 0.5).abs() * 2.0;
      final hNorm = _heights[i];
      final barH = (2.0 + upperMaxH * hNorm).clamp(2.0, upperMaxH);
      final cx = i * slotW + slotW * 0.5;
      final halfCap = barW * 0.5;
      final topY = (horizonY - barH + halfCap).clamp(halfCap, horizonY);
      final botY = math.max(topY, horizonY - halfCap);

      final vibrancy = (1.0 - dist * 1.15).clamp(0.0, 1.0);
      if (vibrancy > 0.16) {
        _upperBarPaint.color = Colors.white.withAlpha(
          (95 + vibrancy * 160).round().clamp(90, 255),
        );
        canvas.drawLine(Offset(cx, topY), Offset(cx, botY), _upperBarPaint);
      } else {
        _mutedLinePaint.color = Colors.white.withAlpha(
          (34 + hNorm * 68).round().clamp(28, 115),
        );
        canvas.drawLine(Offset(cx, topY), Offset(cx, botY), _mutedLinePaint);
      }

      // Mirror reflection capsule
      final refH = (barH * 0.34).clamp(1.2, reflectMaxH);
      if (refH > 1.5 && dist < 0.85) {
        _reflectBarPaint.color = Colors.white.withAlpha(
          ((1.0 - dist) * 210).round().clamp(24, 210),
        );
        canvas.drawLine(
          Offset(cx, horizonY + 1.4),
          Offset(cx, horizonY + 1.4 + refH),
          _reflectBarPaint,
        );
      }

      // Floating gravity peak-hold jewel dot/cap
      if (isPlaying && dist < 0.76 && _peakHeights[i] > 0.25) {
        final peakBarH =
            (2.0 + upperMaxH * _peakHeights[i]).clamp(2.0, upperMaxH);
        final capY = (horizonY - peakBarH - 2.6).clamp(1.2, horizonY - 3.5);
        _mutedLinePaint.color = peakWhite.withAlpha(
          ((1.0 - dist * 0.9) * 226).round().clamp(45, 232),
        );
        canvas.drawLine(
          Offset(cx, capY),
          Offset(cx, capY + 0.1),
          _mutedLinePaint,
        );
      }
    }

    // 6. Center-lit horizon hairline
    canvas.drawLine(
      Offset(0, horizonY + 0.3),
      Offset(size.width, horizonY + 0.3),
      _horizonLinePaint,
    );
  }

  @override
  bool shouldRepaint(covariant _VinylCenterVisualizerPainter oldDelegate) {
    return oldDelegate.pulseAnimation != pulseAnimation ||
        oldDelegate.isPlaying != isPlaying ||
        oldDelegate.spectrum != spectrum ||
        oldDelegate.neonAccent != neonAccent ||
        oldDelegate.neonSoft != neonSoft ||
        oldDelegate.isMinimal != isMinimal ||
        oldDelegate.glowScale != glowScale;
  }
}

/// Interactive neon-glow wavy horizontal progress scrubber with luminous thumb.
class _NeonGlowScrubber extends StatefulWidget {
  const _NeonGlowScrubber({
    required this.progress,
    required this.isLive,
    required this.isPlaying,
    required this.waveAnimation,
    required this.neonAccent,
    required this.neonSoft,
    this.glowScale = 1.0,
    required this.onSeekFraction,
    super.key,
  });

  final double progress;
  final bool isLive;
  final bool isPlaying;
  final Animation<double> waveAnimation;
  final Color neonAccent;
  final Color neonSoft;
  final double glowScale;
  final ValueChanged<double> onSeekFraction;

  @override
  State<_NeonGlowScrubber> createState() => _NeonGlowScrubberState();
}

class _NeonGlowScrubberState extends State<_NeonGlowScrubber> {
  double? _dragFraction;

  void _update(Offset localPos, double width) {
    if (widget.isLive || width <= 0) return;
    setState(() => _dragFraction = (localPos.dx / width).clamp(0.0, 1.0));
  }

  @override
  Widget build(BuildContext context) {
    final display = (_dragFraction ?? widget.progress).clamp(0.0, 1.0);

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
          onHorizontalDragStart: (d) => _update(d.localPosition, width),
          onHorizontalDragUpdate: (d) => _update(d.localPosition, width),
          onHorizontalDragEnd: (_) {
            final target = _dragFraction;
            setState(() => _dragFraction = null);
            if (target != null && !widget.isLive) {
              HapticFeedback.lightImpact();
              widget.onSeekFraction(target);
            }
          },
          onHorizontalDragCancel: () => setState(() => _dragFraction = null),
          child: SizedBox(
            height: 26,
            width: double.infinity,
            child: CustomPaint(
              painter: _NeonGlowScrubberPainter(
                progress: display,
                isDragging: _dragFraction != null,
                isPlaying: widget.isPlaying,
                waveAnimation: widget.waveAnimation,
                neonAccent: widget.neonAccent,
                neonSoft: widget.neonSoft,
                glowScale: widget.glowScale,
              ),
            ),
          ),
        );
      },
    );
  }
}

class _NeonGlowScrubberPainter extends CustomPainter {
  static final _wave = TaperedWave(step: 5, wavelength: 40);
  _NeonGlowScrubberPainter({
    required this.progress,
    required this.isDragging,
    required this.isPlaying,
    required this.waveAnimation,
    required this.neonAccent,
    required this.neonSoft,
    this.glowScale = 1.0,
  }) : super(repaint: waveAnimation);

  final double progress;
  final bool isDragging;
  final bool isPlaying;
  final Animation<double> waveAnimation;
  final Color neonAccent;
  final Color neonSoft;
  final double glowScale;

  final Path _wavePath = Path();
  final Paint _railPaint = Paint()..color = Colors.white.withAlpha(46);
  final Paint _auraPaint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 6.6
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;
  final Paint _wavePaint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 2.8
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;
  final Paint _fillPaint = Paint();
  double _cachedShaderWidth = -1.0;

  @override
  void paint(Canvas canvas, Size size) {
    final cy = size.height / 2;
    const inactiveTrackH = 2.8;
    const padX = 8.0;
    final usableW = math.max(1.0, size.width - padX * 2);
    final fillX = padX + usableW * progress;
    final endX = padX + usableW;

    // Quiet straight rail for the unplayed remainder right of the thumb
    if (fillX < endX - 1.0) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTRB(
            fillX,
            cy - inactiveTrackH / 2,
            endX,
            cy + inactiveTrackH / 2,
          ),
          const Radius.circular(99),
        ),
        _railPaint,
      );
    }

    // Flowing luminous sinusoidal wave for the played portion
    final activeLen = fillX - padX;
    if (activeLen > 1.0) {
      final phase = isPlaying ? (waveAnimation.value * math.pi * 2.0) : 0.0;
      final baseAmp = isDragging ? 1.1 : (isPlaying ? 1.7 : 1.1);
      _wave.trace(
        _wavePath,
        start: padX,
        end: fillX,
        centerY: cy,
        phase: phase,
        amplitude: baseAmp,
        taper: math.min(16.0, activeLen * 0.45),
      );

      // Soft neon under-stroke (pure GPU stroke, zero offscreen MaskFilter.blur)
      _auraPaint.color = neonAccent.withAlpha((44 * glowScale).round());
      canvas.drawPath(_wavePath, _auraPaint);

      // Cached horizontal LinearGradient shader across the track (0 shader allocs/frame)
      if ((_cachedShaderWidth - usableW).abs() > 0.5) {
        _cachedShaderWidth = usableW;
        _wavePaint.shader = LinearGradient(
          colors: [neonAccent, neonSoft],
        ).createShader(Rect.fromLTWH(padX, cy - 6.0, usableW, 12.0));
      }
      canvas.drawPath(_wavePath, _wavePaint);
    }

    // Glowing vertical bar thumb (layered rounded rects, zero per-frame shader allocs)
    final barW = isDragging ? 4.2 : 3.2;
    final barH = isDragging ? 19.0 : 15.0;
    final glowSpread = 0.45 + 0.55 * glowScale;
    final outerHaloPadX = 4.6 * glowSpread;
    final outerHaloPadY = 3.2 * glowSpread;
    _fillPaint.color = neonAccent.withAlpha((40 * glowScale).round());
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset(fillX, cy),
          width: barW + outerHaloPadX * 2,
          height: barH + outerHaloPadY * 2,
        ),
        const Radius.circular(99),
      ),
      _fillPaint,
    );
    _fillPaint.color = neonAccent.withAlpha((92 * glowScale).round());
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset(fillX, cy),
          width: barW + 3.4 * glowSpread,
          height: barH + 2.2 * glowSpread,
        ),
        const Radius.circular(99),
      ),
      _fillPaint,
    );
    _fillPaint.color = neonAccent;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset(fillX, cy), width: barW, height: barH),
        const Radius.circular(99),
      ),
      _fillPaint,
    );
    _fillPaint.color = neonSoft;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset(fillX, cy),
          width: barW * 0.72,
          height: barH * 0.88,
        ),
        const Radius.circular(99),
      ),
      _fillPaint,
    );
    _fillPaint.color = Colors.white;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset(fillX, cy),
          width: barW * 0.46,
          height: barH * 0.74,
        ),
        const Radius.circular(99),
      ),
      _fillPaint,
    );
  }

  @override
  bool shouldRepaint(covariant _NeonGlowScrubberPainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.isDragging != isDragging ||
      oldDelegate.isPlaying != isPlaying ||
      oldDelegate.neonAccent != neonAccent ||
      oldDelegate.neonSoft != neonSoft ||
      oldDelegate.glowScale != glowScale;
}

class _VinylTransportButton extends StatelessWidget {
  const _VinylTransportButton({
    required this.semanticLabel,
    required this.active,
    required this.accent,
    required this.onTap,
    required this.child,
    this.width = 46,
    super.key,
  });

  final String semanticLabel;
  final bool active;
  final Color accent;
  final VoidCallback onTap;
  final Widget child;
  final double width;

  @override
  Widget build(BuildContext context) {
    if (context.tokens.isMinxM3e) {
      final isSkip = semanticLabel.toLowerCase().contains('prev') ||
          semanticLabel.toLowerCase().contains('next');
      final effectiveWidth = isSkip ? math.max(width, 52.0) : width;
      return RepaintBoundary(
        child: MinxM3eSpringTap(
          semanticLabel: semanticLabel,
          pressedScale: 0.90,
          onTap: onTap,
          child: AnimatedContainer(
            duration: MinxM3ePlayerMotion.fast,
            curve: MinxM3ePlayerMotion.emphasizedDecelerate,
            width: effectiveWidth,
            height: isSkip ? 46 : 42,
            decoration: BoxDecoration(
              color: active
                  ? accent.withAlpha(44)
                  : Colors.white.withAlpha(isSkip ? 24 : 14),
              borderRadius: BorderRadius.circular(
                isSkip ? 999 : (active ? 14 : 21),
              ),
              border: Border.all(
                color: active
                    ? accent.withAlpha(135)
                    : Colors.white.withAlpha(isSkip ? 38 : 24),
                width: 0.8,
              ),
            ),
            child: Center(child: child),
          ),
        ),
      );
    }
    return Semantics(
      button: true,
      label: semanticLabel,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: SizedBox(
          width: width,
          height: 46,
          child: Stack(
            alignment: Alignment.center,
            children: [
              child,
              if (active)
                Positioned(
                  bottom: 4,
                  child: Container(
                    width: 4.5,
                    height: 4.5,
                    decoration: BoxDecoration(
                      color: accent,
                      shape: BoxShape.circle,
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

/// Bespoke Vinyl Deck Repeat control: zero background box, zero dot indicator,
/// unstretched full-size icon with a crisp top-right `ALL` or `1` micro-badge.
class _VinylRepeatButton extends StatefulWidget {
  const _VinylRepeatButton({
    required this.repeatMode,
    required this.accent,
    required this.accentSoft,
    required this.isMinimal,
    required this.glowScale,
    required this.compact,
    required this.onTap,
    this.width = 46,
    super.key,
  });

  final PlaybackRepeatMode repeatMode;
  final Color accent;
  final Color accentSoft;
  final bool isMinimal;
  final double glowScale;
  final bool compact;
  final VoidCallback onTap;
  final double width;

  @override
  State<_VinylRepeatButton> createState() => _VinylRepeatButtonState();
}

class _VinylRepeatButtonState extends State<_VinylRepeatButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final mode = widget.repeatMode;
    final isOff = mode == PlaybackRepeatMode.off;
    final isOne = mode == PlaybackRepeatMode.one;
    final oneAccent =
        widget.isMinimal ? Colors.white : const Color(0xFFFFD89B);
    final oneBadgeBg =
        widget.isMinimal ? Colors.white : const Color(0xFFFFE5BC);
    final allBadgeBg = widget.isMinimal ? Colors.white : widget.accent;
    final semanticLabel = switch (mode) {
      PlaybackRepeatMode.off => 'Repeat off',
      PlaybackRepeatMode.all => 'Repeat all',
      PlaybackRepeatMode.one => 'Repeat one',
    };

    final iconColor = isOff
        ? Colors.white.withAlpha(208)
        : (isOne ? Colors.white : widget.accentSoft);
    final iconGlow = isOff
        ? null
        : (isOne
            ? oneAccent.withAlpha((140 * widget.glowScale).round())
            : widget.accent.withAlpha((130 * widget.glowScale).round()));
    final badgeText = switch (mode) {
      PlaybackRepeatMode.off => null,
      PlaybackRepeatMode.all => 'ALL',
      PlaybackRepeatMode.one => '1',
    };

    if (context.tokens.isMinxM3e) {
      return MinxM3eTonalIconButton(
        size: 42,
        width: widget.width,
        height: 42,
        iconSize: widget.compact ? 20 : 21,
        icon: isOne ? Icons.repeat_one_rounded : Icons.repeat_rounded,
        active: !isOff,
        accent: isOne ? oneAccent : widget.accent,
        forceDark: true,
        badge: badgeText,
        badgeIsOne: isOne,
        semanticLabel: semanticLabel,
        onTap: widget.onTap,
      );
    }

    return Semantics(
      button: true,
      label: semanticLabel,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => setState(() => _pressed = true),
        onTapUp: (_) => setState(() => _pressed = false),
        onTapCancel: () => setState(() => _pressed = false),
        onTap: widget.onTap,
        child: AnimatedScale(
          duration: const Duration(milliseconds: 110),
          scale: _pressed ? 0.88 : 1.0,
          child: SizedBox(
            width: widget.width,
            height: 46,
            child: Stack(
              clipBehavior: Clip.none,
              alignment: Alignment.center,
              children: [
                VinylPlayerSvgIcon(
                  VinylPlayerGlyph.repeat,
                  size: widget.compact ? 20 : 21,
                  color: iconColor,
                  glowColor: iconGlow,
                  glowBlur: isOff ? 0 : 10 * widget.glowScale,
                ),
                Positioned(
                  top: 6,
                  right: widget.width <= 38 ? -1 : 2,
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 160),
                    switchInCurve: Curves.easeOutBack,
                    switchOutCurve: Curves.easeIn,
                    transitionBuilder: (child, anim) => FadeTransition(
                      opacity: anim,
                      child: ScaleTransition(scale: anim, child: child),
                    ),
                    child: badgeText == null
                        ? const SizedBox.shrink(
                            key: ValueKey('repeat_off_empty'),
                          )
                        : Container(
                            key: const Key('vinyl_repeat_mode_badge'),
                            constraints: BoxConstraints(
                              minWidth: isOne ? 14 : 21,
                              minHeight: 13,
                            ),
                            padding: EdgeInsets.symmetric(
                              horizontal: isOne ? 3.8 : 3.5,
                              vertical: 1.0,
                            ),
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: isOne ? oneBadgeBg : allBadgeBg,
                              borderRadius: BorderRadius.circular(
                                isOne ? 999 : 4.5,
                              ),
                              border: isOne
                                  ? Border.all(
                                      color: Colors.white.withAlpha(215),
                                      width: 0.6,
                                    )
                                  : null,
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withAlpha(175),
                                  blurRadius: 4,
                                  offset: const Offset(0, 1),
                                ),
                              ],
                            ),
                            child: Text(
                              badgeText,
                              textAlign: TextAlign.center,
                              style: SkiftTheme.mono(
                                color: SkiftPalette.deepPlumInk,
                                size: isOne ? 8.6 : 7.2,
                                weight: FontWeight.w900,
                                letterSpacing: isOne ? 0.0 : 0.25,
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
    );
  }
}

/// Bespoke Atelier Hardware Deck Strip featuring:
/// 1. Mechanical Volume Fader (`0%..200%` in Standard Audio, locked at `100%`
///    `FIXED` with padlock when Bit-Perfect USB DAC has no hardware volume,
///    or routed `0%..100%` straight to UAC 2.0 Feature Unit volume when supported)
class _VinylTurntableDeckStrip extends StatefulWidget {
  const _VinylTurntableDeckStrip({
    required this.volume,
    required this.telemetry,
    required this.neonAccent,
    required this.neonSoft,
    required this.isMinimal,
    required this.glowScale,
    required this.compact,
    required this.onVolumeChanged,
    required this.onHardwareVolumeChanged,
    required this.onToggleMute,
    super.key,
  });

  final double volume;
  final AudioEngineTelemetry telemetry;
  final Color neonAccent;
  final Color neonSoft;
  final bool isMinimal;
  final double glowScale;
  final bool compact;
  final ValueChanged<double> onVolumeChanged;
  final ValueChanged<int> onHardwareVolumeChanged;
  final VoidCallback onToggleMute;

  @override
  State<_VinylTurntableDeckStrip> createState() =>
      _VinylTurntableDeckStripState();
}

class _VinylTurntableDeckStripState extends State<_VinylTurntableDeckStrip> {
  static const Color _kEmerald = Color(0xFF4ADE80);

  double? _dragVolume;
  bool _wasAtUnity = true;

  void _updateDrag(double localDx, double width) {
    if (width <= 4.0) return;
    if (widget.telemetry.isFaderLockedFixed) return;

    final norm = (localDx / width).clamp(0.0, 1.0);
    final snapped = snapVinylFineVolume(norm);
    final atUnity = (snapped - 1.0).abs() < 0.001;
    if (atUnity && !_wasAtUnity) {
      HapticFeedback.selectionClick();
    }
    _wasAtUnity = atUnity;
    if (_dragVolume == null || (snapped - _dragVolume!).abs() >= 0.005) {
      if ((snapped == 0.0 || snapped == 1.0) &&
          (_dragVolume == null || _dragVolume != snapped)) {
        HapticFeedback.selectionClick();
      }
      setState(() => _dragVolume = snapped);
      if (widget.telemetry.usesHardwareVolumeFader) {
        widget.onHardwareVolumeChanged((snapped * 100).round());
      } else {
        widget.onVolumeChanged(snapped);
      }
    }
  }

  void _handleMuteTap() {
    if (widget.telemetry.isFaderLockedFixed) return;
    widget.onToggleMute();
  }

  @override
  Widget build(BuildContext context) {
    final telemetry = widget.telemetry;
    final isLockedFixed = telemetry.isFaderLockedFixed;
    final bitPerfectOn = telemetry.bitPerfectEnabled;
    final usbDirectOn = telemetry.outputMode == AudioOutputMode.usbDirect;

    final double activeVolume = isLockedFixed
        ? 1.0
        : (_dragVolume ?? (telemetry.usesHardwareVolumeFader
            ? telemetry.hardwareVolumePercent / 100
            : widget.volume)).clamp(0.0, 1.0);
    final int volumePct = isLockedFixed ? 100 : (activeVolume * 100.0).round();
    final bool isMuted = !isLockedFixed && volumePct == 0;
    final bool isAttenuated = !isLockedFixed && volumePct > 0 && volumePct < 100;
    final boostAccent =
        widget.isMinimal ? Colors.white : const Color(0xFFFFC478);

    final String volumeLabel = isLockedFixed
        ? 'FIXED'
        : (isMuted ? 'MUTE' : '$volumePct%');
    final VinylPlayerGlyph volumeGlyph = isLockedFixed
        ? VinylPlayerGlyph.lock
        : (isMuted
            ? VinylPlayerGlyph.volumeMute
            : (activeVolume < 0.5
                ? VinylPlayerGlyph.volumeLow
                : VinylPlayerGlyph.volume));

    final borderColor = telemetry.isBitPerfectActive
        ? _kEmerald.withAlpha(118)
        : ((!isAttenuated && !isMuted && !bitPerfectOn && !usbDirectOn)
            ? Colors.white.withAlpha(68)
            : widget.neonSoft.withAlpha(
                (74 + 62 * widget.glowScale).round(),
              ));

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withAlpha(95),
            blurRadius: 18,
            spreadRadius: -2,
            offset: const Offset(0, 6),
          ),
          if (widget.glowScale > 0.05)
            BoxShadow(
              color: (telemetry.isBitPerfectActive
                      ? _kEmerald
                      : widget.neonAccent)
                  .withAlpha(
                ((widget.isMinimal ? 18 : 28) * widget.glowScale).round(),
              ),
              blurRadius: 12 * (0.45 + 0.55 * widget.glowScale),
            ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: Stack(
          children: [
            Positioned.fill(
              child: RepaintBoundary(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(16),
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        (widget.isMinimal
                                ? const Color(0xFF1A1D24)
                                : Color.lerp(
                                    const Color(0xFF1A1E28),
                                    widget.neonAccent,
                                    0.16,
                                  )!)
                            .withAlpha(206),
                        (widget.isMinimal
                                ? const Color(0xFF0E1116)
                                : Color.lerp(
                                    const Color(0xFF0E1118),
                                    widget.neonAccent,
                                    0.14,
                                  )!)
                            .withAlpha(218),
                        const Color(0xFF0A0C12).withAlpha(208),
                      ],
                      stops: const [0.0, 0.52, 1.0],
                    ),
                    border: Border.all(
                      color: borderColor,
                      width: 1.05,
                    ),
                  ),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(16),
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Colors.white.withAlpha(34),
                          Colors.transparent,
                          Colors.white.withAlpha(12),
                        ],
                        stops: const [0.0, 0.42, 1.0],
                      ),
                    ),
                  ),
                ),
              ),
            ),
            Padding(
                  padding: EdgeInsets.fromLTRB(
                    widget.compact ? 8 : 10,
                    widget.compact ? 5 : 6,
                    widget.compact ? 8 : 10,
                    widget.compact ? 5 : 6,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
          // 1. Tactile Mechanical Hardware Volume Fader
          SizedBox(
            height: widget.compact ? 22 : 24,
            child: Row(
              children: [
                GestureDetector(
                  key: isLockedFixed
                      ? const Key('vinyl_console_volume_lock_icon')
                      : null,
                  behavior: HitTestBehavior.opaque,
                  onTap: isLockedFixed ? null : _handleMuteTap,
                  child: VinylPlayerSvgIcon(
                    volumeGlyph,
                    size: widget.compact ? 14.5 : 15.5,
                    color: isLockedFixed
                        ? _kEmerald.withAlpha(220)
                        : (isMuted
                            ? SkiftPalette.coralRed
                            : Colors.white.withAlpha(205)),
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final trackW = constraints.maxWidth;
                      return Semantics(
                        slider: !isLockedFixed,
                        label: isLockedFixed
                            ? 'Bit-perfect fixed 100% unity output locked'
                            : 'Fine volume fader up to 100%',
                        value: isLockedFixed ? 'FIXED 100%' : volumeLabel,
                        child: GestureDetector(
                          key: const Key('vinyl_console_volume_fader'),
                          behavior: HitTestBehavior.opaque,
                          onHorizontalDragStart: isLockedFixed
                              ? null
                              : (d) => _updateDrag(d.localPosition.dx, trackW),
                          onHorizontalDragUpdate: isLockedFixed
                              ? null
                              : (d) => _updateDrag(d.localPosition.dx, trackW),
                          onHorizontalDragEnd: isLockedFixed
                              ? null
                              : (_) => setState(() {
                                    _dragVolume = null;
                                  }),
                          onHorizontalDragCancel: isLockedFixed
                              ? null
                              : () => setState(() {
                                    _dragVolume = null;
                                  }),
                          onTapDown: isLockedFixed
                              ? null
                              : (d) {
                                  _updateDrag(d.localPosition.dx, trackW);
                                  setState(() {
                                    _dragVolume = null;
                                  });
                                },
                          child: CustomPaint(
                            size: Size(trackW, widget.compact ? 22 : 24),
                            painter: _VolumeFaderPainter(
                              volume: activeVolume,
                              isDragging: _dragVolume != null,
                              isLockedFixed: isLockedFixed,
                              isHardwareMode: telemetry.usesHardwareVolumeFader,
                              neonAccent:
                                  isLockedFixed ? _kEmerald : widget.neonAccent,
                              neonSoft:
                                  isLockedFixed ? Colors.white : widget.neonSoft,
                              boostAccent: boostAccent,
                              glowScale: widget.glowScale,
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
                const SizedBox(width: 6),
                GestureDetector(
                  key: isLockedFixed
                      ? const Key('vinyl_console_volume_fixed_badge')
                      : const Key('vinyl_console_volume_mute_button'),
                  behavior: HitTestBehavior.opaque,
                  onTap: isLockedFixed ? null : _handleMuteTap,
                  child: Container(
                    constraints: BoxConstraints(
                      minWidth: widget.compact ? 46 : 52,
                    ),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 5,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: isLockedFixed
                          ? _kEmerald.withAlpha(32)
                          : (isMuted
                              ? SkiftPalette.coralRed.withAlpha(42)
                              : (isAttenuated
                                  ? widget.neonAccent.withAlpha(46)
                                  : Colors.white.withAlpha(26))),
                      borderRadius: BorderRadius.circular(7),
                      border: Border.all(
                        color: isLockedFixed
                            ? _kEmerald.withAlpha(160)
                            : (isMuted
                                ? SkiftPalette.coralRed.withAlpha(175)
                                : (isAttenuated
                                    ? widget.neonSoft.withAlpha(160)
                                    : Colors.white.withAlpha(64))),
                        width: 0.9,
                      ),
                    ),
                    child: Text(
                      isLockedFixed ? 'FIXED · 100%' : volumeLabel,
                      textAlign: TextAlign.center,
                      style: SkiftTheme.mono(
                        color: isLockedFixed
                            ? _kEmerald
                            : (isMuted
                                ? SkiftPalette.coralRed
                                : (isAttenuated
                                    ? widget.neonSoft
                                    : Colors.white.withAlpha(195))),
                        size: widget.compact ? 8.3 : 8.9,
                        weight: FontWeight.w700,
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
        );
  }
}

/// Machined hardware output indicator capsule at the foot of the Vinyl Deck.
///
/// Elevates active USB Direct / Mock DAC sessions into a tactile telemetry dock
/// (framed DAC chip medallion, live route label, hairline divider, sample-rate
/// / 1:1 status chip, and signal-path drill-down chevron) while keeping
/// Standard Audio clean and cohesive.
class _AudioOutputFooterPill extends StatelessWidget {
  const _AudioOutputFooterPill({
    required this.telemetry,
    required this.label,
    required this.isLosslessOrHiRes,
    required this.glowScale,
    required this.onTap,
    super.key,
  });

  final AudioEngineTelemetry telemetry;
  final String label;
  final bool isLosslessOrHiRes;
  final double glowScale;
  final VoidCallback onTap;

  static const Color _kEmerald = Color(0xFF4ADE80);

  String _formatDirectSpecTag() {
    final sr = telemetry.outputSampleRate > 0
        ? telemetry.outputSampleRate
        : telemetry.sourceSampleRate;
    final hasRate = sr > 0;
    final rateLabel = hasRate ? formatSampleRateKhz(sr) : '';
    if (telemetry.isBitPerfectActive) {
      return hasRate ? '$rateLabel · 1:1' : '1:1 PCM';
    }
    return hasRate ? rateLabel : 'DIRECT';
  }

  @override
  Widget build(BuildContext context) {
    final bitPerfectActive = telemetry.isBitPerfectActive;
    final isDirect = telemetry.isDirectOutput;
    final accent = bitPerfectActive ? _kEmerald : Colors.white;

    return Semantics(
      button: true,
      label: '$label. Open signal path',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (isDirect) ...[
                VinylPlayerSvgIcon(
                  VinylPlayerGlyph.usbDac,
                  key: const Key('vinyl_footer_dac_icon'),
                  color: bitPerfectActive
                      ? _kEmerald
                      : Colors.white.withAlpha(220),
                  size: 15.5,
                  glowColor: (bitPerfectActive && glowScale > 0.05)
                      ? _kEmerald
                      : null,
                  glowBlur: 6 * (0.45 + 0.55 * glowScale),
                ),
                const SizedBox(width: 6.5),
              ] else ...[
                if (isLosslessOrHiRes)
                  buildInlineOrAssetSvg(
                    'assets/icons/apple_lossless.svg',
                    size: 17,
                    colorFilter: ColorFilter.mode(
                      Colors.white.withAlpha(195),
                      BlendMode.srcIn,
                    ),
                  )
                else
                  VinylPlayerSvgIcon(
                    VinylPlayerGlyph.audioPulse,
                    color: Colors.white.withAlpha(192),
                    size: 14.5,
                  ),
                const SizedBox(width: 6),
              ],
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.bodySmall?.copyWith(
                    fontSize: 11.2,
                    fontWeight: isDirect ? FontWeight.w600 : FontWeight.w500,
                    letterSpacing: -0.1,
                    color: isDirect
                        ? Colors.white.withAlpha(bitPerfectActive ? 242 : 215)
                        : Colors.white.withAlpha(192),
                  ),
                ),
              ),
              if (isDirect) ...[
                Container(
                  width: 1,
                  height: 11,
                  margin: const EdgeInsets.symmetric(horizontal: 7),
                  color: bitPerfectActive
                      ? _kEmerald.withAlpha(60)
                      : Colors.white.withAlpha(30),
                ),
                Container(
                  key: const Key('vinyl_footer_dac_spec_badge'),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2.5,
                  ),
                  decoration: BoxDecoration(
                    color: accent.withAlpha(bitPerfectActive ? 26 : 15),
                    borderRadius: BorderRadius.circular(99),
                    border: Border.all(
                      color: accent.withAlpha(bitPerfectActive ? 92 : 34),
                      width: 0.7,
                    ),
                  ),
                  child: Text(
                    _formatDirectSpecTag(),
                    maxLines: 1,
                    style: SkiftTheme.mono(
                      color: bitPerfectActive
                          ? _kEmerald
                          : Colors.white.withAlpha(205),
                      size: 8.6,
                      weight: FontWeight.w800,
                      letterSpacing: 0.4,
                    ).copyWith(height: 1.0),
                  ),
                ),
              ],
              const SizedBox(width: 6),
              CustomPaint(
                size: const Size(5.5, 9),
                painter: _FooterChevronPainter(
                  color: isDirect && bitPerfectActive
                      ? _kEmerald.withAlpha(185)
                      : Colors.white.withAlpha(isDirect ? 125 : 92),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FooterChevronPainter extends CustomPainter {
  const _FooterChevronPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.35
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final path = Path()
      ..moveTo(0.8, 1.0)
      ..lineTo(size.width - 0.8, size.height * 0.5)
      ..lineTo(0.8, size.height - 1.0);
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _FooterChevronPainter oldDelegate) =>
      oldDelegate.color != color;
}

/// Machined horizontal 0%–200% fine-grain volume & Maximizer fader with
/// 11 engraved gain ticks, a prominent center 100% unity detent, neon normal
/// gain fill (`0%–100%`), warm studio-gold boost fill (`101%–200%`), and an
/// anodized metallic fader cap.
class _VolumeFaderPainter extends CustomPainter {
  const _VolumeFaderPainter({
    required this.volume,
    required this.isDragging,
    required this.neonAccent,
    required this.neonSoft,
    required this.boostAccent,
    required this.glowScale,
    this.isLockedFixed = false,
    this.isHardwareMode = false,
  });

  final double volume;
  final bool isDragging;
  final Color neonAccent;
  final Color neonSoft;
  final Color boostAccent;
  final double glowScale;
  final bool isLockedFixed;
  final bool isHardwareMode;

  @override
  void paint(Canvas canvas, Size size) {
    final cy = size.height * 0.5;
    const padX = 7.0;
    final usableW = math.max(1.0, size.width - padX * 2);
    final double norm = isLockedFixed ? 1.0 : volume.clamp(0.0, 1.0);
    final thumbX = padX + usableW * norm;
    final isMuted = !isLockedFixed && volume <= 0.005;

    // 11 precision gain ticks (0%..100%)
    const tickCount = 11;
    for (var i = 0; i < tickCount; i++) {
      final frac = i / (tickCount - 1);
      final tx = padX + usableW * frac;
      final isMajor = i == 0 || i == tickCount ~/ 2 || i == tickCount - 1;
      final isActiveTick = frac <= norm + 0.005 && !isMuted;
      final h = isMajor ? 5.2 : 3.0;
      canvas.drawLine(
        Offset(tx, cy - h),
        Offset(tx, cy + h),
        Paint()
          ..color = isActiveTick
              ? neonSoft.withAlpha((95 + 65 * glowScale).round())
              : Colors.white.withAlpha(isMajor ? 54 : 30)
          ..strokeWidth = isMajor ? 1.15 : 0.85
          ..strokeCap = StrokeCap.round,
      );
    }

    // Recessed dark fader track
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTRB(padX, cy - 1.7, padX + usableW, cy + 1.7),
        const Radius.circular(99),
      ),
      Paint()..color = Colors.white.withAlpha(34),
    );

    // Active gain bar (0% -> thumb up to 100%)
    if (thumbX > padX + 1.0) {
      if (glowScale > 0.05) {
        canvas.drawLine(
          Offset(padX, cy),
          Offset(thumbX, cy),
          Paint()
            ..color = neonAccent.withAlpha((50 * glowScale).round())
            ..strokeWidth = 6.0
            ..strokeCap = StrokeCap.round,
        );
      }
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTRB(padX, cy - 1.9, thumbX, cy + 1.9),
          const Radius.circular(99),
        ),
        Paint()
          ..shader = LinearGradient(
            colors: [neonAccent, neonSoft],
          ).createShader(Rect.fromLTRB(padX, cy - 2, thumbX, cy + 2)),
      );
    }

    // Machined metallic fader cap
    final capAccent = isMuted
        ? SkiftPalette.coralRed
        : (isLockedFixed || isHardwareMode ? neonAccent : neonSoft);
    final capW = isDragging ? 13.0 : 11.0;
    final capH = isDragging ? 15.0 : 13.0;
    final capRect = RRect.fromRectAndRadius(
      Rect.fromCenter(center: Offset(thumbX, cy), width: capW, height: capH),
      const Radius.circular(3.5),
    );
    if (!isMuted && glowScale > 0.05) {
      canvas.drawCircle(
        Offset(thumbX, cy),
        isDragging ? 11.0 : 8.5,
        Paint()
          ..shader = RadialGradient(
            colors: [
              neonAccent
                  .withAlpha(((isDragging ? 105 : 64) * glowScale).round()),
              Colors.transparent,
            ],
          ).createShader(
            Rect.fromCircle(center: Offset(thumbX, cy), radius: 11.0),
          ),
      );
    }
    canvas.drawRRect(
      capRect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Colors.white.withAlpha(135),
            const Color(0xFF282C38).withAlpha(175),
            Colors.white.withAlpha(55),
          ],
          stops: const [0.0, 0.55, 1.0],
        ).createShader(capRect.outerRect),
    );
    canvas.drawRRect(
      capRect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0
        ..color = Colors.white.withAlpha(185),
    );
    // Center luminous index notch on fader cap
    canvas.drawLine(
      Offset(thumbX, cy - capH * 0.28),
      Offset(thumbX, cy + capH * 0.28),
      Paint()
        ..color = capAccent
        ..strokeWidth = 1.4
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(covariant _VolumeFaderPainter oldDelegate) =>
      oldDelegate.volume != volume ||
      oldDelegate.isDragging != isDragging ||
      oldDelegate.isLockedFixed != isLockedFixed ||
      oldDelegate.isHardwareMode != isHardwareMode ||
      oldDelegate.neonAccent != neonAccent ||
      oldDelegate.neonSoft != neonSoft ||
      oldDelegate.boostAccent != boostAccent ||
      oldDelegate.glowScale != glowScale;
}

/// Center 62px dark circular Play/Pause button with glowing pink-magenta neon ring.
class _VinylNeonRingPlayButton extends StatelessWidget {
  const _VinylNeonRingPlayButton({
    required this.isPlaying,
    required this.isBuffering,
    required this.neonAccent,
    required this.neonSoft,
    required this.size,
    required this.onTap,
    this.isMinimal = false,
    this.glowScale = 1.0,
    super.key,
  });

  final bool isPlaying;
  final bool isBuffering;
  final Color neonAccent;
  final Color neonSoft;
  final double size;
  final VoidCallback onTap;
  final bool isMinimal;
  final double glowScale;

  @override
  Widget build(BuildContext context) {
    if (context.tokens.isMinxM3e) {
      return MinxM3eExpressivePlayButton(
        isPlaying: isPlaying,
        isBuffering: isBuffering,
        width: size * 1.16,
        height: size,
        iconSize: 31,
        fillColor: isMinimal ? Colors.white : neonAccent,
        iconColor: isMinimal ? const Color(0xFF101014) : Colors.white,
        borderColor: neonSoft.withAlpha((125 + 60 * glowScale).round()),
        forceDark: true,
        onTap: onTap,
      );
    }
    return Semantics(
      button: true,
      label: isPlaying ? 'Pause' : 'Play',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: isMinimal
                  ? const [
                      Color(0xD81B1B20),
                      Color(0xE80B0B0E),
                    ]
                  : const [
                      Color(0xD8211528),
                      Color(0xE8100C15),
                    ],
            ),
            border: Border.all(
              color: neonSoft.withAlpha((155 + 80 * glowScale).round()),
              width: 1.8,
            ),
            boxShadow: [
              BoxShadow(
                color: neonAccent.withAlpha(
                  ((isMinimal ? 64 : 118) * glowScale).round(),
                ),
                blurRadius: 18 * (0.45 + 0.55 * glowScale),
                spreadRadius: glowScale,
              ),
              BoxShadow(
                color: Colors.black.withAlpha(155),
                blurRadius: 12,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Center(
            child: isBuffering
                ? SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.2,
                      color: neonSoft,
                    ),
                  )
                : VinylPlayerSvgIcon(
                    isPlaying
                        ? VinylPlayerGlyph.pause
                        : VinylPlayerGlyph.play,
                    size: 28,
                    color: Colors.white,
                    glowColor: neonAccent.withAlpha(
                      ((isMinimal ? 44 : 92) * glowScale).round(),
                    ),
                    glowBlur: 10 * glowScale,
                  ),
          ),
        ),
      ),
    );
  }
}

/// Pill-free 3-slot bottom navigation bar with bespoke Skift Vinyl Atelier SVGs:
/// Synced Lyrics | Reference Audiophile Headphones (Sound FX) | Up Next Queue
class _VinylBottomNavBar extends ConsumerWidget {
  const _VinylBottomNavBar({
    required this.track,
    required this.fxActive,
    required this.neonAccent,
    required this.neonSoft,
    this.glowScale = 1.0,
    required this.onOpenLyrics,
    required this.onOpenFx,
    required this.onOpenQueue,
    this.height = 44,
    super.key,
  });

  final MediaTrack track;
  final bool fxActive;
  final Color neonAccent;
  final Color neonSoft;
  final double glowScale;
  final VoidCallback onOpenLyrics;
  final VoidCallback onOpenFx;
  final VoidCallback onOpenQueue;
  final double height;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lyricsDoc = ref.watch(activeTrackLyricsProvider(track)).valueOrNull;
    final hasSynced = lyricsDoc != null && lyricsDoc.syncedLines.isNotEmpty;
    final isExternalOutput = ref.watch(
      audioOutputProvider.select((o) => o.isExternalActive),
    );

    return SizedBox(
      height: height,
      child: Row(
        children: [
          // 1. Lyrics SVG
          Expanded(
            child: Semantics(
              button: true,
              label: 'Lyrics',
              child: GestureDetector(
                key: const Key('now_playing_lyrics_button'),
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  HapticFeedback.selectionClick();
                  onOpenLyrics();
                },
                child: Center(
                  child: VinylPlayerSvgIcon(
                    VinylPlayerGlyph.lyrics,
                    size: 24,
                    color: hasSynced
                        ? Colors.white
                        : Colors.white.withAlpha(218),
                  ),
                ),
              ),
            ),
          ),
          // 2. Audiophile Headphones / Sound FX Studio SVG
          Expanded(
            child: Semantics(
              button: true,
              label: 'Sound Studio FX',
              child: GestureDetector(
                key: const Key('now_playing_fx_button'),
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  HapticFeedback.selectionClick();
                  onOpenFx();
                },
                child: Center(
                  child: VinylPlayerSvgIcon(
                    VinylPlayerGlyph.soundFx,
                    size: 24,
                    color: fxActive
                        ? neonSoft
                        : Colors.white.withAlpha(228),
                    glowColor: fxActive
                        ? neonAccent.withAlpha((118 * glowScale).round())
                        : null,
                    glowBlur: fxActive ? 14 * glowScale : 0,
                  ),
                ),
              ),
            ),
          ),
          // 3. Audio Output Device Switcher SVG
          Expanded(
            child: Semantics(
              button: true,
              label: 'Audio output',
              child: GestureDetector(
                key: const Key('now_playing_audio_output_button'),
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  HapticFeedback.selectionClick();
                  ConnectDeviceSheet.show(context);
                },
                child: Center(
                  child: context.tokens.isMinxM3e
                      ? Icon(
                          isExternalOutput
                              ? Icons.cast_connected_rounded
                              : Icons.cast_rounded,
                          size: 23,
                          color: isExternalOutput
                              ? (context.tokens.isMinimal
                                  ? context.tokens
                                      .resolvedMinimalAudioOutputColor(
                                      Brightness.dark,
                                    )
                                  : neonSoft)
                              : Colors.white.withAlpha(228),
                        )
                      : TyfsIcon(
                          TyfsIconGlyph.cast,
                          size: 22.5,
                          color: isExternalOutput
                              ? (context.tokens.isMinimal
                                  ? context.tokens
                                      .resolvedMinimalAudioOutputColor(
                                      Brightness.dark,
                                    )
                                  : neonSoft)
                              : Colors.white.withAlpha(228),
                        ),
                ),
              ),
            ),
          ),
          // 4. Up Next Queue SVG
          Expanded(
            child: Semantics(
              button: true,
              label: 'Up Next queue',
              child: GestureDetector(
                key: const Key('now_playing_queue_button'),
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  HapticFeedback.selectionClick();
                  onOpenQueue();
                },
                child: Center(
                  child: VinylPlayerSvgIcon(
                    VinylPlayerGlyph.queue,
                    size: 24,
                    color: Colors.white.withAlpha(228),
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
