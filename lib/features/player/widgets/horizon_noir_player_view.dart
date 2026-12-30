import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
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
import 'ambient_artwork_mesh.dart';
import 'connect_device_sheet.dart';
import 'horizon_ambient.dart';
import 'horizon_nightcore_lyrics.dart';
import 'kinetic_lyrics_clock.dart';
import 'kinetic_word_lyrics.dart';
import 'player_wave_math.dart';
import 'quality_picker_sheet.dart';
import 'signal_path_sheet.dart';
import 'video_stage.dart';
import '../player_visibility.dart';
import 'vinyl_player_svg_icons.dart';

/// Editorial split-tone **Horizon** music player appearance:
/// - Warm ivory parchment paper upper-left canvas cut diagonally by an organic
///   jagged coastal-cliff contour into a deep matte obsidian right & lower deck
/// - Spinning framed editorial vinyl medallion with live track metadata &
///   interactive hairline scrubber
/// - Kinetic **Flash Lyrics** editorial block on the paper canvas with live
///   word/syllable ink fill, flash-in sweep, animated calligraphic flourish,
///   and rotated vertical editorial micro-stamp
/// - High-contrast silver-gelatin (or optional color-print) album artwork
///   horizon feathered between the paper canvas and an animated coastal tide
/// - Vertical right-cliff **Music Controls** rail (Play/Pause, Next, Prev,
///   Shuffle, Repeat, Like, Queue, Lyrics)
/// - Dynamic editorial telemetry headline (`Bit-Perfect / Direct PCM`,
///   `Sound Lab`, or `Now Playing`), 5-button audio feature dock
///   (**BIT-PERFECT**, **SIGNAL**, **FX LAB**, **QUALITY**, **MORE**),
///   and signature interactive Up Next / Queue dock bar.
class HorizonNoirPlayerView extends ConsumerStatefulWidget {
  const HorizonNoirPlayerView({
    required this.track,
    required this.playback,
    required this.controller,
    required this.fx,
    required this.atmosphere,
    required this.adaptiveColorEnabled,
    required this.isFav,
    required this.isVideoStageActive,
    required this.showDoubleTapHeart,
    required this.onDismiss,
    required this.onToggleFavorite,
    required this.onOpenAppearancePicker,
    required this.onOpenMore,
    required this.onOpenLyrics,
    required this.onOpenFx,
    required this.onOpenQueue,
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
  final bool showDoubleTapHeart;
  final VoidCallback onDismiss;
  final void Function({bool showBurst}) onToggleFavorite;
  final VoidCallback onOpenAppearancePicker;
  final VoidCallback onOpenMore;
  final VoidCallback onOpenLyrics;
  final VoidCallback onOpenFx;
  final VoidCallback onOpenQueue;
  final VoidCallback? onOpenArtist;

  @override
  ConsumerState<HorizonNoirPlayerView> createState() =>
      _HorizonNoirPlayerViewState();
}

class _HorizonNoirPlayerViewState extends ConsumerState<HorizonNoirPlayerView>
    with TickerProviderStateMixin, WidgetsBindingObserver {
  static const Color _kIvoryPaper = Color(0xFFF6EFEA);
  static const Color _kObsidian = Color(0xFF151619);
  static const Color _kInk = Color(0xFF161619);
  static const Color _kRose = Color(0xFFF27396);

  static const double _kCruiseAngularVel = (9.0 / 60.0) * 2 * math.pi;

  late final Ticker _discSpinTicker;
  final _curveCache = HorizonCurveCache();
  final _ambientClock = HorizonAmbientClock();
  bool _stageVisible = false;
  final ValueNotifier<double> _throttledAmbientWaveNotifier =
      ValueNotifier<double>(0.0);
  late final Animation<double> _throttledAmbientWaveAnimation =
      Animation<double>.fromValueListenable(_throttledAmbientWaveNotifier);
  double _discVelocityRadPerSec = 0.0;
  final _discAnchor = DiscPlaybackAnchor();
  final ValueNotifier<double> _discAngle = ValueNotifier<double>(0.0);
  Duration? _lastSpinElapsed;
  bool _monochromeArtwork = false;
  bool _isAppForeground = true;
  bool _hasWindowFocus = true;
  bool _cachedReduceMotion = false;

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
    _discSpinTicker = createTicker(_onDiscSpinTick);
  }

  void _onWindowFocusChanged() {
    final nextFocus = AppWindowFocus.instance.hasFocus;
    if (nextFocus == _hasWindowFocus) return;
    _hasWindowFocus = nextFocus;
    _syncMotion(reduceMotion: _cachedReduceMotion);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final nextForeground = state == AppLifecycleState.resumed;
    if (nextForeground == _isAppForeground) return;
    _isAppForeground = nextForeground;
    _syncMotion(reduceMotion: _cachedReduceMotion);
  }

  Duration? _ambientStart;

  void _onDiscSpinTick(Duration elapsed) {
    final playing = widget.playback.isPlaying;
    if (playing) {
      final phase = _ambientClock.advance(elapsed - (_ambientStart ??= elapsed));
      if (phase != null) _throttledAmbientWaveNotifier.value = phase;
    }
    final prev = _lastSpinElapsed;
    _lastSpinElapsed = elapsed;
    if (prev == null) return;

    final dtSec = (elapsed - prev).inMicroseconds / 1e6;
    if (dtSec <= 0 || (playing && dtSec > 0.2)) return;

    final target = playing ? _kCruiseAngularVel : 0.0;
    final rate = playing ? 12.0 : 4.8;
    _discVelocityRadPerSec += (target - _discVelocityRadPerSec) *
        (1.0 - math.exp(-dtSec * rate));
    if (!playing && _discVelocityRadPerSec < 0.004) {
      _discVelocityRadPerSec = 0;
      _discSpinTicker.stop();
      _lastSpinElapsed = null;
      return;
    }
    // Calm 9 RPM editorial spin at full native display refresh rate.
    _discAngle.value =
        (_discAngle.value + dtSec * _discVelocityRadPerSec) % (2 * math.pi);
  }

  void _syncMotion({required bool reduceMotion}) {
    _cachedReduceMotion = reduceMotion;
    final visible = !reduceMotion && _canAnimate;
    final playing = visible && widget.playback.isPlaying;
    if (!playing && _ambientStart != null) {
      _ambientClock.hold();
      _ambientStart = null;
    }
    // The mini disc alone may finish coasting after pause.
    if (!visible || (!playing && _discVelocityRadPerSec == 0)) {
      if (_discSpinTicker.isActive) {
        _discSpinTicker.stop();
        _lastSpinElapsed = null;
      }
      _discVelocityRadPerSec = 0;
    } else if (!_discSpinTicker.isActive) {
      _discSpinTicker.start();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    AppWindowFocus.instance.hasFocusListenable
        .removeListener(_onWindowFocusChanged);
    _discSpinTicker.dispose();
    _curveCache.dispose();
    _throttledAmbientWaveNotifier.dispose();
    _discAngle.dispose();
    super.dispose();
  }

  String _formatClock(Duration d) {
    final totalSec = d.inSeconds.clamp(0, 35999);
    final mins = totalSec ~/ 60;
    final secs = totalSec % 60;
    return '${mins.toString().padLeft(2, '0')}:${secs.toString().padLeft(2, '0')}';
  }

  /// Resolves the main upper-left Horizon canvas color.
  /// When Adaptive Player Theme is enabled and a track cover color has been
  /// extracted, adapts the ivory background into a vivid, contrast-safe cover
  /// tone (honoring Adaptive Player Theme even under Minimal Color Scheme).
  /// Derives a rich, contrast-safe cover-tinted ivory accent (used for the
  /// primary Pause/Play pill fill and soft light accents).
  Color _resolvePaperColor() {
    if (!widget.adaptiveColorEnabled || widget.atmosphere.isDefault) {
      return _kIvoryPaper;
    }
    final hsl = HSLColor.fromColor(widget.atmosphere.glowColor);
    final isNearGray = hsl.saturation < 0.08;
    final adaptedSat =
        isNearGray ? 0.08 : (hsl.saturation * 0.96).clamp(0.42, 0.78);
    final adaptedLightness = isNearGray ? 0.87 : 0.83;
    return HSLColor.fromAHSL(
      1.0,
      hsl.hue,
      adaptedSat,
      adaptedLightness,
    ).toColor();
  }

  /// Derives a luminous, richly saturated accent from the cover art for the
  /// S-curve rim glow, wavy scrubber bloom, active lyric highlight pill,
  /// Now Playing equalizer, active feature dock icon, and bottom progress bar.
  Color _resolveVibrantAccent({required bool isLiquidGlass}) {
    if (!widget.adaptiveColorEnabled || widget.atmosphere.isDefault) {
      return isLiquidGlass ? _kRose : _kIvoryPaper;
    }
    final hsl = HSLColor.fromColor(widget.atmosphere.glowColor);
    final isNearGray = hsl.saturation < 0.08;
    if (isNearGray) {
      return HSLColor.fromAHSL(1.0, hsl.hue, 0.10, 0.80).toColor();
    }
    return HSLColor.fromAHSL(
      1.0,
      hsl.hue,
      (0.64 + hsl.saturation * 0.28).clamp(0.68, 0.92),
      0.62,
    ).toColor();
  }

  /// Derives a deep, velvety obsidian backdrop infused with the cover's exact
  /// hue (e.g. obsidian-maroon on red/ember covers, midnight-navy on blue).
  Color _resolveObsidianColor() {
    if (!widget.adaptiveColorEnabled || widget.atmosphere.isDefault) {
      return _kObsidian;
    }
    final hsl = HSLColor.fromColor(widget.atmosphere.glowColor);
    final isNearGray = hsl.saturation < 0.08;
    final velvet = HSLColor.fromAHSL(
      1.0,
      hsl.hue,
      isNearGray ? 0.05 : (hsl.saturation * 0.72).clamp(0.20, 0.52),
      0.055,
    ).toColor();
    return Color.lerp(_kObsidian, velvet, 0.88) ?? velvet;
  }

  bool _isHiResOrLossless(AudioEngineTelemetry telemetry) {
    final stream = widget.playback.activeStream;
    if (stream != null) return stream.isHiRes || stream.isLossless;
    return telemetry.isSourceLossless ||
        widget.fx.quality == StreamQuality.hires ||
        widget.fx.quality == StreamQuality.lossless;
  }

  bool _isFxActive() {
    if (widget.fx.masterBypass) return false;
    return widget.fx.activeMacro != VibeMacro.original ||
        widget.fx.spatial8d ||
        widget.fx.eqBands.any((g) => g.abs() > 0.1) ||
        widget.fx.reverbWet > 0.01 ||
        widget.fx.delayMix > 0.01;
  }

  String _shortCodecBadge(AudioEngineTelemetry telemetry) {
    if (widget.track.isLive) return 'LIVE';
    final stream = widget.playback.activeStream;
    if (stream != null) {
      if (stream.isHiRes) return 'HI-RES';
      if (stream.isLossless) return 'FLAC';
      if (stream.codec.isNotEmpty) return stream.codec.toUpperCase();
    }
    if (telemetry.isSourceLossless) return 'FLAC';
    if (telemetry.codecName.isNotEmpty) {
      return telemetry.codecName.toUpperCase();
    }
    return widget.fx.quality.shortLabel.toUpperCase();
  }

  String _telemetryLeftLine(AudioEngineTelemetry telemetry) {
    if (widget.track.isLive) {
      return 'ON AIR | LIVE RADIO';
    }
    final stream = widget.playback.activeStream;
    final codec = _shortCodecBadge(telemetry);
    final sr = stream != null && stream.sampleRateHz > 0
        ? stream.sampleRateHz
        : telemetry.sourceSampleRate;
    final bits = stream != null && stream.bitDepth > 0
        ? stream.bitDepth
        : telemetry.sourceBitDepth;
    final kbps = stream != null && stream.bitrateKbps > 0
        ? stream.bitrateKbps
        : telemetry.bitrateKbps;
    if (_isHiResOrLossless(telemetry)) {
      final base = '$codec | $bits-BIT / ${formatSampleRateKhz(sr)}';
      return kbps > 0 ? '$base | $kbps KBPS' : base;
    }
    if (kbps > 0) {
      return '$codec | $kbps KBPS';
    }
    return '$codec | ${formatSampleRateKhz(sr)}';
  }

  @override
  Widget build(BuildContext context) {
    final cfg = ref.watch(
      appSettingsProvider.select(
        (s) => (
          minimalColorScheme: s.minimalColorScheme,
          flashingLyrics: s.vinylDeckFlashingLyrics,
          flashLyricsStyle: s.horizonFlashLyricsStyle,
          coverTransitionStyle: s.horizonCoverTransitionStyle,
          showCoverStamp: s.horizonShowCoverStamp,
          showFormatBadges: s.miscShowAudioFormatBadges,
          reduceMotion: s.reduceMotion,
        ),
      ),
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
        ),
      ),
    );
    final audioTelemetry = ref.read(audioEngineProvider);
    final audioEngineCtrl = ref.read(audioEngineProvider.notifier);

    final targetRightAccentColor = _resolvePaperColor();
    final isLiquidGlass =
        cfg.coverTransitionStyle == HorizonCoverTransitionStyle.liquidGlass;
    final targetObsidianColor = _resolveObsidianColor();
    final targetPaperColor = isLiquidGlass
        ? (widget.atmosphere.isDefault
            ? Color.lerp(
                const Color(0xFF0A0C12),
                targetObsidianColor,
                0.45,
              )!
            : Color.lerp(
                const Color(0xFF090B10),
                widget.atmosphere.darkTop,
                0.88,
              )!)
        : targetRightAccentColor;
    final targetVibrantAccent = _resolveVibrantAccent(
      isLiquidGlass: isLiquidGlass,
    );

    _stageVisible = TickerMode.valuesOf(context).enabled;
    final resumedAngle = _discAnchor.update(
      visible: _stageVisible,
      trackId: widget.track.id,
      position: widget.controller.positionListenable.value,
      angle: _discAngle.value,
      radiansPerSecond: !cfg.reduceMotion
          ? _kCruiseAngularVel
          : 0.0,
    );
    if (resumedAngle != null) {
      _discAngle.value = resumedAngle;
      _lastSpinElapsed = null;
      _discVelocityRadPerSec =
          widget.playback.isPlaying && !cfg.reduceMotion ? _kCruiseAngularVel : 0.0;
    }

    _syncMotion(reduceMotion: cfg.reduceMotion);

    final upcomingTrack = SkiftAudioController.peekUpcomingTrack(
      widget.playback,
    );

    final bgColorDuration = cfg.reduceMotion
        ? Duration.zero
        : (isLiquidGlass
            ? const Duration(milliseconds: 780)
            : const Duration(milliseconds: 380));
    final bgColorCurve = isLiquidGlass
        ? Curves.easeInOutCubicEmphasized
        : Curves.easeOutCubic;

    return TweenAnimationBuilder<Color?>(
      tween: ColorTween(end: targetPaperColor),
      duration: bgColorDuration,
      curve: bgColorCurve,
      builder: (context, animatedPaper, _) {
        final paperColor = animatedPaper ?? targetPaperColor;
        return TweenAnimationBuilder<Color?>(
          tween: ColorTween(end: targetRightAccentColor),
          duration: bgColorDuration,
          curve: bgColorCurve,
          builder: (context, animatedAccent, _) {
            final rightAccentColor =
                animatedAccent ?? targetRightAccentColor;
            return TweenAnimationBuilder<Color?>(
              tween: ColorTween(end: targetObsidianColor),
              duration: bgColorDuration,
              curve: bgColorCurve,
              builder: (context, animatedObsidian, _) {
                final obsidianColor = animatedObsidian ?? targetObsidianColor;
                return TweenAnimationBuilder<Color?>(
                  tween: ColorTween(end: targetVibrantAccent),
                  duration: bgColorDuration,
                  curve: bgColorCurve,
                  builder: (context, animatedVibrant, _) {
                    final vibrantAccent =
                        animatedVibrant ?? targetVibrantAccent;
                    return LayoutBuilder(
                      builder: (context, constraints) {
                        final fullW = constraints.maxWidth;
                        final fullH = constraints.maxHeight;
                        final pad = MediaQuery.paddingOf(context);
                        final isLandscape = fullW > fullH || fullW >= 600;
                        final isCompact = fullH < 700;
                        final isTiny = fullH < 630;

                        if (isLandscape) {
                          return _buildLandscapeLayout(
                            context: context,
                            fullW: fullW,
                            fullH: fullH,
                            pad: pad,
                            paperColor: paperColor,
                            rightAccentColor: rightAccentColor,
                            obsidianColor: obsidianColor,
                            vibrantAccent: vibrantAccent,
                            flashingLyricsEnabled: cfg.flashingLyrics,
                            flashLyricsStyle: cfg.flashLyricsStyle,
                            coverTransitionStyle: cfg.coverTransitionStyle,
                            showCoverStamp: cfg.showCoverStamp,
          showFormatBadges: cfg.showFormatBadges,
                            reduceMotion: cfg.reduceMotion,
                            audioTelemetry: audioTelemetry,
                            audioEngineCtrl: audioEngineCtrl,
                            upcomingTrack: upcomingTrack,
                          );
                        }

                        return _buildPortraitLayout(
                          context: context,
                          fullW: fullW,
                          fullH: fullH,
                          pad: pad,
                          isCompact: isCompact,
                          isTiny: isTiny,
                          paperColor: paperColor,
                          rightAccentColor: rightAccentColor,
                          obsidianColor: obsidianColor,
                          vibrantAccent: vibrantAccent,
                          flashingLyricsEnabled: cfg.flashingLyrics,
                          flashLyricsStyle: cfg.flashLyricsStyle,
                          coverTransitionStyle: cfg.coverTransitionStyle,
                          showCoverStamp: cfg.showCoverStamp,
          showFormatBadges: cfg.showFormatBadges,
                          reduceMotion: cfg.reduceMotion,
                          audioTelemetry: audioTelemetry,
                          audioEngineCtrl: audioEngineCtrl,
                          upcomingTrack: upcomingTrack,
                        );
                      },
                    );
                  },
                );
              },
            );
          },
        );
      },
    );
  }

  Widget _buildPortraitLayout({
    required BuildContext context,
    required double fullW,
    required double fullH,
    required EdgeInsets pad,
    required bool isCompact,
    required bool isTiny,
    required Color paperColor,
    required Color rightAccentColor,
    required Color obsidianColor,
    required Color vibrantAccent,
    required bool flashingLyricsEnabled,
    required HorizonFlashLyricsStyle flashLyricsStyle,
    required HorizonCoverTransitionStyle coverTransitionStyle,
    required bool showCoverStamp,
    required bool showFormatBadges,
    required bool reduceMotion,
    required AudioEngineTelemetry audioTelemetry,
    required AudioEngineController audioEngineCtrl,
    required MediaTrack? upcomingTrack,
  }) {
    final safeTop = pad.top;
    final safeBottom = pad.bottom;
    final leftPaperMaxW = (fullW * 0.62).clamp(180.0, fullW - 130.0);
    final discSize = isTiny ? 48.0 : (isCompact ? 56.0 : 64.0);
    final lowerDeckSafeMargin = math.max(safeBottom + 10.0, 14.0) +
        (isTiny ? 192.0 : (isCompact ? 208.0 : 224.0));
    final horizonBottomFrac =
        ((fullH - lowerDeckSafeMargin) / fullH).clamp(0.62, 0.73);
    final topClearY = math.max(safeTop + 6.0, fullH * 0.052);
    final rightRailTop = safeTop + (isTiny ? 56.0 : (isCompact ? 68.0 : 84.0));
    final rightRailHeight =
        (fullH * (horizonBottomFrac - 0.07) - rightRailTop - 8.0)
            .clamp(210.0, 390.0);
    final stampTop = (safeTop + (isCompact ? 196.0 : 244.0))
        .clamp(fullH * 0.285, fullH * 0.345);

    return Stack(
      key: const Key('horizon_noir_player_root'),
      fit: StackFit.expand,
      children: [
        // 0. Base obsidian canvas
        ColoredBox(color: obsidianColor),

        // 1. Clipped upper-left warm ivory paper + centered, lifted album artwork
        Positioned.fill(
          child: _HorizonPaperLayer(
            clipper: HorizonPaperClipper(
              cache: _curveCache,
              bottomFraction: horizonBottomFrac,
              topClearY: topClearY,
              waveAnimation: reduceMotion ? null : _throttledAmbientWaveAnimation,
            ),
            child: Stack(
                fit: StackFit.expand,
                children: [
                  ColoredBox(
                    key: const Key('horizon_paper_canvas'),
                    color: paperColor,
                  ),

                // Optional liquid-glass ambient background bloom & refractive sheen
                if (coverTransitionStyle ==
                    HorizonCoverTransitionStyle.liquidGlass)
                  Positioned.fill(
                    child: IgnorePointer(
                      child: _HorizonLiquidGlassBackgroundLayer(
                        key: const Key('horizon_liquid_glass_background'),
                        track: widget.track,
                        paperColor: paperColor,
                        obsidianColor: obsidianColor,
                        atmosphere: widget.atmosphere,
                        monochromeArtwork: _monochromeArtwork,
                        reduceMotion: reduceMotion,
                        stageSize: math.max(fullW, fullH),
                        waveAnimation: _throttledAmbientWaveAnimation,
                      ),
                    ),
                  ),

                // Subtle editorial paper grain lines (editorial paper fade only)
                if (coverTransitionStyle !=
                    HorizonCoverTransitionStyle.liquidGlass)
                  Positioned.fill(
                    child: IgnorePointer(
                      child: CustomPaint(
                        painter: _EditorialPaperGrainPainter(
                          inkColor: _kInk.withAlpha(8),
                        ),
                      ),
                    ),
                  ),

                // Centered, crisp album artwork framed inside the left canvas
                // (clipped cleanly along the right S-curve via fullW * 0.74)
                // with a pure 0.0 transparent upper runway gliding into full
                // crisp cover art with zero boundary edge.
                Positioned(
                  left: 0,
                  width: fullW * 0.74,
                  top: fullH * (isTiny ? 0.21 : 0.22),
                  height: (fullH * horizonBottomFrac -
                          fullH * (isTiny ? 0.21 : 0.22))
                      .clamp(160.0, fullH * 0.55),
                  child: GestureDetector(
                    key: const Key('horizon_artwork_horizon_stage'),
                    behavior: HitTestBehavior.translucent,
                    onDoubleTap: () => widget.onToggleFavorite(showBurst: true),
                    child: _HorizonArtworkCoverStage(
                      track: widget.track,
                      playback: widget.playback,
                      controller: widget.controller,
                      isVideoStageActive: widget.isVideoStageActive,
                      monochromeArtwork: _monochromeArtwork,
                      coverTransitionStyle: coverTransitionStyle,
                      reduceMotion: reduceMotion,
                      paperColor: paperColor,
                      obsidianColor: obsidianColor,
                      atmosphere: widget.atmosphere,
                      stageW: fullW * 0.74,
                      stageH: (fullH * horizonBottomFrac -
                              fullH * (isTiny ? 0.21 : 0.22))
                          .clamp(160.0, fullH * 0.55),
                      artworkSize: fullW * 0.72,
                      alignment: const Alignment(0, -0.10),
                      sideBlend: false,
                      isLandscape: false,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),

        // 1b. Luminous liquid-glass S-curve rim light & ambient edge bloom
        if (coverTransitionStyle == HorizonCoverTransitionStyle.liquidGlass)
          Positioned.fill(
            child: IgnorePointer(
              child: RepaintBoundary(
                child: CustomPaint(
                  painter: HorizonSCurveRimPainter(
                    cache: _curveCache,
                    bottomFraction: horizonBottomFrac,
                    topClearY: topClearY,
                    accentColor: vibrantAccent,
                    waveAnimation:
                        reduceMotion ? null : _throttledAmbientWaveAnimation,
                  ),
                ),
              ),
            ),
          ),

        // 2. Top-left ivory editorial content: header + spinning disc/meta + flash lyrics
        Positioned(
          left: 16,
          top: safeTop + (isTiny ? 6 : 10),
          width: leftPaperMaxW,
          height: (fullH * (horizonBottomFrac - 0.04) - safeTop)
              .clamp(180.0, 520.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Top bar on warm paper: "♪ Music" collapse + Appearance, Transition & Print mode
              _HorizonPaperTopBar(
                badgeText: showFormatBadges
                    ? _shortCodecBadge(audioTelemetry)
                    : '',
                monochromeArtwork: _monochromeArtwork,
                coverTransitionStyle: coverTransitionStyle,
                onDismiss: widget.onDismiss,
                onOpenAppearancePicker: widget.onOpenAppearancePicker,
                onToggleMonochrome: () {
                  HapticFeedback.selectionClick();
                  setState(() => _monochromeArtwork = !_monochromeArtwork);
                },
                onToggleCoverTransition: () {
                  HapticFeedback.selectionClick();
                  unawaited(
                    ref
                        .read(appSettingsProvider.notifier)
                        .setHorizonCoverTransitionStyle(
                          coverTransitionStyle.next,
                        ),
                  );
                },
              ),

              SizedBox(height: isTiny ? 8 : (isCompact ? 10 : 12)),

              // Spinning circular vinyl disc + Track title, artist, clock & wavy scrubber
              _HorizonDiscMetadataBlock(
                track: widget.track,
                playback: widget.playback,
                controller: widget.controller,
                discAngle: _discAngle,
                discSize: discSize,
                paperColor: paperColor,
                accentColor: coverTransitionStyle ==
                        HorizonCoverTransitionStyle.liquidGlass
                    ? vibrantAccent
                    : null,
                monochromeArtwork: _monochromeArtwork,
                reduceMotion: reduceMotion,
                formatClock: _formatClock,
                onTapDisc: () {
                  HapticFeedback.mediumImpact();
                  widget.controller.togglePlayPause();
                },
                onOpenArtist: widget.onOpenArtist,
              ),

              SizedBox(height: isTiny ? 8 : (isCompact ? 12 : 14)),

              // Kinetic Flash Lyrics editorial zone (with calligraphic flourish)
              Expanded(
                child: _HorizonFlashLyricsStage(
                  key: const Key('horizon_flash_lyrics_stage'),
                  track: widget.track,
                  playback: widget.playback,
                  controller: widget.controller,
                  flashingLyricsEnabled: flashingLyricsEnabled,
                  flashLyricsStyle: flashLyricsStyle,
                  atmosphere: widget.atmosphere,
                  adaptiveColorEnabled: widget.adaptiveColorEnabled,
                  reduceMotion: reduceMotion,
                  compact: isCompact || isTiny,
                  paperColor: paperColor,
                  accentColor: coverTransitionStyle ==
                          HorizonCoverTransitionStyle.liquidGlass
                      ? vibrantAccent
                      : null,
                  waveAnimation: _throttledAmbientWaveAnimation,
                  onOpenLyrics: widget.onOpenLyrics,
                ),
              ),
            ],
          ),
        ),

        // 2b. Fixed-position vertical editorial stamp ("HORIZON | <codec>")
        if (!isTiny && showCoverStamp)
          Positioned(
            key: const Key('horizon_vertical_stamp'),
            left: 16,
            top: stampTop,
            child: IgnorePointer(
              child: RotatedBox(
                quarterTurns: 3,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'HORIZON',
                      style: SkiftTheme.mono(
                        color: coverTransitionStyle ==
                                HorizonCoverTransitionStyle.liquidGlass
                            ? Colors.white.withAlpha(220)
                            : _kInk.withAlpha(210),
                        size: 8.5,
                        weight: FontWeight.w800,
                      ).copyWith(
                        shadows: [
                          Shadow(
                            color: paperColor.withAlpha(185),
                            blurRadius: 6,
                          ),
                        ],
                      ),
                    ),
                    if (showFormatBadges) ...[
                      const SizedBox(width: 5),
                      Text(
                        '| ${_shortCodecBadge(audioTelemetry)}',
                        style: SkiftTheme.mono(
                          color: coverTransitionStyle ==
                                  HorizonCoverTransitionStyle.liquidGlass
                              ? Colors.white.withAlpha(178)
                              : const Color(0xFF5D5751).withAlpha(215),
                          size: 8.0,
                          weight: FontWeight.w600,
                        ).copyWith(
                          shadows: [
                            Shadow(
                              color: paperColor.withAlpha(185),
                              blurRadius: 6,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),

        // 3. Right-side vertical dark cliff Music Controls Rail (8 controls + short vertical 0-200% volume adjuster below Lyrics)
        Positioned(
          left: (((fullW - 10.0 - (fullW * 0.29).clamp(96.0, 124.0)) +
                  fullW * 0.10)
              .clamp(fullW * 0.72, fullW - 76.0)),
          right: 4,
          top: rightRailTop,
          height: (rightRailHeight + (isTiny ? 42.0 : (isCompact ? 56.0 : 68.0)))
              .clamp(210.0, math.max(210.0, fullH - lowerDeckSafeMargin - rightRailTop - 4.0)),
          child: _HorizonRightMusicControlRail(
            key: const Key('horizon_music_controls_rail'),
            playback: widget.playback,
            controller: widget.controller,
            audioTelemetry: audioTelemetry,
            audioEngineCtrl: audioEngineCtrl,
            isFav: widget.isFav,
            compact: isCompact || isTiny,
            paperColor: rightAccentColor,
            onToggleFavorite: () => widget.onToggleFavorite(),
            onOpenQueue: widget.onOpenQueue,
            onOpenLyrics: widget.onOpenLyrics,
          ),
        ),

        // 4. Lower Obsidian Deck: Editorial Telemetry Statement + 5 Feature Icons
        //    (BIT-PERFECT, SIGNAL, FX LAB, QUALITY, MORE) + Up Next Dock Bar
        Positioned(
          left: 16,
          right: 16,
          bottom: math.max(safeBottom + 10, 14),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Editorial statement readout ("Bit-Perfect / Direct PCM" or "Now / Playing")
              _HorizonEditorialStatement(
                key: const Key('horizon_editorial_status'),
                leftSpecText:
                    showFormatBadges ? _telemetryLeftLine(audioTelemetry) : '',
                outputPathText: formatOutputPathLabel(audioTelemetry),
                connectedDeviceName: ref.watch(
                  audioOutputProvider.select((o) => o.activeDeviceName),
                ),
                isExternalDeviceActive: ref.watch(
                  audioOutputProvider.select((o) => o.isExternalActive),
                ),
                audioTelemetry: audioTelemetry,
                fx: widget.fx,
                isPlaying: widget.playback.isPlaying,
                isLive: widget.track.isLive,
                isLossless: _isHiResOrLossless(audioTelemetry),
                reduceMotion: reduceMotion,
                waveAnimation: _throttledAmbientWaveAnimation,
                compact: isCompact || isTiny,
                paperColor: rightAccentColor,
                accentColor: coverTransitionStyle ==
                        HorizonCoverTransitionStyle.liquidGlass
                    ? vibrantAccent
                    : null,
                onTapTelemetry: () {
                  HapticFeedback.selectionClick();
                  SignalPathSheet.show(context);
                },
                onTapConnectDevice: () {
                  HapticFeedback.selectionClick();
                  ConnectDeviceSheet.show(context);
                },
              ),

              SizedBox(height: isTiny ? 10 : (isCompact ? 13 : 16)),

              // 3-icon feature dock (FX LAB, QUALITY, MORE)
              _HorizonFeatureDock(
                key: const Key('horizon_feature_dock'),
                fxActive: _isFxActive(),
                hiResOrLossless: _isHiResOrLossless(audioTelemetry),
                compact: isCompact || isTiny,
                paperColor: rightAccentColor,
                onOpenFx: widget.onOpenFx,
                onOpenQuality: () {
                  HapticFeedback.selectionClick();
                  QualityPickerSheet.show(context);
                },
                onOpenMore: widget.onOpenMore,
              ),

              SizedBox(height: isTiny ? 10 : (isCompact ? 12 : 16)),

              // Signature warm-ivory bottom pill bar (scrubbable progress + Up Next + →)
              _HorizonBottomScrubberPill(
                key: const Key('horizon_bottom_pill'),
                track: widget.track,
                upcomingTrack: upcomingTrack,
                playback: widget.playback,
                controller: widget.controller,
                paperColor: rightAccentColor,
                accentColor: coverTransitionStyle ==
                        HorizonCoverTransitionStyle.liquidGlass
                    ? vibrantAccent
                    : null,
                obsidianColor: obsidianColor,
                compact: isTiny,
                formatClock: _formatClock,
                onOpenQueue: widget.onOpenQueue,
              ),
            ],
          ),
        ),

        // 5. Double-tap heart burst feedback
        if (widget.showDoubleTapHeart)
          IgnorePointer(
            child: Center(
              child: Container(
                width: 82,
                height: 82,
                decoration: BoxDecoration(
                  color: obsidianColor.withAlpha(210),
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: rightAccentColor.withAlpha(180),
                    width: 1.5,
                  ),
                ),
                child: const Icon(
                  Icons.favorite_rounded,
                  size: 42,
                  color: _kRose,
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildLandscapeLayout({
    required BuildContext context,
    required double fullW,
    required double fullH,
    required EdgeInsets pad,
    required Color paperColor,
    required Color rightAccentColor,
    required Color obsidianColor,
    required Color vibrantAccent,
    required bool flashingLyricsEnabled,
    required HorizonFlashLyricsStyle flashLyricsStyle,
    required HorizonCoverTransitionStyle coverTransitionStyle,
    required bool showCoverStamp,
    required bool showFormatBadges,
    required bool reduceMotion,
    required AudioEngineTelemetry audioTelemetry,
    required AudioEngineController audioEngineCtrl,
    required MediaTrack? upcomingTrack,
  }) {
    final isUltraShort = fullH < 370;
    final isShort = fullH < 460;
    final isTall = fullH >= 560;
    final isCompactWidth = fullW < 740;
    final isWide = fullW >= 980;
    final leftFlex = isWide ? 50 : (isCompactWidth ? 52 : 54);
    final rightFlex = 100 - leftFlex;
    final leftWingW = fullW * (leftFlex / 100.0);
    final rightCliffInset = (leftWingW * 0.105).clamp(22.0, 56.0);
    final outerPadH = isWide ? 24.0 : (isCompactWidth ? 12.0 : 16.0);
    final outerPadV = isUltraShort ? 8.0 : (isShort ? 10.0 : 16.0);
    final discSize =
        isUltraShort ? 42.0 : (isShort ? 48.0 : (isTall ? 60.0 : 54.0));
    final showSideBySideArt = !isTall && !isCompactWidth;
    final sectionGap = isUltraShort ? 6.0 : (isShort ? 8.0 : 14.0);

    Widget buildArtworkStage({
      required double stageW,
      required double stageH,
      required bool sideBlend,
    }) {
      return GestureDetector(
        key: const Key('horizon_artwork_horizon_stage'),
        behavior: HitTestBehavior.translucent,
        onDoubleTap: () => widget.onToggleFavorite(showBurst: true),
        child: _HorizonArtworkCoverStage(
          track: widget.track,
          playback: widget.playback,
          controller: widget.controller,
          isVideoStageActive: widget.isVideoStageActive,
          monochromeArtwork: _monochromeArtwork,
          coverTransitionStyle: coverTransitionStyle,
          reduceMotion: reduceMotion,
          paperColor: paperColor,
          obsidianColor: obsidianColor,
          atmosphere: widget.atmosphere,
          stageW: stageW,
          stageH: stageH,
          artworkSize: math.max(stageW, stageH),
          alignment: const Alignment(0, -0.14),
          sideBlend: sideBlend,
          isLandscape: true,
        ),
      );
    }

    return Stack(
      key: const Key('horizon_noir_player_root'),
      fit: StackFit.expand,
      children: [
        // 0. Base obsidian canvas
        ColoredBox(color: obsidianColor),

        // 1. Two-tone split landscape structure
        Row(
          key: const Key('horizon_landscape_layout'),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Left ivory editorial wing (paper grain, lifted artwork/video,
            // header, spinning disc/metadata, kinetic flash lyrics)
            Expanded(
              flex: leftFlex,
              child: _HorizonPaperLayer(
                clipper: HorizonPaperClipper(
                  cache: _curveCache,
                  landscape: true,
                  waveAnimation: reduceMotion ? null : _throttledAmbientWaveAnimation,
                ),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    ColoredBox(
                      key: const Key('horizon_paper_canvas'),
                      color: paperColor,
                    ),
                    if (coverTransitionStyle ==
                        HorizonCoverTransitionStyle.liquidGlass)
                      Positioned.fill(
                        child: IgnorePointer(
                          child: _HorizonLiquidGlassBackgroundLayer(
                            key: const Key('horizon_liquid_glass_background'),
                            track: widget.track,
                            paperColor: paperColor,
                            obsidianColor: obsidianColor,
                            atmosphere: widget.atmosphere,
                            monochromeArtwork: _monochromeArtwork,
                            reduceMotion: reduceMotion,
                            stageSize: math.max(leftWingW, fullH),
                            waveAnimation: _throttledAmbientWaveAnimation,
                          ),
                        ),
                      ),
                    if (coverTransitionStyle !=
                        HorizonCoverTransitionStyle.liquidGlass)
                      Positioned.fill(
                        child: IgnorePointer(
                          child: CustomPaint(
                            painter: _EditorialPaperGrainPainter(
                              inkColor: _kInk.withAlpha(8),
                              heightFraction: 1.0,
                            ),
                          ),
                        ),
                      ),

                    // Full-bleed seamlessly dissolved artwork/video horizon stage
                    if (showSideBySideArt)
                      Positioned(
                        right: 0,
                        top: pad.top + (isUltraShort ? 12.0 : 16.0),
                        bottom: 0,
                        width: leftWingW * 0.82,
                        child: buildArtworkStage(
                          stageW: leftWingW * 0.82,
                          stageH: math.max(
                            140.0,
                            fullH - pad.top - (isUltraShort ? 12.0 : 16.0),
                          ),
                          sideBlend: true,
                        ),
                      )
                    else
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: 0,
                        height: (fullH * (isTall ? 0.48 : 0.44))
                            .clamp(120.0, fullH * 0.56),
                        child: buildArtworkStage(
                          stageW: leftWingW,
                          stageH: (fullH * (isTall ? 0.48 : 0.44))
                              .clamp(120.0, fullH * 0.56),
                          sideBlend: false,
                        ),
                      ),

                    // Foreground editorial content on ivory paper
                    Padding(
                      padding: EdgeInsets.fromLTRB(
                        pad.left + outerPadH,
                        pad.top + outerPadV,
                        rightCliffInset,
                        math.max(pad.bottom + outerPadV, 10.0),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _HorizonPaperTopBar(
                            badgeText: showFormatBadges
                                ? _shortCodecBadge(audioTelemetry)
                                : '',
                            monochromeArtwork: _monochromeArtwork,
                            coverTransitionStyle: coverTransitionStyle,
                            onDismiss: widget.onDismiss,
                            onOpenAppearancePicker:
                                widget.onOpenAppearancePicker,
                            onToggleMonochrome: () {
                              HapticFeedback.selectionClick();
                              setState(
                                () => _monochromeArtwork = !_monochromeArtwork,
                              );
                            },
                            onToggleCoverTransition: () {
                              HapticFeedback.selectionClick();
                              unawaited(
                                ref
                                    .read(appSettingsProvider.notifier)
                                    .setHorizonCoverTransitionStyle(
                                      coverTransitionStyle.next,
                                    ),
                              );
                            },
                          ),
                          SizedBox(height: isUltraShort ? 6 : (isShort ? 8 : 14)),
                          if (showSideBySideArt)
                            Expanded(
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Expanded(
                                    flex: 56,
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        _HorizonDiscMetadataBlock(
                                          track: widget.track,
                                          playback: widget.playback,
                                          controller: widget.controller,
                                          discAngle: _discAngle,
                                          discSize: discSize,
                                          paperColor: paperColor,
                                          monochromeArtwork: _monochromeArtwork,
                                          reduceMotion: reduceMotion,
                                          formatClock: _formatClock,
                                          onTapDisc: () {
                                            HapticFeedback.mediumImpact();
                                            widget.controller.togglePlayPause();
                                          },
                                          onOpenArtist: widget.onOpenArtist,
                                        ),
                                        SizedBox(height: isUltraShort ? 6 : 8),
                                        Expanded(
                                          child: _HorizonFlashLyricsStage(
                                            key: const Key(
                                              'horizon_flash_lyrics_stage',
                                            ),
                                            track: widget.track,
                                            playback: widget.playback,
                                            controller: widget.controller,
                                            flashingLyricsEnabled:
                                                flashingLyricsEnabled,
                                            flashLyricsStyle: flashLyricsStyle,
                                            atmosphere: widget.atmosphere,
                                            adaptiveColorEnabled:
                                                widget.adaptiveColorEnabled,
                                            reduceMotion: reduceMotion,
                                            compact: true,
                                            paperColor: paperColor,
                                            waveAnimation:
                                                _throttledAmbientWaveAnimation,
                                            onOpenLyrics: widget.onOpenLyrics,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  const Expanded(
                                    flex: 44,
                                    child: IgnorePointer(
                                      child: SizedBox.expand(),
                                    ),
                                  ),
                                ],
                              ),
                            )
                          else ...[
                            _HorizonDiscMetadataBlock(
                              track: widget.track,
                              playback: widget.playback,
                              controller: widget.controller,
                              discAngle: _discAngle,
                              discSize: discSize,
                              paperColor: paperColor,
                              monochromeArtwork: _monochromeArtwork,
                              reduceMotion: reduceMotion,
                              formatClock: _formatClock,
                              onTapDisc: () {
                                HapticFeedback.mediumImpact();
                                widget.controller.togglePlayPause();
                              },
                              onOpenArtist: widget.onOpenArtist,
                            ),
                            SizedBox(height: isUltraShort ? 6 : (isTall ? 14 : 10)),
                            Expanded(
                              child: _HorizonFlashLyricsStage(
                                key: const Key('horizon_flash_lyrics_stage'),
                                track: widget.track,
                                playback: widget.playback,
                                controller: widget.controller,
                                flashingLyricsEnabled: flashingLyricsEnabled,
                                flashLyricsStyle: flashLyricsStyle,
                                atmosphere: widget.atmosphere,
                                adaptiveColorEnabled:
                                    widget.adaptiveColorEnabled,
                                reduceMotion: reduceMotion,
                                compact: !isTall,
                                paperColor: paperColor,
                                waveAnimation: _throttledAmbientWaveAnimation,
                                onOpenLyrics: widget.onOpenLyrics,
                              ),
                            ),
                            if (isTall)
                              SizedBox(
                                height: (fullH * 0.22).clamp(90.0, 180.0),
                              ),
                          ],
                        ],
                      ),
                    ),

                    // Fixed-position vertical editorial stamp on ivory edge
                    if (!isUltraShort && showCoverStamp)
                      Positioned(
                        key: const Key('horizon_vertical_stamp'),
                        left: pad.left + (isWide ? 14.0 : 8.0),
                        bottom: math.max(pad.bottom + 14.0, 16.0),
                        child: IgnorePointer(
                          child: RotatedBox(
                            quarterTurns: 3,
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  'HORIZON',
                                  style: SkiftTheme.mono(
                                    color: coverTransitionStyle ==
                                            HorizonCoverTransitionStyle
                                                .liquidGlass
                                        ? Colors.white.withAlpha(220)
                                        : _kInk.withAlpha(205),
                                    size: 8.2,
                                    weight: FontWeight.w800,
                                  ).copyWith(
                                    shadows: [
                                      Shadow(
                                        color: paperColor.withAlpha(190),
                                        blurRadius: 6,
                                      ),
                                    ],
                                  ),
                                ),
                                if (showFormatBadges) ...[
                                  const SizedBox(width: 5),
                                  Text(
                                    '| ${_shortCodecBadge(audioTelemetry)}',
                                    style: SkiftTheme.mono(
                                      color: coverTransitionStyle ==
                                              HorizonCoverTransitionStyle
                                                  .liquidGlass
                                          ? Colors.white.withAlpha(178)
                                          : const Color(0xFF5D5751)
                                              .withAlpha(210),
                                      size: 7.8,
                                      weight: FontWeight.w600,
                                    ).copyWith(
                                      shadows: [
                                        Shadow(
                                          color: paperColor.withAlpha(190),
                                          blurRadius: 6,
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),

            // Right obsidian control & feature console
            Expanded(
              flex: rightFlex,
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  isWide ? 18 : 8,
                  pad.top + outerPadV,
                  pad.right + outerPadH,
                  math.max(pad.bottom + outerPadV, 10.0),
                ),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 520),
                    child: LayoutBuilder(
                      builder: (context, rightConstraints) {
                        return SingleChildScrollView(
                          physics: const ClampingScrollPhysics(),
                          child: ConstrainedBox(
                            constraints: BoxConstraints(
                              minHeight: rightConstraints.maxHeight,
                            ),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                _HorizonEditorialStatement(
                                  key: const Key('horizon_editorial_status'),
                                  leftSpecText: showFormatBadges
                                      ? _telemetryLeftLine(audioTelemetry)
                                      : '',
                                  outputPathText:
                                      formatOutputPathLabel(audioTelemetry),
                                  connectedDeviceName: ref.watch(
                                    audioOutputProvider
                                        .select((o) => o.activeDeviceName),
                                  ),
                                  isExternalDeviceActive: ref.watch(
                                    audioOutputProvider
                                        .select((o) => o.isExternalActive),
                                  ),
                                  audioTelemetry: audioTelemetry,
                                  fx: widget.fx,
                                  isPlaying: widget.playback.isPlaying,
                                  isLive: widget.track.isLive,
                                  isLossless: _isHiResOrLossless(audioTelemetry),
                                  reduceMotion: reduceMotion,
                                  waveAnimation: _throttledAmbientWaveAnimation,
                                  compact: isShort || isCompactWidth,
                                  paperColor: rightAccentColor,
                                  accentColor: coverTransitionStyle ==
                                          HorizonCoverTransitionStyle
                                              .liquidGlass
                                      ? vibrantAccent
                                      : null,
                                  onTapTelemetry: () {
                                    HapticFeedback.selectionClick();
                                    SignalPathSheet.show(context);
                                  },
                                  onTapConnectDevice: () {
                                    HapticFeedback.selectionClick();
                                    ConnectDeviceSheet.show(context);
                                  },
                                ),
                                SizedBox(height: sectionGap),
                                _HorizonLandscapeControlsGrid(
                                  key: const Key('horizon_music_controls_rail'),
                                  playback: widget.playback,
                                  controller: widget.controller,
                                  isFav: widget.isFav,
                                  paperColor: rightAccentColor,
                                  compact: isShort || isCompactWidth,
                                  onToggleFavorite: () =>
                                      widget.onToggleFavorite(),
                                  onOpenQueue: widget.onOpenQueue,
                                  onOpenLyrics: widget.onOpenLyrics,
                                ),
                                SizedBox(height: sectionGap),
                                _HorizonFeatureDock(
                                  key: const Key('horizon_feature_dock'),
                                  fxActive: _isFxActive(),
                                  hiResOrLossless:
                                      _isHiResOrLossless(audioTelemetry),
                                  compact: isShort || isCompactWidth,
                                  paperColor: rightAccentColor,
                                  onOpenFx: widget.onOpenFx,
                                  onOpenQuality: () {
                                    HapticFeedback.selectionClick();
                                    QualityPickerSheet.show(context);
                                  },
                                  onOpenMore: widget.onOpenMore,
                                ),
                                SizedBox(height: sectionGap),
                                _HorizonBottomScrubberPill(
                                  key: const Key('horizon_bottom_pill'),
                                  track: widget.track,
                                  upcomingTrack: upcomingTrack,
                                  playback: widget.playback,
                                  controller: widget.controller,
                                  paperColor: rightAccentColor,
                                  accentColor: coverTransitionStyle ==
                                          HorizonCoverTransitionStyle
                                              .liquidGlass
                                      ? vibrantAccent
                                      : null,
                                  obsidianColor: obsidianColor,
                                  compact: isShort,
                                  formatClock: _formatClock,
                                  onOpenQueue: widget.onOpenQueue,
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
          ],
        ),

        // 2. Double-tap heart burst feedback
        if (widget.showDoubleTapHeart)
          IgnorePointer(
            child: Center(
              child: Container(
                width: 82,
                height: 82,
                decoration: BoxDecoration(
                  color: obsidianColor.withAlpha(210),
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: rightAccentColor.withAlpha(180),
                    width: 1.5,
                  ),
                ),
                child: const Icon(
                  Icons.favorite_rounded,
                  size: 42,
                  color: _kRose,
                ),
              ),
            ),
          ),
      ],
    );
  }
}

// =============================================================================
// Split-Tone Torn Paper / Coastal Cliff Geometry & Atmospheric Painters
// =============================================================================

/// Keep the animated clip from invalidating the controls outside the paper
/// or repainting the artwork and metadata inside it.
class _HorizonPaperLayer extends StatelessWidget {
  const _HorizonPaperLayer({required this.clipper, required this.child});

  final HorizonPaperClipper clipper;
  final Widget child;

  @override
  Widget build(BuildContext context) => RepaintBoundary(
        child: ClipPath(
          clipper: clipper,
          child: RepaintBoundary(child: child),
        ),
      );
}

class _EditorialPaperGrainPainter extends CustomPainter {
  const _EditorialPaperGrainPainter({
    required this.inkColor,
    this.heightFraction = 0.76,
  });

  final Color inkColor;
  final double heightFraction;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = inkColor
      ..strokeWidth = 0.6;
    // Delicate ultra-faint horizontal laid-paper ribs
    for (var y = 12.0; y < size.height * heightFraction; y += 16.0) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
  }

  @override
  bool shouldRepaint(covariant _EditorialPaperGrainPainter oldDelegate) =>
      oldDelegate.inkColor != inkColor ||
      oldDelegate.heightFraction != heightFraction;
}

/// The cached cover mesh and moving light are composited independently.
class _HorizonLiquidGlassBackgroundLayer extends StatefulWidget {
  const _HorizonLiquidGlassBackgroundLayer({
    required this.track,
    required this.paperColor,
    required this.obsidianColor,
    required this.atmosphere,
    required this.monochromeArtwork,
    required this.reduceMotion,
    required this.stageSize,
    this.waveAnimation,
    super.key,
  });

  final MediaTrack track;
  final Color paperColor;
  final Color obsidianColor;
  final CoverAtmosphere atmosphere;
  final bool monochromeArtwork;
  final bool reduceMotion;
  final double stageSize;
  final Animation<double>? waveAnimation;

  @override
  State<_HorizonLiquidGlassBackgroundLayer> createState() =>
      _HorizonLiquidGlassBackgroundLayerState();
}

class _HorizonLiquidGlassBackgroundLayerState
    extends State<_HorizonLiquidGlassBackgroundLayer> {
  final _sheenCache = HorizonSheenCache();
  ui.Image? _meshImage;
  String _meshTrackKey = '';

  @override
  void initState() {
    super.initState();
    _loadMesh(widget.track);
  }

  @override
  void didUpdateWidget(covariant _HorizonLiquidGlassBackgroundLayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    final nextKey = AmbientArtworkMeshGenerator.cacheKeyFor(widget.track);
    if (nextKey != _meshTrackKey) {
      _loadMesh(widget.track);
    }
  }

  void _loadMesh(MediaTrack track) {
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

  @override
  void dispose() {
    _sheenCache.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final track = widget.track;
    final atmosphere = widget.atmosphere;
    final monochromeArtwork = widget.monochromeArtwork;
    final reduceMotion = widget.reduceMotion;
    final trackKey =
        'bg|${track.id}|${track.artworkUrl}|${track.localCoverPath}|$monochromeArtwork';
    final hasExtracted = !atmosphere.isDefault;
    final glowTint = hasExtracted ? atmosphere.glowColor : const Color(0xFF4C5672);
    final topGlaze = hasExtracted ? atmosphere.darkTop : const Color(0xFF1B1F2A);
    final midGlaze = hasExtracted ? atmosphere.darkMid : const Color(0xFF11141C);
    final botGlaze = hasExtracted ? atmosphere.darkBottom : const Color(0xFF090B10);
    final transitionDuration =
        reduceMotion ? Duration.zero : const Duration(milliseconds: 820);

    Widget meshCanvas = CustomPaint(
      painter: AmbientMeshBackdropPainter(
        meshImage: _meshImage,
        seamY: 0,
        fallbackTop: glowTint,
        fallbackBottom: botGlaze,
      ),
    );
    if (monochromeArtwork) {
      meshCanvas = ColorFiltered(
        colorFilter: const ColorFilter.matrix(<double>[
          0.299, 0.587, 0.114, 0, -6,
          0.299, 0.587, 0.114, 0, -6,
          0.299, 0.587, 0.114, 0, -4,
          0, 0, 0, 1, 0,
        ]),
        child: meshCanvas,
      );
    }

    return ClipRect(
      child: Stack(
        fit: StackFit.expand,
        children: [
          // 1. Pre-baked 32x32 cover mesh (1 bilinear draw call,
          //    zero ImageFiltered blur FBO & zero no-op ColorFiltered saveLayer).
          AnimatedSwitcher(
            duration: transitionDuration,
            switchInCurve: Curves.easeOutCubic,
            switchOutCurve: Curves.easeInCubic,
            layoutBuilder: (currentChild, previousChildren) => Stack(
              fit: StackFit.expand,
              children: <Widget>[
                ...previousChildren,
                if (currentChild != null) currentChild,
              ],
            ),
            transitionBuilder: (child, animation) {
              if (reduceMotion) return child;
              final scale = Tween<double>(begin: 1.05, end: 1.0).animate(
                CurvedAnimation(
                  parent: animation,
                  curve: Curves.easeOutCubic,
                ),
              );
              return FadeTransition(
                opacity: animation,
                child: ScaleTransition(
                  scale: scale,
                  child: child,
                ),
              );
            },
            child: KeyedSubtree(
              key: ValueKey<String>(trackKey),
              child: RepaintBoundary(child: meshCanvas),
            ),
          ),

          // 2. Single-pass liquid-glass bokeh orbs & refractive sheen driven
          //    directly by CustomPainter(repaint:) -> zero widget rebuilds per tick.
          RepaintBoundary(
            key: const Key('horizon_ambient_light'),
            child: CustomPaint(
              painter: HorizonBokehSheenPainter(
                cache: _sheenCache,
                waveAnimation: reduceMotion ? null : widget.waveAnimation,
                glowTint: glowTint,
                topGlaze: topGlaze,
                hasExtracted: hasExtracted,
              ),
            ),
          ),

          // 3. Velvet optical liquid-glass glaze preserving crisp white typography.
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                stops: const [0.0, 0.34, 0.70, 1.0],
                colors: [
                  Colors.black.withAlpha(32),
                  topGlaze.withAlpha(64),
                  midGlaze.withAlpha(108),
                  botGlaze.withAlpha(148),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Renders Horizon's album cover (or active video stage) with a silky
/// raised-cosine top dissolve ([HorizonCoverTransitionStyle.normalFade]) or an
/// Artist-Profile-caliber optical frosted liquid-glass transition
/// ([HorizonCoverTransitionStyle.liquidGlass]).
class _HorizonArtworkCoverStage extends StatelessWidget {
  const _HorizonArtworkCoverStage({
    required this.track,
    required this.playback,
    required this.controller,
    required this.isVideoStageActive,
    required this.monochromeArtwork,
    required this.coverTransitionStyle,
    required this.reduceMotion,
    required this.paperColor,
    required this.obsidianColor,
    required this.atmosphere,
    required this.stageW,
    required this.stageH,
    required this.artworkSize,
    required this.alignment,
    required this.sideBlend,
    required this.isLandscape,
  });

  final MediaTrack track;
  final PlaybackState playback;
  final SkiftAudioController controller;
  final bool isVideoStageActive;
  final bool monochromeArtwork;
  final HorizonCoverTransitionStyle coverTransitionStyle;
  final bool reduceMotion;
  final Color paperColor;
  final Color obsidianColor;
  final CoverAtmosphere atmosphere;
  final double stageW;
  final double stageH;
  final double artworkSize;
  final Alignment alignment;
  final bool sideBlend;
  final bool isLandscape;

  ColorFilter get _toneFilter => monochromeArtwork
      ? const ColorFilter.matrix(<double>[
          0.299,
          0.587,
          0.114,
          0,
          -10,
          0.299,
          0.587,
          0.114,
          0,
          -10,
          0.299,
          0.587,
          0.114,
          0,
          -8,
          0,
          0,
          0,
          1,
          0,
        ])
      : const ColorFilter.mode(
          Colors.transparent,
          BlendMode.dst,
        );

  Widget _buildBaseArtwork() {
    return ClipRect(
      child: FittedBox(
        fit: BoxFit.cover,
        alignment: alignment,
        child: ColorFiltered(
          colorFilter: _toneFilter,
          child: Opacity(
            opacity: monochromeArtwork ? 0.90 : 0.96,
            child: TrackArtwork(
              imageUrl: track.artworkUrl,
              localPath: track.localCoverPath,
              seed: track.accentSeed,
              size: artworkSize,
              radius: 0,
              isLive: track.isLive,
            ),
          ),
        ),
      ),
    );
  }

  /// Smooth raised-cosine alpha dissolve: strictly 0.0 at the top border
  /// (`0.00..0.04`), gliding seamlessly to full sharp 100% cover by `0.38`
  /// so the artwork stays crisp without a harsh top edge.
  Widget _buildFeatheredArtwork() {
    Widget masked = ShaderMask(
      blendMode: BlendMode.dstIn,
      shaderCallback: (bounds) => LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: isLandscape
            ? const [
                Colors.transparent,
                Colors.transparent,
                Color(0x0AFFFFFF),
                Color(0x26FFFFFF),
                Color(0x58FFFFFF),
                Color(0x96FFFFFF),
                Color(0xD0FFFFFF),
                Color(0xF2FFFFFF),
                Colors.white,
                Colors.white,
                Color(0xDEFFFFFF),
                Color(0x9CFFFFFF),
                Color(0x4DFFFFFF),
                Color(0x17FFFFFF),
                Colors.transparent,
              ]
            : const [
                Colors.transparent,
                Colors.transparent,
                Color(0x12FFFFFF),
                Color(0x38FFFFFF),
                Color(0x70FFFFFF),
                Color(0xADFFFFFF),
                Color(0xDDFFFFFF),
                Color(0xF7FFFFFF),
                Colors.white,
                Colors.white,
                Color(0xDCFFFFFF),
                Color(0x94FFFFFF),
                Color(0x47FFFFFF),
                Color(0x14FFFFFF),
                Colors.transparent,
              ],
        stops: isLandscape
            ? const [
                0.0,
                0.06,
                0.12,
                0.18,
                0.26,
                0.34,
                0.42,
                0.50,
                0.56,
                0.68,
                0.76,
                0.84,
                0.90,
                0.96,
                1.0,
              ]
            : const [
                0.0,
                0.08,
                0.13,
                0.18,
                0.24,
                0.30,
                0.36,
                0.41,
                0.45,
                0.72,
                0.80,
                0.87,
                0.93,
                0.97,
                1.0,
              ],
      ).createShader(bounds),
      child: _buildBaseArtwork(),
    );

    if (sideBlend) {
      masked = ShaderMask(
        blendMode: BlendMode.dstIn,
        shaderCallback: (bounds) => const LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: [
            Colors.transparent,
            Color(0x1AFFFFFF),
            Color(0x4DFFFFFF),
            Color(0x94FFFFFF),
            Color(0xD4FFFFFF),
            Colors.white,
          ],
          stops: [0.0, 0.10, 0.20, 0.31, 0.42, 0.54],
        ).createShader(bounds),
        child: masked,
      );
    }

    return RepaintBoundary(
      key: const Key('horizon_static_artwork'),
      child: masked,
    );
  }

  Widget _buildLiquidGlassArtwork() {
    final trackKey =
        'cover|${track.id}|${track.artworkUrl}|${track.localCoverPath}|$monochromeArtwork';
    final duration =
        reduceMotion ? Duration.zero : const Duration(milliseconds: 760);

    return AnimatedSwitcher(
      duration: duration,
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      layoutBuilder: (currentChild, previousChildren) => Stack(
        fit: StackFit.expand,
        children: <Widget>[
          ...previousChildren,
          if (currentChild != null) currentChild,
        ],
      ),
      transitionBuilder: (child, animation) {
        if (reduceMotion) return child;
        final curved = CurvedAnimation(
          parent: animation,
          curve: Curves.easeOutCubic,
        );
        final scale = Tween<double>(begin: 1.035, end: 1.0).animate(curved);
        return FadeTransition(
          opacity: curved,
          child: ScaleTransition(
            scale: scale,
            child: child,
          ),
        );
      },
      child: KeyedSubtree(
        key: ValueKey<String>(trackKey),
        child: _buildFeatheredArtwork(),
      ),
    );
  }

  Widget _buildNormalFadeOverlay() {
    return Stack(
      key: const Key('horizon_normal_fade_cover_layer'),
      fit: StackFit.expand,
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: isLandscape
                ? LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      paperColor,
                      paperColor.withAlpha(248),
                      paperColor.withAlpha(224),
                      paperColor.withAlpha(182),
                      paperColor.withAlpha(132),
                      paperColor.withAlpha(84),
                      paperColor.withAlpha(42),
                      paperColor.withAlpha(14),
                      paperColor.withAlpha(0),
                      obsidianColor.withAlpha(0),
                      obsidianColor.withAlpha(28),
                      obsidianColor.withAlpha(86),
                      obsidianColor.withAlpha(162),
                      obsidianColor.withAlpha(228),
                      obsidianColor,
                    ],
                    stops: const [
                      0.0,
                      0.06,
                      0.13,
                      0.21,
                      0.29,
                      0.37,
                      0.45,
                      0.52,
                      0.58,
                      0.65,
                      0.73,
                      0.81,
                      0.88,
                      0.95,
                      1.0,
                    ],
                  )
                : LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      paperColor,
                      paperColor.withAlpha(248),
                      paperColor.withAlpha(224),
                      paperColor.withAlpha(178),
                      paperColor.withAlpha(122),
                      paperColor.withAlpha(68),
                      paperColor.withAlpha(26),
                      paperColor.withAlpha(6),
                      paperColor.withAlpha(0),
                      obsidianColor.withAlpha(0),
                      obsidianColor.withAlpha(42),
                      obsidianColor.withAlpha(118),
                      obsidianColor.withAlpha(198),
                      obsidianColor,
                    ],
                    stops: const [
                      0.0,
                      0.04,
                      0.09,
                      0.15,
                      0.21,
                      0.27,
                      0.33,
                      0.38,
                      0.43,
                      0.68,
                      0.76,
                      0.84,
                      0.93,
                      1.0,
                    ],
                  ),
          ),
        ),
        if (sideBlend)
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.centerLeft,
                end: Alignment.centerRight,
                colors: [
                  paperColor,
                  paperColor.withAlpha(246),
                  paperColor.withAlpha(218),
                  paperColor.withAlpha(168),
                  paperColor.withAlpha(112),
                  paperColor.withAlpha(60),
                  paperColor.withAlpha(24),
                  paperColor.withAlpha(6),
                  paperColor.withAlpha(0),
                ],
                stops: const [
                  0.0,
                  0.06,
                  0.13,
                  0.21,
                  0.30,
                  0.39,
                  0.49,
                  0.59,
                  0.70,
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildLiquidGlassOverlay() {
    return DecoratedBox(
      key: const Key('horizon_liquid_glass_cover_layer'),
      decoration: BoxDecoration(
        // Top stays strictly 0x00000000 transparent across 0.00..0.60 (zero
        // horizontal rectangle boundary) so _buildFeatheredArtwork() melts
        // directly out of the blurred Liquid Glass backdrop into crisp cover
        // art, then dissolves cleanly into the lower obsidian deck.
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Colors.transparent,
            Colors.transparent,
            obsidianColor.withAlpha(0),
            obsidianColor.withAlpha(76),
            obsidianColor.withAlpha(182),
            obsidianColor.withAlpha(242),
            obsidianColor,
          ],
          stops: const [
            0.0,
            0.58,
            0.64,
            0.77,
            0.88,
            0.95,
            1.0,
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isLiquidGlass =
        coverTransitionStyle == HorizonCoverTransitionStyle.liquidGlass;
    final switchDuration =
        reduceMotion ? Duration.zero : const Duration(milliseconds: 420);

    return ClipRect(
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (isVideoStageActive)
            NowPlayingVideoStage(
              track: track,
              maxWidth: stageW,
              maxHeight: stageH,
              accent: paperColor,
              isDark: true,
              isPlaying: playback.isPlaying,
              isAudioBuffering: playback.isBuffering,
              duration: playback.duration,
              positionListenable: PlayerVisibility.positionOf(
                context,
                controller.positionListenable,
              ),
              onTogglePlayPause: controller.togglePlayPause,
              onSkipNext: controller.skipNext,
              onSkipPrevious: controller.skipPrevious,
              onSeek: controller.seek,
            )
          else if (isLiquidGlass)
            _buildLiquidGlassArtwork()
          else
            _buildFeatheredArtwork(),
          Positioned.fill(
            child: IgnorePointer(
              child: AnimatedSwitcher(
                duration: switchDuration,
                switchInCurve: Curves.easeOutCubic,
                switchOutCurve: Curves.easeInCubic,
                layoutBuilder: (currentChild, previousChildren) => Stack(
                  fit: StackFit.expand,
                  children: <Widget>[
                    ...previousChildren,
                    if (currentChild != null) currentChild,
                  ],
                ),
                child: isLiquidGlass
                    ? _buildLiquidGlassOverlay()
                    : _buildNormalFadeOverlay(),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// =============================================================================
// Top-Left Paper Header & Spinning Editorial Disc + Metadata
// =============================================================================

/// Reference-inspired pastel-tile monoline SVG for Horizon monochrome tone mode:
/// crisp jet-black duotone contrast orb with solid half-fill & editorial sparkles.
const String _kHorizonThemeMonoSvg = '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none">
  <circle cx="12" cy="12.2" r="5.9" stroke="#111114" stroke-width="1.65"/>
  <path d="M12 6.3A5.9 5.9 0 0 1 12 18.1Z" fill="#111114"/>
  <path d="M5.2 4.4V7.4M3.7 5.9H6.7" stroke="#111114" stroke-width="1.45" stroke-linecap="round"/>
  <path d="M18.8 16.8V19.6M17.4 18.2H20.2" stroke="#111114" stroke-width="1.45" stroke-linecap="round"/>
  <circle cx="18.6" cy="5.8" r="1.05" fill="#111114"/>
</svg>
''';

/// Reference-inspired pastel-tile monoline SVG for Horizon color artwork mode:
/// editorial artist palette outline with solid jet-black pigment dots & sparkles.
const String _kHorizonThemeColorSvg = '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none">
  <path d="M12.2 5.4C8.2 5.4 5.2 8.4 5.2 12.1C5.2 15.8 8.2 18.6 12.0 18.6H13.4C14.7 18.6 15.5 17.6 15.2 16.5C15.0 15.7 15.6 14.9 16.4 14.9H17.3C18.6 14.9 19.5 13.8 19.3 12.4C18.8 8.4 15.8 5.4 12.2 5.4Z" stroke="#111114" stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round"/>
  <circle cx="9.6" cy="10.2" r="1.25" fill="#111114"/>
  <circle cx="13.8" cy="9.2" r="1.25" fill="#111114"/>
  <circle cx="8.9" cy="14.1" r="1.25" fill="#111114"/>
  <path d="M18.8 4.4V7.0M17.5 5.7H20.1" stroke="#111114" stroke-width="1.4" stroke-linecap="round"/>
  <path d="M4.8 17.2V19.6M3.6 18.4H6.0" stroke="#111114" stroke-width="1.4" stroke-linecap="round"/>
</svg>
''';

/// Monoline SVG for Horizon normal mist fade mode: layered horizontal fade bands.
const String _kHorizonTransitionNormalFadeSvg = '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none">
  <rect x="4.4" y="4.8" width="15.2" height="14.4" rx="3.2" stroke="#111114" stroke-width="1.55"/>
  <path d="M7.2 9.4H16.8" stroke="#111114" stroke-width="1.55" stroke-linecap="round"/>
  <path d="M8.4 12.6H15.6" stroke="#111114" stroke-width="1.4" stroke-linecap="round" opacity="0.65"/>
  <path d="M10.0 15.6H14.0" stroke="#111114" stroke-width="1.35" stroke-linecap="round" opacity="0.4"/>
</svg>
''';

/// Monoline SVG for Horizon liquid glass transition mode: refractive droplet
/// with glossy specular arc and sparkle.
const String _kHorizonTransitionLiquidGlassSvg = '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none">
  <path d="M12 4.3C12 4.3 6.5 10.2 6.5 14.1C6.5 17.2 8.95 19.6 12 19.6C15.05 19.6 17.5 17.2 17.5 14.1C17.5 10.2 12 4.3 12 4.3Z" stroke="#111114" stroke-width="1.6" stroke-linejoin="round"/>
  <path d="M9.6 14.3C9.6 15.7 10.65 16.8 12.0 16.95" stroke="#111114" stroke-width="1.45" stroke-linecap="round"/>
  <path d="M17.8 5.2V7.6M16.6 6.4H19.0" stroke="#111114" stroke-width="1.35" stroke-linecap="round"/>
</svg>
''';

class _HorizonPastelIconTile extends StatelessWidget {
  const _HorizonPastelIconTile({
    this.svgData,
    this.icon,
    this.liquidGlass = false,
  }) : assert(svgData != null || icon != null);

  final String? svgData;
  final IconData? icon;
  final bool liquidGlass;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 28,
      height: 28,
      decoration: liquidGlass
          ? BoxDecoration(
              shape: BoxShape.circle,
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                stops: [0.0, 0.5, 1.0],
                colors: [
                  Color(0xA6161922),
                  Color(0xB80E1117),
                  Color(0xCC07090E),
                ],
              ),
              border: Border.all(
                color: Colors.white.withAlpha(90),
                width: 0.95,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withAlpha(56),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ],
            )
          : null,
      child: Center(
        child: icon != null
            ? Icon(
                icon,
                size: liquidGlass ? 16 : 18,
                color: liquidGlass ? Colors.white : const Color(0xFF111114),
              )
            : SvgPicture.string(
                svgData!,
                width: liquidGlass ? 16 : 19,
                height: liquidGlass ? 16 : 19,
                colorFilter: liquidGlass
                    ? const ColorFilter.mode(Colors.white, BlendMode.srcIn)
                    : null,
              ),
      ),
    );
  }
}

class _HorizonPaperTopBar extends StatelessWidget {
  const _HorizonPaperTopBar({
    required this.badgeText,
    required this.monochromeArtwork,
    required this.coverTransitionStyle,
    required this.onDismiss,
    required this.onOpenAppearancePicker,
    required this.onToggleMonochrome,
    required this.onToggleCoverTransition,
  });

  final String badgeText;
  final bool monochromeArtwork;
  final HorizonCoverTransitionStyle coverTransitionStyle;
  final VoidCallback onDismiss;
  final VoidCallback onOpenAppearancePicker;
  final VoidCallback onToggleMonochrome;
  final VoidCallback onToggleCoverTransition;

  @override
  Widget build(BuildContext context) {
    final isLiquidGlass =
        coverTransitionStyle == HorizonCoverTransitionStyle.liquidGlass;
    final ink = isLiquidGlass ? Colors.white : const Color(0xFF161619);
    final inkMuted =
        isLiquidGlass ? Colors.white.withAlpha(185) : const Color(0xFF5D5751);

    return Row(
      children: [
        Expanded(
          child: Align(
            alignment: Alignment.centerLeft,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Semantics(
                button: true,
                label: 'Minimize Player',
                child: JiggTapRegion(
                  child: GestureDetector(
                    key: const Key('now_playing_collapse_button'),
                    behavior: HitTestBehavior.opaque,
                    onTap: () {
                      HapticFeedback.selectionClick();
                      onDismiss();
                    },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.music_note_rounded,
                            size: 15,
                            color: ink,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            'Music',
                            style: context.text.labelLarge?.copyWith(
                              color: ink,
                              fontWeight: FontWeight.w700,
                              fontSize: 13.5,
                              letterSpacing: -0.1,
                            ),
                          ),
                          if (badgeText.isNotEmpty) ...[
                            const SizedBox(width: 5),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 5.5,
                                vertical: 1.5,
                              ),
                              decoration: BoxDecoration(
                                color: isLiquidGlass
                                    ? Colors.white.withAlpha(32)
                                    : ink.withAlpha(18),
                                borderRadius: BorderRadius.circular(5),
                                border: isLiquidGlass
                                    ? Border.all(
                                        color: Colors.white.withAlpha(64),
                                        width: 0.7,
                                      )
                                    : null,
                              ),
                              child: Text(
                                badgeText,
                                style: SkiftTheme.mono(
                                  color: ink,
                                  size: 8.5,
                                  weight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                          const SizedBox(width: 3),
                          Icon(
                            Icons.keyboard_arrow_down_rounded,
                            size: 15,
                            color: inkMuted,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 4),
        // Toggle Normal Fade vs Liquid Glass smooth cover/background transition
        Semantics(
          button: true,
          label: coverTransitionStyle == HorizonCoverTransitionStyle.liquidGlass
              ? 'Switch cover transition to normal fade'
              : 'Switch cover transition to liquid glass',
          child: JiggTapRegion(
            child: GestureDetector(
              key: const Key('horizon_cover_transition_toggle'),
              behavior: HitTestBehavior.opaque,
              onTap: onToggleCoverTransition,
              child: JiggAnimatedChild(
                motion: JiggMotion.elasticPop,
                child: _HorizonPastelIconTile(
                  svgData: coverTransitionStyle ==
                          HorizonCoverTransitionStyle.liquidGlass
                      ? _kHorizonTransitionLiquidGlassSvg
                      : _kHorizonTransitionNormalFadeSvg,
                  liquidGlass: coverTransitionStyle ==
                      HorizonCoverTransitionStyle.liquidGlass,
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 4),
        // Toggle monochrome silver-gelatin vs full color editorial print
        Semantics(
          button: true,
          label: monochromeArtwork
              ? 'Switch horizon artwork to color'
              : 'Switch horizon artwork to monochrome',
          child: JiggTapRegion(
            child: GestureDetector(
              key: const Key('horizon_artwork_tone_toggle'),
              behavior: HitTestBehavior.opaque,
              onTap: onToggleMonochrome,
              child: JiggAnimatedChild(
                motion: JiggMotion.elasticPop,
                child: _HorizonPastelIconTile(
                  svgData: monochromeArtwork
                      ? _kHorizonThemeMonoSvg
                      : _kHorizonThemeColorSvg,
                  liquidGlass: coverTransitionStyle ==
                      HorizonCoverTransitionStyle.liquidGlass,
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 4),
        // Player Appearance picker shortcut
        Semantics(
          button: true,
          label: 'Player Appearance',
          child: JiggTapRegion(
            child: GestureDetector(
              key: const Key('horizon_player_appearance_button'),
              behavior: HitTestBehavior.opaque,
              onTap: () {
                HapticFeedback.selectionClick();
                onOpenAppearancePicker();
              },
              child: JiggAnimatedChild(
                motion: JiggMotion.elasticPop,
                child: _HorizonPastelIconTile(
                  icon: Icons.style_rounded,
                  liquidGlass: coverTransitionStyle ==
                      HorizonCoverTransitionStyle.liquidGlass,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _HorizonDiscMetadataBlock extends StatelessWidget {
  const _HorizonDiscMetadataBlock({
    required this.track,
    required this.playback,
    required this.controller,
    required this.discAngle,
    required this.discSize,
    required this.paperColor,
    required this.monochromeArtwork,
    required this.reduceMotion,
    required this.formatClock,
    required this.onTapDisc,
    this.accentColor,
    this.onOpenArtist,
  });

  final MediaTrack track;
  final PlaybackState playback;
  final SkiftAudioController controller;
  final ValueListenable<double> discAngle;
  final double discSize;
  final Color paperColor;
  final Color? accentColor;
  final bool monochromeArtwork;
  final bool reduceMotion;
  final String Function(Duration) formatClock;
  final VoidCallback onTapDisc;
  final VoidCallback? onOpenArtist;

  Widget _buildSlideFadeMeta({
    required String valueKey,
    required Widget child,
  }) {
    return AnimatedSwitcher(
      duration:
          reduceMotion ? Duration.zero : const Duration(milliseconds: 280),
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      layoutBuilder: (currentChild, previousChildren) => Stack(
        alignment: Alignment.centerLeft,
        children: <Widget>[
          ...previousChildren,
          if (currentChild != null) currentChild,
        ],
      ),
      transitionBuilder: (child, animation) {
        if (reduceMotion) return child;
        final slide = Tween<Offset>(
          begin: const Offset(0, 0.22),
          end: Offset.zero,
        ).animate(
          CurvedAnimation(parent: animation, curve: Curves.easeOutCubic),
        );
        return FadeTransition(
          opacity: animation,
          child: SlideTransition(position: slide, child: child),
        );
      },
      child: KeyedSubtree(key: ValueKey<String>(valueKey), child: child),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDarkCanvas = paperColor.computeLuminance() < 0.35;
    final ink = isDarkCanvas ? Colors.white : const Color(0xFF161619);
    final inkMuted =
        isDarkCanvas ? Colors.white.withAlpha(182) : const Color(0xFF5D5751);

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        // Tactile holographic spinning Mini Compact Disc (tap to play/pause)
        _HorizonMiniCompactDisc(
          key: const Key('horizon_vinyl_medallion'),
          track: track,
          discAngle: discAngle,
          discSize: discSize,
          paperColor: paperColor,
          rimGlowColor: accentColor,
          isPlaying: playback.isPlaying,
          monochromeArtwork: monochromeArtwork,
          onTap: onTapDisc,
        ),
        const SizedBox(width: 12),
        // Track title, artist, live elapsed clock & wavy progress scrubber
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              _buildSlideFadeMeta(
                valueKey: 'horizon_meta_title_${track.id}_${track.title}',
                child: MarqueeText(
                  context.musicTitle(track.title),
                  enabled: playback.isPlaying && !reduceMotion &&
                      TickerMode.valuesOf(context).enabled,
                  key: const Key('now_playing_track_title'),
                  style: context.text.titleSmall?.copyWith(
                    color: ink,
                    fontWeight: FontWeight.w700,
                    fontSize: 13.5,
                    height: 1.18,
                    letterSpacing: -0.15,
                  ),
                ),
              ),
              const SizedBox(height: 2),
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: onOpenArtist,
                child: _buildSlideFadeMeta(
                  valueKey: 'horizon_meta_artist_${track.id}_${track.artist}',
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Flexible(
                        child: MarqueeText(
                          context.musicArtist(track.artist),
                          enabled: playback.isPlaying && !reduceMotion &&
                              TickerMode.valuesOf(context).enabled,
                          key: const Key('now_playing_track_artist'),
                          style: context.text.bodySmall?.copyWith(
                            color: inkMuted,
                            fontSize: 11.2,
                            fontWeight: FontWeight.w500,
                            height: 1.15,
                          ),
                        ),
                      ),
                      if (onOpenArtist != null) ...[
                        const SizedBox(width: 2),
                        Icon(
                          Icons.chevron_right_rounded,
                          size: 13,
                          color: inkMuted.withAlpha(190),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 5),
              ValueListenableBuilder<Duration>(
                valueListenable: PlayerVisibility.positionOf(
                  context,
                  controller.positionListenable,
                ),
                builder: (context, livePos, _) {
                  final totalMs = playback.duration.inMilliseconds;
                  final progress = totalMs > 0
                      ? (livePos.inMilliseconds / totalMs).clamp(0.0, 1.0)
                      : 0.0;
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Consumer(
                        builder: (context, ref, _) {
                          final showTotal = ref.watch(
                            appSettingsProvider.select(
                              (s) => s.playerShowTotalDuration,
                            ),
                          );
                          final remSec = (playback.duration.inSeconds -
                                  livePos.inSeconds)
                              .clamp(0, 35999);
                          final rightTime = showTotal
                              ? formatClock(playback.duration)
                              : '-${formatClock(Duration(seconds: remSec))}';
                          return GestureDetector(
                            key: const Key('horizon_duration_toggle'),
                            behavior: HitTestBehavior.opaque,
                            onTap: track.isLive
                                ? null
                                : () {
                                    HapticFeedback.selectionClick();
                                    ref
                                        .read(appSettingsProvider.notifier)
                                        .togglePlayerShowTotalDuration();
                                  },
                            child: Text(
                              track.isLive
                                  ? 'ON AIR'
                                  : '${formatClock(livePos)} / $rightTime',
                              style: SkiftTheme.mono(
                                color: inkMuted,
                                size: 9.5,
                                weight: FontWeight.w600,
                              ),
                            ),
                          );
                        },
                      ),
                      const SizedBox(height: 2),
                      if (context.tokens.isMinxM3e)
                        MinxM3eWavyScrubber(
                          key: const Key('horizon_wavy_scrubber'),
                          progress: progress,
                          isPlaying: playback.isPlaying,
                          reduceMotion: reduceMotion,
                          isLive: track.isLive,
                          enabled: !track.isLive && totalMs > 0,
                          activeColor: accentColor != null
                              ? Color.lerp(accentColor!, Colors.white, 0.24)!
                              : ink,
                          trackColor: ink.withAlpha(46),
                          height: 22,
                          onSeekFraction: (f) {
                            if (totalMs <= 0) return;
                            unawaited(
                              controller.seek(
                                Duration(milliseconds: (totalMs * f).round()),
                              ),
                            );
                          },
                        )
                      else
                        _HorizonWavyScrubber(
                          key: const Key('horizon_wavy_scrubber'),
                          progress: progress,
                          isPlaying: playback.isPlaying && !reduceMotion,
                          isLive: track.isLive,
                          enabled: !track.isLive && totalMs > 0,
                          activeColor: accentColor != null
                              ? Color.lerp(accentColor!, Colors.white, 0.24)!
                              : ink,
                          glowColor: accentColor,
                          trackColor: ink.withAlpha(46),
                          paperColor: paperColor,
                          onSeekFraction: (f) {
                            if (totalMs <= 0) return;
                            unawaited(
                              controller.seek(
                                Duration(milliseconds: (totalMs * f).round()),
                              ),
                            );
                          },
                        ),
                    ],
                  );
                },
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Tactile holographic Mini Compact Disc:
/// - Soft dual-layer contact drop shadow + brushed polycarbonate outer bevel
/// - Rotating full-bleed printed album artwork label
/// - Stationary prismatic optical CD light sheen (iridescent in color mode,
///   platinum-silver specular flare in monochrome mode)
/// - Translucent polycarbonate clamping hub, stacking ring, and recessed
///   transparent center spindle hole revealing the warm paper beneath
class _HorizonMiniCompactDisc extends StatelessWidget {
  const _HorizonMiniCompactDisc({
    required this.track,
    required this.discAngle,
    required this.discSize,
    required this.paperColor,
    required this.isPlaying,
    required this.monochromeArtwork,
    required this.onTap,
    this.rimGlowColor,
    super.key,
  });

  final MediaTrack track;
  final ValueListenable<double> discAngle;
  final double discSize;
  final Color paperColor;
  final Color? rimGlowColor;
  final bool isPlaying;
  final bool monochromeArtwork;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    const ink = Color(0xFF161619);

    return Semantics(
      button: true,
      label: isPlaying ? 'Pause track' : 'Play track',
      child: JiggTapRegion(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: AnimatedScale(
            scale: isPlaying ? 1.0 : 0.96,
            duration: const Duration(milliseconds: 240),
            curve: Curves.easeOutCubic,
            child: Container(
              width: discSize,
              height: discSize,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: const Color(0xFFE6E4E2),
                border: rimGlowColor != null
                    ? Border.all(
                        color: rimGlowColor!.withAlpha(isPlaying ? 175 : 115),
                        width: 1.35,
                      )
                    : null,
                boxShadow: [
                  if (rimGlowColor != null)
                    BoxShadow(
                      color: rimGlowColor!.withAlpha(isPlaying ? 92 : 52),
                      blurRadius: isPlaying ? 18 : 11,
                      spreadRadius: 0.6,
                    ),
                  BoxShadow(
                    color: ink.withAlpha(isPlaying ? 46 : 32),
                    blurRadius: isPlaying ? 14 : 9,
                    offset: Offset(0, isPlaying ? 6 : 3.5),
                  ),
                  BoxShadow(
                    color: ink.withAlpha(24),
                    blurRadius: 3.5,
                    offset: const Offset(0, 1.5),
                  ),
                ],
              ),
              child: ClipOval(
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    // 1. Rotating printed CD artwork label
                    ValueListenableBuilder<double>(
                      valueListenable: discAngle,
                      builder: (context, angle, child) {
                        return Transform.rotate(
                          key: const Key('horizon_vinyl_spin_transform'),
                          angle: angle,
                          child: child,
                        );
                      },
                      child: RepaintBoundary(
                        child: ColorFiltered(
                          colorFilter: monochromeArtwork
                              ? const ColorFilter.matrix(<double>[
                                  0.34,
                                  0.56,
                                  0.10,
                                  0,
                                  0,
                                  0.34,
                                  0.56,
                                  0.10,
                                  0,
                                  0,
                                  0.34,
                                  0.56,
                                  0.10,
                                  0,
                                  0,
                                  0,
                                  0,
                                  0,
                                  1,
                                  0,
                                ])
                              : const ColorFilter.mode(
                                  Colors.transparent,
                                  BlendMode.dst,
                                ),
                          child: TrackArtwork(
                            imageUrl: track.artworkUrl,
                            localPath: track.localCoverPath,
                            seed: track.accentSeed,
                            size: discSize,
                            radius: discSize,
                            isLive: track.isLive,
                          ),
                        ),
                      ),
                    ),

                    // 2. Stationary optical CD sheen, data micro-grooves,
                    //    clamping hub & punched paper-revealing center hole
                    IgnorePointer(
                      child: CustomPaint(
                        size: Size.square(discSize),
                        painter: _MiniCdOpticalSheenPainter(
                          paperColor: paperColor,
                          monochrome: monochromeArtwork,
                        ),
                      ),
                    ),

                    // 3. Subtle frosted play cue when paused
                    IgnorePointer(
                      child: AnimatedOpacity(
                        opacity: isPlaying ? 0.0 : 1.0,
                        duration: const Duration(milliseconds: 200),
                        curve: Curves.easeOutCubic,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: ink.withAlpha(52),
                          ),
                          child: Center(
                            child: Container(
                              width: discSize * 0.34,
                              height: discSize * 0.34,
                              decoration: BoxDecoration(
                                color: ink.withAlpha(190),
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: Colors.white.withAlpha(175),
                                  width: 1.0,
                                ),
                              ),
                              child: Icon(
                                Icons.play_arrow_rounded,
                                size: discSize * 0.21,
                                color: paperColor,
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

class _MiniCdOpticalSheenPainter extends CustomPainter {
  const _MiniCdOpticalSheenPainter({
    required this.paperColor,
    required this.monochrome,
  });

  final Color paperColor;
  final bool monochrome;

  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width / 2, size.height / 2);
    final r = size.width / 2;
    final rect = Rect.fromCircle(center: c, radius: r);

    // 1. Stationary holographic / platinum butterfly specular sheen
    final sheenColors = monochrome
        ? <Color>[
            Colors.white.withAlpha(0),
            Colors.white.withAlpha(88),
            const Color(0xFFDDE2EB).withAlpha(46),
            Colors.white.withAlpha(0),
            Colors.black.withAlpha(24),
            Colors.white.withAlpha(0),
            Colors.white.withAlpha(76),
            const Color(0xFFE6E9F0).withAlpha(40),
            Colors.white.withAlpha(0),
          ]
        : <Color>[
            Colors.white.withAlpha(0),
            const Color(0xFFA5F3FC).withAlpha(64),
            Colors.white.withAlpha(108),
            const Color(0xFFE9D5FF).withAlpha(74),
            const Color(0xFFFECDD3).withAlpha(56),
            Colors.white.withAlpha(0),
            const Color(0xFFBBF7D0).withAlpha(54),
            Colors.white.withAlpha(92),
            const Color(0xFFBAE6FD).withAlpha(58),
            Colors.white.withAlpha(0),
          ];
    final sheenStops = monochrome
        ? const <double>[0.0, 0.14, 0.22, 0.34, 0.50, 0.62, 0.74, 0.84, 1.0]
        : const <double>[
            0.0,
            0.10,
            0.16,
            0.23,
            0.30,
            0.46,
            0.58,
            0.66,
            0.74,
            1.0,
          ];
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..shader = SweepGradient(
          startAngle: -math.pi * 0.25,
          endAngle: math.pi * 1.75,
          colors: sheenColors,
          stops: sheenStops,
        ).createShader(rect),
    );

    // 2. Fine concentric optical data-track micro-rings
    final groovePaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.55;
    for (final frac in const <double>[0.58, 0.70, 0.82, 0.91]) {
      groovePaint.color = Colors.white.withAlpha(frac == 0.82 ? 52 : 28);
      canvas.drawCircle(c, r * frac, groovePaint);
    }

    // 3. Outer polycarbonate bevel rim (silver highlight top-left, dark rim bottom-right)
    canvas.drawCircle(
      c,
      r - 0.85,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.7
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Colors.white.withAlpha(220),
            const Color(0xFFC8CBD2).withAlpha(165),
            const Color(0xFF161619).withAlpha(115),
          ],
          stops: const [0.0, 0.5, 1.0],
        ).createShader(rect),
    );

    // 4. Translucent polycarbonate inner clamping hub (38% diameter)
    final hubR = r * 0.38;
    canvas.drawCircle(
      c,
      hubR,
      Paint()..color = Colors.white.withAlpha(72),
    );
    canvas.drawCircle(
      c,
      hubR,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.9
        ..color = Colors.white.withAlpha(185),
    );

    // Subtle metallic stacking ring + 8 micro-clamping dashes
    final stackR = r * 0.28;
    canvas.drawCircle(
      c,
      stackR,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.1
        ..color = const Color(0xFF161619).withAlpha(88),
    );
    final tickPaint = Paint()
      ..color = Colors.white.withAlpha(160)
      ..strokeWidth = 0.85
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < 8; i++) {
      final a = i * (math.pi / 4.0);
      canvas.drawLine(
        Offset(c.dx + math.cos(a) * (r * 0.30), c.dy + math.sin(a) * (r * 0.30)),
        Offset(c.dx + math.cos(a) * (r * 0.35), c.dy + math.sin(a) * (r * 0.35)),
        tickPaint,
      );
    }

    // 5. Punched transparent center spindle hole showing warm paper beneath
    final holeR = r * 0.175;
    canvas.drawCircle(c, holeR, Paint()..color = paperColor);
    // Inner top-left depth shadow inside the punched hole
    canvas.drawCircle(
      c,
      holeR,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.25
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            const Color(0xFF161619).withAlpha(135),
            const Color(0xFF161619).withAlpha(42),
            Colors.white.withAlpha(170),
          ],
          stops: const [0.0, 0.55, 1.0],
        ).createShader(Rect.fromCircle(center: c, radius: holeR)),
    );
  }

  @override
  bool shouldRepaint(covariant _MiniCdOpticalSheenPainter oldDelegate) =>
      oldDelegate.paperColor != paperColor ||
      oldDelegate.monochrome != monochrome;
}

/// Flowing sinusoidal wavy horizontal progress scrubber matching Classic and
/// Vinyl Deck appearances, tuned to Horizon's crisp editorial ink palette.
class _HorizonWavyScrubber extends StatefulWidget {
  const _HorizonWavyScrubber({
    required this.progress,
    required this.isPlaying,
    required this.isLive,
    required this.enabled,
    required this.activeColor,
    required this.trackColor,
    required this.paperColor,
    required this.onSeekFraction,
    this.glowColor,
    super.key,
  });

  final double progress;
  final bool isPlaying;
  final bool isLive;
  final bool enabled;
  final Color activeColor;
  final Color? glowColor;
  final Color trackColor;
  final Color paperColor;
  final ValueChanged<double> onSeekFraction;

  @override
  State<_HorizonWavyScrubber> createState() => _HorizonWavyScrubberState();
}

class _HorizonWavyScrubberState extends State<_HorizonWavyScrubber>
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
      _ampCtrl.animateTo(0.0, curve: Curves.easeOutCubic);
    }
  }

  @override
  void didUpdateWidget(covariant _HorizonWavyScrubber oldWidget) {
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

  void _update(double dx, double width) {
    if (!widget.enabled || width <= 0) return;
    setState(() => _dragFraction = (dx / width).clamp(0.0, 1.0));
  }

  @override
  Widget build(BuildContext context) {
    final pct =
        widget.isLive ? 1.0 : (_dragFraction ?? widget.progress).clamp(0.0, 1.0);
    final isDragging = _dragFraction != null && widget.enabled;

    return LayoutBuilder(
      builder: (context, constraints) {
        final w = math.max(1.0, constraints.maxWidth);
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (d) {
            if (!widget.enabled) return;
            HapticFeedback.selectionClick();
            widget.onSeekFraction((d.localPosition.dx / w).clamp(0.0, 1.0));
          },
          onHorizontalDragStart: (d) {
            if (!widget.enabled) return;
            HapticFeedback.selectionClick();
            _update(d.localPosition.dx, w);
            _syncWaveAnim();
          },
          onHorizontalDragUpdate: (d) => _update(d.localPosition.dx, w),
          onHorizontalDragEnd: (_) {
            final target = _dragFraction;
            setState(() => _dragFraction = null);
            _syncWaveAnim();
            if (target != null && widget.enabled) {
              widget.onSeekFraction(target);
            }
          },
          onHorizontalDragCancel: () {
            setState(() => _dragFraction = null);
            _syncWaveAnim();
          },
          child: RepaintBoundary(
            child: SizedBox(
              height: 18,
              width: w,
              child: CustomPaint(
                willChange: widget.isPlaying && !widget.isLive,
                painter: _HorizonWavyScrubberPainter(
                  progress: pct,
                  waveAnimation: _throttledWaveAnim,
                  amplitudeAnimation: _ampCtrl,
                  repaintListenable: _repaintListenable,
                  activeColor: widget.activeColor,
                  glowColor: widget.glowColor,
                  trackColor: widget.trackColor,
                  paperColor: widget.paperColor,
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

class _HorizonWavyScrubberPainter extends CustomPainter {
  static final _wave = TaperedWave(step: 2.5, wavelength: 24);
  _HorizonWavyScrubberPainter({
    required this.progress,
    required this.waveAnimation,
    required this.amplitudeAnimation,
    required Listenable repaintListenable,
    required this.activeColor,
    required this.trackColor,
    required this.paperColor,
    required this.isDragging,
    required this.isLive,
    this.glowColor,
  }) : super(repaint: repaintListenable);

  final double progress;
  final Animation<double> waveAnimation;
  final Animation<double> amplitudeAnimation;
  final Color activeColor;
  final Color? glowColor;
  final Color trackColor;
  final Color paperColor;
  final bool isDragging;
  final bool isLive;

  final Path _wavePath = Path();

  @override
  void paint(Canvas canvas, Size size) {
    const inactiveTrackH = 2.0;
    final cy = size.height / 2;
    final thumbRadius = isDragging ? 5.2 : 4.1;
    final padX = isLive ? 2.0 : thumbRadius;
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
        Paint()..color = trackColor,
      );
    }

    // Flowing sinusoidal wave across the played portion (Classic/Vinyl style)
    final activeLen = fillX - padX;
    if (activeLen > 1.0) {
      _wave.trace(
        _wavePath,
        start: padX,
        end: fillX,
        centerY: cy,
        phase: waveAnimation.value * math.pi * 2.0,
        amplitude: 0.42 + 0.92 * amplitudeAnimation.value,
        taper: math.min(12.0, activeLen * 0.45),
      );

      final waveGlow = glowColor ?? activeColor;
      if (glowColor != null) {
        // Zero-FBO feathered wave glow (2 pure GPU strokes, zero MaskFilter.blur).
        canvas.drawPath(
          _wavePath,
          Paint()
            ..color = waveGlow.withAlpha(36)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 10.0
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round,
        );
        canvas.drawPath(
          _wavePath,
          Paint()
            ..color = waveGlow.withAlpha(78)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 5.6
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round,
        );
      } else {
        canvas.drawPath(
          _wavePath,
          Paint()
            ..color = waveGlow.withAlpha(36)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 4.4
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round,
        );
      }
      canvas.drawPath(
        _wavePath,
        Paint()
          ..color = activeColor
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.1
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
      );
    }

    if (!isLive) {
      final cx = fillX.clamp(thumbRadius, size.width - thumbRadius);
      final thumbGlow = glowColor ?? activeColor;
      if (glowColor != null) {
        final haloRadius = thumbRadius + 11.0;
        final haloRect = Rect.fromCircle(
          center: Offset(cx, cy),
          radius: haloRadius,
        );
        canvas.drawCircle(
          Offset(cx, cy),
          haloRadius,
          Paint()
            ..shader = RadialGradient(
              colors: [
                thumbGlow.withAlpha(isDragging ? 145 : 112),
                thumbGlow.withAlpha(isDragging ? 52 : 34),
                thumbGlow.withAlpha(0),
              ],
              stops: const [0.0, 0.52, 1.0],
            ).createShader(haloRect),
        );
      }
      canvas.drawCircle(
        Offset(cx, cy),
        thumbRadius + 3.0,
        Paint()..color = thumbGlow.withAlpha(isDragging ? 68 : 44),
      );
      canvas.drawCircle(
        Offset(cx, cy),
        thumbRadius,
        Paint()..color = glowColor != null ? Colors.white : activeColor,
      );
      canvas.drawCircle(
        Offset(cx, cy),
        thumbRadius,
        Paint()
          ..color = glowColor ?? paperColor
          ..style = PaintingStyle.stroke
          ..strokeWidth = glowColor != null ? 1.5 : 1.25,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _HorizonWavyScrubberPainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.activeColor != activeColor ||
      oldDelegate.trackColor != trackColor ||
      oldDelegate.isDragging != isDragging ||
      oldDelegate.isLive != isLive;
}

// =============================================================================
// Kinetic Flash Lyrics Editorial Block (Paper Canvas)
// =============================================================================

bool _hasDisplayableHorizonLyrics(
  LyricsDocument? doc, {
  bool isLive = false,
}) {
  if (isLive || doc == null || !doc.found || doc.instrumental) {
    return false;
  }
  return doc.hasSynced;
}

class _HorizonFlashLyricsStage extends ConsumerStatefulWidget {
  const _HorizonFlashLyricsStage({
    required this.track,
    required this.playback,
    required this.controller,
    required this.flashingLyricsEnabled,
    required this.flashLyricsStyle,
    required this.atmosphere,
    required this.adaptiveColorEnabled,
    required this.reduceMotion,
    required this.compact,
    required this.paperColor,
    required this.waveAnimation,
    required this.onOpenLyrics,
    this.accentColor,
    super.key,
  });

  final MediaTrack track;
  final PlaybackState playback;
  final SkiftAudioController controller;
  final bool flashingLyricsEnabled;
  final HorizonFlashLyricsStyle flashLyricsStyle;
  final CoverAtmosphere atmosphere;
  final bool adaptiveColorEnabled;
  final bool reduceMotion;
  final bool compact;
  final Color paperColor;
  final Color? accentColor;
  final Animation<double> waveAnimation;
  final VoidCallback onOpenLyrics;

  @override
  ConsumerState<_HorizonFlashLyricsStage> createState() =>
      _HorizonFlashLyricsStageState();
}

class _HorizonFlashLyricsStageState
    extends ConsumerState<_HorizonFlashLyricsStage>
    with TickerProviderStateMixin {
  late final AnimationController _flashController;
  late final KineticLyricsClock _lyricsClock;
  bool _snapOnResume = false;
  late final Listenable _stageListenable;

  String _lastLyricKey = '';
  String? _outgoingLineText;
  String? _currentPlainText;
  NightcorePhraseSplit? _outgoingNightcoreSplit;
  NightcorePhraseSplit? _currentNightcoreSplit;
  (String, LyricLine)? _cachedTimingsKey;
  List<NightcoreWordTiming> _cachedNightcoreTimings = const [];
  (String, LyricLine)? _cachedClusterKey;
  List<KineticWordCluster> _cachedClusters = const [];

  bool _hasActiveSyncedLine = false;

  @override
  void initState() {
    super.initState();
    _flashController = AnimationController(
      vsync: this,
      duration: Duration(
        milliseconds: widget.flashLyricsStyle ==
                HorizonFlashLyricsStyle.nightcoreKinetic
            ? 680
            : 540,
      ),
      value: 1.0,
    );
    _lyricsClock = KineticLyricsClock(this);
    _stageListenable = Listenable.merge([_lyricsClock.lineIndex, _flashController]);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _bindClock();
  }

  void _bindClock() {
    final resumed = _lyricsClock.bind(
      PlayerVisibility.positionOf(context, widget.controller.positionListenable),
      visible: TickerMode.valuesOf(context).enabled,
    );
    if (resumed) {
      _lastLyricKey = '';
      _snapOnResume = true;
      _outgoingLineText = null;
      _outgoingNightcoreSplit = null;
      _flashController.value = 1.0;
    }
    _syncKineticTicker();
  }

  void _syncKineticTicker() {
    _lyricsClock.setRunning(
      widget.playback.isPlaying &&
          !widget.reduceMotion &&
          widget.flashingLyricsEnabled &&
          _hasActiveSyncedLine,
    );
  }

  @override
  void didUpdateWidget(covariant _HorizonFlashLyricsStage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.flashLyricsStyle != widget.flashLyricsStyle) {
      _flashController.duration = Duration(
        milliseconds: widget.flashLyricsStyle ==
                HorizonFlashLyricsStyle.nightcoreKinetic
            ? 680
            : 540,
      );
    }
    if (oldWidget.controller != widget.controller) _bindClock();
    if (oldWidget.track.id != widget.track.id) {
      _lastLyricKey = '';
      _outgoingLineText = null;
      _currentPlainText = null;
      _outgoingNightcoreSplit = null;
      _currentNightcoreSplit = null;
      _cachedTimingsKey = null;
      _cachedNightcoreTimings = const [];
      _cachedClusterKey = null;
      _cachedClusters = const [];
    }
    _syncKineticTicker();
  }

  @override
  void dispose() {
    _lyricsClock.dispose();
    _flashController.dispose();
    super.dispose();
  }

  void _triggerFlashIfChanged(String nextKey, String? nextPlainText) {
    if (nextKey == _lastLyricKey) return;
    if (_lastLyricKey.isNotEmpty &&
        _currentPlainText != null &&
        _currentPlainText != nextPlainText) {
      _outgoingLineText = _currentPlainText;
      _outgoingNightcoreSplit = _currentNightcoreSplit;
    } else {
      _outgoingLineText = null;
      _outgoingNightcoreSplit = null;
    }
    _lastLyricKey = nextKey;
    _currentPlainText = nextPlainText;
    _currentNightcoreSplit = (nextPlainText != null && nextPlainText.isNotEmpty)
        ? splitNightcoreKineticPhrase(nextPlainText)
        : null;
    if (widget.reduceMotion || _snapOnResume) {
      _snapOnResume = false;
      _flashController.value = 1.0;
    } else {
      _flashController.forward(from: 0.0);
    }
  }

  List<NightcoreWordTiming> _getCachedNightcoreTimings({
    required String cacheKey,
    required LyricLine line,
    required int nextLineStartMs,
  }) {
    if (_cachedTimingsKey == (cacheKey, line)) return _cachedNightcoreTimings;
    _cachedTimingsKey = (cacheKey, line);
    _cachedNightcoreTimings = buildNightcoreWordTimings(
      line: line,
      nextLineStartMs: nextLineStartMs,
    );
    return _cachedNightcoreTimings;
  }

  List<KineticWordCluster> _getCachedWordClusters({
    required String cacheKey,
    required LyricLine line,
    required int nextLineStartMs,
  }) {
    if (_cachedClusterKey == (cacheKey, line)) return _cachedClusters;
    _cachedClusterKey = (cacheKey, line);
    _cachedClusters = buildKineticWordClusters(
      line,
      fallbackLineEndMs: nextLineStartMs,
    );
    return _cachedClusters;
  }

  @override
  Widget build(BuildContext context) {
    final isDarkCanvas = widget.paperColor.computeLuminance() < 0.35;
    final ink = isDarkCanvas ? Colors.white : const Color(0xFF151518);
    final inkMuted =
        isDarkCanvas ? Colors.white.withAlpha(178) : const Color(0xFF665F58);

    final lyricsDoc =
        ref.watch(activeTrackLyricsProvider(widget.track)).valueOrNull;
    final offsetMs = ref.watch(
      lyricsOffsetMapProvider.select((m) => m[widget.track.id] ?? 0),
    );
    final hasSynced = _hasDisplayableHorizonLyrics(
      lyricsDoc,
      isLive: widget.track.isLive,
    );
    final lines = widget.flashingLyricsEnabled && hasSynced
        ? lyricsDoc!.syncedLines
        : const <LyricLine>[];
    _lyricsClock.configure(
      lines,
      offsetMs: 30 - offsetMs,
      round: true,
      hideAtZero: !widget.playback.isPlaying,
    );

    return RepaintBoundary(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          HapticFeedback.selectionClick();
          widget.onOpenLyrics();
        },
        child: AnimatedBuilder(
        animation: _stageListenable,
        builder: (context, _) {
          final index = _lyricsClock.lineIndex.value;
          final line = index < 0 ? null : lines[index];
          final active = line == null || line.isInstrumental || line.text.trim().isEmpty
              ? null
              : (index: index, line: line);
          final nextHasActive = active != null;
          if (nextHasActive != _hasActiveSyncedLine) {
            _hasActiveSyncedLine = nextHasActive;
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) _syncKineticTicker();
            });
          } else {
            _syncKineticTicker();
          }

          String? nextLineText;
          int nextLineStartMs = (active?.line.timestamp.inMilliseconds ?? 0) +
              3200;
          if (active != null && lyricsDoc != null) {
            final nextIdx = active.index + 1;
            if (nextIdx < lyricsDoc.syncedLines.length) {
              final candidate = lyricsDoc.syncedLines[nextIdx];
              nextLineStartMs = candidate.timestamp.inMilliseconds;
              if (!candidate.isInstrumental &&
                  candidate.text.trim().isNotEmpty) {
                nextLineText = candidate.text.trim();
              }
            } else if (active.line.endTime != null) {
              nextLineStartMs = active.line.endTime!.inMilliseconds;
            }
          }

          final lyricIdentity = active != null
              ? '${widget.track.id}:${active.index}'
              : '${widget.track.id}:fallback:${widget.flashingLyricsEnabled}';
          _triggerFlashIfChanged(lyricIdentity, active?.line.text.trim());

          final rawT = _flashController.value;
          final easeT = Curves.easeOutQuart.transform(rawT);
          final springT = widget.reduceMotion
              ? 1.0
              : const Cubic(0.16, 1.0, 0.3, 1.0).transform(rawT);
          final flashPulse = (1.0 - easeT) * (1.0 - easeT);

          final isNightcoreStyle = widget.flashLyricsStyle ==
              HorizonFlashLyricsStyle.nightcoreKinetic;

          final String headerTag;
          if (!widget.flashingLyricsEnabled) {
            headerTag = 'EDITORIAL NOTE';
          } else if (active != null) {
            final idxStr = (active.index + 1).toString().padLeft(2, '0');
            if (isNightcoreStyle) {
              headerTag = '$idxStr · KINETIC POP';
            } else {
              headerTag = active.line.hasWords
                  ? '$idxStr · WORD SYNC'
                  : '$idxStr · FLASH LYRICS';
            }
          } else if (hasSynced) {
            headerTag = 'SYNC · STANDBY';
          } else {
            headerTag = 'FLASH LYRICS';
          }

          final baseFontSize = widget.compact ? 12.6 : 13.8;
          final baseTextStyle = (context.text.titleSmall ?? const TextStyle())
              .copyWith(
            fontSize: baseFontSize,
            height: 1.24,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.2,
            color: ink,
          );

          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Animated editorial timeline rule (pulses wide on each lyric hit)
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 18.0 + (widget.reduceMotion ? 0.0 : 12.0 * flashPulse),
                    height: 1.7,
                    decoration: BoxDecoration(
                      color: ink,
                      borderRadius: BorderRadius.circular(99),
                    ),
                  ),
                  const SizedBox(width: 7),
                  if (active != null && widget.playback.isPlaying) ...[
                    Transform.scale(
                      scale: 0.85 + 0.35 * math.sin(widget.waveAnimation.value * math.pi * 4).abs(),
                      child: Container(
                        width: 4.5,
                        height: 4.5,
                        decoration: BoxDecoration(
                          color: ink,
                          shape: BoxShape.circle,
                        ),
                      ),
                    ),
                    const SizedBox(width: 5),
                  ],
                  Flexible(
                    child: Text(
                      headerTag,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: SkiftTheme.mono(
                        color: inkMuted,
                        size: 8.8,
                        weight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              SizedBox(height: widget.compact ? 5 : 6),

              // Main Motion-Graphics Kinetic Flash Lyric Stage
              if (isNightcoreStyle && active != null)
                NightcoreKineticLyricsView(
                  key: const Key('horizon_flash_lyric_nightcore_kinetic'),
                  lineIndex: active.index,
                  timings: _getCachedNightcoreTimings(
                    cacheKey: '$lyricIdentity:$nextLineStartMs',
                    line: active.line,
                    nextLineStartMs: nextLineStartMs,
                  ),
                  clock: _lyricsClock,
                  lineStartMs: active.line.timestamp.inMilliseconds,
                  lineEndMs:
                      active.line.endTime?.inMilliseconds ?? nextLineStartMs,
                  flashProgress: rawT,
                  atmosphere: widget.atmosphere,
                  adaptiveColorEnabled: widget.adaptiveColorEnabled,
                  paperColor: widget.paperColor,
                  reduceMotion: widget.reduceMotion,
                  compact: widget.compact,
                  outgoingSplit: _outgoingNightcoreSplit,
                )
              else
                Stack(
                  clipBehavior: Clip.none,
                  children: [
                    // Outgoing lyric ghost drifting upward & dissolving
                    if (_outgoingLineText != null &&
                        !widget.reduceMotion &&
                        rawT < 0.78)
                      IgnorePointer(
                        child: Transform.translate(
                          offset: Offset(0, -14.0 * easeT),
                          child: Transform.scale(
                            scale: 1.0 - 0.04 * easeT,
                            alignment: Alignment.centerLeft,
                            child: Opacity(
                              opacity: ((1.0 - (rawT / 0.78)) * 0.34)
                                  .clamp(0.0, 1.0),
                              child: Text(
                                _outgoingLineText!,
                                maxLines: widget.compact ? 2 : 3,
                                overflow: TextOverflow.ellipsis,
                                style: baseTextStyle.copyWith(
                                  color: ink.withAlpha(140),
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),

                    // Incoming / active kinetic lyric
                    Transform.translate(
                      offset: Offset(
                        0,
                        widget.reduceMotion ? 0.0 : (1.0 - springT) * 12.0,
                      ),
                      child: Transform.scale(
                        scale: widget.reduceMotion
                            ? 1.0
                            : (0.965 + 0.035 * springT),
                        alignment: Alignment.centerLeft,
                        child: Opacity(
                          opacity: (0.25 + 0.75 * easeT).clamp(0.0, 1.0),
                          child: _buildActiveLyricBody(
                            context: context,
                            active: active,
                            lyricIdentity: lyricIdentity,
                            nextLineStartMs: nextLineStartMs,
                            flashPulse: flashPulse,
                            baseTextStyle: baseTextStyle,
                            hasSynced: hasSynced,
                            ink: ink,
                            inkMuted: inkMuted,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),

              // Whisper-soft upcoming lyric preview drifting into place (editorial mode only)
              if (nextLineText != null &&
                  !widget.compact &&
                  !isNightcoreStyle) ...[
                const SizedBox(height: 4),
                Transform.translate(
                  offset: Offset(
                    0,
                    widget.reduceMotion ? 0.0 : (1.0 - easeT) * 5.0,
                  ),
                  child: Opacity(
                    opacity: (0.28 + 0.72 * easeT).clamp(0.0, 1.0),
                    child: Text(
                      nextLineText,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.text.bodySmall?.copyWith(
                        color: ink.withAlpha(94),
                        fontSize: 10.6,
                        fontWeight: FontWeight.w500,
                        height: 1.2,
                      ),
                    ),
                  ),
                ),
              ],
            ],
          );
        },
      ),
      ),
    );
  }

  Widget _buildActiveLyricBody({
    required BuildContext context,
    required ({int index, LyricLine line})? active,
    required String lyricIdentity,
    required int nextLineStartMs,
    required double flashPulse,
    required TextStyle baseTextStyle,
    required bool hasSynced,
    required Color ink,
    required Color inkMuted,
  }) {
    if (active != null) {
      if (active.line.hasWords) {
        final clusters = _getCachedWordClusters(
          cacheKey: '$lyricIdentity:$nextLineStartMs',
          line: active.line,
          nextLineStartMs: nextLineStartMs,
        );
        if (clusters.isNotEmpty) {
          return KineticWordSyncParagraph(
            key: const Key('horizon_flash_lyric_word_sync'),
            clusters: clusters,
            clock: _lyricsClock,
            textStyle: baseTextStyle,
            ink: ink,
            accentColor: widget.accentColor,
            reduceMotion: widget.reduceMotion,
            compact: widget.compact,
          );
        }
      }

      // Line-synced kinetic sweep: liquid left-to-right ink wipe across the
      // active line's vocal duration with crisp ink contrast.
      final lineStartMs = active.line.timestamp.inMilliseconds;
      final lineEndMs = active.line.endTime?.inMilliseconds ?? nextLineStartMs;
      final lineDurMs = math.max(900, lineEndMs - lineStartMs);
      final lineText = active.line.text.trim();

      final isLightInk = ink.computeLuminance() > 0.5;
      final filledColor =
          isLightInk ? Colors.white : const Color(0xFF0A0A0D);
      final leadColor = isLightInk
          ? Color.lerp(
              Colors.white,
              widget.atmosphere.isDefault
                  ? const Color(0xFFDDB7F9)
                  : widget.atmosphere.lightTop,
              0.35,
            )!
          : ink;
      final unsungColor = ink.withAlpha(isLightInk ? 112 : 118);

      return LyricMask(
        clock: _lyricsClock,
        shader: (bounds) {
          final lineProgress =
              ((_lyricsClock.value - lineStartMs) / lineDurMs).clamp(0.0, 1.0);
          final sweep = widget.reduceMotion
              ? 1.0
              : (0.14 + 0.86 * Curves.easeOutSine.transform(lineProgress))
                  .clamp(0.0, 1.0);
          final edge = (sweep + 0.14).clamp(0.0, 1.0);
          return LinearGradient(
            begin: Alignment.centerLeft,
            end: Alignment.centerRight,
            colors: [
              filledColor,
              leadColor,
              unsungColor,
            ],
            stops: [
              (sweep - 0.04).clamp(0.0, 1.0),
              sweep,
              edge,
            ],
          ).createShader(bounds);
        },
        child: RichText(
          key: const Key('horizon_flash_lyric_active_text'),
          maxLines: widget.compact ? 2 : 3,
          overflow: TextOverflow.ellipsis,
          text: TextSpan(
            text: lineText,
            style: baseTextStyle.copyWith(
              color: Colors.white,
              backgroundColor: flashPulse > 0.06 && !widget.reduceMotion
                  ? ink.withAlpha(((isLightInk ? 26 : 18) * flashPulse).round())
                  : null,
            ),
          ),
        ),
      );
    }

    if (!widget.flashingLyricsEnabled) {
      return Text(
        widget.track.album.isNotEmpty
            ? '${widget.track.album}\nTap to view full lyrics'
            : 'Tap to open full lyrics & sync controls',
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: context.text.bodySmall?.copyWith(
          color: inkMuted,
          fontSize: widget.compact ? 11.4 : 12.2,
          height: 1.32,
          fontWeight: FontWeight.w600,
        ),
      );
    }

    if (hasSynced) {
      return Text(
        widget.playback.isPlaying
            ? '· · · instrumental · · ·'
            : 'Synced flash lyrics ready\nPress play to follow along',
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: context.text.bodySmall?.copyWith(
          color: ink.withAlpha(155),
          fontSize: widget.compact ? 11.5 : 12.6,
          height: 1.3,
          fontStyle: FontStyle.italic,
          fontWeight: FontWeight.w600,
        ),
      );
    }

    return Text(
      widget.track.isLive
          ? 'Live broadcast signal\nTap for station notes'
          : 'No synced flash lyrics yet\nTap to open lyrics sheet',
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      style: context.text.bodySmall?.copyWith(
        color: inkMuted,
        fontSize: widget.compact ? 11.2 : 12.0,
        height: 1.32,
        fontWeight: FontWeight.w600,
      ),
    );
  }
}

// =============================================================================
// Right-Side Vertical Dark Cliff Music Controls Rail (8 Controls)
// =============================================================================

class _HorizonRightMusicControlRail extends StatelessWidget {
  const _HorizonRightMusicControlRail({
    required this.playback,
    required this.controller,
    required this.audioTelemetry,
    required this.audioEngineCtrl,
    required this.isFav,
    required this.compact,
    required this.paperColor,
    required this.onToggleFavorite,
    required this.onOpenQueue,
    required this.onOpenLyrics,
    super.key,
  });

  final PlaybackState playback;
  final SkiftAudioController controller;
  final AudioEngineTelemetry audioTelemetry;
  final AudioEngineController audioEngineCtrl;
  final bool isFav;
  final bool compact;
  final Color paperColor;
  final VoidCallback onToggleFavorite;
  final VoidCallback onOpenQueue;
  final VoidCallback onOpenLyrics;

  @override
  Widget build(BuildContext context) {
    final repeatLabel = switch (playback.repeatMode) {
      PlaybackRepeatMode.off => 'Repeat',
      PlaybackRepeatMode.all => 'Rep All',
      PlaybackRepeatMode.one => 'Rep One',
    };
    final repeatGlyph = playback.repeatMode == PlaybackRepeatMode.one
        ? VinylPlayerGlyph.repeatOne
        : VinylPlayerGlyph.repeat;

    // All 8 controls strictly left-aligned along a clean vertical axis
    final items = <Widget>[
      _RailControlItem(
        key: const Key('now_playing_play_pause'),
        glyph:
            playback.isPlaying ? VinylPlayerGlyph.pause : VinylPlayerGlyph.play,
        label: playback.isPlaying ? 'Pause' : 'Play',
        semanticLabel: playback.isPlaying ? 'Pause' : 'Play',
        isPrimary: true,
        isLoading: playback.isBuffering,
        active: playback.isPlaying,
        accentColor: paperColor,
        compact: compact,
        onTap: () {
          HapticFeedback.mediumImpact();
          controller.togglePlayPause();
        },
      ),
      _RailControlItem(
        key: const Key('now_playing_next_button'),
        glyph: VinylPlayerGlyph.skipNext,
        label: 'Next',
        semanticLabel: 'Next track',
        accentColor: paperColor,
        compact: compact,
        onTap: () {
          HapticFeedback.selectionClick();
          controller.skipNext();
        },
      ),
      _RailControlItem(
        key: const Key('now_playing_prev_button'),
        glyph: VinylPlayerGlyph.skipPrevious,
        label: 'Prev',
        semanticLabel: 'Previous track',
        accentColor: paperColor,
        compact: compact,
        onTap: () {
          HapticFeedback.selectionClick();
          controller.skipPrevious();
        },
      ),
      _RailControlItem(
        key: const Key('now_playing_shuffle_button'),
        glyph: VinylPlayerGlyph.shuffle,
        label: 'Shuffle',
        semanticLabel:
            playback.isShuffled ? 'Disable shuffle' : 'Enable shuffle',
        active: playback.isShuffled,
        accentColor: const Color(0xFFF0D48A),
        compact: compact,
        onTap: () {
          HapticFeedback.selectionClick();
          controller.toggleShuffle();
        },
      ),
      _RailControlItem(
        key: const Key('now_playing_repeat_button'),
        glyph: repeatGlyph,
        label: repeatLabel,
        semanticLabel: repeatLabel,
        active: playback.repeatMode != PlaybackRepeatMode.off,
        accentColor: const Color(0xFFF0D48A),
        compact: compact,
        onTap: () {
          HapticFeedback.selectionClick();
          controller.cycleRepeatMode();
        },
      ),
      _RailControlItem(
        key: const Key('now_playing_heart_button'),
        glyph: isFav
            ? VinylPlayerGlyph.heartFilled
            : VinylPlayerGlyph.heartOutline,
        label: isFav ? 'Liked' : 'Like',
        semanticLabel: isFav ? 'Remove from favorites' : 'Add to favorites',
        active: isFav,
        accentColor: const Color(0xFFF27396),
        compact: compact,
        onTap: () {
          HapticFeedback.selectionClick();
          onToggleFavorite();
        },
      ),
      _RailControlItem(
        key: const Key('now_playing_queue_button'),
        glyph: VinylPlayerGlyph.queue,
        label: playback.queue.length > 1
            ? 'Queue · ${playback.queue.length}'
            : 'Queue',
        semanticLabel: 'Open queue',
        accentColor: paperColor,
        compact: compact,
        onTap: () {
          HapticFeedback.selectionClick();
          onOpenQueue();
        },
      ),
      _RailControlItem(
        key: const Key('now_playing_lyrics_button'),
        glyph: VinylPlayerGlyph.lyrics,
        label: 'Lyrics',
        semanticLabel: 'Open full lyrics',
        accentColor: paperColor,
        compact: compact,
        onTap: () {
          HapticFeedback.selectionClick();
          onOpenLyrics();
        },
      ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: items,
          ),
        ),
        SizedBox(height: compact ? 4 : 8),
        _HorizonVerticalVolumeAdjuster(
          key: const Key('horizon_vertical_volume_adjuster'),
          volume: playback.playerVolume,
          telemetry: audioTelemetry,
          paperColor: paperColor,
          compact: compact,
          onVolumeChanged: (nextVol) {
            unawaited(controller.setPlayerVolume(nextVol));
          },
          onHardwareVolumeChanged: (percent) {
            audioEngineCtrl.setHardwareVolume(percent);
          },
          onToggleMute: () {
            HapticFeedback.selectionClick();
            unawaited(controller.toggleMute());
          },
        ),
      ],
    );
  }
}

class _HorizonVerticalVolumeAdjuster extends StatefulWidget {
  const _HorizonVerticalVolumeAdjuster({
    required this.volume,
    required this.telemetry,
    required this.paperColor,
    required this.compact,
    required this.onVolumeChanged,
    required this.onHardwareVolumeChanged,
    required this.onToggleMute,
    super.key,
  });

  final double volume;
  final AudioEngineTelemetry telemetry;
  final Color paperColor;
  final bool compact;
  final ValueChanged<double> onVolumeChanged;
  final ValueChanged<int> onHardwareVolumeChanged;
  final VoidCallback onToggleMute;

  @override
  State<_HorizonVerticalVolumeAdjuster> createState() =>
      _HorizonVerticalVolumeAdjusterState();
}

class _HorizonVerticalVolumeAdjusterState
    extends State<_HorizonVerticalVolumeAdjuster> {
  static const Color _kEmerald = Color(0xFF4ADE80);

  double? _dragVolume;
  bool _wasAtUnity = true;
  bool _isDragging = false;
  Timer? _settleTimer;

  @override
  void didUpdateWidget(covariant _HorizonVerticalVolumeAdjuster oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_isDragging) {
      if (_dragVolume != null &&
          (widget.volume - _dragVolume!).abs() < 0.015) {
        _settleTimer?.cancel();
        _dragVolume = null;
      }
    }
  }

  @override
  void dispose() {
    _settleTimer?.cancel();
    super.dispose();
  }

  void _scheduleSettleClear() {
    _settleTimer?.cancel();
    _settleTimer = Timer(const Duration(milliseconds: 280), () {
      if (!mounted || _isDragging) return;
      if (_dragVolume != null) {
        setState(() {
          _dragVolume = null;
        });
      }
    });
  }

  static double _snapVolume(double raw) {
    final clamped = raw.clamp(0.0, 1.0);
    return (clamped * 100.0).round() / 100.0;
  }

  void _updateDrag(double localDy, double height) {
    if (height <= 4.0 || widget.telemetry.isFaderLockedFixed) return;
    // Bottom = 0%, top = 100% (app player volume, independent of device volume)
    final norm = (1.0 - (localDy / height)).clamp(0.0, 1.0);
    final snapped = _snapVolume(norm);
    final atUnity = (snapped - 1.0).abs() < 0.001;
    if (atUnity && !_wasAtUnity) HapticFeedback.selectionClick();
    _wasAtUnity = atUnity;
    if (_dragVolume == null || (snapped - _dragVolume!).abs() >= 0.005) {
      if ((snapped == 0.0 || snapped == 1.0) &&
          (_dragVolume == null || _dragVolume != snapped)) {
        HapticFeedback.selectionClick();
      }
      setState(() => _dragVolume = snapped);
      widget.onVolumeChanged(snapped);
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
    final activeVolume = isLockedFixed
        ? 1.0
        : (_dragVolume ?? widget.volume).clamp(0.0, 1.0);
    final volumePct = isLockedFixed ? 100 : (activeVolume * 100.0).round();
    final isMuted = !isLockedFixed && volumePct == 0;
    const isBoosted = false;
    final fillFrac = isLockedFixed ? 1.0 : activeVolume.clamp(0.0, 1.0);

    final accent = isLockedFixed
        ? _kEmerald
        : (isMuted ? SkiftPalette.coralRed : widget.paperColor);

    final label = isLockedFixed
        ? 'FIXED'
        : (isMuted ? 'MUTE' : '$volumePct%');

    final glyph = isLockedFixed
        ? VinylPlayerGlyph.bitPerfect
        : (isMuted
            ? VinylPlayerGlyph.volumeMute
            : (volumePct >= 65
                ? VinylPlayerGlyph.volume
                : VinylPlayerGlyph.volumeLow));

    final colWidth = widget.compact ? 22.0 : 25.0;
    final trackHeight = widget.compact ? 52.0 : 66.0;

    return Padding(
      padding: const EdgeInsets.only(right: 2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          SizedBox(
            width: colWidth,
            height: trackHeight,
            child: Semantics(
              slider: !isLockedFixed,
              label: isLockedFixed
                  ? 'Bit-perfect fixed 100% unity output locked'
                  : 'Vertical volume adjuster from 0 to 100 percent',
              value: label,
              child: GestureDetector(
                key: const Key('horizon_volume_fader'),
                behavior: HitTestBehavior.opaque,
                onVerticalDragStart: isLockedFixed
                    ? null
                    : (d) {
                        _isDragging = true;
                        _settleTimer?.cancel();
                        _updateDrag(d.localPosition.dy, trackHeight);
                      },
                onVerticalDragUpdate: isLockedFixed
                    ? null
                    : (d) => _updateDrag(d.localPosition.dy, trackHeight),
                onVerticalDragEnd: isLockedFixed
                    ? null
                    : (_) {
                        _isDragging = false;
                        _scheduleSettleClear();
                      },
                onVerticalDragCancel: isLockedFixed
                    ? null
                    : () {
                        _isDragging = false;
                        _scheduleSettleClear();
                      },
                onTapDown: isLockedFixed
                    ? null
                    : (d) {
                        _isDragging = false;
                        _updateDrag(d.localPosition.dy, trackHeight);
                        _scheduleSettleClear();
                      },
                child: CustomPaint(
                  size: Size(colWidth, trackHeight),
                  painter: _HorizonVerticalVolumePainter(
                    fillFraction: fillFrac,
                    showUnityTick: false,
                    accent: accent,
                    isBoosted: isBoosted,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 5.5),
          Flexible(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                GestureDetector(
                  key: const Key('horizon_volume_mute_button'),
                  behavior: HitTestBehavior.opaque,
                  onTap: isLockedFixed ? null : _handleMuteTap,
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 3),
                    child: VinylPlayerSvgIcon(
                      glyph,
                      size: widget.compact ? 12.5 : 13.5,
                      color: accent.withAlpha(isMuted || isLockedFixed ? 245 : 220),
                    ),
                  ),
                ),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: SkiftTheme.mono(
                    color: accent.withAlpha(
                      isMuted || isBoosted || isLockedFixed ? 245 : 210,
                    ),
                    size: widget.compact ? 8.2 : 8.8,
                    weight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _HorizonVerticalVolumePainter extends CustomPainter {
  const _HorizonVerticalVolumePainter({
    required this.fillFraction,
    required this.showUnityTick,
    required this.accent,
    required this.isBoosted,
  });

  final double fillFraction;
  final bool showUnityTick;
  final Color accent;
  final bool isBoosted;

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width * 0.5;
    const padV = 5.0;
    const topY = padV;
    final botY = size.height - padV;
    final trackH = math.max(1.0, botY - topY);
    final fillY = botY - trackH * fillFraction.clamp(0.0, 1.0);

    // Base track
    final trackPaint = Paint()
      ..color = Colors.white.withAlpha(38)
      ..strokeWidth = 3.2
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(Offset(cx, topY), Offset(cx, botY), trackPaint);

    // Unity (100%) center detent tick
    if (showUnityTick) {
      final midY = topY + trackH * 0.5;
      final tickPaint = Paint()
        ..color = Colors.white.withAlpha(110)
        ..strokeWidth = 1.2
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(Offset(cx - 5.5, midY), Offset(cx + 5.5, midY), tickPaint);
    }

    // Active fill
    if (fillFraction > 0.002) {
      final activePaint = Paint()
        ..color = accent
        ..strokeWidth = 3.2
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(Offset(cx, botY), Offset(cx, fillY), activePaint);
    }

    // Thumb dot
    final thumbR = isBoosted ? 5.2 : 4.6;
    canvas.drawCircle(
      Offset(cx, fillY),
      thumbR + 1.8,
      Paint()..color = accent.withAlpha(56),
    );
    canvas.drawCircle(
      Offset(cx, fillY),
      thumbR,
      Paint()..color = accent,
    );
    canvas.drawCircle(
      Offset(cx, fillY),
      thumbR * 0.42,
      Paint()..color = const Color(0xFF151619),
    );
  }

  @override
  bool shouldRepaint(covariant _HorizonVerticalVolumePainter oldDelegate) =>
      oldDelegate.fillFraction != fillFraction ||
      oldDelegate.showUnityTick != showUnityTick ||
      oldDelegate.accent != accent ||
      oldDelegate.isBoosted != isBoosted;
}

class _RailControlItem extends StatelessWidget {
  const _RailControlItem({
    required this.glyph,
    required this.label,
    required this.semanticLabel,
    required this.accentColor,
    required this.compact,
    required this.onTap,
    this.isPrimary = false,
    this.isLoading = false,
    this.active = false,
    super.key,
  });

  final VinylPlayerGlyph glyph;
  final String label;
  final String semanticLabel;
  final Color accentColor;
  final bool compact;
  final VoidCallback onTap;
  final bool isPrimary;
  final bool isLoading;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final isMinx = context.tokens.isMinxM3e;
    final fg = active ? accentColor : Colors.white.withAlpha(224);
    final iconSize = compact ? 13.5 : 15.0;
    final boxSize = compact ? 23.0 : 26.0;
    final boxRadius = isMinx
        ? BorderRadius.circular(
            isPrimary
                ? (active ? 8.0 : boxSize / 2)
                : (active ? 8.5 : boxSize / 2),
          )
        : BorderRadius.circular(boxSize / 2);

    final isHeart = glyph == VinylPlayerGlyph.heartFilled ||
        glyph == VinylPlayerGlyph.heartOutline;

    return RepaintBoundary(
      child: JiggTapRegion(
        child: MinxM3eSpringTap(
          semanticLabel: semanticLabel,
          pressedScale: 0.92,
          onTap: onTap,
          child: Padding(
            padding: EdgeInsets.only(
              top: compact ? 2 : 3.5,
              bottom: compact ? 2 : 3.5,
              right: 2,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.max,
              mainAxisAlignment: MainAxisAlignment.start,
              children: [
                AnimatedContainer(
                  duration: MinxM3ePlayerMotion.morph,
                  curve: MinxM3ePlayerMotion.expressiveSpring,
                  width: boxSize,
                  height: boxSize,
                  decoration: BoxDecoration(
                    borderRadius: boxRadius,
                    color: isPrimary
                        ? accentColor
                        : (active
                            ? accentColor.withAlpha(isMinx ? 40 : 28)
                            : Colors.white.withAlpha(isMinx ? 18 : 12)),
                    border: Border.all(
                      color: isPrimary
                          ? accentColor
                          : (active
                              ? accentColor.withAlpha(140)
                              : Colors.white.withAlpha(26)),
                      width: 0.85,
                    ),
                  ),
                  child: Center(
                    child: isLoading
                        ? SizedBox(
                            width: 11,
                            height: 11,
                            child: CircularProgressIndicator(
                              strokeWidth: 1.8,
                              color: isPrimary
                                  ? const Color(0xFF151619)
                                  : accentColor,
                            ),
                          )
                        : isHeart
                            ? SuperHeartJigg(
                                isLiked: active,
                                burstColor: accentColor,
                                burstRadius: 19,
                                child: VinylPlayerSvgIcon(
                                  glyph,
                                  size: iconSize,
                                  color:
                                      isPrimary ? const Color(0xFF151619) : fg,
                                  animateOnTap: false,
                                ),
                              )
                            : VinylPlayerSvgIcon(
                                glyph,
                                size: iconSize,
                                color:
                                    isPrimary ? const Color(0xFF151619) : fg,
                              ),
                  ),
                ),
                const SizedBox(width: 5.5),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.text.labelSmall?.copyWith(
                      color: active ? accentColor : Colors.white.withAlpha(212),
                      fontSize: compact ? 9.0 : 9.8,
                      fontWeight: (isPrimary || active)
                          ? FontWeight.w700
                          : FontWeight.w500,
                      letterSpacing: 0.05,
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

class _HorizonLandscapeControlsGrid extends StatelessWidget {
  const _HorizonLandscapeControlsGrid({
    required this.playback,
    required this.controller,
    required this.isFav,
    required this.paperColor,
    required this.onToggleFavorite,
    required this.onOpenQueue,
    required this.onOpenLyrics,
    this.compact = true,
    super.key,
  });

  final PlaybackState playback;
  final SkiftAudioController controller;
  final bool isFav;
  final Color paperColor;
  final VoidCallback onToggleFavorite;
  final VoidCallback onOpenQueue;
  final VoidCallback onOpenLyrics;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    const gold = Color(0xFFF0D48A);
    const rose = Color(0xFFF27396);
    final transportH = compact ? 44.0 : 52.0;
    final primarySize = compact ? 38.0 : 44.0;
    final secondarySize = compact ? 32.0 : 36.0;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Row 1: Structured Primary Transport Deck (Shuffle · Prev · Play/Pause · Next · Repeat)
        Container(
          height: transportH,
          padding: EdgeInsets.symmetric(horizontal: compact ? 6 : 10),
          decoration: BoxDecoration(
            color: Colors.white.withAlpha(8),
            borderRadius: BorderRadius.circular(compact ? 14 : 16),
            border: Border.all(
              color: paperColor.withAlpha(24),
              width: 0.85,
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _LandscapeTransportIconButton(
                key: const Key('now_playing_shuffle_button'),
                glyph: VinylPlayerGlyph.shuffle,
                semanticLabel: 'Shuffle',
                active: playback.isShuffled,
                accentColor: gold,
                size: secondarySize,
                iconSize: compact ? 14.5 : 16.5,
                onTap: controller.toggleShuffle,
              ),
              _LandscapeTransportIconButton(
                key: const Key('now_playing_prev_button'),
                glyph: VinylPlayerGlyph.skipPrevious,
                semanticLabel: 'Previous track',
                accentColor: paperColor,
                size: secondarySize,
                iconSize: compact ? 16.5 : 18.5,
                onTap: controller.skipPrevious,
              ),
              _LandscapeTransportIconButton(
                key: const Key('now_playing_play_pause'),
                glyph: playback.isPlaying
                    ? VinylPlayerGlyph.pause
                    : VinylPlayerGlyph.play,
                semanticLabel: playback.isPlaying ? 'Pause' : 'Play',
                isPrimary: true,
                isLoading: playback.isBuffering,
                active: playback.isPlaying,
                accentColor: paperColor,
                size: primarySize,
                iconSize: compact ? 17.5 : 20.0,
                onTap: controller.togglePlayPause,
              ),
              _LandscapeTransportIconButton(
                key: const Key('now_playing_next_button'),
                glyph: VinylPlayerGlyph.skipNext,
                semanticLabel: 'Next track',
                accentColor: paperColor,
                size: secondarySize,
                iconSize: compact ? 16.5 : 18.5,
                onTap: controller.skipNext,
              ),
              _LandscapeTransportIconButton(
                key: const Key('now_playing_repeat_button'),
                glyph: playback.repeatMode == PlaybackRepeatMode.one
                    ? VinylPlayerGlyph.repeatOne
                    : VinylPlayerGlyph.repeat,
                semanticLabel: 'Repeat',
                active: playback.repeatMode != PlaybackRepeatMode.off,
                accentColor: gold,
                size: secondarySize,
                iconSize: compact ? 14.5 : 16.5,
                onTap: controller.cycleRepeatMode,
              ),
            ],
          ),
        ),
        SizedBox(height: compact ? 6 : 10),
        // Row 2: Balanced 3-Column Utility Action Pills (Like · Queue · Lyrics)
        Row(
          children: [
            Expanded(
              child: _LandscapeActionPill(
                key: const Key('now_playing_heart_button'),
                glyph: isFav
                    ? VinylPlayerGlyph.heartFilled
                    : VinylPlayerGlyph.heartOutline,
                label: isFav ? 'Liked' : 'Like',
                semanticLabel: 'Favorite',
                active: isFav,
                accentColor: rose,
                paperColor: paperColor,
                compact: compact,
                onTap: onToggleFavorite,
              ),
            ),
            SizedBox(width: compact ? 6 : 8),
            Expanded(
              child: _LandscapeActionPill(
                key: const Key('now_playing_queue_button'),
                glyph: VinylPlayerGlyph.queue,
                label: 'Queue',
                semanticLabel: 'Queue',
                accentColor: paperColor,
                paperColor: paperColor,
                compact: compact,
                onTap: onOpenQueue,
              ),
            ),
            SizedBox(width: compact ? 6 : 8),
            Expanded(
              child: _LandscapeActionPill(
                key: const Key('now_playing_lyrics_button'),
                glyph: VinylPlayerGlyph.lyrics,
                label: 'Lyrics',
                semanticLabel: 'Lyrics',
                accentColor: paperColor,
                paperColor: paperColor,
                compact: compact,
                onTap: onOpenLyrics,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _LandscapeTransportIconButton extends StatelessWidget {
  const _LandscapeTransportIconButton({
    required this.glyph,
    required this.semanticLabel,
    required this.accentColor,
    required this.size,
    required this.iconSize,
    required this.onTap,
    this.isPrimary = false,
    this.isLoading = false,
    this.active = false,
    super.key,
  });

  final VinylPlayerGlyph glyph;
  final String semanticLabel;
  final Color accentColor;
  final double size;
  final double iconSize;
  final VoidCallback onTap;
  final bool isPrimary;
  final bool isLoading;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final isMinx = context.tokens.isMinxM3e;
    if (isMinx && isPrimary) {
      return MinxM3eExpressivePlayButton(
        isPlaying: active,
        isBuffering: isLoading,
        width: size + 16,
        height: size,
        iconSize: iconSize + 3,
        fillColor: accentColor,
        iconColor: const Color(0xFF151619),
        forceDark: true,
        elevationShadow: false,
        onTap: onTap,
      );
    }

    final fg = active ? accentColor : Colors.white.withAlpha(226);
    final isSkip = glyph == VinylPlayerGlyph.skipPrevious ||
        glyph == VinylPlayerGlyph.skipNext;

    return RepaintBoundary(
      child: MinxM3eSpringTap(
        semanticLabel: semanticLabel,
        pressedScale: 0.90,
        onTap: onTap,
        child: AnimatedContainer(
          duration: MinxM3ePlayerMotion.morph,
          curve: MinxM3ePlayerMotion.emphasizedDecelerate,
          width: isPrimary
              ? size + 16
              : (isMinx && isSkip ? size + 8 : size),
          height: size,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(
              isPrimary
                  ? 999
                  : (isMinx && active ? size * 0.34 : size / 2),
            ),
            color: isPrimary
                ? accentColor
                : (active
                    ? accentColor.withAlpha(isMinx ? 40 : 28)
                    : Colors.white.withAlpha(isMinx && isSkip ? 20 : 10)),
            border: Border.all(
              color: isPrimary
                  ? accentColor
                  : (active
                      ? accentColor.withAlpha(135)
                      : Colors.white.withAlpha(24)),
              width: 0.85,
            ),
          ),
          child: Center(
            child: isLoading
                ? SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.0,
                      color: isPrimary
                          ? const Color(0xFF151619)
                          : accentColor,
                    ),
                  )
                : VinylPlayerSvgIcon(
                    glyph,
                    size: iconSize,
                    color: isPrimary ? const Color(0xFF151619) : fg,
                  ),
          ),
        ),
      ),
    );
  }
}

class _LandscapeActionPill extends StatelessWidget {
  const _LandscapeActionPill({
    required this.glyph,
    required this.label,
    required this.semanticLabel,
    required this.accentColor,
    required this.paperColor,
    required this.compact,
    required this.onTap,
    this.active = false,
    super.key,
  });

  final VinylPlayerGlyph glyph;
  final String label;
  final String semanticLabel;
  final Color accentColor;
  final Color paperColor;
  final bool compact;
  final VoidCallback onTap;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final isMinx = context.tokens.isMinxM3e;
    final fg = active ? accentColor : Colors.white.withAlpha(220);

    final isHeart = glyph == VinylPlayerGlyph.heartFilled ||
        glyph == VinylPlayerGlyph.heartOutline;

    return RepaintBoundary(
      child: JiggTapRegion(
        child: MinxM3eSpringTap(
          semanticLabel: semanticLabel,
          pressedScale: 0.94,
          onTap: onTap,
          child: AnimatedContainer(
            duration: MinxM3ePlayerMotion.fast,
            curve: MinxM3ePlayerMotion.emphasizedDecelerate,
            height: compact ? 32 : 38,
            padding: EdgeInsets.symmetric(horizontal: compact ? 9 : 11),
            decoration: BoxDecoration(
              color: active
                  ? accentColor.withAlpha(isMinx ? 38 : 26)
                  : Colors.white.withAlpha(isMinx ? 16 : 10),
              borderRadius: BorderRadius.circular(
                isMinx ? (active ? 999 : 14) : (compact ? 10 : 12),
              ),
              border: Border.all(
                color: active
                    ? accentColor.withAlpha(135)
                    : paperColor.withAlpha(24),
                width: 0.85,
              ),
            ),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (isHeart)
                    SuperHeartJigg(
                      isLiked: active,
                      burstColor: accentColor,
                      burstRadius: 19,
                      child: VinylPlayerSvgIcon(
                        glyph,
                        size: compact ? 13.5 : 15.0,
                        color: fg,
                        animateOnTap: false,
                      ),
                    )
                  else
                    VinylPlayerSvgIcon(
                      glyph,
                      size: compact ? 13.5 : 15.0,
                      color: fg,
                    ),
                  const SizedBox(width: 5.5),
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.text.labelSmall?.copyWith(
                      color: fg,
                      fontSize: compact ? 9.5 : 10.5,
                      fontWeight: active ? FontWeight.w700 : FontWeight.w600,
                      letterSpacing: 0.1,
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

// =============================================================================
// Lower Obsidian Deck: Editorial Statement, 6 Feature Icons & Cream Pill Bar
// =============================================================================

/// Iconic interlocking dual-soundwave Apple Lossless emblem (`28×16`).
const String _kAppleLosslessWaveSvg = '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 28 16" fill="none">
  <path d="M1.5 8C3.2 8 3.9 2.6 5.9 2.6C7.9 2.6 8.5 13.4 10.6 13.4C12.7 13.4 13.2 2.2 15.2 2.2C17.2 2.2 17.8 13.4 19.9 13.4C22.0 13.4 22.6 5.2 24.4 5.2C25.5 5.2 26.0 8 26.7 8" stroke="#FFFFFF" stroke-width="1.65" stroke-linecap="round" stroke-linejoin="round"/>
  <path d="M1.5 8C3.2 8 3.9 13.4 5.9 13.4C7.9 13.4 8.5 2.6 10.6 2.6C12.7 2.6 13.2 13.8 15.2 13.8C17.2 13.8 17.8 2.6 19.9 2.6C22.0 2.6 22.6 10.8 24.4 10.8C25.5 10.8 26.0 8 26.7 8" stroke="#FFFFFF" stroke-opacity="0.52" stroke-width="1.45" stroke-linecap="round" stroke-linejoin="round"/>
</svg>
''';

class _HorizonEditorialStatement extends StatelessWidget {
  const _HorizonEditorialStatement({
    required this.leftSpecText,
    required this.outputPathText,
    required this.connectedDeviceName,
    required this.isExternalDeviceActive,
    required this.audioTelemetry,
    required this.fx,
    required this.isPlaying,
    required this.isLive,
    required this.isLossless,
    required this.reduceMotion,
    required this.waveAnimation,
    required this.compact,
    required this.paperColor,
    required this.onTapTelemetry,
    required this.onTapConnectDevice,
    this.accentColor,
    super.key,
  });

  final String leftSpecText;
  final String outputPathText;
  final String connectedDeviceName;
  final bool isExternalDeviceActive;
  final AudioEngineTelemetry audioTelemetry;
  final AudioFxState fx;
  final bool isPlaying;
  final bool isLive;
  final bool isLossless;
  final bool reduceMotion;
  final Animation<double> waveAnimation;
  final bool compact;
  final Color paperColor;
  final Color? accentColor;
  final VoidCallback onTapTelemetry;
  final VoidCallback onTapConnectDevice;

  @override
  Widget build(BuildContext context) {
    final emerald = accentColor ?? const Color(0xFF4ADE80);
    const gold = Color(0xFFF0D48A);
    final bitPerfectOn = audioTelemetry.bitPerfectEnabled;
    final bitPerfectActive = audioTelemetry.isBitPerfectActive;
    final usbDirectOn = audioTelemetry.isDirectOutput;
    final fxCustom = !fx.masterBypass && fx.activeMacro != VibeMacro.original;

    final String topWord;
    final String bottomWord;
    final Color barAccent;
    final String routePillLabel;

    if (bitPerfectOn) {
      topWord = 'Bit-Perfect';
      bottomWord = bitPerfectActive ? 'Direct PCM' : 'Pure Audio';
      barAccent = emerald;
      routePillLabel = bitPerfectActive ? '1:1 PCM DIRECT' : 'DSP BYPASSED';
    } else if (fxCustom) {
      topWord = 'Sound Lab';
      bottomWord = fx.activeMacro.label;
      barAccent = gold;
      routePillLabel = usbDirectOn ? 'USB DIRECT | FX' : 'SOUND LAB';
    } else {
      topWord = isLive ? 'Live' : 'Now';
      bottomWord = isPlaying ? 'Playing' : 'Paused';
      barAccent = accentColor ?? paperColor;
      routePillLabel = usbDirectOn ? 'USB DIRECT' : 'SIGNAL PATH';
    }

    final Widget statusBadge;
    if (bitPerfectOn) {
      // Borderless Bit-Perfect icon matching the full size of the previous boxed badge
      statusBadge = VinylPlayerSvgIcon(
        VinylPlayerGlyph.bitPerfect,
        key: const Key('horizon_bit_perfect_status_icon'),
        size: compact ? 17.5 : 20.0,
        color: emerald,
        glowColor: emerald,
        glowBlur: 5,
      );
    } else if (fxCustom) {
      statusBadge = Container(
        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
        decoration: BoxDecoration(
          color: gold.withAlpha(32),
          borderRadius: BorderRadius.circular(5),
        ),
        child: Text(
          'DSP',
          style: SkiftTheme.mono(
            color: gold,
            size: compact ? 7.4 : 8.0,
            weight: FontWeight.w800,
          ),
        ),
      );
    } else {
      // Smooth continuous-looping playing wave animation (replacing "LIVE" text)
      statusBadge = _SmoothLoopingPlayWave(
        key: const Key('horizon_playing_loop_anim'),
        isPlaying: isPlaying && !reduceMotion,
        color: isLive
            ? const Color(0xFFF27396)
            : (accentColor ?? paperColor),
        compact: compact,
      );
    }

    final losslessColor = bitPerfectOn
        ? emerald
        : (isLossless ? paperColor.withAlpha(232) : paperColor.withAlpha(204));

    return Semantics(
      button: true,
      label: '$topWord $bottomWord, $leftSpecText. Tap to inspect signal path',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTapTelemetry,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                // Left live audio telemetry console (signal pill + Apple Lossless + spec + route)
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // Live signal path interactive micro-capsule with animated EQ bars
                      Container(
                        padding: EdgeInsets.symmetric(
                          horizontal: compact ? 7 : 8,
                          vertical: compact ? 3 : 3.5,
                        ),
                        decoration: BoxDecoration(
                          color: (bitPerfectOn || fxCustom)
                              ? barAccent.withAlpha(24)
                              : Colors.white.withAlpha(12),
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                            color: (bitPerfectOn || fxCustom)
                                ? barAccent.withAlpha(110)
                                : paperColor.withAlpha(34),
                            width: 0.75,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            _MiniLiveSignalBars(
                              animation: waveAnimation,
                              isPlaying: isPlaying && !reduceMotion,
                              color: barAccent,
                            ),
                            const SizedBox(width: 6),
                            Flexible(
                              child: Text(
                                routePillLabel,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: SkiftTheme.mono(
                                  color: (bitPerfectOn || fxCustom)
                                      ? barAccent
                                      : paperColor.withAlpha(218),
                                  size: compact ? 7.6 : 8.1,
                                  weight: FontWeight.w800,
                                ),
                              ),
                            ),
                            const SizedBox(width: 2),
                            Icon(
                              Icons.chevron_right_rounded,
                              size: compact ? 11 : 12,
                              color: (bitPerfectOn || fxCustom)
                                  ? barAccent.withAlpha(200)
                                  : paperColor.withAlpha(135),
                            ),
                          ],
                        ),
                      ),
                      if (leftSpecText.isNotEmpty) ...[
                        SizedBox(height: compact ? 5 : 6),
                        Row(
                          children: [
                            if (isLossless && !isLive) ...[
                              SvgPicture.string(
                                _kAppleLosslessWaveSvg,
                                key: const Key('horizon_lossless_logo'),
                                width: compact ? 16 : 18,
                                height: compact ? 9.5 : 10.5,
                                colorFilter: ColorFilter.mode(
                                  losslessColor,
                                  BlendMode.srcIn,
                                ),
                              ),
                              const SizedBox(width: 5),
                            ],
                            Expanded(
                              child: Text(
                                leftSpecText,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: SkiftTheme.mono(
                                  color: bitPerfectOn
                                      ? emerald.withAlpha(232)
                                      : paperColor.withAlpha(204),
                                  size: compact ? 8.3 : 9.0,
                                  weight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                      const SizedBox(height: 3),
                      Builder(
                        builder: (context) {
                          final themeTokens = context.tokens;
                          final deviceAccent = themeTokens.isMinimal
                              ? themeTokens.resolvedMinimalAudioOutputColor(
                                  Brightness.dark,
                                )
                              : themeTokens.accent;
                          final deviceColor = isExternalDeviceActive
                              ? deviceAccent
                              : Colors.white.withAlpha(165);
                          return GestureDetector(
                            key: const Key('horizon_connected_device_indicator'),
                            behavior: HitTestBehavior.opaque,
                            onTap: onTapConnectDevice,
                            child: Padding(
                              padding:
                                  const EdgeInsets.symmetric(vertical: 1.5),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  TyfsIcon(
                                    TyfsIconGlyph.cast,
                                    size: compact ? 14.0 : 15.5,
                                    color: deviceColor,
                                  ),
                                  const SizedBox(width: 5),
                                  Flexible(
                                    child: Text(
                                      connectedDeviceName,
                                      key: const Key(
                                        'horizon_connected_device_name',
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: context.text.bodySmall?.copyWith(
                                        color: deviceColor,
                                        fontSize: compact ? 10.2 : 11.2,
                                        fontWeight: isExternalDeviceActive
                                            ? FontWeight.w700
                                            : FontWeight.w500,
                                        height: 1.15,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                // Right sculpted split-weight editorial status display
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        statusBadge,
                        const SizedBox(width: 6),
                        Text(
                          topWord,
                          style: context.text.titleMedium?.copyWith(
                            color: paperColor.withAlpha(204),
                            fontSize: compact ? 15.5 : 18.0,
                            fontWeight: FontWeight.w500,
                            height: 1.05,
                            letterSpacing: -0.25,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 1),
                    AnimatedSwitcher(
                      duration: reduceMotion
                          ? Duration.zero
                          : const Duration(milliseconds: 220),
                      switchInCurve: Curves.easeOutCubic,
                      switchOutCurve: Curves.easeInCubic,
                      transitionBuilder: (child, anim) {
                        return FadeTransition(
                          opacity: anim,
                          child: SlideTransition(
                            position: Tween<Offset>(
                              begin: const Offset(0, 0.16),
                              end: Offset.zero,
                            ).animate(anim),
                            child: child,
                          ),
                        );
                      },
                      child: Text(
                        bottomWord,
                        key: ValueKey<String>(bottomWord),
                        style: context.text.headlineSmall?.copyWith(
                          color: Colors.white,
                          fontSize: compact ? 20.5 : 25.0,
                          fontWeight: FontWeight.w800,
                          height: 1.04,
                          letterSpacing: -0.7,
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    // Two-tone signature accent rule
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: compact ? 28 : 38,
                          height: 1.2,
                          color: Colors.white.withAlpha(32),
                        ),
                        const SizedBox(width: 4),
                        AnimatedContainer(
                          duration: const Duration(milliseconds: 220),
                          width: (bitPerfectOn || fxCustom) ? 30 : 20,
                          height: 2.4,
                          decoration: BoxDecoration(
                            color: barAccent,
                            borderRadius: BorderRadius.circular(99),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ],
            ),
            SizedBox(height: compact ? 8 : 10),
            // Subtle architectural hairline separating status console from dock
            Container(
              height: 0.7,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    Colors.white.withAlpha(0),
                    paperColor.withAlpha(32),
                    paperColor.withAlpha(32),
                    Colors.white.withAlpha(0),
                  ],
                  stops: const [0.0, 0.14, 0.86, 1.0],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Seamless, integer-harmonic continuous-looping playing waveform animation
/// (zero jump at cycle wrap) that gently settles to a calm line when paused.
class _SmoothLoopingPlayWave extends StatefulWidget {
  const _SmoothLoopingPlayWave({
    required this.isPlaying,
    required this.color,
    required this.compact,
    super.key,
  });

  final bool isPlaying;
  final Color color;
  final bool compact;

  @override
  State<_SmoothLoopingPlayWave> createState() => _SmoothLoopingPlayWaveState();
}

class _SmoothLoopingPlayWaveState extends State<_SmoothLoopingPlayWave>
    with TickerProviderStateMixin {
  late final AnimationController _loopCtrl;
  late final AnimationController _ampCtrl;
  late final Listenable _repaint;

  @override
  void initState() {
    super.initState();
    _loopCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1150),
    );
    _ampCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 260),
      value: widget.isPlaying ? 1.0 : 0.0,
    );
    _repaint = Listenable.merge([_loopCtrl, _ampCtrl]);
    _sync();
  }

  void _sync() {
    if (widget.isPlaying) {
      if (!_loopCtrl.isAnimating) {
        _loopCtrl.repeat();
      }
      _ampCtrl.animateTo(1.0, curve: Curves.easeOutCubic);
    } else {
      if (_loopCtrl.isAnimating) {
        _loopCtrl.stop(canceled: false);
      }
      _ampCtrl.animateTo(0.0, curve: Curves.easeOutCubic);
    }
  }

  @override
  void didUpdateWidget(covariant _SmoothLoopingPlayWave oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isPlaying != widget.isPlaying) {
      _sync();
    }
  }

  @override
  void dispose() {
    _loopCtrl.dispose();
    _ampCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final w = widget.compact ? 22.0 : 26.0;
    final h = widget.compact ? 14.0 : 16.0;
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: widget.compact ? 4.5 : 5.5,
        vertical: 2.0,
      ),
      decoration: BoxDecoration(
        color: widget.color.withAlpha(20),
        borderRadius: BorderRadius.circular(6),
      ),
      child: CustomPaint(
        size: Size(w, h),
        painter: _SmoothLoopingPlayWavePainter(
          loopAnimation: _loopCtrl,
          amplitudeAnimation: _ampCtrl,
          repaint: _repaint,
          color: widget.color,
        ),
      ),
    );
  }
}

class _SmoothLoopingPlayWavePainter extends CustomPainter {
  _SmoothLoopingPlayWavePainter({
    required this.loopAnimation,
    required this.amplitudeAnimation,
    required Listenable repaint,
    required this.color,
  }) : super(repaint: repaint);

  final Animation<double> loopAnimation;
  final Animation<double> amplitudeAnimation;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final cy = size.height / 2;
    final amp = amplitudeAnimation.value;
    final phase = loopAnimation.value * math.pi * 2.0;

    // 5 smooth cosine-interpolated rounded acoustic bars with integer-harmonic
    // phase offsets so the loop wraps with 100% continuity.
    const barCount = 5;
    const barW = 2.0;
    final gap = (size.width - barCount * barW) / (barCount - 1);
    final paint = Paint()
      ..color = color.withAlpha((155 + 95 * amp).round())
      ..style = PaintingStyle.fill;

    for (var i = 0; i < barCount; i++) {
      final centerBias = 1.0 - ((i - 2).abs() / 2.6);
      final wave1 = math.sin(phase - i * 1.15);
      final wave2 = math.sin(phase * 2.0 + i * 0.9) * 0.35;
      final norm = ((wave1 + wave2) / 1.35 * 0.5 + 0.5).clamp(0.0, 1.0);
      final minH = 2.4 + centerBias * 1.4;
      final maxH = size.height * (0.48 + 0.44 * centerBias);
      final barH = minH + (maxH - minH) * norm * amp;
      final x = i * (barW + gap);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: Offset(x + barW / 2, cy),
            width: barW,
            height: barH,
          ),
          const Radius.circular(99),
        ),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _SmoothLoopingPlayWavePainter oldDelegate) =>
      oldDelegate.color != color;
}

class _MiniLiveSignalBars extends StatelessWidget {
  const _MiniLiveSignalBars({
    required this.animation,
    required this.isPlaying,
    required this.color,
  });

  final Animation<double> animation;
  final bool isPlaying;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 13,
      height: 10,
      child: AnimatedBuilder(
        animation: animation,
        builder: (context, _) {
          final phase = animation.value * math.pi * 2.0;
          return Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: List<Widget>.generate(4, (i) {
              final h = isPlaying
                  ? (3.0 +
                      6.5 *
                          ((math.sin(phase * (2.0 + i * 0.7) + i * 1.4) + 1.0) *
                              0.5))
                  : (i.isEven ? 3.5 : 5.5);
              return Container(
                width: 2.0,
                height: h,
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: BorderRadius.circular(99),
                ),
              );
            }),
          );
        },
      ),
    );
  }
}

class _HorizonFeatureDock extends StatelessWidget {
  const _HorizonFeatureDock({
    required this.fxActive,
    required this.hiResOrLossless,
    required this.compact,
    required this.paperColor,
    required this.onOpenFx,
    required this.onOpenQuality,
    required this.onOpenMore,
    super.key,
  });

  final bool fxActive;
  final bool hiResOrLossless;
  final bool compact;
  final Color paperColor;
  final VoidCallback onOpenFx;
  final VoidCallback onOpenQuality;
  final VoidCallback onOpenMore;

  @override
  Widget build(BuildContext context) {
    const gold = Color(0xFFF0D48A);

    return Row(
      children: [
        Expanded(
          child: _DockFeatureButton(
            key: const Key('horizon_fx_button'),
            glyph: VinylPlayerGlyph.soundFx,
            label: 'FX LAB',
            semanticLabel: 'Open Sound FX Lab',
            active: fxActive,
            accentColor: gold,
            paperColor: paperColor,
            compact: compact,
            onTap: onOpenFx,
          ),
        ),
        Expanded(
          child: _DockFeatureButton(
            key: const Key('horizon_quality_button'),
            glyph: VinylPlayerGlyph.streams,
            label: 'QUALITY',
            semanticLabel: 'Open Stream Quality Picker',
            active: hiResOrLossless,
            accentColor: gold,
            paperColor: paperColor,
            compact: compact,
            onTap: onOpenQuality,
          ),
        ),
        Expanded(
          child: _DockFeatureButton(
            key: const Key('horizon_more_button'),
            iconOverride: Icons.settings_rounded,
            label: 'MORE',
            semanticLabel: 'More player options',
            active: false,
            accentColor: paperColor,
            paperColor: paperColor,
            compact: compact,
            onTap: onOpenMore,
          ),
        ),
      ],
    );
  }
}

class _DockFeatureButton extends StatelessWidget {
  const _DockFeatureButton({
    required this.label,
    required this.semanticLabel,
    required this.active,
    required this.accentColor,
    required this.paperColor,
    required this.compact,
    required this.onTap,
    this.glyph,
    this.iconOverride,
    super.key,
  });

  final VinylPlayerGlyph? glyph;
  final IconData? iconOverride;
  final String label;
  final String semanticLabel;
  final bool active;
  final Color accentColor;
  final Color paperColor;
  final bool compact;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isMinx = context.tokens.isMinxM3e;
    final fg = active ? accentColor : paperColor.withAlpha(232);
    final iconSize = compact ? 20.0 : 23.0;

    return RepaintBoundary(
      child: MinxM3eSpringTap(
        semanticLabel: semanticLabel,
        pressedScale: 0.90,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 2),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AnimatedContainer(
                duration: MinxM3ePlayerMotion.fast,
                curve: MinxM3ePlayerMotion.emphasizedDecelerate,
                width: compact ? 36 : 42,
                height: compact ? 34 : 38,
                decoration: isMinx
                    ? BoxDecoration(
                        color: active
                            ? accentColor.withAlpha(36)
                            : Colors.white.withAlpha(14),
                        borderRadius: BorderRadius.circular(active ? 999 : 14),
                        border: Border.all(
                          color: active
                              ? accentColor.withAlpha(118)
                              : Colors.white.withAlpha(22),
                          width: 0.75,
                        ),
                      )
                    : null,
                child: Center(
                  child: iconOverride != null
                      ? Icon(iconOverride, size: iconSize, color: fg)
                      : VinylPlayerSvgIcon(
                          glyph!,
                          size: iconSize,
                          color: fg,
                          glowColor: active ? accentColor : null,
                          glowBlur: active ? 6 : 0,
                        ),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: SkiftTheme.mono(
                  color: active ? accentColor : Colors.white.withAlpha(150),
                  size: compact ? 7.2 : 7.8,
                  weight: active ? FontWeight.w800 : FontWeight.w600,
                ),
              ),
              const SizedBox(height: 3),
              AnimatedContainer(
                duration: MinxM3ePlayerMotion.fast,
                width: active ? 14 : 0,
                height: 2,
                decoration: BoxDecoration(
                  color: accentColor,
                  borderRadius: BorderRadius.circular(99),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HorizonBottomScrubberPill extends StatefulWidget {
  const _HorizonBottomScrubberPill({
    required this.track,
    required this.upcomingTrack,
    required this.playback,
    required this.controller,
    required this.paperColor,
    required this.obsidianColor,
    required this.compact,
    required this.formatClock,
    required this.onOpenQueue,
    this.accentColor,
    super.key,
  });

  final MediaTrack track;
  final MediaTrack? upcomingTrack;
  final PlaybackState playback;
  final SkiftAudioController controller;
  final Color paperColor;
  final Color? accentColor;
  final Color obsidianColor;
  final bool compact;
  final String Function(Duration) formatClock;
  final VoidCallback onOpenQueue;

  @override
  State<_HorizonBottomScrubberPill> createState() =>
      _HorizonBottomScrubberPillState();
}

class _HorizonBottomScrubberPillState
    extends State<_HorizonBottomScrubberPill> {
  double? _dragFraction;

  @override
  Widget build(BuildContext context) {
    final cardH = widget.compact ? 48.0 : 54.0;
    final artSize = widget.compact ? 30.0 : 34.0;
    final totalMs = widget.playback.duration.inMilliseconds;
    final canSeek = !widget.track.isLive && totalMs > 0;
    final displayTrack = widget.upcomingTrack ?? widget.track;
    final queueCount = widget.playback.queue.length;
    final nextSlot = queueCount > 1
        ? ((widget.playback.queueIndex + 2) <= queueCount
            ? widget.playback.queueIndex + 2
            : 1)
        : 1;

    return ValueListenableBuilder<Duration>(
      valueListenable: PlayerVisibility.positionOf(
        context,
        widget.controller.positionListenable,
      ),
      builder: (context, livePos, _) {
        final liveProgress =
            canSeek ? (livePos.inMilliseconds / totalMs).clamp(0.0, 1.0) : 0.0;
        final shownProgress = _dragFraction ?? liveProgress;
        final shownPos = _dragFraction != null && canSeek
            ? Duration(milliseconds: (totalMs * _dragFraction!).round())
            : livePos;
        final isScrubbing = _dragFraction != null && canSeek;

        final String eyebrowText;
        final String primaryTitle;
        if (isScrubbing) {
          eyebrowText =
              'SEEK · ${widget.formatClock(shownPos)} / ${widget.formatClock(widget.playback.duration)}';
          primaryTitle = context.musicTitle(widget.track.title);
        } else if (widget.upcomingTrack != null) {
          eyebrowText = queueCount > 1
              ? 'UP NEXT · $nextSlot / $queueCount'
              : 'UP NEXT';
          primaryTitle = widget.upcomingTrack!.artist.isNotEmpty
              ? '${context.musicTitle(widget.upcomingTrack!.title)} · ${context.musicArtist(widget.upcomingTrack!.artist)}'
              : context.musicTitle(widget.upcomingTrack!.title);
        } else if (widget.track.isLive) {
          eyebrowText = 'LIVE BROADCAST';
          primaryTitle = context.musicTitle(widget.track.title);
        } else {
          eyebrowText =
              queueCount > 0 ? 'QUEUE · $queueCount TRACKS' : 'QUEUE';
          primaryTitle = context.musicTitle(widget.track.title);
        }

        return LayoutBuilder(
          builder: (context, constraints) {
            final cardW = math.max(1.0, constraints.maxWidth);
            final scrubWidth = math.max(1.0, cardW - 76.0);

            void updateDrag(double localDx) {
              if (!canSeek) return;
              setState(() {
                _dragFraction = (localDx / scrubWidth).clamp(0.0, 1.0);
              });
            }

            void commitDrag() {
              final f = _dragFraction;
              if (f != null && canSeek) {
                unawaited(
                  widget.controller.seek(
                    Duration(milliseconds: (totalMs * f).round()),
                  ),
                );
              }
              setState(() => _dragFraction = null);
            }

            final barTint = widget.accentColor ?? widget.paperColor;
            return Container(
              height: cardH,
              decoration: BoxDecoration(
                color: widget.accentColor != null
                    ? widget.accentColor!.withAlpha(14)
                    : Colors.white.withAlpha(11),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: barTint.withAlpha(isScrubbing ? 115 : 54),
                  width: 0.9,
                ),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(15.2),
                child: Stack(
                  children: [
                    // Subtle live playback progress hairline along bottom edge
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      height: 2.5,
                      child: Stack(
                        alignment: Alignment.centerLeft,
                        children: [
                          ColoredBox(
                            color: Colors.white.withAlpha(14),
                            child: const SizedBox.expand(),
                          ),
                          FractionallySizedBox(
                            widthFactor: shownProgress.clamp(0.0, 1.0),
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                color: barTint.withAlpha(
                                  isScrubbing ? 245 : 210,
                                ),
                                boxShadow: widget.accentColor != null
                                    ? [
                                        BoxShadow(
                                          color: barTint.withAlpha(120),
                                          blurRadius: 6,
                                        ),
                                      ]
                                    : null,
                              ),
                              child: const SizedBox.expand(),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Row(
                      children: [
                        // Tappable & scrubbable Up Next track preview
                        Expanded(
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () {
                              HapticFeedback.selectionClick();
                              widget.onOpenQueue();
                            },
                            onHorizontalDragStart: canSeek
                                ? (d) {
                                    HapticFeedback.selectionClick();
                                    updateDrag(d.localPosition.dx);
                                  }
                                : null,
                            onHorizontalDragUpdate: canSeek
                                ? (d) => updateDrag(d.localPosition.dx)
                                : null,
                            onHorizontalDragEnd:
                                canSeek ? (_) => commitDrag() : null,
                            onHorizontalDragCancel: canSeek
                                ? () => setState(() => _dragFraction = null)
                                : null,
                            child: Padding(
                              padding: const EdgeInsets.fromLTRB(10, 6, 8, 8),
                              child: Row(
                                children: [
                                  // Miniature stacked album sleeve for Up Next
                                  SizedBox(
                                    width: artSize + 3,
                                    height: artSize,
                                    child: Stack(
                                      clipBehavior: Clip.none,
                                      alignment: Alignment.centerLeft,
                                      children: [
                                        if (widget.upcomingTrack != null)
                                          Positioned(
                                            left: 3,
                                            top: 2.5,
                                            bottom: 2.5,
                                            width: artSize - 3,
                                            child: Container(
                                              decoration: BoxDecoration(
                                                color: widget.paperColor
                                                    .withAlpha(34),
                                                borderRadius:
                                                    BorderRadius.circular(7),
                                              ),
                                            ),
                                          ),
                                        Container(
                                          width: artSize,
                                          height: artSize,
                                          decoration: BoxDecoration(
                                            borderRadius:
                                                BorderRadius.circular(8),
                                            border: Border.all(
                                              color: widget.paperColor
                                                  .withAlpha(52),
                                              width: 0.75,
                                            ),
                                          ),
                                          child: ClipRRect(
                                            borderRadius:
                                                BorderRadius.circular(7.2),
                                            child: TrackArtwork(
                                              imageUrl: displayTrack.artworkUrl,
                                              localPath:
                                                  displayTrack.localCoverPath,
                                              seed: displayTrack.accentSeed,
                                              size: artSize,
                                              radius: 7,
                                              isLive: displayTrack.isLive,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Flexible(
                                              child: Text(
                                                eyebrowText,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: SkiftTheme.mono(
                                                  color: isScrubbing
                                                      ? widget.paperColor
                                                      : widget.paperColor
                                                          .withAlpha(142),
                                                  size: widget.compact
                                                      ? 7.8
                                                      : 8.3,
                                                  weight: FontWeight.w700,
                                                ),
                                              ),
                                            ),
                                            if (!widget.track.isLive &&
                                                !isScrubbing) ...[
                                              const SizedBox(width: 6),
                                              Text(
                                                widget.formatClock(livePos),
                                                style: SkiftTheme.mono(
                                                  color: Colors.white
                                                      .withAlpha(102),
                                                  size: 8.0,
                                                  weight: FontWeight.w600,
                                                ),
                                              ),
                                            ],
                                          ],
                                        ),
                                        const SizedBox(height: 1.5),
                                        Text(
                                          primaryTitle,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style:
                                              context.text.labelLarge?.copyWith(
                                            color: widget.paperColor
                                                .withAlpha(238),
                                            fontSize:
                                                widget.compact ? 11.4 : 12.2,
                                            fontWeight: FontWeight.w600,
                                            letterSpacing: -0.1,
                                            height: 1.15,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        // Single crisp right-side squircle action (skip next or open queue)
                        Padding(
                          padding: const EdgeInsets.only(right: 8, bottom: 2),
                          child: Semantics(
                            button: true,
                            label: widget.upcomingTrack != null
                                ? 'Play next track'
                                : 'Open queue',
                            child: JiggTapRegion(
                              child: GestureDetector(
                                key: const Key(
                                  'horizon_pill_action_button',
                                ),
                                behavior: HitTestBehavior.opaque,
                                onTap: () {
                                  HapticFeedback.selectionClick();
                                  if (widget.upcomingTrack != null) {
                                    widget.controller.skipNext();
                                  } else {
                                    widget.onOpenQueue();
                                  }
                                },
                                child: Container(
                                  width: widget.compact ? 28 : 31,
                                  height: widget.compact ? 28 : 31,
                                  decoration: BoxDecoration(
                                    color: (widget.accentColor ??
                                            widget.paperColor)
                                        .withAlpha(
                                      widget.accentColor != null ? 36 : 20,
                                    ),
                                    borderRadius: BorderRadius.circular(9),
                                    border: Border.all(
                                      color: (widget.accentColor ??
                                              widget.paperColor)
                                          .withAlpha(
                                        widget.accentColor != null ? 92 : 52,
                                      ),
                                      width: 0.85,
                                    ),
                                  ),
                                  child: Center(
                                    child: VinylPlayerSvgIcon(
                                      widget.upcomingTrack != null
                                          ? VinylPlayerGlyph.skipNext
                                          : VinylPlayerGlyph.queue,
                                      size: widget.compact ? 14 : 15.5,
                                      color: widget.accentColor != null
                                          ? Color.lerp(
                                              widget.accentColor!,
                                              Colors.white,
                                              0.42,
                                            )!
                                          : widget.paperColor,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }
}
