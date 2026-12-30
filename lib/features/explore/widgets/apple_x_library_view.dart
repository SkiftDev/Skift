import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoIcons;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/models/media_track.dart';
import '../../../core/models/music_style.dart';
import '../../../core/providers/skift_providers.dart';
import '../../../core/theme/skift_scroll_behavior.dart';
import '../../../shared/widgets/skift_floating_more_modal.dart';
import '../../../shared/widgets/track_artwork.dart';
import '../../discovery/smart_playlists_page.dart';
import '../../search/song_catalog.dart';
import '../../search/ytm_search_screen.dart';
import '../../shell/widgets/apple_x_dock.dart';
import '../../stats/listening_journal_page.dart';
import '../../stats/listening_stats_section.dart';
import 'apple_x_empty_collection.dart';
import 'collection_hero.dart';
import 'library_collection.dart';
import 'library_artwork.dart';
import 'minx_library_view.dart';
import 'playlist_detail_page.dart';

/// 2026 AppleX **Library** view matching Apple Music's clean OLED Library:
/// - Bold "Library" header with circular Create Playlist & More buttons
/// - Clean hairline-separated category rows (Playlists, Liked Songs, Downloads,
///   Device Files, YouTube Music, SoundCloud, Saved Radio)
/// - "Recently Added" 2-column square-cover editorial grid underneath
/// - Smooth drill-down into AppleX full-bleed collection / playlist views.
class AppleXLibraryView extends ConsumerStatefulWidget {
  const AppleXLibraryView({
    super.key,
    required this.activeTab,
    required this.combinedTracks,
    required this.likedSongs,
    required this.downloadedTracks,
    required this.deviceFiles,
    required this.savedYtm,
    required this.savedSoundCloud,
    required this.savedRadio,
    required this.playlists,
    required this.currentTrackId,
    required this.isPlaying,
    required this.onSelectTab,
    required this.onPlayTrack,
    required this.onShuffleTracks,
    required this.onOpenTrackOptions,
    required this.onOpenLocalImport,
    this.onManageFolders,
    required this.onOpenTools,
    this.onOpenWifiTransfer,
    this.onCreatePlaylist,
    this.onToggleLike,
    this.likedIds = const {},
  });

  final LibraryTab activeTab;
  final List<MediaTrack> combinedTracks;
  final List<MediaTrack> likedSongs;
  final List<MediaTrack> downloadedTracks;
  final List<MediaTrack> deviceFiles;
  final List<MediaTrack> savedYtm;
  final List<MediaTrack> savedSoundCloud;
  final List<MediaTrack> savedRadio;
  final List<MinxLibraryPlaylistItem> playlists;
  final String? currentTrackId;
  final bool isPlaying;
  final ValueChanged<LibraryTab> onSelectTab;
  final void Function(MediaTrack track, List<MediaTrack> contextTracks)
      onPlayTrack;
  final ValueChanged<List<MediaTrack>> onShuffleTracks;
  final void Function(MediaTrack track, List<MediaTrack> contextTracks)
      onOpenTrackOptions;
  final VoidCallback onOpenLocalImport;
  final VoidCallback? onManageFolders;
  final VoidCallback onOpenTools;
  final VoidCallback? onOpenWifiTransfer;
  final VoidCallback? onCreatePlaylist;
  final ValueChanged<MediaTrack>? onToggleLike;
  final Set<String> likedIds;

  @override
  ConsumerState<AppleXLibraryView> createState() => _AppleXLibraryViewState();
}

class _AppleXLibraryViewState extends ConsumerState<AppleXLibraryView> {
  LibraryTab? _openedSection;
  int _handledOpenSeq = 0;

  @override
  void initState() {
    super.initState();
    final pending = ref.read(libraryOpenRequestProvider);
    if (pending != null) {
      _handledOpenSeq = pending.seq;
      _openedSection = pending.tab;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        if (ref.read(libraryOpenRequestProvider)?.seq == pending.seq) {
          ref.read(libraryOpenRequestProvider.notifier).state = null;
        }
      });
    }
  }

  List<MediaTrack> _tracksFor(LibraryTab tab) => switch (tab) {
        LibraryTab.liked => widget.likedSongs,
        LibraryTab.downloads => widget.downloadedTracks,
        LibraryTab.device => widget.deviceFiles,
        LibraryTab.ytmusic => widget.savedYtm,
        LibraryTab.soundcloud => widget.savedSoundCloud,
        LibraryTab.radio => widget.savedRadio,
        LibraryTab.playlists => const <MediaTrack>[],
      };

  void _openSection(LibraryTab tab) {
    HapticFeedback.selectionClick();
    setState(() => _openedSection = tab);
    widget.onSelectTab(tab);
  }

  void _closeSection() {
    if (_openedSection == null) return;
    HapticFeedback.selectionClick();
    setState(() => _openedSection = null);
  }

  void _openMoreMenu(BuildContext context) {
    HapticFeedback.selectionClick();
    showSkiftFloatingMoreModal<void>(
      context,
      barrierLabel: 'Library options',
      builder: (sheetCtx) => SkiftFloatingMoreModal(
        maxWidth: 280,
        children: [
          if (widget.onCreatePlaylist != null)
            SkiftFloatingMoreItem(
              icon: Icons.playlist_add_rounded,
              label: 'New Playlist',
              onTap: () {
                Navigator.of(sheetCtx).pop();
                widget.onCreatePlaylist!();
              },
            ),
          SkiftFloatingMoreItem(
            icon: Icons.create_new_folder_outlined,
            label: 'Add Music Folder',
            onTap: () {
              Navigator.of(sheetCtx).pop();
              _openSection(LibraryTab.device);
              widget.onOpenLocalImport();
            },
          ),
          SkiftFloatingMoreItem(
            icon: Icons.auto_awesome_outlined,
            label: 'Smart Playlists',
            onTap: () {
              Navigator.of(sheetCtx).pop();
              SmartPlaylistsPage.show(context);
            },
          ),
          SkiftFloatingMoreItem(
            icon: Icons.bar_chart_rounded,
            label: 'Listening Stats',
            onTap: () {
              Navigator.of(sheetCtx).pop();
              ListeningStatsPage.open(context);
            },
          ),
          SkiftFloatingMoreItem(
            icon: Icons.menu_book_rounded,
            label: 'Listening Journal',
            onTap: () {
              Navigator.of(sheetCtx).pop();
              ListeningJournalPage.show(context);
            },
          ),
          const SkiftFloatingMoreDivider(),
          SkiftFloatingMoreItem(
            icon: Icons.high_quality_outlined,
            label: 'Hi-Res Library Tools',
            onTap: () {
              Navigator.of(sheetCtx).pop();
              widget.onOpenTools();
            },
          ),
          if (widget.onOpenWifiTransfer != null)
            SkiftFloatingMoreItem(
              icon: Icons.wifi_tethering_rounded,
              label: 'Wi-Fi Transfer',
              onTap: () {
                Navigator.of(sheetCtx).pop();
                widget.onOpenWifiTransfer!();
              },
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final pendingReq = ref.watch(libraryOpenRequestProvider);
    if (pendingReq != null && pendingReq.seq != _handledOpenSeq) {
      _handledOpenSeq = pendingReq.seq;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        setState(() => _openedSection = pendingReq.tab);
        ref.read(libraryOpenRequestProvider.notifier).state = null;
      });
    }

    final dark = Theme.of(context).brightness == Brightness.dark;
    final bg = dark ? const Color(0xFF000000) : const Color(0xFFF7F7F9);

    if (_openedSection != null) {
      return PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) _closeSection();
        },
        child: ColoredBox(
          color: bg,
          child: _buildSectionDetail(context, _openedSection!),
        ),
      );
    }

    return ColoredBox(
      key: const Key('apple_x_library_view'),
      color: bg,
      child: _buildLibraryRoot(context, dark),
    );
  }

  Widget _buildLibraryRoot(BuildContext context, bool dark) {
    final topInset = MediaQuery.paddingOf(context).top;
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    final ink = dark ? Colors.white : const Color(0xFF0E1217);
    final muted = dark ? Colors.white.withAlpha(142) : const Color(0xFF606874);
    final dividerColor =
        dark ? Colors.white.withAlpha(28) : Colors.black.withAlpha(18);

    final rows = <(LibraryTab, IconData, String, int)>[
      (
        LibraryTab.playlists,
        Icons.queue_music_rounded,
        'Playlists',
        widget.playlists.length,
      ),
      (
        LibraryTab.liked,
        CupertinoIcons.heart,
        'Liked Songs',
        widget.likedSongs.length,
      ),
      (
        LibraryTab.downloads,
        CupertinoIcons.arrow_down_circle,
        'Downloads',
        widget.downloadedTracks.length,
      ),
      (
        LibraryTab.device,
        CupertinoIcons.folder,
        'Device Files',
        widget.deviceFiles.length,
      ),
      (
        LibraryTab.ytmusic,
        CupertinoIcons.play_circle,
        'YouTube Music',
        widget.savedYtm.length,
      ),
      (
        LibraryTab.soundcloud,
        CupertinoIcons.cloud,
        'SoundCloud',
        widget.savedSoundCloud.length,
      ),
      (
        LibraryTab.radio,
        CupertinoIcons.dot_radiowaves_left_right,
        'Saved Radio',
        widget.savedRadio.length,
      ),
    ];

    // Recently Added grid items (playlists + recent library tracks)
    final recentGridTracks = widget.combinedTracks.take(12).toList();

    return CustomScrollView(
      key: const Key('apple_x_library_scroll'),
      physics: SkiftScrollPhysics.vertical,
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.fromLTRB(18, topInset + 12, 16, 10),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'Library',
                    key: const Key('apple_x_library_title'),
                    style: TextStyle(
                      fontSize: 33,
                      height: 1.05,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.9,
                      color: ink,
                    ),
                  ),
                ),
                if (widget.onCreatePlaylist != null) ...[
                  Semantics(
                    button: true,
                    label: 'New Playlist',
                    child: GestureDetector(
                      key: const Key('apple_x_library_new_playlist_btn'),
                      behavior: HitTestBehavior.opaque,
                      onTap: widget.onCreatePlaylist,
                      child: AppleXGlassCapsule(
                        borderRadius: BorderRadius.circular(999),
                        dark: dark,
                        child: SizedBox(
                          width: 40,
                          height: 40,
                          child: Center(
                            child: Icon(
                              Icons.playlist_add_rounded,
                              size: 21,
                              color: ink,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                ],
                Semantics(
                  button: true,
                  label: 'Library options',
                  child: GestureDetector(
                    key: const Key('apple_x_library_more_btn'),
                    behavior: HitTestBehavior.opaque,
                    onTap: () => _openMoreMenu(context),
                    child: AppleXGlassCapsule(
                      borderRadius: BorderRadius.circular(999),
                      dark: dark,
                      child: SizedBox(
                        width: 40,
                        height: 40,
                        child: Center(
                          child: Icon(
                            Icons.more_vert_rounded,
                            size: 20.5,
                            color: ink,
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
        // Apple Music-style clean icon + label list rows
        SliverList(
          delegate: SliverChildBuilderDelegate(
            (context, index) {
              final (tab, icon, label, count) = rows[index];
              return Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Material(
                    type: MaterialType.transparency,
                    child: InkWell(
                      key: Key('apple_x_lib_row_${tab.name}'),
                      onTap: () => _openSection(tab),
                      splashColor: ink.withAlpha(18),
                      highlightColor: ink.withAlpha(12),
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(18, 13, 18, 13),
                        child: Row(
                          children: [
                            SizedBox(
                              width: 30,
                              child: Icon(
                                icon,
                                size: 22.5,
                                color: ink,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                label,
                                style: TextStyle(
                                  fontSize: 17.5,
                                  fontWeight: FontWeight.w400,
                                  letterSpacing: -0.2,
                                  color: ink,
                                ),
                              ),
                            ),
                            if (count > 0)
                              Text(
                                '$count',
                                style: TextStyle(
                                  fontSize: 14,
                                  color: muted,
                                ),
                              ),
                            const SizedBox(width: 4),
                            Icon(
                              CupertinoIcons.chevron_right,
                              size: 15,
                              color: muted.withAlpha(140),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  Divider(
                    height: 1,
                    thickness: 0.55,
                    indent: 60,
                    color: dividerColor,
                  ),
                ],
              );
            },
            childCount: rows.length,
          ),
        ),
        if (widget.playlists.isNotEmpty || recentGridTracks.isNotEmpty) ...[
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 26, 18, 14),
              child: Text(
                'Recently Added',
                key: const Key('apple_x_library_recently_added'),
                style: TextStyle(
                  fontSize: 21,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.35,
                  color: ink,
                ),
              ),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 18),
            sliver: SliverGrid(
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                crossAxisSpacing: 14,
                mainAxisSpacing: 18,
                childAspectRatio: 0.77,
              ),
              delegate: SliverChildBuilderDelegate(
                (context, index) {
                  if (index < widget.playlists.length && index < 4) {
                    final pl = widget.playlists[index];
                    return _AppleXLibrarySquareCard(
                      title: pl.title,
                      subtitle: pl.subtitle,
                      dark: dark,
                      artwork: LayoutBuilder(
                        builder: (_, c) => PlaylistMosaicCover(
                          tracks: pl.tracks,
                          size: c.maxWidth,
                          radius: 10,
                          accent: pl.accent,
                        ),
                      ),
                      onTap: pl.onTap,
                    );
                  }
                  final tIdx = index -
                      (widget.playlists.length < 4
                          ? widget.playlists.length
                          : 4);
                  final track = recentGridTracks[tIdx];
                  return _AppleXLibrarySquareCard(
                    title: context.musicTitle(track.title),
                    subtitle: context.musicArtist(track.artist),
                    dark: dark,
                    artwork: LayoutBuilder(
                      builder: (_, c) => TrackArtwork(
                        imageUrl: track.artworkUrl,
                        localPath: track.localCoverPath,
                        seed: track.accentSeed,
                        size: c.maxWidth,
                        radius: 10,
                      ),
                    ),
                    onTap: () => widget.onPlayTrack(track, recentGridTracks),
                    onLongPress: () =>
                        widget.onOpenTrackOptions(track, recentGridTracks),
                  );
                },
                childCount: (widget.playlists.length < 4
                        ? widget.playlists.length
                        : 4) +
                    recentGridTracks.length,
              ),
            ),
          ),
        ],
        SliverToBoxAdapter(
          child: SizedBox(height: 176 + bottomInset),
        ),
      ],
    );
  }

  Widget _emptySection(LibraryTab section) {
    final local =
        section == LibraryTab.device ? ref.watch(localLibraryProvider) : null;
    final linked = local?.folderPaths.isNotEmpty == true;
    final offline = ref.watch(appSettingsProvider.select((s) => s.offlineMode));
    void search() => YtmSearchScreen.open(context);
    final (String message, String label, IconData icon, VoidCallback? action) =
        switch (section) {
      LibraryTab.liked => (
          'Tap the heart on a song to keep it here.',
          'Find Songs',
          CupertinoIcons.search,
          search,
        ),
      LibraryTab.downloads => (
          offline
              ? 'Transfer music from another device or go online to download songs.'
              : 'Download a song from its menu to listen without an internet connection.',
          'Find Music',
          CupertinoIcons.search,
          offline ? null : search,
        ),
      LibraryTab.device => (
          local?.isScanning == true
              ? 'Looking for music in your folders…'
              : local?.errorMessage ??
                  (linked
                      ? 'No music found. Rescan your folders or add another one.'
                      : 'Choose a folder to play music stored on this device. Skift also checks its subfolders.'),
          'Add Music Folder',
          Icons.create_new_folder_outlined,
          widget.onOpenLocalImport,
        ),
      LibraryTab.radio => (
          'Save a station in Radio to tune in again from here.',
          'Open Radio',
          CupertinoIcons.dot_radiowaves_left_right,
          () => ref.read(activeTabProvider.notifier).state = 2,
        ),
      LibraryTab.ytmusic || LibraryTab.soundcloud => (
          offline
              ? 'Go online to find and like music on ${section.title}.'
              : 'Songs you like on ${section.title} will appear here.',
          'Search ${section.title}',
          CupertinoIcons.search,
          offline
              ? null
              : () => YtmSearchScreen.open(
                    context,
                    initialSource: section == LibraryTab.ytmusic
                        ? SongSource.youtube
                        : SongSource.soundCloud,
                  ),
        ),
      LibraryTab.playlists => (
          'Create a playlist to bring your favorite songs together.',
          'New Playlist',
          Icons.add_rounded,
          widget.onCreatePlaylist,
        ),
    };

    return AppleXEmptyCollection(
      glyph: section.glyph,
      title: section.title,
      message: message,
      actionLabel: label,
      actionIcon: icon,
      onAction: action,
      busy: local?.isScanning ?? false,
      secondaryLabel: linked ? 'Rescan Folders' : 'Transfer via Wi-Fi',
      onSecondary: linked
          ? ref.read(localLibraryProvider.notifier).rescanAllFolders
          : section == LibraryTab.downloads
              ? widget.onOpenWifiTransfer
              : null,
    );
  }

  Widget _buildSectionDetail(BuildContext context, LibraryTab section) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final topInset = MediaQuery.paddingOf(context).top;
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    final ink = dark ? Colors.white : const Color(0xFF0E1217);

    final tracks = _tracksFor(section);
    final isDevice = section == LibraryTab.device;
    final empty = section == LibraryTab.playlists
        ? widget.playlists.isEmpty
        : tracks.isEmpty;
    final actions = <Widget>[
      if (isDevice) ...[
        if (widget.onManageFolders != null)
          CollectionAction(
            label: 'Manage music folders',
            icon: Icons.folder_special_outlined,
            onPressed: widget.onManageFolders,
          ),
        if (!empty)
          CollectionAction(
            key: const Key('local_add_folder_icon_button'),
            label: 'Add Music Folder',
            icon: Icons.create_new_folder_outlined,
            busy: ref.watch(localLibraryProvider.select((s) => s.isScanning)),
            onPressed: widget.onOpenLocalImport,
          ),
      ],
    ];

    if (empty) {
      return CollectionFrame(
        backKey: const Key('apple_x_library_section_back'),
        onBack: _closeSection,
        glyph: section.glyph,
        actions: actions,
        child: CustomScrollView(
          physics: SkiftScrollPhysics.vertical,
          slivers: [_emptySection(section)],
        ),
      );
    }

    if (section == LibraryTab.playlists) {
      return Stack(
        fit: StackFit.expand,
        children: [
          CustomScrollView(
            physics: SkiftScrollPhysics.vertical,
            slivers: [
              SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.fromLTRB(18, topInset + 58, 18, 16),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Playlists',
                          style: TextStyle(
                            fontSize: 31,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.8,
                            color: ink,
                          ),
                        ),
                      ),
                      if (widget.onCreatePlaylist != null)
                        TextButton.icon(
                          onPressed: widget.onCreatePlaylist,
                          icon: Icon(
                            Icons.add_rounded,
                            color: appleXAccent(context),
                            size: 20,
                          ),
                          label: Text(
                            'New',
                            style: TextStyle(
                              color: appleXAccent(context),
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.symmetric(horizontal: 18),
                sliver: SliverGrid(
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 2,
                    crossAxisSpacing: 14,
                    mainAxisSpacing: 18,
                    childAspectRatio: 0.77,
                  ),
                  delegate: SliverChildBuilderDelegate(
                    (context, idx) {
                      final pl = widget.playlists[idx];
                      return _AppleXLibrarySquareCard(
                        title: pl.title,
                        subtitle: pl.subtitle,
                        dark: dark,
                        artwork: LayoutBuilder(
                          builder: (_, c) => PlaylistMosaicCover(
                            tracks: pl.tracks,
                            size: c.maxWidth,
                            radius: 10,
                            accent: pl.accent,
                          ),
                        ),
                        onTap: pl.onTap,
                      );
                    },
                    childCount: widget.playlists.length,
                  ),
                ),
              ),
              SliverToBoxAdapter(child: SizedBox(height: 176 + bottomInset)),
            ],
          ),
          Positioned(
            top: topInset + 8,
            left: 10,
            child: CollectionAction(
              key: const Key('apple_x_library_section_back'),
              label: 'Back to Library',
              icon: Icons.arrow_back_rounded,
              onPressed: _closeSection,
            ),
          ),
        ],
      );
    }

    final cover = collectionCover(
      tracks,
      current: watchCollectionPlayback(ref).track,
    );
    final reduceMotion =
        ref.watch(appSettingsProvider.select((s) => s.reduceMotion));
    final mixedArtists =
        appleXHasMixedArtists(tracks, headerArtist: section.title);

    return CollectionFrame(
      backKey: const Key('apple_x_library_section_back'),
      onBack: _closeSection,
      glyph: section.glyph,
      coverTrack: cover,
      actions: actions,
      child: CustomScrollView(
        physics: SkiftScrollPhysics.vertical,
        slivers: [
          SliverToBoxAdapter(
            child: LibraryCollectionHeader(
              section: section,
              cover: cover,
              reduceMotion: reduceMotion,
              tracks: tracks,
              visible: tracks,
              onPlay: () => widget.onPlayTrack(tracks.first, tracks),
              onShuffle: () => widget.onShuffleTracks(tracks),
            ),
          ),
          SliverPadding(
            padding: EdgeInsets.only(bottom: 176 + bottomInset),
            sliver: SliverList.builder(
              itemCount: tracks.length,
              itemBuilder: (context, idx) {
                final track = tracks[idx];
                return AppleXTrackRow(
                  track: track,
                  index: idx,
                  isActive: widget.currentTrackId == track.id,
                  isPlaying: widget.isPlaying,
                  showIndicatorDot: widget.likedIds.contains(track.id),
                  showArtistSubtitle: mixedArtists,
                  showTopDivider: idx == 0,
                  onTap: () => widget.onPlayTrack(track, tracks),
                  onMore: () => widget.onOpenTrackOptions(track, tracks),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _AppleXLibrarySquareCard extends StatelessWidget {
  const _AppleXLibrarySquareCard({
    required this.title,
    required this.subtitle,
    required this.dark,
    required this.artwork,
    required this.onTap,
    this.onLongPress,
  });

  final String title;
  final String subtitle;
  final bool dark;
  final Widget artwork;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final ink = dark ? Colors.white : const Color(0xFF0E1217);
    final muted = dark ? Colors.white.withAlpha(146) : const Color(0xFF606874);

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      onLongPress: onLongPress,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AspectRatio(
            aspectRatio: 1.0,
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: Colors.white.withAlpha(dark ? 22 : 16),
                  width: 0.5,
                ),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: artwork,
              ),
            ),
          ),
          const SizedBox(height: 7),
          Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w500,
              height: 1.15,
              color: ink,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            subtitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 12.5,
              height: 1.15,
              color: muted,
            ),
          ),
        ],
      ),
    );
  }
}
