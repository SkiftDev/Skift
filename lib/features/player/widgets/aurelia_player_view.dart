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
import '../../../core/audio/skift_audio_controller.dart';
import '../../../core/models/audio_fx_state.dart';
import '../../../core/models/lyrics_document.dart';
import '../../../core/models/media_track.dart';
import '../../../core/providers/skift_providers.dart';
import '../../../core/theme/cover_color_extractor.dart';
import '../../../core/theme/skift_theme.dart';
import '../../../shared/widgets/jigg_icon.dart';
import '../../../shared/widgets/marquee_text.dart';
import '../../../shared/widgets/minx_m3e_player_kit.dart';
import '../../../shared/widgets/track_artwork.dart';
import '../player_visibility.dart';
import 'glued_cover_blur_backdrop.dart';
import 'player_wave_math.dart';
import 'video_stage.dart';

const String _kFontFamily = 'Urbanist';
const double _kHorizontalPadding = 24.0;
const Color _kPearlInk = Color(0xFFF8F6F2);
const Color _kChampagne = Color(0xFFEBDDC3);
const Color _kObsidianInk = Color(0xFF141218);

/// Bespoke thin-precision architectural transport glyphs (dark ink for the
/// pearl Play/Pause medallion, soft pearl for the glass skip discs).
const String _kGlyphPlay = '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24">
  <path fill="#141218" d="M8.4 5.65C8.4 4.82 9.31 4.31 10.02 4.74L19.15 10.3C19.83 10.71 19.83 11.71 19.15 12.12L10.02 17.68C9.31 18.11 8.4 17.6 8.4 16.77V5.65Z"/>
</svg>
''';

const String _kGlyphPause = '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24">
  <rect x="6.5" y="4.75" width="3.9" height="14.5" rx="1.95" fill="#141218"/>
  <rect x="13.6" y="4.75" width="3.9" height="14.5" rx="1.95" fill="#141218"/>
</svg>
''';

const String _kGlyphSkipPrev = '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none">
  <rect x="5.2" y="5.5" width="1.9" height="13" rx="0.95" fill="#F8F6F2"/>
  <path d="M18.35 6.35C18.35 5.68 17.6 5.27 17.04 5.63L9.05 10.78C8.53 11.12 8.53 11.88 9.05 12.22L17.04 17.37C17.6 17.73 18.35 17.32 18.35 16.65V6.35Z" stroke="#F8F6F2" stroke-width="1.6" stroke-linejoin="round"/>
</svg>
''';

const String _kGlyphSkipNext = '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none">
  <rect x="16.9" y="5.5" width="1.9" height="13" rx="0.95" fill="#F8F6F2"/>
  <path d="M5.65 6.35C5.65 5.68 6.4 5.27 6.96 5.63L14.95 10.78C15.47 11.12 15.47 11.88 14.95 12.22L6.96 17.37C6.4 17.73 5.65 17.32 5.65 16.65V6.35Z" stroke="#F8F6F2" stroke-width="1.6" stroke-linejoin="round"/>
</svg>
''';

/// Original flagship hi-fi gallery Now Playing player view.
///
/// Design architecture:
/// - Deep velvet-vignetted ambient mesh backdrop (zero live full-screen blur).
/// - Architectural header with eyebrow origin label & chamfered glass actions.
/// - Floating museum-framed 1:1 artwork sleeve with breathing pause/play scale,
///   colored back-glow, and sapphire-style gradient rim hairline.
/// - Editorial `Urbanist` metadata row with contextual fidelity/spatial micro-chip
///   and sculpted Favorite pill.
/// - Frosted obsidian lyrics ribbon with 60fps interpolated gradient sweep.
/// - Precision hairline chronometer scrubber with machined circular thumb.
/// - Elevated pearl-white Play/Pause medallion flanked by hairline skip discs.
/// - Unified floating bottom glass console dock (Lyrics · Sound · Style · Queue).
class AureliaPlayerView extends ConsumerStatefulWidget {
  const AureliaPlayerView({
    required this.track,
    required this.playback,
    required this.controller,
    required this.fx,
    required this.atmosphere,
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
  ConsumerState<AureliaPlayerView> createState() => _AureliaPlayerViewState();
}

class _AureliaPlayerViewState extends ConsumerState<AureliaPlayerView> {
  final _dragProgress = ValueNotifier<double?>(null);

  @override
  void dispose() {
    _dragProgress.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant AureliaPlayerView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.track.id != widget.track.id) {
      _dragProgress.value = null;
    }
  }

  String _formatClock(Duration d) {
    final totalSec = d.inSeconds.clamp(0, 35999);
    final mins = totalSec ~/ 60;
    final secs = totalSec % 60;
    return '$mins:${secs.toString().padLeft(2, '0')}';
  }

  String _formatRemaining(Duration position, Duration duration) {
    final remainingMs = (duration.inMilliseconds - position.inMilliseconds)
        .clamp(0, duration.inMilliseconds);
    return '-${_formatClock(Duration(milliseconds: remainingMs))}';
  }

  (String eyebrow, String subtitle) _originLabels(MediaTrack track) {
    final album = track.album.trim();
    if (track.isLive || track.provider == TrackProvider.radio) {
      return ('LIVE BROADCAST', album.isNotEmpty ? album : 'Radio Stream');
    }
    if (album.isNotEmpty) {
      return ('FROM THE ALBUM', album);
    }
    return switch (track.provider) {
      TrackProvider.ytmusic => ('NOW STREAMING', 'YouTube Music'),
      TrackProvider.soundcloud => ('NOW STREAMING', 'SoundCloud'),
      TrackProvider.local => ('PERSONAL VAULT', 'Local Library'),
      TrackProvider.server => ('PRIVATE CRATE', 'Server Library'),
      TrackProvider.radio => ('LIVE BROADCAST', 'Radio Stream'),
    };
  }

  String? _fidelityLabel(MediaTrack track, AudioFxState fx) {
    if (track.isLive) return 'ON AIR · LIVE';
    if (fx.quality == StreamQuality.hires) return 'HI-RES FLAC';
    if (fx.quality == StreamQuality.lossless || track.isLosslessAvailable) {
      return 'LOSSLESS';
    }
    if (fx.quality == StreamQuality.hq320) return '320K HQ';
    if (track.provider == TrackProvider.local) return 'LOCAL FILE';
    return null;
  }

  bool _hasActiveSoundProcessing(AudioFxState fx) {
    if (fx.masterBypass) return false;
    return fx.spatialAudioService != SpatialAudioService.off ||
        fx.activeMacro != VibeMacro.original ||
        fx.isEqCustom ||
        fx.eqPreset != EqPreset.flat ||
        fx.spatial8d ||
        fx.reverbWet > 0.01 ||
        fx.delayMix > 0.01 ||
        fx.bassGainDb.abs() > 0.1 ||
        fx.trebleGainDb.abs() > 0.1;
  }

  @override
  Widget build(BuildContext context) {
    final track = widget.track;
    final playback = widget.playback;
    final fx = widget.fx;
    final atmosphere = widget.atmosphere;

    final effectiveDuration = playback.duration.inMilliseconds > 0
        ? playback.duration
        : (track.durationSec > 0
            ? Duration(seconds: track.durationSec)
            : Duration.zero);
    final durationMs = effectiveDuration.inMilliseconds;

    final lyricsAsync = ref.watch(activeTrackLyricsProvider(track));
    final lyricsDoc = lyricsAsync.valueOrNull;
    final lyricsOffsetMs = ref.watch(
      lyricsOffsetMapProvider.select((m) => m[track.id] ?? 0),
    );

    final (eyebrow, originSubtitle) = _originLabels(track);
    final fidelityLabel = _fidelityLabel(track, fx);
    final spatialActive =
        !fx.masterBypass && fx.spatialAudioService != SpatialAudioService.off;
    final fxActive = _hasActiveSoundProcessing(fx);

    // Blend a quiet warm champagne tone with the cover's glow for refined accents.
    final accentTone = Color.lerp(
      atmosphere.glowColor,
      _kChampagne,
      0.62,
    )!;

    // 8-step power-curve top scrim: (1 - progress)^1.5 for status bar & header.
    final topScrimColors = List<Color>.generate(8, (i) {
      final progress = i / 7.0;
      final factor = math.pow(1.0 - progress, 1.5).toDouble();
      return Colors.black.withAlpha((0.40 * factor * 255).round());
    });

    return LayoutBuilder(
      builder: (context, constraints) {
        final screenW = constraints.maxWidth;
        final screenH = constraints.maxHeight;
        final safePad = MediaQuery.paddingOf(context);
        final rawUsableH = math.max(0.0, screenH - safePad.top - safePad.bottom);
        final isLandscape = (screenW > screenH && screenW >= 560) || screenW >= 720;
        final isWideLandscape = isLandscape && screenW >= 900;
        final isUltraShort = isLandscape && rawUsableH < 355;
        final isCompactLandscape = isLandscape && rawUsableH < 490;
        final usableH = math.max(260.0, rawUsableH);

        final isCompact = usableH < 670;
        final metaToLyricsGap = isUltraShort
            ? 8.0
            : (isCompactLandscape ? 10.0 : (isCompact ? 12.0 : 18.0));
        final lyricsToScrubberGap = isUltraShort
            ? 7.0
            : (isCompactLandscape ? 9.0 : (isCompact ? 12.0 : 16.0));
        final scrubberToTransportGap = isUltraShort
            ? 6.0
            : (isCompactLandscape ? 8.0 : (isCompact ? 10.0 : 16.0));
        final transportToDockGap = isUltraShort
            ? 8.0
            : (isCompactLandscape ? 10.0 : (isCompact ? 14.0 : 20.0));

        // Full-bleed hero proportion anchored at top, melting right behind
        // the title/artist metadata row.
        final heroH = math.min(screenH * 0.64, screenW * 1.14);

        final metadataRow = Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (fidelityLabel != null || spatialActive)
                    Padding(
                      padding: EdgeInsets.only(bottom: isUltraShort ? 4 : 7),
                      child: Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        children: [
                          if (fidelityLabel != null)
                            _MicroSpecBadge(
                              label: fidelityLabel,
                              accent: track.isLive
                                  ? const Color(0xFFFF6B6B)
                                  : accentTone,
                              leadingDot: track.isLive,
                            ),
                          if (spatialActive)
                            _MicroSpecBadge(
                              label: fx.spatialAudioService.shortLabel,
                              accent: _kChampagne,
                            ),
                        ],
                      ),
                    ),
                  MarqueeText(
                    context.musicTitle(track.title),
                    enabled: playback.isPlaying &&
                        TickerMode.valuesOf(context).enabled,
                    style: TextStyle(
                      fontFamily: _kFontFamily,
                      color: _kPearlInk,
                      fontSize: isUltraShort
                          ? 17.5
                          : (isCompactLandscape ? 19.5 : 22.5),
                      fontWeight: FontWeight.w700,
                      height: 1.12,
                      letterSpacing: -0.45,
                    ),
                  ),
                  SizedBox(height: isUltraShort ? 2 : 4),
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: widget.onOpenArtist,
                    child: Text(
                      context.musicArtist(track.artist),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: _kFontFamily,
                        color: _kPearlInk.withAlpha(168),
                        fontSize: isUltraShort
                            ? 13.0
                            : (isCompactLandscape ? 14.0 : 15.0),
                        fontWeight: FontWeight.w500,
                        height: 1.2,
                        letterSpacing: -0.15,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 14),
            _SculptedFavoriteButton(
              key: const Key('aurelia_fav_button'),
              active: widget.isFav,
              accent: accentTone,
              onTap: () {
                HapticFeedback.selectionClick();
                widget.onToggleFavorite();
              },
            ),
          ],
        );

        final lyricsRibbon = _GalleryLyricsRibbon(
          trackId: track.id,
          doc: lyricsDoc,
          positionListenable: PlayerVisibility.positionOf(
            context,
            widget.controller.positionListenable,
          ),
          isPlaying: playback.isPlaying &&
              !playback.isBuffering &&
              !ref.watch(appSettingsProvider.select((s) => s.reduceMotion)),
          offsetMs: lyricsOffsetMs,
          accent: accentTone,
          height: isUltraShort ? 34 : (isCompactLandscape ? 38 : 42),
          onTap: () {
            HapticFeedback.selectionClick();
            widget.onOpenLyrics();
          },
        );

        final position = PlayerVisibility.positionOf(
          context,
          widget.controller.positionListenable,
        );
        final scrubberBlock = RepaintBoundary(
          child: ListenableBuilder(
            listenable: Listenable.merge([position, _dragProgress]),
            builder: (context, _) {
              final livePos = position.value;
              final drag = _dragProgress.value;
              final clampedLiveMs = durationMs > 0
                  ? livePos.inMilliseconds.clamp(0, durationMs)
                  : livePos.inMilliseconds.clamp(0, 35999000);
              final liveProgress = durationMs > 0
                  ? (clampedLiveMs / durationMs).clamp(0.0, 1.0)
                  : 0.0;
              final shownProgress = drag ?? liveProgress;
              final shownPosition = drag != null && durationMs > 0
                  ? Duration(
                      milliseconds: (durationMs * drag).round(),
                    )
                  : Duration(milliseconds: clampedLiveMs);

              return Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (context.tokens.isMinxM3e)
                    MinxM3eWavyScrubber(
                      key: const Key('aurelia_wavy_scrubber'),
                      progress: shownProgress,
                      isPlaying: playback.isPlaying,
                      reduceMotion: ref.watch(
                        appSettingsProvider.select((s) => s.reduceMotion),
                      ),
                      isLive: track.isLive,
                      enabled: !track.isLive && durationMs > 0,
                      activeColor: MinxM3ePlayerPalette.playFill(
                        context,
                        accent: accentTone,
                        forceDark: true,
                      ),
                      trackColor: Colors.white.withAlpha(44),
                      forceDark: true,
                      height: isUltraShort ? 22 : 28,
                      onDragFractionChanged: (f) {
                        _dragProgress.value = f;
                      },
                      onSeekFraction: (v) {
                        final frac = v.clamp(0.0, 1.0);
                        _dragProgress.value = null;
                        if (durationMs > 0) {
                          final targetMs = (durationMs * frac).round();
                          unawaited(
                            widget.controller.seek(
                              Duration(milliseconds: targetMs),
                            ),
                          );
                        }
                      },
                    )
                  else
                    _PrecisionScrubber(
                      value: shownProgress,
                      accent: accentTone,
                      onChanged: (v) {
                        _dragProgress.value = v.clamp(0.0, 1.0);
                      },
                      onChangeEnd: (v) {
                        final frac = v.clamp(0.0, 1.0);
                        _dragProgress.value = null;
                        if (durationMs > 0) {
                          final targetMs = (durationMs * frac).round();
                          unawaited(
                            widget.controller.seek(
                              Duration(milliseconds: targetMs),
                            ),
                          );
                        }
                      },
                    ),
                  const SizedBox(height: 2),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        track.isLive ? 'ON AIR' : _formatClock(shownPosition),
                        style: TextStyle(
                          fontFamily: _kFontFamily,
                          color: track.isLive
                              ? const Color(0xFFFF8686)
                              : _kPearlInk.withAlpha(142),
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          letterSpacing: track.isLive ? 1.1 : 0.2,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                      Builder(
                        builder: (context) {
                          final showTotal = ref.watch(
                            appSettingsProvider.select(
                              (s) => s.playerShowTotalDuration,
                            ),
                          );
                          final rightLabel = track.isLive
                              ? 'LIVE STREAM'
                              : (durationMs > 0
                                  ? (showTotal
                                      ? _formatClock(effectiveDuration)
                                      : _formatRemaining(
                                          shownPosition,
                                          effectiveDuration,
                                        ))
                                  : '--:--');
                          return GestureDetector(
                            key: const Key('aurelia_duration_toggle'),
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
                              rightLabel,
                              style: TextStyle(
                                fontFamily: _kFontFamily,
                                color: _kPearlInk.withAlpha(142),
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                letterSpacing: track.isLive ? 1.1 : 0.2,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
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
          ),
        );

        final transportRow = Row(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            _GlassSkipDisc(
              svg: _kGlyphSkipPrev,
              semanticLabel: 'Previous track',
              compact: isCompactLandscape,
              onTap: () {
                HapticFeedback.lightImpact();
                unawaited(widget.controller.skipPrevious());
              },
            ),
            SizedBox(width: isUltraShort ? 18 : (isCompactLandscape ? 22 : 28)),
            _PearlPlayMedallion(
              isPlaying: playback.isPlaying,
              isBuffering: playback.isBuffering,
              glowColor: atmosphere.glowColor,
              compact: isUltraShort ? true : isCompactLandscape,
              ultraCompact: isUltraShort,
              onTap: () {
                HapticFeedback.mediumImpact();
                unawaited(widget.controller.togglePlayPause());
              },
            ),
            SizedBox(width: isUltraShort ? 18 : (isCompactLandscape ? 22 : 28)),
            _GlassSkipDisc(
              svg: _kGlyphSkipNext,
              semanticLabel: 'Next track',
              compact: isCompactLandscape,
              onTap: () {
                HapticFeedback.lightImpact();
                unawaited(widget.controller.skipNext());
              },
            ),
          ],
        );

        final consoleDock = _FloatingConsoleDock(
          accent: accentTone,
          fxActive: fxActive,
          height: isUltraShort ? 42 : (isCompactLandscape ? 46 : 54),
          onOpenLyrics: widget.onOpenLyrics,
          onOpenFx: widget.onOpenFx,
          onOpenStyle: widget.onOpenAppearancePicker,
          onOpenQueue: widget.onOpenQueue,
        );

        final header = _GalleryHeader(
          eyebrow: eyebrow,
          subtitle: originSubtitle,
          buttonSize: isUltraShort ? 32 : (isCompactLandscape ? 34 : 38),
          onDismiss: widget.onDismiss,
          onOpenMore: widget.onOpenMore,
        );

        final controlsStack = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            metadataRow,
            SizedBox(height: metaToLyricsGap),
            lyricsRibbon,
            SizedBox(height: lyricsToScrubberGap),
            scrubberBlock,
            SizedBox(height: scrubberToTransportGap),
            transportRow,
            SizedBox(height: transportToDockGap),
            consoleDock,
          ],
        );

        return Stack(
          fit: StackFit.expand,
          children: [
            Positioned.fill(
              child: RepaintBoundary(
                key: const Key('aurelia_atmosphere'),
                child: widget.isVideoStageActive
                    ? ColoredBox(
                        color: Colors.black,
                        child: Center(
                          child: NowPlayingVideoStage(
                            key: ValueKey<String>('bc_video_${track.id}'),
                            track: track,
                            maxWidth: screenW,
                            maxHeight: screenH,
                            accent: accentTone,
                            isDark: true,
                            isPlaying: playback.isPlaying,
                            isAudioBuffering: playback.isBuffering,
                            duration: playback.duration,
                            positionListenable: PlayerVisibility.positionOf(
                              context,
                              widget.controller.positionListenable,
                            ),
                            onTogglePlayPause: widget.controller.togglePlayPause,
                            onSkipNext: widget.controller.skipNext,
                            onSkipPrevious: widget.controller.skipPrevious,
                            onSeek: widget.controller.seek,
                          ),
                        ),
                      )
                    : GluedCoverBlurBackdrop(
                        track: track,
                        screenW: screenW,
                        screenH: screenH,
                        heroH: heroH,
                        atmosphere: atmosphere,
                        fullBlur: isLandscape,
                        onDoubleTap: isLandscape
                            ? null
                            : () => widget.onToggleFavorite(showBurst: true),
                      ),
              ),
            ),

            // 4. 8-step power-curve top scrim for status bar & header clarity.
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: isLandscape ? 92 : 140,
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: topScrimColors,
                    ),
                  ),
                ),
              ),
            ),

            // 5. Optional double-tap favorite burst overlay.
            if (widget.showDoubleTapHeart)
              Center(
                child: IgnorePointer(
                  child: Container(
                    width: 86,
                    height: 86,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: Colors.black.withAlpha(102),
                      border: Border.all(
                        color: _kChampagne.withAlpha(138),
                        width: 1,
                      ),
                    ),
                    child: const Icon(
                      Icons.favorite_rounded,
                      size: 46,
                      color: _kChampagne,
                    ),
                  ),
                ),
              ),

            // 6. Foreground architectural player layout.
            SafeArea(
              child: isLandscape
                  ? Builder(
                      builder: (context) {
                        final outerPadH = isWideLandscape
                            ? 36.0
                            : (screenW >= 720 ? 24.0 : 16.0);
                        final paneGap = isWideLandscape
                            ? 40.0
                            : (screenW >= 720 ? 26.0 : 18.0);
                        final topPad = isUltraShort ? 4.0 : 8.0;
                        final bottomPad = isUltraShort ? 6.0 : 12.0;
                        final headerH =
                            isUltraShort ? 34.0 : (isCompactLandscape ? 38.0 : 42.0);
                        final contentH = math.max(
                          140.0,
                          usableH - topPad - bottomPad - headerH - 8.0,
                        );
                        final leftFlex = isWideLandscape ? 46 : 44;
                        final rightFlex = 100 - leftFlex;
                        final usableW = math.max(
                          200.0,
                          screenW - safePad.left - safePad.right - outerPadH * 2,
                        );
                        final leftPaneW =
                            (usableW - paneGap) * (leftFlex / 100.0);
                        final artSize = math
                            .min(leftPaneW - 8.0, contentH - 8.0)
                            .clamp(110.0, 420.0);
                        final artRadius = isUltraShort ? 14.0 : 20.0;

                        return Padding(
                          key: const Key('aurelia_landscape_layout'),
                          padding: EdgeInsets.fromLTRB(
                            outerPadH,
                            topPad,
                            outerPadH,
                            bottomPad,
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              header,
                              SizedBox(height: isUltraShort ? 6 : 10),
                              Expanded(
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.center,
                                  children: [
                                    Expanded(
                                      flex: leftFlex,
                                      child: Center(
                                        child: GestureDetector(
                                          behavior: HitTestBehavior.opaque,
                                          onDoubleTap: () =>
                                              widget.onToggleFavorite(
                                            showBurst: true,
                                          ),
                                          child: Container(
                                            width: artSize,
                                            height: artSize,
                                            decoration: BoxDecoration(
                                              borderRadius:
                                                  BorderRadius.circular(
                                                artRadius,
                                              ),
                                              boxShadow: [
                                                BoxShadow(
                                                  color: Colors.black
                                                      .withAlpha(115),
                                                  blurRadius: 32,
                                                  spreadRadius: -4,
                                                  offset: const Offset(0, 14),
                                                ),
                                                BoxShadow(
                                                  color: atmosphere.glowColor
                                                      .withAlpha(56),
                                                  blurRadius: 42,
                                                  spreadRadius: -8,
                                                ),
                                              ],
                                              border: Border.all(
                                                color:
                                                    Colors.white.withAlpha(32),
                                                width: 0.75,
                                              ),
                                            ),
                                            child: TrackArtwork(
                                              imageUrl: track.artworkUrl,
                                              localPath: track.localCoverPath,
                                              seed: track.accentSeed,
                                              size: artSize,
                                              radius: artRadius,
                                              isLive: track.isLive,
                                              fallbackVideoId:
                                                  track.videoId ?? '',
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
                                          constraints: const BoxConstraints(
                                            maxWidth: 500,
                                          ),
                                          child: LayoutBuilder(
                                            builder: (context, rightBox) {
                                              return SingleChildScrollView(
                                                physics:
                                                    const ClampingScrollPhysics(),
                                                child: ConstrainedBox(
                                                  constraints: BoxConstraints(
                                                    minHeight:
                                                        rightBox.maxHeight,
                                                  ),
                                                  child: Center(
                                                    child: controlsStack,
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
                              ),
                            ],
                          ),
                        );
                      },
                    )
                  : Padding(
                      padding: EdgeInsets.fromLTRB(
                        _kHorizontalPadding,
                        isCompact ? 6 : 10,
                        _kHorizontalPadding,
                        isCompact ? 10 : 14,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          header,
                          const Spacer(),
                          controlsStack,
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

class _GalleryHeader extends StatelessWidget {
  const _GalleryHeader({
    required this.eyebrow,
    required this.subtitle,
    required this.onDismiss,
    required this.onOpenMore,
    this.buttonSize = 38,
  });

  final String eyebrow;
  final String subtitle;
  final VoidCallback onDismiss;
  final VoidCallback onOpenMore;
  final double buttonSize;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        _HairlineGlassButton(
          size: buttonSize,
          icon: Icons.keyboard_arrow_down_rounded,
          iconSize: buttonSize < 36 ? 20 : 22,
          onTap: () {
            HapticFeedback.selectionClick();
            onDismiss();
          },
        ),
        Expanded(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onVerticalDragEnd: (details) {
              if ((details.primaryVelocity ?? 0) > 220) {
                onDismiss();
              }
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    eyebrow,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontFamily: _kFontFamily,
                      color: _kChampagne.withAlpha(182),
                      fontSize: 9.5,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 1.9,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontFamily: _kFontFamily,
                      color: _kPearlInk.withAlpha(226),
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      letterSpacing: -0.1,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        _HairlineGlassButton(
          key: const Key('aurelia_more_button'),
          size: buttonSize,
          icon: Icons.more_horiz_rounded,
          iconSize: buttonSize < 36 ? 17 : 19,
          onTap: () {
            HapticFeedback.selectionClick();
            onOpenMore();
          },
        ),
      ],
    );
  }
}

class _MicroSpecBadge extends StatelessWidget {
  const _MicroSpecBadge({
    required this.label,
    required this.accent,
    this.leadingDot = false,
  });

  final String label;
  final Color accent;
  final bool leadingDot;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7.5, vertical: 3),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(6),
        color: accent.withAlpha(24),
        border: Border.all(
          color: accent.withAlpha(88),
          width: 0.7,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (leadingDot) ...[
            Container(
              width: 5,
              height: 5,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: accent,
              ),
            ),
            const SizedBox(width: 5),
          ],
          Text(
            label,
            style: TextStyle(
              fontFamily: _kFontFamily,
              color: Color.lerp(accent, Colors.white, 0.45),
              fontSize: 9.2,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.05,
              height: 1.05,
            ),
          ),
        ],
      ),
    );
  }
}

class _HairlineGlassButton extends StatefulWidget {
  const _HairlineGlassButton({
    required this.size,
    required this.icon,
    required this.iconSize,
    required this.onTap,
    super.key,
  });

  final double size;
  final IconData icon;
  final double iconSize;
  final VoidCallback onTap;

  @override
  State<_HairlineGlassButton> createState() => _HairlineGlassButtonState();
}

class _HairlineGlassButtonState extends State<_HairlineGlassButton> {
  @override
  Widget build(BuildContext context) {
    final isMinx = context.tokens.isMinxM3e;
    final radius = BorderRadius.circular(isMinx ? widget.size * 0.42 : 999);
    return RepaintBoundary(
      child: MinxM3eSpringTap(
        pressedScale: 0.90,
        onTap: widget.onTap,
        child: ClipRRect(
          borderRadius: radius,
          child: BackdropFilter(
            filter: MinxM3ePlayerMotion.blurMedium,
            child: Container(
              width: widget.size,
              height: widget.size,
              decoration: BoxDecoration(
                borderRadius: radius,
                color: Colors.white.withAlpha(isMinx ? 22 : 18),
                border: Border.all(
                  color: Colors.white.withAlpha(42),
                  width: 0.8,
                ),
              ),
              child: Center(
                child: Icon(
                  widget.icon,
                  size: isMinx ? widget.iconSize + 1.5 : widget.iconSize,
                  color: _kPearlInk.withAlpha(236),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SculptedFavoriteButton extends StatefulWidget {
  const _SculptedFavoriteButton({
    required this.active,
    required this.accent,
    required this.onTap,
    super.key,
  });

  final bool active;
  final Color accent;
  final VoidCallback onTap;

  @override
  State<_SculptedFavoriteButton> createState() =>
      _SculptedFavoriteButtonState();
}

class _SculptedFavoriteButtonState extends State<_SculptedFavoriteButton> {
  @override
  Widget build(BuildContext context) {
    final isMinx = context.tokens.isMinxM3e;
    final radius = BorderRadius.circular(
      isMinx ? (widget.active ? 14 : 21) : 999,
    );
    return RepaintBoundary(
      child: JiggTapRegion(
        child: MinxM3eSpringTap(
          pressedScale: 0.88,
          onTap: widget.onTap,
          child: SizedBox(
            width: 42,
            height: 42,
            child: Stack(
              alignment: Alignment.center,
              clipBehavior: Clip.none,
              children: [
                ClipRRect(
                  borderRadius: radius,
                  child: BackdropFilter(
                    filter: MinxM3ePlayerMotion.blurMedium,
                    child: AnimatedContainer(
                      duration: MinxM3ePlayerMotion.morph,
                      curve: MinxM3ePlayerMotion.emphasizedDecelerate,
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        borderRadius: radius,
                        color: widget.active
                            ? widget.accent.withAlpha(46)
                            : Colors.white.withAlpha(18),
                        border: Border.all(
                          color: widget.active
                              ? widget.accent.withAlpha(142)
                              : Colors.white.withAlpha(42),
                          width: 0.85,
                        ),
                      ),
                    ),
                  ),
                ),
                SuperHeartJigg(
                  isLiked: widget.active,
                  burstColor: _kChampagne,
                  child: Icon(
                    widget.active
                        ? Icons.favorite_rounded
                        : Icons.favorite_outline_rounded,
                    size: isMinx ? 21 : 20,
                    color: widget.active ? _kChampagne : _kPearlInk,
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

/// Frosted obsidian lyrics preview ribbon driven at 60fps from
/// `positionListenable` with per-track `offsetMs`.
class _GalleryLyricsRibbon extends StatefulWidget {
  const _GalleryLyricsRibbon({
    required this.trackId,
    required this.doc,
    required this.positionListenable,
    required this.isPlaying,
    required this.offsetMs,
    required this.accent,
    required this.onTap,
    this.height = 42,
  });

  final String trackId;
  final LyricsDocument? doc;
  final ValueListenable<Duration> positionListenable;
  final bool isPlaying;
  final int offsetMs;
  final Color accent;
  final VoidCallback onTap;
  final double height;

  @override
  State<_GalleryLyricsRibbon> createState() => _GalleryLyricsRibbonState();
}

class _GalleryLyricsRibbonState extends State<_GalleryLyricsRibbon>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  final _cadencePaints = _CadencePaints();
  final _progress = ValueNotifier<double>(0);
  final _phase = ValueNotifier<double>(0);
  final _line = ValueNotifier<int>(-1);
  int _heldUs = 0;
  int _lastBucket = -1;
  int _anchorPosMs = 0;
  Duration _anchorElapsed = Duration.zero;
  Duration _lastElapsed = Duration.zero;

  @override
  void initState() {
    super.initState();
    _anchorPosMs = widget.positionListenable.value.inMilliseconds;
    widget.positionListenable.addListener(_onPositionTick);
    _ticker = createTicker(_onFrame);
  }

  bool _visible = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _visible = TickerMode.valuesOf(context).enabled;
    _syncTicker();
  }

  @override
  void didUpdateWidget(covariant _GalleryLyricsRibbon oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.positionListenable != widget.positionListenable) {
      oldWidget.positionListenable.removeListener(_onPositionTick);
      widget.positionListenable.addListener(_onPositionTick);
      _anchorPosMs = widget.positionListenable.value.inMilliseconds;
      _anchorElapsed = _lastElapsed;
    }
    if (oldWidget.trackId != widget.trackId) {
      _anchorPosMs = widget.positionListenable.value.inMilliseconds;
      _anchorElapsed = _lastElapsed;
    }
    _syncTicker();
  }

  @override
  void dispose() {
    widget.positionListenable.removeListener(_onPositionTick);
    _ticker.dispose();
    _cadencePaints.dispose();
    _line.dispose();
    _progress.dispose();
    _phase.dispose();
    super.dispose();
  }

  void _onPositionTick() {
    _anchorPosMs = widget.positionListenable.value.inMilliseconds;
    _anchorElapsed = _lastElapsed;
    if (_visible) _sample();
  }

  void _onFrame(Duration elapsed) {
    _lastElapsed = elapsed;
    final us = elapsed.inMicroseconds;
    final bucket = (us * 30 + 15) ~/ 1000000;
    if (bucket == _lastBucket) return;
    _lastBucket = bucket;
    _phase.value = ((_heldUs + us) % 2200000) / 2200000;
    _sample();
  }

  void _syncTicker() {
    final shouldRun = _visible && widget.isPlaying;
    if (shouldRun && !_ticker.isActive) {
      _anchorPosMs = widget.positionListenable.value.inMilliseconds;
      _anchorElapsed = Duration.zero;
      _lastElapsed = Duration.zero;
      _lastBucket = -1;
      _ticker.start();
    } else if (!shouldRun && _ticker.isActive) {
      _heldUs = (_heldUs + _lastElapsed.inMicroseconds) % 2200000;
      _ticker.stop();
      _anchorPosMs = widget.positionListenable.value.inMilliseconds;
      _anchorElapsed = Duration.zero;
      _lastElapsed = Duration.zero;
    }
    if (_visible) _sample();
  }

  int _effectiveMs() {
    final base = _anchorPosMs;
    if (!widget.isPlaying || !_ticker.isActive) {
      return base + widget.offsetMs;
    }
    final delta = (_lastElapsed - _anchorElapsed).inMilliseconds.clamp(0, 600);
    return base + delta + widget.offsetMs;
  }

  void _sample() {
    final lines = widget.doc?.syncedLines ?? const <LyricLine>[];
    final ms = _effectiveMs();
    var i = _line.value;
    if (i >= lines.length || (i >= 0 && ms < lines[i].timestamp.inMilliseconds) ||
        (i + 1 < lines.length && ms >= lines[i + 1].timestamp.inMilliseconds)) {
      i = LyricsDocument.activeIndexForLines(lines, ms);
    }
    _line.value = i;
    if (i < 0) {
      _progress.value = 0;
      return;
    }
    final line = lines[i];
    if (line.isInstrumental || line.text.isEmpty) {
      _progress.value = 1;
      return;
    }
    final start = line.timestamp.inMilliseconds;
    final end = line.endTime?.inMilliseconds ??
        (i + 1 < lines.length ? lines[i + 1].timestamp.inMilliseconds : start + 4000);
    _progress.value = ((ms - start) / (end - start).clamp(350, 15000)).clamp(0.0, 1.0);
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<int>(
    valueListenable: _line,
    builder: (context, index, _) => _buildLine(index),
  );

  Widget _buildLine(int index) {
    final lines = widget.doc?.syncedLines ?? const <LyricLine>[];
    String? lineText;
    if (index >= 0 && index < lines.length) {
      final line = lines[index];
      final text = line.text.trim();
      lineText = line.isInstrumental || text.isEmpty ? '\u266a' : text;
    } else if (lines.isNotEmpty) {
      lineText = 'Instrumental intro';
    }
    return RepaintBoundary(
      child: GestureDetector(
        key: const Key('aurelia_lyrics_preview'),
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(14),
          child: SizedBox(
            height: widget.height,
            child: Stack(
              fit: StackFit.expand,
              children: [
                // Static isolated frosted surface so live lyric cadence ticks
                // never invalidate the BackdropFilter framebuffer copy.
                Positioned.fill(
                  child: RepaintBoundary(
                    child: BackdropFilter(
                      filter: MinxM3ePlayerMotion.blurMedium,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(14),
                          color: Colors.white.withAlpha(15),
                          border: Border.all(
                            color: Colors.white.withAlpha(30),
                            width: 0.75,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 13),
                  child: Row(
                children: [
                  // Luminous breathing vertical cadence filament (isolated repaint, zero blur FBO).
                  RepaintBoundary(
                    child: SizedBox(
                      width: 10,
                      height: 22,
                      child: CustomPaint(
                        key: const Key('aurelia_cadence'),
                        painter: _LyricCadencePainter(
                          paints: _cadencePaints,
                          animation: _phase,
                          active: lineText != null,
                          isPlaying: widget.isPlaying,
                          accent: widget.accent,
                          progress: _progress,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 11),
                  Expanded(
                    child: lineText == null
                        ? Text(
                            'Open synced lyrics',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: _kFontFamily,
                              color: _kPearlInk.withAlpha(132),
                              fontSize: 13,
                              fontWeight: FontWeight.w500,
                              letterSpacing: -0.05,
                            ),
                          )
                        : RepaintBoundary(
                            child: ValueListenableBuilder<double>(
                              key: const Key('aurelia_sweep'),
                              valueListenable: _progress,
                              builder: (context, progress, child) => ShaderMask(
                                blendMode: BlendMode.srcIn,
                                shaderCallback: (bounds) {
                                  final stop =
                                      (0.06 + progress * 0.94).clamp(0.0, 1.0);
                                  return LinearGradient(
                                    colors: [
                                      _kPearlInk,
                                      _kChampagne,
                                      _kPearlInk.withAlpha(115),
                                    ],
                                    stops: [
                                      0.0,
                                      stop,
                                      (stop + 0.14).clamp(0.0, 1.0),
                                    ],
                                  ).createShader(bounds);
                                },
                                child: child,
                              ),
                              child: Text(
                                lineText,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontFamily: _kFontFamily,
                                  color: Colors.white,
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w600,
                                  letterSpacing: -0.1,
                                ),
                              ),
                            ),
                          ),
                  ),
                  const SizedBox(width: 8),
                  Icon(
                    Icons.north_east_rounded,
                    size: 14,
                    color: _kPearlInk.withAlpha(136),
                  ),
                ],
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

/// A position notification can move the lyric fill without advancing
/// the cadence. Retain the two gradients until their inputs change.
class _CadencePaints {
  final aura = Paint(), filament = Paint(), bead = Paint();
  final rail = Paint(), fill = Paint()..color = _kPearlInk.withAlpha(90);
  final crest = Paint();
  (Size, Color, bool, bool, double)? frame;
  bool? beadActive;

  void dispose() {
    aura.shader?.dispose();
    filament.shader?.dispose();
    bead.shader?.dispose();
  }
}

class _LyricCadencePainter extends CustomPainter {
  _LyricCadencePainter({
    required this.paints,
    required this.animation,
    required this.active,
    required this.isPlaying,
    required this.accent,
    required this.progress,
  }) : super(repaint: Listenable.merge([animation, progress]));

  final ValueListenable<double> animation;
  final bool active;
  final bool isPlaying;
  final Color accent;
  final ValueListenable<double> progress;
  final _CadencePaints paints;
  static final _harmonicOffset = WavePhase(1.15);
  static final _sweepOffset = WavePhase(-0.6);
  double get lineProgress => progress.value;

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width * 0.5;
    final cy = size.height * 0.5;
    final t = animation.value;
    final phase = WavePhase(isPlaying ? t * math.pi * 2.0 : 0.0);
    final frame = (size, accent, active, isPlaying, isPlaying ? t : 0.0);
    final changed = frame != paints.frame;
    paints.frame = frame;
    final wave = isPlaying
        ? (0.5 + 0.34 * phase.sine +
                0.16 * phase.plus(phase).sinPlus(_harmonicOffset))
            .clamp(0.0, 1.0)
        : 0.25;

    final maxH = size.height - 2.0;
    const railH = 16.0;
    final railTop = cy - railH * 0.5;
    const barW = 2.6;
    const barRadius = Radius.circular(2.0);

    // 1. Soft breathing outer aura capsule (Radial/Linear gradient, zero MaskFilter).
    if (isPlaying || active) {
      final auraH = (active ? 15.0 : 12.0) + wave * (isPlaying ? 6.5 : 1.5);
      final auraW = 6.2 + wave * (isPlaying ? 3.2 : 0.8);
      final auraRect = Rect.fromCenter(
        center: Offset(cx, cy),
        width: auraW,
        height: auraH.clamp(8.0, size.height),
      );
      if (changed) {
        final auraAlpha = isPlaying
            ? ((active ? 0.20 : 0.11) + wave * (active ? 0.22 : 0.10))
            : (active ? 0.16 : 0.08);
        paints.aura.shader?.dispose();
        paints.aura.shader = ui.Gradient.radial(
            Offset(cx, cy),
            auraH * 0.52,
            [
              (active ? accent : _kPearlInk).withAlpha((auraAlpha * 255).round()),
              (active ? _kChampagne : _kPearlInk)
                  .withAlpha((auraAlpha * 0.35 * 255).round()),
              Colors.transparent,
            ],
            const [0.0, 0.55, 1.0],
          );
      }
      canvas.drawRRect(
        RRect.fromRectAndRadius(auraRect, Radius.circular(auraW)),
        paints.aura,
      );
    }

    // 2. Subtle frosted glass spine rail so the vertical line stays anchored.
    final railRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(cx - barW * 0.5, railTop, barW, railH),
      barRadius,
    );
    canvas.drawRRect(
      railRect,
      paints.rail..color = _kPearlInk.withAlpha(active ? 54 : 42),
    );

    // 3. Elastic living filament core with travelling pearl-champagne shimmer.
    final filamentH = isPlaying
        ? (active ? (11.5 + wave * 7.8) : (9.5 + wave * 5.2)).clamp(8.0, maxH)
        : (active ? 15.0 : 12.0);
    final filamentTop = cy - filamentH * 0.5;
    final filamentBottom = filamentTop + filamentH;
    final filamentRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(cx - barW * 0.5, filamentTop, barW, filamentH),
      barRadius,
    );

    if (changed) {
      final sweepPos = isPlaying ? 0.5 + 0.5 * phase.sinPlus(_sweepOffset) : 0.5;
      final baseColor = active
          ? Color.lerp(accent, _kChampagne, 0.45)!
          : _kPearlInk.withAlpha(118);
      paints.filament.shader?.dispose();
      paints.filament.shader = ui.Gradient.linear(
        Offset(cx, filamentBottom),
        Offset(cx, filamentTop),
        [
          baseColor.withAlpha(active ? 175 : 88),
          active ? _kPearlInk : _kPearlInk.withAlpha(178),
          active ? _kChampagne : _kPearlInk.withAlpha(108),
          baseColor.withAlpha(active ? 195 : 88),
        ],
        [
          0.0,
          (sweepPos - 0.14).clamp(0.05, 0.85),
          (sweepPos + 0.12).clamp(0.15, 0.95),
          1.0,
        ],
      );
    }
    canvas.drawRRect(filamentRect, paints.filament);

    // 4. Synced line progress accent sheen when lyrics line is active.
    if (active && lineProgress > 0.01) {
      final p = lineProgress.clamp(0.0, 1.0);
      final fillH = filamentH * p;
      final fillTop = filamentBottom - fillH;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(cx - barW * 0.5, fillTop, barW, fillH),
          barRadius,
        ),
        paints.fill,
      );
    }

    // 5. Crisp travelling pearl crest bead gliding along the filament while playing.
    if (isPlaying) {
      final beadY = ui.lerpDouble(
        filamentBottom - 2.0,
        filamentTop + 2.0,
        0.5 + 0.5 * phase.sine,
      )!;
      // Move the coordinate origin with the bead. Its radial falloff is fixed.
      if (paints.beadActive != active) {
        paints.beadActive = active;
        paints.bead.shader?.dispose();
        paints.bead.shader = ui.Gradient.radial(
          Offset.zero,
          4.2,
          [
            Colors.white.withAlpha(active ? 150 : 95),
            (active ? _kChampagne : _kPearlInk).withAlpha(active ? 60 : 30),
            Colors.transparent,
          ],
          const [0.0, 0.5, 1.0],
        );
        paints.crest.color = Colors.white.withAlpha(active ? 245 : 190);
      }
      canvas.save();
      canvas.translate(cx, beadY);
      canvas.drawCircle(Offset.zero, 4.2, paints.bead);
      canvas.drawCircle(Offset.zero, 1.55, paints.crest);
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant _LyricCadencePainter oldDelegate) =>
      oldDelegate.active != active ||
      oldDelegate.isPlaying != isPlaying ||
      oldDelegate.accent != accent ||
      oldDelegate.progress != progress ||
      oldDelegate.animation != animation;
}

/// Precision hairline chronometer scrubber with machined circular thumb.
class _PrecisionScrubber extends StatefulWidget {
  const _PrecisionScrubber({
    required this.value,
    required this.accent,
    required this.onChanged,
    required this.onChangeEnd,
  });

  final double value;
  final Color accent;
  final ValueChanged<double> onChanged;
  final ValueChanged<double> onChangeEnd;

  @override
  State<_PrecisionScrubber> createState() => _PrecisionScrubberState();
}

class _PrecisionScrubberState extends State<_PrecisionScrubber> {
  bool _dragging = false;

  void _updateFromDx(double dx, double width, {required bool finish}) {
    if (width <= 0) return;
    final frac = (dx / width).clamp(0.0, 1.0);
    widget.onChanged(frac);
    if (finish) {
      widget.onChangeEnd(frac);
    }
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final frac = widget.value.clamp(0.0, 1.0);
        final trackH = _dragging ? 5.0 : 3.0;
        final thumbSize = _dragging ? 15.0 : 10.0;
        final thumbLeft = (width - thumbSize) * frac;

        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (d) =>
              _updateFromDx(d.localPosition.dx, width, finish: true),
          onHorizontalDragStart: (d) {
            setState(() => _dragging = true);
            _updateFromDx(d.localPosition.dx, width, finish: false);
          },
          onHorizontalDragUpdate: (d) {
            _updateFromDx(d.localPosition.dx, width, finish: false);
          },
          onHorizontalDragEnd: (_) {
            setState(() => _dragging = false);
            widget.onChangeEnd(widget.value);
          },
          onHorizontalDragCancel: () {
            setState(() => _dragging = false);
          },
          child: SizedBox(
            height: 28,
            child: Stack(
              alignment: Alignment.centerLeft,
              clipBehavior: Clip.none,
              children: [
                // Base hairline rail.
                AnimatedContainer(
                  duration: const Duration(milliseconds: 140),
                  curve: Curves.easeOutCubic,
                  width: width,
                  height: trackH,
                  decoration: BoxDecoration(
                    color: Colors.white.withAlpha(42),
                    borderRadius: BorderRadius.circular(trackH),
                  ),
                ),
                // Luminous progress filament.
                AnimatedContainer(
                  duration: const Duration(milliseconds: 140),
                  curve: Curves.easeOutCubic,
                  width: math.max(0.0, width * frac),
                  height: trackH,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(trackH),
                    gradient: LinearGradient(
                      colors: [
                        _kPearlInk.withAlpha(220),
                        widget.accent,
                        _kChampagne,
                      ],
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: widget.accent.withAlpha(_dragging ? 130 : 72),
                        blurRadius: _dragging ? 12 : 6,
                      ),
                    ],
                  ),
                ),
                // Machined circular playhead dot.
                Positioned(
                  left: thumbLeft.clamp(0.0, math.max(0.0, width - thumbSize)),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 140),
                    curve: Curves.easeOutCubic,
                    width: thumbSize,
                    height: thumbSize,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: _kPearlInk,
                      border: Border.all(
                        color: widget.accent.withAlpha(_dragging ? 200 : 120),
                        width: _dragging ? 2.0 : 1.0,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withAlpha(140),
                          blurRadius: 6,
                          offset: const Offset(0, 1),
                        ),
                        BoxShadow(
                          color: widget.accent.withAlpha(_dragging ? 150 : 84),
                          blurRadius: _dragging ? 14 : 8,
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _GlassSkipDisc extends StatefulWidget {
  const _GlassSkipDisc({
    required this.svg,
    required this.semanticLabel,
    required this.onTap,
    this.compact = false,
  });

  final String svg;
  final String semanticLabel;
  final VoidCallback onTap;
  final bool compact;

  @override
  State<_GlassSkipDisc> createState() => _GlassSkipDiscState();
}

class _GlassSkipDiscState extends State<_GlassSkipDisc> {
  @override
  Widget build(BuildContext context) {
    final isMinx = context.tokens.isMinxM3e;
    final isPrev = widget.semanticLabel.toLowerCase().contains('prev');
    final w = widget.compact ? (isMinx ? 52.0 : 44.0) : (isMinx ? 64.0 : 52.0);
    final h = widget.compact ? 44.0 : 52.0;
    final radius = BorderRadius.circular(999);

    return RepaintBoundary(
      child: MinxM3eSpringTap(
        semanticLabel: widget.semanticLabel,
        pressedScale: 0.89,
        onTap: widget.onTap,
        child: ClipRRect(
          borderRadius: radius,
          child: BackdropFilter(
            filter: MinxM3ePlayerMotion.blurMedium,
            child: Container(
              width: w,
              height: h,
              decoration: BoxDecoration(
                borderRadius: radius,
                color: Colors.white.withAlpha(isMinx ? 24 : 16),
                border: Border.all(
                  color: Colors.white.withAlpha(40),
                  width: 0.8,
                ),
              ),
              child: Center(
                child: isMinx
                    ? Icon(
                        isPrev
                            ? Icons.skip_previous_rounded
                            : Icons.skip_next_rounded,
                        size: 28,
                        color: _kPearlInk,
                      )
                    : SvgPicture.string(
                        widget.svg,
                        width: 22,
                        height: 22,
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PearlPlayMedallion extends StatefulWidget {
  const _PearlPlayMedallion({
    required this.isPlaying,
    required this.isBuffering,
    required this.glowColor,
    required this.onTap,
    this.compact = false,
    this.ultraCompact = false,
  });

  final bool isPlaying;
  final bool isBuffering;
  final Color glowColor;
  final VoidCallback onTap;
  final bool compact;
  final bool ultraCompact;

  @override
  State<_PearlPlayMedallion> createState() => _PearlPlayMedallionState();
}

class _PearlPlayMedallionState extends State<_PearlPlayMedallion> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final size = widget.ultraCompact ? 54.0 : (widget.compact ? 62.0 : 74.0);
    if (context.tokens.isMinxM3e) {
      return MinxM3eExpressivePlayButton(
        isPlaying: widget.isPlaying,
        isBuffering: widget.isBuffering,
        width: widget.ultraCompact ? 62 : (widget.compact ? 70 : 82),
        height: widget.ultraCompact ? 52 : (widget.compact ? 60 : 70),
        iconSize: widget.ultraCompact ? 28 : (widget.compact ? 30 : 34),
        fillColor: const Color(0xFFF6F2EA),
        iconColor: _kObsidianInk,
        forceDark: true,
        onTap: widget.onTap,
      );
    }

    return Semantics(
      button: true,
      label: widget.isPlaying ? 'Pause' : 'Play',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => setState(() => _pressed = true),
        onTapUp: (_) {
          setState(() => _pressed = false);
          widget.onTap();
        },
        onTapCancel: () => setState(() => _pressed = false),
        child: AnimatedScale(
          scale: _pressed ? 0.91 : 1.0,
          duration: const Duration(milliseconds: 120),
          curve: Curves.easeOutCubic,
          child: Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Color(0xFFFFFFFF),
                  Color(0xFFF3EFE8),
                  Color(0xFFE4DDD1),
                ],
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withAlpha(115),
                  blurRadius: 24,
                  offset: const Offset(0, 10),
                ),
                BoxShadow(
                  color: widget.glowColor.withAlpha(widget.isPlaying ? 96 : 44),
                  blurRadius: 34,
                  spreadRadius: -2,
                ),
              ],
            ),
            child: Center(
              child: widget.isBuffering
                  ? const SizedBox(
                      width: 26,
                      height: 26,
                      child: CircularProgressIndicator(
                        color: _kObsidianInk,
                        strokeWidth: 2.3,
                      ),
                    )
                  : AnimatedSwitcher(
                      duration: const Duration(milliseconds: 160),
                      transitionBuilder: (child, anim) =>
                          ScaleTransition(scale: anim, child: child),
                      child: SvgPicture.string(
                        widget.isPlaying ? _kGlyphPause : _kGlyphPlay,
                        key: ValueKey<bool>(widget.isPlaying),
                        width: 28,
                        height: 28,
                      ),
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

class _FloatingConsoleDock extends StatelessWidget {
  const _FloatingConsoleDock({
    required this.accent,
    required this.fxActive,
    required this.onOpenLyrics,
    required this.onOpenFx,
    required this.onOpenStyle,
    required this.onOpenQueue,
    this.height = 54,
  });

  final Color accent;
  final bool fxActive;
  final VoidCallback onOpenLyrics;
  final VoidCallback onOpenFx;
  final VoidCallback onOpenStyle;
  final VoidCallback onOpenQueue;
  final double height;

  @override
  Widget build(BuildContext context) {
    final isMinx = context.tokens.isMinxM3e;
    final compact = height < 48;
    return RepaintBoundary(
      child: ClipRRect(
        borderRadius: BorderRadius.circular(28),
        child: BackdropFilter(
          filter: MinxM3ePlayerMotion.blurRich,
          child: Container(
            height: height,
            padding: const EdgeInsets.symmetric(horizontal: 6),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(28),
              border: Border.all(
                color: Colors.white.withAlpha(36),
                width: 0.85,
              ),
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  const Color(0xFF1D1A24).withAlpha(178),
                  const Color(0xFF0E0D13).withAlpha(196),
                ],
              ),
            ),
            child: Row(
              children: [
                _DockActionItem(
                  icon: isMinx
                      ? Icons.lyrics_rounded
                      : Icons.format_quote_rounded,
                  label: 'Lyrics',
                  compact: compact,
                  onTap: onOpenLyrics,
                ),
                _DockActionItem(
                  icon: isMinx
                      ? Icons.equalizer_rounded
                      : Icons.tune_rounded,
                  label: 'Sound',
                  showIndicatorDot: fxActive,
                  accent: accent,
                  compact: compact,
                  onTap: onOpenFx,
                ),
                _DockActionItem(
                  icon: Icons.style_rounded,
                  label: 'Style',
                  compact: compact,
                  onTap: onOpenStyle,
                ),
                _DockActionItem(
                  icon: Icons.queue_music_rounded,
                  label: 'Queue',
                  compact: compact,
                  onTap: onOpenQueue,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _DockActionItem extends StatefulWidget {
  const _DockActionItem({
    required this.icon,
    required this.label,
    required this.onTap,
    this.showIndicatorDot = false,
    this.accent = _kChampagne,
    this.compact = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool showIndicatorDot;
  final Color accent;
  final bool compact;

  @override
  State<_DockActionItem> createState() => _DockActionItemState();
}

class _DockActionItemState extends State<_DockActionItem> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final compact = widget.compact;
    return Expanded(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => setState(() => _pressed = true),
        onTapUp: (_) {
          setState(() => _pressed = false);
          HapticFeedback.selectionClick();
          widget.onTap();
        },
        onTapCancel: () => setState(() => _pressed = false),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          margin: EdgeInsets.symmetric(
            horizontal: 2,
            vertical: compact ? 2 : 4,
          ),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(22),
            color: _pressed ? Colors.white.withAlpha(24) : Colors.transparent,
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  Icon(
                    widget.icon,
                    size: compact ? 16 : 18,
                    color: widget.showIndicatorDot
                        ? _kChampagne
                        : _kPearlInk.withAlpha(196),
                  ),
                  if (widget.showIndicatorDot)
                    Positioned(
                      right: -3,
                      top: -1.5,
                      child: Container(
                        width: 5,
                        height: 5,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: widget.accent,
                          boxShadow: [
                            BoxShadow(
                              color: widget.accent.withAlpha(180),
                              blurRadius: 4,
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
              SizedBox(height: compact ? 1 : 2),
              Text(
                widget.label,
                maxLines: 1,
                style: TextStyle(
                  fontFamily: _kFontFamily,
                  color: widget.showIndicatorDot
                      ? _kChampagne.withAlpha(220)
                      : _kPearlInk.withAlpha(148),
                  fontSize: compact ? 9.0 : 9.5,
                  height: compact ? 1.05 : null,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.25,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
