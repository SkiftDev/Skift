import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/models/music_style.dart';
import '../../../core/audio/audio_engine_ffi.dart';
import '../../../core/audio/audio_output_service.dart';
import '../../../core/audio/skift_audio_controller.dart';
import '../../../core/models/audio_fx_state.dart';
import '../../../core/models/media_track.dart';
import '../../../core/providers/skift_providers.dart';
import '../../../core/theme/cover_color_extractor.dart';
import '../../../core/theme/skift_theme.dart';
import '../../../shared/widgets/inline_svg_icons.dart';
import '../../../shared/widgets/jigg_icon.dart';
import '../../../shared/widgets/marquee_text.dart';
import '../../../shared/widgets/minx_m3e_player_kit.dart';
import '../../../shared/widgets/track_artwork.dart';
import '../../../shared/widgets/tyfs_icons.dart';
import 'connect_device_sheet.dart';
import 'mixify_track_fade.dart';
import 'quality_picker_sheet.dart';

/// Apple Music × YT Music hybrid control deck for Classic player's **Mixify**
/// style:
/// - Title & artist sitting cleanly in the cover-to-blur transition zone,
///   flanked by naked Favorite + More actions.
/// - Thick pill-shaped Apple Music progress scrubber (no thumb dot) with
///   elapsed, centered quality/lossless badge, and remaining timestamps.
/// - Iconic borderless white Apple Music transport (Prev · Play/Pause · Next)
///   flanked by subtle YT Shuffle & Repeat toggles.
/// - Real interactive Apple Music pill volume slider.
/// - Spacious borderless bottom icon bar (Lyrics · Audio Output · FX · Queue).
class MixifyControlsSection extends ConsumerWidget {
  const MixifyControlsSection({
    required this.track,
    required this.playback,
    required this.controller,
    required this.fx,
    required this.positionListenable,
    required this.isFav,
    required this.accent,
    required this.showFormatBadges,
    required this.onToggleFavorite,
    required this.onOpenArtist,
    required this.onOpenLyrics,
    required this.onOpenFx,
    required this.onOpenQueue,
    this.lyricsModeActive = false,
    this.landscape = false,
    this.compact = false,
    this.showMiniArtwork = false,
    this.horizontalPadding,
    this.availableHeight,
    this.fade,
    this.animationsEnabled = true,
    this.adaptiveThemeEnabled = false,
    this.atmosphere = CoverAtmosphere.defaultObsidian,
    this.oldPalette,
    this.newPalette,
    this.morphProgress,
    this.inkColor,
    super.key,
  });

  final MediaTrack track;
  final TrackCrossfade? fade;
  final bool animationsEnabled;
  final bool adaptiveThemeEnabled;
  final CoverAtmosphere atmosphere;
  final CoverButtonPalette? oldPalette;
  final CoverButtonPalette? newPalette;
  final ValueListenable<double>? morphProgress;
  final Color? inkColor;
  final PlaybackState playback;
  final SkiftAudioController controller;
  final AudioFxState fx;
  final ValueListenable<Duration> positionListenable;
  final bool isFav;
  final Color accent;
  final bool showFormatBadges;
  final bool lyricsModeActive;
  final bool landscape;
  final bool compact;
  final bool showMiniArtwork;
  final double? horizontalPadding;
  final double? availableHeight;
  final VoidCallback onToggleFavorite;
  final VoidCallback onOpenArtist;
  final VoidCallback onOpenLyrics;
  final VoidCallback onOpenFx;
  final VoidCallback onOpenQueue;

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
  Widget build(BuildContext context, WidgetRef ref) {
    final showTotal = ref.watch(
      appSettingsProvider.select((s) => s.playerShowTotalDuration),
    );
    final reduceMotion = ref.watch(
      appSettingsProvider.select((s) => s.reduceMotion),
    );
    final isExternalOutput = ref.watch(
      audioOutputProvider.select((o) => o.isExternalActive),
    );
    ref.watch(
      audioEngineProvider.select(
        (t) => (
          t.codecName,
          t.sourceSampleRate,
          t.sourceBitDepth,
          t.sourceChannels,
          t.bitrateKbps,
        ),
      ),
    );
    final audioTelemetry = ref.read(audioEngineProvider);
    final qualityBadge = formatDynamicAudioSpecRow(
      audioTelemetry,
      activeStream: playback.activeStream,
      track: track,
      quality: fx.quality,
    );
    final fxActive = fx.activeMacro != VibeMacro.original ||
        (!fx.masterBypass && fx.activeModuleCount > 0);
    final totalMs = playback.duration.inMilliseconds;
    final origin = _resolveOrigin(context);

    final expressive = context.tokens.isMaterial3Expressive;
    final scheme = context.tokens.minxM3eColorScheme;
    final h = availableHeight ?? MediaQuery.sizeOf(context).height;
    final isUltraCompact = landscape && (h < 340);
    final isCompactLandscape = landscape && (compact || h < 480);

    final hPad = horizontalPadding ?? (landscape ? 0.0 : 24.0);
    final titleFontSize = isUltraCompact
        ? 17.0
        : (isCompactLandscape
            ? 19.0
            : (landscape ? 22.5 : (expressive ? 24.0 : 21.5)));
    final artistFontSize = isUltraCompact
        ? 13.0
        : (isCompactLandscape ? 14.2 : (landscape ? 16.0 : 16.0));
    final heartSize =
        isUltraCompact ? 20.0 : (isCompactLandscape ? 22.0 : 24.0);
    final miniArtSize = isUltraCompact ? 38.0 : 44.0;
    final titleToScrubberGap =
        isUltraCompact ? 10.0 : (isCompactLandscape ? 12.0 : 18.0);
    final scrubberTrackH =
        isUltraCompact ? 5.5 : (isCompactLandscape ? 6.0 : 7.0);
    final scrubberToLabelsGap =
        isUltraCompact ? 4.0 : (isCompactLandscape ? 5.5 : 8.0);
    final labelsToTransportGap =
        isUltraCompact ? 8.0 : (isCompactLandscape ? 12.0 : 22.0);
    final shuffleRepeatSize =
        isUltraCompact ? 18.0 : (isCompactLandscape ? 19.0 : 20.0);
    final prevNextTapSize =
        isUltraCompact ? 40.0 : (isCompactLandscape ? 44.0 : 48.0);
    final prevNextIconSize =
        isUltraCompact ? 30.0 : (isCompactLandscape ? 34.0 : 38.0);
    final playTapSize =
        isUltraCompact ? 48.0 : (isCompactLandscape ? 54.0 : 62.0);
    final playIconSize =
        isUltraCompact ? 40.0 : (isCompactLandscape ? 46.0 : 52.0);
    final transportToVolumeGap =
        isUltraCompact ? 8.0 : (isCompactLandscape ? 12.0 : 24.0);
    final volumeIconSize =
        isUltraCompact ? 16.0 : (isCompactLandscape ? 17.0 : 18.0);
    final volumeTrackH =
        isUltraCompact ? 5.5 : (isCompactLandscape ? 6.0 : 6.5);
    final volumeToUtilityGap =
        isUltraCompact ? 6.0 : (isCompactLandscape ? 10.0 : 18.0);
    final utilityTapSize =
        isUltraCompact ? 34.0 : (isCompactLandscape ? 38.0 : 40.0);
    final utilityIconScale =
        isUltraCompact ? 0.88 : (isCompactLandscape ? 0.94 : 1.0);
    final utilityToOriginGap =
        isUltraCompact ? 4.0 : (isCompactLandscape ? 7.0 : 12.0);
    final showOriginPill = !isUltraCompact || h >= 310;

    final resolvedNewPalette = newPalette ?? atmosphere.toButtonPalette();
    final resolvedOldPalette = oldPalette ?? resolvedNewPalette;

    Widget buildWithMorphProgress(double t) {
      final palette = adaptiveThemeEnabled
          ? CoverButtonPalette.lerp(resolvedOldPalette, resolvedNewPalette, t)
          : null;
      final primaryText = palette?.primaryText ?? Colors.white;
      final secondaryText = palette?.secondaryText ?? Colors.white;
      final heroBtn = palette?.ink ?? Colors.white;
      final activeBtn = palette?.accent ??
          (expressive
              ? Color(scheme.darkAccent)
              : (accent.computeLuminance() < 0.30 ? Colors.white : accent));
      final mutedBtn = palette?.mutedInk ?? Colors.white;
      final surfaceBtn = palette?.surface ?? Colors.white;
      final onActivePill = palette?.onAccent ??
          (expressive ? Color(scheme.darkOnAccent) : const Color(0xFF1A1D24));
      final iconShadows = adaptiveThemeEnabled
          ? const <Shadow>[
              Shadow(
                color: Color(0x88000000),
                blurRadius: 10,
                offset: Offset(0, 1),
              ),
            ]
          : null;

      final glass = MinxTransportColors.glass(
        activeBtn,
        onActivePill,
        primaryText,
        palette?.scrimBottom ?? atmosphere.darkBottom,
      );
      final selectedInk = expressive ? glass.icon(true) : onActivePill;
      final actionInk = expressive
          ? primaryText
          : mutedBtn.withAlpha(adaptiveThemeEnabled ? 232 : 210);

      Widget skipButton(bool previous) => Expanded(
            flex: 2,
            child: MinxM3eExpressiveSkipButton(
              key: Key(previous
                  ? 'now_playing_prev_button'
                  : 'now_playing_next_button'),
              semanticLabel: previous ? 'Previous track' : 'Next track',
              icon: previous
                  ? Icons.skip_previous_rounded
                  : Icons.skip_next_rounded,
              height: playTapSize,
              forceDark: true,
              fillColor: glass.fill(false),
              iconColor: primaryText,
              iconSize: isCompactLandscape ? 28 : 32,
              borderColor: Colors.transparent,
              onTap: () {
                HapticFeedback.selectionClick();
                if (previous) {
                  controller.skipPrevious();
                } else {
                  controller.skipNext();
                }
              },
            ),
          );

      Widget modeButton(bool shuffle) {
        final selected = shuffle
            ? playback.isShuffled
            : playback.repeatMode != PlaybackRepeatMode.off;
        return MinxM3eTonalIconButton(
          key: Key(shuffle
              ? 'now_playing_shuffle_button'
              : 'now_playing_repeat_button'),
          size: utilityTapSize,
          iconSize: shuffleRepeatSize,
          forceDark: true,
          active: selected,
          icon: shuffle
              ? Icons.shuffle_rounded
              : playback.repeatMode == PlaybackRepeatMode.one
                  ? Icons.repeat_one_rounded
                  : Icons.repeat_rounded,
          semanticLabel: shuffle
              ? (selected ? 'Disable shuffle' : 'Enable shuffle')
              : 'Cycle repeat mode, ${playback.repeatMode.name}',
          fillColor: selected ? glass.fill(true) : Colors.transparent,
          iconColor: selected ? selectedInk : primaryText,
          borderColor: Colors.transparent,
          onTap: () {
            HapticFeedback.selectionClick();
            if (shuffle) {
              controller.toggleShuffle();
            } else {
              controller.cycleRepeatMode();
            }
          },
        );
      }

      Widget actionSurface(Widget child, {bool selected = false}) {
        if (!expressive) return child;
        return AnimatedContainer(
          duration: MinxM3ePlayerMotion.morph,
          curve: MinxM3ePlayerMotion.emphasizedDecelerate,
          width: utilityTapSize,
          height: utilityTapSize,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? glass.fill(true) : Colors.transparent,
            borderRadius:
                BorderRadius.circular(utilityTapSize * (selected ? .32 : .5)),
          ),
          child: child,
        );
      }

      final actions = Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: [
          _MixifyIconTap(
            key: const Key('now_playing_lyrics_button'),
            semanticLabel: lyricsModeActive ? 'Hide lyrics' : 'Show lyrics',
            size: utilityTapSize,
            onTap: onOpenLyrics,
            child: actionSurface(
                Container(
                  width: 34 * utilityIconScale,
                  height: 30 * utilityIconScale,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: lyricsModeActive && !expressive
                        ? (adaptiveThemeEnabled
                            ? activeBtn.withAlpha(236)
                            : Colors.white.withAlpha(232))
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: Icon(
                    lyricsModeActive
                        ? Icons.chat_bubble_rounded
                        : Icons.chat_bubble_outline_rounded,
                    size: 20 * utilityIconScale,
                    color: lyricsModeActive ? selectedInk : actionInk,
                    shadows:
                        lyricsModeActive || expressive ? null : iconShadows,
                  ),
                ),
                selected: lyricsModeActive),
          ),
          if (expressive) ...[modeButton(true), modeButton(false)],
          _MixifyIconTap(
            key: const Key('now_playing_audio_output_button'),
            semanticLabel: 'Audio output',
            size: utilityTapSize,
            onTap: () {
              HapticFeedback.selectionClick();
              ConnectDeviceSheet.show(context);
            },
            child: actionSurface(
                TyfsIcon(
                  TyfsIconGlyph.cast,
                  size: 21 * utilityIconScale,
                  color: isExternalOutput
                      ? (expressive ? selectedInk : activeBtn)
                      : actionInk,
                ),
                selected: isExternalOutput),
          ),
          _MixifyIconTap(
            key: const Key('now_playing_fx_button'),
            semanticLabel: 'Sound Studio FX',
            size: utilityTapSize,
            onTap: onOpenFx,
            child: actionSurface(
                buildInlineOrAssetSvg(
                  fx.activeMacro.svgAsset,
                  size: 20 * utilityIconScale,
                  colorFilter: ColorFilter.mode(
                    fxActive
                        ? (expressive ? selectedInk : activeBtn)
                        : actionInk,
                    BlendMode.srcIn,
                  ),
                ),
                selected: fxActive),
          ),
          _MixifyIconTap(
            key: const Key('now_playing_queue_button'),
            semanticLabel: 'Up Next queue',
            size: utilityTapSize,
            onTap: onOpenQueue,
            child: Stack(
              clipBehavior: Clip.none,
              alignment: Alignment.center,
              children: [
                Icon(
                  Icons.format_list_bulleted_rounded,
                  size: 22.5 * utilityIconScale,
                  color: actionInk,
                  shadows: expressive ? null : iconShadows,
                ),
                if (playback.queue.length > 1)
                  Positioned(
                    top: -3,
                    right: -6,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 1,
                      ),
                      decoration: BoxDecoration(
                        color: adaptiveThemeEnabled
                            ? surfaceBtn.withAlpha(168)
                            : Colors.white.withAlpha(52),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        '${math.min(playback.queue.length, 99)}',
                        style: SkiftTheme.mono(
                          color: primaryText,
                          size: 8.0,
                          weight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      );
      final utilityBar = expressive
          ? Container(
              key: const Key('mixify_glass_actions'),
              decoration: BoxDecoration(
                color: glass.fill(false),
                borderRadius: BorderRadius.circular(32),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: SizedBox(width: utilityTapSize * 6.9, child: actions),
              ),
            )
          : actions;

      return Padding(
        key: const Key('classic_mixify_controls'),
        padding: EdgeInsets.symmetric(horizontal: hPad),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // 1. Title + Artist (left) | Apple Music naked Favorite (right) — hidden in Lyrics mode
            if (!lyricsModeActive) ...[
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  if (showMiniArtwork) ...[
                    Container(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(10),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withAlpha(86),
                            blurRadius: 12,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: MixifyTrackFade(
                        trackId: track.id,
                        fade: fade,
                        backdrop: true,
                        enabled: animationsEnabled,
                        inkColor: inkColor ??
                            (adaptiveThemeEnabled
                                ? atmosphere.calmButtonAccent
                                : null),
                        child: TrackArtwork(
                          imageUrl: track.artworkUrl,
                          localPath: track.localCoverPath,
                          seed: track.accentSeed,
                          size: miniArtSize,
                          radius: 10,
                          isLive: track.isLive,
                        ),
                      ),
                    ),
                    const SizedBox(width: 11),
                  ],
                  Expanded(
                    child: MixifyTrackFade(
                      trackId: track.id,
                      fade: fade,
                      enabled: animationsEnabled,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          MarqueeText(
                            context.musicTitle(track.title),
                            key: const Key('now_playing_track_title'),
                            style: context.text.headlineMedium?.copyWith(
                              fontSize: titleFontSize,
                              fontWeight: expressive
                                  ? FontWeight.w800
                                  : FontWeight.w700,
                              letterSpacing: -0.45,
                              height: 1.16,
                              color: primaryText,
                              shadows: const [
                                Shadow(
                                  color: Color(0x55000000),
                                  blurRadius: 10,
                                  offset: Offset(0, 1),
                                ),
                              ],
                            ),
                          ),
                          SizedBox(height: isUltraCompact ? 1 : 2),
                          GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: onOpenArtist,
                            child: MarqueeText(
                              context.musicArtist(track.artist),
                              key: const Key('now_playing_track_artist'),
                              velocityPxPerSec: 30.0,
                              style: context.text.bodyMedium?.copyWith(
                                fontSize: artistFontSize,
                                fontWeight: FontWeight.w500,
                                letterSpacing: -0.15,
                                color: secondaryText.withAlpha(
                                  adaptiveThemeEnabled ? 236 : 214,
                                ),
                                shadows: iconShadows,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  // Favorite icon (Apple Music naked icon)
                  JiggTapRegion(
                    child: _MixifyIconTap(
                      key: const Key('now_playing_heart_button'),
                      semanticLabel: isFav ? 'Unlike track' : 'Like track',
                      size: isUltraCompact ? 32 : 36,
                      onTap: onToggleFavorite,
                      child: SuperHeartJigg(
                        isLiked: isFav,
                        burstColor: activeBtn,
                        child: Icon(
                          isFav
                              ? Icons.favorite_rounded
                              : Icons.favorite_border_rounded,
                          size: heartSize,
                          color: isFav ? activeBtn : mutedBtn.withAlpha(224),
                          shadows: iconShadows,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              if (playback.errorMessage != null) ...[
                SizedBox(height: isUltraCompact ? 4 : 6),
                Text(
                  playback.errorMessage!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.bodySmall?.copyWith(
                    color: context.tokens.danger,
                  ),
                ),
              ],
              SizedBox(height: titleToScrubberGap),
            ] else
              SizedBox(height: isCompactLandscape ? 4 : 8),

            // 2. Material 3 Expressive Wavy Progress Scrubber (vertical front meter) + Centered Quality Chip
            _MixifyWavyDurationBar(
              key: const Key('mixify_progress_scrubber'),
              position: positionListenable,
              totalMs: totalMs,
              isPlaying: playback.isPlaying,
              isLive: track.isLive,
              enabled: !track.isLive && totalMs > 0,
              reduceMotion: reduceMotion,
              trackHeight: expressive ? 3.8 : scrubberTrackH,
              activeColor: track.isLive
                  ? context.tokens.coral
                  : (adaptiveThemeEnabled
                      ? activeBtn
                      : Colors.white.withAlpha(238)),
              trackColor: adaptiveThemeEnabled
                  ? surfaceBtn.withAlpha(142)
                  : Colors.white.withAlpha(64),
              meterColor: heroBtn,
              onSeekFraction: (f) {
                if (totalMs > 0) {
                  controller.seek(
                    Duration(milliseconds: (totalMs * f).round()),
                  );
                }
              },
            ),
            SizedBox(height: scrubberToLabelsGap),
            Row(
              children: [
                _MixifyTimeLabel(
                  position: positionListenable,
                  fixedText: track.isLive ? 'ON AIR' : null,
                  style: SkiftTheme.mono(
                    color: track.isLive
                        ? context.tokens.coral
                        : secondaryText.withAlpha(
                            adaptiveThemeEnabled ? 228 : 192,
                          ),
                    size: 11.0,
                    weight: FontWeight.w500,
                  ),
                ),
                Expanded(
                  child: Center(
                    child: showFormatBadges && qualityBadge.isNotEmpty
                        ? Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                            ),
                            child: GestureDetector(
                              key: const Key(
                                'now_playing_quality_button',
                              ),
                              behavior: HitTestBehavior.opaque,
                              onTap: () {
                                HapticFeedback.selectionClick();
                                QualityPickerSheet.show(context);
                              },
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: expressive
                                      ? glass.quietFill
                                      : adaptiveThemeEnabled
                                          ? surfaceBtn.withAlpha(138)
                                          : Colors.white.withAlpha(34),
                                  border: adaptiveThemeEnabled && !expressive
                                      ? Border.all(
                                          color: activeBtn.withAlpha(90),
                                          width: 0.6,
                                        )
                                      : null,
                                  borderRadius: BorderRadius.circular(
                                      expressive ? 20 : 5),
                                ),
                                child: Text(
                                  qualityBadge,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: SkiftTheme.mono(
                                    color: secondaryText.withAlpha(
                                      adaptiveThemeEnabled ? 242 : 220,
                                    ),
                                    size: 9.0,
                                    weight: FontWeight.w700,
                                    letterSpacing: 0.2,
                                  ),
                                ),
                              ),
                            ),
                          )
                        : const SizedBox.shrink(),
                  ),
                ),
                GestureDetector(
                  key: const Key('now_playing_duration_toggle'),
                  behavior: HitTestBehavior.opaque,
                  onTap: track.isLive
                      ? null
                      : () {
                          HapticFeedback.selectionClick();
                          ref
                              .read(appSettingsProvider.notifier)
                              .togglePlayerShowTotalDuration();
                        },
                  child: _MixifyTimeLabel(
                    position: positionListenable,
                    remainingFrom: playback.duration,
                    fixedText: track.isLive
                        ? 'LIVE'
                        : showTotal
                            ? _formatClock(playback.duration)
                            : null,
                    style: SkiftTheme.mono(
                      color: secondaryText.withAlpha(
                        adaptiveThemeEnabled ? 228 : 192,
                      ),
                      size: 11.0,
                      weight: FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),

            SizedBox(height: labelsToTransportGap),

            if (expressive)
              Row(
                key: const Key('mixify_expressive_transport'),
                children: [
                  skipButton(true),
                  const SizedBox(width: 8),
                  Expanded(
                    flex: 3,
                    child: MinxM3eExpressivePlayButton(
                      key: const Key('now_playing_play_pause_button'),
                      isPlaying: playback.isPlaying,
                      isBuffering: playback.isBuffering,
                      height: playTapSize,
                      iconSize: isCompactLandscape ? 32 : 40,
                      fillColor: activeBtn,
                      iconColor: onActivePill,
                      elevationShadow: false,
                      forceDark: true,
                      onTap: () {
                        HapticFeedback.mediumImpact();
                        controller.togglePlayPause();
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  skipButton(false),
                ],
              )
            else
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  _MixifyIconTap(
                    key: const Key('now_playing_shuffle_button'),
                    semanticLabel: playback.isShuffled
                        ? 'Disable shuffle'
                        : 'Enable shuffle',
                    size: isUltraCompact ? 32 : 36,
                    onTap: () {
                      HapticFeedback.selectionClick();
                      controller.toggleShuffle();
                    },
                    child: Icon(
                      Icons.shuffle_rounded,
                      size: shuffleRepeatSize,
                      color: playback.isShuffled
                          ? activeBtn
                          : mutedBtn
                              .withAlpha(adaptiveThemeEnabled ? 220 : 186),
                      shadows: iconShadows,
                    ),
                  ),
                  _MixifyIconTap(
                    key: const Key('now_playing_prev_button'),
                    semanticLabel: 'Previous track',
                    size: prevNextTapSize,
                    onTap: () {
                      HapticFeedback.selectionClick();
                      controller.skipPrevious();
                    },
                    child: Icon(
                      Icons.fast_rewind_rounded,
                      size: prevNextIconSize,
                      color: heroBtn,
                      shadows: iconShadows,
                    ),
                  ),
                  _MixifyIconTap(
                    key: const Key('now_playing_play_pause_button'),
                    semanticLabel: playback.isPlaying ? 'Pause' : 'Play',
                    size: playTapSize,
                    onTap: () {
                      HapticFeedback.mediumImpact();
                      controller.togglePlayPause();
                    },
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 160),
                      transitionBuilder: (child, anim) => ScaleTransition(
                        scale:
                            Tween<double>(begin: 0.82, end: 1.0).animate(anim),
                        child: FadeTransition(opacity: anim, child: child),
                      ),
                      child: playback.isBuffering
                          ? SizedBox(
                              key: const ValueKey('mixify_buffering'),
                              width: isUltraCompact ? 24 : 30,
                              height: isUltraCompact ? 24 : 30,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.8,
                                color: heroBtn,
                              ),
                            )
                          : Icon(
                              playback.isPlaying
                                  ? Icons.pause_rounded
                                  : Icons.play_arrow_rounded,
                              key: ValueKey(playback.isPlaying),
                              size: playIconSize,
                              color: heroBtn,
                              shadows: iconShadows,
                            ),
                    ),
                  ),
                  _MixifyIconTap(
                    key: const Key('now_playing_next_button'),
                    semanticLabel: 'Next track',
                    size: prevNextTapSize,
                    onTap: () {
                      HapticFeedback.selectionClick();
                      controller.skipNext();
                    },
                    child: Icon(
                      Icons.fast_forward_rounded,
                      size: prevNextIconSize,
                      color: heroBtn,
                      shadows: iconShadows,
                    ),
                  ),
                  _MixifyIconTap(
                    key: const Key('now_playing_repeat_button'),
                    semanticLabel: 'Cycle repeat mode',
                    size: isUltraCompact ? 32 : 36,
                    onTap: () {
                      HapticFeedback.selectionClick();
                      controller.cycleRepeatMode();
                    },
                    child: Icon(
                      playback.repeatMode == PlaybackRepeatMode.one
                          ? Icons.repeat_one_rounded
                          : Icons.repeat_rounded,
                      size: shuffleRepeatSize,
                      color: playback.repeatMode != PlaybackRepeatMode.off
                          ? activeBtn
                          : mutedBtn
                              .withAlpha(adaptiveThemeEnabled ? 220 : 186),
                      shadows: iconShadows,
                    ),
                  ),
                ],
              ),

            SizedBox(height: transportToVolumeGap),

            // 4. Apple Music Pill Volume Slider
            Row(
              children: [
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    HapticFeedback.selectionClick();
                    unawaited(controller.setPlayerVolume(0.0));
                  },
                  child: Icon(
                    Icons.volume_down_rounded,
                    size: volumeIconSize,
                    color: mutedBtn.withAlpha(adaptiveThemeEnabled ? 222 : 186),
                    shadows: iconShadows,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Consumer(
                    builder: (context, ref, _) {
                      final volume = ref.watch(
                        audioControllerProvider.select((s) => s.playerVolume),
                      );
                      return _AppleMusicPillSlider(
                        key: const Key('mixify_volume_slider'),
                        value: volume.clamp(0.0, 1.0),
                        enabled: true,
                        restHeight: expressive ? 3.5 : volumeTrackH,
                        activeHeight: volumeTrackH,
                        activeColor: adaptiveThemeEnabled
                            ? activeBtn
                            : Colors.white.withAlpha(232),
                        trackColor: adaptiveThemeEnabled
                            ? surfaceBtn.withAlpha(136)
                            : Colors.white.withAlpha(64),
                        onChanged: (v) {
                          unawaited(
                            controller.setPlayerVolume(v.clamp(0.0, 1.0)),
                          );
                        },
                      );
                    },
                  ),
                ),
                const SizedBox(width: 10),
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    HapticFeedback.selectionClick();
                    unawaited(controller.setPlayerVolume(1.0));
                  },
                  child: Icon(
                    Icons.volume_up_rounded,
                    size: volumeIconSize,
                    color: mutedBtn.withAlpha(adaptiveThemeEnabled ? 222 : 186),
                    shadows: iconShadows,
                  ),
                ),
              ],
            ),

            SizedBox(height: volumeToUtilityGap),

            utilityBar,

            if (showOriginPill) ...[
              SizedBox(height: utilityToOriginGap),

              // 6. Subtle centered Playing From <album> pill at the foot of controls
              Center(
                child: GestureDetector(
                  key: const Key('classic_playing_from_header'),
                  behavior: HitTestBehavior.opaque,
                  onTap: onOpenQueue,
                  child: Container(
                    padding: EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: isCompactLandscape ? 3 : 4,
                    ),
                    decoration: BoxDecoration(
                      color: expressive
                          ? glass.quietFill
                          : adaptiveThemeEnabled
                              ? surfaceBtn.withAlpha(118)
                              : Colors.white.withAlpha(28),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.album_rounded,
                          size: 12,
                          color: secondaryText.withAlpha(
                            adaptiveThemeEnabled ? 228 : 196,
                          ),
                        ),
                        const SizedBox(width: 5),
                        Flexible(
                          child: Text.rich(
                            TextSpan(
                              children: [
                                TextSpan(
                                  text: 'Playing from ',
                                  style: context.text.labelSmall?.copyWith(
                                    color: secondaryText.withAlpha(
                                      adaptiveThemeEnabled ? 224 : 192,
                                    ),
                                    fontSize: isCompactLandscape ? 10.2 : 10.8,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                                TextSpan(
                                  text: origin,
                                  style: context.text.labelSmall?.copyWith(
                                    color: primaryText.withAlpha(244),
                                    fontSize: isCompactLandscape ? 10.2 : 10.8,
                                    fontWeight: FontWeight.w600,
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
                ),
              ),
            ],
          ],
        ),
      );
    }

    final progressListenable = morphProgress;
    if (adaptiveThemeEnabled && progressListenable != null) {
      return ListenableBuilder(
        listenable: progressListenable,
        builder: (_, __) => buildWithMorphProgress(progressListenable.value),
      );
    }
    return buildWithMorphProgress(1.0);
  }
}

String _formatClock(Duration d) {
  final total = d.inSeconds.clamp(0, 35999);
  final m = total ~/ 60;
  final s = total % 60;
  return '$m:${s.toString().padLeft(2, '0')}';
}

/// Subscribe only while the label is a clock. Position samples between
/// displayed seconds go straight to the painter without rebuilding controls.
class _MixifyTimeLabel extends StatefulWidget {
  const _MixifyTimeLabel({
    required this.position,
    required this.style,
    this.remainingFrom,
    this.fixedText,
  });

  final ValueListenable<Duration> position;
  final TextStyle style;
  final Duration? remainingFrom;
  final String? fixedText;

  @override
  State<_MixifyTimeLabel> createState() => _MixifyTimeLabelState();
}

class _MixifyTimeLabelState extends State<_MixifyTimeLabel> {
  int _displayedSecond = 0;

  int get _second {
    final position = widget.position.value;
    final total = widget.remainingFrom?.inMilliseconds;
    if (total == null) return position.inSeconds;
    return (total - position.inMilliseconds).clamp(0, total) ~/ 1000;
  }

  void _onPosition() {
    final second = _second;
    if (second != _displayedSecond) {
      setState(() => _displayedSecond = second);
    }
  }

  @override
  void initState() {
    super.initState();
    if (widget.fixedText == null) widget.position.addListener(_onPosition);
  }

  @override
  void didUpdateWidget(_MixifyTimeLabel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.position == widget.position &&
        (oldWidget.fixedText == null) == (widget.fixedText == null)) {
      return;
    }
    oldWidget.position.removeListener(_onPosition);
    if (widget.fixedText == null) widget.position.addListener(_onPosition);
  }

  @override
  void dispose() {
    widget.position.removeListener(_onPosition);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final fixed = widget.fixedText;
    if (fixed != null) return Text(fixed, style: widget.style);
    _displayedSecond = _second;
    final clock = _formatClock(Duration(seconds: _displayedSecond));
    return Text(
      widget.remainingFrom == null ? clock : '-$clock',
      style: widget.style,
    );
  }
}

class _MixifyIconTap extends StatefulWidget {
  const _MixifyIconTap({
    required this.semanticLabel,
    required this.onTap,
    required this.child,
    this.size = 36,
    super.key,
  });

  final String semanticLabel;
  final VoidCallback onTap;
  final Widget child;
  final double size;

  @override
  State<_MixifyIconTap> createState() => _MixifyIconTapState();
}

class _MixifyIconTapState extends State<_MixifyIconTap> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: widget.semanticLabel,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => setState(() => _pressed = true),
        onTapUp: (_) => setState(() => _pressed = false),
        onTapCancel: () => setState(() => _pressed = false),
        onTap: widget.onTap,
        child: AnimatedScale(
          duration: const Duration(milliseconds: 110),
          curve: Curves.easeOutCubic,
          scale: _pressed ? 0.86 : 1.0,
          child: SizedBox(
            width: widget.size,
            height: widget.size,
            child: Center(child: widget.child),
          ),
        ),
      ),
    );
  }
}

/// Apple Music-style thumb-less thick pill slider that expands smoothly while
/// dragging.
class _AppleMusicPillSlider extends StatefulWidget {
  const _AppleMusicPillSlider({
    required this.value,
    required this.enabled,
    required this.restHeight,
    required this.activeHeight,
    required this.activeColor,
    required this.trackColor,
    required this.onChanged,
    super.key,
  });

  final double value;
  final bool enabled;
  final double restHeight;
  final double activeHeight;
  final Color activeColor;
  final Color trackColor;
  final ValueChanged<double> onChanged;

  @override
  State<_AppleMusicPillSlider> createState() => _AppleMusicPillSliderState();
}

class _AppleMusicPillSliderState extends State<_AppleMusicPillSlider> {
  double? _dragValue;

  void _updateFromLocalX(double dx, double width) {
    if (!widget.enabled || width <= 0) return;
    final next = (dx / width).clamp(0.0, 1.0);
    setState(() => _dragValue = next);
    widget.onChanged(next);
  }

  @override
  Widget build(BuildContext context) {
    final dragging = _dragValue != null;
    final display = (_dragValue ?? widget.value).clamp(0.0, 1.0);
    final h = dragging ? widget.activeHeight : widget.restHeight;

    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth;
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onHorizontalDragStart: widget.enabled
              ? (d) => _updateFromLocalX(d.localPosition.dx, w)
              : null,
          onHorizontalDragUpdate: widget.enabled
              ? (d) => _updateFromLocalX(d.localPosition.dx, w)
              : null,
          onHorizontalDragEnd: (_) => setState(() => _dragValue = null),
          onHorizontalDragCancel: () => setState(() => _dragValue = null),
          onTapDown: widget.enabled
              ? (d) {
                  HapticFeedback.selectionClick();
                  _updateFromLocalX(d.localPosition.dx, w);
                  setState(() => _dragValue = null);
                }
              : null,
          child: SizedBox(
            height: 22,
            child: Center(
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 140),
                curve: Curves.easeOutCubic,
                height: h,
                width: w,
                decoration: BoxDecoration(
                  color: widget.trackColor,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: FractionallySizedBox(
                    widthFactor: display,
                    heightFactor: 1.0,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: widget.activeColor,
                        borderRadius: BorderRadius.circular(999),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Fixed-size Material 3 Expressive wavy duration bar with a vertical front
/// meter line, matching the exact thickness of Mixify's pill slider with zero
/// size change on interaction.
class _MixifyWavyDurationBar extends StatefulWidget {
  const _MixifyWavyDurationBar({
    required this.position,
    required this.totalMs,
    required this.isPlaying,
    required this.isLive,
    required this.enabled,
    required this.reduceMotion,
    required this.trackHeight,
    required this.activeColor,
    required this.trackColor,
    required this.meterColor,
    required this.onSeekFraction,
    super.key,
  });

  final ValueListenable<Duration> position;
  final int totalMs;
  final bool isPlaying;
  final bool isLive;
  final bool enabled;
  final bool reduceMotion;
  final double trackHeight;
  final Color activeColor;
  final Color trackColor;
  final Color meterColor;
  final ValueChanged<double> onSeekFraction;

  @override
  State<_MixifyWavyDurationBar> createState() => _MixifyWavyDurationBarState();
}

class _MixifyWavyDurationBarState extends State<_MixifyWavyDurationBar>
    with TickerProviderStateMixin {
  late final AnimationController _phaseCtrl;
  late final AnimationController _ampCtrl;
  final _dragFraction = ValueNotifier<double?>(null);

  @override
  void initState() {
    super.initState();
    _phaseCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
    );
    _ampCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 260),
      value: _shouldAnimateWave ? 1.0 : 0.0,
    );
    if (_shouldAnimateWave) {
      _phaseCtrl.repeat();
    }
  }

  bool get _shouldAnimateWave => widget.isPlaying && !widget.reduceMotion;

  @override
  void didUpdateWidget(covariant _MixifyWavyDurationBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if ((oldWidget.isPlaying && !oldWidget.reduceMotion) ==
        _shouldAnimateWave) {
      return;
    }
    if (_shouldAnimateWave) {
      if (!_phaseCtrl.isAnimating) _phaseCtrl.repeat();
      _ampCtrl.forward();
    } else {
      _ampCtrl.reverse().whenComplete(() {
        if (mounted && !_shouldAnimateWave && _phaseCtrl.isAnimating) {
          _phaseCtrl.stop();
        }
      });
    }
  }

  @override
  void dispose() {
    _dragFraction.dispose();
    _phaseCtrl.dispose();
    _ampCtrl.dispose();
    super.dispose();
  }

  void _updateFromLocalX(double dx, double width) {
    if (!widget.enabled || width <= 0) return;
    final next = (dx / width).clamp(0.0, 1.0);
    _dragFraction.value = next;
    widget.onSeekFraction(next);
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth;
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onHorizontalDragStart: widget.enabled
              ? (d) => _updateFromLocalX(d.localPosition.dx, w)
              : null,
          onHorizontalDragUpdate: widget.enabled
              ? (d) => _updateFromLocalX(d.localPosition.dx, w)
              : null,
          onHorizontalDragEnd: (_) => _dragFraction.value = null,
          onHorizontalDragCancel: () => _dragFraction.value = null,
          onTapDown: widget.enabled
              ? (d) {
                  HapticFeedback.selectionClick();
                  _updateFromLocalX(d.localPosition.dx, w);
                  _dragFraction.value = null;
                }
              : null,
          child: SizedBox(
            height: 22,
            width: w,
            child: RepaintBoundary(
              child: CustomPaint(
                painter: _MixifyWavyDurationPainter(
                  position: widget.position,
                  totalMs: widget.totalMs,
                  drag: _dragFraction,
                  isLive: widget.isLive,
                  trackHeight: widget.trackHeight,
                  activeColor: widget.activeColor,
                  trackColor: widget.trackColor,
                  meterColor: widget.meterColor,
                  phaseAnim: _phaseCtrl,
                  ampAnim: _ampCtrl,
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _MixifyWavyDurationPainter extends CustomPainter {
  _MixifyWavyDurationPainter({
    required this.position,
    required this.totalMs,
    required this.drag,
    required this.isLive,
    required this.trackHeight,
    required this.activeColor,
    required this.trackColor,
    required this.meterColor,
    required this.phaseAnim,
    required this.ampAnim,
  }) : super(
          repaint: Listenable.merge([
            if (!isLive) position,
            drag,
            phaseAnim,
            ampAnim,
          ]),
        );

  final ValueListenable<Duration> position;
  final int totalMs;
  final ValueListenable<double?> drag;
  final bool isLive;
  final double trackHeight;
  final Color activeColor;
  final Color trackColor;
  final Color meterColor;
  final Animation<double> phaseAnim;
  final Animation<double> ampAnim;

  final Paint _railPaint = Paint()..style = PaintingStyle.fill;
  final Paint _wavePaint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;
  final Paint _meterPaint = Paint()..style = PaintingStyle.fill;
  final Path _wavePath = Path();

  @override
  void paint(Canvas canvas, Size size) {
    final cy = size.height * 0.5;
    const meterW = 3.5;
    const meterH = 18.0;
    const meterGap = 4.5;
    final halfStroke = trackHeight * 0.5;
    final padX = isLive ? halfStroke : math.max(halfStroke, meterW * 0.5 + 1.0);
    final usableW = math.max(1.0, size.width - padX * 2.0);
    final progress = isLive
        ? 1.0
        : drag.value ??
            (totalMs > 0
                ? (position.value.inMilliseconds / totalMs).clamp(0.0, 1.0)
                : 0.0);
    final fillX = padX + usableW * progress;
    final endX = padX + usableW;
    final gap = isLive ? 0.0 : (meterW * 0.5 + meterGap);

    // 1. Fixed-thickness rounded remainder rail
    final railStartX = fillX + gap;
    if (railStartX < endX - 0.5) {
      _railPaint.color = trackColor;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTRB(
            railStartX,
            cy - halfStroke,
            endX,
            cy + halfStroke,
          ),
          const Radius.circular(999),
        ),
        _railPaint,
      );
    }

    // 2. Fixed-thickness wavy elapsed line
    final waveEndX = isLive ? endX : math.max(padX, fillX - gap);
    final activeLen = waveEndX - padX;
    if (activeLen > 1.0) {
      const wavelength = 24.0;
      const k = (math.pi * 2.0) / wavelength;
      final phase = phaseAnim.value * math.pi * 2.0;
      final maxAmp =
          math.min(2.6, math.max(0.8, (size.height - trackHeight) * 0.34));
      final amp = maxAmp * ampAnim.value;
      final taper = math.min(10.0, activeLen * 0.35);

      _wavePath.reset();
      var x = padX;
      var started = false;
      while (true) {
        final cx = x > waveEndX ? waveEndX : x;
        final dStart = cx - padX;
        final dEnd = waveEndX - cx;
        final edge = math.min(dStart, dEnd);
        final env = taper > 0.01 ? (edge / taper).clamp(0.0, 1.0) : 1.0;
        final smoothEnv = env * env * (3.0 - 2.0 * env);
        final y = amp > 0.01
            ? cy + math.sin((dStart * k) - phase) * amp * smoothEnv
            : cy;
        if (!started) {
          _wavePath.moveTo(cx, y);
          started = true;
        } else {
          _wavePath.lineTo(cx, y);
        }
        if (cx >= waveEndX) break;
        x += 2.0;
      }

      _wavePaint
        ..color = activeColor
        ..strokeWidth = trackHeight;
      canvas.drawPath(_wavePath, _wavePaint);
    }

    // 3. Crisp vertical front meter line (fixed size)
    if (!isLive) {
      final cx = fillX
          .clamp(
            meterW * 0.5,
            math.max(meterW * 0.5, size.width - meterW * 0.5),
          )
          .toDouble();
      _meterPaint.color = meterColor;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: Offset(cx, cy),
            width: meterW,
            height: meterH,
          ),
          const Radius.circular(999),
        ),
        _meterPaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _MixifyWavyDurationPainter old) {
    return old.position != position ||
        old.totalMs != totalMs ||
        old.drag != drag ||
        old.isLive != isLive ||
        old.trackHeight != trackHeight ||
        old.activeColor != activeColor ||
        old.trackColor != trackColor ||
        old.meterColor != meterColor;
  }
}
