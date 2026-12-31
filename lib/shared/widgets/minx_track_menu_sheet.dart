import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/models/music_style.dart';
import '../../core/downloads/music_download_controller.dart';
import '../../core/models/media_track.dart';
import '../../core/providers/skift_providers.dart';
import '../../core/theme/skift_theme.dart';
import '../../features/discovery/discovery_sheet.dart';
import '../../core/share/music_share_service.dart';
import '../../features/player/now_playing_sheet.dart';
import 'minx_m3e_kit.dart';
import 'track_artwork.dart';
import 'track_download_share_actions.dart';

/// Unified MinX-M3E long-press / 3-dot Track Action Sheet.
///
/// Adapts seamlessly to both **MinimalX** and **Material 3 Expressive**
/// (including the MinimalX Expressive Icons opt-in), with balanced 2-up quick
/// CTAs and cleanly aligned grouped action rows.
class MinxTrackMenuSheet extends ConsumerWidget {
  const MinxTrackMenuSheet({
    required this.track,
    required this.queue,
    this.showLyricsAndFx = true,
    super.key,
  });

  final MediaTrack track;
  final List<MediaTrack> queue;
  final bool showLyricsAndFx;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dark = MinxPalette.isDark(context);
    final expressive = MinxPalette.isExpressive(context);
    final expressiveIcons = MinxPalette.useExpressiveIcons(context);
    final favs = ref.watch(favoriteTrackIdsProvider);
    final isFav = favs.contains(track.id);
    final downloadState = ref.watch(musicDownloadProvider);
    final record = downloadState.recordFor(track);
    final task = downloadState.activeTaskFor(track);
    final canDownload =
        MusicDownloadController.canDownloadTrack(track) || record != null;
    final spec = minxTrackBadgeSpec(track, context);
    final isRadio = track.isLive || track.provider == TrackProvider.radio;

    final queueColor = expressiveIcons
        ? (dark ? const Color(0xFF8BB8E8) : const Color(0xFF4A78A8))
        : MinxPalette.accentBlueDark;
    final lyricsColor = expressiveIcons
        ? (dark ? const Color(0xFFB59AE8) : const Color(0xFF6B53A6))
        : MinxPalette.accentPinkDark;
    final fxColor = expressiveIcons
        ? (dark ? const Color(0xFF84C9C2) : const Color(0xFF39827B))
        : MinxPalette.accentTealDark;
    final dlColor = expressiveIcons
        ? (dark ? const Color(0xFF8FD1A4) : const Color(0xFF1E6B3B))
        : MinxPalette.accentGreenDark;
    final shareColor = expressiveIcons
        ? (dark ? const Color(0xFFDFB885) : const Color(0xFF9E753E))
        : MinxPalette.accentOrangeDark;
    final heartAccent = expressiveIcons
        ? (dark ? const Color(0xFFE598AC) : const Color(0xFFB8546E))
        : MinxPalette.accentRedDark;

    final sheetBg = dark ? SkiftPalette.graphite : MinxPalette.canvas(context);

    final actionRows = <Widget>[
      if (!isRadio)
        MinxGroupedRow(
          icon: Icons.tune_rounded,
          iconColor: fxColor,
          title: 'Discovery controls',
          onTap: () => DiscoverySheet.show(context, track),
        ),
      if (!isRadio)
        MinxGroupedRow(
          key: const Key('minx_track_menu_play_next'),
          icon: Icons.playlist_play_rounded,
          iconColor: queueColor,
          title: 'Play Next',
          subtitle: 'Play immediately after current song',
          showChevron: false,
          onTap: () {
            HapticFeedback.selectionClick();
            ref.read(audioControllerProvider.notifier).playNext(track);
            Navigator.of(context).pop();
            showTrackActionFeedback(
              context,
              'Playing "${context.musicTitle(track.title)}" next.',
            );
          },
        ),
      MinxGroupedRow(
        key: const Key('minx_track_menu_up_next'),
        icon: expressiveIcons
            ? Icons.playlist_add_rounded
            : Icons.queue_music_rounded,
        iconColor: queueColor,
        title: 'Add to Queue',
        subtitle: 'Append to current queue',
        showChevron: false,
        onTap: () {
          HapticFeedback.selectionClick();
          ref.read(audioControllerProvider.notifier).addToQueue(track);
          Navigator.of(context).pop();
          showTrackActionFeedback(
            context,
            'Added "${context.musicTitle(track.title)}" to queue.',
          );
        },
      ),
      if (showLyricsAndFx && !isRadio) ...[
        MinxGroupedRow(
          key: const Key('minx_track_menu_lyrics'),
          icon: expressiveIcons
              ? Icons.lyrics_rounded
              : Icons.subtitles_outlined,
          iconColor: lyricsColor,
          title: 'Synced Lyrics',
          subtitle: 'Play & open live lyrics',
          onTap: () {
            HapticFeedback.selectionClick();
            ref
                .read(audioControllerProvider.notifier)
                .playTrack(track, queue: queue);
            Navigator.of(context).pop();
            NowPlayingSheet.show(context, initialTab: NowPlayingTab.lyrics);
          },
        ),
        MinxGroupedRow(
          key: const Key('minx_track_menu_fx'),
          icon: expressiveIcons ? Icons.equalizer_rounded : Icons.tune_outlined,
          iconColor: fxColor,
          title: 'Sound Lab FX',
          subtitle: 'Play & open audio effects',
          onTap: () {
            HapticFeedback.selectionClick();
            ref
                .read(audioControllerProvider.notifier)
                .playTrack(track, queue: queue);
            Navigator.of(context).pop();
            NowPlayingSheet.show(context, initialTab: NowPlayingTab.fx);
          },
        ),
      ],
      if (canDownload)
        _buildDownloadRow(
          context: context,
          ref: ref,
          record: record,
          task: task,
          dlColor: dlColor,
          expressiveIcons: expressiveIcons,
        ),
      MinxGroupedRow(
        trailing: trackCopyLinkButton(context, ref, track),
        key: const Key('track_option_share'),
        icon: expressiveIcons ? Icons.ios_share_rounded : Icons.share_outlined,
        iconColor: shareColor,
        title: 'Share Music',
        subtitle: MusicShareService.buildShareUrl(track).isNotEmpty
            ? 'Share link or track details'
            : 'Share track details',
        showChevron: false,
        onTap: () async {
          HapticFeedback.selectionClick();
          final messenger = ScaffoldMessenger.maybeOf(context);
          final shareService = ref.read(musicShareServiceProvider);
          Navigator.of(context).pop();
          final result = await shareService.shareTrack(track);
          if (result.outcome == ShareMusicOutcome.copiedToClipboard ||
              result.outcome == ShareMusicOutcome.failed) {
            if (context.mounted) {
              showTrackActionFeedback(
                context,
                result.feedbackMessage,
                isError: !result.isSuccess,
              );
            } else if (messenger != null) {
              messenger
                ..hideCurrentSnackBar()
                ..showSnackBar(
                  SnackBar(
                    behavior: SnackBarBehavior.floating,
                    duration: const Duration(seconds: 3),
                    content: Text(result.feedbackMessage),
                  ),
                );
            }
          }
        },
      ),
    ];

    return Material(
      key: const Key('minx_track_menu_sheet'),
      color: sheetBg,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(expressive ? 28 : 24),
        ),
      ),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(18, 10, 18, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [

              // Track hero header card
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: MinxPalette.groupedSurface(context),
                  borderRadius: BorderRadius.circular(expressive ? 20 : 16),
                  border: Border.all(
                    color: MinxPalette.glassBorder(context),
                    width: 0.75,
                  ),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    TrackArtwork(
                      imageUrl: track.effectiveArtwork,
                      localPath: track.localCoverPath,
                      seed: track.accentSeed,
                      size: 52,
                      radius: expressive ? 14 : 10,
                      isLive: track.isLive,
                      fallbackVideoId: track.videoId ?? '',
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            context.musicTitle(track.title),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 15.5,
                              fontWeight: FontWeight.w700,
                              letterSpacing: -0.25,
                              color: MinxPalette.label(context),
                            ),
                          ),
                          const SizedBox(height: 3),
                          Row(
                            children: [
                              MinxFidelityBadge(
                                label: spec.label,
                                icon: spec.icon,
                                accent: spec.accent,
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  track.artist.isNotEmpty
                                      ? context.musicArtist(track.artist)
                                      : 'Unknown artist',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    color: MinxPalette.secondaryLabel(context),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    if (track.provider == TrackProvider.ytmusic) ...[
                      const SizedBox(width: 10),
                      const MinxProviderIcon(
                        brand: MinxProviderBrand.ytMusic,
                        size: 30,
                      ),
                    ] else if (track.provider == TrackProvider.soundcloud) ...[
                      const SizedBox(width: 10),
                      const MinxProviderIcon(
                        brand: MinxProviderBrand.soundCloud,
                        size: 30,
                      ),
                    ],
                  ],
                ),
              ),

              const SizedBox(height: 12),

              // 2-up aligned primary action buttons (Play Now & Like)
              Row(
                children: [
                  Expanded(
                    child: _MinxMenuQuickButton(
                      key: const Key('minx_track_menu_play_btn'),
                      icon: Icons.play_arrow_rounded,
                      label: 'Play Now',
                      primary: true,
                      onTap: () {
                        HapticFeedback.selectionClick();
                        ref
                            .read(audioControllerProvider.notifier)
                            .playTrack(track, queue: queue);
                        Navigator.of(context).pop();
                      },
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _MinxMenuQuickButton(
                      key: const Key('minx_track_menu_like_btn'),
                      icon: isFav
                          ? Icons.favorite_rounded
                          : Icons.favorite_border_rounded,
                      iconColor: isFav ? heartAccent : null,
                      label: isFav ? 'Liked' : 'Like',
                      primary: false,
                      onTap: () {
                        HapticFeedback.selectionClick();
                        final next = Set<String>.from(favs);
                        if (isFav) {
                          next.remove(track.id);
                        } else {
                          next.add(track.id);
                        }
                        ref.read(favoriteTrackIdsProvider.notifier).state =
                            next;
                        ref
                            .read(listeningTasteProvider.notifier)
                            .toggleLikedTrack(track, !isFav);
                        Navigator.of(context).pop();
                      },
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 12),

              // Cleanly aligned grouped actions card
              MinxGroupedCard(
                dividerIndent: 58,
                children: actionRows,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDownloadRow({
    required BuildContext context,
    required WidgetRef ref,
    required DownloadedTrackRecord? record,
    required ActiveDownloadTask? task,
    required Color dlColor,
    required bool expressiveIcons,
  }) {
    final isInFlight = task?.isInFlight == true;
    final isFailed = task?.status == DownloadTaskStatus.failed;
    final isDownloaded = record != null;

    if (isInFlight && task != null) {
      final reduceMotion = ref.watch(
        appSettingsProvider.select((s) => s.reduceMotion),
      );
      return Padding(
        key: const Key('track_option_download_progress'),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        child: Row(
          children: [
            SizedBox(
              width: expressiveIcons ? 34 : 30,
              height: expressiveIcons ? 34 : 30,
              child: Center(
                child: AnimatedDownloadingIcon(
                  progress: task.progress,
                  color: dlColor,
                  size: 23,
                  strokeWidth: 2.2,
                  reduceMotion: reduceMotion,
                ),
              ),
            ),
            const SizedBox(width: 13),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Downloading music',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w500,
                      letterSpacing: -0.2,
                      color: MinxPalette.label(context),
                    ),
                  ),
                  const SizedBox(height: 4),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(999),
                    child: LinearProgressIndicator(
                      value: task.progress,
                      minHeight: 3.5,
                      backgroundColor: MinxPalette.elevatedFill(context),
                      valueColor: AlwaysStoppedAnimation<Color>(dlColor),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            _MinxInlineActionChip(
              key: const Key('track_option_download_cancel'),
              label: 'Cancel',
              color: MinxPalette.secondaryLabel(context),
              onTap: () {
                HapticFeedback.selectionClick();
                ref
                    .read(musicDownloadProvider.notifier)
                    .cancelDownload(task.trackId);
              },
            ),
          ],
        ),
      );
    }

    if (isDownloaded) {
      return MinxGroupedRow(
        key: const Key('track_option_downloaded'),
        icon: Icons.check_circle_rounded,
        iconColor: dlColor,
        title: 'Downloaded',
        subtitle: '${record.compactSubtitle} · tap to change quality',
        showChevron: false,
        onTap: MusicDownloadController.canDownloadTrack(track)
            ? () {
                HapticFeedback.selectionClick();
                unawaited(
                  promptDownloadWithQualityPicker(
                    context,
                    ref,
                    track,
                    replaceExisting: true,
                  ),
                );
              }
            : null,
        trailing: _MinxInlineActionChip(
          key: const Key('track_option_download_remove'),
          label: 'Remove',
          color: MinxPalette.isDark(context)
              ? const Color(0xFFE08898)
              : const Color(0xFFB54258),
          onTap: () async {
            HapticFeedback.selectionClick();
            final messenger = ScaffoldMessenger.maybeOf(context);
            final removed = await ref
                .read(musicDownloadProvider.notifier)
                .deleteDownload(track);
            if (!context.mounted) return;
            if (removed && messenger != null) {
              showTrackActionFeedback(
                context,
                'Removed "${context.musicTitle(track.title)}" from downloads.',
              );
            }
          },
        ),
      );
    }

    return MinxGroupedRow(
      key: const Key('track_option_download'),
      icon: expressiveIcons
          ? Icons.download_done_rounded
          : Icons.arrow_downward_rounded,
      iconColor: isFailed
          ? (MinxPalette.isDark(context)
              ? const Color(0xFFE08898)
              : const Color(0xFFB54258))
          : dlColor,
      title: isFailed ? 'Retry Download' : 'Download Music',
      subtitle: isFailed
          ? (task?.errorMessage ?? 'Failed · tap to choose quality')
          : 'Choose quality (FLAC, 320k, Opus/AAC)',
      showChevron: false,
      onTap: () {
        HapticFeedback.selectionClick();
        unawaited(
          promptDownloadWithQualityPicker(context, ref, track),
        );
      },
    );
  }
}

class _MinxMenuQuickButton extends StatelessWidget {
  const _MinxMenuQuickButton({
    required this.icon,
    required this.label,
    required this.primary,
    required this.onTap,
    this.iconColor,
    super.key,
  });

  final IconData icon;
  final String label;
  final bool primary;
  final VoidCallback onTap;
  final Color? iconColor;

  @override
  Widget build(BuildContext context) {
    final expressive = MinxPalette.isExpressive(context);
    final bg = primary
        ? MinxPalette.monoPillBg(context)
        : MinxPalette.groupedSurface(context);
    final fg = primary
        ? MinxPalette.monoPillFg(context)
        : MinxPalette.label(context);
    final radius = BorderRadius.circular(expressive ? 999 : 13);

    return Material(
      color: bg,
      borderRadius: radius,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        borderRadius: radius,
        onTap: onTap,
        child: Container(
          height: 46,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: BoxDecoration(
            borderRadius: radius,
            border: primary
                ? null
                : Border.all(
                    color: MinxPalette.glassBorder(context),
                    width: 0.75,
                  ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 19, color: iconColor ?? fg),
              const SizedBox(width: 7),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.15,
                    color: fg,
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

class _MinxInlineActionChip extends StatelessWidget {
  const _MinxInlineActionChip({
    required this.label,
    required this.color,
    required this.onTap,
    super.key,
  });

  final String label;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: color.withAlpha(MinxPalette.isDark(context) ? 34 : 24),
      shape: const StadiumBorder(),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ),
      ),
    );
  }
}
