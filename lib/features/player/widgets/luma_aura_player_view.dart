import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:google_fonts/google_fonts.dart';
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
import '../../../shared/widgets/jigg_icon.dart';
import '../../../shared/widgets/marquee_text.dart';
import '../../../shared/widgets/minx_m3e_player_kit.dart';
import '../../../shared/widgets/track_artwork.dart';
import '../../../shared/widgets/tyfs_icons.dart';
import '../../visualizer/ncs_visualizer_state.dart';
import '../../visualizer/widgets/now_playing_ncs_stage.dart';
import 'connect_device_sheet.dart';
import 'player_wave_math.dart';
import 'signal_path_sheet.dart';
import 'video_stage.dart';
import '../player_visibility.dart';
import 'vinyl_player_svg_icons.dart';

double _resolveLumaGlowScale({required bool reduceGlow}) =>
    reduceGlow ? 0.25 : 1.0;

double _snapLumaFineVolume(double raw) {
  final clamped = raw.clamp(0.0, 1.0).toDouble();
  return (clamped * 100.0).round() / 100.0;
}

bool _hasDisplayableLumaLyrics(
  LyricsDocument? doc, {
  bool isLive = false,
}) {
  if (isLive || doc == null || !doc.found || doc.instrumental) {
    return false;
  }
  return doc.hasSynced;
}

({int index, LyricLine line})? _resolveActiveLumaLyricLine({
  required LyricsDocument? doc,
  required Duration position,
  required bool isPlaying,
  int offsetMs = 0,
  bool isLive = false,
}) {
  if (!_hasDisplayableLumaLyrics(doc, isLive: isLive)) return null;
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

({String primary, String trailing}) _resolveLumaLyricSegments({
  required LyricLine line,
  required int effectiveMs,
}) {
  if (line.hasWords) {
    final words = line.words;
    final hasEmbeddedSpacing =
        words.any((w) => w.text.startsWith(' ') || w.text.endsWith(' '));
    final primaryBuf = StringBuffer();
    final trailingBuf = StringBuffer();
    for (int i = 0; i < words.length; i++) {
      final w = words[i];
      final piece = (!hasEmbeddedSpacing && i > 0) ? ' ${w.text}' : w.text;
      if (effectiveMs >= w.start.inMilliseconds) {
        primaryBuf.write(piece);
      } else {
        trailingBuf.write(piece);
      }
    }
    final primary = primaryBuf.toString();
    final trailing = trailingBuf.toString();
    if (primary.isNotEmpty || trailing.isNotEmpty) {
      return (primary: primary, trailing: trailing);
    }
  }
  return (primary: line.text.trim(), trailing: '');
}

/// Signature Behance Luma color tokens (`#243100`, `#DBEF90`, `#000000`,
/// `#F5F5F8`, `#FFFFFF`) paired with Skift's hardware emerald accent.
abstract final class LumaPalette {
  static const Color obsidian = Color(0xFF000000);
  static const Color obsidianGlass = Color(0xFF0C0F08);
  static const Color mossShadow = Color(0xFF243100);
  static const Color oliveMid = Color(0xFF84A02F);
  static const Color lumaLime = Color(0xFFDBEF90);
  static const Color mistLight = Color(0xFFF5F5F8);
  static const Color pureWhite = Color(0xFFFFFFFF);
  static const Color blushDot = Color(0xFFF48FB1);
  static const Color lilacDot = Color(0xFFC5A3FF);
  static const Color bitPerfectEmerald = Color(0xFF4ADE80);
  static const Color maximizerAmber = Color(0xFFFBBF24);
}

class _ResolvedLumaColors {
  const _ResolvedLumaColors({
    required this.dark,
    required this.mid,
    required this.bright,
    required this.soft,
  });

  final Color dark;
  final Color mid;
  final Color bright;
  final Color soft;
}

TextStyle _lumaText({
  double fontSize = 14,
  FontWeight fontWeight = FontWeight.w400,
  Color color = Colors.white,
  double? letterSpacing,
  double? height,
}) {
  return GoogleFonts.urbanist(
    fontSize: fontSize,
    fontWeight: fontWeight,
    color: color,
    letterSpacing: letterSpacing,
    height: height,
  );
}

TextStyle _lumaMono({
  double fontSize = 11,
  FontWeight fontWeight = FontWeight.w500,
  Color color = Colors.white,
  double? letterSpacing,
  double? height,
}) {
  return GoogleFonts.jetBrainsMono(
    fontSize: fontSize,
    fontWeight: fontWeight,
    color: color,
    letterSpacing: letterSpacing,
    height: height,
    fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
  );
}

/// Full-screen Luma Aura music player appearance:
/// - OLED obsidian canvas with subtle dot-grid and GPU-cached drifting backlit
///   aura field (`#243100 -> #DBEF90` default, or adaptive cover-art tint)
/// - Optional Daylight Split polarity (`#F5F5F8` upper stage + curved `#000000`
///   pull-up obsidian deck)
/// - Sculpted backlit organic aura silhouettes (`Lotus`, `Wave`, `Prism`, `Auto`)
///   housing an interactive translucent spinning vinyl platter with full Vinyl
///   Deck physics (5.0s/rev scratch-to-seek, 5 RPM presets, spin lock, Full-Fit
///   Cover toggle, tap play/pause, double-tap favorite burst) and a minimalist
///   optical needle tonearm
/// - Real word/line-synced kinetic flash lyrics along the lower aura edge
/// - Live dot-matrix acoustic equalizer + Dot-Matrix Capsule Scrubber with a
///   floating frosted magnifier lens pill
/// - 0-200% fine-grain volume & maximizer fader with 100% unity detent, mute,
///   UAC 2.0 DAC volume routing, FIXED 100% bit-perfect lock, and dedicated
///   Bit-Perfect / Signal Path hardware pills + dynamic telemetry & output badge
/// - Right-edge frosted quick-action micro-rail + responsive Landscape split
///   layout featuring a live staggered `01..04` queue timeline rail and
///   semi-circular radial telemetry gauge
class LumaAuraPlayerView extends ConsumerStatefulWidget {
  const LumaAuraPlayerView({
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
    required this.onDismiss,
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
  final VoidCallback onDismiss;
  final void Function({bool showBurst}) onToggleFavorite;
  final VoidCallback onOpenAppearancePicker;
  final VoidCallback onOpenMore;
  final VoidCallback onOpenLyrics;
  final VoidCallback onOpenFx;
  final VoidCallback onOpenQueue;
  final VoidCallback onOpenVisualizerSettings;
  final VoidCallback? onOpenArtist;

  @override
  ConsumerState<LumaAuraPlayerView> createState() => _LumaAuraPlayerViewState();
}

class _LumaAuraPlayerViewState extends ConsumerState<LumaAuraPlayerView>
    with TickerProviderStateMixin, WidgetsBindingObserver {
  static const double _secondsPerScratchRevolution = 5.0;

  late final Ticker _spinTicker;
  late final AnimationController _tonearmController;
  late final AnimationController _vizPulseController;
  late final AnimationController _auraDriftController;

  final _discAnchor = DiscPlaybackAnchor();
  final ValueNotifier<double> _discAngleNotifier = ValueNotifier<double>(0.0);
  final ValueNotifier<double> _throttledDriftNotifier =
      ValueNotifier<double>(0.0);
  final ValueNotifier<double> _throttledVizNotifier =
      ValueNotifier<double>(0.0);
  late final Animation<double> _throttledVizAnimation =
      Animation<double>.fromValueListenable(_throttledVizNotifier);
  int _lastDriftEmitUs = 0;
  int _lastVizEmitUs = 0;
  int _lastSpinEmitUs = 0;
  bool _cachedSpinEnabled = true;
  bool _cachedReduceMotion = false;
  bool _cachedAtmosphereFx = true;
  VinylDeckSpeed _cachedDeckSpeed = VinylDeckSpeed.drift;
  bool _isAppForeground = true;
  bool _hasWindowFocus = true;

  bool get _canAnimate => _isAppForeground && _hasWindowFocus;

  Duration _lastTickElapsed = Duration.zero;
  double _angularVelocity = 0.0;
  bool _isScratching = false;
  double _lastTouchAngle = 0.0;
  double _accumulatedScratchRadians = 0.0;
  Duration _scratchStartPosition = Duration.zero;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final life = WidgetsBinding.instance.lifecycleState;
    _isAppForeground = life == null || life == AppLifecycleState.resumed;
    _hasWindowFocus = AppWindowFocus.instance.hasFocus;
    AppWindowFocus.instance.hasFocusListenable
        .addListener(_onWindowFocusChanged);
    _spinTicker = createTicker(_onSpinTick);
    _tonearmController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 520),
      value: widget.playback.isPlaying ? 1.0 : 0.0,
    );
    _vizPulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
    )..addListener(_onVizPulseTick);
    _auraDriftController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 26),
    )..addListener(_onAuraDriftTick);

    final initialSettings = ref.read(appSettingsProvider);
    _cachedAtmosphereFx = initialSettings.vinylDeckAtmosphereFx;
    if (_canAnimate) {
      if (widget.playback.isPlaying) {
        _vizPulseController.repeat();
      }
      if (initialSettings.vinylDeckAtmosphereFx &&
          !initialSettings.reduceMotion) {
        _auraDriftController.repeat();
      }
    }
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
    );
  }

  @override
  void didUpdateWidget(covariant LumaAuraPlayerView oldWidget) {
    super.didUpdateWidget(oldWidget);
    final playing = widget.playback.isPlaying;
    if (playing != oldWidget.playback.isPlaying) {
      if (playing) {
        _tonearmController.forward();
      } else {
        _tonearmController.reverse();
      }
    }
  }

  void _onAuraDriftTick() {
    // 26-second slow ambient drift needs ~20fps max; saves ~83% of drift repaints on 120Hz displays.
    final nowUs = DateTime.now().microsecondsSinceEpoch;
    if (nowUs - _lastDriftEmitUs < 50000) return;
    _lastDriftEmitUs = nowUs;
    _throttledDriftNotifier.value = _auraDriftController.value;
  }

  void _onVizPulseTick() {
    // Cap ambient dot-matrix pulse to ~30fps to prevent 120Hz thermal load.
    final nowUs = DateTime.now().microsecondsSinceEpoch;
    if (nowUs - _lastVizEmitUs < 33000) return;
    _lastVizEmitUs = nowUs;
    _throttledVizNotifier.value = _vizPulseController.value;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    AppWindowFocus.instance.hasFocusListenable
        .removeListener(_onWindowFocusChanged);
    _spinTicker.dispose();
    _tonearmController.dispose();
    _vizPulseController.removeListener(_onVizPulseTick);
    _vizPulseController.dispose();
    _auraDriftController.removeListener(_onAuraDriftTick);
    _auraDriftController.dispose();
    _discAngleNotifier.dispose();
    _throttledDriftNotifier.dispose();
    _throttledVizNotifier.dispose();
    super.dispose();
  }

  _ResolvedLumaColors _resolveColors() {
    if (widget.adaptiveColorEnabled && !widget.atmosphere.isDefault) {
      final hsl = HSLColor.fromColor(widget.atmosphere.glowColor);
      if (hsl.saturation >= 0.07) {
        final bright = HSLColor.fromAHSL(
          1.0,
          hsl.hue,
          (hsl.saturation * 1.15).clamp(0.58, 0.90),
          0.74,
        ).toColor();
        final mid = HSLColor.fromAHSL(
          1.0,
          hsl.hue,
          (hsl.saturation * 1.05).clamp(0.45, 0.80),
          0.44,
        ).toColor();
        final dark = HSLColor.fromAHSL(
          1.0,
          hsl.hue,
          (hsl.saturation * 0.95).clamp(0.42, 0.80),
          0.11,
        ).toColor();
        return _ResolvedLumaColors(
          dark: dark,
          mid: mid,
          bright: bright,
          soft: bright.withAlpha(64),
        );
      }
    }
    return _ResolvedLumaColors(
      dark: LumaPalette.mossShadow,
      mid: LumaPalette.oliveMid,
      bright: LumaPalette.lumaLime,
      soft: LumaPalette.lumaLime.withAlpha(66),
    );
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
  ) {
    _cachedSpinEnabled = spinEnabled;
    _cachedReduceMotion = reduceMotion;
    _cachedDeckSpeed = deckSpeed;
    _cachedAtmosphereFx = atmosphereFxEnabled;
    final targetOmega = _targetMotorOmega(spinEnabled, reduceMotion, deckSpeed);
    final shouldRunSpin = _canAnimate &&
        !reduceMotion &&
        !widget.isVideoStageActive &&
        !widget.ncsVisualizer.enabled &&
        !_isScratching &&
        (targetOmega > 0.001 || _angularVelocity.abs() > 0.015);

    if (shouldRunSpin && !_spinTicker.isActive) {
      _lastTickElapsed = Duration.zero;
      _spinTicker.start();
    } else if (!shouldRunSpin && _spinTicker.isActive) {
      _spinTicker.stop();
      _lastTickElapsed = Duration.zero;
      if (!_isScratching && targetOmega == 0.0) {
        _angularVelocity = 0.0;
      }
    }

    final shouldPulseViz =
        _canAnimate && widget.playback.isPlaying && !reduceMotion;
    if (shouldPulseViz && !_vizPulseController.isAnimating) {
      _vizPulseController.repeat();
    } else if (!shouldPulseViz && _vizPulseController.isAnimating) {
      _vizPulseController.stop();
    }

    final shouldDrift = _canAnimate &&
        atmosphereFxEnabled &&
        !reduceMotion &&
        !widget.isVideoStageActive &&
        !widget.ncsVisualizer.enabled;
    if (shouldDrift && !_auraDriftController.isAnimating) {
      _auraDriftController.repeat();
    } else if (!shouldDrift && _auraDriftController.isAnimating) {
      _auraDriftController.stop();
    }
  }

  void _onSpinTick(Duration elapsed) {
    if (_lastTickElapsed == Duration.zero) {
      _lastTickElapsed = elapsed;
      return;
    }
    final dt = ((elapsed - _lastTickElapsed).inMicroseconds / 1e6)
        .clamp(0.0, 0.05);
    _lastTickElapsed = elapsed;
    if (dt <= 0 || _isScratching) return;

    final target = _targetMotorOmega(
      _cachedSpinEnabled,
      _cachedReduceMotion,
      _cachedDeckSpeed,
    );
    final damping = target > 0 ? 5.2 : 3.2;
    final blend = 1.0 - math.exp(-damping * dt);
    _angularVelocity += (target - _angularVelocity) * blend;

    if (target == 0.0 && _angularVelocity.abs() < 0.015) {
      _angularVelocity = 0.0;
      _spinTicker.stop();
      _lastTickElapsed = Duration.zero;
      return;
    }

    final nextAngle = (_discAngleNotifier.value + _angularVelocity * dt) %
        (2 * math.pi * 1000);
    // Cap GPU rotation commits to ~60fps on 90/120Hz displays to prevent thermal throttling.
    final nowUs = elapsed.inMicroseconds;
    if (nowUs - _lastSpinEmitUs < 16000) return;
    _lastSpinEmitUs = nowUs;
    _discAngleNotifier.value = nextAngle;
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

  void _handleScratchStart(Offset localPos, Offset discCenter) {
    if (widget.track.isLive || widget.playback.duration.inMilliseconds <= 0) {
      return;
    }
    _isScratching = true;
    _lastTouchAngle = math.atan2(
      localPos.dy - discCenter.dy,
      localPos.dx - discCenter.dx,
    );
    _accumulatedScratchRadians = 0.0;
    _scratchStartPosition = widget.controller.positionListenable.value;
    HapticFeedback.selectionClick();
  }

  void _handleScratchUpdate(Offset localPos, Offset discCenter) {
    if (!_isScratching) return;
    final currentAngle = math.atan2(
      localPos.dy - discCenter.dy,
      localPos.dx - discCenter.dx,
    );
    final delta = _unwrapAngleDelta(currentAngle, _lastTouchAngle);
    _lastTouchAngle = currentAngle;
    _accumulatedScratchRadians += delta;
    _discAngleNotifier.value =
        (_discAngleNotifier.value + delta) % (2 * math.pi * 1000);

    final totalMs = widget.playback.duration.inMilliseconds;
    if (totalMs <= 0) return;
    final deltaMs = ((_accumulatedScratchRadians / (2 * math.pi)) *
            _secondsPerScratchRevolution *
            1000.0)
        .round();
    final targetMs =
        (_scratchStartPosition.inMilliseconds + deltaMs).clamp(0, totalMs);
    unawaited(widget.controller.seek(Duration(milliseconds: targetMs)));
  }

  void _handleScratchEnd() {
    if (!_isScratching) return;
    _isScratching = false;
    final settings = ref.read(appSettingsProvider);
    _syncAnimations(
      settings.vinylDeckSpinEnabled,
      settings.reduceMotion,
      settings.vinylDeckSpeed,
      settings.vinylDeckAtmosphereFx,
    );
  }

  ({String tag, String label}) _buildContextPill({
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
    if (album.isNotEmpty &&
        album.toLowerCase() != t.title.trim().toLowerCase()) {
      return (tag: 'ALBUM', label: album);
    }
    if (queue.length > 1 && idx >= 0) {
      return (tag: 'QUEUE', label: 'Track ${idx + 1} of ${queue.length}');
    }
    return (
      tag: 'LUMA',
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

  @override
  Widget build(BuildContext context) {
    final cfg = ref.watch(
      appSettingsProvider.select(
        (s) => (
          spinEnabled: s.vinylDeckSpinEnabled,
          fullCover: s.vinylDeckFullCover,
          atmosphereFx: s.vinylDeckAtmosphereFx,
          flashingLyrics: s.vinylDeckFlashingLyrics,
          reduceGlow: s.vinylDeckReduceGlow,
          deckSpeed: s.vinylDeckSpeed,
          auraShape: s.lumaAuraShape,
          polarity: s.lumaAuraPolarity,
          vinylOnly: s.lumaVinylOnly,
          showFormatBadges: s.miscShowAudioFormatBadges,
          reduceMotion: s.reduceMotion,
        ),
      ),
    );

    final glowScale = _resolveLumaGlowScale(reduceGlow: cfg.reduceGlow);
    final colors = _resolveColors();
    final isDaylight = cfg.polarity == LumaAuraPolarity.daylightSplit;
    final resolvedShape = cfg.auraShape.resolveForSeed(
      '${widget.track.id}:${widget.track.title}',
    );

    final playerVolume = ref.watch(
      audioControllerProvider.select((s) => s.playerVolume),
    );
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

    final lyricsDoc =
        ref.watch(activeTrackLyricsProvider(widget.track)).valueOrNull;
    final lyricsOffsetMs = ref.watch(
      lyricsOffsetMapProvider.select((m) => m[widget.track.id] ?? 0),
    );
    final hasFlashLyrics = cfg.flashingLyrics &&
        _hasDisplayableLumaLyrics(lyricsDoc, isLive: widget.track.isLive);

    final resumedAngle = _discAnchor.update(
      visible: TickerMode.valuesOf(context).enabled,
      trackId: widget.track.id,
      position: widget.controller.positionListenable.value,
      angle: _discAngleNotifier.value,
      radiansPerSecond: cfg.spinEnabled && !cfg.reduceMotion
          ? 2 * math.pi * cfg.deckSpeed.revolutionsPerSecond
          : 0.0,
    );
    if (resumedAngle != null) {
      _discAngleNotifier.value = resumedAngle;
      _lastTickElapsed = Duration.zero;
      _angularVelocity = _targetMotorOmega(
        cfg.spinEnabled, cfg.reduceMotion, cfg.deckSpeed,
      );
    }

    _syncAnimations(
      cfg.spinEnabled,
      cfg.reduceMotion,
      cfg.deckSpeed,
      cfg.atmosphereFx,
    );

    final contextPill = _buildContextPill(
      deckSpeed: cfg.deckSpeed,
      spinEnabled: cfg.spinEnabled,
    );
    final hasStageOverlay =
        widget.isVideoStageActive || widget.ncsVisualizer.enabled;

    return LayoutBuilder(
      key: const Key('luma_aura_player_root'),
      builder: (context, constraints) {
        final mediaPad = MediaQuery.paddingOf(context);
        final fullW = constraints.maxWidth;
        final fullH = constraints.maxHeight;
        final isSplitLayout = fullW > fullH || fullW >= 640;
        final showQueueRail = isSplitLayout && fullW >= 800 && fullH >= 430;
        final isShortLandscape = isSplitLayout && fullH < 450;
        final isCompactPortrait = !isSplitLayout && fullH < 730;
        final isTinyPortrait = !isSplitLayout && fullH < 665;

        Widget buildStreamTelemetryRow() {
          final bitPerfectActive = audioTelemetry.isBitPerfectActive;
          final dotColor =
              bitPerfectActive ? LumaPalette.bitPerfectEmerald : colors.bright;
          return Center(
            child: GestureDetector(
              key: const Key('luma_stream_telemetry_row'),
              behavior: HitTestBehavior.opaque,
              onTap: () {
                HapticFeedback.selectionClick();
                SignalPathSheet.show(context);
              },
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 3.5,
                ),
                decoration: BoxDecoration(
                  color: Colors.white.withAlpha(11),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: bitPerfectActive
                        ? LumaPalette.bitPerfectEmerald.withAlpha(90)
                        : Colors.white.withAlpha(20),
                    width: 0.9,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (bitPerfectActive)
                      VinylPlayerSvgIcon(
                        VinylPlayerGlyph.bitPerfect,
                        size: 13.5,
                        color: dotColor,
                        glowColor: glowScale > 0.1 ? dotColor : null,
                        glowBlur: 5 * glowScale,
                      )
                    else if (_isLosslessOrHiRes())
                      SvgPicture.asset(
                        'assets/icons/apple_lossless.svg',
                        key: const Key('luma_apple_lossless_logo'),
                        width: 17,
                        height: 12,
                        colorFilter: ColorFilter.mode(
                          dotColor,
                          BlendMode.srcIn,
                        ),
                      )
                    else
                      VinylPlayerSvgIcon(
                        VinylPlayerGlyph.audioPulse,
                        size: 13,
                        color: dotColor,
                      ),
                    const SizedBox(width: 7),
                    Flexible(
                      child: Text(
                        _buildStreamTelemetryLine(audioTelemetry),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: _lumaMono(
                          fontSize: 10.2,
                          fontWeight: FontWeight.w500,
                          color: bitPerfectActive
                              ? LumaPalette.bitPerfectEmerald
                              : Colors.white.withAlpha(196),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        }

        Widget buildFooterBadge() {
          final bitPerfectActive = audioTelemetry.isBitPerfectActive;
          final isLossless = _isLosslessOrHiRes();
          final badgeColor = bitPerfectActive
              ? LumaPalette.bitPerfectEmerald
              : (isLossless
                  ? colors.bright
                  : Colors.white.withAlpha(160));
          return Center(
            child: GestureDetector(
              key: const Key('luma_hires_footer_badge'),
              behavior: HitTestBehavior.opaque,
              onTap: () {
                HapticFeedback.selectionClick();
                SignalPathSheet.show(context);
              },
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (audioTelemetry.isDirectOutput)
                      VinylPlayerSvgIcon(
                        VinylPlayerGlyph.usbDac,
                        size: 12.5,
                        color: badgeColor,
                      )
                    else if (isLossless)
                      SvgPicture.asset(
                        'assets/icons/apple_lossless.svg',
                        width: 16,
                        height: 11,
                        colorFilter: ColorFilter.mode(
                          badgeColor,
                          BlendMode.srcIn,
                        ),
                      )
                    else
                      VinylPlayerSvgIcon(
                        VinylPlayerGlyph.audioPulse,
                        size: 12.5,
                        color: badgeColor,
                      ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        formatOutputPathLabel(audioTelemetry).toUpperCase(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: _lumaMono(
                          fontSize: 9.5,
                          fontWeight: FontWeight.w600,
                          letterSpacing: 1.0,
                          color: Colors.white.withAlpha(168),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        }

        Widget buildTransportRow({required bool compact}) {
          final playSize = compact ? 50.0 : 58.0;
          final skipSize = compact ? 38.0 : 44.0;
          final repeatMode = widget.playback.repeatMode;
          final repeatActive = repeatMode != PlaybackRepeatMode.off;

          return Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _LumaTransportCircleButton(
                key: const Key('now_playing_shuffle_button'),
                size: compact ? 34 : 38,
                filled: false,
                active: widget.playback.isShuffled,
                accent: colors.bright,
                glowScale: glowScale,
                semanticLabel:
                    widget.playback.isShuffled ? 'Shuffle on' : 'Shuffle off',
                onTap: () {
                  HapticFeedback.selectionClick();
                  widget.controller.toggleShuffle();
                },
                child: VinylPlayerSvgIcon(
                  VinylPlayerGlyph.shuffle,
                  size: compact ? 18 : 19,
                  color: widget.playback.isShuffled
                      ? colors.bright
                      : Colors.white.withAlpha(155),
                ),
              ),
              _LumaTransportCircleButton(
                key: const Key('now_playing_prev_button'),
                size: skipSize,
                filled: true,
                active: false,
                accent: colors.bright,
                glowScale: glowScale,
                semanticLabel: 'Previous track',
                onTap: () {
                  HapticFeedback.selectionClick();
                  unawaited(widget.controller.skipPrevious());
                },
                child: VinylPlayerSvgIcon(
                  VinylPlayerGlyph.skipPrevious,
                  size: compact ? 19 : 21,
                  color: Colors.white.withAlpha(235),
                ),
              ),
              _LumaHeroPlayButton(
                key: const Key('now_playing_play_pause'),
                size: playSize,
                isPlaying: widget.playback.isPlaying,
                isBuffering: widget.playback.isBuffering,
                accent: colors.bright,
                dark: colors.dark,
                glowScale: glowScale,
                onTap: () {
                  HapticFeedback.mediumImpact();
                  unawaited(widget.controller.togglePlayPause());
                },
              ),
              _LumaTransportCircleButton(
                key: const Key('now_playing_next_button'),
                size: skipSize,
                filled: true,
                active: false,
                accent: colors.bright,
                glowScale: glowScale,
                semanticLabel: 'Next track',
                onTap: () {
                  HapticFeedback.selectionClick();
                  unawaited(widget.controller.skipNext());
                },
                child: VinylPlayerSvgIcon(
                  VinylPlayerGlyph.skipNext,
                  size: compact ? 19 : 21,
                  color: Colors.white.withAlpha(235),
                ),
              ),
              _LumaTransportCircleButton(
                key: const Key('now_playing_repeat_button'),
                size: compact ? 34 : 38,
                filled: false,
                active: repeatActive,
                accent: colors.bright,
                glowScale: glowScale,
                badgeText: switch (repeatMode) {
                  PlaybackRepeatMode.off => null,
                  PlaybackRepeatMode.all => 'ALL',
                  PlaybackRepeatMode.one => '1',
                },
                semanticLabel: switch (repeatMode) {
                  PlaybackRepeatMode.off => 'Repeat off',
                  PlaybackRepeatMode.all => 'Repeat all',
                  PlaybackRepeatMode.one => 'Repeat one',
                },
                onTap: () {
                  HapticFeedback.selectionClick();
                  widget.controller.cycleRepeatMode();
                },
                child: VinylPlayerSvgIcon(
                  repeatMode == PlaybackRepeatMode.one
                      ? VinylPlayerGlyph.repeatOne
                      : VinylPlayerGlyph.repeat,
                  size: compact ? 18 : 19,
                  color: repeatActive
                      ? colors.bright
                      : Colors.white.withAlpha(155),
                ),
              ),
            ],
          );
        }

        Widget buildConsoleStrip({required bool compact}) {
          return _LumaHardwareConsoleStrip(
            key: const Key('luma_turntable_console_strip'),
            volume: playerVolume,
            telemetry: audioTelemetry,
            accent: colors.bright,
            softAccent: colors.soft,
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
          );
        }

        Widget buildBottomDock({required bool compact}) {
          return _LumaBottomCapsuleDock(
            key: const Key('luma_bottom_dock'),
            accent: colors.bright,
            compact: compact,
            onOpenLyrics: widget.onOpenLyrics,
            onOpenFx: widget.onOpenFx,
            onOpenQueue: widget.onOpenQueue,
          );
        }

        Widget buildTitleArtistBlock({
          required bool compact,
          required bool showInlineEq,
        }) {
          return GestureDetector(
              behavior: HitTestBehavior.translucent,
              onHorizontalDragEnd: (details) {
                final vx = details.primaryVelocity ?? 0.0;
                if (vx < -260) {
                  HapticFeedback.selectionClick();
                  unawaited(widget.controller.skipNext());
                } else if (vx > 260) {
                  HapticFeedback.selectionClick();
                  unawaited(widget.controller.skipPrevious());
                }
              },
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        MarqueeText(
                          context.musicTitle(widget.track.title),
                          key: const Key('now_playing_track_title'),
                          style: _lumaText(
                            fontSize: compact ? 19.5 : 23.0,
                            fontWeight: FontWeight.w500,
                            letterSpacing: -0.25,
                            height: 1.12,
                            color: Colors.white,
                          ),
                        ),
                        const SizedBox(height: 2.5),
                        GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: widget.onOpenArtist,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Flexible(
                                child: MarqueeText(
                                  context.musicArtist(widget.track.artist),
                                  key: const Key('now_playing_track_artist'),
                                  velocityPxPerSec: 32.0,
                                  style: _lumaText(
                                    fontSize: compact ? 12.5 : 13.5,
                                    fontWeight: FontWeight.w400,
                                    color: Colors.white.withAlpha(164),
                                  ),
                                ),
                              ),
                              if (widget.onOpenArtist != null) ...[
                                const SizedBox(width: 4),
                                Icon(
                                  Icons.chevron_right_rounded,
                                  size: compact ? 13 : 14.5,
                                  color: Colors.white.withAlpha(145),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (showInlineEq) ...[
                    const SizedBox(width: 10),
                    SizedBox(
                      key: const Key('luma_sonic_visualizer'),
                      width: 52,
                      height: 20,
                      child: RepaintBoundary(
                        child: CustomPaint(
                          painter: _LumaDotMatrixEqualizerPainter(
                            pulse: _throttledVizAnimation,
                            isPlaying: widget.playback.isPlaying,
                            accent: colors.bright,
                            columns: 10,
                          ),
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(width: 10),
                  _LumaIconCircleButton(
                    key: const Key('luma_sidebar_favorite_button'),
                    lightSurface: false,
                    semanticLabel: widget.isFav
                        ? 'Remove from favorites'
                        : 'Add to favorites',
                    onTap: () => widget.onToggleFavorite(),
                    child: SuperHeartJigg(
                      isLiked: widget.isFav,
                      burstColor: colors.bright,
                      burstRadius: 21,
                      child: VinylPlayerSvgIcon(
                        widget.isFav
                            ? VinylPlayerGlyph.heartFilled
                            : VinylPlayerGlyph.heartOutline,
                        size: 16.5,
                        color: widget.isFav
                            ? colors.bright
                            : Colors.white.withAlpha(206),
                        animateOnTap: false,
                      ),
                    ),
                  ),
                ],
              ),
          );
        }

        Widget buildStageOverlayBox({
          required double maxW,
          required double maxH,
        }) {
          return Center(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(28),
              child: widget.isVideoStageActive
                  ? NowPlayingVideoStage(
                      key: ValueKey<String>(
                        'luma_video_stage_${widget.track.id}',
                      ),
                      track: widget.track,
                      maxWidth: maxW,
                      maxHeight: maxH,
                      accent: colors.bright,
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
                      key: const ValueKey<String>('luma_ncs_stage'),
                      track: widget.track,
                      maxWidth: maxW,
                      maxHeight: maxH,
                      onOpenSettings: widget.onOpenVisualizerSettings,
                    ),
            ),
          );
        }

        Widget buildPlatterWidget(double stageSize) {
          return _LumaAuraPlatterStage(
            key: const Key('luma_aura_platter_stage'),
            size: stageSize,
            track: widget.track,
            shape: resolvedShape,
            colors: colors,
            isDaylight: isDaylight,
            vinylOnly: cfg.vinylOnly,
            isPlaying: widget.playback.isPlaying,
            spinEnabled: cfg.spinEnabled,
            fullCover: cfg.fullCover,
            deckSpeed: cfg.deckSpeed,
            glowScale: glowScale,
            atmosphereFx: cfg.atmosphereFx && !cfg.reduceMotion,
            discAngleNotifier: _discAngleNotifier,
            tonearmAnimation: _tonearmController,
            driftNotifier: _throttledDriftNotifier,
            showDoubleTapHeart: widget.showDoubleTapHeart,
            onTapTogglePlay: () {
              HapticFeedback.selectionClick();
              unawaited(widget.controller.togglePlayPause());
            },
            onDoubleTapFavorite: () => widget.onToggleFavorite(showBurst: true),
            onScratchStart: _handleScratchStart,
            onScratchUpdate: _handleScratchUpdate,
            onScratchEnd: _handleScratchEnd,
            onCycleSpeed: () {
              HapticFeedback.selectionClick();
              unawaited(
                ref
                    .read(appSettingsProvider.notifier)
                    .setVinylDeckSpeed(cfg.deckSpeed.next),
              );
            },
            onCycleShape: () {
              HapticFeedback.selectionClick();
              unawaited(
                ref
                    .read(appSettingsProvider.notifier)
                    .setLumaAuraShape(cfg.auraShape.next),
              );
            },
            onToggleSpin: () {
              HapticFeedback.selectionClick();
              unawaited(
                ref
                    .read(appSettingsProvider.notifier)
                    .setVinylDeckSpinEnabled(!cfg.spinEnabled),
              );
            },
          );
        }

        Widget buildFlashLyricsStrip() {
          if (!hasFlashLyrics) return const SizedBox.shrink();
          return Padding(
            padding: const EdgeInsets.only(bottom: 5),
            child: _LumaFlashLyricsBanner(
              key: const Key('luma_lyrics_preview_row'),
              lyricsDoc: lyricsDoc,
              offsetMs: lyricsOffsetMs,
              isPlaying: widget.playback.isPlaying,
              isLive: widget.track.isLive,
              positionListenable: PlayerVisibility.positionOf(
                context,
                widget.controller.positionListenable,
              ),
              accent: colors.bright,
              onTap: widget.onOpenLyrics,
            ),
          );
        }

        // ---- LANDSCAPE / WIDE SPLIT LAYOUT (BEHANCE SLIDE 5) ----
        if (isSplitLayout) {
          final leftFlex = showQueueRail ? 43 : 47;
          final centerFlex = showQueueRail ? 36 : 53;
          const rightFlex = 21;

          final usableH =
              (fullH - mediaPad.top - mediaPad.bottom).clamp(260.0, 960.0);
          final leftPaneW = fullW * (leftFlex / 100.0);
          final stageSize = math
              .min(
                leftPaneW - (isShortLandscape ? 32 : 44),
                usableH - (isShortLandscape ? 88 : 158),
              )
              .clamp(150.0, 310.0);

          return Stack(
            fit: StackFit.expand,
            children: [
              // 0. GPU-cached Luma atmospheric backdrop
              _LumaAmbientBackdrop(
                key: const Key('luma_ambient_backdrop'),
                colors: colors,
                atmosphere: widget.atmosphere,
                isDaylight: isDaylight,
                glowScale: glowScale,
                atmosphereFx: cfg.atmosphereFx && !cfg.reduceMotion,
                driftNotifier: _throttledDriftNotifier,
                glowAlignment: const Alignment(-0.48, -0.10),
              ),
              SafeArea(
                key: const Key('luma_aura_split_layout'),
                top: false,
                bottom: false,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Left Stage Pane: Aura Platter + Slide 5/8 Telemetry Bento Card
                    Expanded(
                      flex: leftFlex,
                      child: Container(
                        color: Colors.transparent,
                        padding: EdgeInsets.fromLTRB(
                          16,
                          mediaPad.top + (isShortLandscape ? 8 : 14),
                          14,
                          mediaPad.bottom + (isShortLandscape ? 8 : 14),
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            // Top-left back + brand pill
                            Row(
                              children: [
                                _LumaIconCircleButton(
                                  key: const Key('luma_dismiss_button'),
                                  lightSurface: false,
                                  semanticLabel: 'Close player',
                                  onTap: widget.onDismiss,
                                  child: Icon(
                                    Icons.keyboard_arrow_down_rounded,
                                    size: 19,
                                    color: Colors.white.withAlpha(224),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  'Luma Aura',
                                  style: _lumaText(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w500,
                                    color: Colors.white.withAlpha(212),
                                  ),
                                ),
                                const Spacer(),
                                _LumaIconCircleButton(
                                  key: const Key('luma_polarity_toggle_button'),
                                  lightSurface: false,
                                  semanticLabel: 'Toggle Luma Chroma Split',
                                  onTap: () {
                                    HapticFeedback.selectionClick();
                                    unawaited(
                                      ref
                                          .read(appSettingsProvider.notifier)
                                          .setLumaAuraPolarity(
                                            cfg.polarity.next,
                                          ),
                                    );
                                  },
                                  child: Icon(
                                    isDaylight
                                        ? Icons.gradient_rounded
                                        : Icons.contrast_rounded,
                                    size: 16,
                                    color: colors.bright,
                                  ),
                                ),
                              ],
                            ),

                            // Center Platter or Video/NCS Overlay
                            Expanded(
                              child: Center(
                                child: hasStageOverlay
                                    ? buildStageOverlayBox(
                                        maxW: leftPaneW - 28,
                                        maxH: stageSize,
                                      )
                                    : buildPlatterWidget(stageSize),
                              ),
                            ),

                            // Bottom-Left Slide 5 / Slide 8 Signal Telemetry & Radial Arc Bento Card
                            if (!isShortLandscape && cfg.showFormatBadges)
                              _LumaSignalTelemetryBento(
                                key: const Key('luma_signal_telemetry_bento'),
                                telemetry: audioTelemetry,
                                volume: playerVolume,
                                specLine: _buildStreamTelemetryLine(
                                  audioTelemetry,
                                ),
                                outputLabel: formatOutputPathLabel(
                                  audioTelemetry,
                                ),
                                colors: colors,
                                isDaylight: false,
                                isLosslessOrHiRes: _isLosslessOrHiRes(),
                                onTap: () {
                                  HapticFeedback.selectionClick();
                                  SignalPathSheet.show(context);
                                },
                              ),
                          ],
                        ),
                      ),
                    ),

                    // Center Controls Console Pane (full-bleed top-to-bottom, no hard top corners)
                    Expanded(
                      flex: centerFlex,
                      child: Container(
                        decoration: BoxDecoration(
                          gradient: isDaylight
                              ? null
                              : LinearGradient(
                                  begin: Alignment.centerLeft,
                                  end: Alignment.centerRight,
                                  colors: [
                                    Colors.black.withAlpha(42),
                                    Colors.black.withAlpha(118),
                                    Colors.black.withAlpha(158),
                                  ],
                                  stops: const <double>[0.0, 0.12, 1.0],
                                ),
                          color: isDaylight ? LumaPalette.obsidian : null,
                          border: isDaylight
                              ? Border(
                                  left: BorderSide(
                                    color: colors.bright.withAlpha(48),
                                    width: 0.9,
                                  ),
                                )
                              : null,
                        ),
                        padding: EdgeInsets.fromLTRB(
                          16,
                          mediaPad.top + (isShortLandscape ? 8 : 14),
                          16,
                          mediaPad.bottom + (isShortLandscape ? 8 : 14),
                        ),
                        child: Center(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 540),
                            child: LayoutBuilder(
                              builder: (context, centerBox) {
                                return SingleChildScrollView(
                                  physics: const ClampingScrollPhysics(),
                                  child: ConstrainedBox(
                                    constraints: BoxConstraints(
                                      minHeight: centerBox.maxHeight,
                                    ),
                                    child: Column(
                                      mainAxisAlignment:
                                          MainAxisAlignment.spaceBetween,
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: [
                                        // Top context pill + utility icons
                                        Row(
                                          children: [
                                            Expanded(
                                              child: _LumaContextPill(
                                                key: const Key(
                                                  'luma_playing_from_pill',
                                                ),
                                                tag: contextPill.tag,
                                                label: contextPill.label,
                                                accent: colors.bright,
                                                lightSurface: false,
                                                onTap: widget.onOpenQueue,
                                              ),
                                            ),
                                            const SizedBox(width: 8),
                                            _LumaIconCircleButton(
                                              key: const Key(
                                                'luma_player_appearance_button',
                                              ),
                                              lightSurface: false,
                                              semanticLabel:
                                                  'Player appearance',
                                              onTap:
                                                  widget.onOpenAppearancePicker,
                                              child: Icon(
                                                Icons.style_rounded,
                                                size: 16.5,
                                                color: colors.bright,
                                              ),
                                            ),
                                            const SizedBox(width: 6),
                                            _LumaIconCircleButton(
                                              key: const Key(
                                                'now_playing_more_button',
                                              ),
                                              lightSurface: false,
                                              semanticLabel: 'More options',
                                              onTap: widget.onOpenMore,
                                              child: VinylPlayerSvgIcon(
                                                VinylPlayerGlyph.moreVert,
                                                size: 16.5,
                                                color:
                                                    Colors.white.withAlpha(220),
                                              ),
                                            ),
                                          ],
                                        ),

                                        SizedBox(
                                          height: isShortLandscape ? 4 : 8,
                                        ),

                                        buildTitleArtistBlock(
                                          compact: isShortLandscape,
                                          showInlineEq: true,
                                        ),

                                        SizedBox(
                                          height: isShortLandscape ? 4 : 8,
                                        ),

                                        Column(
                                          mainAxisSize: MainAxisSize.min,
                                          crossAxisAlignment:
                                              CrossAxisAlignment.stretch,
                                          children: [
                                            if (hasFlashLyrics)
                                              buildFlashLyricsStrip(),
                                            _LumaDotMatrixScrubber(
                                              key: const Key(
                                                'luma_dot_scrubber',
                                              ),
                                              duration:
                                                  widget.playback.duration,
                                              isLive: widget.track.isLive,
                                              isPlaying:
                                                  widget.playback.isPlaying,
                                              reduceMotion:
                                                  _cachedReduceMotion,
                                              positionListenable: PlayerVisibility.positionOf(
                                                context,
                                                widget.controller.positionListenable,
                                              ),
                                              accent: colors.bright,
                                              midAccent: colors.mid,
                                              glowScale: glowScale,
                                              compact: isShortLandscape,
                                              seed: widget.track.id.hashCode,
                                              showTotalDuration: ref.watch(
                                                appSettingsProvider.select(
                                                  (s) =>
                                                      s.playerShowTotalDuration,
                                                ),
                                              ),
                                              onToggleTotalDuration: () {
                                                HapticFeedback.selectionClick();
                                                ref
                                                    .read(
                                                      appSettingsProvider
                                                          .notifier,
                                                    )
                                                    .togglePlayerShowTotalDuration();
                                              },
                                              onSeek: (target) {
                                                unawaited(
                                                  widget.controller
                                                      .seek(target),
                                                );
                                              },
                                            ),
                                          ],
                                        ),

                                        if (isShortLandscape &&
                                            cfg.showFormatBadges) ...[
                                          const SizedBox(height: 4),
                                          buildStreamTelemetryRow(),
                                        ],

                                        SizedBox(
                                          height: isShortLandscape ? 4 : 8,
                                        ),

                                        buildTransportRow(
                                          compact: isShortLandscape,
                                        ),

                                        SizedBox(
                                          height: isShortLandscape ? 4 : 8,
                                        ),

                                        buildConsoleStrip(
                                          compact: isShortLandscape,
                                        ),

                                        SizedBox(
                                          height: isShortLandscape ? 4 : 8,
                                        ),

                                        Column(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            buildBottomDock(
                                              compact: isShortLandscape,
                                            ),
                                            if (cfg.showFormatBadges) ...[
                                              SizedBox(
                                                height:
                                                    isShortLandscape ? 4 : 6,
                                              ),
                                              buildFooterBadge(),
                                            ],
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                        ),
                      ),
                    ),

                    // Right Pane (Behance Slide 5): Staggered Vertical Live Queue Timeline
                    if (showQueueRail)
                      Expanded(
                        flex: rightFlex,
                        child: _LumaStaggeredQueueRail(
                          key: const Key('luma_queue_timeline_rail'),
                          queue: widget.playback.queue,
                          currentIndex: widget.playback.queueIndex,
                          currentTrack: widget.track,
                          isPlaying: widget.playback.isPlaying,
                          pulse: _throttledVizAnimation,
                          colors: colors,
                          glowScale: glowScale,
                          onSelectQueueIndex: (index) {
                            HapticFeedback.selectionClick();
                            unawaited(widget.controller.skipToQueueItem(index));
                          },
                          onOpenFullQueue: widget.onOpenQueue,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          );
        }

        // ---- PORTRAIT MOBILE LAYOUT (SLIDE 5 OBSIDIAN OR SLIDE 1 DAYLIGHT SPLIT) ----
        final usableH =
            (fullH - mediaPad.top - mediaPad.bottom).clamp(480.0, 1100.0);
        final stageSize = math
            .min(
              fullW - (isTinyPortrait ? 112 : 96),
              usableH *
                  (isTinyPortrait
                      ? 0.27
                      : (isCompactPortrait ? 0.30 : 0.325)),
            )
            .clamp(164.0, 268.0);
        final gapSmall = isTinyPortrait ? 5.0 : (isCompactPortrait ? 7.0 : 10.0);

        return Stack(
          fit: StackFit.expand,
          children: [
            _LumaAmbientBackdrop(
              key: const Key('luma_ambient_backdrop'),
              colors: colors,
              atmosphere: widget.atmosphere,
              isDaylight: isDaylight,
              glowScale: glowScale,
              atmosphereFx: cfg.atmosphereFx && !cfg.reduceMotion,
              driftNotifier: _throttledDriftNotifier,
              glowAlignment: const Alignment(0.0, -0.52),
            ),

            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Upper Stage Area (frosted adaptive daylight glass shows through in Daylight Split)
                Container(
                  color: Colors.transparent,
                  padding: EdgeInsets.fromLTRB(
                    16,
                    mediaPad.top + (isTinyPortrait ? 6 : 10),
                    16,
                    isDaylight
                        ? (isTinyPortrait ? 12 : 16)
                        : (isTinyPortrait ? 6 : 10),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // Top Bar: Back | Playing From Pill | Chroma Split | Appearance | More
                      Row(
                        children: [
                          _LumaIconCircleButton(
                            key: const Key('luma_dismiss_button'),
                            lightSurface: false,
                            semanticLabel: 'Close player',
                            onTap: widget.onDismiss,
                            child: Icon(
                              Icons.keyboard_arrow_down_rounded,
                              size: 19,
                              color: Colors.white.withAlpha(228),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Center(
                              child: _LumaContextPill(
                                key: const Key('luma_playing_from_pill'),
                                tag: contextPill.tag,
                                label: contextPill.label,
                                accent: colors.bright,
                                lightSurface: false,
                                onTap: widget.onOpenQueue,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          _LumaIconCircleButton(
                            key: const Key('luma_polarity_toggle_button'),
                            lightSurface: false,
                            semanticLabel: 'Toggle Luma Chroma Split',
                            onTap: () {
                              HapticFeedback.selectionClick();
                              unawaited(
                                ref
                                    .read(appSettingsProvider.notifier)
                                    .setLumaAuraPolarity(cfg.polarity.next),
                              );
                            },
                            child: Icon(
                              isDaylight
                                  ? Icons.gradient_rounded
                                  : Icons.contrast_rounded,
                              size: 15.5,
                              color: colors.bright,
                            ),
                          ),
                          const SizedBox(width: 6),
                          _LumaIconCircleButton(
                            key: const Key('luma_player_appearance_button'),
                            lightSurface: false,
                            semanticLabel: 'Player appearance',
                            onTap: widget.onOpenAppearancePicker,
                            child: Icon(
                              Icons.style_rounded,
                              size: 16.5,
                              color: colors.bright,
                            ),
                          ),
                          const SizedBox(width: 6),
                          _LumaIconCircleButton(
                            key: const Key('now_playing_more_button'),
                            lightSurface: false,
                            semanticLabel: 'More options',
                            onTap: widget.onOpenMore,
                            child: VinylPlayerSvgIcon(
                              VinylPlayerGlyph.moreVert,
                              size: 16,
                              color: Colors.white.withAlpha(228),
                            ),
                          ),
                        ],
                      ),

                      SizedBox(height: isTinyPortrait ? 10 : 14),

                      // Hero Backlit Luma Aura Platter (or Video / NCS Stage)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 2),
                        child: hasStageOverlay
                            ? buildStageOverlayBox(
                                maxW: fullW - 36,
                                maxH: stageSize + 10,
                              )
                            : buildPlatterWidget(stageSize),
                      ),
                    ],
                  ),
                ),

                // Lower Obsidian Console Deck (Slide 1 curved pull-up sheet in Daylight Split)
                Expanded(
                  child: Container(
                    decoration: isDaylight
                        ? BoxDecoration(
                            color: LumaPalette.obsidian,
                            borderRadius: const BorderRadius.vertical(
                              top: Radius.circular(28),
                            ),
                            border: Border(
                              top: BorderSide(
                                color: colors.bright.withAlpha(64),
                                width: 1.0,
                              ),
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withAlpha(70),
                                blurRadius: 24,
                                offset: const Offset(0, -6),
                              ),
                            ],
                          )
                        : null,
                    padding: EdgeInsets.fromLTRB(
                      18,
                      isDaylight ? 10 : 6,
                      18,
                      mediaPad.bottom + (isTinyPortrait ? 8 : 12),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (isDaylight)
                          Center(
                            child: Container(
                              width: 34,
                              height: 3.5,
                              margin: const EdgeInsets.only(bottom: 4),
                              decoration: BoxDecoration(
                                color: Colors.white.withAlpha(64),
                                borderRadius: BorderRadius.circular(999),
                              ),
                            ),
                          ),

                        buildTitleArtistBlock(
                          compact: isTinyPortrait || isCompactPortrait,
                          showInlineEq: true,
                        ),

                        SizedBox(height: gapSmall * 0.5),

                        Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (hasFlashLyrics) buildFlashLyricsStrip(),
                            _LumaDotMatrixScrubber(
                              key: const Key('luma_dot_scrubber'),
                              duration: widget.playback.duration,
                              isLive: widget.track.isLive,
                              isPlaying: widget.playback.isPlaying,
                              reduceMotion: _cachedReduceMotion,
                              positionListenable: PlayerVisibility.positionOf(
                                context,
                                widget.controller.positionListenable,
                              ),
                              accent: colors.bright,
                              midAccent: colors.mid,
                              glowScale: glowScale,
                              compact: isTinyPortrait,
                              seed: widget.track.id.hashCode,
                              showTotalDuration: ref.watch(
                                appSettingsProvider.select(
                                  (s) => s.playerShowTotalDuration,
                                ),
                              ),
                              onToggleTotalDuration: () {
                                HapticFeedback.selectionClick();
                                ref
                                    .read(appSettingsProvider.notifier)
                                    .togglePlayerShowTotalDuration();
                              },
                              onSeek: (target) {
                                unawaited(widget.controller.seek(target));
                              },
                            ),
                          ],
                        ),

                        if (cfg.showFormatBadges) buildStreamTelemetryRow(),

                        buildTransportRow(
                          compact: isTinyPortrait || isCompactPortrait,
                        ),

                        buildConsoleStrip(
                          compact: isTinyPortrait || isCompactPortrait,
                        ),

                        Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            buildBottomDock(compact: isTinyPortrait),
                            if (cfg.showFormatBadges) ...[
                              SizedBox(height: isTinyPortrait ? 4 : 6),
                              buildFooterBadge(),
                            ],
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ],
        );
      },
    );
  }
}

/// GPU-cached drifting Luma atmospheric backdrop: pre-baked radial olive/adaptive
/// halo + subtle OLED micro-dot matrix + throttled 4-point `✦` star glints.
class _LumaAmbientBackdrop extends StatelessWidget {
  const _LumaAmbientBackdrop({
    required this.colors,
    required this.atmosphere,
    required this.isDaylight,
    required this.glowScale,
    required this.atmosphereFx,
    required this.driftNotifier,
    required this.glowAlignment,
    super.key,
  });

  final _ResolvedLumaColors colors;
  final CoverAtmosphere atmosphere;
  final bool isDaylight;
  final double glowScale;
  final bool atmosphereFx;
  final ValueListenable<double> driftNotifier;
  final Alignment glowAlignment;

  @override
  Widget build(BuildContext context) {
    if (isDaylight) {
      // Chroma Split: rich, saturated blurry frosted glass gradient adapted
      // directly from the track cover photo (zero white/light surface).
      final coverGlow = atmosphere.glowColor;
      final glowHsl = HSLColor.fromColor(coverGlow);
      final richPrimary = glowHsl
          .withSaturation((glowHsl.saturation * 1.05).clamp(0.42, 0.92))
          .withLightness(glowHsl.lightness.clamp(0.32, 0.52))
          .toColor();
      final richCompanion = glowHsl
          .withHue((glowHsl.hue + 32.0) % 360.0)
          .withSaturation((glowHsl.saturation * 0.95).clamp(0.36, 0.86))
          .withLightness(glowHsl.lightness.clamp(0.28, 0.48))
          .toColor();
      final richDeep = Color.lerp(atmosphere.darkTop, richPrimary, 0.45)!;
      final richMid = Color.lerp(atmosphere.darkMid, richCompanion, 0.38)!;
      final richBottom = Color.lerp(atmosphere.darkBottom, LumaPalette.obsidian, 0.55)!;

      return Stack(
        key: const Key('luma_chroma_split_backdrop'),
        fit: StackFit.expand,
        children: [
          // 1. Saturated cover-adapted base gradient
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [richDeep, richMid, richBottom],
                stops: const <double>[0.0, 0.50, 1.0],
              ),
            ),
          ),

          // 2. Drifting primary cover-color glass orb (0-VRAM GPU radial gradient shader)
          Positioned(
            left: -32,
            right: -32,
            top: -32,
            bottom: -32,
            child: ValueListenableBuilder<double>(
              valueListenable: driftNotifier,
              builder: (context, t, child) {
                final angle = t * 2 * math.pi;
                final dx = atmosphereFx ? math.sin(angle) * 20.0 : 0.0;
                final dy = atmosphereFx ? math.cos(angle) * 14.0 : 0.0;
                return Transform.translate(
                  offset: Offset(dx, dy),
                  child: child,
                );
              },
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    center: Alignment(
                      (glowAlignment.x - 0.34).clamp(-0.9, 0.9),
                      (glowAlignment.y - 0.14).clamp(-0.95, 0.4),
                    ),
                    radius: 0.96,
                    colors: [
                      richPrimary.withAlpha(215),
                      richPrimary.withAlpha(96),
                      Colors.transparent,
                    ],
                    stops: const <double>[0.0, 0.52, 1.0],
                  ),
                ),
              ),
            ),
          ),

          // 3. Counter-drifting harmonic cover-color orb (0-VRAM GPU radial gradient shader)
          Positioned(
            left: -32,
            right: -32,
            top: -32,
            bottom: -32,
            child: ValueListenableBuilder<double>(
              valueListenable: driftNotifier,
              builder: (context, t, child) {
                final angle = t * 2 * math.pi;
                final dx = atmosphereFx ? -math.cos(angle) * 18.0 : 0.0;
                final dy = atmosphereFx ? math.sin(angle) * 14.0 : 0.0;
                return Transform.translate(
                  offset: Offset(dx, dy),
                  child: child,
                );
              },
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    center: Alignment(
                      (glowAlignment.x + 0.54).clamp(-0.9, 0.95),
                      (glowAlignment.y + 0.10).clamp(-0.85, 0.6),
                    ),
                    radius: 0.92,
                    colors: [
                      richCompanion.withAlpha(185),
                      coverGlow.withAlpha(88),
                      Colors.transparent,
                    ],
                    stops: const <double>[0.0, 0.55, 1.0],
                  ),
                ),
              ),
            ),
          ),

          // 4. Frosted cover-tinted glass veil (radial orbs underneath are already soft
          //    gradients, eliminating the 30-60MB full-screen sigma=34 BackdropFilter FBO)
          IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    richPrimary.withAlpha(56),
                    Colors.black.withAlpha(38),
                    LumaPalette.obsidian.withAlpha(156),
                  ],
                  stops: const <double>[0.0, 0.50, 1.0],
                ),
              ),
            ),
          ),

          // 5. Subtle cover-tinted acoustic halo rings
          RepaintBoundary(
            child: IgnorePointer(
              child: CustomPaint(
                painter: _LumaDotGridPainter(
                  accent: coverGlow,
                  glowAlignment: glowAlignment,
                  glowScale: glowScale,
                ),
              ),
            ),
          ),
        ],
      );
    }

    // Derive a rich harmonic companion hue (+28° around the color wheel) so
    // the dark backdrop has genuine chromatic studio depth rather than flat black.
    final midHsl = HSLColor.fromColor(colors.mid);
    final harmonicOrb = midHsl
        .withHue((midHsl.hue + 28.0) % 360.0)
        .withSaturation((midHsl.saturation * 0.92).clamp(0.28, 0.85))
        .withLightness((midHsl.lightness * 0.88).clamp(0.22, 0.56))
        .toColor();
    final deepTop = Color.lerp(const Color(0xFF0A100B), colors.dark, 0.52)!;
    final deepMid = Color.lerp(const Color(0xFF080C09), colors.dark, 0.34)!;
    final deepBottom = Color.lerp(const Color(0xFF050706), colors.dark, 0.22)!;
    final secondaryAlignment = Alignment(
      (-glowAlignment.x).clamp(-0.85, 0.85) + (glowAlignment.x == 0 ? 0.62 : 0),
      0.72,
    );

    return Stack(
      fit: StackFit.expand,
      children: [
        // 1. Tinted nocturnal studio gradient base (replaces flat black)
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [deepTop, deepMid, deepBottom],
              stops: const <double>[0.0, 0.48, 1.0],
            ),
          ),
        ),

        // 2. Primary hero aurora bloom (oversized 32px; direct GPU gradient, 0 bitmap VRAM)
        Positioned(
          left: -32,
          right: -32,
          top: -32,
          bottom: -32,
          child: ValueListenableBuilder<double>(
            valueListenable: driftNotifier,
            builder: (context, t, child) {
              final angle = t * 2 * math.pi;
              final dx = atmosphereFx ? math.sin(angle) * 18.0 : 0.0;
              final dy = atmosphereFx ? math.cos(angle) * 12.0 : 0.0;
              return Transform.translate(
                offset: Offset(dx, dy),
                child: child,
              );
            },
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: glowAlignment,
                  radius: 1.08,
                  colors: [
                    colors.bright.withAlpha(
                      (84 * glowScale).round().clamp(18, 96),
                    ),
                    colors.mid.withAlpha(
                      (148 * glowScale).round().clamp(34, 162),
                    ),
                    colors.dark.withAlpha(
                      (192 * glowScale).round().clamp(52, 208),
                    ),
                    Colors.transparent,
                  ],
                  stops: const <double>[0.0, 0.34, 0.68, 1.0],
                ),
              ),
            ),
          ),
        ),

        // 3. Counter-drifting harmonic secondary color wash (direct GPU gradient, 0 bitmap VRAM)
        Positioned(
          left: -32,
          right: -32,
          top: -32,
          bottom: -32,
          child: ValueListenableBuilder<double>(
            valueListenable: driftNotifier,
            builder: (context, t, child) {
              final angle = t * 2 * math.pi;
              final dx = atmosphereFx ? -math.cos(angle) * 16.0 : 0.0;
              final dy = atmosphereFx ? math.sin(angle) * 14.0 : 0.0;
              return Transform.translate(
                offset: Offset(dx, dy),
                child: child,
              );
            },
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: secondaryAlignment,
                  radius: 0.95,
                  colors: [
                    harmonicOrb.withAlpha(
                      (92 * glowScale).round().clamp(16, 108),
                    ),
                    colors.dark.withAlpha(
                      (118 * glowScale).round().clamp(24, 134),
                    ),
                    Colors.transparent,
                  ],
                  stops: const <double>[0.0, 0.46, 1.0],
                ),
              ),
            ),
          ),
        ),

        // 4. Subtle upper rim light curtain & soft edge vignette for contrast
        IgnorePointer(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  colors.bright.withAlpha((28 * glowScale).round().clamp(6, 36)),
                  Colors.transparent,
                  Colors.black.withAlpha(96),
                ],
                stops: const <double>[0.0, 0.28, 1.0],
              ),
            ),
          ),
        ),

        // 5. Static cached acoustic rings + ultra-fine OLED micro-dot matrix
        RepaintBoundary(
          child: IgnorePointer(
            child: CustomPaint(
              painter: _LumaDotGridPainter(
                accent: colors.bright,
                glowAlignment: glowAlignment,
                glowScale: glowScale,
              ),
            ),
          ),
        ),

        if (atmosphereFx && glowScale > 0.1)
          IgnorePointer(
            child: CustomPaint(
              painter: _LumaSparkleGlintsPainter(
                drift: driftNotifier,
                accent: colors.bright,
                glowScale: glowScale,
              ),
            ),
          ),
      ],
    );
  }
}

class _LumaDotGridPainter extends CustomPainter {
  const _LumaDotGridPainter({
    required this.accent,
    required this.glowAlignment,
    required this.glowScale,
  });

  final Color accent;
  final Alignment glowAlignment;
  final double glowScale;

  @override
  void paint(Canvas canvas, Size size) {
    // Ultra-fine OLED micro-dot texture (concentric vinyl rings are painted
    // directly around the vinyl disc center in _LumaPlatterBezelPainter so they
    // always stay pixel-aligned with the actual platter).
    final paint = Paint()
      ..color = Colors.white.withAlpha(13)
      ..style = PaintingStyle.fill;
    const step = 22.0;
    for (double y = 11; y < size.height; y += step) {
      for (double x = 11; x < size.width; x += step) {
        canvas.drawCircle(Offset(x, y), 0.7, paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _LumaDotGridPainter oldDelegate) =>
      oldDelegate.accent != accent ||
      oldDelegate.glowAlignment != glowAlignment ||
      oldDelegate.glowScale != glowScale;
}

class _LumaSparkleGlintsPainter extends CustomPainter {
  const _LumaSparkleGlintsPainter({
    required this.drift,
    required this.accent,
    required this.glowScale,
  }) : super(repaint: drift);

  final ValueListenable<double> drift;
  final Color accent;
  final double glowScale;

  @override
  void paint(Canvas canvas, Size size) {
    final phase = WavePhase(drift.value * 2 * math.pi);
    final sin = phase.sine, cos = phase.cosine;
    final paint = Paint();
    final path = Path();
    // The four anchors are exactly a quarter-turn apart.
    const anchors = [
      (0.14, 0.16, 4.5), (0.84, 0.13, 3.8),
      (0.11, 0.42, 3.2), (0.86, 0.39, 4.2),
    ];
    var sx = sin, sy = cos;
    for (final (ax, ay, radius) in anchors) {
      final wave = 0.5 + 0.5 * sx;
      final alpha = ((35 + 115 * wave) * glowScale).round().clamp(0, 170);
      final cx = size.width * ax + sx * 6.0;
      final cy = size.height * ay + sy * 5.0;
      final r = radius * (0.85 + 0.25 * wave);
      paint.color = accent.withAlpha(alpha);
      path
        ..reset()
        ..moveTo(cx, cy - r)
        ..quadraticBezierTo(cx, cy, cx + r, cy)
        ..quadraticBezierTo(cx, cy, cx, cy + r)
        ..quadraticBezierTo(cx, cy, cx - r, cy)
        ..quadraticBezierTo(cx, cy, cx, cy - r)
        ..close();
      canvas.drawPath(path, paint);
      final previous = sx;
      sx = sy;
      sy = -previous;
    }
  }

  @override
  bool shouldRepaint(covariant _LumaSparkleGlintsPainter oldDelegate) =>
      oldDelegate.accent != accent || oldDelegate.glowScale != glowScale;
}

/// Centerpiece combining Behance Slide 2/5 backlit sculpted aura silhouettes
/// with Vinyl Deck's full interactive spinning disc, optical tonearm, RPM chip,
/// shape chip, and orbiting kinetic flash lyrics.
class _LumaAuraPlatterStage extends StatelessWidget {
  const _LumaAuraPlatterStage({
    required this.size,
    required this.track,
    required this.shape,
    required this.colors,
    required this.isDaylight,
    required this.vinylOnly,
    required this.isPlaying,
    required this.spinEnabled,
    required this.fullCover,
    required this.deckSpeed,
    required this.glowScale,
    required this.atmosphereFx,
    required this.discAngleNotifier,
    required this.tonearmAnimation,
    required this.driftNotifier,
    required this.showDoubleTapHeart,
    required this.onTapTogglePlay,
    required this.onDoubleTapFavorite,
    required this.onScratchStart,
    required this.onScratchUpdate,
    required this.onScratchEnd,
    required this.onCycleSpeed,
    required this.onCycleShape,
    required this.onToggleSpin,
    super.key,
  });

  final double size;
  final MediaTrack track;
  final LumaAuraShape shape;
  final _ResolvedLumaColors colors;
  final bool isDaylight;
  final bool vinylOnly;
  final bool isPlaying;
  final bool spinEnabled;
  final bool fullCover;
  final VinylDeckSpeed deckSpeed;
  final double glowScale;
  final bool atmosphereFx;
  final ValueListenable<double> discAngleNotifier;
  final Animation<double> tonearmAnimation;
  final ValueListenable<double> driftNotifier;
  final bool showDoubleTapHeart;
  final VoidCallback onTapTogglePlay;
  final VoidCallback onDoubleTapFavorite;
  final void Function(Offset localPos, Offset discCenter) onScratchStart;
  final void Function(Offset localPos, Offset discCenter) onScratchUpdate;
  final VoidCallback onScratchEnd;
  final VoidCallback onCycleSpeed;
  final VoidCallback onCycleShape;
  final VoidCallback onToggleSpin;

  @override
  Widget build(BuildContext context) {
    final discSize = size * (vinylOnly ? 0.82 : 0.77);
    final artSize = fullCover ? (discSize - 4.0) : (discSize * 0.48);
    final discCenter = Offset(size / 2, size / 2);

    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.center,
        children: [
          // 1. Backlit Frosted Squircle Card with Sculpted Luma Silhouette (hidden in Vinyl-Only mode)
          if (!vinylOnly)
            Container(
              key: const Key('luma_platter_backdrop_card'),
              width: size,
              height: size,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(size * 0.16),
              gradient: RadialGradient(
                center: const Alignment(0.0, 0.08),
                radius: 0.96,
                colors: [
                  colors.mid.withAlpha((132 * glowScale + 42).round().clamp(42, 180)),
                  colors.dark.withAlpha(242),
                  Color.lerp(
                    isDaylight ? const Color(0xFF151A0B) : const Color(0xFF070B06),
                    colors.dark,
                    0.35,
                  )!,
                ],
                stops: const <double>[0.0, 0.56, 1.0],
              ),
              border: Border.all(
                color: colors.bright.withAlpha((92 * glowScale + 34).round()),
                width: 1.15,
              ),
              boxShadow: glowScale > 0.08
                  ? [
                      BoxShadow(
                        color: colors.bright.withAlpha(
                          ((isPlaying ? 82 : 56) * glowScale).round(),
                        ),
                        blurRadius: (isPlaying ? 34 : 24) * glowScale,
                        spreadRadius: isPlaying ? 2 : 0.5,
                      ),
                      BoxShadow(
                        color: Colors.black.withAlpha(115),
                        blurRadius: 22,
                        offset: const Offset(0, 10),
                      ),
                    ]
                  : null,
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(size * 0.16 - 0.5),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  ValueListenableBuilder<double>(
                    valueListenable: driftNotifier,
                    builder: (context, t, child) {
                      final scale = atmosphereFx && isPlaying
                          ? 1.0 + 0.036 * math.sin(t * 6 * math.pi)
                          : 1.0;
                      return Transform.scale(scale: scale, child: child);
                    },
                    child: RepaintBoundary(
                      child: CustomPaint(
                        painter: _LumaAuraSilhouettePainter(
                          shape: shape,
                          colors: colors,
                          glowScale: glowScale,
                        ),
                        child: const SizedBox.expand(),
                      ),
                    ),
                  ),
                  // Subtle top-edge studio glass specular highlight
                  IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [
                            Colors.white.withAlpha(26),
                            Colors.transparent,
                            colors.bright.withAlpha(18),
                          ],
                          stops: const <double>[0.0, 0.45, 1.0],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),

          // 1b. CNC-Machined Anodized Aluminum Sub-Platter Well & Strobe Bezel
          IgnorePointer(
            child: RepaintBoundary(
              child: CustomPaint(
                size: Size.square(discSize + 12),
                painter: _LumaPlatterBezelPainter(
                  accent: colors.bright,
                  glowScale: glowScale,
                  isPlaying: isPlaying,
                ),
              ),
            ),
          ),

          // 2. Interactive Spinning 180g Audiophile Vinyl Platter
          GestureDetector(
            key: const Key('luma_deck_disc_touch_area'),
            behavior: HitTestBehavior.opaque,
            onTap: onTapTogglePlay,
            onDoubleTap: onDoubleTapFavorite,
            onPanStart: (d) => onScratchStart(d.localPosition, Offset(discSize / 2, discSize / 2)),
            onPanUpdate: (d) => onScratchUpdate(d.localPosition, Offset(discSize / 2, discSize / 2)),
            onPanEnd: (_) => onScratchEnd(),
            onPanCancel: onScratchEnd,
            child: SizedBox(
              width: discSize,
              height: discSize,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  ValueListenableBuilder<double>(
                    valueListenable: discAngleNotifier,
                    builder: (context, angle, child) {
                      return Transform.rotate(angle: angle, child: child);
                    },
                    child: RepaintBoundary(
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          if (!fullCover)
                            CustomPaint(
                              size: Size.square(discSize),
                              painter: _LumaTranslucentVinylPainter(
                                accent: colors.bright,
                                glowScale: glowScale,
                              ),
                            ),
                          // Rotating cover art (Full-Fit edge-to-edge or pressed LP center label)
                          Container(
                            key: Key(
                              fullCover
                                  ? 'luma_deck_full_cover_art'
                                  : 'luma_deck_label_cover_art',
                            ),
                            width: artSize,
                            height: artSize,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: fullCover
                                    ? colors.bright.withAlpha(120)
                                    : Colors.black.withAlpha(210),
                                width: fullCover ? 1.4 : 2.0,
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withAlpha(185),
                                  blurRadius: 14,
                                  spreadRadius: 1,
                                ),
                              ],
                            ),
                            child: ClipOval(
                              child: Stack(
                                fit: StackFit.expand,
                                children: [
                                  TrackArtwork(
                                    imageUrl: track.effectiveArtwork,
                                    localPath: track.localCoverPath,
                                    seed: track.accentSeed,
                                    size: artSize,
                                    radius: artSize / 2,
                                    isLive: track.isLive,
                                    disableOuterClip: true,
                                  ),
                                  // Subtle pressed-paper LP label embossing groove
                                  if (!fullCover)
                                    IgnorePointer(
                                      child: DecoratedBox(
                                        decoration: BoxDecoration(
                                          shape: BoxShape.circle,
                                          border: Border.all(
                                            color: Colors.white.withAlpha(32),
                                            width: 0.9,
                                          ),
                                          gradient: RadialGradient(
                                            colors: [
                                              Colors.transparent,
                                              Colors.transparent,
                                              Colors.black.withAlpha(78),
                                            ],
                                            stops: const <double>[
                                              0.0,
                                              0.82,
                                              1.0,
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ),
                          // Precision-turned Titanium & Brass Record Stabilizer Puck
                          CustomPaint(
                            size: Size.square(discSize * 0.165),
                            painter: _LumaSpindlePuckPainter(
                              accent: colors.bright,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                  // Stationary optical glass sheen over the spinning platter
                  IgnorePointer(
                    child: RepaintBoundary(
                      child: CustomPaint(
                        size: Size.square(discSize),
                        painter: _LumaPlatterSheenPainter(
                          accent: colors.bright,
                          glowScale: glowScale,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),

          // 3. Minimalist Optical Needle Tonearm (Slide 8 Radial Needle Motif)
          Positioned.fill(
            child: IgnorePointer(
              child: RepaintBoundary(
                child: CustomPaint(
                  painter: _LumaOpticalTonearmPainter(
                    discCenter: discCenter,
                    discRadius: discSize / 2,
                    tonearmAnimation: tonearmAnimation,
                    accent: colors.bright,
                    glowScale: glowScale,
                  ),
                ),
              ),
            ),
          ),

          // 4. Spin Stop & RPM Controls:
          //    - Card mode: anchored neatly in top-left & bottom-left card corners
          //    - Vinyl-Only mode: unified centered frosted pill beneath the platter
          if (vinylOnly)
            Positioned(
              bottom: -2,
              left: 0,
              right: 0,
              child: Center(
                child: Container(
                  key: const Key('luma_vinyl_only_controls_pill'),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 3.5,
                  ),
                  decoration: BoxDecoration(
                    color: LumaPalette.obsidianGlass.withAlpha(232),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: colors.bright.withAlpha(68),
                      width: 0.9,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withAlpha(150),
                        blurRadius: 12,
                        offset: const Offset(0, 3),
                      ),
                    ],
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Semantics(
                        button: true,
                        label: spinEnabled
                            ? 'Lock platter spin'
                            : 'Enable platter spin',
                        child: GestureDetector(
                          key: const Key('luma_sidebar_spin_toggle'),
                          behavior: HitTestBehavior.opaque,
                          onTap: onToggleSpin,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                VinylPlayerSvgIcon(
                                  spinEnabled
                                      ? VinylPlayerGlyph.spinActive
                                      : VinylPlayerGlyph.spinLocked,
                                  size: 13,
                                  color: spinEnabled
                                      ? colors.bright
                                      : Colors.white.withAlpha(142),
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  spinEnabled ? 'SPIN' : 'STOP',
                                  style: _lumaMono(
                                    fontSize: 8.8,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: 0.4,
                                    color: spinEnabled
                                        ? colors.bright
                                        : Colors.white.withAlpha(156),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      Container(
                        width: 0.85,
                        height: 12,
                        margin: const EdgeInsets.symmetric(horizontal: 2),
                        color: Colors.white.withAlpha(32),
                      ),
                      GestureDetector(
                        key: const Key('luma_stage_rpm_pill'),
                        behavior: HitTestBehavior.opaque,
                        onTap: onCycleSpeed,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          child: Text(
                            spinEnabled ? deckSpeed.rpmLabel : 'LOCKED',
                            style: _lumaMono(
                              fontSize: 9.2,
                              fontWeight: FontWeight.w600,
                              color: Colors.white.withAlpha(224),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            )
          else ...[
            Positioned(
              top: 9,
              left: 10,
              child: GestureDetector(
                key: const Key('luma_stage_rpm_pill'),
                behavior: HitTestBehavior.opaque,
                onTap: onCycleSpeed,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3.5,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.black.withAlpha(142),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: Colors.white.withAlpha(28),
                      width: 0.8,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      VinylPlayerSvgIcon(
                        spinEnabled
                            ? VinylPlayerGlyph.spinActive
                            : VinylPlayerGlyph.spinLocked,
                        size: 11.5,
                        color: spinEnabled && isPlaying
                            ? colors.bright
                            : Colors.white.withAlpha(135),
                      ),
                      const SizedBox(width: 5),
                      Text(
                        spinEnabled ? deckSpeed.rpmLabel : 'LOCKED',
                        style: _lumaMono(
                          fontSize: 9.2,
                          fontWeight: FontWeight.w600,
                          color: Colors.white.withAlpha(220),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            Positioned(
              bottom: 9,
              left: 10,
              child: Semantics(
                button: true,
                label:
                    spinEnabled ? 'Lock platter spin' : 'Enable platter spin',
                child: GestureDetector(
                  key: const Key('luma_sidebar_spin_toggle'),
                  behavior: HitTestBehavior.opaque,
                  onTap: onToggleSpin,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7.5,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.black.withAlpha(135),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: spinEnabled
                            ? colors.bright.withAlpha(64)
                            : Colors.white.withAlpha(28),
                        width: 0.8,
                      ),
                    ),
                    child: VinylPlayerSvgIcon(
                      spinEnabled
                          ? VinylPlayerGlyph.spinActive
                          : VinylPlayerGlyph.spinLocked,
                      size: 13.5,
                      color: spinEnabled
                          ? colors.bright
                          : Colors.white.withAlpha(142),
                    ),
                  ),
                ),
              ),
            ),
          ],

          // 5. Bottom-Right Aura Silhouette Quick-Cycle Pill (hidden in Vinyl-Only mode)
          if (!vinylOnly)
            Positioned(
              bottom: 9,
              right: 10,
            child: GestureDetector(
              key: const Key('luma_stage_shape_pill'),
              behavior: HitTestBehavior.opaque,
              onTap: onCycleShape,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 7.5,
                  vertical: 3,
                ),
                decoration: BoxDecoration(
                  color: Colors.black.withAlpha(135),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: colors.bright.withAlpha(64),
                    width: 0.8,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    LumaAuraShapeIcon(
                      key: Key('luma_stage_shape_icon_${shape.id}'),
                      shape: shape,
                      size: 12.5,
                      color: colors.bright,
                    ),
                    const SizedBox(width: 4.5),
                    Text(
                      shape.label,
                      style: _lumaText(
                        fontSize: 9.5,
                        fontWeight: FontWeight.w500,
                        color: colors.bright,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),

          // 6. Double-Tap Heart Burst Feedback
          IgnorePointer(
            child: AnimatedOpacity(
              duration: const Duration(milliseconds: 180),
              opacity: showDoubleTapHeart ? 1.0 : 0.0,
              child: AnimatedScale(
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeOutBack,
                scale: showDoubleTapHeart ? 1.15 : 0.65,
                child: VinylPlayerSvgIcon(
                  VinylPlayerGlyph.heartFilled,
                  size: 54,
                  color: colors.bright,
                  glowColor: colors.bright,
                  glowBlur: 18,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Draws the three signature Behance Slide 2 backlit silhouettes (`Lotus`,
/// `Wave`, `Prism`) with soft radial bloom.
class _LumaAuraSilhouettePainter extends CustomPainter {
  const _LumaAuraSilhouettePainter({
    required this.shape,
    required this.colors,
    required this.glowScale,
  });

  final LumaAuraShape shape;
  final _ResolvedLumaColors colors;
  final double glowScale;

  Path _buildSilhouettePath(Size size) {
    final w = size.width;
    final h = size.height;
    return switch (shape) {
      LumaAuraShape.lotus || LumaAuraShape.auto => Path()
        ..moveTo(w * 0.50, h * 0.88)
        ..cubicTo(w * 0.24, h * 0.88, w * 0.14, h * 0.68, w * 0.19, h * 0.42)
        ..lineTo(w * 0.35, h * 0.50)
        ..lineTo(w * 0.50, h * 0.17)
        ..lineTo(w * 0.65, h * 0.50)
        ..lineTo(w * 0.81, h * 0.42)
        ..cubicTo(w * 0.86, h * 0.68, w * 0.76, h * 0.88, w * 0.50, h * 0.88)
        ..close(),
      LumaAuraShape.wave => Path()
        ..moveTo(w * 0.50, h * 0.88)
        ..cubicTo(w * 0.23, h * 0.88, w * 0.13, h * 0.70, w * 0.18, h * 0.50)
        ..cubicTo(w * 0.22, h * 0.31, w * 0.40, h * 0.18, w * 0.59, h * 0.24)
        ..cubicTo(w * 0.47, h * 0.33, w * 0.50, h * 0.48, w * 0.65, h * 0.50)
        ..cubicTo(w * 0.79, h * 0.52, w * 0.86, h * 0.64, w * 0.79, h * 0.76)
        ..cubicTo(w * 0.73, h * 0.85, w * 0.62, h * 0.88, w * 0.50, h * 0.88)
        ..close(),
      LumaAuraShape.prism => Path()
        ..moveTo(w * 0.50, h * 0.16)
        ..lineTo(w * 0.85, h * 0.57)
        ..lineTo(w * 0.50, h * 0.89)
        ..lineTo(w * 0.15, h * 0.57)
        ..close(),
    };
  }

  @override
  void paint(Canvas canvas, Size size) {
    final path = _buildSilhouettePath(size);
    final rect = Offset.zero & size;
    final sigma = 14.0 * (0.45 + 0.55 * glowScale);

    // Outer luminous bloom
    final bloomPaint = Paint()
      ..shader = RadialGradient(
        center: const Alignment(0.0, 0.12),
        radius: 0.56,
        colors: [
          colors.dark.withAlpha(230),
          colors.bright.withAlpha((225 * (0.55 + 0.45 * glowScale)).round()),
          colors.mid.withAlpha((155 * (0.55 + 0.45 * glowScale)).round()),
          colors.dark.withAlpha(0),
        ],
        stops: const <double>[0.0, 0.52, 0.82, 1.0],
      ).createShader(rect)
      ..maskFilter = ui.MaskFilter.blur(ui.BlurStyle.normal, sigma);
    canvas.drawPath(path, bloomPaint);

    // Inner bright rim mist
    final rimPaint = Paint()
      ..color = colors.bright.withAlpha((72 * glowScale + 22).round())
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.0
      ..maskFilter = ui.MaskFilter.blur(ui.BlurStyle.normal, sigma * 0.45);
    canvas.drawPath(path, rimPaint);
  }

  @override
  bool shouldRepaint(covariant _LumaAuraSilhouettePainter oldDelegate) =>
      oldDelegate.shape != shape ||
      oldDelegate.colors.bright != colors.bright ||
      oldDelegate.glowScale != glowScale;
}

/// CNC-machined anodized aluminum sub-platter well with precision strobe dots
/// and recessed shadow collar framing the spinning LP disc.
class _LumaPlatterBezelPainter extends CustomPainter {
  const _LumaPlatterBezelPainter({
    required this.accent,
    required this.glowScale,
    required this.isPlaying,
  });

  final Color accent;
  final double glowScale;
  final bool isPlaying;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final outerR = size.width / 2;
    final rect = Rect.fromCircle(center: center, radius: outerR);

    // 0. Subtle concentric acoustic halo rings radiating cleanly around the actual vinyl center
    final haloPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.85;
    for (int i = 0; i < 3; i++) {
      final ringR = outerR * (1.12 + i * 0.14);
      final alpha = ((26 - i * 7) * (0.45 + 0.55 * glowScale))
          .round()
          .clamp(4, 28);
      haloPaint.color = accent.withAlpha(alpha);
      canvas.drawCircle(center, ringR, haloPaint);
    }

    // 1. Deep grounded turntable plinth drop shadow (zero-FBO radial gradient)
    final plinthShadowCenter = center + const Offset(0, 6);
    final plinthShadowR = outerR + 14.0;
    canvas.drawCircle(
      plinthShadowCenter,
      plinthShadowR,
      Paint()
        ..shader = RadialGradient(
          colors: [
            Colors.black.withAlpha(185),
            Colors.black.withAlpha(90),
            Colors.transparent,
          ],
          stops: const [0.74, 0.88, 1.0],
        ).createShader(
          Rect.fromCircle(center: plinthShadowCenter, radius: plinthShadowR),
        ),
    );

    // 2. Brushed dark-titanium outer aluminum platter ring
    final ringPaint = Paint()
      ..shader = const SweepGradient(
        transform: GradientRotation(-math.pi / 3),
        colors: [
          Color(0xFF1C201C),
          Color(0xFF3E4440),
          Color(0xFF141714),
          Color(0xFF2D332E),
          Color(0xFF0E100E),
          Color(0xFF383E3A),
          Color(0xFF1C201C),
        ],
      ).createShader(rect);
    canvas.drawCircle(center, outerR, ringPaint);

    // 3. Recessed inner well shadow
    canvas.drawCircle(
      center,
      outerR - 4.5,
      Paint()..color = const Color(0xFF050605),
    );

    // 4. 48 precision Technics-inspired strobe calibration ticks around the platter rim
    final tickPaint = Paint()..style = PaintingStyle.fill;
    const tickCount = 48;
    final tickR = outerR - 2.3;
    for (int i = 0; i < tickCount; i++) {
      final a = (i / tickCount) * 2 * math.pi;
      final isMajor = i % 4 == 0;
      tickPaint.color = isMajor
          ? (isPlaying
              ? accent.withAlpha((155 * glowScale + 55).round().clamp(55, 210))
              : Colors.white.withAlpha(120))
          : Colors.white.withAlpha(46);
      canvas.drawCircle(
        Offset(center.dx + math.cos(a) * tickR, center.dy + math.sin(a) * tickR),
        isMajor ? 0.95 : 0.58,
        tickPaint,
      );
    }

    // 5. Hairline chamfered outer metallic catchlight
    canvas.drawCircle(
      center,
      outerR - 0.5,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.85
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Colors.white.withAlpha(115),
            Colors.white.withAlpha(24),
            accent.withAlpha((72 * glowScale + 20).round()),
          ],
        ).createShader(rect),
    );
  }

  @override
  bool shouldRepaint(covariant _LumaPlatterBezelPainter oldDelegate) =>
      oldDelegate.accent != accent ||
      oldDelegate.glowScale != glowScale ||
      oldDelegate.isPlaying != isPlaying;
}

/// Precision-turned titanium & brushed champagne-metal record stabilizer puck
/// with recessed steel center spindle bore and catchlight.
class _LumaSpindlePuckPainter extends CustomPainter {
  const _LumaSpindlePuckPainter({required this.accent});

  final Color accent;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final r = size.width / 2;
    final rect = Rect.fromCircle(center: center, radius: r);

    // Grounded puck contact shadow onto the paper label
    canvas.drawCircle(
      center + const Offset(0, 1.8),
      r,
      Paint()
        ..color = Colors.black.withAlpha(185)
        ..maskFilter = const ui.MaskFilter.blur(ui.BlurStyle.normal, 4.5),
    );

    // Anisotropic brushed gunmetal flange
    canvas.drawCircle(
      center,
      r,
      Paint()
        ..shader = const SweepGradient(
          transform: GradientRotation(-math.pi / 4),
          colors: [
            Color(0xFF1A1D1B),
            Color(0xFF5A605C),
            Color(0xFF181B19),
            Color(0xFF474C49),
            Color(0xFF141715),
            Color(0xFF585E5A),
            Color(0xFF1A1D1B),
          ],
        ).createShader(rect),
    );

    // Outer chamfer highlight
    canvas.drawCircle(
      center,
      r - 0.6,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.9
        ..color = Colors.white.withAlpha(115),
    );

    // Recessed accent-anodized precision collar ring
    canvas.drawCircle(
      center,
      r * 0.72,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.25
        ..color = accent.withAlpha(215),
    );

    // Inner dark titanium crown
    canvas.drawCircle(
      center,
      r * 0.66,
      Paint()
        ..shader = const RadialGradient(
          center: Alignment(-0.3, -0.3),
          colors: [
            Color(0xFF2D322E),
            Color(0xFF0A0C0A),
          ],
        ).createShader(Rect.fromCircle(center: center, radius: r * 0.66)),
    );

    // Deep spindle bore
    canvas.drawCircle(
      center,
      r * 0.34,
      Paint()..color = const Color(0xFF030403),
    );

    // Gleaming turned steel center spindle pin
    canvas.drawCircle(
      center,
      r * 0.22,
      Paint()
        ..shader = const RadialGradient(
          center: Alignment(-0.35, -0.35),
          colors: [
            Color(0xFFFFFFFF),
            Color(0xFFB8C0BC),
            Color(0xFF565E5A),
          ],
        ).createShader(Rect.fromCircle(center: center, radius: r * 0.22)),
    );
  }

  @override
  bool shouldRepaint(covariant _LumaSpindlePuckPainter oldDelegate) =>
      oldDelegate.accent != accent;
}

class _LumaTranslucentVinylPainter extends CustomPainter {
  const _LumaTranslucentVinylPainter({
    required this.accent,
    required this.glowScale,
  });

  final Color accent;
  final double glowScale;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2;
    final rect = Rect.fromCircle(center: center, radius: radius);

    // 1. Deep glossy 180g audiophile virgin vinyl base with subtle tonal depth
    final basePaint = Paint()
      ..shader = const RadialGradient(
        colors: [
          Color(0xFF0A0B0A),
          Color(0xFF0E100E),
          Color(0xFF060706),
          Color(0xFF131614),
          Color(0xFF080A08),
        ],
        stops: <double>[0.0, 0.48, 0.68, 0.90, 1.0],
      ).createShader(rect);
    canvas.drawCircle(center, radius, basePaint);

    // 2. Subtle rotating groove-grain anisotropy baked into the PVC
    final microSweep = Paint()
      ..shader = SweepGradient(
        transform: const GradientRotation(math.pi / 6),
        colors: [
          Colors.transparent,
          Colors.white.withAlpha(14),
          Colors.transparent,
          Colors.white.withAlpha(10),
          Colors.transparent,
          Colors.white.withAlpha(14),
          Colors.transparent,
        ],
        stops: const <double>[0.0, 0.14, 0.28, 0.50, 0.64, 0.80, 1.0],
      ).createShader(rect);
    canvas.drawCircle(center, radius * 0.97, microSweep);

    // 3. 64 ultra-fine concentric LP micro-grooves with 3 authentic silent track-band breaks
    final groovePaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.52;
    const grooveCount = 64;
    for (int i = 0; i < grooveCount; i++) {
      // Glossy silent track separators between album cuts
      if (i == 16 || i == 17 || i == 36 || i == 50) continue;
      final frac = 0.545 + (i / grooveCount) * 0.422;
      // Realistic modulated groove highlight / shadow rhythm
      final modulation = (math.sin(i * 0.7) * 0.5 + 0.5);
      if (i % 5 == 0) {
        groovePaint.color =
            Colors.white.withAlpha((16 + (16 * modulation)).round());
      } else if (i % 7 == 0) {
        groovePaint.color =
            accent.withAlpha(((12 + 12 * modulation) * glowScale + 4).round());
      } else if (i.isEven) {
        groovePaint.color = Colors.white.withAlpha(11);
      } else {
        groovePaint.color = Colors.black.withAlpha(110);
      }
      canvas.drawCircle(center, radius * frac, groovePaint);
    }

    // 4. Glossy inner dead-wax run-out area + spiral lock-groove hairline
    canvas.drawCircle(
      center,
      radius * 0.52,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.6
        ..color = Colors.white.withAlpha(24),
    );
    canvas.drawCircle(
      center,
      radius * 0.495,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.1
        ..color = Colors.black.withAlpha(190),
    );

    // 5. Double-chamfered raised outer lead-in bevel catching studio light
    canvas.drawCircle(
      center,
      radius - 2.6,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6
        ..color = Colors.white.withAlpha(22),
    );
    canvas.drawCircle(
      center,
      radius - 0.9,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.15
        ..color = Colors.white.withAlpha(56),
    );
  }

  @override
  bool shouldRepaint(covariant _LumaTranslucentVinylPainter oldDelegate) =>
      oldDelegate.accent != accent || oldDelegate.glowScale != glowScale;
}

class _LumaPlatterSheenPainter extends CustomPainter {
  const _LumaPlatterSheenPainter({
    required this.accent,
    required this.glowScale,
  });

  final Color accent;
  final double glowScale;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2;
    final rect = Rect.fromCircle(center: center, radius: radius);

    // 1. Signature photorealistic opposing double-cone anisotropic vinyl light reflection
    final primaryCones = Paint()
      ..shader = SweepGradient(
        transform: const GradientRotation(-math.pi / 4.2),
        colors: [
          Colors.transparent,
          Colors.white.withAlpha(16),
          Colors.white.withAlpha(74),
          Colors.white.withAlpha(20),
          Colors.transparent,
          Colors.transparent,
          Colors.white.withAlpha(12),
          Colors.white.withAlpha(56),
          Colors.white.withAlpha(14),
          Colors.transparent,
        ],
        stops: const <double>[
          0.0,
          0.03,
          0.075,
          0.12,
          0.19,
          0.49,
          0.53,
          0.575,
          0.62,
          0.70,
        ],
      ).createShader(rect);
    canvas.drawCircle(center, radius - 1.2, primaryCones);

    // 2. Soft chromatic cover-accent studio rim bounce on the opposite quadrant
    final chromaticBounce = Paint()
      ..shader = SweepGradient(
        transform: const GradientRotation(math.pi / 5.5),
        colors: [
          Colors.transparent,
          accent.withAlpha((44 * glowScale + 12).round()),
          Colors.transparent,
          Colors.transparent,
          accent.withAlpha((30 * glowScale + 8).round()),
          Colors.transparent,
        ],
        stops: const <double>[0.0, 0.08, 0.18, 0.50, 0.58, 0.68],
      ).createShader(rect);
    canvas.drawCircle(center, radius - 1.5, chromaticBounce);

    // 3. Soft center radial mask so the specular cones feather cleanly into the paper label
    canvas.drawCircle(
      center,
      radius * 0.48,
      Paint()
        ..shader = RadialGradient(
          colors: [
            Colors.white.withAlpha(16),
            Colors.transparent,
          ],
        ).createShader(Rect.fromCircle(center: center, radius: radius * 0.48)),
    );

    // 4. Crisp overhead Fresnel rim catchlight
    final rimArc = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          Colors.white.withAlpha(135),
          Colors.white.withAlpha(18),
          Colors.transparent,
          accent.withAlpha((86 * glowScale + 24).round()),
        ],
        stops: const <double>[0.0, 0.26, 0.58, 1.0],
      ).createShader(rect);
    canvas.drawCircle(center, radius - 1.0, rimArc);
  }

  @override
  bool shouldRepaint(covariant _LumaPlatterSheenPainter oldDelegate) =>
      oldDelegate.accent != accent || oldDelegate.glowScale != glowScale;
}

/// Precision-machined audiophile turntable tonearm with brushed gimbal base,
/// rear counterweight, tapered titanium wand, angled cartridge headshell, and
/// luminous tracking stylus tip.
class _LumaOpticalTonearmPainter extends CustomPainter {
  const _LumaOpticalTonearmPainter({
    required this.discCenter,
    required this.discRadius,
    required this.tonearmAnimation,
    required this.accent,
    required this.glowScale,
  }) : super(repaint: tonearmAnimation);

  final Offset discCenter;
  final double discRadius;
  final Animation<double> tonearmAnimation;
  final Color accent;
  final double glowScale;

  @override
  void paint(Canvas canvas, Size size) {
    final t = Curves.easeOutCubic.transform(tonearmAnimation.value);
    final pivot = Offset(size.width - 18, 22);
    final armLength = discRadius * 1.06;

    // Glides smoothly from parked rest onto the outer vinyl grooves
    const parkedAngle = 1.62;
    const engagedAngle = 2.02;
    final angle = ui.lerpDouble(parkedAngle, engagedAngle, t)!;
    final cosA = math.cos(angle);
    final sinA = math.sin(angle);
    final dir = Offset(cosA, sinA);
    final perp = Offset(-sinA, cosA);

    final counterEnd = pivot - dir * 13.0;
    final elbow = pivot + dir * (armLength * 0.84);
    final tip = elbow +
        Offset(math.cos(angle + 0.24), math.sin(angle + 0.24)) *
            (armLength * 0.20);

    // 1. Realistic soft cast shadow onto the spinning vinyl surface (zero-FBO feathered strokes)
    final shadowPath = Path()
      ..moveTo(counterEnd.dx + 1.5, counterEnd.dy + 4.0)
      ..lineTo(elbow.dx + 1.5, elbow.dy + 4.0)
      ..lineTo(tip.dx + 1.5, tip.dy + 4.0);
    for (final (width, alpha) in const [(9.5, 22), (6.5, 36), (4.0, 56)]) {
      canvas.drawPath(
        shadowPath,
        Paint()
          ..color = Colors.black.withAlpha(alpha)
          ..style = PaintingStyle.stroke
          ..strokeWidth = width
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
      );
    }

    // 2. Rear cylindrical brushed counterweight behind the gimbal
    canvas.drawLine(
      pivot - dir * 5.0,
      counterEnd,
      Paint()
        ..shader = const LinearGradient(
          colors: [Color(0xFF747B77), Color(0xFF282C2A)],
        ).createShader(Rect.fromPoints(pivot, counterEnd))
        ..strokeWidth = 5.4
        ..strokeCap = StrokeCap.round,
    );

    // 3. Brushed titanium tonearm wand (dark core + bright top specular edge)
    canvas.drawLine(
      pivot,
      elbow,
      Paint()
        ..shader = const LinearGradient(
          colors: [
            Color(0xFF9EA6A2),
            Color(0xFFECEFEF),
            Color(0xFF7B827E),
          ],
        ).createShader(Rect.fromPoints(pivot, elbow))
        ..strokeWidth = 2.6
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawLine(
      pivot + perp * 0.7,
      elbow + perp * 0.7,
      Paint()
        ..color = Colors.white.withAlpha(175)
        ..strokeWidth = 0.75
        ..strokeCap = StrokeCap.round,
    );

    // 4. Angled CNC headshell & audiophile MC cartridge body
    final headDir = tip - elbow;
    final headLen = headDir.distance.clamp(1.0, 100.0);
    final headUnit = headDir / headLen;
    final headPerp = Offset(-headUnit.dy, headUnit.dx);
    final headCenter = elbow + headDir * 0.58;
    final headPath = Path()
      ..moveTo(
        headCenter.dx - headUnit.dx * 7.0 - headPerp.dx * 2.8,
        headCenter.dy - headUnit.dy * 7.0 - headPerp.dy * 2.8,
      )
      ..lineTo(
        headCenter.dx + headUnit.dx * 7.5 - headPerp.dx * 3.4,
        headCenter.dy + headUnit.dy * 7.5 - headPerp.dy * 3.4,
      )
      ..lineTo(
        headCenter.dx + headUnit.dx * 7.5 + headPerp.dx * 3.4,
        headCenter.dy + headUnit.dy * 7.5 + headPerp.dy * 3.4,
      )
      ..lineTo(
        headCenter.dx - headUnit.dx * 7.0 + headPerp.dx * 2.8,
        headCenter.dy - headUnit.dy * 7.0 + headPerp.dy * 2.8,
      )
      ..close();
    canvas.drawPath(headPath, Paint()..color = const Color(0xFF1A1E1B));
    canvas.drawPath(
      headPath,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.9
        ..color = Colors.white.withAlpha(135),
    );
    // Cartridge accent band
    canvas.drawLine(
      headCenter - headPerp * 2.6,
      headCenter + headPerp * 2.6,
      Paint()
        ..color = accent.withAlpha(225)
        ..strokeWidth = 1.6
        ..strokeCap = StrokeCap.round,
    );

    // 5. CNC-machined circular gimbal housing at pivot (zero-FBO radial shadow)
    final pivotShadowC = pivot + const Offset(0, 2.0);
    canvas.drawCircle(
      pivotShadowC,
      14.0,
      Paint()
        ..shader = RadialGradient(
          colors: [
            Colors.black.withAlpha(155),
            Colors.black.withAlpha(55),
            Colors.transparent,
          ],
          stops: const [0.55, 0.80, 1.0],
        ).createShader(Rect.fromCircle(center: pivotShadowC, radius: 14.0)),
    );
    canvas.drawCircle(
      pivot,
      9.6,
      Paint()
        ..shader = const SweepGradient(
          colors: [
            Color(0xFF1D211E),
            Color(0xFF5D6460),
            Color(0xFF161917),
            Color(0xFF4C524E),
            Color(0xFF1D211E),
          ],
        ).createShader(Rect.fromCircle(center: pivot, radius: 9.6)),
    );
    canvas.drawCircle(
      pivot,
      9.4,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.9
        ..color = Colors.white.withAlpha(110),
    );
    canvas.drawCircle(
      pivot,
      5.4,
      Paint()
        ..color = const Color(0xFF0E110F)
        ..style = PaintingStyle.fill,
    );
    canvas.drawCircle(
      pivot,
      5.4,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0
        ..color = accent.withAlpha(185),
    );
    canvas.drawCircle(
      pivot,
      2.1,
      Paint()..color = Colors.white.withAlpha(230),
    );

    // 6. Luminous diamond stylus contact tip (zero-FBO radial glow)
    if (t > 0.35 && glowScale > 0.08) {
      final tipHaloR = 11.0 * t;
      canvas.drawCircle(
        tip,
        tipHaloR,
        Paint()
          ..shader = RadialGradient(
            colors: [
              accent.withAlpha((115 * glowScale * t).round()),
              accent.withAlpha((45 * glowScale * t).round()),
              Colors.transparent,
            ],
            stops: const [0.0, 0.50, 1.0],
          ).createShader(Rect.fromCircle(center: tip, radius: tipHaloR)),
      );
    }
    canvas.drawCircle(
      tip,
      2.2,
      Paint()..color = Color.lerp(Colors.white70, accent, t)!,
    );
  }

  @override
  bool shouldRepaint(covariant _LumaOpticalTonearmPainter oldDelegate) =>
      oldDelegate.accent != accent ||
      oldDelegate.glowScale != glowScale ||
      oldDelegate.discRadius != discRadius;
}

/// Crisp monoline SVG lyrics icon (lyric quote bubble with synced vocal bars).
const String _kLumaLyricsBadgeSvg = '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none">
  <path d="M5.2 4.8H18.8C20.0 4.8 21.0 5.8 21.0 7.0V14.6C21.0 15.8 20.0 16.8 18.8 16.8H10.6L6.4 20.2C5.8 20.7 4.9 20.2 4.9 19.4V16.8H5.2C4.0 16.8 3.0 15.8 3.0 14.6V7.0C3.0 5.8 4.0 4.8 5.2 4.8Z" stroke="#FFFFFF" stroke-width="1.85" stroke-linejoin="round"/>
  <path d="M7.6 9.2H16.4" stroke="#FFFFFF" stroke-width="1.85" stroke-linecap="round"/>
  <path d="M7.6 12.6H13.4" stroke="#FFFFFF" stroke-width="1.85" stroke-linecap="round"/>
</svg>
''';

/// Real word/line-synced kinetic flash lyrics pill anchored below the Luma aura,
/// with custom SVG lyrics icon, smooth slide+fade+scale line transitions, and
/// live synced line-progress hairline.
class _LumaFlashLyricsBanner extends StatefulWidget {
  const _LumaFlashLyricsBanner({
    required this.lyricsDoc,
    required this.offsetMs,
    required this.isPlaying,
    required this.isLive,
    required this.positionListenable,
    required this.accent,
    required this.onTap,
    super.key,
  });

  final LyricsDocument? lyricsDoc;
  final int offsetMs;
  final bool isPlaying;
  final bool isLive;
  final ValueListenable<Duration> positionListenable;
  final Color accent;
  final VoidCallback onTap;

  @override
  State<_LumaFlashLyricsBanner> createState() => _LumaFlashLyricsBannerState();
}

class _LumaFlashLyricsBannerState extends State<_LumaFlashLyricsBanner>
    with SingleTickerProviderStateMixin {
  late final AnimationController _transitionCtrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 300),
    value: 1.0,
  );
  int? _lastActiveIndex;

  @override
  void dispose() {
    _transitionCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<Duration>(
      valueListenable: widget.positionListenable,
      builder: (context, pos, _) {
        final active = _resolveActiveLumaLyricLine(
          doc: widget.lyricsDoc,
          position: pos,
          isPlaying: widget.isPlaying,
          offsetMs: widget.offsetMs,
          isLive: widget.isLive,
        );
        if (active == null) {
          _lastActiveIndex = null;
          return const SizedBox.shrink();
        }

        if (_lastActiveIndex != null && _lastActiveIndex != active.index) {
          _transitionCtrl.forward(from: 0.0);
        }
        _lastActiveIndex = active.index;

        final effectiveMs = pos.inMilliseconds - widget.offsetMs + 30;
        final seg = _resolveLumaLyricSegments(
          line: active.line,
          effectiveMs: effectiveMs,
        );

        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: AnimatedBuilder(
            animation: _transitionCtrl,
            builder: (context, _) {
              final t = Curves.easeOutCubic.transform(_transitionCtrl.value);
              final impactGlow = (1.0 - t).clamp(0.0, 1.0);
              final slideDy = (1.0 - t) * 8.0;
              final scale = 0.96 + 0.04 * t;
              final textOpacity = (0.22 + 0.78 * t).clamp(0.0, 1.0);

              return Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    AnimatedScale(
                      duration: const Duration(milliseconds: 220),
                      scale: widget.isPlaying
                          ? (1.0 + 0.08 * impactGlow)
                          : 0.92,
                      child: SvgPicture.string(
                        _kLumaLyricsBadgeSvg,
                        key: const Key('luma_lyrics_svg_icon'),
                        width: 14,
                        height: 14,
                        colorFilter: ColorFilter.mode(
                          widget.accent,
                          BlendMode.srcIn,
                        ),
                      ),
                    ),
                    const SizedBox(width: 7),
                    Flexible(
                      child: Opacity(
                        opacity: textOpacity,
                        child: Transform.translate(
                          offset: Offset(0, slideDy),
                          child: Transform.scale(
                            scale: scale,
                            alignment: Alignment.center,
                            child: RichText(
                              key: const Key('luma_flash_lyric_active_text'),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.center,
                              text: TextSpan(
                                children: [
                                  TextSpan(
                                    text: seg.primary,
                                    style: _lumaText(
                                      fontSize: 12.0,
                                      fontWeight: FontWeight.w600,
                                      color: widget.accent,
                                    ),
                                  ),
                                  if (seg.trailing.isNotEmpty)
                                    TextSpan(
                                      text: seg.trailing,
                                      style: _lumaText(
                                        fontSize: 12.0,
                                        fontWeight: FontWeight.w400,
                                        color: Colors.white.withAlpha(182),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                    Icon(
                      Icons.chevron_right_rounded,
                      size: 13.5,
                      color: widget.accent.withAlpha(165),
                    ),
                  ],
                ),
              );
            },
          ),
        );
      },
    );
  }
}

/// Behance Slide 1 & Slide 5 dot-matrix acoustic equalizer.
class _LumaDotMatrixEqualizerPainter extends CustomPainter {
  _LumaDotMatrixEqualizerPainter({
    required this.pulse,
    required this.isPlaying,
    required this.accent,
    this.columns = 10,
  }) : super(repaint: pulse);

  final Animation<double> pulse;
  final bool isPlaying;
  final Color accent;
  final int columns;
  static final _sines = List.generate(10, (i) => WavePhase(i * 0.72));
  static final _cosines = List.generate(10, (i) => WavePhase(i * 0.37));
  late final _on = Paint()..color = accent;
  final _off = Paint()..color = Colors.white.withAlpha(36);

  @override
  void paint(Canvas canvas, Size size) {
    const rows = 4;
    final colStep = size.width / math.max(1, columns);
    final rowStep = size.height / rows;
    final dotR = math.min(colStep, rowStep) * 0.24;
    final halfPhase = WavePhase(pulse.value * math.pi);
    final phase = halfPhase.plus(halfPhase);
    for (int c = 0; c < columns; c++) {
      final energy = isPlaying
          ? 0.5 + 0.5 * phase.sinPlus(_sines[c]) * halfPhase.cosPlus(_cosines[c])
          : 0.12;
      final activeRows = isPlaying
          ? (1 + (energy * (rows - 0.15)).floor()).clamp(1, rows)
          : 1;
      final cx = colStep * (c + 0.5);
      for (int r = 0; r < rows; r++) {
        final cy = size.height - rowStep * (r + 0.5);
        canvas.drawCircle(
          Offset(cx, cy),
          dotR,
          r < activeRows ? _on : _off,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _LumaDotMatrixEqualizerPainter oldDelegate) =>
      oldDelegate.isPlaying != isPlaying ||
      oldDelegate.accent != accent ||
      oldDelegate.columns != columns;
}

/// Behance Slide 7 Dot-Matrix Capsule Scrubber with floating magnified lens pill.
class _LumaDotMatrixScrubber extends StatefulWidget {
  const _LumaDotMatrixScrubber({
    required this.duration,
    required this.isLive,
    required this.positionListenable,
    required this.accent,
    required this.midAccent,
    required this.glowScale,
    required this.compact,
    required this.seed,
    required this.onSeek,
    this.isPlaying = false,
    this.reduceMotion = false,
    this.showTotalDuration = false,
    this.onToggleTotalDuration,
    super.key,
  });

  final Duration duration;
  final bool isLive;
  final bool isPlaying;
  final bool reduceMotion;
  final bool showTotalDuration;
  final VoidCallback? onToggleTotalDuration;
  final ValueListenable<Duration> positionListenable;
  final Color accent;
  final Color midAccent;
  final double glowScale;
  final bool compact;
  final int seed;
  final ValueChanged<Duration> onSeek;

  @override
  State<_LumaDotMatrixScrubber> createState() => _LumaDotMatrixScrubberState();
}

class _LumaDotMatrixScrubberState extends State<_LumaDotMatrixScrubber> {
  double? _dragFraction;

  String _fmtClock(Duration d) {
    final total = d.inSeconds.clamp(0, 35999);
    final m = total ~/ 60;
    final s = total % 60;
    return '$m:${s.toString().padLeft(2, '0')}';
  }

  void _updateFromDx(double dx, double width, {required bool commit}) {
    if (widget.isLive || widget.duration.inMilliseconds <= 0 || width <= 0) {
      return;
    }
    final frac = (dx / width).clamp(0.0, 1.0);
    setState(() => _dragFraction = frac);
    if (commit) {
      final targetMs = (frac * widget.duration.inMilliseconds).round();
      widget.onSeek(Duration(milliseconds: targetMs));
    }
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<Duration>(
      valueListenable: widget.positionListenable,
      builder: (context, livePos, _) {
        final totalMs = widget.duration.inMilliseconds;
        final liveFrac = widget.isLive
            ? 1.0
            : (totalMs > 0
                ? (livePos.inMilliseconds / totalMs).clamp(0.0, 1.0)
                : 0.0);
        final frac = _dragFraction ?? liveFrac;
        final displayPos = totalMs > 0
            ? Duration(milliseconds: (frac * totalMs).round())
            : livePos;
        final remaining = totalMs > 0
            ? Duration(
                milliseconds:
                    (totalMs - displayPos.inMilliseconds).clamp(0, totalMs),
              )
            : Duration.zero;
        final isScrubbing = _dragFraction != null;
        final capsuleH = widget.compact ? 36.0 : 38.0;
        final isMinx = context.tokens.isMinxM3e;

        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (isMinx)
              MinxM3eWavyScrubber(
                progress: frac,
                isPlaying: widget.isPlaying,
                reduceMotion: widget.reduceMotion,
                isLive: widget.isLive,
                enabled: !widget.isLive && totalMs > 0,
                activeColor: MinxM3ePlayerPalette.playFill(
                  context,
                  accent: widget.accent,
                  forceDark: true,
                ),
                trackColor: Colors.white.withAlpha(46),
                forceDark: true,
                height: widget.compact ? 26.0 : 28.0,
                onDragFractionChanged: (f) {
                  setState(() => _dragFraction = f);
                },
                onSeekFraction: (f) {
                  if (totalMs > 0) {
                    widget.onSeek(
                      Duration(milliseconds: (f * totalMs).round()),
                    );
                  }
                },
              )
            else
              LayoutBuilder(
              builder: (context, box) {
                final w = box.maxWidth;
                const lensW = 68.0;
                final lensLeft = (frac * w - lensW / 2)
                    .clamp(4.0, math.max(4.0, w - lensW - 4.0))
                    .toDouble();
                final playheadX = (14.0 + frac * math.max(0.0, w - 28.0))
                    .clamp(14.0, math.max(14.0, w - 14.0));

                return GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTapDown: (d) {
                    HapticFeedback.selectionClick();
                    _updateFromDx(d.localPosition.dx, w, commit: true);
                    setState(() => _dragFraction = null);
                  },
                  onHorizontalDragStart: (d) {
                    HapticFeedback.selectionClick();
                    _updateFromDx(d.localPosition.dx, w, commit: false);
                  },
                  onHorizontalDragUpdate: (d) {
                    _updateFromDx(d.localPosition.dx, w, commit: false);
                  },
                  onHorizontalDragEnd: (_) {
                    final finalFrac = _dragFraction;
                    setState(() => _dragFraction = null);
                    if (finalFrac != null && totalMs > 0) {
                      widget.onSeek(
                        Duration(milliseconds: (finalFrac * totalMs).round()),
                      );
                    }
                  },
                  onHorizontalDragCancel: () {
                    setState(() => _dragFraction = null);
                  },
                  child: SizedBox(
                    height: capsuleH,
                    width: w,
                    child: Stack(
                      clipBehavior: Clip.none,
                      alignment: Alignment.center,
                      children: [
                        // Dark Frosted Dot-Matrix Capsule
                        Positioned.fill(
                          child: Container(
                            decoration: BoxDecoration(
                              color: LumaPalette.obsidianGlass.withAlpha(232),
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(
                                color: isScrubbing
                                    ? widget.accent.withAlpha(195)
                                    : Colors.white.withAlpha(28),
                                width: 1.0,
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withAlpha(90),
                                  blurRadius: 10,
                                  offset: const Offset(0, 3),
                                ),
                              ],
                            ),
                            padding: const EdgeInsets.symmetric(horizontal: 14),
                            child: LayoutBuilder(
                              builder: (context, bounds) {
                                final cols = (bounds.maxWidth / 10.5)
                                    .floor().clamp(16, 36);
                                // The lens moves continuously, but the lights
                                // only change as it crosses a column.
                                return RepaintBoundary(
                                  child: CustomPaint(
                                    painter: _LumaDotMatrixTrackPainter(
                                      cols: cols,
                                      activeCol: (frac * cols).floor(),
                                      accent: widget.accent,
                                      midAccent: widget.midAccent,
                                      seed: widget.seed,
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                        ),

                        // Precision vertical playhead hairline needle
                        Positioned(
                          left: playheadX - 1.0,
                          top: 5,
                          bottom: 5,
                          child: IgnorePointer(
                            child: Container(
                              width: 2.0,
                              decoration: BoxDecoration(
                                color: widget.accent.withAlpha(220),
                                borderRadius: BorderRadius.circular(999),
                              ),
                            ),
                          ),
                        ),

                        // Sleek Horizontal Floating Playhead Lens Pill
                        Positioned(
                          left: lensLeft,
                          child: AnimatedScale(
                            duration: const Duration(milliseconds: 140),
                            curve: Curves.easeOutCubic,
                            scale: isScrubbing ? 1.08 : 1.0,
                            child: Container(
                              key: const Key('luma_scrubber_lens_pill'),
                              width: lensW,
                              height: capsuleH - 10,
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 7),
                              decoration: BoxDecoration(
                                color: const Color(0xFF0A0D08).withAlpha(246),
                                borderRadius: BorderRadius.circular(999),
                                border: Border.all(
                                  color: isScrubbing
                                      ? widget.accent
                                      : widget.accent.withAlpha(135),
                                  width: isScrubbing ? 1.2 : 0.95,
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withAlpha(185),
                                    blurRadius: 10,
                                    offset: const Offset(0, 2),
                                  ),
                                ],
                              ),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  VinylPlayerSvgIcon(
                                    VinylPlayerGlyph.audioPulse,
                                    size: 10.5,
                                    color: widget.accent,
                                  ),
                                  const SizedBox(width: 4.5),
                                  Flexible(
                                    child: Text(
                                      widget.isLive
                                          ? 'LIVE'
                                          : _fmtClock(displayPos),
                                      maxLines: 1,
                                      overflow: TextOverflow.fade,
                                      softWrap: false,
                                      style: _lumaMono(
                                        fontSize: 10.0,
                                        fontWeight: FontWeight.w700,
                                        color: Colors.white,
                                        height: 1.0,
                                      ).copyWith(
                                        fontFeatures: const [
                                          ui.FontFeature.tabularFigures(),
                                        ],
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
                );
              },
            ),
            const SizedBox(height: 5.5),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  // Elapsed time micro-chip
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: isScrubbing
                          ? widget.accent.withAlpha(28)
                          : Colors.white.withAlpha(10),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: isScrubbing
                            ? widget.accent.withAlpha(120)
                            : Colors.white.withAlpha(16),
                        width: 0.75,
                      ),
                    ),
                    child: Text(
                      widget.isLive ? 'LIVE' : _fmtClock(displayPos),
                      style: _lumaMono(
                        fontSize: 9.6,
                        fontWeight: FontWeight.w600,
                        color: isScrubbing
                            ? widget.accent
                            : Colors.white.withAlpha(212),
                      ).copyWith(
                        fontFeatures: const [ui.FontFeature.tabularFigures()],
                      ),
                    ),
                  ),

                  // Center progress percentage + total track duration readout
                  Text(
                    widget.isLive
                        ? 'ON AIR'
                        : '${(frac * 100).round()}%  /  ${_fmtClock(widget.duration)}',
                    style: _lumaMono(
                      fontSize: 9.2,
                      fontWeight: FontWeight.w500,
                      letterSpacing: 0.4,
                      color: Colors.white.withAlpha(132),
                    ).copyWith(
                      fontFeatures: const [ui.FontFeature.tabularFigures()],
                    ),
                  ),

                  // Remaining / Total time micro-chip (tap to toggle)
                  GestureDetector(
                    key: const Key('luma_duration_toggle'),
                    behavior: HitTestBehavior.opaque,
                    onTap: widget.isLive ? null : widget.onToggleTotalDuration,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withAlpha(10),
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(
                          color: Colors.white.withAlpha(16),
                          width: 0.75,
                        ),
                      ),
                      child: Text(
                        widget.isLive
                            ? 'RADIO'
                            : (widget.showTotalDuration
                                ? _fmtClock(widget.duration)
                                : '-${_fmtClock(remaining)}'),
                        style: _lumaMono(
                          fontSize: 9.6,
                          fontWeight: FontWeight.w500,
                          color: Colors.white.withAlpha(168),
                        ).copyWith(
                          fontFeatures: const [ui.FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

class _LumaDotMatrixTrackPainter extends CustomPainter {
  const _LumaDotMatrixTrackPainter({
    required this.cols,
    required this.activeCol,
    required this.accent,
    required this.midAccent,
    required this.seed,
  });

  final int cols, activeCol;
  final Color accent;
  final Color midAccent;
  final int seed;

  @override
  void paint(Canvas canvas, Size size) {
    const rows = 3;
    final colStep = size.width / math.max(1, cols);
    final rowGap = size.height / (rows + 1);
    final paint = Paint()..style = PaintingStyle.fill;

    for (int c = 0; c < cols; c++) {
      final hash = math.sin((c + 1) * 1.41 + (seed % 97) * 0.17).abs();
      final passed = c <= activeCol;
      final cx = colStep * (c + 0.5);
      for (int r = 0; r < rows; r++) {
        final cy = rowGap * (r + 1);
        final emphasized = (r == 1) || (hash > 0.45 && r == 2) || (hash > 0.72 && r == 0);
        if (passed) {
          paint.color = emphasized ? accent : midAccent.withAlpha(190);
        } else if (emphasized && c % 7 == 0) {
          paint.color = LumaPalette.blushDot.withAlpha(165);
        } else if (emphasized && c % 11 == 0) {
          paint.color = LumaPalette.lilacDot.withAlpha(165);
        } else {
          paint.color = Colors.white.withAlpha(emphasized ? 62 : 30);
        }
        canvas.drawCircle(Offset(cx, cy), emphasized ? 1.35 : 1.05, paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _LumaDotMatrixTrackPainter oldDelegate) =>
      oldDelegate.cols != cols ||
      oldDelegate.activeCol != activeCol ||
      oldDelegate.midAccent != midAccent ||
      oldDelegate.accent != accent ||
      oldDelegate.seed != seed;
}

/// 0%-200% fine-grain volume & maximizer fader (with 100% unity detent, mute,
/// UAC 2.0 DAC hardware routing, and FIXED 100% lock).
class _LumaHardwareConsoleStrip extends StatefulWidget {
  const _LumaHardwareConsoleStrip({
    required this.volume,
    required this.telemetry,
    required this.accent,
    required this.softAccent,
    required this.glowScale,
    required this.compact,
    required this.onVolumeChanged,
    required this.onHardwareVolumeChanged,
    required this.onToggleMute,
    super.key,
  });

  final double volume;
  final AudioEngineTelemetry telemetry;
  final Color accent;
  final Color softAccent;
  final double glowScale;
  final bool compact;
  final ValueChanged<double> onVolumeChanged;
  final ValueChanged<int> onHardwareVolumeChanged;
  final VoidCallback onToggleMute;

  @override
  State<_LumaHardwareConsoleStrip> createState() =>
      _LumaHardwareConsoleStripState();
}

class _LumaHardwareConsoleStripState extends State<_LumaHardwareConsoleStrip> {
  double? _dragVolume;

  void _handleDrag(double localX, double width) {
    if (width <= 0 || widget.telemetry.isFaderLockedFixed) return;
    final frac = (localX / width).clamp(0.0, 1.0);
    final snapped = _snapLumaFineVolume(frac);
    setState(() => _dragVolume = snapped);
    widget.onVolumeChanged(snapped);
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.telemetry;
    final locked = t.isFaderLockedFixed;

    final double effectiveRatio;
    final String valueBadge;
    final bool isMuted;

    if (locked) {
      effectiveRatio = 1.0;
      valueBadge = 'FIXED · 100%';
      isMuted = false;
    } else {
      final vol = (_dragVolume ?? widget.volume).clamp(0.0, 1.0);
      effectiveRatio = vol;
      final pct = (vol * 100).round();
      isMuted = vol <= 0.005;
      valueBadge = isMuted ? 'MUTE' : '$pct%';
    }

    final fillColor = locked ? LumaPalette.bitPerfectEmerald : widget.accent;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // 1. Hairline Fine Volume & Maximizer Fader Capsule
        Container(
          padding: EdgeInsets.symmetric(
            horizontal: 10,
            vertical: widget.compact ? 5 : 6.5,
          ),
          decoration: BoxDecoration(
            color: LumaPalette.obsidianGlass.withAlpha(224),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: locked
                  ? LumaPalette.bitPerfectEmerald.withAlpha(110)
                  : Colors.white.withAlpha(24),
              width: 1.0,
            ),
          ),
          child: Row(
            children: [
              GestureDetector(
                key: locked
                    ? const Key('luma_console_volume_lock_icon')
                    : const Key('luma_console_volume_mute_button'),
                behavior: HitTestBehavior.opaque,
                onTap: locked ? null : widget.onToggleMute,
                child: Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: VinylPlayerSvgIcon(
                    locked
                        ? VinylPlayerGlyph.lock
                        : (isMuted
                            ? VinylPlayerGlyph.volumeMute
                            : (effectiveRatio < 0.35
                                ? VinylPlayerGlyph.volumeLow
                                : VinylPlayerGlyph.volume)),
                    size: 16.5,
                    color: locked
                        ? LumaPalette.bitPerfectEmerald
                        : (isMuted
                            ? Colors.redAccent.shade100
                            : widget.accent),
                  ),
                ),
              ),
              Expanded(
                child: LayoutBuilder(
                  builder: (context, box) {
                    final w = box.maxWidth;
                    return GestureDetector(
                      key: const Key('luma_console_volume_fader'),
                      behavior: HitTestBehavior.opaque,
                      onTapDown: locked
                          ? null
                          : (d) => _handleDrag(d.localPosition.dx, w),
                      onHorizontalDragUpdate: locked
                          ? null
                          : (d) => _handleDrag(d.localPosition.dx, w),
                      onHorizontalDragEnd: (_) {
                        setState(() {
                          _dragVolume = null;
                        });
                      },
                      onHorizontalDragCancel: () {
                        setState(() {
                          _dragVolume = null;
                        });
                      },
                      child: SizedBox(
                        height: 22,
                        child: CustomPaint(
                          painter: _LumaVolumeFaderPainter(
                            ratio: effectiveRatio,
                            showUnityDetent: false,
                            fillColor: fillColor,
                            glowScale: widget.glowScale,
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(width: 8),
              Container(
                key: locked
                    ? const Key('luma_console_volume_fixed_badge')
                    : const Key('luma_console_volume_readout'),
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
                decoration: BoxDecoration(
                  color: locked
                      ? LumaPalette.bitPerfectEmerald.withAlpha(34)
                      : Colors.white.withAlpha(14),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  valueBadge,
                  style: _lumaMono(
                    fontSize: 9.3,
                    fontWeight: FontWeight.w600,
                    color: locked
                        ? LumaPalette.bitPerfectEmerald
                        : Colors.white.withAlpha(225),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _LumaVolumeFaderPainter extends CustomPainter {
  const _LumaVolumeFaderPainter({
    required this.ratio,
    required this.showUnityDetent,
    required this.fillColor,
    required this.glowScale,
  });

  final double ratio;
  final bool showUnityDetent;
  final Color fillColor;
  final double glowScale;

  @override
  void paint(Canvas canvas, Size size) {
    final cy = size.height / 2;
    const trackH = 3.0;
    final trackRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(0, cy - trackH / 2, size.width, trackH),
      const Radius.circular(999),
    );
    canvas.drawRRect(trackRect, Paint()..color = Colors.white.withAlpha(34));

    final fillW = (size.width * ratio).clamp(0.0, size.width);
    if (fillW > 0.5) {
      final fillRect = RRect.fromRectAndRadius(
        Rect.fromLTWH(0, cy - trackH / 2, fillW, trackH),
        const Radius.circular(999),
      );
      canvas.drawRRect(fillRect, Paint()..color = fillColor);
    }

    // Center 100% unity detent notch
    if (showUnityDetent) {
      final midX = size.width * 0.5;
      canvas.drawLine(
        Offset(midX, cy - 5),
        Offset(midX, cy + 5),
        Paint()
          ..color = Colors.white.withAlpha(150)
          ..strokeWidth = 1.4
          ..strokeCap = StrokeCap.round,
      );
    }

    // Precision thumb
    final thumbX =
        fillW.clamp(5.0, math.max(5.0, size.width - 5.0)).toDouble();
    if (glowScale > 0.1) {
      final thumbCenter = Offset(thumbX, cy);
      canvas.drawCircle(
        thumbCenter,
        11.0,
        Paint()
          ..shader = RadialGradient(
            colors: [
              fillColor.withAlpha((85 * glowScale).round()),
              Colors.transparent,
            ],
          ).createShader(Rect.fromCircle(center: thumbCenter, radius: 11.0)),
      );
    }
    canvas.drawCircle(Offset(thumbX, cy), 5.0, Paint()..color = Colors.white);
    canvas.drawCircle(
      Offset(thumbX, cy),
      5.0,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8
        ..color = fillColor,
    );
  }

  @override
  bool shouldRepaint(covariant _LumaVolumeFaderPainter oldDelegate) =>
      oldDelegate.ratio != ratio ||
      oldDelegate.fillColor != fillColor ||
      oldDelegate.showUnityDetent != showUnityDetent ||
      oldDelegate.glowScale != glowScale;
}

/// Slide 5 & Slide 8 bottom-left signal telemetry bento card (Landscape mode),
/// featuring real stream telemetry and a miniature semi-circular radial gain arc.
class _LumaSignalTelemetryBento extends StatelessWidget {
  const _LumaSignalTelemetryBento({
    required this.telemetry,
    required this.volume,
    required this.specLine,
    required this.outputLabel,
    required this.colors,
    required this.isDaylight,
    required this.isLosslessOrHiRes,
    required this.onTap,
    super.key,
  });

  final AudioEngineTelemetry telemetry;
  final double volume;
  final String specLine;
  final String outputLabel;
  final _ResolvedLumaColors colors;
  final bool isDaylight;
  final bool isLosslessOrHiRes;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final fg = isDaylight ? Colors.black : Colors.white;
    final muted = isDaylight ? Colors.black54 : Colors.white.withAlpha(142);
    final gaugeRatio = telemetry.isFaderLockedFixed
        ? 1.0
        : volume.clamp(0.0, 1.0);

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: isDaylight
              ? Colors.white
              : LumaPalette.obsidianGlass.withAlpha(220),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isDaylight
                ? Colors.black.withAlpha(18)
                : Colors.white.withAlpha(24),
            width: 1.0,
          ),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (isLosslessOrHiRes) ...[
                        SvgPicture.asset(
                          'assets/icons/apple_lossless.svg',
                          width: 15,
                          height: 10.5,
                          colorFilter: ColorFilter.mode(
                            telemetry.isBitPerfectActive
                                ? LumaPalette.bitPerfectEmerald
                                : (isDaylight ? Colors.black : colors.bright),
                            BlendMode.srcIn,
                          ),
                        ),
                        const SizedBox(width: 5),
                      ],
                      Flexible(
                        child: Text(
                          'SIGNAL TELEMETRY',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: _lumaMono(
                            fontSize: 8.8,
                            fontWeight: FontWeight.w600,
                            letterSpacing: 0.9,
                            color: muted,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    specLine,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: _lumaMono(
                      fontSize: 10.8,
                      fontWeight: FontWeight.w600,
                      color: telemetry.isBitPerfectActive
                          ? LumaPalette.bitPerfectEmerald
                          : fg,
                    ),
                  ),
                  const SizedBox(height: 1),
                  Text(
                    outputLabel,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: _lumaText(
                      fontSize: 10.5,
                      color: muted,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            // Slide 8 Semi-Circular Radial Gain Gauge
            SizedBox(
              width: 58,
              height: 36,
              child: CustomPaint(
                painter: _LumaRadialArcGaugePainter(
                  ratio: gaugeRatio,
                  accent: telemetry.isBitPerfectActive
                      ? LumaPalette.bitPerfectEmerald
                      : (isDaylight ? Colors.black : colors.bright),
                  trackColor: isDaylight
                      ? Colors.black.withAlpha(26)
                      : Colors.white.withAlpha(32),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LumaRadialArcGaugePainter extends CustomPainter {
  const _LumaRadialArcGaugePainter({
    required this.ratio,
    required this.accent,
    required this.trackColor,
  });

  final double ratio;
  final Color accent;
  final Color trackColor;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height - 4);
    final r = math.min(size.width / 2 - 4, size.height - 7);
    final rect = Rect.fromCircle(center: center, radius: r);

    canvas.drawArc(
      rect,
      math.pi,
      math.pi,
      false,
      Paint()
        ..color = trackColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0
        ..strokeCap = StrokeCap.round,
    );

    final sweep = math.pi * ratio.clamp(0.0, 1.0);
    canvas.drawArc(
      rect,
      math.pi,
      sweep,
      false,
      Paint()
        ..color = accent
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4
        ..strokeCap = StrokeCap.round,
    );

    final needleAngle = math.pi + sweep;
    final tip = Offset(
      center.dx + math.cos(needleAngle) * (r + 1.5),
      center.dy + math.sin(needleAngle) * (r + 1.5),
    );
    canvas.drawLine(
      center,
      tip,
      Paint()
        ..color = accent.withAlpha(210)
        ..strokeWidth = 1.2,
    );
    canvas.drawCircle(tip, 2.6, Paint()..color = accent);
    canvas.drawCircle(center, 2.0, Paint()..color = accent.withAlpha(180));
  }

  @override
  bool shouldRepaint(covariant _LumaRadialArcGaugePainter oldDelegate) =>
      oldDelegate.ratio != ratio || oldDelegate.accent != accent;
}

/// Behance Slide 5 Right-Side Staggered Vertical Queue Timeline (`01..04`).
class _LumaStaggeredQueueRail extends StatelessWidget {
  const _LumaStaggeredQueueRail({
    required this.queue,
    required this.currentIndex,
    required this.currentTrack,
    required this.isPlaying,
    required this.pulse,
    required this.colors,
    required this.glowScale,
    required this.onSelectQueueIndex,
    required this.onOpenFullQueue,
    super.key,
  });

  final List<MediaTrack> queue;
  final int currentIndex;
  final MediaTrack currentTrack;
  final bool isPlaying;
  final Animation<double> pulse;
  final _ResolvedLumaColors colors;
  final double glowScale;
  final ValueChanged<int> onSelectQueueIndex;
  final VoidCallback onOpenFullQueue;

  @override
  Widget build(BuildContext context) {
    final effectiveQueue = queue.isNotEmpty ? queue : <MediaTrack>[currentTrack];
    final safeStart = currentIndex >= 0 && currentIndex < effectiveQueue.length
        ? currentIndex
        : 0;
    final visibleCount = math.min(4, effectiveQueue.length - safeStart);
    final entries = <({int index, MediaTrack track})>[
      for (int i = 0; i < visibleCount; i++)
        (index: safeStart + i, track: effectiveQueue[safeStart + i]),
    ];

    final mediaPad = MediaQuery.paddingOf(context);
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF050704).withAlpha(235),
        border: Border(
          left: BorderSide(color: Colors.white.withAlpha(18), width: 1),
        ),
      ),
      padding: EdgeInsets.fromLTRB(
        12,
        mediaPad.top + 12,
        12,
        mediaPad.bottom + 12,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onOpenFullQueue,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Up Next',
                  style: _lumaText(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w500,
                    color: Colors.white.withAlpha(224),
                  ),
                ),
                Text(
                  '${effectiveQueue.length}',
                  style: _lumaMono(
                    fontSize: 10,
                    color: Colors.white.withAlpha(128),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Expanded(
            child: Stack(
              children: [
                // Center vertical hairline timeline spine
                Positioned.fill(
                  child: Center(
                    child: Container(
                      width: 1,
                      margin: const EdgeInsets.symmetric(vertical: 14),
                      color: Colors.white.withAlpha(28),
                    ),
                  ),
                ),
                Column(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    for (int rowIdx = 0; rowIdx < entries.length; rowIdx++)
                      _buildQueueTimelineNode(
                        context,
                        entry: entries[rowIdx],
                        displayOrdinal: rowIdx + 1,
                        isActive: entries[rowIdx].index == safeStart,
                        staggerRight: rowIdx.isOdd,
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildQueueTimelineNode(BuildContext context, {
    required ({int index, MediaTrack track}) entry,
    required int displayOrdinal,
    required bool isActive,
    required bool staggerRight,
  }) {
    final code = displayOrdinal.toString().padLeft(2, '0');
    final tile = Container(
      width: 46,
      height: 46,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        gradient: RadialGradient(
          center: const Alignment(0.0, 0.25),
          radius: 0.85,
          colors: isActive
              ? [colors.bright, colors.dark]
              : [
                  Colors.white.withAlpha(78),
                  const Color(0xFF181A17),
                ],
        ),
        border: Border.all(
          color: isActive
              ? colors.bright
              : Colors.white.withAlpha(36),
          width: 1.0,
        ),
        boxShadow: isActive && glowScale > 0.1
            ? [
                BoxShadow(
                  color: colors.bright.withAlpha((72 * glowScale).round()),
                  blurRadius: 12 * glowScale,
                ),
              ]
            : null,
      ),
      child: Center(
        child: Text(
          code,
          style: _lumaMono(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: isActive ? Colors.black : Colors.white.withAlpha(215),
          ),
        ),
      ),
    );

    final info = Expanded(
      child: Column(
        crossAxisAlignment:
            staggerRight ? CrossAxisAlignment.end : CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            context.musicTitle(entry.track.title),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: staggerRight ? TextAlign.right : TextAlign.left,
            style: _lumaText(
              fontSize: 11,
              fontWeight: isActive ? FontWeight.w600 : FontWeight.w400,
              color: isActive ? Colors.white : Colors.white.withAlpha(160),
            ),
          ),
          const SizedBox(height: 2),
          if (isActive)
            RepaintBoundary(
              child: SizedBox(
                width: 42,
                height: 12,
                child: CustomPaint(
                  painter: _LumaDotMatrixEqualizerPainter(
                    pulse: pulse,
                    isPlaying: isPlaying,
                    accent: colors.bright,
                    columns: 7,
                  ),
                ),
              ),
            )
          else
            Text(
              context.musicArtist(entry.track.artist),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: staggerRight ? TextAlign.right : TextAlign.left,
              style: _lumaText(
                fontSize: 9.5,
                color: Colors.white.withAlpha(110),
              ),
            ),
        ],
      ),
    );

    return GestureDetector(
      key: Key('luma_queue_rail_item_${entry.index}'),
      behavior: HitTestBehavior.opaque,
      onTap: () => onSelectQueueIndex(entry.index),
      child: Row(
        children: staggerRight
            ? [info, const SizedBox(width: 8), tile]
            : [tile, const SizedBox(width: 8), info],
      ),
    );
  }
}

class _LumaContextPill extends StatelessWidget {
  const _LumaContextPill({
    required this.tag,
    required this.label,
    required this.accent,
    required this.lightSurface,
    required this.onTap,
    super.key,
  });

  final String tag;
  final String label;
  final Color accent;
  final bool lightSurface;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
        decoration: BoxDecoration(
          color: lightSurface
              ? LumaPalette.obsidian
              : LumaPalette.obsidianGlass.withAlpha(218),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: lightSurface
                ? Colors.black
                : Colors.white.withAlpha(28),
            width: 0.9,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            VinylPlayerSvgIcon(
              VinylPlayerGlyph.queue,
              size: 11.5,
              color: accent,
            ),
            const SizedBox(width: 5),
            Text(
              tag,
              style: _lumaMono(
                fontSize: 9,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.6,
                color: Colors.white.withAlpha(155),
              ),
            ),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: _lumaText(
                  fontSize: 11,
                  fontWeight: FontWeight.w500,
                  color: Colors.white.withAlpha(235),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LumaIconCircleButton extends StatelessWidget {
  const _LumaIconCircleButton({
    required this.lightSurface,
    required this.semanticLabel,
    required this.onTap,
    required this.child,
    super.key,
  });

  final bool lightSurface;
  final String semanticLabel;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final isMinx = context.tokens.isMinxM3e;
    return RepaintBoundary(
      child: JiggTapRegion(
        child: MinxM3eSpringTap(
          semanticLabel: semanticLabel,
          pressedScale: 0.90,
          onTap: onTap,
          child: Container(
            width: isMinx ? 36 : 34,
            height: isMinx ? 36 : 34,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(isMinx ? 14 : 999),
              color: lightSurface
                  ? Colors.white.withAlpha(235)
                  : LumaPalette.obsidianGlass.withAlpha(218),
              border: Border.all(
                color: lightSurface
                    ? Colors.black.withAlpha(22)
                    : Colors.white.withAlpha(28),
                width: 0.9,
              ),
            ),
            child: Center(child: child),
          ),
        ),
      ),
    );
  }
}

class _LumaTransportCircleButton extends StatelessWidget {
  const _LumaTransportCircleButton({
    required this.size,
    required this.filled,
    required this.active,
    required this.accent,
    required this.glowScale,
    required this.semanticLabel,
    required this.onTap,
    required this.child,
    this.badgeText,
    super.key,
  });

  final double size;
  final bool filled;
  final bool active;
  final Color accent;
  final double glowScale;
  final String semanticLabel;
  final VoidCallback onTap;
  final Widget child;
  final String? badgeText;

  @override
  Widget build(BuildContext context) {
    final isMinx = context.tokens.isMinxM3e;
    final effectiveWidth = isMinx && filled ? size * 1.18 : size;
    return RepaintBoundary(
      child: MinxM3eSpringTap(
        semanticLabel: semanticLabel,
        pressedScale: 0.90,
        onTap: onTap,
        child: SizedBox(
          width: effectiveWidth,
          height: size,
          child: Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.center,
            children: [
              AnimatedContainer(
                duration: MinxM3ePlayerMotion.fast,
                curve: MinxM3ePlayerMotion.emphasizedDecelerate,
                width: effectiveWidth,
                height: size,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(
                    isMinx && !filled && active ? size * 0.34 : size / 2,
                  ),
                  color: filled
                      ? (isMinx
                          ? LumaPalette.obsidianGlass.withAlpha(235)
                          : LumaPalette.obsidianGlass.withAlpha(224))
                      : (active
                          ? accent.withAlpha(isMinx ? 42 : 32)
                          : (isMinx
                              ? Colors.white.withAlpha(12)
                              : Colors.transparent)),
                  border: filled || active || isMinx
                      ? Border.all(
                          color: active
                              ? accent.withAlpha(140)
                              : Colors.white.withAlpha(28),
                          width: isMinx ? 0.85 : 1.0,
                        )
                      : null,
                ),
                child: Center(child: child),
              ),
              if (badgeText != null)
                Positioned(
                  right: -2,
                  top: -2,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: 1,
                    ),
                    decoration: BoxDecoration(
                      color: accent,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      badgeText!,
                      style: _lumaMono(
                        fontSize: 7.5,
                        fontWeight: FontWeight.w800,
                        color: Colors.black,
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

class _LumaHeroPlayButton extends StatelessWidget {
  const _LumaHeroPlayButton({
    required this.size,
    required this.isPlaying,
    this.isBuffering = false,
    required this.accent,
    required this.dark,
    required this.glowScale,
    required this.onTap,
    super.key,
  });

  final double size;
  final bool isPlaying;
  final bool isBuffering;
  final Color accent;
  final Color dark;
  final double glowScale;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    if (context.tokens.isMinxM3e) {
      return MinxM3eExpressivePlayButton(
        isPlaying: isPlaying,
        isBuffering: isBuffering,
        width: size * 1.16,
        height: size,
        iconSize: size * 0.48,
        fillColor: isPlaying ? accent : Colors.white.withAlpha(242),
        iconColor: const Color(0xFF101014),
        borderColor: Colors.white.withAlpha(isPlaying ? 95 : 150),
        forceDark: true,
        onTap: onTap,
      );
    }

    final topTone = Color.lerp(accent, Colors.white, 0.14)!;
    final bottomTone = Color.lerp(accent, dark, 0.14)!;

    return Semantics(
      button: true,
      label: isPlaying ? 'Pause' : 'Play',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOutCubic,
          width: size,
          height: size,
          padding: const EdgeInsets.all(3.0),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(
              color: isPlaying
                  ? accent.withAlpha(115)
                  : Colors.white.withAlpha(42),
              width: 1.0,
            ),
          ),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOutCubic,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: isPlaying
                    ? [topTone, accent, bottomTone]
                    : [
                        Colors.white.withAlpha(245),
                        Colors.white.withAlpha(222),
                      ],
              ),
              border: Border.all(
                color: Colors.white.withAlpha(isPlaying ? 95 : 150),
                width: 0.85,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withAlpha(128),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
                if (isPlaying && glowScale > 0.1)
                  BoxShadow(
                    color: accent.withAlpha((46 * glowScale).round()),
                    blurRadius: 14 * glowScale,
                    offset: const Offset(0, 2),
                  ),
              ],
            ),
            child: Center(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 160),
                transitionBuilder: (child, anim) => ScaleTransition(
                  scale: Tween<double>(begin: 0.78, end: 1.0).animate(anim),
                  child: FadeTransition(opacity: anim, child: child),
                ),
                child: isBuffering
                    ? SizedBox(
                        key: const ValueKey<String>('loading'),
                        width: size * 0.36,
                        height: size * 0.36,
                        child: const CircularProgressIndicator(
                          strokeWidth: 2.4,
                          color: Color(0xFF0A0D07),
                        ),
                      )
                    : VinylPlayerSvgIcon(
                        isPlaying
                            ? VinylPlayerGlyph.pause
                            : VinylPlayerGlyph.play,
                        key: ValueKey<bool>(isPlaying),
                        size: size * 0.36,
                        color: const Color(0xFF0A0D07),
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Slide 5 frosted pill bottom dock housing Lyrics, Sound Studio FX, and Queue.
class _LumaBottomCapsuleDock extends ConsumerWidget {
  const _LumaBottomCapsuleDock({
    required this.accent,
    required this.compact,
    required this.onOpenLyrics,
    required this.onOpenFx,
    required this.onOpenQueue,
    super.key,
  });

  final Color accent;
  final bool compact;
  final VoidCallback onOpenLyrics;
  final VoidCallback onOpenFx;
  final VoidCallback onOpenQueue;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isExternalOutput = ref.watch(
      audioOutputProvider.select((o) => o.isExternalActive),
    );
    final tokens = context.tokens;
    final outputAccent = tokens.isMinimal
        ? tokens.resolvedMinimalAudioOutputColor(Brightness.dark)
        : accent;

    Widget tab({
      required Key key,
      Widget? iconOverride,
      VinylPlayerGlyph? glyph,
      required String label,
      bool highlighted = false,
      Color? highlightColor,
      required VoidCallback onTap,
    }) {
      return Expanded(
        child: Semantics(
          button: true,
          label: label,
          child: GestureDetector(
            key: key,
            behavior: HitTestBehavior.opaque,
            onTap: () {
              HapticFeedback.selectionClick();
              onTap();
            },
            child: Padding(
              padding: EdgeInsets.symmetric(vertical: compact ? 6.5 : 8),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  iconOverride ??
                      VinylPlayerSvgIcon(
                        glyph!,
                        size: 14.5,
                        color: accent,
                      ),
                  const SizedBox(width: 4.5),
                  Flexible(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: _lumaText(
                        fontSize: 10.8,
                        fontWeight:
                            highlighted ? FontWeight.w700 : FontWeight.w500,
                        color: highlighted
                            ? (highlightColor ?? accent)
                            : Colors.white.withAlpha(224),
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

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
      decoration: BoxDecoration(
        color: LumaPalette.obsidianGlass.withAlpha(228),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color: Colors.white.withAlpha(26),
          width: 0.95,
        ),
      ),
      child: Row(
        children: [
          tab(
            key: const Key('now_playing_lyrics_button'),
            glyph: VinylPlayerGlyph.lyrics,
            label: 'Lyrics',
            onTap: onOpenLyrics,
          ),
          Container(width: 0.8, height: 14, color: Colors.white.withAlpha(28)),
          tab(
            key: const Key('now_playing_fx_button'),
            glyph: VinylPlayerGlyph.soundFx,
            label: 'FX',
            onTap: onOpenFx,
          ),
          Container(width: 0.8, height: 14, color: Colors.white.withAlpha(28)),
          tab(
            key: const Key('now_playing_audio_output_button'),
            iconOverride: TyfsIcon(
              TyfsIconGlyph.cast,
              size: 14.5,
              color: isExternalOutput ? outputAccent : accent,
            ),
            label: 'Output',
            highlighted: isExternalOutput,
            highlightColor: outputAccent,
            onTap: () => ConnectDeviceSheet.show(context),
          ),
          Container(width: 0.8, height: 14, color: Colors.white.withAlpha(28)),
          tab(
            key: const Key('now_playing_queue_button'),
            glyph: VinylPlayerGlyph.queue,
            label: 'Queue',
            onTap: onOpenQueue,
          ),
        ],
      ),
    );
  }
}
