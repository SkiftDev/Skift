import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/models/music_style.dart';
import '../../../core/audio/audio_output_service.dart';
import '../../../core/audio/skift_audio_controller.dart';
import '../../../core/models/audio_fx_state.dart';
import '../../../core/models/media_track.dart';
import '../../../core/providers/skift_providers.dart';
import '../../../core/theme/cover_color_extractor.dart';
import '../../../core/theme/skift_theme.dart';
import '../../../core/video/skift_video_controller.dart';
import '../../../shared/widgets/jigg_icon.dart';
import '../../../shared/widgets/marquee_text.dart';
import '../../../shared/widgets/minx_m3e_player_kit.dart';
import '../../../shared/widgets/track_artwork.dart';
import '../../visualizer/ncs_visualizer_state.dart';
import '../../visualizer/widgets/now_playing_ncs_stage.dart';
import 'connect_device_sheet.dart';
import 'quality_picker_sheet.dart';
import 'video_stage.dart';
import '../player_visibility.dart';
import 'waveform_scrubber.dart';
import 'waveform_page.dart';
import 'waveform_state.dart';

final ImageFilter _kImmersiveConsoleBlur =
    ImageFilter.blur(sigmaX: 6.5, sigmaY: 6.5);

/// Full-bleed Immersive Glass music player appearance:
/// - Full-screen soft-blurred album artwork backdrop with editorial dark vignette
/// - Sharp floating elevated cover sleeve (or Video / NCS stage)
/// - Frosted-glass lower deck containing track metadata, interactive waveform
///   scrubber, 5-button transport row, and quick-access studio chips
class ImmersiveGlassPlayerView extends ConsumerWidget {
  const ImmersiveGlassPlayerView({
    required this.track,
    required this.playback,
    required this.controller,
    required this.fx,
    required this.atmosphere,
    required this.accent,
    required this.isFav,
    required this.isVideoStageActive,
    required this.videoModeEnabled,
    required this.canPlayVideo,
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
    required this.onSelectSong,
    required this.onSelectVideo,
    this.onOpenArtist,
    super.key,
  });

  final MediaTrack track;
  final PlaybackState playback;
  final SkiftAudioController controller;
  final AudioFxState fx;
  final CoverAtmosphere atmosphere;
  final Color accent;
  final bool isFav;
  final bool isVideoStageActive;
  final bool videoModeEnabled;
  final bool canPlayVideo;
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
  final VoidCallback onSelectSong;
  final VoidCallback onSelectVideo;
  final VoidCallback? onOpenArtist;

  String _formatClock(Duration d) {
    final totalSec = d.inSeconds.clamp(0, 35999);
    final mins = totalSec ~/ 60;
    final secs = totalSec % 60;
    return '$mins:${secs.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final safeTop = MediaQuery.paddingOf(context).top;
    final safeBottom = MediaQuery.paddingOf(context).bottom;
    final tokens = context.tokens;
    final useWaveform = !tokens.isMinxM3e && !track.isLive;
    final wave = useWaveform ? ref.watch(waveformProvider).asData?.value : null;
    final cueKey = waveformCueKey(track);
    final cues = useWaveform
        ? ref.watch(waveformCuesProvider(cueKey))
        : const <int, String>{};
    final isMinimal = tokens.isMinimal;
    final effectiveAccent = isMinimal
        ? Colors.white
        : (atmosphere.isDefault
            ? accent
            : Color.lerp(atmosphere.glowColor, Colors.white, 0.35)!);

    return LayoutBuilder(
      builder: (context, constraints) {
        final fullW = constraints.maxWidth;
        final fullH = constraints.maxHeight;
        final isLandscape =
            (fullW > fullH && fullW >= 560) || fullW >= 720;
        final isWideLandscape = isLandscape && fullW >= 900;
        final isCompact = fullH < 700;
        final artSize = math.min(
          fullW * 0.72,
          (fullH - safeTop - safeBottom - (isCompact ? 345 : 390))
              .clamp(132.0, 296.0),
        );

        Widget buildHeroStage({
          required double stageW,
          required double stageH,
          required double stageArtSize,
        }) {
          return SizedBox(
            width: stageW,
            height: stageH,
            child: Center(
              child: isVideoStageActive
                  ? NowPlayingVideoStage(
                      key: ValueKey<String>(
                        'imm_video_${track.id}',
                      ),
                      track: track,
                      maxWidth: stageW,
                      maxHeight: stageH,
                      accent: effectiveAccent,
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
                  : ncsVisualizer.enabled
                      ? NowPlayingNcsStage(
                          key: const ValueKey<String>('imm_ncs'),
                          track: track,
                          maxWidth: stageW,
                          maxHeight: stageH,
                          onOpenSettings: onOpenVisualizerSettings,
                        )
                      : GestureDetector(
                          onDoubleTap: () => onToggleFavorite(showBurst: true),
                          child: Stack(
                            alignment: Alignment.center,
                            children: [
                              Container(
                                width: stageArtSize,
                                height: stageArtSize,
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(24),
                                  boxShadow: [
                                    BoxShadow(
                                      color: Colors.black.withAlpha(175),
                                      blurRadius: 34,
                                      offset: const Offset(0, 18),
                                    ),
                                  ],
                                ),
                                child: TrackArtwork(
                                  imageUrl: track.artworkUrl,
                                  localPath: track.localCoverPath,
                                  seed: track.accentSeed,
                                  size: stageArtSize,
                                  radius: 24,
                                  isLive: track.isLive,
                                ),
                              ),
                              IgnorePointer(
                                child: AnimatedOpacity(
                                  duration: const Duration(
                                    milliseconds: 180,
                                  ),
                                  opacity: showDoubleTapHeart ? 1 : 0,
                                  child: Container(
                                    width: 64,
                                    height: 64,
                                    decoration: BoxDecoration(
                                      color: Colors.black.withAlpha(155),
                                      shape: BoxShape.circle,
                                    ),
                                    child: Icon(
                                      Icons.favorite_rounded,
                                      color: effectiveAccent,
                                      size: 30,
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

        final consoleCard = ClipRRect(
          borderRadius: BorderRadius.circular(28),
          child: Stack(
            children: [
              // Static isolated frosted-glass surface behind foreground controls
              // so MarqueeText & WaveformScrubber ticks never re-run GPU blur.
              Positioned.fill(
                child: RepaintBoundary(
                  child: BackdropFilter(
                    filter: _kImmersiveConsoleBlur,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: Colors.white.withAlpha(18),
                        borderRadius: BorderRadius.circular(28),
                        border: Border.all(
                          color: Colors.white.withAlpha(36),
                          width: 0.9,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              Padding(
                padding: EdgeInsets.fromLTRB(
                  18,
                  isCompact ? 12 : 18,
                  18,
                  isCompact ? 10 : 16,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                              // Title, artist & favorite button
                              Row(
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        MarqueeText(
                                          context.musicTitle(track.title),
                                          key: const Key(
                                            'now_playing_track_title',
                                          ),
                                          style: context.text.titleLarge
                                              ?.copyWith(
                                            fontSize: isCompact ? 19 : 21,
                                            fontWeight: FontWeight.w700,
                                            color: Colors.white,
                                            height: 1.2,
                                          ),
                                        ),
                                        const SizedBox(height: 3),
                                        GestureDetector(
                                          behavior: HitTestBehavior.opaque,
                                          onTap: onOpenArtist,
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Flexible(
                                                child: MarqueeText(
                                                  context.musicArtist(track.artist),
                                                  key: const Key(
                                                    'now_playing_track_artist',
                                                  ),
                                                  style: context.text.bodyMedium
                                                      ?.copyWith(
                                                    fontSize: 13.5,
                                                    color: Colors.white
                                                        .withAlpha(178),
                                                  ),
                                                ),
                                              ),
                                              if (onOpenArtist != null) ...[
                                                const SizedBox(width: 4),
                                                Icon(
                                                  Icons.chevron_right_rounded,
                                                  size: 15,
                                                  color: Colors.white
                                                      .withAlpha(155),
                                                ),
                                              ],
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Semantics(
                                    button: true,
                                    label: isFav
                                        ? 'Remove from favorites'
                                        : 'Add to favorites',
                                    child: JiggTapRegion(
                                      child: GestureDetector(
                                        key: const Key(
                                          'now_playing_heart_button',
                                        ),
                                        behavior: HitTestBehavior.opaque,
                                        onTap: () => onToggleFavorite(),
                                        child: Padding(
                                          padding: const EdgeInsets.all(6),
                                          child: SuperHeartJigg(
                                            isLiked: isFav,
                                            burstColor: effectiveAccent,
                                            child: Icon(
                                              isFav
                                                  ? Icons.favorite_rounded
                                                  : Icons
                                                      .favorite_border_rounded,
                                              size: 24,
                                              color: isFav
                                                  ? effectiveAccent
                                                  : Colors.white.withAlpha(220),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),

                              SizedBox(height: isCompact ? 10 : 14),

                              // Waveform Scrubber
                              RepaintBoundary(
                                child: ValueListenableBuilder<Duration>(
                                  valueListenable: PlayerVisibility.positionOf(
                                    context,
                                    controller.positionListenable,
                                  ),
                                  builder: (context, livePos, _) {
                                  final totalMs =
                                      playback.duration.inMilliseconds;
                                  final progress = totalMs > 0
                                      ? (livePos.inMilliseconds / totalMs)
                                          .clamp(0.0, 1.0)
                                      : 0.0;
                                  return Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      if (tokens.isMinxM3e)
                                        MinxM3eWavyScrubber(
                                          key: const Key(
                                            'immersive_wavy_scrubber',
                                          ),
                                          progress: progress,
                                          isPlaying: playback.isPlaying,
                                          reduceMotion: ref.watch(
                                            appSettingsProvider.select(
                                              (s) => s.reduceMotion,
                                            ),
                                          ),
                                          isLive: track.isLive,
                                          accent: effectiveAccent,
                                          trackColor:
                                              Colors.white.withAlpha(96),
                                          forceDark: true,
                                          height: isCompact ? 26 : 30,
                                          onSeekFraction: (f) {
                                            if (totalMs > 0) {
                                              unawaited(
                                                controller.seek(
                                                  Duration(
                                                    milliseconds:
                                                        (totalMs * f).round(),
                                                  ),
                                                ),
                                              );
                                            }
                                          },
                                        )
                                      else
                                        WaveformScrubber(
                                          key: ValueKey(cueKey),
                                          progress: progress,
                                          data: wave,
                                          cues: cues,
                                          onLongPress: () => WaveformPage.show(context),
                                          isLive: track.isLive,
                                          duration: playback.duration,
                                          accentColor: effectiveAccent,
                                          height: isCompact ? 34 : 42,
                                          compact: true,
                                          forceDark: true,
                                          onSeekFraction: (f) {
                                            if (totalMs > 0) {
                                              unawaited(
                                                controller.seek(
                                                  Duration(
                                                    milliseconds:
                                                        (totalMs * f).round(),
                                                  ),
                                                ),
                                              );
                                            }
                                          },
                                        ),
                                      const SizedBox(height: 6),
                                      Row(
                                        children: [
                                          Text(
                                            track.isLive
                                                ? 'ON AIR'
                                                : _formatClock(livePos),
                                            style: SkiftTheme.mono(
                                              color:
                                                  Colors.white.withAlpha(168),
                                              size: 11,
                                            ),
                                          ),
                                          const Spacer(),
                                          Builder(
                                            builder: (context) {
                                              final showTotal = ref.watch(
                                                appSettingsProvider.select(
                                                  (s) =>
                                                      s.playerShowTotalDuration,
                                                ),
                                              );
                                              final remSec = (playback
                                                          .duration.inSeconds -
                                                      livePos.inSeconds)
                                                  .clamp(0, 35999);
                                              final rightText = track.isLive
                                                  ? 'LIVE'
                                                  : (showTotal
                                                      ? _formatClock(
                                                          playback.duration,
                                                        )
                                                      : '-${_formatClock(Duration(seconds: remSec))}');
                                              return GestureDetector(
                                                key: const Key(
                                                  'immersive_duration_toggle',
                                                ),
                                                behavior:
                                                    HitTestBehavior.opaque,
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
                                                child: Text(
                                                  rightText,
                                                  style: SkiftTheme.mono(
                                                    color: Colors.white
                                                        .withAlpha(168),
                                                    size: 11,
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
                              ),

                              SizedBox(height: isCompact ? 10 : 14),

                              // Transport Row
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  if (tokens.isMinxM3e) ...[
                                    MinxM3eTonalIconButton(
                                      key: const Key(
                                        'now_playing_shuffle_button',
                                      ),
                                      size: 40,
                                      iconSize: 20,
                                      icon: Icons.shuffle_rounded,
                                      active: playback.isShuffled,
                                      accent: effectiveAccent,
                                      forceDark: true,
                                      semanticLabel: playback.isShuffled
                                          ? 'Disable shuffle'
                                          : 'Enable shuffle',
                                      onTap: controller.toggleShuffle,
                                    ),
                                    MinxM3eExpressiveSkipButton(
                                      key: const Key('now_playing_prev_button'),
                                      width: 54,
                                      height: 48,
                                      iconSize: 27,
                                      icon: Icons.skip_previous_rounded,
                                      accent: effectiveAccent,
                                      forceDark: true,
                                      semanticLabel: 'Previous track',
                                      onTap: () {
                                        HapticFeedback.selectionClick();
                                        controller.skipPrevious();
                                      },
                                    ),
                                    MinxM3eExpressivePlayButton(
                                      key: const Key('now_playing_play_pause'),
                                      isPlaying: playback.isPlaying,
                                      isBuffering: playback.isBuffering,
                                      width: 68,
                                      height: 58,
                                      iconSize: 31,
                                      fillColor: Colors.white,
                                      iconColor: const Color(0xFF121017),
                                      forceDark: true,
                                      onTap: () {
                                        HapticFeedback.mediumImpact();
                                        controller.togglePlayPause();
                                      },
                                    ),
                                    MinxM3eExpressiveSkipButton(
                                      key: const Key('now_playing_next_button'),
                                      width: 54,
                                      height: 48,
                                      iconSize: 27,
                                      icon: Icons.skip_next_rounded,
                                      accent: effectiveAccent,
                                      forceDark: true,
                                      semanticLabel: 'Next track',
                                      onTap: () {
                                        HapticFeedback.selectionClick();
                                        controller.skipNext();
                                      },
                                    ),
                                    MinxM3eTonalIconButton(
                                      key: const Key(
                                        'now_playing_repeat_button',
                                      ),
                                      size: 40,
                                      iconSize: 20,
                                      icon: playback.repeatMode ==
                                              PlaybackRepeatMode.one
                                          ? Icons.repeat_one_rounded
                                          : Icons.repeat_rounded,
                                      active: playback.repeatMode !=
                                          PlaybackRepeatMode.off,
                                      accent: effectiveAccent,
                                      forceDark: true,
                                      badge: switch (playback.repeatMode) {
                                        PlaybackRepeatMode.off => null,
                                        PlaybackRepeatMode.all => 'ALL',
                                        PlaybackRepeatMode.one => '1',
                                      },
                                      badgeIsOne: playback.repeatMode ==
                                          PlaybackRepeatMode.one,
                                      semanticLabel: switch (
                                          playback.repeatMode) {
                                        PlaybackRepeatMode.off => 'Repeat off',
                                        PlaybackRepeatMode.all => 'Repeat all',
                                        PlaybackRepeatMode.one => 'Repeat one',
                                      },
                                      onTap: controller.cycleRepeatMode,
                                    ),
                                  ] else ...[
                                  JiggTapRegion(
                                    child: IconButton(
                                      key: const Key(
                                        'now_playing_shuffle_button',
                                      ),
                                      onPressed: () {
                                        HapticFeedback.selectionClick();
                                        controller.toggleShuffle();
                                      },
                                      icon: JiggAnimatedChild(
                                        motion: JiggMotion.spinSpring,
                                        child: Icon(
                                          Icons.shuffle_rounded,
                                          size: 21,
                                          color: playback.isShuffled
                                              ? effectiveAccent
                                              : Colors.white.withAlpha(200),
                                        ),
                                      ),
                                    ),
                                  ),
                                  JiggTapRegion(
                                    child: IconButton(
                                      key: const Key('now_playing_prev_button'),
                                      onPressed: () {
                                        HapticFeedback.selectionClick();
                                        controller.skipPrevious();
                                      },
                                      icon: const JiggAnimatedChild(
                                        motion: JiggMotion.elasticPop,
                                        child: Icon(
                                          Icons.skip_previous_rounded,
                                          size: 32,
                                          color: Colors.white,
                                        ),
                                      ),
                                    ),
                                  ),
                                  Semantics(
                                    button: true,
                                    label:
                                        playback.isPlaying ? 'Pause' : 'Play',
                                    child: JiggTapRegion(
                                      child: GestureDetector(
                                        key: const Key('now_playing_play_pause'),
                                        onTap: () {
                                          HapticFeedback.mediumImpact();
                                          controller.togglePlayPause();
                                        },
                                        child: Container(
                                          width: 58,
                                          height: 58,
                                          decoration: BoxDecoration(
                                            color: Colors.white,
                                            shape: BoxShape.circle,
                                            boxShadow: [
                                              BoxShadow(
                                                color: Colors.black
                                                    .withAlpha(105),
                                                blurRadius: 16,
                                                offset: const Offset(0, 6),
                                              ),
                                            ],
                                          ),
                                          child: Center(
                                            child: playback.isBuffering
                                                ? const SizedBox(
                                                    width: 22,
                                                    height: 22,
                                                    child:
                                                        CircularProgressIndicator(
                                                      strokeWidth: 2.2,
                                                      color: Color(0xFF141219),
                                                    ),
                                                  )
                                                : JiggAnimatedChild(
                                                    motion:
                                                        JiggMotion.elasticPop,
                                                    child: Icon(
                                                      playback.isPlaying
                                                          ? Icons.pause_rounded
                                                          : Icons
                                                              .play_arrow_rounded,
                                                      size: 31,
                                                      color: const Color(
                                                        0xFF121017,
                                                      ),
                                                    ),
                                                  ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                  JiggTapRegion(
                                    child: IconButton(
                                      key: const Key('now_playing_next_button'),
                                      onPressed: () {
                                        HapticFeedback.selectionClick();
                                        controller.skipNext();
                                      },
                                      icon: const JiggAnimatedChild(
                                        motion: JiggMotion.elasticPop,
                                        child: Icon(
                                          Icons.skip_next_rounded,
                                          size: 32,
                                          color: Colors.white,
                                        ),
                                      ),
                                    ),
                                  ),
                                  Semantics(
                                    button: true,
                                    label: switch (playback.repeatMode) {
                                      PlaybackRepeatMode.off => 'Repeat off',
                                      PlaybackRepeatMode.all => 'Repeat all',
                                      PlaybackRepeatMode.one => 'Repeat one',
                                    },
                                    child: JiggTapRegion(
                                      child: GestureDetector(
                                        key: const Key(
                                          'now_playing_repeat_button',
                                        ),
                                        behavior: HitTestBehavior.opaque,
                                        onTap: () {
                                          HapticFeedback.selectionClick();
                                          controller.cycleRepeatMode();
                                        },
                                        child: SizedBox(
                                          width: 44,
                                          height: 44,
                                          child: Stack(
                                            clipBehavior: Clip.none,
                                            alignment: Alignment.center,
                                            children: [
                                              JiggAnimatedChild(
                                                motion: JiggMotion.fullSpin,
                                                child: Icon(
                                                  Icons.repeat_rounded,
                                                  size: 22,
                                                  color: playback.repeatMode ==
                                                          PlaybackRepeatMode.off
                                                      ? Colors.white
                                                          .withAlpha(200)
                                                      : (playback.repeatMode ==
                                                              PlaybackRepeatMode
                                                                  .one
                                                          ? Colors.white
                                                          : effectiveAccent),
                                                ),
                                              ),
                                            if (playback.repeatMode !=
                                                PlaybackRepeatMode.off)
                                              Positioned(
                                                top: 4,
                                                right: 0,
                                                child: Container(
                                                  constraints: BoxConstraints(
                                                    minWidth: playback
                                                                .repeatMode ==
                                                            PlaybackRepeatMode
                                                                .one
                                                        ? 14
                                                        : 21,
                                                    minHeight: 13,
                                                  ),
                                                  padding: EdgeInsets.symmetric(
                                                    horizontal: playback
                                                                .repeatMode ==
                                                            PlaybackRepeatMode
                                                                .one
                                                        ? 3.8
                                                        : 3.5,
                                                    vertical: 1.0,
                                                  ),
                                                  alignment: Alignment.center,
                                                  decoration: BoxDecoration(
                                                    color: playback
                                                                .repeatMode ==
                                                            PlaybackRepeatMode
                                                                .one
                                                        ? const Color(
                                                            0xFFFFE5BC,
                                                          )
                                                        : effectiveAccent,
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                      playback.repeatMode ==
                                                              PlaybackRepeatMode
                                                                  .one
                                                          ? 999
                                                          : 4.5,
                                                    ),
                                                    border: playback
                                                                .repeatMode ==
                                                            PlaybackRepeatMode
                                                                .one
                                                        ? Border.all(
                                                            color: Colors.white
                                                                .withAlpha(215),
                                                            width: 0.6,
                                                          )
                                                        : null,
                                                    boxShadow: [
                                                      BoxShadow(
                                                        color: Colors.black
                                                            .withAlpha(165),
                                                        blurRadius: 4,
                                                        offset:
                                                            const Offset(0, 1),
                                                      ),
                                                    ],
                                                  ),
                                                  child: Text(
                                                    playback.repeatMode ==
                                                            PlaybackRepeatMode
                                                                .one
                                                        ? '1'
                                                        : 'ALL',
                                                    textAlign: TextAlign.center,
                                                    style: SkiftTheme.mono(
                                                      color: SkiftPalette
                                                          .deepPlumInk,
                                                      size: playback
                                                                  .repeatMode ==
                                                              PlaybackRepeatMode
                                                                  .one
                                                          ? 8.6
                                                          : 7.2,
                                                      weight: FontWeight.w900,
                                                      letterSpacing: playback
                                                                  .repeatMode ==
                                                              PlaybackRepeatMode
                                                                  .one
                                                          ? 0.0
                                                          : 0.25,
                                                    ).copyWith(height: 1.0),
                                                  ),
                                                ),
                                              ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                  ),
                                  ],
                                ],
                              ),

                              const SizedBox(height: 10),

                              // Bottom Action Chips Row
                              FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    _ImmersiveChip(
                                      key: const Key('now_playing_lyrics_button'),
                                      icon: Icons.lyrics_outlined,
                                      label: 'Lyrics',
                                      onTap: onOpenLyrics,
                                    ),
                                    const SizedBox(width: 8),
                                    _ImmersiveChip(
                                      key: const Key('now_playing_fx_button'),
                                      icon: Icons.equalizer_rounded,
                                      label: 'FX',
                                      active:
                                          fx.activeMacro != VibeMacro.original,
                                      accent: effectiveAccent,
                                      onTap: onOpenFx,
                                    ),
                                    const SizedBox(width: 8),
                                    _ImmersiveChip(
                                      key: const Key('now_playing_queue_button'),
                                      icon: Icons.queue_music_rounded,
                                      label: 'Queue',
                                      onTap: onOpenQueue,
                                    ),
                                    const SizedBox(width: 8),
                                    Consumer(
                                      builder: (context, ref, _) {
                                        final isExternalOutput = ref.watch(
                                          audioOutputProvider.select(
                                            (o) => o.isExternalActive,
                                          ),
                                        );
                                        return _ImmersiveChip(
                                          key: const Key(
                                            'now_playing_audio_output_button',
                                          ),
                                          icon: Icons.speaker_group_rounded,
                                          label: 'Output',
                                          active: isExternalOutput,
                                          accent: context.tokens.isMinimal
                                              ? context.tokens
                                                  .resolvedMinimalAudioOutputColor(
                                                  Brightness.dark,
                                                )
                                              : effectiveAccent,
                                          onTap: () {
                                            HapticFeedback.selectionClick();
                                            ConnectDeviceSheet.show(context);
                                          },
                                        );
                                      },
                                    ),
                                    const SizedBox(width: 8),
                                    _ImmersiveChip(
                                      key: const Key(
                                        'now_playing_quality_button',
                                      ),
                                      icon: Icons.high_quality_outlined,
                                      label: playback.activeStream?.compactBadge ??
                                          fx.quality.shortLabel,
                                      onTap: () {
                                        HapticFeedback.selectionClick();
                                        QualityPickerSheet.show(context);
                                      },
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  );

        final topBar = SizedBox(
          height: isLandscape ? 34 : 38,
          child: Stack(
            alignment: Alignment.center,
            children: [
              Align(
                alignment: Alignment.centerLeft,
                child: _GlassCircleButton(
                  key: const Key('now_playing_collapse_button'),
                  semanticLabel: 'Minimize Player',
                  onTap: onDismiss,
                  child: const Icon(
                    Icons.keyboard_arrow_down_rounded,
                    size: 22,
                    color: Colors.white,
                  ),
                ),
              ),
              if (videoModeEnabled)
                Align(
                  alignment: Alignment.center,
                  child: YtSongVideoTogglePill(
                    key: const Key('now_playing_song_video_toggle'),
                    mode: isVideoStageActive
                        ? PlayerMediaMode.video
                        : PlayerMediaMode.song,
                    isDark: true,
                    accent: effectiveAccent,
                    videoAvailable: canPlayVideo,
                    compact: true,
                    onSelectSong: onSelectSong,
                    onSelectVideo: onSelectVideo,
                  ),
                ),
              Align(
                alignment: Alignment.centerRight,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _GlassCircleButton(
                      key: const Key('immersive_player_appearance_button'),
                      semanticLabel: 'Player appearance',
                      onTap: onOpenAppearancePicker,
                      child: const Icon(
                        Icons.style_rounded,
                        size: 17,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(width: 8),
                    _GlassCircleButton(
                      key: const Key('now_playing_more_button'),
                      semanticLabel: 'Track options',
                      onTap: onOpenMore,
                      child: const Icon(
                        Icons.more_vert_rounded,
                        size: 18,
                        color: Colors.white,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );

        return Stack(
          key: const Key('immersive_glass_player_root'),
          fit: StackFit.expand,
          children: [
            // 0. Full-bleed blurred album artwork backdrop (blur runs INSIDE
            //    FittedBox on the 120x120 cover rather than at full-screen
            //    resolution: identical soft look, ~98% less GPU/VRAM cost)
            Positioned.fill(
              child: RepaintBoundary(
                child: Builder(
                  builder: (_) {
                    final blurredArt = ClipRect(
                      child: Transform.scale(
                        scale: 1.18,
                        child: FittedBox(
                          fit: BoxFit.cover,
                          clipBehavior: Clip.hardEdge,
                          child: ImageFiltered(
                            imageFilter: ImageFilter.blur(
                              sigmaX: 5.0,
                              sigmaY: 5.0,
                              tileMode: TileMode.clamp,
                            ),
                            child: TrackArtwork(
                              imageUrl: track.artworkUrl,
                              localPath: track.localCoverPath,
                              seed: track.accentSeed,
                              size: 120,
                              radius: 0,
                              isLive: track.isLive,
                              disableOuterClip: true,
                            ),
                          ),
                        ),
                      ),
                    );
                    if (!isMinimal) return blurredArt;
                    return ColorFiltered(
                      colorFilter: const ColorFilter.matrix(<double>[
                        0.2126, 0.7152, 0.0722, 0, 0,
                        0.2126, 0.7152, 0.0722, 0, 0,
                        0.2126, 0.7152, 0.0722, 0, 0,
                        0, 0, 0, 1, 0,
                      ]),
                      child: blurredArt,
                    );
                  },
                ),
              ),
            ),

            // Editorial scrim & subtle cover aura gradient for rock-solid readability
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Colors.black.withAlpha(isMinimal ? 142 : 115),
                      Colors.black.withAlpha(isMinimal ? 168 : 142),
                      isMinimal
                          ? const Color(0xF2070709)
                          : const Color(0xEC08070C),
                    ],
                    stops: const [0.0, 0.45, 1.0],
                  ),
                ),
              ),
            ),

            // Main responsive layout (2-pane split in landscape, vertical in portrait)
            SafeArea(
              bottom: false,
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  isWideLandscape ? 28 : 18,
                  isLandscape ? 6 : 8,
                  isWideLandscape ? 28 : 18,
                  math.max(isLandscape ? 8.0 : 14.0, safeBottom + 8.0),
                ),
                child: Column(
                  children: [
                    topBar,
                    if (isLandscape)
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: LayoutBuilder(
                            builder: (context, bodyBox) {
                              final leftFlex = isWideLandscape ? 46 : 44;
                              final rightFlex = 100 - leftFlex;
                              final gap = isWideLandscape ? 24.0 : 16.0;
                              final leftW = (bodyBox.maxWidth - gap) *
                                  (leftFlex / 100.0);
                              final stageW =
                                  (leftW - 8.0).clamp(120.0, 380.0);
                              final stageH =
                                  (bodyBox.maxHeight - 8.0).clamp(120.0, 380.0);
                              final stageArt = math.min(stageW, stageH);

                              return Row(
                                key: const Key('immersive_landscape_layout'),
                                crossAxisAlignment: CrossAxisAlignment.center,
                                children: [
                                  Expanded(
                                    flex: leftFlex,
                                    child: Center(
                                      child: buildHeroStage(
                                        stageW: stageW,
                                        stageH: stageH,
                                        stageArtSize: stageArt,
                                      ),
                                    ),
                                  ),
                                  SizedBox(width: gap),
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
                                                  child: consoleCard,
                                                ),
                                              ),
                                            );
                                          },
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              );
                            },
                          ),
                        ),
                      )
                    else ...[
                      const Spacer(flex: 2),
                      buildHeroStage(
                        stageW: fullW - 36,
                        stageH: artSize,
                        stageArtSize: artSize,
                      ),
                      const Spacer(flex: 2),
                      consoleCard,
                    ],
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

class _GlassCircleButton extends StatelessWidget {
  const _GlassCircleButton({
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
        child: MinxM3eSpringTap(
          semanticLabel: semanticLabel,
          onTap: () {
            HapticFeedback.selectionClick();
            onTap();
          },
          child: Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: Colors.white.withAlpha(28),
              borderRadius: BorderRadius.circular(15),
              border: Border.all(
                color: Colors.white.withAlpha(42),
                width: 0.85,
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
      child: JiggTapRegion(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () {
            HapticFeedback.selectionClick();
            onTap();
          },
          child: Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: Colors.white.withAlpha(24),
              shape: BoxShape.circle,
              border: Border.all(
                color: Colors.white.withAlpha(38),
                width: 0.85,
              ),
            ),
            child: Center(
              child: JiggAnimatedChild(
                motion: JiggMotion.elasticPop,
                child: child,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ImmersiveChip extends StatelessWidget {
  const _ImmersiveChip({
    required this.icon,
    required this.label,
    required this.onTap,
    this.active = false,
    this.accent,
    super.key,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool active;
  final Color? accent;

  @override
  Widget build(BuildContext context) {
    final tint = active && accent != null ? accent! : Colors.white.withAlpha(215);
    if (context.tokens.isMinxM3e) {
      return RepaintBoundary(
        child: MinxM3eSpringTap(
          semanticLabel: label,
          onTap: () {
            HapticFeedback.selectionClick();
            onTap();
          },
          child: AnimatedContainer(
            duration: MinxM3ePlayerMotion.fast,
            curve: MinxM3ePlayerMotion.emphasizedDecelerate,
            padding: const EdgeInsets.symmetric(horizontal: 11.5, vertical: 6.5),
            decoration: BoxDecoration(
              color: active && accent != null
                  ? accent!.withAlpha(42)
                  : Colors.white.withAlpha(18),
              borderRadius: BorderRadius.circular(active ? 999 : 14),
              border: Border.all(
                color: active && accent != null
                    ? accent!.withAlpha(128)
                    : Colors.white.withAlpha(32),
                width: 0.8,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 15, color: tint),
                const SizedBox(width: 5),
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 11.2,
                    fontWeight: FontWeight.w700,
                    color: tint,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }
    return JiggTapRegion(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: active && accent != null
                ? accent!.withAlpha(34)
                : Colors.white.withAlpha(14),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: active && accent != null
                  ? accent!.withAlpha(120)
                  : Colors.white.withAlpha(26),
              width: 0.8,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              JiggAnimatedChild(
                motion: jiggMotionForIconData(icon),
                child: Icon(icon, size: 14, color: tint),
              ),
              const SizedBox(width: 4),
              Text(
                label,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: tint,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
