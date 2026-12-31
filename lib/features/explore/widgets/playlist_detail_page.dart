import '../../../shared/widgets/classic_heading.dart';
import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/models/music_style.dart';
import '../../../shared/widgets/library_interactions.dart';

import '../../../core/local/local_playlists_controller.dart';
import '../../../core/models/media_track.dart';
import '../../../core/providers/skift_providers.dart';
import '../../../core/theme/skift_scroll_behavior.dart';
import '../../../core/theme/skift_theme.dart';
import '../../../shared/widgets/classic_settings_icons.dart';
import '../../../shared/widgets/inline_svg_icons.dart';
import '../../../shared/widgets/skift_floating_more_modal.dart';
import '../../../shared/widgets/track_artwork.dart';
import '../../search/ytm_search_screen.dart';
import 'apple_x_empty_collection.dart';
import 'collection_hero.dart';
import 'library_artwork.dart';
import 'library_collection.dart';
import 'library_icon.dart';
import 'offline_check_page.dart';

/// Displays a crisp 2x2 artwork collage when a playlist has 4+ unique covers,
/// a single cover for 1–3 tracks, or a styled icon tile when empty.
class PlaylistMosaicCover extends StatelessWidget {
  const PlaylistMosaicCover({
    super.key,
    required this.tracks,
    required this.size,
    this.radius = 14,
    this.fallbackSvgAsset = 'assets/icons/lib_playlists.svg',
    this.accent = SkiftPalette.electricViolet,
  });

  final List<MediaTrack> tracks;
  final double size;
  final double radius;
  final String fallbackSvgAsset;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final seen = <String>{};
    final coverTracks = <MediaTrack>[];
    for (final t in tracks) {
      final art = t.effectiveArtwork;
      if (art.isNotEmpty && seen.add(art)) {
        coverTracks.add(t);
        if (coverTracks.length == 4) break;
      }
    }

    if (coverTracks.length >= 4) {
      final cell = size / 2;
      return ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: SizedBox(
          width: size,
          height: size,
          child: Column(
            children: [
              Row(
                children: [
                  TrackArtwork(
                    imageUrl: coverTracks[0].artworkUrl,
                    localPath: coverTracks[0].localCoverPath,
                    seed: coverTracks[0].accentSeed,
                    size: cell,
                    radius: 0,
                  ),
                  TrackArtwork(
                    imageUrl: coverTracks[1].artworkUrl,
                    localPath: coverTracks[1].localCoverPath,
                    seed: coverTracks[1].accentSeed,
                    size: cell,
                    radius: 0,
                  ),
                ],
              ),
              Row(
                children: [
                  TrackArtwork(
                    imageUrl: coverTracks[2].artworkUrl,
                    localPath: coverTracks[2].localCoverPath,
                    seed: coverTracks[2].accentSeed,
                    size: cell,
                    radius: 0,
                  ),
                  TrackArtwork(
                    imageUrl: coverTracks[3].artworkUrl,
                    localPath: coverTracks[3].localCoverPath,
                    seed: coverTracks[3].accentSeed,
                    size: cell,
                    radius: 0,
                  ),
                ],
              ),
            ],
          ),
        ),
      );
    }

    if (coverTracks.isNotEmpty) {
      final lead = coverTracks.first;
      return TrackArtwork(
        imageUrl: lead.artworkUrl,
        localPath: lead.localCoverPath,
        seed: lead.accentSeed,
        size: size,
        radius: radius,
      );
    }

    final minx = context.tokens.isMinxM3e;
    final ink = minx ? accent : LibraryIcon.ink(context);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: ink.withAlpha(isDark ? 30 : 22),
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: ink.withAlpha(minx ? 80 : 48), width: 0.8),
      ),
      child: Center(
        child: minx
            ? buildInlineOrAssetSvg(
                fallbackSvgAsset,
                size: size * 0.50,
                iconFamily: context.tokens.iconFamily,
                lightSurface: !isDark,
              )
            : LibraryIcon(
                LibraryGlyph.forAsset(fallbackSvgAsset),
                size: size * 0.72,
              ),
      ),
    );
  }
}

/// Dialog helper for creating or renaming a custom playlist.
Future<String?> showPlaylistNameDialog(
  BuildContext context, {
  required String title,
  required String confirmLabel,
  String initialValue = '',
}) async {
  final controller = TextEditingController(text: initialValue);
  final result = await LibraryInteractions.dialog<String>(
    context: context,
    builder: (ctx) {
      final tokens = ctx.tokens;
      return AlertDialog(
        backgroundColor: tokens.surface,
        shape: tokens.isClassic ? null : RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        title: tokens.isClassic ? ClassicHeading(title, size: 23)
            : Text(
          title,
          style: ctx.text.titleMedium?.copyWith(
            color: tokens.ink,
            fontWeight: FontWeight.w800,
          ),
        ),
        content: TextField(
          key: const Key('playlist_name_dialog_input'),
          controller: controller,
          autofocus: true,
          textCapitalization: TextCapitalization.sentences,
          style: ctx.text.bodyMedium?.copyWith(color: tokens.ink),
          cursorColor: tokens.accent,
          decoration: InputDecoration(
            hintText: 'Playlist name',
            hintStyle: ctx.text.bodyMedium?.copyWith(color: tokens.inkMuted),
            filled: true,
            fillColor: tokens.surfaceHigh,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide(color: tokens.border),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide(color: tokens.accent),
            ),
          ),
          onSubmitted: (v) {
            final clean = v.trim();
            if (clean.isNotEmpty) Navigator.of(ctx).pop(clean);
          },
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text('Cancel', style: TextStyle(color: tokens.inkMuted)),
          ),
          FilledButton(
            key: const Key('playlist_name_dialog_confirm'),
            style: tokens.isClassic && !tokens.isMinimal
                ? FilledButton.styleFrom(
                    backgroundColor: SkiftPalette.sunsetPeach,
                    foregroundColor: SkiftPalette.sunsetPeachDeep,
                    minimumSize: const Size(80, 42),
                  )
                : collectionActionStyle(
              minHeight: 42,
              fontSize: 14,
              padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 18),
            ),
            onPressed: () {
              final clean = controller.text.trim();
              if (clean.isNotEmpty) Navigator.of(ctx).pop(clean);
            },
            child: Text(confirmLabel),
          ),
        ],
      );
    },
  );
  controller.dispose();
  return result;
}

/// Dialog helper for editing a playlist's name and optional description.
Future<({String name, String description})?> showPlaylistDetailsDialog(
  BuildContext context, {
  required String title,
  required String initialName,
  String initialDescription = '',
  String confirmLabel = 'Save',
}) async {
  final nameCtrl = TextEditingController(text: initialName);
  final descCtrl = TextEditingController(text: initialDescription);
  final result = await showDialog<({String name, String description})>(
    context: context,
    builder: (ctx) {
      final tokens = ctx.tokens;
      return AlertDialog(
        backgroundColor: tokens.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        title: Text(
          title,
          style: ctx.text.titleMedium?.copyWith(
            color: tokens.ink,
            fontWeight: FontWeight.w800,
          ),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              key: const Key('playlist_details_name_input'),
              controller: nameCtrl,
              autofocus: true,
              textCapitalization: TextCapitalization.sentences,
              style: ctx.text.bodyMedium?.copyWith(color: tokens.ink),
              cursorColor: tokens.accent,
              decoration: InputDecoration(
                labelText: 'Playlist name',
                labelStyle:
                    ctx.text.bodySmall?.copyWith(color: tokens.inkMuted),
                filled: true,
                fillColor: tokens.surfaceHigh,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide(color: tokens.border),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide(color: tokens.accent),
                ),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('playlist_details_description_input'),
              controller: descCtrl,
              maxLines: 3,
              minLines: 2,
              textCapitalization: TextCapitalization.sentences,
              style: ctx.text.bodyMedium?.copyWith(color: tokens.ink),
              cursorColor: tokens.accent,
              decoration: InputDecoration(
                labelText: 'Description (optional)',
                labelStyle:
                    ctx.text.bodySmall?.copyWith(color: tokens.inkMuted),
                filled: true,
                fillColor: tokens.surfaceHigh,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide(color: tokens.border),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide(color: tokens.accent),
                ),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text('Cancel', style: TextStyle(color: tokens.inkMuted)),
          ),
          FilledButton(
            key: const Key('playlist_details_confirm'),
            style: collectionActionStyle(
              minHeight: 42,
              fontSize: 14,
              padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 18),
            ),
            onPressed: () {
              final cleanName = nameCtrl.text.trim();
              if (cleanName.isNotEmpty) {
                Navigator.of(ctx).pop(
                  (
                    name: cleanName,
                    description: descCtrl.text.trim(),
                  ),
                );
              }
            },
            child: Text(confirmLabel),
          ),
        ],
      );
    },
  );
  nameCtrl.dispose();
  descCtrl.dispose();
  return result;
}

String _formatCollectionMeta(List<MediaTrack> tracks) {
  final count = tracks.length;
  final countLabel = '$count ${count == 1 ? 'track' : 'tracks'}';
  final totalSec = tracks.fold<int>(0, (sum, t) => sum + t.durationSec);
  if (totalSec <= 0) return countLabel;
  final totalMin = totalSec ~/ 60;
  if (totalMin < 60) return '$countLabel · ${totalMin < 1 ? 1 : totalMin}m';
  final hours = totalMin ~/ 60;
  final mins = totalMin % 60;
  return mins == 0
      ? '$countLabel · ${hours}h'
      : '$countLabel · ${hours}h ${mins}m';
}

/// Shows Skift's bottom-anchored frosted studio control sheet for a playlist,
/// pairing a cover summary header and 2x2 quick-action deck with grouped
/// curation and cleanup controls.
Future<void> showPlaylistActionMenu(
  BuildContext context, {
  required WidgetRef ref,
  required String playlistId,
  required String title,
  required List<MediaTrack> tracks,
  required bool isCustom,
  bool isPinned = false,
  Future<void> Function()? onTogglePin,
  Future<void> Function(String newName)? onRename,
  Future<void> Function()? onEditDetails,
  Future<void> Function()? onDeletePlaylist,
  VoidCallback? onRequestReorder,
  VoidCallback? onDeleted,
}) async {
  final showPin = isCustom || onTogglePin != null;
  final showRename = isCustom || onRename != null;
  final showEditDetails = onEditDetails != null;
  final showReorder = isCustom || onRequestReorder != null;
  final showDelete = isCustom || onDeletePlaylist != null;
  final showCuration = showPin || showRename || showEditDetails || showReorder;
  final downloadCtrl = ref.read(musicDownloadProvider.notifier);
  final hasDownloads = tracks.any(
    (t) => downloadCtrl.lookupValidDownloadedFilePath(t) != null,
  );
  final hasDownloadable = tracks.any((t) => !t.isLocal && !t.isLive);
  final showCleanup = hasDownloads || showDelete;
  final messenger = ScaffoldMessenger.maybeOf(context);

  void toast(String msg) {
    messenger?.showSnackBar(
      SnackBar(
        content: Text(msg),
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 2),
      ),
    );
  }

  await showSkiftFloatingMoreModal<void>(
    context,
    barrierLabel: 'Playlist options',
    builder: (sheetCtx) {
      final tokens = sheetCtx.tokens;
      final isDark = Theme.of(sheetCtx).brightness == Brightness.dark;
      final primaryInk = isDark ? Colors.white : const Color(0xFF0E1015);
      final mutedInk =
          isDark ? Colors.white.withAlpha(156) : const Color(0xFF5A6070);

      return SkiftFloatingMoreModal(
        key: const Key('playlist_frosted_action_menu'),
        maxWidth: 300,
        header: Row(
          children: [
            PlaylistMosaicCover(
              tracks: tracks,
              size: 42,
              radius: 11,
              accent: tokens.accent,
            ),
            const SizedBox(width: 11),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: sheetCtx.text.titleSmall?.copyWith(
                      color: primaryInk,
                      fontWeight: FontWeight.w700,
                      fontSize: 14.2,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    _formatCollectionMeta(tracks),
                    style: SkiftTheme.mono(
                      color: mutedInk,
                      size: 10,
                      weight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        children: [
          SkiftFloatingMoreItem(
            key: const Key('playlist_menu_play_next'),
            icon: Icons.playlist_play_rounded,
            classicSvg: ClassicSettingsIcons.playNextList,
            label: 'Queue Up Next',
            enabled: tracks.isNotEmpty,
            onTap: () {
              Navigator.of(sheetCtx).pop();
              final audio = ref.read(audioControllerProvider.notifier);
              for (final t in tracks.reversed) {
                audio.playNext(t);
              }
              toast('Set ${tracks.length} tracks up next');
            },
          ),
          SkiftFloatingMoreItem(
            key: const Key('playlist_menu_add_to_queue'),
            icon: Icons.playlist_add_rounded,
            classicSvg: ClassicSettingsIcons.addToQueueList,
            label: 'Append Queue',
            enabled: tracks.isNotEmpty,
            onTap: () {
              Navigator.of(sheetCtx).pop();
              final added =
                  ref.read(audioControllerProvider.notifier).addAllToQueue(
                        tracks,
                      );
              toast('Appended $added tracks to queue');
            },
          ),
          SkiftFloatingMoreItem(
            key: const Key('playlist_menu_download_all'),
            icon: Icons.download_for_offline_rounded,
            classicSvg: ClassicSettingsIcons.downloadCircle,
            label: 'Download All',
            enabled: hasDownloadable,
            onTap: () {
              Navigator.of(sheetCtx).pop();
              final downloadable =
                  tracks.where((t) => !t.isLocal && !t.isLive).toList();
              unawaited(
                downloadCtrl.downloadPlaylistBatch(
                  playlistId: playlistId,
                  playlistName: title,
                  tracks: downloadable,
                ),
              );
              toast(
                'Downloading ${downloadable.length} tracks from "$title"',
              );
            },
          ),
          SkiftFloatingMoreItem(
            key: const Key('playlist_menu_share'),
            icon: Icons.content_copy_rounded,
            classicSvg: ClassicSettingsIcons.copySheets,
            label: 'Copy Tracklist',
            enabled: tracks.isNotEmpty,
            onTap: () async {
              Navigator.of(sheetCtx).pop();
              final buffer = StringBuffer('$title\n');
              for (var i = 0; i < tracks.length; i++) {
                final t = tracks[i];
                buffer.writeln('${i + 1}. ${t.title} — ${t.artist}');
              }
              await Clipboard.setData(
                ClipboardData(text: buffer.toString().trim()),
              );
              toast('Tracklist copied for "$title"');
            },
          ),
          if (showCuration) ...[
            const SkiftFloatingMoreDivider(),
            if (showPin)
              SkiftFloatingMoreItem(
                key: const Key('playlist_menu_pin'),
                icon:
                    isPinned ? Icons.push_pin_rounded : Icons.push_pin_outlined,
                classicSvg: ClassicSettingsIcons.pin,
                iconColor: isPinned ? tokens.accent : null,
                label: isPinned ? 'Release from Top' : 'Keep on Top',
                trailing: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: isPinned
                        ? tokens.accent.withAlpha(42)
                        : primaryInk.withAlpha(18),
                    borderRadius: BorderRadius.circular(99),
                  ),
                  child: Text(
                    isPinned ? 'ON' : 'OFF',
                    style: SkiftTheme.mono(
                      color: isPinned ? tokens.accent : mutedInk,
                      size: 9.5,
                      weight: FontWeight.w700,
                    ),
                  ),
                ),
                onTap: () async {
                  Navigator.of(sheetCtx).pop();
                  if (onTogglePin != null) {
                    await onTogglePin();
                  } else {
                    await ref
                        .read(localPlaylistsProvider.notifier)
                        .togglePinPlaylist(playlistId);
                  }
                  toast(
                    isPinned
                        ? '"$title" returned to default order'
                        : '"$title" kept on top',
                  );
                },
              ),
            if (showRename)
              SkiftFloatingMoreItem(
                key: const Key('playlist_menu_rename'),
                icon: Icons.drive_file_rename_outline_rounded,
                classicSvg: ClassicSettingsIcons.pencil,
                label: 'Edit Title',
                onTap: () async {
                  Navigator.of(sheetCtx).pop();
                  final nextName = await showPlaylistNameDialog(
                    context,
                    title: 'Edit title',
                    confirmLabel: 'Save',
                    initialValue: title,
                  );
                  if (nextName != null) {
                    if (onRename != null) {
                      await onRename(nextName);
                    } else {
                      await ref
                          .read(localPlaylistsProvider.notifier)
                          .renamePlaylist(playlistId, nextName);
                    }
                    toast('Retitled to "$nextName"');
                  }
                },
              ),
            if (showEditDetails)
              SkiftFloatingMoreItem(
                key: const Key('playlist_menu_edit_details'),
                icon: Icons.notes_rounded,
                classicSvg: ClassicSettingsIcons.menuLines,
                label: 'Edit Info',
                onTap: () async {
                  Navigator.of(sheetCtx).pop();
                  await onEditDetails();
                },
              ),
            if (showReorder)
              SkiftFloatingMoreItem(
                key: const Key('playlist_menu_reorder'),
                icon: Icons.swap_vert_rounded,
                classicSvg: ClassicSettingsIcons.sortArrows,
                label: 'Arrange Order',
                enabled: tracks.length >= 2 && onRequestReorder != null,
                onTap: () {
                  Navigator.of(sheetCtx).pop();
                  onRequestReorder?.call();
                },
              ),
          ],
          if (showCleanup) ...[
            const SkiftFloatingMoreDivider(),
            if (hasDownloads)
              SkiftFloatingMoreItem(
                key: const Key('playlist_menu_delete_download'),
                icon: Icons.cleaning_services_outlined,
                classicSvg: ClassicSettingsIcons.trash,
                destructive: true,
                label: 'Purge Offline Copies',
                onTap: () async {
                  Navigator.of(sheetCtx).pop();
                  final confirmed = await showDialog<bool>(
                    context: context,
                    builder: (c) => AlertDialog(
                      backgroundColor: c.tokens.surface,
                      title: const Text('Purge offline copies?'),
                      content: Text(
                        'Remove cached audio files for songs inside "$title"? Your tracklist stays intact.',
                      ),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.of(c).pop(false),
                          child: const Text('Cancel'),
                        ),
                        FilledButton(
                          style: FilledButton.styleFrom(
                            backgroundColor: const Color(0xFFFF4D6D),
                          ),
                          onPressed: () => Navigator.of(c).pop(true),
                          child: const Text('Purge'),
                        ),
                      ],
                    ),
                  );
                  if (confirmed == true) {
                    var removed = 0;
                    for (final t in tracks) {
                      if (downloadCtrl.lookupValidDownloadedFilePath(t) !=
                          null) {
                        if (await downloadCtrl.deleteDownload(t)) {
                          removed++;
                        }
                      }
                    }
                    toast(
                      'Purged $removed offline ${removed == 1 ? 'copy' : 'copies'}',
                    );
                  }
                },
              ),
            if (showDelete)
              SkiftFloatingMoreItem(
                key: const Key('playlist_menu_delete_playlist'),
                icon: Icons.remove_circle_outline_rounded,
                classicSvg: ClassicSettingsIcons.removeCircle,
                destructive: true,
                label: 'Remove Playlist',
                onTap: () async {
                  Navigator.of(sheetCtx).pop();
                  final confirmed = await showDialog<bool>(
                    context: context,
                    builder: (c) => AlertDialog(
                      backgroundColor: c.tokens.surface,
                      title: Text('Remove "$title"?'),
                      content: const Text(
                        'This takes the collection out of your library. Cached audio files stay safe.',
                      ),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.of(c).pop(false),
                          child: const Text('Cancel'),
                        ),
                        FilledButton(
                          style: FilledButton.styleFrom(
                            backgroundColor: const Color(0xFFFF4D6D),
                          ),
                          onPressed: () => Navigator.of(c).pop(true),
                          child: const Text('Remove'),
                        ),
                      ],
                    ),
                  );
                  if (confirmed == true) {
                    if (onDeletePlaylist != null) {
                      await onDeletePlaylist();
                    } else {
                      await ref
                          .read(localPlaylistsProvider.notifier)
                          .removePlaylist(playlistId);
                    }
                    onDeleted?.call();
                    toast('Removed "$title"');
                  }
                },
              ),
          ],
        ],
      );
    },
  );
}

/// Full-screen viewable detail page for BOTH custom playlists (`LocalPlaylist`)
/// and built-in Skift Collections (`Liked Songs`, `Downloads`, `Device Files`,
/// `Saved SoundCloud`, `Recently Played`).
class PlaylistDetailPage extends ConsumerStatefulWidget {
  const PlaylistDetailPage({
    super.key,
    required this.playlistId,
    required this.title,
    required this.subtitle,
    required this.tracks,
    required this.svgAsset,
    required this.accent,
    this.isCustom = false,
  });

  final String playlistId;
  final String title;
  final String subtitle;
  final List<MediaTrack> tracks;
  final String svgAsset;
  final Color accent;
  final bool isCustom;

  static Future<void> open(
    BuildContext context, {
    required String playlistId,
    required String title,
    required String subtitle,
    required List<MediaTrack> tracks,
    required String svgAsset,
    required Color accent,
    bool isCustom = false,
  }) {
    Widget buildPage(BuildContext context) => PlaylistDetailPage(
          playlistId: playlistId,
          title: title,
          subtitle: subtitle,
          tracks: tracks,
          svgAsset: svgAsset,
          accent: accent,
          isCustom: isCustom,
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
  ConsumerState<PlaylistDetailPage> createState() => _PlaylistDetailPageState();
}

class OfflineCheckButton extends ConsumerWidget {
  const OfflineCheckButton({
    super.key,
    required this.title,
    required this.tracks,
  });

  final String title;
  final List<MediaTrack> tracks;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final files = ref.watch(localLibraryProvider.select((s) => s.initialized));
    final downloads =
        ref.watch(musicDownloadProvider.select((s) => s.initialized));
    return TextButton.icon(
      onPressed: !files || !downloads
          ? null
          : () async {
              final copy = await Navigator.of(context).push<LocalPlaylist>(
                MaterialPageRoute(
                  builder: (_) =>
                      OfflineCheckPage(title: title, tracks: tracks),
                ),
              );
              if (!context.mounted || copy == null) return;
              await PlaylistDetailPage.open(
                context,
                playlistId: copy.id,
                title: copy.name,
                subtitle: 'Offline copy',
                tracks: copy.tracks,
                svgAsset: 'assets/icons/lib_playlists.svg',
                accent: context.tokens.accent,
                isCustom: true,
              );
            },
      icon: const Icon(Icons.offline_pin_outlined, size: 19),
      label: Text(
        files && downloads ? 'Check offline access' : 'Loading library…',
      ),
    );
  }
}

class _PlaylistDetailPageState extends ConsumerState<PlaylistDetailPage> {
  bool _reordering = false;

  String _formatTotalDuration(List<MediaTrack> tracks) {
    final totalSec = tracks.fold<int>(0, (sum, t) => sum + t.durationSec);
    if (totalSec <= 0) return '';
    final mins = totalSec ~/ 60;
    if (mins < 60) return '$mins min';
    final hrs = mins ~/ 60;
    final rem = mins % 60;
    return '${hrs}h ${rem}m';
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final isAppleX = tokens.isAppleX;
    final reduceMotion =
        ref.watch(appSettingsProvider.select((s) => s.reduceMotion));
    final playbackSnap = watchCollectionPlayback(ref);
    final currentTrackId = playbackSnap.track?.id;
    final isPlaying = playbackSnap.isPlaying;
    final downloadCtrl = ref.read(musicDownloadProvider.notifier);

    LocalPlaylist? liveCustom;
    if (widget.isCustom) {
      final all = ref.watch(localPlaylistsProvider);
      for (final p in all) {
        if (p.id == widget.playlistId) {
          liveCustom = p;
          break;
        }
      }
    }

    final displayTitle = liveCustom?.name ?? widget.title;
    final device = isAppleX && widget.playlistId == 'pl_device'
        ? ref.watch(localLibraryProvider)
        : null;
    final displayTracks = device?.tracks ?? liveCustom?.tracks ?? widget.tracks;
    final playing = playbackSnap.track;
    final firstSong = liveCustom != null &&
            playing != null &&
            !playing.isLive &&
            playing.provider != TrackProvider.radio
        ? playing
        : null;
    final cover = collectionCover(
      displayTracks,
      current: isAppleX ? playbackSnap.track : null,
    );
    final isPinned = liveCustom?.isPinned ?? false;
    final totalDur = _formatTotalDuration(displayTracks);
    final metaLine = [
      '${displayTracks.length} ${displayTracks.length == 1 ? (isAppleX ? 'Song' : 'track') : (isAppleX ? 'Songs' : 'tracks')}',
      if (totalDur.isNotEmpty) totalDur,
    ].join(isAppleX ? ' • ' : ' · ');
    final heroSubtitle = widget.isCustom ? 'My Playlist' : 'Skift Library';
    final mixedArtists = isAppleX
        ? appleXHasMixedArtists(displayTracks, headerArtist: heroSubtitle)
        : false;

    Future<void> sharePlaylist() async {
      if (displayTracks.isEmpty) return;
      HapticFeedback.selectionClick();
      final buffer = StringBuffer('$displayTitle\n');
      for (var i = 0; i < displayTracks.length; i++) {
        final t = displayTracks[i];
        buffer.writeln('${i + 1}. ${t.title} — ${t.artist}');
      }
      await Clipboard.setData(ClipboardData(text: buffer.toString().trim()));
      if (!context.mounted) return;
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        SnackBar(
          content: Text('Copied "$displayTitle" tracklist'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }

    void addAllToQueue() {
      if (displayTracks.isEmpty) return;
      HapticFeedback.selectionClick();
      final added = ref
          .read(audioControllerProvider.notifier)
          .addAllToQueue(displayTracks);
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        SnackBar(
          content: Text('Added $added tracks to queue'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }

    void playAll({bool shuffled = false}) {
      if (displayTracks.isEmpty) return;
      HapticFeedback.mediumImpact();
      final queue = List<MediaTrack>.from(displayTracks);
      if (shuffled) queue.shuffle();
      unawaited(
        ref.read(audioControllerProvider.notifier).playTrack(
              queue.first,
              queue: queue,
            ),
      );
    }

    void openMenu() {
      HapticFeedback.selectionClick();
      showPlaylistActionMenu(
        context,
        ref: ref,
        playlistId: widget.playlistId,
        title: displayTitle,
        tracks: displayTracks,
        isCustom: widget.isCustom,
        isPinned: isPinned,
        onRequestReorder: () => setState(() => _reordering = true),
        onDeleted: () {
          if (mounted) Navigator.of(context).pop();
        },
      );
    }

    return Scaffold(
      key: Key('playlist_detail_page_${widget.playlistId}'),
      backgroundColor: tokens.canvas,
      body: _reordering && widget.isCustom
          ? SafeArea(
              child: Column(
                children: [
                  Row(
                    children: [
                      const BackButton(),
                      const Spacer(),
                      TextButton(
                        onPressed: () => setState(() => _reordering = false),
                        child: const Text('Done'),
                      ),
                      const SizedBox(width: 12),
                    ],
                  ),
                  Expanded(
                    child: ReorderableListView.builder(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 120),
                      itemCount: displayTracks.length,
                      onReorderItem: (oldIdx, newIdx) {
                        unawaited(
                          ref
                              .read(localPlaylistsProvider.notifier)
                              .reorderTracks(
                                widget.playlistId,
                                oldIdx,
                                newIdx,
                              ),
                        );
                      },
                      itemBuilder: (context, idx) {
                        final track = displayTracks[idx];
                        return _PlaylistTrackRow(
                          key: ValueKey('reorder_${track.id}_$idx'),
                          track: track,
                          isActive: currentTrackId == track.id,
                          isDownloaded: downloadCtrl
                                  .lookupValidDownloadedFilePath(track) !=
                              null,
                          showDragHandle: true,
                          onTap: () {},
                          onMore: null,
                        );
                      },
                    ),
                  ),
                ],
              ),
            )
          : CollectionFrame(
              glyph: isAppleX ? playlistGlyph(widget.playlistId) : null,
              coverTrack: cover,
              actions: [
                if (isAppleX) ...[
                  if (device != null && displayTracks.isNotEmpty)
                    CollectionAction(
                      label: 'Add Music Folder',
                      icon: Icons.create_new_folder_outlined,
                      busy: device.isScanning,
                      onPressed: ref
                          .read(localLibraryProvider.notifier)
                          .pickAndAddFolder,
                    ),
                  if (displayTracks.isNotEmpty)
                    CollectionAction(
                      key: const Key('playlist_detail_share_button'),
                      label: 'Share playlist',
                      icon: Icons.share_rounded,
                      onPressed: sharePlaylist,
                    ),
                  CollectionAction(
                    key: const Key('playlist_detail_more_button'),
                    label: 'Playlist options',
                    icon: Icons.more_vert_rounded,
                    onPressed: openMenu,
                  ),
                ] else ...[
                  if (displayTracks.any((t) => !t.isLocal && !t.isLive))
                    CollectionAction(
                      label: 'Download playlist',
                      icon: Icons.arrow_circle_down_outlined,
                      onPressed: () {
                        HapticFeedback.selectionClick();
                        final downloadable = displayTracks
                            .where((t) => !t.isLocal && !t.isLive)
                            .toList();
                        unawaited(
                          downloadCtrl.downloadPlaylistBatch(
                            playlistId: widget.playlistId,
                            playlistName: displayTitle,
                            tracks: downloadable,
                          ),
                        );
                        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
                          SnackBar(
                            content: Text(
                              'Downloading ${downloadable.length} tracks...',
                            ),
                            behavior: SnackBarBehavior.floating,
                          ),
                        );
                      },
                    ),
                  CollectionAction(
                    key: const Key('playlist_detail_more_button'),
                    label: 'Playlist options',
                    icon: Icons.more_horiz_rounded,
                    onPressed: openMenu,
                  ),
                ],
              ],
              child: CustomScrollView(
                physics: SkiftScrollPhysics.vertical,
                slivers: [
                  if (!isAppleX || displayTracks.isNotEmpty)
                    SliverToBoxAdapter(
                      child: CollectionHero(
                        title: displayTitle,
                        subtitle: heroSubtitle,
                        metadata: isAppleX ? metaLine : metaLine.toUpperCase(),
                        pinned: isPinned,
                        cover: cover,
                        tracks: displayTracks,
                        reduceMotion: reduceMotion,
                        bottomFadeColor: tokens.canvas,
                        playKey: const Key('playlist_detail_play_button'),
                        shuffleKey: const Key('playlist_detail_shuffle_button'),
                        onPlay: displayTracks.isEmpty ? null : () => playAll(),
                        onShuffle: displayTracks.isEmpty
                            ? null
                            : () => playAll(shuffled: true),
                        secondaryActionIcon: Icons.add_rounded,
                        secondaryActionLabel: 'Add playlist to queue',
                        onSecondaryAction:
                            displayTracks.isEmpty ? null : addAllToQueue,
                      ),
                    ),
                  if (displayTracks.isNotEmpty && !isAppleX)
                    SliverToBoxAdapter(
                      child: Center(
                        child: OfflineCheckButton(
                          title: displayTitle,
                          tracks: displayTracks,
                        ),
                      ),
                    ),
                  if (device != null && displayTracks.isEmpty)
                    AppleXEmptyCollection(
                      glyph: LibraryGlyph.device,
                      title: displayTitle,
                      message: device.isScanning
                          ? 'Looking for music in your folders…'
                          : device.errorMessage ??
                              'Choose a folder to play music stored on this device.',
                      busy: device.isScanning,
                      actionLabel: 'Add Music Folder',
                      actionIcon: Icons.create_new_folder_outlined,
                      onAction: ref
                          .read(localLibraryProvider.notifier)
                          .pickAndAddFolder,
                    )
                  else if (isAppleX && displayTracks.isEmpty)
                    AppleXEmptyCollection(
                      glyph: playlistGlyph(widget.playlistId),
                      title: displayTitle,
                      message: firstSong != null
                          ? 'Start this playlist with “${context.musicTitle(firstSong.title)}”.'
                          : liveCustom != null
                              ? 'Play a song, then come back here to add it to this playlist.'
                              : 'This playlist has no songs yet.',
                      actionLabel:
                          firstSong != null ? 'Add Current Song' : 'Find Songs',
                      actionIcon: firstSong != null
                          ? Icons.add_rounded
                          : Icons.search_rounded,
                      onAction: firstSong != null
                          ? () => ref
                                  .read(localPlaylistsProvider.notifier)
                                  .addTracksToPlaylist(
                                widget.playlistId,
                                [firstSong],
                              )
                          : () =>
                              YtmSearchScreen.open(context, returnOnPlay: true),
                    )
                  else if (displayTracks.isEmpty)
                    const SliverToBoxAdapter(
                      child: CollectionEmptyCard(
                        icon: Icons.queue_music_rounded,
                        title: 'This playlist is empty',
                        message:
                            'Add songs from anywhere in Skift to start building this playlist.',
                      ),
                    )
                  else
                    SliverPadding(
                      padding: EdgeInsets.fromLTRB(
                        isAppleX ? 0 : 16,
                        0,
                        isAppleX ? 0 : 16,
                        isAppleX
                            ? 176 + MediaQuery.paddingOf(context).bottom
                            : 120,
                      ),
                      sliver: SliverList.builder(
                        itemCount: displayTracks.length,
                        itemBuilder: (context, idx) {
                          final track = displayTracks[idx];
                          final isDownloaded =
                              downloadCtrl.lookupValidDownloadedFilePath(
                                    track,
                                  ) !=
                                  null;
                          void onTrackTap() {
                            HapticFeedback.selectionClick();
                            unawaited(
                              ref
                                  .read(
                                    audioControllerProvider.notifier,
                                  )
                                  .playTrack(
                                    track,
                                    queue: displayTracks,
                                  ),
                            );
                          }

                          return PlaylistSongRow(
                            track: track,
                            index: idx,
                            isActive: currentTrackId == track.id,
                            isPlaying: isPlaying,
                            isDownloaded: isDownloaded,
                            mixedArtists: mixedArtists,
                            customPlaylistId:
                                widget.isCustom ? widget.playlistId : null,
                            onTap: onTrackTap,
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

/// Shared track presentation and queue actions for ordinary and radio playlists.
class PlaylistSongRow extends ConsumerWidget {
  const PlaylistSongRow({
    required this.track,
    required this.index,
    required this.isActive,
    required this.isPlaying,
    required this.isDownloaded,
    required this.onTap,
    this.mixedArtists = true,
    this.customPlaylistId,
    super.key,
  });

  final MediaTrack track;
  final int index;
  final bool isActive, isPlaying, isDownloaded, mixedArtists;
  final VoidCallback onTap;
  final String? customPlaylistId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    void onTrackMore() => showSkiftFloatingMoreModal<void>(
          context,
          barrierLabel: 'Track options',
          builder: (sheetCtx) {
            final dark = Theme.of(sheetCtx).brightness == Brightness.dark;
            final ink = dark ? Colors.white : const Color(0xFF0E1015);
            final subInk =
                dark ? Colors.white.withAlpha(156) : const Color(0xFF5A6070);
            return SkiftFloatingMoreModal(
              maxWidth: 284,
              header: Row(
                children: [
                  TrackArtwork(
                    imageUrl: track.artworkUrl,
                    localPath: track.localCoverPath,
                    seed: track.accentSeed,
                    size: 40,
                    radius: 10,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          context.musicTitle(track.title),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: sheetCtx.text.titleSmall?.copyWith(
                            color: ink,
                            fontWeight: FontWeight.w700,
                            fontSize: 13.8,
                          ),
                        ),
                        Text(
                          context.musicArtist(track.artist),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: sheetCtx.text.bodySmall?.copyWith(
                            color: subInk,
                            fontSize: 11.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              children: [
                SkiftFloatingMoreItem(
                  icon: Icons.playlist_play_rounded,
                  classicSvg: ClassicSettingsIcons.playNextList,
                  label: 'Play next',
                  onTap: () {
                    Navigator.of(sheetCtx).pop();
                    ref
                        .read(
                          audioControllerProvider.notifier,
                        )
                        .playNext(track);
                  },
                ),
                SkiftFloatingMoreItem(
                  icon: Icons.queue_music_rounded,
                  classicSvg: ClassicSettingsIcons.addToQueueList,
                  label: 'Add to queue',
                  onTap: () {
                    Navigator.of(sheetCtx).pop();
                    ref
                        .read(
                          audioControllerProvider.notifier,
                        )
                        .addToQueue(track);
                  },
                ),
                if (customPlaylistId != null) ...[
                  const SkiftFloatingMoreDivider(),
                  SkiftFloatingMoreItem(
                    icon: Icons.remove_circle_outline_rounded,
                    classicSvg: ClassicSettingsIcons.removeCircle,
                    destructive: true,
                    label: 'Remove from playlist',
                    onTap: () {
                      Navigator.of(sheetCtx).pop();
                      unawaited(
                        ref
                            .read(
                              localPlaylistsProvider.notifier,
                            )
                            .removeTrackFromPlaylist(
                              customPlaylistId!,
                              track.id,
                            ),
                      );
                    },
                  ),
                ],
              ],
            );
          },
        );

    if (context.tokens.isAppleX) {
      return AppleXTrackRow(
        key: ValueKey('apple_x_track_${track.id}_$index'),
        track: track,
        index: index,
        isActive: isActive,
        isPlaying: isPlaying,
        showIndicatorDot: isDownloaded,
        showArtistSubtitle: mixedArtists,
        showTopDivider: index == 0,
        onTap: onTap,
        onMore: onTrackMore,
      );
    }

    return _PlaylistTrackRow(
      track: track,
      isActive: isActive,
      isDownloaded: isDownloaded,
      onTap: onTap,
      onMore: onTrackMore,
    );
  }
}

class _PlaylistTrackRow extends StatelessWidget {
  const _PlaylistTrackRow({
    super.key,
    required this.track,
    required this.isActive,
    required this.isDownloaded,
    required this.onTap,
    this.onMore,
    this.showDragHandle = false,
  });

  final MediaTrack track;
  final bool isActive;
  final bool isDownloaded;
  final VoidCallback onTap;
  final VoidCallback? onMore;
  final bool showDragHandle;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: showDragHandle ? null : onTap,
      child: Container(
        margin: const EdgeInsets.only(bottom: 4),
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
        decoration: BoxDecoration(
          color: isActive ? tokens.surfaceHigh : Colors.transparent,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          children: [
            TrackArtwork(
              imageUrl: track.artworkUrl,
              localPath: track.localCoverPath,
              seed: track.accentSeed,
              size: 48,
              radius: 10,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    context.musicTitle(track.title),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.text.titleSmall?.copyWith(
                      color: isActive ? tokens.accent : tokens.ink,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    context.musicArtist(track.artist),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.text.bodySmall?.copyWith(
                      color: tokens.inkMuted,
                    ),
                  ),
                ],
              ),
            ),
            if (isDownloaded) ...[
              const SizedBox(width: 6),
              const Icon(
                Icons.download_done_rounded,
                size: 16,
                color: Color(0xFF10B981),
              ),
            ],
            if (track.durationSec > 0) ...[
              const SizedBox(width: 8),
              Text(
                track.formattedDuration,
                style: SkiftTheme.mono(
                  color: tokens.inkMuted,
                  size: 11,
                ),
              ),
            ],
            if (showDragHandle) ...[
              const SizedBox(width: 8),
              Icon(Icons.drag_handle_rounded, color: tokens.inkMuted),
            ] else if (onMore != null)
              IconButton(
                visualDensity: VisualDensity.compact,
                icon: Icon(
                  Icons.more_horiz_rounded,
                  size: 18,
                  color: tokens.inkMuted,
                ),
                onPressed: onMore,
              ),
          ],
        ),
      ),
    );
  }
}
