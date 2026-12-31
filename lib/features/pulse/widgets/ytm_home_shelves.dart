import '../../../shared/widgets/classic_heading.dart';
import '../../../shared/widgets/classic_backdrop.dart';
import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/local/local_playlists_controller.dart';
import '../../../core/models/music_style.dart';
import '../../../core/models/home_feed.dart';
import '../../../core/models/media_track.dart';
import '../../../core/providers/skift_providers.dart';
import '../../../core/theme/skift_scroll_behavior.dart';
import '../../../core/theme/skift_theme.dart';
import '../../../shared/widgets/skift_skeleton.dart';
import '../../../shared/widgets/track_artwork.dart';
import '../../../shared/widgets/tyfs_icons.dart';
import '../../search/widgets/ytm_artist_channel_sheet.dart';
import 'orca_shuffle.dart';

/// Renders an authentic YouTube Music `FEmusic_home` shelf:
/// - [YtmShelfLayout.quickPicksColumns]: 4-row-per-column swipeable horizontal
///   song pager (matching YouTube Music's Quick picks / Song mixes).
/// - [YtmShelfLayout.carousel]: horizontal editorial carousel supporting
///   Square Albums/Playlists/Songs, 16:9 Music Videos, and Circular Artists.
class YtmHomeShelfSection extends StatelessWidget {
  const YtmHomeShelfSection({
    required this.shelf,
    required this.activeTrackId,
    required this.onPlayTrack,
    required this.onOpenCollection,
    required this.onTrackMore,
    super.key,
  });

  final MusicShelf shelf;
  final String? activeTrackId;
  final void Function(MediaTrack track, List<MediaTrack> queue) onPlayTrack;
  final void Function(YtmHomeCardItem item) onOpenCollection;
  final void Function(MediaTrack track, List<MediaTrack> queue) onTrackMore;

  List<YtmHomeCardItem> _resolvedItems() {
    if (shelf.items.isNotEmpty) return shelf.items;
    return shelf.tracks
        .map(
          (t) => YtmHomeCardItem(
            id: t.id,
            title: t.title,
            subtitle: t.album.isNotEmpty ? '${t.artist} • ${t.album}' : t.artist,
            artworkUrl: t.artworkUrl,
            localCoverPath: t.localCoverPath,
            kind: YtmHomeItemKind.song,
            videoId: t.videoId ?? '',
            track: t,
          ),
        )
        .toList(growable: false);
  }

  @override
  Widget build(BuildContext context) {
    final items = _resolvedItems();
    if (items.isEmpty) return const SizedBox.shrink();

    final playableQueue = <MediaTrack>[
      for (final item in items)
        if (item.track != null) item.track!,
    ];

    final isQuickPicks = shelf.layout == YtmShelfLayout.quickPicksColumns &&
        playableQueue.isNotEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _YtmHomeShelfHeader(
          eyebrow: shelf.subtitle,
          title: shelf.title,
          onPlayAll: playableQueue.isEmpty
              ? null
              : () {
                  HapticFeedback.mediumImpact();
                  onPlayTrack(playableQueue.first, playableQueue);
                },
        ),
        const SizedBox(height: 12),
        if (isQuickPicks)
          _YtmQuickPicksColumns(
            tracks: playableQueue,
            activeTrackId: activeTrackId,
            onPlayTrack: (track) => onPlayTrack(track, playableQueue),
            onMore: (track) => onTrackMore(track, playableQueue),
          )
        else
          _YtmRichCarousel(
            items: items,
            playableQueue: playableQueue,
            activeTrackId: activeTrackId,
            onPlayTrack: onPlayTrack,
            onOpenCollection: onOpenCollection,
          ),
      ],
    );
  }
}

class _YtmHomeShelfHeader extends StatelessWidget {
  const _YtmHomeShelfHeader({
    required this.eyebrow,
    required this.title,
    this.onPlayAll,
  });

  final String eyebrow;
  final String title;
  final VoidCallback? onPlayAll;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cleanEyebrow = eyebrow.trim();
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 18),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (cleanEyebrow.isNotEmpty) ...[
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: tokens.monochromeArt ? tokens.ink : const Color(0xffffc4ed),
                      borderRadius: BorderRadius.circular(3),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      child: Text(
                        cleanEyebrow.toUpperCase(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: context.text.labelSmall?.copyWith(
                          color: tokens.monochromeArt ? tokens.canvas : const Color(0xff191419),
                          fontSize: 9.5,
                          fontWeight: FontWeight.w800,
                          letterSpacing: .6,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 4),
                ],
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.titleLarge?.copyWith(
                    fontSize: 26,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -1,
                  ),
                ),
              ],
            ),
          ),
          if (onPlayAll != null) ...[
            const SizedBox(width: 10),
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onPlayAll,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 11,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: isDark
                      ? tokens.surfaceHigh
                      : const Color(0xFFF8F6F3),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: isDark ? tokens.border : const Color(0xFFD4CFC6),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.play_arrow_rounded, size: 17, color: tokens.ink),
                    const SizedBox(width: 3),
                    Text(
                      'Play all',
                      style: context.text.bodySmall?.copyWith(
                        color: tokens.ink,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// YouTube Music's signature 4-row-per-column swipeable Quick Picks pager.
class _YtmQuickPicksColumns extends StatelessWidget {
  const _YtmQuickPicksColumns({
    required this.tracks,
    required this.activeTrackId,
    required this.onPlayTrack,
    required this.onMore,
  });

  final List<MediaTrack> tracks;
  final String? activeTrackId;
  final ValueChanged<MediaTrack> onPlayTrack;
  final ValueChanged<MediaTrack> onMore;

  static const int _rowsPerColumn = 4;

  @override
  Widget build(BuildContext context) {
    final columns = <List<MediaTrack>>[];
    for (var i = 0; i < tracks.length; i += _rowsPerColumn) {
      final end = (i + _rowsPerColumn).clamp(0, tracks.length);
      columns.add(tracks.sublist(i, end));
    }
    final maxRows = columns.isEmpty ? 0 : columns.first.length;
    final listHeight = (maxRows * 64.0).clamp(64.0, 260.0);

    return LayoutBuilder(
      builder: (context, constraints) {
        final colWidth = (constraints.maxWidth - 48).clamp(260.0, 360.0);
        return SizedBox(
          height: listHeight,
          child: ListView.builder(
            primary: false,
            addAutomaticKeepAlives: false,
            padding: const EdgeInsets.fromLTRB(18, 0, 4, 0),
            scrollDirection: Axis.horizontal,
            physics: SkiftScrollPhysics.horizontal,
            itemExtent: colWidth + 14.0,
            itemCount: columns.length,
            itemBuilder: (context, colIdx) {
              final colTracks = columns[colIdx];
              return Padding(
                padding: const EdgeInsets.only(right: 14),
                child: RepaintBoundary(
                  child: SizedBox(
                    width: colWidth,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        for (var r = 0; r < colTracks.length; r++) ...[
                          if (r > 0) const SizedBox(height: 6),
                          _YtmQuickPickRow(
                            track: colTracks[r],
                            isCurrent: activeTrackId == colTracks[r].id,
                            onTap: () {
                              HapticFeedback.selectionClick();
                              onPlayTrack(colTracks[r]);
                            },
                            onMore: () {
                              HapticFeedback.selectionClick();
                              onMore(colTracks[r]);
                            },
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        );
      },
    );
  }
}

class _YtmQuickPickRow extends StatelessWidget {
  const _YtmQuickPickRow({
    required this.track,
    required this.isCurrent,
    required this.onTap,
    required this.onMore,
  });

  final MediaTrack track;
  final bool isCurrent;
  final VoidCallback onTap;
  final VoidCallback onMore;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        height: 58,
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        decoration: BoxDecoration(
          color: isCurrent
              ? tokens.accent.withAlpha(24)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          children: [
            TrackArtwork(
              imageUrl: track.artworkUrl,
              localPath: track.localCoverPath,
              seed: track.accentSeed,
              size: 48,
              radius: 8,
            ).orcaSong(track.id, onTap),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    context.musicTitle(track.title),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.text.titleSmall?.copyWith(
                      fontSize: 13.8,
                      fontWeight: FontWeight.w700,
                      color: isCurrent ? tokens.accent : tokens.ink,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    track.album.isNotEmpty
                        ? '${context.musicArtist(track.artist)} • ${track.album}'
                        : context.musicArtist(track.artist),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.text.bodySmall?.copyWith(
                      fontSize: 12,
                      color: tokens.inkMuted,
                    ),
                  ),
                ],
              ),
            ),
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onMore,
              child: SizedBox(
                width: 34,
                height: 34,
                child: Center(
                  child: TyfsIcon(
                    TyfsIconGlyph.moreVertical,
                    size: 16,
                    color: tokens.inkMuted,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _YtmRichCarousel extends StatelessWidget {
  const _YtmRichCarousel({
    required this.items,
    required this.playableQueue,
    required this.activeTrackId,
    required this.onPlayTrack,
    required this.onOpenCollection,
  });

  final List<YtmHomeCardItem> items;
  final List<MediaTrack> playableQueue;
  final String? activeTrackId;
  final void Function(MediaTrack track, List<MediaTrack> queue) onPlayTrack;
  final void Function(YtmHomeCardItem item) onOpenCollection;

  @override
  Widget build(BuildContext context) {
    final hasWideVideo = items.any((i) => i.isLandscape);
    final listHeight = hasWideVideo ? 204.0 : 216.0;

    // Use O(1) fixed itemExtent whenever all cards in the shelf share one width.
    double? uniformCardWidth;
    if (items.isNotEmpty) {
      double widthFor(YtmHomeCardItem item) {
        final isArtist = item.kind == YtmHomeItemKind.artist;
        final isLandscape = item.isLandscape && !isArtist;
        return isLandscape ? 232.0 : (isArtist ? 138.0 : 150.0);
      }
      final firstW = widthFor(items.first);
      if (items.every((i) => widthFor(i) == firstW)) {
        uniformCardWidth = firstW;
      }
    }

    Widget buildCard(int idx) {
      final item = items[idx];
      final isCurrent = item.track != null && item.track!.id == activeTrackId;
      return RepaintBoundary(
        child: _YtmHomeCard(
          item: item,
          isCurrent: isCurrent,
          onTap: () {
            HapticFeedback.selectionClick();
            if (item.track != null) {
              onPlayTrack(
                item.track!,
                playableQueue.isNotEmpty ? playableQueue : [item.track!],
              );
            } else {
              onOpenCollection(item);
            }
          },
        ),
      );
    }

    return SizedBox(
      height: listHeight,
      child: uniformCardWidth != null
          ? ListView.builder(
              primary: false,
              addAutomaticKeepAlives: false,
              padding: const EdgeInsets.fromLTRB(18, 0, 6, 0),
              scrollDirection: Axis.horizontal,
              scrollCacheExtent: const ScrollCacheExtent.pixels(420),
              physics: SkiftScrollPhysics.horizontal,
              itemExtent: uniformCardWidth + 12.0,
              itemCount: items.length,
              itemBuilder: (context, idx) => Padding(
                padding: const EdgeInsets.only(right: 12),
                child: buildCard(idx),
              ),
            )
          : ListView.separated(
              primary: false,
              addAutomaticKeepAlives: false,
              padding: const EdgeInsets.symmetric(horizontal: 18),
              scrollDirection: Axis.horizontal,
              scrollCacheExtent: const ScrollCacheExtent.pixels(420),
              physics: SkiftScrollPhysics.horizontal,
              itemCount: items.length,
              separatorBuilder: (_, __) => const SizedBox(width: 12),
              itemBuilder: (context, idx) => buildCard(idx),
            ),
    );
  }
}

class _YtmHomeCard extends StatelessWidget {
  const _YtmHomeCard({
    required this.item,
    required this.isCurrent,
    required this.onTap,
  });

  final YtmHomeCardItem item;
  final bool isCurrent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final isArtist = item.kind == YtmHomeItemKind.artist;
    final isLandscape = item.isLandscape && !isArtist;
    final cardWidth = isLandscape ? 232.0 : (isArtist ? 138.0 : 150.0);
    final artHeight = isLandscape ? 130.0 : (isArtist ? 138.0 : 150.0);

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: SizedBox(
        width: cardWidth,
        child: Column(
          crossAxisAlignment:
              isArtist ? CrossAxisAlignment.center : CrossAxisAlignment.start,
          children: [
            Stack(
              children: [
                if (isLandscape)
                  ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: SizedBox(
                      width: cardWidth,
                      height: artHeight,
                      child: TrackArtwork(
                        imageUrl: item.artworkUrl,
                        localPath: item.effectiveLocalCoverPath,
                        seed: item.id.hashCode,
                        size: cardWidth,
                        radius: 12,
                        cropYoutubeLetterbox: false,
                        disableOuterClip: true,
                      ),
                    ),
                  )
                else
                  TrackArtwork(
                    imageUrl: item.artworkUrl,
                    localPath: item.effectiveLocalCoverPath,
                    seed: item.id.hashCode,
                    size: artHeight,
                    radius: isArtist ? artHeight / 2 : 12,
                  ),
                if (isCurrent)
                  Positioned.fill(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(
                          isArtist ? artHeight / 2 : 12,
                        ),
                        border: Border.all(color: tokens.accent, width: 2.0),
                      ),
                    ),
                  ),
                if (item.kind == YtmHomeItemKind.playlist ||
                    item.kind == YtmHomeItemKind.album)
                  Positioned(
                    right: 8,
                    bottom: 8,
                    child: Container(
                      width: 30,
                      height: 30,
                      decoration: BoxDecoration(
                        color: Colors.black.withAlpha(175),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: Colors.white.withAlpha(55),
                          width: 0.9,
                        ),
                      ),
                      child: const Center(
                        child: TyfsIcon(
                          TyfsIconGlyph.play,
                          size: 13,
                          color: Colors.white,
                          animateOnTap: false,
                        ),
                      ),
                    ),
                  ),
              ],
            ).orcaSong(item.track?.id, onTap),
            const SizedBox(height: 8),
            Text(
              item.kind == YtmHomeItemKind.artist ? context.musicArtist(item.title) : item.track == null ? item.title : context.musicTitle(item.title),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: isArtist ? TextAlign.center : TextAlign.start,
              style: context.text.titleSmall?.copyWith(
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
                color: isCurrent ? tokens.accent : tokens.ink,
              ),
            ),
            if (item.subtitle.isNotEmpty) ...[
              const SizedBox(height: 2),
              Text(
                item.track == null ? item.subtitle : context.musicArtist(item.subtitle),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                textAlign: isArtist ? TextAlign.center : TextAlign.start,
                style: context.text.bodySmall?.copyWith(
                  fontSize: 11.5,
                  height: 1.25,
                  color: tokens.inkMuted,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Interactive YouTube Music Playlist / Album / Mix / Artist bottom sheet opened
/// from any collection card on the Home feed.
class YtmCollectionSheet extends ConsumerStatefulWidget {
  const YtmCollectionSheet({
    required this.item,
    required this.onTrackMore,
    super.key,
  });

  final YtmHomeCardItem item;
  final void Function(MediaTrack track, List<MediaTrack> queue) onTrackMore;

  static Future<void> show(
    BuildContext context, {
    required YtmHomeCardItem item,
    required void Function(MediaTrack track, List<MediaTrack> queue)
        onTrackMore,
  }) {
    if ((item.kind == YtmHomeItemKind.artist ||
            item.browseId.trim().startsWith('UC')) &&
        item.browseId.trim().isNotEmpty) {
      return YtmArtistChannelSheet.show(
        context,
        browseId: item.browseId,
        artistName: item.title,
        subtitle: item.subtitle,
        artworkUrl: item.artworkUrl,
        onTrackMore: onTrackMore,
      );
    }
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => YtmCollectionSheet(
        item: item,
        onTrackMore: onTrackMore,
      ),
    );
  }

  @override
  ConsumerState<YtmCollectionSheet> createState() => _YtmCollectionSheetState();
}

class _YtmCollectionSheetState extends ConsumerState<YtmCollectionSheet> {
  List<MediaTrack> _tracks = const [];
  bool _loading = true;
  bool _failed = false;
  bool _savingPlaylist = false;
  LocalPlaylist? _savedPlaylist;

  Future<void> _saveOrDownloadPlaylist() async {
    if (_savingPlaylist || _tracks.isEmpty) return;
    HapticFeedback.selectionClick();
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (_savedPlaylist != null) {
      final saved = _savedPlaylist!;
      final downloadable =
          saved.tracks.where((t) => !t.isLocal && !t.isLive).toList();
      if (downloadable.isEmpty) return;
      unawaited(
        ref.read(musicDownloadProvider.notifier).downloadPlaylistBatch(
              playlistId: saved.id,
              playlistName: saved.name,
              tracks: downloadable,
            ),
      );
      messenger
        ?..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              'Downloading ${downloadable.length} song${downloadable.length == 1 ? '' : 's'} from "${saved.name}"...',
            ),
            behavior: SnackBarBehavior.floating,
          ),
        );
      return;
    }

    setState(() => _savingPlaylist = true);
    try {
      final saved = await ref
          .read(localPlaylistsProvider.notifier)
          .saveRemotePlaylist(widget.item.title, _tracks);
      if (!mounted) return;
      setState(() {
        _savedPlaylist = saved;
        _savingPlaylist = false;
      });
      final downloadable =
          saved.tracks.where((t) => !t.isLocal && !t.isLive).toList();
      messenger
        ?..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              'Saved "${saved.name}" (${saved.tracks.length} songs) to your playlists',
            ),
            behavior: SnackBarBehavior.floating,
            action: downloadable.isNotEmpty
                ? SnackBarAction(
                    label: 'Download all',
                    onPressed: () {
                      unawaited(
                        ref
                            .read(musicDownloadProvider.notifier)
                            .downloadPlaylistBatch(
                              playlistId: saved.id,
                              playlistName: saved.name,
                              tracks: downloadable,
                            ),
                      );
                    },
                  )
                : null,
          ),
        );
    } catch (_) {
      if (!mounted) return;
      setState(() => _savingPlaylist = false);
      messenger
        ?..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text('Could not save playlist right now.'),
            behavior: SnackBarBehavior.floating,
          ),
        );
    }
  }

  @override
  void initState() {
    super.initState();
    unawaited(_loadTracks());
  }

  Future<void> _loadTracks() async {
    final ytm = ref.read(directYtMusicClientProvider);
    final item = widget.item;
    try {
      var fetched = <MediaTrack>[];
      if (item.browseId.isNotEmpty) {
        fetched = await ytm.fetchBrowseTracks(
          item.browseId,
          fallbackQuery: item.title,
          fallbackArtwork: item.artworkUrl,
          fallbackArtist:
              item.kind == YtmHomeItemKind.artist ? item.title : '',
          fallbackAlbum: item.kind == YtmHomeItemKind.album ? item.title : '',
          limit: 1000,
        );
      } else if (item.playlistId.isNotEmpty) {
        fetched = await ytm.fetchBrowseTracks(
          'VL${item.playlistId}',
          fallbackQuery: item.title,
          fallbackArtwork: item.artworkUrl,
          limit: 1000,
        );
      }
      if (!mounted) return;
      setState(() {
        _tracks = fetched;
        _loading = false;
        _failed = fetched.isEmpty;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _failed = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final item = widget.item;
    final currentTrackId = ref.watch(
      audioControllerProvider.select((s) => s.currentTrack?.id),
    );

    final dark = Theme.of(context).brightness == Brightness.dark;
    final playBg = tokens.useClassicPeach
        ? tokens.classicControl
        : (dark ? tokens.pureControl : const Color(0xFF34312C));
    final playFg = tokens.useClassicPeach
        ? tokens.onClassicControl
        : (dark ? tokens.onPureControl : const Color(0xFFF8F6F3));
    return DraggableScrollableSheet(
      initialChildSize: 0.78,
      minChildSize: 0.45,
      maxChildSize: 0.94,
      builder: (context, scrollController) {
        return Material(
          color: Theme.of(context).brightness == Brightness.dark
              ? SkiftPalette.graphite
              : tokens.canvas,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 14),
                child: Row(
                  children: [
                    TrackArtwork(
                      imageUrl: item.artworkUrl,
                      localPath: item.effectiveLocalCoverPath,
                      seed: item.id.hashCode,
                      size: 68,
                      radius: item.kind == YtmHomeItemKind.artist ? 34 : 12,
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          tokens.isClassic ? ClassicTag(item.badgeLabel)
                              : Text(
                            item.badgeLabel,
                            style: SkiftTheme.mono(
                              color: tokens.accent,
                              size: 9.5,
                              letterSpacing: 1.0,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            item.kind == YtmHomeItemKind.artist ? context.musicArtist(item.title) : item.track == null ? item.title : context.musicTitle(item.title),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: context.text.titleLarge?.copyWith(
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          if (item.subtitle.isNotEmpty) ...[
                            const SizedBox(height: 2),
                            Text(
                              item.track == null ? item.subtitle : context.musicArtist(item.subtitle),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: context.text.bodySmall?.copyWith(
                                color: tokens.inkMuted,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              if (!_loading && _tracks.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                  child: Row(
                    children: [
                      Expanded(
                        child: FilledButton.icon(
                          style: FilledButton.styleFrom(
                            backgroundColor: playBg,
                            foregroundColor: playFg,
                            padding: const EdgeInsets.symmetric(vertical: 11),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(999),
                            ),
                          ),
                          onPressed: () {
                            HapticFeedback.mediumImpact();
                            ref
                                .read(audioControllerProvider.notifier)
                                .playTrack(_tracks.first, queue: _tracks);
                            Navigator.of(context).pop();
                          },
                          icon: TyfsIcon(
                            TyfsIconGlyph.play,
                            size: 14,
                            color: playFg,
                            animateOnTap: false,
                          ),
                          label: const Text('Play all'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: tokens.ink,
                            side: BorderSide(color: tokens.border),
                            padding: const EdgeInsets.symmetric(vertical: 11),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(999),
                            ),
                          ),
                          onPressed: () {
                            HapticFeedback.mediumImpact();
                            final shuffled = [..._tracks]..shuffle();
                            ref
                                .read(audioControllerProvider.notifier)
                                .playTrack(shuffled.first, queue: shuffled);
                            Navigator.of(context).pop();
                          },
                          icon: TyfsIcon(
                            TyfsIconGlyph.shuffle,
                            size: 14,
                            color: tokens.ink,
                            animateOnTap: false,
                          ),
                          label: const Text('Shuffle'),
                        ),
                      ),
                    ],
                  ),
                ),
              if (!_loading && _tracks.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                  child: SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      key: const Key('ytm_save_playlist_button'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor:
                            _savedPlaylist != null ? tokens.accent : tokens.ink,
                        side: BorderSide(
                          color: _savedPlaylist != null
                              ? tokens.accent.withAlpha(140)
                              : tokens.border,
                        ),
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(999),
                        ),
                      ),
                      onPressed:
                          _savingPlaylist ? null : _saveOrDownloadPlaylist,
                      icon: Icon(
                        _savedPlaylist != null
                            ? Icons.download_for_offline_outlined
                            : Icons.playlist_add_rounded,
                        size: 17,
                      ),
                      label: Text(
                        _savingPlaylist
                            ? 'Saving playlist...'
                            : _savedPlaylist != null
                                ? 'Saved · Download all (${_savedPlaylist!.tracks.where((t) => !t.isLocal && !t.isLive).length})'
                                : 'Save as my playlist',
                      ),
                    ),
                  ),
                ),
              Expanded(
                child: _loading
                    ? ListView.builder(
                        controller: scrollController,
                        padding: const EdgeInsets.symmetric(horizontal: 20),
                        itemCount: 7,
                        itemBuilder: (_, __) => const Padding(
                          padding: EdgeInsets.only(bottom: 10),
                          child: SkiftShimmer(
                            child: SkeletonBox(height: 54, radius: 10),
                          ),
                        ),
                      )
                    : _failed
                        ? Center(
                            child: Padding(
                              padding: const EdgeInsets.all(24),
                              child: Text(
                                'Could not load tracks for ${item.title} right now.',
                                textAlign: TextAlign.center,
                                style: context.text.bodyMedium?.copyWith(
                                  color: tokens.inkMuted,
                                ),
                              ),
                            ),
                          )
                        : ListView.separated(
                            controller: scrollController,
                            padding: const EdgeInsets.fromLTRB(14, 0, 14, 28),
                            itemCount: _tracks.length,
                            separatorBuilder: (_, __) =>
                                const SizedBox(height: 4),
                            itemBuilder: (context, idx) {
                              final track = _tracks[idx];
                              return _YtmQuickPickRow(
                                track: track,
                                isCurrent: currentTrackId == track.id,
                                onTap: () {
                                  HapticFeedback.selectionClick();
                                  ref
                                      .read(audioControllerProvider.notifier)
                                      .playTrack(track, queue: _tracks);
                                },
                                onMore: () {
                                  Navigator.of(context).pop();
                                  widget.onTrackMore(track, _tracks);
                                },
                              );
                            },
                          ),
              ),
            ],
          ).withClassicArt(context),
        );
      },
    );
  }
}
