import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoIcons;
import 'signal_path_sheet.dart';
import 'dart:math' as math;
import 'dart:ui' show ImageFilter, FontFeature;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/models/music_style.dart';
import '../../../core/audio/skift_audio_controller.dart';
import '../../../core/models/lyrics_document.dart';
import '../../../core/models/media_track.dart';
import '../../../core/providers/skift_providers.dart';
import '../../../core/theme/adaptive_layout.dart';
import '../../../core/theme/skift_theme.dart';
import '../../../shared/widgets/jigg_icon.dart';
import '../../../shared/widgets/marquee_text.dart';
import '../../../shared/widgets/minx_m3e_player_kit.dart';
import '../player_visibility.dart';
import '../../../shared/widgets/track_artwork.dart';

part 'apple_x_car_dap.dart';

/// Flagship high-contrast Now Playing layout crafted for Car head units,
/// Android DAPs, and portrait/landscape docks featuring an ambient artwork
/// backdrop, oversized tactile transport, and big flashing 3-line synced lyrics.
class CarDapPlayerView extends ConsumerWidget {
  const CarDapPlayerView({
    required this.track,
    required this.playback,
    required this.controller,
    required this.isFav,
    required this.onToggleFavorite,
    required this.onDismiss,
    required this.onExitCarDapMode,
    this.onQueue,
    this.onLyrics,
    this.onOpenArtist,
    super.key,
  });

  final MediaTrack track;
  final PlaybackState playback;
  final SkiftAudioController controller;
  final bool isFav;
  final VoidCallback onToggleFavorite;
  final VoidCallback onDismiss;
  final VoidCallback onExitCarDapMode;
  final VoidCallback? onQueue, onLyrics;
  final VoidCallback? onOpenArtist;

  String _formatDuration(Duration d) {
    final total = d.inSeconds.clamp(0, 35999);
    final mins = total ~/ 60;
    final secs = total % 60;
    return '$mins:${secs.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.tokens;
    if (tokens.isAppleX) return _AppleXCarDap(player: this);
    final spec = AdaptiveLayoutSpec.of(context, carDapMode: true);
    final isSplit = spec.useSplitNowPlaying;
    final accent = tokens.accent;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final lyricsAsync = ref.watch(activeTrackLyricsProvider(track));
    final lyricsDoc = lyricsAsync.valueOrNull;

    return Container(
      key: const Key('car_dap_player_view'),
      color: tokens.canvas,
      child: Stack(
        fit: StackFit.expand,
        children: [
          // 1. Ambient blurred artwork wash for flagship DAP depth
          Positioned.fill(
            child: IgnorePointer(
              child: _CarDapAmbientBackdrop(
                track: track,
                accent: accent,
                baseColor: tokens.canvas,
                isDark: isDark,
              ),
            ),
          ),

          // 2. Main safe-area content
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
              child: Column(
                children: [
                  _buildTopBar(context, tokens, accent, isDark),
                  const SizedBox(height: 12),
                  Expanded(
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        if (isSplit) {
                          return _buildSplitLayout(
                            context,
                            constraints,
                            tokens,
                            spec,
                            accent,
                            lyricsDoc,
                            isLoadingLyrics: lyricsAsync.isLoading,
                          );
                        }
                        return _buildPortraitLayout(
                          context,
                          constraints,
                          tokens,
                          spec,
                          accent,
                          lyricsDoc,
                          isLoadingLyrics: lyricsAsync.isLoading,
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTopBar(
    BuildContext context,
    SkiftThemeTokens tokens,
    Color accent,
    bool isDark,
  ) {
    final surfaceFill =
        isDark ? Colors.white.withAlpha(18) : tokens.surfaceHigh.withAlpha(220);
    final subtleBorder =
        isDark ? Colors.white.withAlpha(28) : tokens.border.withAlpha(200);

    return Row(
      children: [
        _CarActionButton(
          icon: Icons.keyboard_arrow_down_rounded,
          label: 'Close',
          size: 46,
          iconSize: 28,
          onPressed: onDismiss,
          tokens: tokens,
          surfaceColor: surfaceFill,
          borderColor: subtleBorder,
        ),
        const Spacer(),
        Material(
          key: const Key('car_dap_exit_button'),
          color: surfaceFill,
          borderRadius: BorderRadius.circular(14),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () {
              HapticFeedback.selectionClick();
              onExitCarDapMode();
            },
            child: Container(
              height: 44,
              padding: const EdgeInsets.symmetric(horizontal: 13),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: subtleBorder),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.fullscreen_exit_rounded,
                    size: 17,
                    color: tokens.ink,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    'Standard UI',
                    style: TextStyle(
                      color: tokens.ink,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildSplitLayout(
    BuildContext context,
    BoxConstraints constraints,
    SkiftThemeTokens tokens,
    AdaptiveLayoutSpec spec,
    Color accent,
    LyricsDocument? lyricsDoc, {
    required bool isLoadingLyrics,
  }) {
    final compact = constraints.maxHeight < 390;
    final artSize = math
        .min(constraints.maxHeight - 8, constraints.maxWidth * 0.44)
        .clamp(140.0, 380.0);

    return Row(
      children: [
        Expanded(
          flex: 5,
          child: Center(
            child: _ArtworkHeroFrame(
              track: track,
              size: artSize,
              accent: accent,
              isPlaying: playback.isPlaying,
            ),
          ),
        ),
        const SizedBox(width: 20),
        Expanded(
          flex: 6,
          child: Column(
            children: [
              Expanded(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        maxWidth:
                            (constraints.maxWidth * 0.54).clamp(180.0, 560.0),
                      ),
                      child: _CarDapFlashingLyrics(
                        key: const Key('car_dap_flashing_lyrics'),
                        lyricsDoc: lyricsDoc,
                        isLoading: isLoadingLyrics,
                        positionListenable: PlayerVisibility.positionOf(
                          context,
                          controller.positionListenable,
                        ),
                        accent: accent,
                        tokens: tokens,
                        compact: compact,
                        centered: false,
                        onSeek: controller.seek,
                      ),
                    ),
                  ),
                ),
              ),
              SizedBox(height: compact ? 6 : 12),
              _buildControlsColumn(
                context,
                tokens,
                spec,
                accent,
                compact: compact,
                landscape: true,
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildPortraitLayout(
    BuildContext context,
    BoxConstraints constraints,
    SkiftThemeTokens tokens,
    AdaptiveLayoutSpec spec,
    Color accent,
    LyricsDocument? lyricsDoc, {
    required bool isLoadingLyrics,
  }) {
    final compact = constraints.maxHeight < 580;
    final hasLyrics =
        lyricsDoc != null && (lyricsDoc.hasSynced || lyricsDoc.hasPlain);
    final maxByWidth = constraints.maxWidth * (hasLyrics ? 0.72 : 0.82);
    final maxByHeight = constraints.maxHeight * (hasLyrics ? 0.42 : 0.52);
    final artSize = math.min(maxByWidth, maxByHeight).clamp(148.0, 340.0);

    return Column(
      children: [
        // Large hero artwork
        Center(
          child: _ArtworkHeroFrame(
            track: track,
            size: artSize,
            accent: accent,
            isPlaying: playback.isPlaying,
          ),
        ),
        SizedBox(height: compact ? 8 : 14),

        // Hero big flashing 3-line lyrics stage (scales down safely on tight heights)
        Expanded(
          child: Center(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: (constraints.maxWidth - 16).clamp(180.0, 560.0),
                ),
                child: _CarDapFlashingLyrics(
                  key: const Key('car_dap_flashing_lyrics'),
                  lyricsDoc: lyricsDoc,
                  isLoading: isLoadingLyrics,
                  positionListenable: PlayerVisibility.positionOf(
                    context,
                    controller.positionListenable,
                  ),
                  accent: accent,
                  tokens: tokens,
                  compact: compact,
                  centered: true,
                  onSeek: controller.seek,
                ),
              ),
            ),
          ),
        ),
        SizedBox(height: compact ? 8 : 12),

        // Metadata + Scrubber + Oversized Transport
        _buildControlsColumn(
          context,
          tokens,
          spec,
          accent,
          compact: compact,
        ),
      ],
    );
  }

  Widget _buildControlsColumn(
    BuildContext context,
    SkiftThemeTokens tokens,
    AdaptiveLayoutSpec spec,
    Color accent, {
    bool compact = false,
    bool landscape = false,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final tight = compact && landscape;
    final playSize = tight
        ? 54.0
        : (compact ? 68.0 : math.max(spec.transportPlaySize, 78.0));
    final sideSize = tight ? 46.0 : (compact ? 56.0 : 66.0);
    final skipIconSize =
        tight ? 26.0 : (compact ? 32.0 : spec.transportSkipSize);
    final favSize = tight ? 42.0 : (compact ? 48.0 : 54.0);
    final surfaceFill =
        isDark ? Colors.white.withAlpha(18) : tokens.surfaceHigh.withAlpha(220);
    final subtleBorder =
        isDark ? Colors.white.withAlpha(28) : tokens.border.withAlpha(200);

    return Container(
      padding: EdgeInsets.fromLTRB(
        tight ? 12 : (compact ? 14 : 16),
        tight ? 9 : (compact ? 11 : 15),
        tight ? 12 : (compact ? 14 : 16),
        tight ? 9 : (compact ? 11 : 15),
      ),
      decoration: BoxDecoration(
        color:
            isDark ? Colors.black.withAlpha(96) : tokens.surface.withAlpha(220),
        borderRadius: BorderRadius.circular(tight ? 20 : 26),
        border: Border.all(
          color: isDark
              ? Colors.white.withAlpha(26)
              : tokens.border.withAlpha(200),
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    MarqueeText(
                      context.musicTitle(track.title),
                      style: (tight
                                  ? context.text.titleMedium
                                  : (compact
                                      ? context.text.titleLarge
                                      : context.text.headlineSmall))
                              ?.copyWith(
                            fontWeight: FontWeight.w900,
                            color: tokens.ink,
                            letterSpacing: -0.3,
                          ) ??
                          TextStyle(
                            fontSize: tight ? 16 : (compact ? 19 : 23),
                            fontWeight: FontWeight.w900,
                            color: tokens.ink,
                            letterSpacing: -0.3,
                          ),
                    ),
                    const SizedBox(height: 1),
                    GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: onOpenArtist,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Flexible(
                            child: Text(
                              track.album.isNotEmpty
                                  ? '${context.musicArtist(track.artist)} · ${track.album}'
                                  : context.musicArtist(track.artist),
                              key: const Key('now_playing_track_artist'),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: (tight
                                      ? context.text.bodySmall
                                      : (compact
                                          ? context.text.bodyMedium
                                          : context.text.titleSmall))
                                  ?.copyWith(
                                color: tokens.inkMuted,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          if (onOpenArtist != null) ...[
                            const SizedBox(width: 3),
                            Icon(
                              Icons.chevron_right_rounded,
                              size: tight ? 14 : (compact ? 16 : 18),
                              color: tokens.inkMuted.withAlpha(190),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              _CarActionButton(
                icon: isFav
                    ? Icons.favorite_rounded
                    : Icons.favorite_border_rounded,
                label: 'Favorite',
                size: favSize,
                iconSize: tight ? 20 : (compact ? 24 : 27),
                iconColor: isFav ? const Color(0xFFFF3B5C) : tokens.ink,
                surfaceColor:
                    isFav ? const Color(0xFFFF3B5C).withAlpha(32) : surfaceFill,
                borderColor: isFav
                    ? const Color(0xFFFF3B5C).withAlpha(110)
                    : subtleBorder,
                onPressed: onToggleFavorite,
                tokens: tokens,
                superHeartJigg: true,
                isHeartLiked: isFav,
                heartBurstColor: const Color(0xFFFF3B5C),
              ),
            ],
          ),
          SizedBox(height: tight ? 2 : (compact ? 6 : 10)),
          // High-contrast progress bar
          ValueListenableBuilder<Duration>(
            valueListenable: PlayerVisibility.positionOf(
              context,
              controller.positionListenable,
            ),
            builder: (context, pos, _) {
              final totalMs = playback.duration.inMilliseconds;
              final progress = totalMs > 0
                  ? (pos.inMilliseconds / totalMs).clamp(0.0, 1.0)
                  : 0.0;
              return Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (tokens.isMinxM3e)
                    MinxM3eWavyScrubber(
                      key: const Key('car_dap_wavy_scrubber'),
                      progress: progress,
                      isPlaying: playback.isPlaying,
                      isLive: track.isLive,
                      enabled: totalMs > 0 && !track.isLive,
                      activeColor: MinxM3ePlayerPalette.playFill(
                        context,
                        accent: accent,
                      ),
                      trackColor:
                          isDark ? Colors.white.withAlpha(42) : tokens.border,
                      height: tight ? 26 : 34,
                      onSeekFraction: (v) {
                        if (totalMs > 0) {
                          controller.seek(
                            Duration(milliseconds: (v * totalMs).round()),
                          );
                        }
                      },
                    )
                  else
                    SizedBox(
                      height: tight ? 26 : 36,
                      child: SliderTheme(
                        data: SliderTheme.of(context).copyWith(
                          trackHeight: tight ? 5.5 : 7,
                          thumbShape: RoundSliderThumbShape(
                            enabledThumbRadius: tight ? 8.5 : 10.5,
                          ),
                          overlayShape: RoundSliderOverlayShape(
                            overlayRadius: tight ? 14 : 20,
                          ),
                          activeTrackColor: accent,
                          inactiveTrackColor: isDark
                              ? Colors.white.withAlpha(36)
                              : tokens.border,
                          thumbColor: tokens.ink,
                        ),
                        child: Slider(
                          value: progress,
                          onChanged: totalMs > 0
                              ? (v) => controller.seek(
                                    Duration(
                                      milliseconds: (v * totalMs).round(),
                                    ),
                                  )
                              : null,
                        ),
                      ),
                    ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          _formatDuration(pos),
                          style: SkiftTheme.mono(
                            color: tokens.ink.withAlpha(200),
                            size: tight ? 10.5 : 12,
                            weight: FontWeight.w700,
                          ),
                        ),
                        Consumer(
                          builder: (context, ref, _) {
                            final showTotal = ref.watch(
                              appSettingsProvider.select(
                                (s) => s.playerShowTotalDuration,
                              ),
                            );
                            final remSec =
                                (playback.duration.inSeconds - pos.inSeconds)
                                    .clamp(0, 35999);
                            final rightLabel = track.isLive
                                ? 'LIVE'
                                : (showTotal
                                    ? _formatDuration(playback.duration)
                                    : '-${_formatDuration(Duration(seconds: remSec))}');
                            return GestureDetector(
                              key: const Key('car_dap_duration_toggle'),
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
                                style: SkiftTheme.mono(
                                  color: tokens.inkMuted,
                                  size: tight ? 10.5 : 12,
                                  weight: FontWeight.w700,
                                ),
                              ),
                            );
                          },
                        ),
                      ],
                    ),
                  ),
                ],
              );
            },
          ),
          SizedBox(height: tight ? 4 : (compact ? 8 : 12)),
          // Oversized tactile transport row
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              if (tokens.isMinxM3e) ...[
                MinxM3eExpressiveSkipButton(
                  width: sideSize * 1.24,
                  height: sideSize,
                  iconSize: skipIconSize,
                  icon: Icons.skip_previous_rounded,
                  accent: accent,
                  semanticLabel: 'Previous',
                  onTap: () {
                    HapticFeedback.mediumImpact();
                    controller.skipPrevious();
                  },
                ),
                MinxM3eExpressivePlayButton(
                  isPlaying: playback.isPlaying,
                  isBuffering: playback.isBuffering,
                  width: playSize * 1.16,
                  height: playSize,
                  iconSize: tight ? 32 : (compact ? 40 : 46),
                  fillColor: accent,
                  iconColor: tokens.onAccent,
                  onTap: () {
                    HapticFeedback.mediumImpact();
                    controller.togglePlayPause();
                  },
                ),
                MinxM3eExpressiveSkipButton(
                  width: sideSize * 1.24,
                  height: sideSize,
                  iconSize: skipIconSize,
                  icon: Icons.skip_next_rounded,
                  accent: accent,
                  semanticLabel: 'Next',
                  onTap: () {
                    HapticFeedback.mediumImpact();
                    controller.skipNext();
                  },
                ),
              ] else ...[
                _CarActionButton(
                  icon: Icons.skip_previous_rounded,
                  label: 'Previous',
                  size: sideSize,
                  iconSize: skipIconSize,
                  surfaceColor: surfaceFill,
                  borderColor: subtleBorder,
                  onPressed: () {
                    HapticFeedback.mediumImpact();
                    controller.skipPrevious();
                  },
                  tokens: tokens,
                ),
                Container(
                  width: playSize,
                  height: playSize,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: accent.withAlpha(playback.isPlaying ? 120 : 70),
                        blurRadius: playback.isPlaying ? 26 : 16,
                        spreadRadius: playback.isPlaying ? 2 : 0,
                      ),
                    ],
                  ),
                  child: Material(
                    color: accent,
                    shape: const CircleBorder(),
                    child: InkWell(
                      customBorder: const CircleBorder(),
                      onTap: () {
                        HapticFeedback.mediumImpact();
                        controller.togglePlayPause();
                      },
                      child: Icon(
                        playback.isPlaying
                            ? Icons.pause_rounded
                            : Icons.play_arrow_rounded,
                        size: tight ? 32 : (compact ? 40 : 46),
                        color: tokens.onAccent,
                      ),
                    ),
                  ),
                ),
                _CarActionButton(
                  icon: Icons.skip_next_rounded,
                  label: 'Next',
                  size: sideSize,
                  iconSize: skipIconSize,
                  surfaceColor: surfaceFill,
                  borderColor: subtleBorder,
                  onPressed: () {
                    HapticFeedback.mediumImpact();
                    controller.skipNext();
                  },
                  tokens: tokens,
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class _CarDapAmbientBackdrop extends StatelessWidget {
  const _CarDapAmbientBackdrop({
    required this.track,
    required this.accent,
    required this.baseColor,
    required this.isDark,
  });

  final MediaTrack track;
  final Color accent;
  final Color baseColor;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        Opacity(
          opacity: isDark ? 0.55 : 0.24,
          child: ImageFiltered(
            imageFilter: ImageFilter.blur(sigmaX: 52, sigmaY: 52),
            child: Transform.scale(
              scale: 1.25,
              child: TrackArtwork(
                imageUrl: track.artworkUrl,
                localPath: track.localCoverPath,
                seed: track.accentSeed,
                size: 420,
                radius: 0,
              ),
            ),
          ),
        ),
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                baseColor.withAlpha(isDark ? 125 : 165),
                baseColor.withAlpha(isDark ? 175 : 205),
                baseColor.withAlpha(isDark ? 232 : 242),
              ],
            ),
          ),
        ),
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: RadialGradient(
              center: const Alignment(0, -0.15),
              radius: 0.9,
              colors: [
                accent.withAlpha(isDark ? 42 : 22),
                Colors.transparent,
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _ArtworkHeroFrame extends StatelessWidget {
  const _ArtworkHeroFrame({
    required this.track,
    required this.size,
    required this.accent,
    required this.isPlaying,
  });

  final MediaTrack track;
  final double size;
  final Color accent;
  final bool isPlaying;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 360),
      curve: Curves.easeOutCubic,
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(26),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withAlpha(115),
            blurRadius: isPlaying ? 32 : 20,
            offset: const Offset(0, 14),
          ),
          BoxShadow(
            color: accent.withAlpha(isPlaying ? 55 : 20),
            blurRadius: isPlaying ? 36 : 18,
            spreadRadius: isPlaying ? 1 : 0,
          ),
        ],
      ),
      child: TrackArtwork(
        imageUrl: track.artworkUrl,
        localPath: track.localCoverPath,
        seed: track.accentSeed,
        size: size,
        radius: 26,
      ),
    );
  }
}

/// Big, high-contrast 3-line flashing lyrics display optimized for quick
/// at-a-glance readability in Car / DAP Mode.
class _CarDapFlashingLyrics extends StatelessWidget {
  const _CarDapFlashingLyrics({
    required this.lyricsDoc,
    required this.isLoading,
    required this.positionListenable,
    required this.accent,
    required this.tokens,
    required this.compact,
    required this.centered,
    required this.onSeek,
    super.key,
  });

  final LyricsDocument? lyricsDoc;
  final bool isLoading;
  final ValueListenable<Duration> positionListenable;
  final Color accent;
  final SkiftThemeTokens tokens;
  final bool compact;
  final bool centered;
  final ValueChanged<Duration> onSeek;

  @override
  Widget build(BuildContext context) {
    final doc = lyricsDoc;
    final align = centered ? TextAlign.center : TextAlign.left;
    final crossAlign =
        centered ? CrossAxisAlignment.center : CrossAxisAlignment.start;

    if (doc == null) {
      return Align(
        alignment: centered ? Alignment.center : Alignment.centerLeft,
        child: Text(
          isLoading ? 'Syncing lyrics...' : '',
          textAlign: align,
          style: TextStyle(
            color: tokens.inkMuted.withAlpha(150),
            fontSize: compact ? 15 : 17,
            fontWeight: FontWeight.w600,
          ),
        ),
      );
    }

    if (doc.hasSynced) {
      final lines = doc.syncedLines;
      return ValueListenableBuilder<Duration>(
        valueListenable: positionListenable,
        builder: (context, pos, _) {
          final activeIdx = doc.activeIndexAt(pos);
          final safeActive = activeIdx.clamp(0, lines.length - 1);
          final prevText = (activeIdx > 0 && activeIdx - 1 < lines.length)
              ? lines[activeIdx - 1].text.trim()
              : '';
          final currentLine = activeIdx >= 0 ? lines[safeActive] : lines.first;
          final currentText = currentLine.text.trim();
          final nextIdx = activeIdx >= 0 ? activeIdx + 1 : 1;
          final nextText =
              nextIdx < lines.length ? lines[nextIdx].text.trim() : '';

          final activeSize = compact ? 25.0 : 32.0;
          final sideSize = compact ? 16.5 : 19.5;

          return AnimatedSwitcher(
            duration: const Duration(milliseconds: 280),
            switchInCurve: Curves.easeOutCubic,
            switchOutCurve: Curves.easeInCubic,
            transitionBuilder: (child, anim) {
              final slide = Tween<Offset>(
                begin: const Offset(0, 0.16),
                end: Offset.zero,
              ).animate(anim);
              final scale = Tween<double>(begin: 0.96, end: 1.0).animate(anim);
              return FadeTransition(
                opacity: anim,
                child: SlideTransition(
                  position: slide,
                  child: ScaleTransition(scale: scale, child: child),
                ),
              );
            },
            child: Column(
              key: ValueKey<int>(activeIdx),
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: crossAlign,
              children: [
                if (prevText.isNotEmpty)
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () {
                      HapticFeedback.selectionClick();
                      onSeek(lines[activeIdx - 1].timestamp);
                    },
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Text(
                        prevText,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: align,
                        style: TextStyle(
                          color: tokens.ink.withAlpha(90),
                          fontSize: sideSize,
                          fontWeight: FontWeight.w600,
                          height: 1.2,
                        ),
                      ),
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Text(
                    currentText.isNotEmpty ? currentText : '♪',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    textAlign: align,
                    style: TextStyle(
                      color: tokens.ink,
                      fontSize: activeSize,
                      fontWeight: FontWeight.w900,
                      height: 1.12,
                      letterSpacing: -0.45,
                      shadows: [
                        Shadow(
                          color: accent.withAlpha(135),
                          blurRadius: 22,
                        ),
                      ],
                    ),
                  ),
                ),
                if (nextText.isNotEmpty)
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () {
                      HapticFeedback.selectionClick();
                      onSeek(lines[nextIdx].timestamp);
                    },
                    child: Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(
                        nextText,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: align,
                        style: TextStyle(
                          color: tokens.ink.withAlpha(122),
                          fontSize: sideSize,
                          fontWeight: FontWeight.w600,
                          height: 1.2,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          );
        },
      );
    }

    if (doc.hasPlain) {
      final plainLines = doc.plainLyrics
          .split('\n')
          .map((l) => l.trim())
          .where((l) => l.isNotEmpty)
          .take(3)
          .toList(growable: false);
      if (plainLines.isEmpty) return const SizedBox.shrink();
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: crossAlign,
        children: [
          for (var i = 0; i < plainLines.length; i++)
            Padding(
              padding: EdgeInsets.only(top: i == 0 ? 0 : 6),
              child: Text(
                plainLines[i],
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: align,
                style: TextStyle(
                  color: i == 0 ? tokens.ink : tokens.ink.withAlpha(115),
                  fontSize: i == 0
                      ? (compact ? 24.0 : 29.0)
                      : (compact ? 16.5 : 19.0),
                  fontWeight: i == 0 ? FontWeight.w900 : FontWeight.w600,
                  height: 1.15,
                  letterSpacing: i == 0 ? -0.35 : 0,
                  shadows: i == 0
                      ? [Shadow(color: accent.withAlpha(110), blurRadius: 18)]
                      : null,
                ),
              ),
            ),
        ],
      );
    }

    return const SizedBox.shrink();
  }
}

class _CarActionButton extends StatelessWidget {
  const _CarActionButton({
    required this.icon,
    required this.label,
    required this.size,
    required this.onPressed,
    required this.tokens,
    this.iconSize = 28,
    this.iconColor,
    this.surfaceColor,
    this.borderColor,
    this.superHeartJigg = false,
    this.isHeartLiked = false,
    this.heartBurstColor,
  });

  final IconData icon;
  final String label;
  final double size;
  final double iconSize;
  final Color? iconColor;
  final Color? surfaceColor;
  final Color? borderColor;
  final VoidCallback onPressed;
  final SkiftThemeTokens tokens;
  final bool superHeartJigg;
  final bool isHeartLiked;
  final Color? heartBurstColor;

  @override
  Widget build(BuildContext context) {
    final Widget rawIcon = Icon(
      icon,
      size: iconSize,
      color: iconColor ?? tokens.ink,
    );
    final Widget iconWidget = superHeartJigg
        ? SuperHeartJigg(
            isLiked: isHeartLiked,
            burstColor: heartBurstColor ?? iconColor ?? tokens.accent,
            burstRadius: (size * 0.55).clamp(22.0, 32.0),
            child: rawIcon,
          )
        : rawIcon;

    if (tokens.isMinxM3e) {
      return RepaintBoundary(
        child: JiggTapRegion(
          enabled: superHeartJigg,
          child: MinxM3eSpringTap(
            semanticLabel: label,
            onTap: onPressed,
            child: Container(
              width: size,
              height: size,
              decoration: BoxDecoration(
                color: surfaceColor ??
                    MinxM3ePlayerPalette.tonalButtonFill(context,
                        active: false),
                borderRadius: BorderRadius.circular(size * 0.36),
                border: Border.all(
                  color: borderColor ?? MinxM3ePlayerPalette.border(context),
                  width: 0.85,
                ),
              ),
              child: Center(child: iconWidget),
            ),
          ),
        ),
      );
    }
    return Semantics(
      button: true,
      label: label,
      child: JiggTapRegion(
        enabled: superHeartJigg,
        child: SizedBox(
          width: size,
          height: size,
          child: Material(
            color: surfaceColor ?? tokens.surface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
              side: BorderSide(color: borderColor ?? tokens.border),
            ),
            child: InkWell(
              borderRadius: BorderRadius.circular(18),
              onTap: onPressed,
              child: Center(child: iconWidget),
            ),
          ),
        ),
      ),
    );
  }
}
