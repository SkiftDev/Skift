import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/models/music_style.dart';
import '../../../shared/widgets/library_interactions.dart';

import '../../../core/local/local_library_controller.dart';
import '../../../core/local/local_library_models.dart';
import '../../../core/local/local_track_parser.dart';
import '../../../core/models/media_track.dart';
import '../../../core/providers/skift_providers.dart';
import '../../../core/share/music_share_service.dart';
import '../../../core/theme/skift_scroll_behavior.dart';
import '../../../core/theme/skift_theme.dart';
import '../../../shared/widgets/classic_settings_icons.dart';
import '../../../shared/widgets/skift_floating_more_modal.dart';
import '../../../shared/widgets/skift_luxury_switch.dart';
import '../../../shared/widgets/source_badge.dart';
import '../../../shared/widgets/track_artwork.dart';
import '../../../shared/widgets/track_download_share_actions.dart';
import '../../../shared/widgets/tyfs_icons.dart';
import 'library_artwork.dart';
import 'collection_hero.dart';
import 'flac_authenticity_card.dart';

/// Accent tint for a local audio format pill, respecting minimal monochrome mode.
Color localFormatTint(String format, SkiftThemeTokens tokens) {
  if (tokens.monochromeArt) return tokens.ink;
  return switch (format.toUpperCase()) {
    'HI-RES' => tokens.amber,
    'FLAC' => SkiftPalette.iceCyan,
    'WAV' => tokens.violet,
    'OPUS' || 'OGG' => tokens.sunnyYellow,
    'M4A' || 'AAC' => tokens.tangerine,
    'MP3' => tokens.accent,
    _ => tokens.inkMuted,
  };
}

/// Dedicated power action sheet for an on-device local audio track.
class LocalTrackActionSheet extends ConsumerWidget {
  const LocalTrackActionSheet({
    required this.track,
    required this.queue,
    this.onFilterToFolder,
    super.key,
  });

  final MediaTrack track;
  final List<MediaTrack> queue;
  final ValueChanged<String>? onFilterToFolder;

  static Future<void> show(
    BuildContext context, {
    required MediaTrack track,
    required List<MediaTrack> queue,
    ValueChanged<String>? onFilterToFolder,
  }) {
    HapticFeedback.selectionClick();
    return showSkiftFloatingMoreModal<void>(
      context,
      barrierLabel: 'Local track options',
      builder: (_) => LocalTrackActionSheet(
        track: track,
        queue: queue,
        onFilterToFolder: onFilterToFolder,
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.tokens;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primaryInk = isDark ? Colors.white : const Color(0xFF0E1015);
    final mutedInk =
        isDark ? Colors.white.withAlpha(156) : const Color(0xFF5A6070);
    final libState = ref.watch(localLibraryProvider);
    final liveTrack =
        libState.tracks.where((t) => t.id == track.id).firstOrNull ?? track;
    final meta = libState.metaFor(liveTrack);
    final favs = ref.watch(favoriteTrackIdsProvider);
    final taste = ref.watch(listeningTasteProvider);
    final isFav = favs.contains(liveTrack.id) ||
        taste.likedTracks.any((e) => e.trackId == liveTrack.id);
    final isPendingCover = libState.pendingCoverTrackIds.contains(liveTrack.id);

    final specParts = <String>[
      meta.audioSpecLabel,
      if (meta.sizeBytes > 0) formatByteSize(meta.sizeBytes),
      if (liveTrack.durationSec > 0) liveTrack.formattedDuration,
    ];

    return SkiftFloatingMoreModal(
      key: Key('local_track_action_sheet_${liveTrack.id}'),
      maxWidth: 304,
      header: Row(
        children: [
          TrackArtwork(
            imageUrl: liveTrack.artworkUrl,
            localPath: liveTrack.localCoverPath,
            seed: liveTrack.accentSeed,
            size: 46,
            radius: 11,
            deviceCover: true,
            isLoadingCover: isPendingCover,
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  context.musicTitle(liveTrack.title),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: primaryInk,
                    fontSize: 14,
                  ),
                ),
                const SizedBox(height: 1.5),
                Text(
                  liveTrack.album.isNotEmpty
                      ? '${context.musicArtist(liveTrack.artist)} · ${liveTrack.album}'
                      : context.musicArtist(liveTrack.artist),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.bodySmall?.copyWith(
                    color: mutedInk,
                    fontSize: 11.6,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  specParts.join(' · '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: SkiftTheme.mono(
                    color: localFormatTint(meta.badgeLabel, tokens),
                    size: 9.2,
                    weight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      children: [
        SkiftFloatingMoreItem(
          key: const Key('local_sheet_play_now'),
          icon: Icons.play_arrow_rounded,
          classicSvg: ClassicSettingsIcons.playTriangle,
          iconColor: tokens.accent,
          label: 'Play now',
          onTap: () {
            Navigator.of(context).pop();
            ref
                .read(audioControllerProvider.notifier)
                .playTrack(liveTrack, queue: queue);
          },
        ),
        SkiftFloatingMoreItem(
          key: const Key('local_sheet_play_next'),
          icon: Icons.playlist_play_rounded,
          classicSvg: ClassicSettingsIcons.playNextList,
          label: 'Play Next',
          onTap: () {
            ref.read(audioControllerProvider.notifier).playNext(liveTrack);
            Navigator.of(context).pop();
            showTrackActionFeedback(
              context,
              'Playing "${context.musicTitle(liveTrack.title)}" next',
            );
          },
        ),
        SkiftFloatingMoreItem(
          key: const Key('local_sheet_add_queue'),
          icon: Icons.queue_music_rounded,
          classicSvg: ClassicSettingsIcons.addToQueueList,
          label: 'Add to Up Next',
          onTap: () {
            ref.read(audioControllerProvider.notifier).addToQueue(liveTrack);
            Navigator.of(context).pop();
            showTrackActionFeedback(
              context,
              'Added "${context.musicTitle(liveTrack.title)}" to Up Next',
            );
          },
        ),
        SkiftFloatingMoreItem(
          key: const Key('local_sheet_toggle_like'),
          icon: isFav ? Icons.favorite_rounded : Icons.favorite_outline_rounded,
          classicSvg: ClassicSettingsIcons.heart,
          iconColor: isFav ? tokens.coral : null,
          label: isFav ? 'Remove favorite' : 'Add to favorites',
          onTap: () {
            final next = Set<String>.from(favs);
            final nowLiked = !isFav;
            if (nowLiked) {
              next.add(liveTrack.id);
            } else {
              next.remove(liveTrack.id);
            }
            ref.read(favoriteTrackIdsProvider.notifier).state = next;
            ref
                .read(listeningTasteProvider.notifier)
                .toggleLikedTrack(liveTrack, nowLiked);
            Navigator.of(context).pop();
          },
        ),
        const SkiftFloatingMoreDivider(),
        SkiftFloatingMoreItem(
          key: const Key('local_sheet_edit_tags'),
          icon: Icons.edit_note_rounded,
          classicSvg: ClassicSettingsIcons.pencil,
          iconColor: tokens.accent,
          label: 'Edit Track Info',
          subtitle: meta.hasCustomMetadata
              ? 'Custom tags applied'
              : 'Title, artist, album, genre & year',
          onTap: () {
            Navigator.of(context).pop();
            LocalTrackTagEditorSheet.show(
              context,
              track: liveTrack,
              meta: meta,
            );
          },
        ),
        SkiftFloatingMoreItem(
          key: const Key('local_sheet_refetch_cover'),
          icon: Icons.refresh_rounded,
          classicSvg: ClassicSettingsIcons.syncArrows,
          label: 'Re-fetch Cover Artwork',
          subtitle: liveTrack.localCoverPath.isNotEmpty
              ? 'Source: ${_coverSourceDisplay(meta.coverSource)}'
              : 'Embedded art, iTunes, Deezer & YTM',
          onTap: () async {
            Navigator.of(context).pop();
            final ok = await ref
                .read(localLibraryProvider.notifier)
                .refetchTrackCover(liveTrack.id);
            if (context.mounted) {
              showTrackActionFeedback(
                context,
                ok
                    ? 'Updated private cover for "${context.musicTitle(liveTrack.title)}"'
                    : 'No new cover found for "${context.musicTitle(liveTrack.title)}"',
              );
            }
          },
        ),
        if (!kIsWeb)
          SkiftFloatingMoreItem(
            key: const Key('local_sheet_custom_cover'),
            icon: Icons.image_outlined,
            classicSvg: ClassicSettingsIcons.imageFrame,
            label: 'Choose Custom Cover',
            subtitle: 'Pick JPG, PNG, or WEBP from device',
            onTap: () async {
              Navigator.of(context).pop();
              final ok = await ref
                  .read(localLibraryProvider.notifier)
                  .pickCustomCoverForTrack(liveTrack.id);
              if (context.mounted && ok) {
                showTrackActionFeedback(
                  context,
                  'Saved custom cover privately',
                );
              }
            },
          ),
        SkiftFloatingMoreItem(
          key: const Key('local_sheet_file_details'),
          icon: Icons.info_outline_rounded,
          classicSvg: ClassicSettingsIcons.infoCircle,
          label: 'File Inspector & Spec',
          subtitle: meta.parentFolderName,
          onTap: () {
            Navigator.of(context).pop();
            LocalFileDetailsSheet.show(
              context,
              track: liveTrack,
              meta: meta,
              onFilterToFolder: onFilterToFolder,
            );
          },
        ),
        if (onFilterToFolder != null && meta.parentFolder.isNotEmpty)
          SkiftFloatingMoreItem(
            key: const Key('local_sheet_open_folder'),
            icon: Icons.folder_open_rounded,
            classicSvg: ClassicSettingsIcons.musicFolder,
            iconColor: SkiftPalette.iceCyan,
            label: 'Filter by "${meta.parentFolderName}"',
            onTap: () {
              Navigator.of(context).pop();
              onFilterToFolder!(meta.parentFolder);
            },
          ),
        SkiftFloatingMoreItem(
          trailing: trackCopyLinkButton(context, ref, liveTrack),
          key: const Key('track_option_share'),
          icon: Icons.ios_share_rounded,
          classicSvg: ClassicSettingsIcons.shareUpload,
          label: 'Share',
          onTap: () async {
            final shareService = ref.read(musicShareServiceProvider);
            Navigator.of(context).pop();
            final res = await shareService.shareTrack(liveTrack);
            if ((res.outcome == ShareMusicOutcome.copiedToClipboard ||
                    res.outcome == ShareMusicOutcome.failed) &&
                context.mounted) {
              showTrackActionFeedback(
                context,
                res.feedbackMessage,
                isError: !res.isSuccess,
              );
            }
          },
        ),
        const SkiftFloatingMoreDivider(),
        SkiftFloatingMoreItem(
          key: const Key('local_sheet_hide_track'),
          icon: Icons.visibility_off_outlined,
          classicSvg: ClassicSettingsIcons.eyeOff,
          label: 'Hide from Library',
          subtitle: 'Keeps file safe on storage',
          onTap: () async {
            Navigator.of(context).pop();
            await ref
                .read(localLibraryProvider.notifier)
                .hideTrackFromLibrary(liveTrack);
            if (context.mounted) {
              showTrackActionFeedback(
                context,
                'Hid "${context.musicTitle(liveTrack.title)}" (restore anytime in Manage Crate)',
              );
            }
          },
        ),
        if (!kIsWeb && liveTrack.localFilePath.isNotEmpty)
          SkiftFloatingMoreItem(
            key: const Key('local_sheet_delete_file'),
            icon: Icons.delete_outline_rounded,
            classicSvg: ClassicSettingsIcons.trash,
            destructive: true,
            label: 'Delete File from Device',
            onTap: () {
              Navigator.of(context).pop();
              _confirmDeleteFile(context, ref, liveTrack, meta);
            },
          ),
      ],
    );
  }

  static Future<void> _confirmDeleteFile(
    BuildContext context,
    WidgetRef ref,
    MediaTrack track,
    LocalTrackMeta meta,
  ) async {
    final tokens = context.tokens;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: tokens.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
          side: BorderSide(color: tokens.danger.withAlpha(140)),
        ),
        title: Text(
          'Delete audio file?',
          style: context.text.titleLarge?.copyWith(
            fontWeight: FontWeight.w800,
            color: tokens.ink,
          ),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'This permanently removes the file from your device storage and cannot be undone.',
              style: context.text.bodySmall?.copyWith(
                color: tokens.inkMuted,
                height: 1.45,
              ),
            ),
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: tokens.surfaceHigh,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: tokens.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    meta.fileName.isNotEmpty ? meta.fileName : track.title,
                    style: context.text.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: tokens.ink,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    track.localFilePath,
                    style: SkiftTheme.mono(
                      color: tokens.inkMuted,
                      size: 10,
                    ),
                  ),
                  if (meta.sizeBytes > 0) ...[
                    const SizedBox(height: 4),
                    Text(
                      '${meta.audioSpecLabel} · ${formatByteSize(meta.sizeBytes)}',
                      style: SkiftTheme.mono(
                        color: tokens.danger,
                        size: 10,
                        weight: FontWeight.w700,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text('Cancel', style: TextStyle(color: tokens.inkMuted)),
          ),
          FilledButton(
            key: const Key('local_confirm_delete_file_button'),
            style: FilledButton.styleFrom(
              backgroundColor: tokens.danger,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      final result = await ref
          .read(localLibraryProvider.notifier)
          .deleteTrackFileFromDevice(track);
      if (context.mounted) {
        showTrackActionFeedback(
          context,
          result.message,
          isError: !result.deleted,
        );
      }
    }
  }
}

/// Modal tag editor for local audio tracks (persists across folder rescans).
class LocalTrackTagEditorSheet extends ConsumerStatefulWidget {
  const LocalTrackTagEditorSheet({
    required this.track,
    required this.meta,
    super.key,
  });

  final MediaTrack track;
  final LocalTrackMeta meta;

  static Future<void> show(
    BuildContext context, {
    required MediaTrack track,
    required LocalTrackMeta meta,
  }) {
    return showSkiftGlassFeatureModal<void>(
      context,
      barrierLabel: 'Dismiss Edit Track Info',
      builder: (_) => LocalTrackTagEditorSheet(track: track, meta: meta),
    );
  }

  @override
  ConsumerState<LocalTrackTagEditorSheet> createState() =>
      _LocalTrackTagEditorSheetState();
}

class _LocalTrackTagEditorSheetState
    extends ConsumerState<LocalTrackTagEditorSheet> {
  late final TextEditingController _titleCtrl;
  late final TextEditingController _artistCtrl;
  late final TextEditingController _albumCtrl;
  late final TextEditingController _genreCtrl;
  late final TextEditingController _yearCtrl;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _titleCtrl = TextEditingController(text: widget.track.title);
    _artistCtrl = TextEditingController(text: widget.track.artist);
    _albumCtrl = TextEditingController(text: widget.track.album);
    _genreCtrl = TextEditingController(text: widget.meta.genre);
    _yearCtrl = TextEditingController(text: widget.meta.year);
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _artistCtrl.dispose();
    _albumCtrl.dispose();
    _genreCtrl.dispose();
    _yearCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final title = _titleCtrl.text.trim();
    if (title.isEmpty || _saving) return;
    setState(() => _saving = true);
    await ref.read(localLibraryProvider.notifier).updateTrackMetadata(
          widget.track.id,
          title: title,
          artist: _artistCtrl.text.trim(),
          album: _albumCtrl.text.trim(),
          genre: _genreCtrl.text.trim(),
          year: _yearCtrl.text.trim(),
        );
    if (!mounted) return;
    Navigator.of(context).pop();
    showTrackActionFeedback(context, 'Updated tags for "$title"');
  }

  Future<void> _reset() async {
    if (_saving) return;
    setState(() => _saving = true);
    await ref
        .read(localLibraryProvider.notifier)
        .resetTrackMetadata(widget.track.id);
    if (!mounted) return;
    Navigator.of(context).pop();
    showTrackActionFeedback(context, 'Restored original file tags');
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final fg = SkiftGlassFeatureModal.primaryInk(context);
    final muted = SkiftGlassFeatureModal.mutedInk(context);
    final softFill = SkiftGlassFeatureModal.cardFill(context);
    final line = SkiftGlassFeatureModal.hairline(context);
    final formatColor = localFormatTint(widget.meta.badgeLabel, tokens);

    Widget buildField({
      required Key fieldKey,
      required String label,
      required String hint,
      required TextEditingController controller,
      TextInputType? keyboardType,
    }) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label.toUpperCase(),
            style: SkiftTheme.mono(
              color: muted,
              size: 9.2,
              weight: FontWeight.w700,
              letterSpacing: 0.7,
            ),
          ),
          const SizedBox(height: 5),
          Container(
            constraints: const BoxConstraints(minHeight: 42),
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: softFill,
              borderRadius: BorderRadius.circular(11),
              border: Border.all(color: line, width: 0.75),
            ),
            child: Center(
              child: TextField(
                key: fieldKey,
                controller: controller,
                keyboardType: keyboardType,
                maxLines: 1,
                style: TextStyle(
                  color: fg,
                  fontSize: 13.8,
                  fontWeight: FontWeight.w500,
                ),
                decoration: InputDecoration(
                  filled: false,
                  fillColor: Colors.transparent,
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(vertical: 10),
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  disabledBorder: InputBorder.none,
                  hintText: hint,
                  hintStyle: TextStyle(
                    color: muted.withAlpha(140),
                    fontSize: 13.2,
                  ),
                ),
              ),
            ),
          ),
        ],
      );
    }

    return SkiftGlassFeatureModal(
      key: const Key('local_tag_editor_sheet'),
      title: 'Edit Track Info',
      subtitle: 'Private tags — original audio file stays untouched',
      children: [
        // Track identity preview strip
        Container(
          padding: const EdgeInsets.all(11),
          decoration: BoxDecoration(
            color: softFill,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: line, width: 0.7),
          ),
          child: Row(
            children: [
              TrackArtwork(
                imageUrl: widget.track.artworkUrl,
                localPath: widget.track.localCoverPath,
                seed: widget.track.accentSeed,
                size: 40,
                radius: 10,
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      context.musicTitle(widget.track.title),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.text.titleSmall?.copyWith(
                        color: fg,
                        fontWeight: FontWeight.w700,
                        fontSize: 13.5,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      widget.meta.audioSpecLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: SkiftTheme.mono(
                        color: formatColor,
                        size: 9.5,
                        weight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
              if (widget.meta.hasCustomMetadata) ...[
                const SizedBox(width: 8),
                GestureDetector(
                  key: const Key('local_tag_editor_reset_button'),
                  behavior: HitTestBehavior.opaque,
                  onTap: _saving ? null : _reset,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: tokens.coral.withAlpha(24),
                      borderRadius: BorderRadius.circular(9),
                      border: Border.all(
                        color: tokens.coral.withAlpha(105),
                        width: 0.75,
                      ),
                    ),
                    child: Text(
                      'Reset',
                      style: TextStyle(
                        color: tokens.coral,
                        fontSize: 11.2,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 14),

        // Structured Metadata Form Card
        Container(
          padding: const EdgeInsets.all(13),
          decoration: BoxDecoration(
            color: softFill,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: line, width: 0.7),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              buildField(
                fieldKey: const Key('local_tag_title_field'),
                label: 'Title',
                hint: 'Track title',
                controller: _titleCtrl,
              ),
              const SizedBox(height: 11),
              buildField(
                fieldKey: const Key('local_tag_artist_field'),
                label: 'Artist',
                hint: 'Artist name',
                controller: _artistCtrl,
              ),
              const SizedBox(height: 11),
              buildField(
                fieldKey: const Key('local_tag_album_field'),
                label: 'Album',
                hint: 'Album name (optional)',
                controller: _albumCtrl,
              ),
              const SizedBox(height: 11),
              Row(
                children: [
                  Expanded(
                    flex: 3,
                    child: buildField(
                      fieldKey: const Key('local_tag_genre_field'),
                      label: 'Genre',
                      hint: 'e.g. Synthwave',
                      controller: _genreCtrl,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 2,
                    child: buildField(
                      fieldKey: const Key('local_tag_year_field'),
                      label: 'Year',
                      hint: '2025',
                      controller: _yearCtrl,
                      keyboardType: TextInputType.number,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        SizedBox(
          width: double.infinity,
          height: 44,
          child: FilledButton(
            key: const Key('local_tag_save_button'),
            style: collectionActionStyle(
              minHeight: 44,
              fontSize: 14,
              padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 16),
            ),
            onPressed: _saving ? null : _save,
            child: const Text('Save Changes'),
          ),
        ),
      ],
    );
  }
}

/// Detailed audio & filesystem inspector sheet for a local track.
class LocalFileDetailsSheet extends StatelessWidget {
  const LocalFileDetailsSheet({
    required this.track,
    required this.meta,
    this.onFilterToFolder,
    super.key,
  });

  final MediaTrack track;
  final LocalTrackMeta meta;
  final ValueChanged<String>? onFilterToFolder;

  static Future<void> show(
    BuildContext context, {
    required MediaTrack track,
    required LocalTrackMeta meta,
    ValueChanged<String>? onFilterToFolder,
  }) {
    return showSkiftGlassFeatureModal<void>(
      context,
      barrierLabel: 'Dismiss File Inspector',
      builder: (_) => LocalFileDetailsSheet(
        track: track,
        meta: meta,
        onFilterToFolder: onFilterToFolder,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final fg = SkiftGlassFeatureModal.primaryInk(context);
    final muted = SkiftGlassFeatureModal.mutedInk(context);
    final softFill = SkiftGlassFeatureModal.cardFill(context);
    final line = SkiftGlassFeatureModal.hairline(context);
    final formatColor = localFormatTint(meta.badgeLabel, tokens);
    final modifiedDate = meta.modifiedEpochMs > 0
        ? _formatDateTime(
            DateTime.fromMillisecondsSinceEpoch(meta.modifiedEpochMs),
          )
        : 'Unknown';
    final tierShort =
        meta.isHighRes ? 'Hi-Res' : (meta.isLossless ? 'Lossless' : 'Lossy');

    return SkiftGlassFeatureModal(
      key: const Key('local_file_details_sheet'),
      title: 'File Inspector & Spec',
      subtitle: meta.audioSpecLabel,
      children: [
        // Hero Track Card + 3-up Segmented Audio Telemetry
        Container(
          padding: const EdgeInsets.all(13),
          decoration: BoxDecoration(
            color: softFill,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: line, width: 0.7),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  TrackArtwork(
                    imageUrl: track.artworkUrl,
                    localPath: track.localCoverPath,
                    seed: track.accentSeed,
                    size: 48,
                    radius: 12,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          context.musicTitle(track.title),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: context.text.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: fg,
                            fontSize: 14.2,
                            height: 1.2,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          context.musicArtist(track.artist),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: context.text.bodySmall?.copyWith(
                            color: muted,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: formatColor.withAlpha(28),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: formatColor.withAlpha(110),
                        width: 0.7,
                      ),
                    ),
                    child: Text(
                      meta.badgeLabel,
                      style: SkiftTheme.mono(
                        color: formatColor,
                        size: 9.5,
                        weight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 11),
                child: Divider(height: 0.65, thickness: 0.65, color: line),
              ),
              Row(
                children: [
                  Expanded(
                    child: _GlassStatCell(
                      label: 'TIER',
                      value: tierShort,
                      accentColor: formatColor,
                    ),
                  ),
                  Container(width: 0.65, height: 28, color: line),
                  Expanded(
                    child: _GlassStatCell(
                      label: 'SIZE',
                      value: meta.sizeBytes > 0
                          ? formatByteSize(meta.sizeBytes)
                          : '—',
                    ),
                  ),
                  Container(width: 0.65, height: 28, color: line),
                  Expanded(
                    child: _GlassStatCell(
                      label: 'LENGTH',
                      value:
                          track.durationSec > 0 ? track.formattedDuration : '—',
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // Audio & Metadata Section
        Padding(
          padding: const EdgeInsets.only(left: 2, bottom: 7),
          child: Text(
            'AUDIO & METADATA',
            style: SkiftTheme.mono(
              color: muted,
              size: 9.5,
              weight: FontWeight.w700,
              letterSpacing: 0.85,
            ),
          ),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          decoration: BoxDecoration(
            color: softFill,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: line, width: 0.7),
          ),
          child: Column(
            children: [
              _InspectorRow(
                label: 'FORMAT & SPEC',
                value: meta.audioSpecLabel,
                accentColor: formatColor,
              ),
              _InspectorRow(
                label: 'QUALITY TIER',
                value: meta.isHighRes
                    ? 'Hi-Res Studio Lossless'
                    : (meta.isLossless
                        ? 'CD-Quality Lossless'
                        : 'Compressed Local Audio'),
              ),
              if (meta.channels > 0)
                _InspectorRow(
                  label: 'CHANNELS',
                  value: meta.channels == 1
                      ? 'Mono (1 ch)'
                      : meta.channels == 2
                          ? 'Stereo (2 ch)'
                          : '${meta.channels} channels',
                ),
              if (track.album.isNotEmpty)
                _InspectorRow(label: 'ALBUM', value: track.album),
              if (meta.genre.isNotEmpty)
                _InspectorRow(label: 'GENRE', value: meta.genre),
              if (meta.year.isNotEmpty)
                _InspectorRow(label: 'YEAR', value: meta.year),
              _InspectorRow(
                label: 'COVER CRATE',
                value: track.localCoverPath.isNotEmpty
                    ? _coverSourceDisplay(meta.coverSource)
                    : 'No cover cached',
              ),
              _InspectorRow(
                label: 'MODIFIED',
                value: modifiedDate,
                isLast: true,
              ),
            ],
          ),
        ),
        if (track.localFilePath.toLowerCase().endsWith('.flac')) ...[
          const SizedBox(height: 12),
          FlacAuthenticityInspectorCard(
            filePath: track.localFilePath,
          ),
        ],
        const SizedBox(height: 14),

        // Storage Location Section
        Padding(
          padding: const EdgeInsets.only(left: 2, bottom: 7),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  'STORAGE LOCATION',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: SkiftTheme.mono(
                    color: muted,
                    size: 9.5,
                    weight: FontWeight.w700,
                    letterSpacing: 0.85,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              GestureDetector(
                key: const Key('local_copy_path_button'),
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  Clipboard.setData(
                    ClipboardData(text: track.localFilePath),
                  );
                  HapticFeedback.selectionClick();
                  showTrackActionFeedback(
                    context,
                    'Copied file path to clipboard',
                  );
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: softFill,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: line, width: 0.7),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      TyfsIcon(
                        TyfsIconGlyph.copy,
                        size: 12,
                        color: tokens.accent,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        'Copy path',
                        style: context.text.bodySmall?.copyWith(
                          color: tokens.accent,
                          fontWeight: FontWeight.w700,
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(13),
          decoration: BoxDecoration(
            color: softFill,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: line, width: 0.7),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                track.localFilePath.isNotEmpty
                    ? track.localFilePath
                    : 'Unavailable',
                style: SkiftTheme.mono(
                  color: fg,
                  size: 11,
                ),
              ),
              if (onFilterToFolder != null && meta.parentFolder.isNotEmpty) ...[
                const SizedBox(height: 10),
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    Navigator.of(context).pop();
                    onFilterToFolder!(meta.parentFolder);
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 11,
                      vertical: 7,
                    ),
                    decoration: BoxDecoration(
                      color: softFill,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: line, width: 0.75),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const TyfsIcon(
                          TyfsIconGlyph.folderMusic,
                          size: 14,
                          color: SkiftPalette.iceCyan,
                        ),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            'Browse "${meta.parentFolderName}"',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: context.text.bodySmall?.copyWith(
                              color: fg,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

/// Sort selector modal sheet for Device Files.
class LocalSortSheet extends StatelessWidget {
  const LocalSortSheet({
    required this.currentOption,
    required this.ascending,
    required this.onSelect,
    super.key,
  });

  final LocalSortOption currentOption;
  final bool ascending;
  final void Function(LocalSortOption option, bool ascending) onSelect;

  static Future<void> show(
    BuildContext context, {
    required LocalSortOption currentOption,
    required bool ascending,
    required void Function(LocalSortOption option, bool ascending) onSelect,
  }) {
    HapticFeedback.selectionClick();
    return showSkiftGlassFeatureModal<void>(
      context,
      barrierLabel: 'Dismiss Sort Device Files',
      builder: (_) => LocalSortSheet(
        currentOption: currentOption,
        ascending: ascending,
        onSelect: onSelect,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final fg = SkiftGlassFeatureModal.primaryInk(context);
    final softFill = SkiftGlassFeatureModal.cardFill(context);
    final line = SkiftGlassFeatureModal.hairline(context);

    return SkiftGlassFeatureModal(
      key: const Key('local_sort_sheet'),
      title: 'Sort Device Files',
      subtitle: 'Choose order & direction',
      children: [
        Align(
          alignment: Alignment.centerRight,
          child: _DirectionTogglePill(
            ascending: ascending,
            onToggle: () {
              HapticFeedback.selectionClick();
              onSelect(currentOption, !ascending);
              Navigator.of(context).pop();
            },
          ),
        ),
        const SizedBox(height: 10),
        for (final option in LocalSortOption.values)
          GestureDetector(
            key: Key('local_sort_option_${option.name}'),
            behavior: HitTestBehavior.opaque,
            onTap: () {
              HapticFeedback.selectionClick();
              final nextAsc = option == currentOption
                  ? !ascending
                  : option.defaultAscending;
              onSelect(option, nextAsc);
              Navigator.of(context).pop();
            },
            child: Container(
              margin: const EdgeInsets.only(bottom: 7),
              padding: const EdgeInsets.symmetric(
                horizontal: 14,
                vertical: 12,
              ),
              decoration: BoxDecoration(
                color: option == currentOption
                    ? tokens.accent.withAlpha(28)
                    : softFill,
                borderRadius: BorderRadius.circular(13),
                border: Border.all(
                  color: option == currentOption
                      ? tokens.accent.withAlpha(155)
                      : line,
                  width: 0.75,
                ),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      option.label,
                      style: context.text.titleSmall?.copyWith(
                        fontWeight: option == currentOption
                            ? FontWeight.w700
                            : FontWeight.w500,
                        color: option == currentOption ? tokens.accent : fg,
                      ),
                    ),
                  ),
                  if (option == currentOption)
                    Text(
                      ascending ? 'ASC ↑' : 'DESC ↓',
                      style: SkiftTheme.mono(
                        color: tokens.accent,
                        size: 10,
                        weight: FontWeight.w800,
                      ),
                    ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

/// Comprehensive Audio Vault, Linked Folders, Private Cover Vault & Hidden Files Sheet.
class LocalVaultManagerSheet extends ConsumerWidget {
  const LocalVaultManagerSheet({
    required this.onEnterCustomPath,
    this.activeFormatFilter,
    this.activeFolderScope,
    this.onSelectFormat,
    this.onSelectFolderScope,
    super.key,
  });

  final VoidCallback onEnterCustomPath;
  final String? activeFormatFilter;
  final String? activeFolderScope;
  final ValueChanged<String?>? onSelectFormat;
  final ValueChanged<String?>? onSelectFolderScope;

  static Future<void> show(
    BuildContext context, {
    required VoidCallback onEnterCustomPath,
    String? activeFormatFilter,
    String? activeFolderScope,
    ValueChanged<String?>? onSelectFormat,
    ValueChanged<String?>? onSelectFolderScope,
  }) {
    HapticFeedback.selectionClick();
    return showSkiftGlassFeatureModal<void>(
      context,
      barrierLabel: 'Dismiss Audio Crate',
      builder: (_) => LocalVaultManagerSheet(
        onEnterCustomPath: onEnterCustomPath,
        activeFormatFilter: activeFormatFilter,
        activeFolderScope: activeFolderScope,
        onSelectFormat: onSelectFormat,
        onSelectFolderScope: onSelectFolderScope,
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.tokens;
    final fg = SkiftGlassFeatureModal.primaryInk(context);
    final muted = SkiftGlassFeatureModal.mutedInk(context);
    final softFill = SkiftGlassFeatureModal.cardFill(context);
    final line = SkiftGlassFeatureModal.hairline(context);
    final libState = ref.watch(localLibraryProvider);
    final libCtrl = ref.read(localLibraryProvider.notifier);
    final isAndroid = !kIsWeb && Platform.isAndroid;
    final stats = LocalLibraryOrganizer.computeStats(
      tracks: libState.tracks,
      metaById: libState.trackMetaById,
      linkedFolders: libState.folderPaths,
    );

    return SkiftGlassFeatureModal(
      key: const Key('local_vault_manager_sheet'),
      title: 'Audio Crate',
      subtitle:
          '${stats.totalTracks} tracks · ${stats.uniqueArtists} artists · ${stats.uniqueAlbums} albums',
      children: [
        // Unified Crate Telemetry & Format Spectrum Hero Card
        if (stats.totalTracks > 0) ...[
          Container(
            key: const Key('local_vault_overview_card'),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: softFill,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: line, width: 0.7),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: _GlassStatCell(
                        label: 'SIZE',
                        value: stats.totalBytes > 0
                            ? formatByteSize(stats.totalBytes)
                            : '—',
                      ),
                    ),
                    Container(width: 0.65, height: 28, color: line),
                    Expanded(
                      child: _GlassStatCell(
                        label: 'LENGTH',
                        value: stats.totalDurationSec > 0
                            ? formatTotalDuration(stats.totalDurationSec)
                            : '—',
                      ),
                    ),
                    Container(width: 0.65, height: 28, color: line),
                    Expanded(
                      child: _GlassStatCell(
                        label: stats.highResCount > 0 ? 'HI-RES' : 'LOSSLESS',
                        value: stats.highResCount > 0
                            ? '${stats.highResCount}'
                            : '${stats.losslessCount}',
                        accentColor: stats.highResCount > 0
                            ? tokens.amber
                            : (stats.losslessCount > 0
                                ? SkiftPalette.iceCyan
                                : null),
                      ),
                    ),
                  ],
                ),
                if (stats.formatCounts.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(999),
                    child: SizedBox(
                      height: 5.5,
                      child: Row(
                        children: [
                          for (var i = 0;
                              i < stats.formatCounts.length;
                              i++) ...[
                            Expanded(
                              flex: stats.formatCounts[i].value,
                              child: Container(
                                color: localFormatTint(
                                  stats.formatCounts[i].key,
                                  tokens,
                                ).withAlpha(
                                  activeFormatFilter == null ||
                                          activeFormatFilter ==
                                              stats.formatCounts[i].key
                                      ? 220
                                      : 55,
                                ),
                              ),
                            ),
                            if (i != stats.formatCounts.length - 1)
                              Container(width: 1.5, color: line),
                          ],
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final entry in stats.formatCounts)
                        GestureDetector(
                          key: Key('local_format_pill_${entry.key}'),
                          behavior: HitTestBehavior.opaque,
                          onTap: onSelectFormat == null
                              ? null
                              : () {
                                  HapticFeedback.selectionClick();
                                  final next = activeFormatFilter == entry.key
                                      ? null
                                      : entry.key;
                                  onSelectFormat!(next);
                                  Navigator.of(context).pop();
                                },
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: activeFormatFilter == entry.key
                                  ? localFormatTint(entry.key, tokens)
                                      .withAlpha(36)
                                  : softFill,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: activeFormatFilter == entry.key
                                    ? localFormatTint(entry.key, tokens)
                                    : line,
                                width: 0.75,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(
                                  width: 6,
                                  height: 6,
                                  decoration: BoxDecoration(
                                    color: localFormatTint(entry.key, tokens),
                                    shape: BoxShape.circle,
                                  ),
                                ),
                                const SizedBox(width: 5),
                                Text(
                                  '${entry.key} · ${entry.value}',
                                  style: SkiftTheme.mono(
                                    color: fg,
                                    size: 9.5,
                                    weight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 16),
        ],

        // Linked Folders Section Header with aligned + Folder pill
        Row(
          children: [
            Expanded(
              child: Text(
                'LINKED FOLDERS',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: SkiftTheme.mono(
                  color: muted,
                  size: 9.5,
                  weight: FontWeight.w700,
                  letterSpacing: 0.85,
                ),
              ),
            ),
            const SizedBox(width: 8),
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () {
                HapticFeedback.selectionClick();
                libCtrl.pickAndAddFolder();
              },
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4.5,
                ),
                decoration: BoxDecoration(
                  color: tokens.accent.withAlpha(28),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: tokens.accent.withAlpha(115),
                    width: 0.75,
                  ),
                ),
                child: Text(
                  '+ Add Folder',
                  style: TextStyle(
                    color: tokens.accent,
                    fontSize: 11.2,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (libState.folderPaths.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: softFill,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: line, width: 0.7),
            ),
            child: Text(
              'No folders linked yet. Tap "+ Add Folder" or pick a quick path below.',
              style: context.text.bodySmall?.copyWith(color: muted),
            ),
          )
        else
          Container(
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: softFill,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: line, width: 0.7),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (var i = 0; i < libState.folderPaths.length; i++) ...[
                  _ManagedFolderTile(
                    path: libState.folderPaths[i],
                    trackCount: LocalLibraryOrganizer.countTracksInRootFolder(
                      rootFolder: libState.folderPaths[i],
                      tracks: libState.tracks,
                      metaById: libState.trackMetaById,
                    ),
                    totalBytes: LocalLibraryOrganizer.totalBytesInRootFolder(
                      rootFolder: libState.folderPaths[i],
                      tracks: libState.tracks,
                      metaById: libState.trackMetaById,
                    ),
                    selected: activeFolderScope != null &&
                        activeFolderScope!.toLowerCase() ==
                            libState.folderPaths[i].toLowerCase(),
                    onFilter: onSelectFolderScope == null
                        ? null
                        : () {
                            HapticFeedback.selectionClick();
                            final path = libState.folderPaths[i];
                            final same = activeFolderScope != null &&
                                activeFolderScope!.toLowerCase() ==
                                    path.toLowerCase();
                            onSelectFolderScope!(same ? null : path);
                            Navigator.of(context).pop();
                          },
                    onRescan: () {
                      HapticFeedback.selectionClick();
                      libCtrl.rescanSingleFolder(libState.folderPaths[i]);
                    },
                    onRemove: () {
                      HapticFeedback.selectionClick();
                      final path = libState.folderPaths[i];
                      if (activeFolderScope?.toLowerCase() ==
                          path.toLowerCase()) {
                        onSelectFolderScope?.call(null);
                      }
                      libCtrl.removeFolder(path);
                    },
                  ),
                  if (i < libState.folderPaths.length - 1)
                    Divider(
                      height: 0.65,
                      thickness: 0.65,
                      indent: 58,
                      color: line,
                    ),
                ],
              ],
            ),
          ),
        const SizedBox(height: 9),

        // Quick Add Paths
        Column(
          children: [
            if (isAndroid) ...[
              Row(
                children: [
                  Expanded(
                    child: _VaultQuickFolderTile(
                      title: 'Music',
                      subtitle: '/Music',
                      icon: Icons.library_music_rounded,
                      tint: const Color(0xFF6BA6FF),
                      onTap: () =>
                          libCtrl.addFolderPath('/storage/emulated/0/Music'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _VaultQuickFolderTile(
                      title: 'Downloads',
                      subtitle: '/Download',
                      icon: Icons.download_rounded,
                      tint: const Color(0xFF56D4E8),
                      onTap: () =>
                          libCtrl.addFolderPath('/storage/emulated/0/Download'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: _VaultQuickFolderTile(
                      title: 'Documents',
                      subtitle: '/Documents',
                      icon: Icons.folder_copy_rounded,
                      tint: const Color(0xFFA78BFA),
                      onTap: () => libCtrl.addFolderPath(
                        '/storage/emulated/0/Documents',
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _VaultQuickFolderTile(
                      title: 'Custom Path',
                      subtitle: 'Enter manually',
                      icon: Icons.drive_file_move_outline,
                      tint: SkiftGlassFeatureModal.primaryInk(context),
                      onTap: () {
                        Navigator.of(context).pop();
                        onEnterCustomPath();
                      },
                    ),
                  ),
                ],
              ),
            ] else
              _VaultQuickFolderTile(
                title: 'Enter Custom Path',
                subtitle: 'Choose any folder path',
                icon: Icons.drive_file_move_outline,
                tint: SkiftGlassFeatureModal.primaryInk(context),
                onTap: () {
                  Navigator.of(context).pop();
                  onEnterCustomPath();
                },
              ),
          ],
        ),
        const SizedBox(height: 16),

        // Private Cover Crate Controls
        Padding(
          padding: const EdgeInsets.only(left: 2, bottom: 7),
          child: Text(
            'PRIVATE COVER ART CRATE',
            style: SkiftTheme.mono(
              color: muted,
              size: 9.5,
              weight: FontWeight.w700,
              letterSpacing: 0.85,
            ),
          ),
        ),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: softFill,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: line, width: 0.7),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '${stats.coversCount} of ${stats.totalTracks} tracks have private covers',
                      style: context.text.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                        fontSize: 13.2,
                        color: fg,
                      ),
                    ),
                  ),
                  Text(
                    '${(stats.coverCoverage * 100).round()}%',
                    style: SkiftTheme.mono(
                      color: tokens.accent,
                      size: 11,
                      weight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              ClipRRect(
                borderRadius: BorderRadius.circular(999),
                child: LinearProgressIndicator(
                  value: stats.coverCoverage,
                  minHeight: 4.5,
                  backgroundColor: line,
                  valueColor: AlwaysStoppedAnimation<Color>(tokens.accent),
                ),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 7,
                runSpacing: 7,
                children: [
                  _VaultActionChip(
                    key: const Key('vault_sync_missing_covers'),
                    label: 'Sync Missing',
                    highlighted: true,
                    onTap: () {
                      Navigator.of(context).pop();
                      libCtrl.syncMissingCovers(forceRefresh: false);
                    },
                  ),
                  _VaultActionChip(
                    key: const Key('vault_refresh_all_covers'),
                    label: 'Refresh All',
                    onTap: () {
                      Navigator.of(context).pop();
                      libCtrl.syncMissingCovers(forceRefresh: true);
                    },
                  ),
                  _VaultActionChip(
                    key: const Key('vault_clear_covers'),
                    label: 'Clear Cache',
                    danger: true,
                    onTap: () async {
                      await libCtrl.clearAllPrivateCovers();
                      if (context.mounted) {
                        showTrackActionFeedback(
                          context,
                          'Cleared private cover cache',
                        );
                      }
                    },
                  ),
                ],
              ),
            ],
          ),
        ),

        // Hidden Files Restoration
        if (libState.hiddenFilePaths.isNotEmpty) ...[
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(13),
            decoration: BoxDecoration(
              color: softFill,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: line, width: 0.7),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${libState.hiddenFilePaths.length} Hidden Local File${libState.hiddenFilePaths.length == 1 ? '' : 's'}',
                        style: context.text.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: fg,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Restore hidden files back into Device Files.',
                        style: context.text.bodySmall?.copyWith(color: muted),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                TextButton(
                  key: const Key('vault_restore_hidden_button'),
                  onPressed: () async {
                    await libCtrl.restoreAllHiddenTracks();
                    if (context.mounted) {
                      Navigator.of(context).pop();
                      showTrackActionFeedback(
                        context,
                        'Restored hidden local files',
                      );
                    }
                  },
                  child: Text(
                    'Restore',
                    style: TextStyle(
                      color: tokens.accent,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

enum LocalCollectionKind {
  album('LOCAL ALBUM'),
  artist('LOCAL ARTIST'),
  folder('DEVICE FOLDER');

  const LocalCollectionKind(this.badge);
  final String badge;
}

/// Editorial drill-down page for browsing a specific Local Album, Artist, or Folder.
class LocalCollectionDetailPage extends ConsumerStatefulWidget {
  const LocalCollectionDetailPage({
    required this.kind,
    required this.collectionKey,
    required this.title,
    required this.subtitle,
    required this.initialTracks,
    this.folderPath,
    super.key,
  });

  final LocalCollectionKind kind;
  final String collectionKey;
  final String title;
  final String subtitle;
  final List<MediaTrack> initialTracks;
  final String? folderPath;

  static Future<void> open(
    BuildContext context, {
    required LocalCollectionKind kind,
    required String collectionKey,
    required String title,
    required String subtitle,
    required List<MediaTrack> tracks,
    String? folderPath,
  }) {
    Widget buildPage(BuildContext context) => LocalCollectionDetailPage(
          kind: kind,
          collectionKey: collectionKey,
          title: title,
          subtitle: subtitle,
          initialTracks: tracks,
          folderPath: folderPath,
        );
    return Navigator.of(context).push<void>(
      LibraryInteractions.route(
            context,
            (context, _, __) => buildPage(context),
          ) ??
          MaterialPageRoute<void>(builder: buildPage),
    );
  }

  @override
  ConsumerState<LocalCollectionDetailPage> createState() =>
      _LocalCollectionDetailPageState();
}

class _LocalCollectionDetailPageState
    extends ConsumerState<LocalCollectionDetailPage> {
  final TextEditingController _searchCtrl = TextEditingController();

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  List<MediaTrack> _resolveLiveTracks(LocalLibraryState libState) {
    final liveById = {for (final t in libState.tracks) t.id: t};
    if (libState.tracks.isEmpty) return widget.initialTracks;

    switch (widget.kind) {
      case LocalCollectionKind.album:
        final albums = LocalLibraryOrganizer.groupByAlbums(
          tracks: libState.tracks,
          metaById: libState.trackMetaById,
          linkedFolders: libState.folderPaths,
        );
        final found =
            albums.where((a) => a.key == widget.collectionKey).firstOrNull;
        if (found != null) return found.tracks;
      case LocalCollectionKind.artist:
        final artists = LocalLibraryOrganizer.groupByArtists(
          tracks: libState.tracks,
          metaById: libState.trackMetaById,
          linkedFolders: libState.folderPaths,
        );
        final found =
            artists.where((a) => a.key == widget.collectionKey).firstOrNull;
        if (found != null) return found.tracks;
      case LocalCollectionKind.folder:
        final folders = LocalLibraryOrganizer.groupByFolders(
          tracks: libState.tracks,
          metaById: libState.trackMetaById,
          linkedFolders: libState.folderPaths,
        );
        final found = folders
            .where(
              (f) =>
                  f.path.toLowerCase() ==
                  (widget.folderPath ?? widget.collectionKey).toLowerCase(),
            )
            .firstOrNull;
        if (found != null) return found.tracks;
    }

    return widget.initialTracks
        .map((t) => liveById[t.id] ?? t)
        .toList(growable: false);
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final libState = ref.watch(localLibraryProvider);
    final currentTrackId = ref.watch(
      audioControllerProvider.select((s) => s.currentTrack?.id),
    );
    final favoriteIds = ref.watch(favoriteTrackIdsProvider);
    final taste = ref.watch(listeningTasteProvider);

    final liveTracks = _resolveLiveTracks(libState);
    final query = _searchCtrl.text.trim().toLowerCase();
    final visibleTracks = query.isEmpty
        ? liveTracks
        : liveTracks
            .where(
              (t) =>
                  t.title.toLowerCase().contains(query) ||
                  t.artist.toLowerCase().contains(query) ||
                  t.album.toLowerCase().contains(query),
            )
            .toList(growable: false);

    final stats = LocalLibraryOrganizer.computeStats(
      tracks: liveTracks,
      metaById: libState.trackMetaById,
      linkedFolders: libState.folderPaths,
    );
    // For Artist view, show their sub-albums shelf if they have named albums
    final artistAlbums = widget.kind == LocalCollectionKind.artist
        ? LocalLibraryOrganizer.groupByAlbums(
            tracks: liveTracks,
            metaById: libState.trackMetaById,
            linkedFolders: libState.folderPaths,
          )
            .where(
              (a) => a.title != LocalLibraryOrganizer.untitledAlbumLabel,
            )
            .toList(growable: false)
        : const <LocalAlbumGroup>[];

    void toggleLike(MediaTrack track) {
      HapticFeedback.lightImpact();
      final isFav = favoriteIds.contains(track.id) ||
          taste.likedTracks.any((e) => e.trackId == track.id);
      final next = {...favoriteIds};
      if (isFav) {
        next.remove(track.id);
      } else {
        next.add(track.id);
      }
      ref.read(favoriteTrackIdsProvider.notifier).state = next;
      ref.read(listeningTasteProvider.notifier).toggleLikedTrack(track, !isFav);
    }

    return Scaffold(
      key: Key('local_collection_detail_${widget.kind.name}'),
      backgroundColor: tokens.canvas,
      body: CollectionFrame(
        backKey: const Key('local_collection_back_button'),
        actions: [
          if (stats.losslessCount > 0)
            SourceBadge(
              provider: TrackProvider.local,
              customLabel: stats.highResCount > 0
                  ? 'HI-RES'
                  : 'LOSSLESS · ${stats.losslessCount}',
              compact: true,
            ),
          CollectionAction(
            key: const Key('local_collection_queue_all'),
            label: 'Add all to queue',
            icon: Icons.queue_music_rounded,
            onPressed: visibleTracks.isEmpty
                ? null
                : () {
                    HapticFeedback.selectionClick();
                    final added = ref
                        .read(audioControllerProvider.notifier)
                        .addAllToQueue(visibleTracks);
                    showTrackActionFeedback(
                      context,
                      added > 0
                          ? 'Added $added track${added == 1 ? '' : 's'} to Up Next'
                          : 'Tracks are already in Up Next',
                    );
                  },
          ),
        ],
        child: CustomScrollView(
          physics: SkiftScrollPhysics.vertical,
          slivers: [
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: CollectionHero(
                  title: widget.title,
                  subtitle: widget.subtitle.isEmpty
                      ? widget.kind.badge
                      : widget.subtitle,
                  metadata: [
                    widget.kind.badge,
                    '${liveTracks.length} ${liveTracks.length == 1 ? 'track' : 'tracks'}',
                    if (stats.totalDurationSec > 0)
                      formatTotalDuration(stats.totalDurationSec),
                    if (stats.totalBytes > 0) formatByteSize(stats.totalBytes),
                  ].join(' · ').toUpperCase(),
                  tracks: liveTracks,
                  reduceMotion: ref
                      .watch(appSettingsProvider.select((s) => s.reduceMotion)),
                  playKey: const Key('local_collection_play_all'),
                  shuffleKey: const Key('local_collection_shuffle'),
                  onPlay: visibleTracks.isEmpty
                      ? null
                      : () {
                          HapticFeedback.mediumImpact();
                          ref.read(audioControllerProvider.notifier).playTrack(
                                visibleTracks.first,
                                queue: visibleTracks,
                              );
                        },
                  onShuffle: visibleTracks.isEmpty
                      ? null
                      : () {
                          HapticFeedback.mediumImpact();
                          final shuffled = [...visibleTracks]..shuffle();
                          ref
                              .read(audioControllerProvider.notifier)
                              .playTrack(shuffled.first, queue: shuffled);
                        },
                ),
              ),
            ),
            // Artist's Albums Mini-Strip
            if (artistAlbums.isNotEmpty)
              SliverToBoxAdapter(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
                      child: Text(
                        'ALBUMS',
                        style: SkiftTheme.mono(
                          color: tokens.inkMuted,
                          size: 9.5,
                          weight: FontWeight.w700,
                          letterSpacing: 0.8,
                        ),
                      ),
                    ),
                    SizedBox(
                      height: 136,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        physics: SkiftScrollPhysics.horizontal,
                        padding: const EdgeInsets.symmetric(horizontal: 20),
                        itemCount: artistAlbums.length,
                        separatorBuilder: (_, __) => const SizedBox(width: 10),
                        itemBuilder: (context, idx) {
                          final alb = artistAlbums[idx];
                          return GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () {
                              HapticFeedback.selectionClick();
                              LocalCollectionDetailPage.open(
                                context,
                                kind: LocalCollectionKind.album,
                                collectionKey: alb.key,
                                title: alb.title,
                                subtitle: context.musicArtist(alb.artist),
                                tracks: alb.tracks,
                              );
                            },
                            child: SizedBox(
                              width: 104,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  TrackArtwork(
                                    imageUrl: alb.leadTrack.artworkUrl,
                                    localPath: alb.leadTrack.localCoverPath,
                                    seed: alb.leadTrack.accentSeed,
                                    size: 92,
                                    radius: 14,
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    alb.title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: context.text.bodySmall?.copyWith(
                                      color: tokens.ink,
                                      fontWeight: FontWeight.w700,
                                      fontSize: 11.5,
                                    ),
                                  ),
                                  Text(
                                    '${alb.tracks.length} tracks',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: SkiftTheme.mono(
                                      color: tokens.inkMuted,
                                      size: 9.5,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                    const SizedBox(height: 10),
                  ],
                ),
              ),

            // Search bar inside collection when > 4 tracks
            if (liveTracks.length > 4)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                  child: Container(
                    height: 42,
                    decoration: BoxDecoration(
                      color: tokens.surface,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: tokens.border),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        SizedBox(
                          width: 38,
                          height: 42,
                          child: Center(
                            child: TyfsIcon(
                              TyfsIconGlyph.search,
                              size: 16,
                              color: tokens.inkMuted,
                            ),
                          ),
                        ),
                        Expanded(
                          child: TextField(
                            controller: _searchCtrl,
                            textAlignVertical: TextAlignVertical.center,
                            onChanged: (_) => setState(() {}),
                            style: context.text.bodyMedium?.copyWith(
                              color: tokens.ink,
                              fontSize: 13.5,
                            ),
                            cursorColor: tokens.accent,
                            decoration: InputDecoration(
                              hintText: 'Filter ${liveTracks.length} tracks...',
                              hintStyle: context.text.bodyMedium?.copyWith(
                                color: tokens.inkMuted,
                                fontSize: 13.5,
                              ),
                              isCollapsed: true,
                              border: InputBorder.none,
                              enabledBorder: InputBorder.none,
                              focusedBorder: InputBorder.none,
                              filled: false,
                              contentPadding: const EdgeInsets.symmetric(
                                vertical: 10,
                              ),
                            ),
                          ),
                        ),
                        if (_searchCtrl.text.isNotEmpty)
                          GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () {
                              _searchCtrl.clear();
                              setState(() {});
                            },
                            child: SizedBox(
                              width: 36,
                              height: 42,
                              child: Center(
                                child: Icon(
                                  Icons.close_rounded,
                                  size: 17,
                                  color: tokens.inkMuted,
                                ),
                              ),
                            ),
                          )
                        else
                          const SizedBox(width: 10),
                      ],
                    ),
                  ),
                ),
              ),

            // Track List
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 120),
              sliver: SliverList.separated(
                itemCount: visibleTracks.length,
                separatorBuilder: (_, __) => const SizedBox(height: 8),
                itemBuilder: (context, idx) {
                  final track = visibleTracks[idx];
                  final meta = libState.metaFor(track);
                  final isCurrent = currentTrackId == track.id;
                  final isLiked = favoriteIds.contains(track.id) ||
                      taste.likedTracks.any((e) => e.trackId == track.id);
                  final loadingCover =
                      libState.pendingCoverTrackIds.contains(track.id);
                  return GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () {
                      HapticFeedback.selectionClick();
                      ref
                          .read(audioControllerProvider.notifier)
                          .playTrack(track, queue: visibleTracks);
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 9,
                      ),
                      decoration: BoxDecoration(
                        color: isCurrent ? tokens.surfaceHigh : tokens.surface,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: isCurrent
                              ? tokens.accent.withAlpha(155)
                              : tokens.border.withAlpha(155),
                        ),
                      ),
                      child: Row(
                        children: [
                          if (widget.kind == LocalCollectionKind.album)
                            SizedBox(
                              width: 24,
                              child: Text(
                                '${meta.trackNumber > 0 ? meta.trackNumber : idx + 1}',
                                textAlign: TextAlign.center,
                                style: SkiftTheme.mono(
                                  color: isCurrent
                                      ? tokens.accent
                                      : tokens.inkMuted,
                                  size: 11,
                                  weight: FontWeight.w700,
                                ),
                              ),
                            )
                          else
                            TrackArtwork(
                              imageUrl: track.artworkUrl,
                              localPath: track.localCoverPath,
                              seed: track.accentSeed,
                              size: 46,
                              radius: 10,
                              deviceCover: true,
                              isLoadingCover: loadingCover,
                            ),
                          const SizedBox(width: 11),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  context.musicTitle(track.title),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: context.text.titleSmall?.copyWith(
                                    fontWeight: FontWeight.w700,
                                    color:
                                        isCurrent ? tokens.accent : tokens.ink,
                                  ),
                                ),
                                const SizedBox(height: 3),
                                Row(
                                  children: [
                                    SourceBadge(
                                      provider: TrackProvider.local,
                                      customLabel: meta.badgeLabel,
                                      compact: true,
                                    ),
                                    const SizedBox(width: 6),
                                    Expanded(
                                      child: Text(
                                        context.musicArtist(track.artist),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: context.text.bodySmall,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            track.durationSec > 0
                                ? track.formattedDuration
                                : (meta.sizeBytes > 0
                                    ? formatByteSize(meta.sizeBytes)
                                    : '--:--'),
                            style: SkiftTheme.mono(
                              color: tokens.inkMuted,
                              size: 10,
                            ),
                          ),
                          const SizedBox(width: 4),
                          GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () => toggleLike(track),
                            child: SizedBox(
                              width: 32,
                              height: 32,
                              child: Center(
                                child: TyfsIcon(
                                  isLiked
                                      ? TyfsIconGlyph.heartFilled
                                      : TyfsIconGlyph.heart,
                                  size: 16,
                                  color:
                                      isLiked ? tokens.accent : tokens.inkMuted,
                                ),
                              ),
                            ),
                          ),
                          GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () => LocalTrackActionSheet.show(
                              context,
                              track: track,
                              queue: visibleTracks,
                            ),
                            child: SizedBox(
                              width: 30,
                              height: 32,
                              child: Center(
                                child: TyfsIcon(
                                  TyfsIconGlyph.moreVertical,
                                  size: 15,
                                  color: tokens.inkMuted,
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
            ),
          ],
        ),
      ),
    );
  }
}

class _InspectorRow extends StatelessWidget {
  const _InspectorRow({
    required this.label,
    required this.value,
    this.accentColor,
    this.isLast = false,
  });

  final String label;
  final String value;
  final Color? accentColor;
  final bool isLast;

  @override
  Widget build(BuildContext context) {
    final fg = SkiftGlassFeatureModal.primaryInk(context);
    final muted = SkiftGlassFeatureModal.mutedInk(context);
    final line = SkiftGlassFeatureModal.hairline(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 106,
                child: Text(
                  label,
                  style: SkiftTheme.mono(
                    color: muted,
                    size: 9.2,
                    weight: FontWeight.w700,
                    letterSpacing: 0.6,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  value,
                  textAlign: TextAlign.right,
                  style: context.text.bodySmall?.copyWith(
                    color: accentColor ?? fg,
                    fontWeight: FontWeight.w600,
                    fontSize: 12.2,
                  ),
                ),
              ),
            ],
          ),
        ),
        if (!isLast) Divider(height: 0.6, thickness: 0.6, color: line),
      ],
    );
  }
}

class _GlassStatCell extends StatelessWidget {
  const _GlassStatCell({
    required this.label,
    required this.value,
    this.accentColor,
  });

  final String label;
  final String value;
  final Color? accentColor;

  @override
  Widget build(BuildContext context) {
    final fg = SkiftGlassFeatureModal.primaryInk(context);
    final muted = SkiftGlassFeatureModal.mutedInk(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: context.text.titleSmall?.copyWith(
            fontFamily: 'Urbanist',
            color: accentColor ?? fg,
            fontWeight: FontWeight.w700,
            fontSize: 14.5,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          maxLines: 1,
          style: SkiftTheme.mono(
            color: muted,
            size: 8.8,
            weight: FontWeight.w700,
            letterSpacing: 0.6,
          ),
        ),
      ],
    );
  }
}

class _DirectionTogglePill extends StatelessWidget {
  const _DirectionTogglePill({
    required this.ascending,
    required this.onToggle,
  });

  final bool ascending;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final fg = SkiftGlassFeatureModal.primaryInk(context);
    final softFill = SkiftGlassFeatureModal.cardFill(context);
    final line = SkiftGlassFeatureModal.hairline(context);
    return ToggleSquashWrap(
      key: const Key('local_sort_direction_toggle'),
      value: ascending,
      onTap: onToggle,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
        decoration: BoxDecoration(
          color: softFill,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: line, width: 0.75),
        ),
        child: Text(
          ascending ? 'Ascending ↑' : 'Descending ↓',
          style: SkiftTheme.mono(
            color: fg,
            size: 10.5,
            weight: FontWeight.w700,
          ),
        ),
      ),
    );
  }
}

class _ManagedFolderTile extends StatelessWidget {
  const _ManagedFolderTile({
    required this.path,
    required this.trackCount,
    required this.totalBytes,
    required this.onRescan,
    required this.onRemove,
    this.selected = false,
    this.onFilter,
  });

  final String path;
  final int trackCount;
  final int totalBytes;
  final VoidCallback onRescan;
  final VoidCallback onRemove;
  final bool selected;
  final VoidCallback? onFilter;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final fg = SkiftGlassFeatureModal.primaryInk(context);
    final muted = SkiftGlassFeatureModal.mutedInk(context);
    final tint = selected
        ? tokens.accent
        : (tokens.monochromeArt ? fg : SkiftPalette.iceCyan);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onFilter,
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
        color: selected ? tokens.accent.withAlpha(24) : Colors.transparent,
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: tint.withAlpha(26),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: tint.withAlpha(105), width: 0.7),
              ),
              child: Center(
                child: TyfsIcon(
                  TyfsIconGlyph.folderMusic,
                  size: 16,
                  color: tint,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    folderDisplayName(path),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.text.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      fontSize: 13.5,
                      color: selected ? tokens.accent : fg,
                    ),
                  ),
                  const SizedBox(height: 1.5),
                  Text(
                    '$trackCount tracks${totalBytes > 0 ? ' · ${formatByteSize(totalBytes)}' : ''}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: SkiftTheme.mono(
                      color: muted,
                      size: 9.8,
                    ),
                  ),
                ],
              ),
            ),
            IconButton(
              tooltip: 'Rescan folder',
              visualDensity: VisualDensity.compact,
              onPressed: onRescan,
              icon: TyfsIcon(
                TyfsIconGlyph.refresh,
                size: 15.5,
                color: fg,
              ),
            ),
            IconButton(
              tooltip: 'Unlink folder',
              visualDensity: VisualDensity.compact,
              onPressed: onRemove,
              icon: TyfsIcon(
                TyfsIconGlyph.trash,
                size: 15.5,
                color: tokens.danger,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _VaultQuickFolderTile extends StatelessWidget {
  const _VaultQuickFolderTile({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.tint,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final Color tint;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primaryInk = SkiftGlassFeatureModal.primaryInk(context);
    final muted = SkiftGlassFeatureModal.mutedInk(context);
    final softFill = SkiftGlassFeatureModal.cardFill(context);
    final line = SkiftGlassFeatureModal.hairline(context);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(13),
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        child: Ink(
          padding: const EdgeInsets.fromLTRB(10, 9, 9, 9),
          decoration: BoxDecoration(
            color: softFill,
            borderRadius: BorderRadius.circular(13),
            border: Border.all(color: line, width: 0.75),
          ),
          child: Row(
            children: [
              Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  color: tint.withAlpha(isDark ? 34 : 24),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: tint.withAlpha(isDark ? 60 : 42),
                    width: 0.7,
                  ),
                ),
                child: Icon(icon, size: 16, color: tint),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: 'Urbanist',
                        fontSize: 12.4,
                        fontWeight: FontWeight.w700,
                        color: primaryInk,
                      ),
                    ),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 10.2, color: muted),
                    ),
                  ],
                ),
              ),
              Icon(Icons.add_rounded, size: 15, color: muted),
            ],
          ),
        ),
      ),
    );
  }
}

class _VaultActionChip extends StatelessWidget {
  const _VaultActionChip({
    required this.label,
    required this.onTap,
    this.highlighted = false,
    this.danger = false,
    super.key,
  });

  final String label;
  final VoidCallback onTap;
  final bool highlighted;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final primaryInk = SkiftGlassFeatureModal.primaryInk(context);
    final softFill = SkiftGlassFeatureModal.cardFill(context);
    final line = SkiftGlassFeatureModal.hairline(context);
    final bg = highlighted
        ? tokens.accent
        : (danger ? tokens.danger.withAlpha(24) : softFill);
    final border = highlighted
        ? tokens.accent
        : (danger ? tokens.danger.withAlpha(115) : line);
    final fg =
        highlighted ? tokens.onAccent : (danger ? tokens.danger : primaryInk);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: border, width: 0.75),
        ),
        child: Text(
          label,
          style: context.text.bodySmall?.copyWith(
            color: fg,
            fontWeight: FontWeight.w700,
            fontSize: 11.5,
          ),
        ),
      ),
    );
  }
}

String _coverSourceDisplay(String raw) {
  return switch (raw.trim().toLowerCase()) {
    'custom' => 'Custom Device Image',
    'embedded' => 'Embedded File Artwork',
    'itunes' => 'iTunes Catalog',
    'deezer' => 'Deezer Catalog',
    'ytmusic' => 'YouTube Music',
    'cache' => 'Private Cover Crate',
    _ => 'Private Cover Crate',
  };
}

String _formatDateTime(DateTime dt) {
  final y = dt.year.toString().padLeft(4, '0');
  final m = dt.month.toString().padLeft(2, '0');
  final d = dt.day.toString().padLeft(2, '0');
  final hh = dt.hour.toString().padLeft(2, '0');
  final mm = dt.minute.toString().padLeft(2, '0');
  return '$y-$m-$d $hh:$mm';
}
