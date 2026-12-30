import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/models/music_style.dart';
import '../../../core/models/media_track.dart';
import '../../../core/providers/skift_providers.dart';
import '../../discovery/smart_playlists_page.dart';
import '../../stats/listening_journal_page.dart';
import '../../../core/theme/skift_scroll_behavior.dart';
import '../../../shared/widgets/minx_m3e_kit.dart';
import '../../../shared/widgets/track_artwork.dart';
import '../../search/song_catalog.dart';
import '../../search/ytm_search_screen.dart';
import '../../player/widgets/playback_sessions_sheet.dart';
import 'library_motion.dart';
import 'library_collection.dart';
import 'collection_hero.dart';
import 'library_artwork.dart';

/// Lightweight playlist descriptor passed from [ExploreScreen] into
/// [MinxLibraryView] so both UIs share the exact same live playlists & counts.
class MinxLibraryPlaylistItem {
  const MinxLibraryPlaylistItem({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.accent,
    required this.tracks,
    required this.onTap,
  });

  final String id;
  final String title;
  final String subtitle;
  final IconData icon;
  final Color accent;
  final List<MediaTrack> tracks;
  final VoidCallback onTap;
}

/// Reimagined MinX-M3E **Library** experience:
/// - Clean inset grouped Library hub with calm pastel-tonal icons, 2-up source
///   cards, a Recently Added artwork rail, and a Playlists preview.
/// - Tapping any category (Liked Songs, Downloads, On Device, Playlists, Saved
///   Radio, YT Music, SoundCloud) drills smoothly into its own standalone
///   section with dedicated header, Play/Shuffle hero card, inline search, and
///   back navigation (including Android system back via [PopScope]).
/// - Staggered entrance and tactile spring press micro-animations that smoothly
///   disable when `Reduce Motion & Blur` is enabled.
class MinxLibraryView extends ConsumerStatefulWidget {
  const MinxLibraryView({
    required this.activeTab,
    this.combinedTracks,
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
    required this.onOpenTools,
    this.onOpenWifiTransfer,
    this.onCreatePlaylist,
    this.onToggleLike,
    this.likedIds = const {},
    super.key,
  });

  final LibraryTab activeTab;
  final List<MediaTrack>? combinedTracks;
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
  final VoidCallback onOpenTools;
  final VoidCallback? onOpenWifiTransfer;
  final VoidCallback? onCreatePlaylist;
  final ValueChanged<MediaTrack>? onToggleLike;
  final Set<String> likedIds;

  @override
  ConsumerState<MinxLibraryView> createState() => _MinxLibraryViewState();
}

enum _MinxLibrarySort {
  recent('Recent'),
  titleAz('A–Z'),
  artistAz('Artist');

  const _MinxLibrarySort(this.label);
  final String label;

  _MinxLibrarySort get next =>
      _MinxLibrarySort.values[(index + 1) % _MinxLibrarySort.values.length];
}

class _MinxLibraryViewState extends ConsumerState<MinxLibraryView> {
  LibraryTab? _openedSection;
  int _handledOpenSeq = 0;
  String _hubQuery = '';
  String _sectionQuery = '';
  _MinxLibrarySort _sectionSort = _MinxLibrarySort.recent;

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

  @override
  void didUpdateWidget(covariant MinxLibraryView oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Support external shortcuts (e.g. Home -> Liked Songs, Settings -> Local)
    if (oldWidget.activeTab != widget.activeTab &&
        _openedSection != widget.activeTab) {
      _sectionQuery = '';
      _openedSection = widget.activeTab;
    }
  }

  void _openSection(LibraryTab tab) {
    setState(() {
      _sectionQuery = '';
      _sectionSort = _MinxLibrarySort.recent;
      _openedSection = tab;
    });
    widget.onSelectTab(tab);
  }

  void _closeSection() {
    if (_openedSection == null) return;
    setState(() {
      _sectionQuery = '';
      _openedSection = null;
    });
  }

  List<MediaTrack> _allUniqueTracks() {
    final seen = <String>{};
    final result = <MediaTrack>[];
    for (final list in [
      widget.downloadedTracks,
      widget.likedSongs,
      widget.deviceFiles,
      widget.savedYtm,
      widget.savedSoundCloud,
      widget.savedRadio,
    ]) {
      for (final t in list) {
        if (seen.add(t.id)) {
          result.add(t);
        }
      }
    }
    return result;
  }

  List<MediaTrack> _sortTracks(List<MediaTrack> tracks) {
    if (_sectionSort == _MinxLibrarySort.recent) return tracks;
    final copy = List<MediaTrack>.from(tracks);
    if (_sectionSort == _MinxLibrarySort.titleAz) {
      copy.sort(
        (a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()),
      );
    } else {
      copy.sort((a, b) {
        final cmp = a.artist.toLowerCase().compareTo(b.artist.toLowerCase());
        return cmp != 0
            ? cmp
            : a.title.toLowerCase().compareTo(b.title.toLowerCase());
      });
    }
    return copy;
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

  List<MediaTrack> _buildRecentlyAdded() {
    final seen = <String>{};
    final result = <MediaTrack>[];
    for (final list in [
      widget.downloadedTracks,
      widget.likedSongs,
      widget.deviceFiles,
      widget.savedYtm,
      widget.savedSoundCloud,
    ]) {
      for (final t in list) {
        if (seen.add(t.id)) {
          result.add(t);
          if (result.length >= 12) return result;
        }
      }
    }
    return result;
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<({int seq, LibraryTab tab})?>(
      libraryOpenRequestProvider,
      (previous, next) {
        if (next == null || next.seq == _handledOpenSeq) return;
        _handledOpenSeq = next.seq;
        setState(() {
          _sectionQuery = '';
          _sectionSort = _MinxLibrarySort.recent;
          _openedSection = next.tab;
        });
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          if (ref.read(libraryOpenRequestProvider)?.seq == next.seq) {
            ref.read(libraryOpenRequestProvider.notifier).state = null;
          }
        });
      },
    );
    final reduceMotion = ref.watch(
      appSettingsProvider.select((s) => s.reduceMotion),
    );
    final section = _openedSection;

    return PopScope(
      canPop: section == null,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _openedSection != null) {
          _closeSection();
        }
      },
      child: ColoredBox(
        color: MinxPalette.canvas(context),
        child: LibraryStage(
          hub: SafeArea(
            left: false,
            right: false,
            bottom: false,
            child: _buildRootHub(context, reduceMotion),
          ),
          section: section,
          reduceMotion: reduceMotion || MediaQuery.disableAnimationsOf(context),
          detail: section == null
              ? null
              : _buildStandaloneSection(context, section, reduceMotion),
        ),
      ),
    );
  }

  Widget _buildRootHub(BuildContext context, bool reduceMotion) {
    final bottomInset = MinxPalette.bottomScrollClearance(context);
    final expressive = MinxPalette.isExpressive(context);
    final allUnique = widget.combinedTracks ?? _allUniqueTracks();
    final recentAdded = _buildRecentlyAdded();
    final totalCount = allUnique.length;
    final hq = _hubQuery.trim().toLowerCase();
    final searchTracks = hq.isEmpty
        ? const <MediaTrack>[]
        : allUnique
            .where(
              (t) =>
                  t.title.toLowerCase().contains(hq) ||
                  t.artist.toLowerCase().contains(hq) ||
                  t.album.toLowerCase().contains(hq),
            )
            .toList(growable: false);
    final searchPlaylists = hq.isEmpty
        ? const <MinxLibraryPlaylistItem>[]
        : widget.playlists
            .where(
              (p) =>
                  p.title.toLowerCase().contains(hq) ||
                  p.subtitle.toLowerCase().contains(hq),
            )
            .toList(growable: false);

    final searchRadius = BorderRadius.circular(expressive ? 999 : 14);

    return Column(
      key: const Key('minx_lib_root'),
      children: [
        // 1. Large Library header + clean icon actions
        MinxGlassHeader(
          key: const Key('minx_library_header'),
          title: 'Library',
          actions: [
            MinxGlassIconButton(
              key: const Key('minx_library_import_btn'),
              icon: MinxPalette.useExpressiveIcons(context)
                  ? Icons.create_new_folder_rounded
                  : Icons.add_rounded,
              tooltip: 'Add Folder',
              onTap: widget.onOpenLocalImport,
            ),
            MinxGlassIconButton(
              key: const Key('minx_library_search_btn'),
              icon: Icons.search_rounded,
              tooltip: 'Global Search',
              transparent: true,
              iconSize: 22,
              onTap: () => YtmSearchScreen.open(context),
            ),
          ],
        ),

        // 2. Scrollable Library Hub
        Expanded(
          child: CustomScrollView(
            primary: false,
            physics: SkiftScrollPhysics.vertical,
            slivers: [
              // Instant Cross-Library Filter Bar (surpasses Apple Music's buried search)
              if (totalCount > 0 || widget.playlists.isNotEmpty)
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(18, 4, 18, 10),
                  sliver: SliverToBoxAdapter(
                    child: _MinxSectionSearchBar(
                      key: const Key('minx_lib_hub_search'),
                      hintText: 'Find songs, artists, playlists…',
                      borderRadius: searchRadius,
                      onChanged: (v) => setState(() => _hubQuery = v),
                    ),
                  ),
                ),

              // Unified instant cross-library search results when filtering
              if (hq.isNotEmpty) ...[
                if (searchPlaylists.isNotEmpty)
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(18, 2, 18, 12),
                    sliver: SliverToBoxAdapter(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const MinxSectionHeader(
                            title: 'Matching Playlists',
                            uppercase: true,
                            padding: EdgeInsets.fromLTRB(4, 2, 4, 8),
                          ),
                          MinxGroupedCard(
                            dividerIndent: 62,
                            children: [
                              for (final pl in searchPlaylists)
                                MinxGroupedRow(
                                  iconColor: pl.accent,
                                  title: pl.title,
                                  subtitle: pl.subtitle,
                                  badgeText: '${pl.tracks.length}',
                                  onTap: pl.onTap,
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                if (searchTracks.isNotEmpty)
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(18, 2, 18, 12),
                    sliver: SliverToBoxAdapter(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          MinxSectionHeader(
                            title: 'Matching Tracks',
                            subtitle: '${searchTracks.length} found',
                            uppercase: true,
                            padding: const EdgeInsets.fromLTRB(4, 2, 4, 8),
                          ),
                          MinxGroupedCard(
                            dividerIndent: 72,
                            children: [
                              for (final t in searchTracks.take(40))
                                MinxMediaRow(
                                  track: t,
                                  isActive: widget.currentTrackId == t.id,
                                  isPlaying: widget.currentTrackId == t.id &&
                                      widget.isPlaying,
                                  onTap: () =>
                                      widget.onPlayTrack(t, searchTracks),
                                  onMore: () => widget.onOpenTrackOptions(
                                    t,
                                    searchTracks,
                                  ),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  )
                else if (searchPlaylists.isEmpty)
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(18, 8, 18, 12),
                    sliver: SliverToBoxAdapter(
                      child: _MinxSectionEmptyState(
                        icon: Icons.search_off_rounded,
                        accent: MinxPalette.secondaryLabel(context),
                        title: 'Nothing matches "$_hubQuery"',
                        subtitle:
                            'Try another track title, artist, or playlist name.',
                      ),
                    ),
                  ),
              ] else ...[
                if (allUnique.isNotEmpty)
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 18),
                      child: LibraryPlaybackActions(
                        minx: true,
                        onPlay: () {
                          HapticFeedback.mediumImpact();
                          widget.onPlayTrack(recentAdded.first, recentAdded);
                        },
                        onShuffle: () => widget.onShuffleTracks(allUnique),
                      ),
                    ),
                  ),
                SliverToBoxAdapter(
                  child: LibraryMenu(
                    minx: true,
                    counts: {
                      LibraryTab.liked: widget.likedSongs.length,
                      LibraryTab.downloads: widget.downloadedTracks.length,
                      LibraryTab.device: widget.deviceFiles.length,
                      LibraryTab.playlists: widget.playlists.length,
                      LibraryTab.radio: widget.savedRadio.length,
                      LibraryTab.ytmusic: widget.savedYtm.length,
                      LibraryTab.soundcloud: widget.savedSoundCloud.length,
                    },
                    onOpen: _openSection,
                    onSmart: () => SmartPlaylistsPage.show(context),
                    onJournal: () => ListeningJournalPage.show(context),
                    onSessions: () => PlaybackSessionsSheet.show(context),
                  ),
                ),
                // Recently Added horizontal artwork rail
                if (recentAdded.isNotEmpty)
                  SliverToBoxAdapter(
                    child: _MinxStaggerEntrance(
                      index: 2,
                      reduceMotion: reduceMotion,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          MinxSectionHeader(
                            title: 'Recently Added',
                            subtitle: '${recentAdded.length} in your library',
                            actionLabel: 'Shuffle',
                            onAction: () => widget.onShuffleTracks(recentAdded),
                            padding: const EdgeInsets.fromLTRB(20, 22, 20, 10),
                          ),
                          SizedBox(
                            height: 196,
                            child: ListView.separated(
                              primary: false,
                              scrollDirection: Axis.horizontal,
                              physics: SkiftScrollPhysics.horizontal,
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 20),
                              itemCount: recentAdded.length,
                              separatorBuilder: (_, __) =>
                                  const SizedBox(width: 12),
                              itemBuilder: (context, idx) {
                                final t = recentAdded[idx];
                                final spec = minxTrackBadgeSpec(t, context);
                                return _MinxSpringTap(
                                  reduceMotion: reduceMotion,
                                  onTap: () =>
                                      widget.onPlayTrack(t, recentAdded),
                                  child: MinxMediaCard(
                                    title: context.musicTitle(t.title),
                                    subtitle: context.musicArtist(t.artist),
                                    badgeText: spec.label,
                                    badgeIcon: spec.icon,
                                    badgeAccent: spec.accent,
                                    isActive: widget.currentTrackId == t.id,
                                    isPlaying: widget.currentTrackId == t.id &&
                                        widget.isPlaying,
                                    artwork: TrackArtwork(
                                      imageUrl: t.effectiveArtwork,
                                      localPath: t.localCoverPath,
                                      seed: t.accentSeed,
                                      size: 148,
                                      radius: 0,
                                      isLive: t.isLive,
                                      fallbackVideoId: t.videoId ?? '',
                                    ),
                                    onTap: () =>
                                        widget.onPlayTrack(t, recentAdded),
                                    onLongPress: () =>
                                        widget.onOpenTrackOptions(
                                      t,
                                      recentAdded,
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],

              SliverToBoxAdapter(child: SizedBox(height: bottomInset)),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildStandaloneSection(
    BuildContext context,
    LibraryTab section,
    bool reduceMotion,
  ) {
    final bottomInset = MinxPalette.bottomScrollClearance(context);
    final expressive = MinxPalette.isExpressive(context);
    final allTracks = _tracksFor(section);
    final q = _sectionQuery.trim().toLowerCase();
    final filteredTracks = _sortTracks(
      q.isEmpty
          ? allTracks
          : allTracks
              .where(
                (t) =>
                    t.title.toLowerCase().contains(q) ||
                    t.artist.toLowerCase().contains(q) ||
                    t.album.toLowerCase().contains(q),
              )
              .toList(growable: false),
    );
    final filteredPlaylists = q.isEmpty
        ? widget.playlists
        : widget.playlists
            .where(
              (p) =>
                  p.title.toLowerCase().contains(q) ||
                  p.subtitle.toLowerCase().contains(q),
            )
            .toList(growable: false);

    final barRadius = BorderRadius.circular(expressive ? 999 : 14);

    return CollectionFrame(
      key: ValueKey<String>('minx_lib_sec_${section.name}'),
      toolbarKey: Key('minx_library_section_${section.name}'),
      backKey: const Key('minx_lib_section_back_btn'),
      onBack: _closeSection,
      glyph: section.glyph,
      plainBackground: section == LibraryTab.playlists,
      coverTrack: section == LibraryTab.playlists
          ? null
          : allTracks
              .where((t) => t.effectiveArtwork.trim().isNotEmpty)
              .firstOrNull,
      actions: [
        if (isStreamingSection(section) &&
            !ref.watch(
              appSettingsProvider.select((v) => v.offlineMode),
            ))
          SourceSearchButton(section),
        if (section == LibraryTab.playlists && widget.onCreatePlaylist != null)
          CollectionAction(
            icon: Icons.add_rounded,
            label: 'Create playlist',
            onPressed: widget.onCreatePlaylist!,
          ),
        if (section == LibraryTab.device) ...[
          CollectionAction(
            key: const Key('minx_lib_section_import_btn'),
            icon: Icons.create_new_folder_rounded,
            label: 'Add Folder',
            onPressed: widget.onOpenLocalImport,
          ),
          const SizedBox(width: 8),
          CollectionAction(
            key: const Key('minx_lib_section_tools_btn'),
            icon: Icons.handyman_rounded,
            label: 'Hi-Res Tools',
            onPressed: widget.onOpenTools,
          ),
        ] else if (section == LibraryTab.downloads &&
            widget.onOpenWifiTransfer != null) ...[
          LibraryTransferButton(
            key: const Key('minx_lib_downloads_wifi_header_btn'),
            onTap: widget.onOpenWifiTransfer!,
          ),
        ],
      ],
      child: CustomScrollView(
        primary: false,
        physics: SkiftScrollPhysics.vertical,
        slivers: [
          SliverToBoxAdapter(
            child: LibraryCollectionHeader(
              reduceMotion: reduceMotion,
              section: section,
              playlistCount: filteredPlaylists.length,
              minx: true,
              tracks: section == LibraryTab.playlists
                  ? (widget.combinedTracks ?? _allUniqueTracks())
                  : allTracks,
              visible: filteredTracks,
              onPlay: () => widget.onPlayTrack(
                filteredTracks.first,
                filteredTracks,
              ),
              onShuffle: () => widget.onShuffleTracks(filteredTracks),
            ),
          ),
          // Inline section search bar + 1-tap Sort cycle pill
          if ((section == LibraryTab.playlists &&
                  widget.playlists.isNotEmpty) ||
              (section != LibraryTab.playlists && allTracks.isNotEmpty))
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(18, 0, 18, 12),
              sliver: SliverToBoxAdapter(
                child: _MinxStaggerEntrance(
                  index: 1,
                  reduceMotion: reduceMotion,
                  child: Row(
                    children: [
                      Expanded(
                        child: _MinxSectionSearchBar(
                          key: ValueKey<String>(
                            'minx_lib_search_${section.name}',
                          ),
                          hintText: section.filterHint,
                          borderRadius: barRadius,
                          onChanged: (v) => setState(() => _sectionQuery = v),
                        ),
                      ),
                      if (section != LibraryTab.playlists &&
                          allTracks.length > 1) ...[
                        const SizedBox(width: 8),
                        Semantics(
                          button: true,
                          label: 'Sort by ${_sectionSort.label}',
                          child: GestureDetector(
                            key: const Key('minx_lib_section_sort_btn'),
                            behavior: HitTestBehavior.opaque,
                            onTap: () {
                              HapticFeedback.selectionClick();
                              setState(
                                () => _sectionSort = _sectionSort.next,
                              );
                            },
                            child: Container(
                              height: 44,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 11,
                              ),
                              decoration: BoxDecoration(
                                color: MinxPalette.groupedSurface(context),
                                borderRadius: barRadius,
                                border: Border.all(
                                  color: MinxPalette.glassBorder(context),
                                  width: 0.75,
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.swap_vert_rounded,
                                    size: 16,
                                    color: MinxPalette.secondaryLabel(
                                      context,
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    _sectionSort.label,
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                      color: MinxPalette.label(context),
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
                ),
              ),
            ),

          // Section content: Playlists OR Track List OR Empty State
          if (section == LibraryTab.playlists) ...[
            if (q.isEmpty && widget.onCreatePlaylist != null)
              const SliverToBoxAdapter(child: PlaylistSyncOptions()),
            if (filteredPlaylists.isEmpty)
              SliverToBoxAdapter(
                child: CollectionEmpty(
                  section: section,
                  query: q,
                  onBrowse: widget.onCreatePlaylist,
                ),
              )
            else
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(18, 0, 18, 12),
                sliver: SliverToBoxAdapter(
                  child: CollectionPlaylistGroup(
                    children: [
                      for (final pl in filteredPlaylists)
                        CollectionPlaylistRow(
                          title: pl.title,
                          subtitle: pl.subtitle,
                          tracks: pl.tracks,
                          glyph: playlistGlyph(pl.id),
                          onTap: pl.onTap,
                        ),
                    ],
                  ),
                ),
              ),
          ] else if (filteredTracks.isEmpty)
            SliverToBoxAdapter(
              child: CollectionEmpty(
                section: section,
                query: q,
                onBrowse: isStreamingSection(section)
                    ? (ref.watch(
                        appSettingsProvider.select((v) => v.offlineMode),
                      )
                        ? null
                        : () => YtmSearchScreen.open(
                              context,
                              initialSource: section == LibraryTab.ytmusic
                                  ? SongSource.youtube
                                  : SongSource.soundCloud,
                            ))
                    : section == LibraryTab.device
                        ? widget.onOpenLocalImport
                        : () => ref.read(activeTabProvider.notifier).state =
                            section == LibraryTab.radio ? 2 : 0,
                onSecondaryAction: section == LibraryTab.downloads
                    ? widget.onOpenWifiTransfer
                    : null,
              ),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 18),
              sliver: SliverList.builder(
                itemCount: filteredTracks.length,
                itemBuilder: (context, i) {
                  final track = filteredTracks[i];
                  return CollectionTrackRow(
                    device: section == LibraryTab.device,
                    track: track,
                    current: widget.currentTrackId == track.id,
                    playing: widget.isPlaying,
                    showProvider: section == LibraryTab.liked,
                    badge: switch (section) {
                      LibraryTab.radio => 'LIVE',
                      LibraryTab.device ||
                      LibraryTab.downloads =>
                        minxTrackBadgeLabel(track),
                      _ => '',
                    },
                    liked: widget.likedIds.contains(track.id),
                    onLike: widget.onToggleLike == null
                        ? null
                        : () => widget.onToggleLike!(track),
                    divider: i < filteredTracks.length - 1,
                    onTap: () => widget.onPlayTrack(track, filteredTracks),
                    onMore: () =>
                        widget.onOpenTrackOptions(track, filteredTracks),
                  );
                },
              ),
            ),
          SliverToBoxAdapter(child: SizedBox(height: bottomInset)),
        ],
      ),
    );
  }
}

/// Self-contained inline search bar with its own [TextEditingController]
/// lifecycle so [AnimatedSwitcher] transitions never share or prematurely
/// dispose a controller across outgoing and incoming views.
class _MinxSectionSearchBar extends StatefulWidget {
  const _MinxSectionSearchBar({
    required this.hintText,
    required this.borderRadius,
    required this.onChanged,
    super.key,
  });

  final String hintText;
  final BorderRadius borderRadius;
  final ValueChanged<String> onChanged;

  @override
  State<_MinxSectionSearchBar> createState() => _MinxSectionSearchBarState();
}

class _MinxSectionSearchBarState extends State<_MinxSectionSearchBar> {
  final TextEditingController _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 42,
      padding: const EdgeInsets.symmetric(horizontal: 13),
      decoration: BoxDecoration(
        color: MinxPalette.groupedSurface(context),
        borderRadius: widget.borderRadius,
        border: Border.all(
          color: MinxPalette.glassBorder(context),
          width: 0.75,
        ),
      ),
      child: Row(
        children: [
          Icon(
            Icons.search_rounded,
            size: 18,
            color: MinxPalette.secondaryLabel(context),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: TextField(
              key: const Key('minx_lib_section_search_input'),
              controller: _controller,
              onChanged: widget.onChanged,
              maxLines: 1,
              textAlignVertical: TextAlignVertical.center,
              style: TextStyle(
                fontSize: 13.5,
                height: 1.25,
                color: MinxPalette.label(context),
              ),
              decoration: InputDecoration(
                isDense: true,
                isCollapsed: true,
                filled: false,
                contentPadding: EdgeInsets.zero,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                hintText: widget.hintText,
                hintStyle: TextStyle(
                  fontSize: 13.5,
                  height: 1.25,
                  color: MinxPalette.tertiaryLabel(context),
                ),
              ),
            ),
          ),
          ValueListenableBuilder<TextEditingValue>(
            valueListenable: _controller,
            builder: (context, value, _) {
              if (value.text.isEmpty) return const SizedBox.shrink();
              return GestureDetector(
                key: const Key('minx_lib_section_search_clear'),
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  _controller.clear();
                  widget.onChanged('');
                },
                child: Padding(
                  padding: const EdgeInsets.all(4),
                  child: Icon(
                    Icons.close_rounded,
                    size: 16,
                    color: MinxPalette.secondaryLabel(context),
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

/// Smooth M3 Emphasized Decelerate staggered entrance micro-animation.
/// Automatically becomes a zero-cost pass-through when [reduceMotion] is true.
class _MinxStaggerEntrance extends StatefulWidget {
  const _MinxStaggerEntrance({
    required this.index,
    required this.reduceMotion,
    required this.child,
  });

  final int index;
  final bool reduceMotion;
  final Widget child;

  @override
  State<_MinxStaggerEntrance> createState() => _MinxStaggerEntranceState();
}

class _MinxStaggerEntranceState extends State<_MinxStaggerEntrance>
    with SingleTickerProviderStateMixin {
  AnimationController? _controller;
  Animation<double>? _fade;
  Animation<Offset>? _slide;

  @override
  void initState() {
    super.initState();
    if (!widget.reduceMotion) {
      final delayMs = (widget.index * 42).clamp(0, 260);
      final totalMs = 260 + delayMs;
      final ctrl = AnimationController(
        vsync: this,
        duration: Duration(milliseconds: totalMs),
      );
      final start = delayMs / totalMs;
      final curve = Interval(
        start,
        1.0,
        curve: MinxMotion.emphasizedDecelerate,
      );
      _controller = ctrl;
      _fade = CurvedAnimation(parent: ctrl, curve: curve);
      _slide = Tween<Offset>(
        begin: const Offset(0, 0.045),
        end: Offset.zero,
      ).animate(CurvedAnimation(parent: ctrl, curve: curve));
      ctrl.forward();
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.reduceMotion || _controller == null) {
      return widget.child;
    }
    return FadeTransition(
      opacity: _fade!,
      child: SlideTransition(
        position: _slide!,
        child: widget.child,
      ),
    );
  }
}

/// Tactile spring scale press micro-interaction that disables cleanly when
/// [reduceMotion] is enabled.
class _MinxSpringTap extends StatefulWidget {
  const _MinxSpringTap({
    required this.reduceMotion,
    required this.child,
    this.onTap,
  });

  final bool reduceMotion;
  final Widget child;
  final VoidCallback? onTap;

  @override
  State<_MinxSpringTap> createState() => _MinxSpringTapState();
}

class _MinxSpringTapState extends State<_MinxSpringTap> {
  bool _pressed = false;

  void _setPressed(bool value) {
    if (widget.reduceMotion || _pressed == value) return;
    setState(() => _pressed = value);
  }

  @override
  Widget build(BuildContext context) {
    if (widget.reduceMotion) return widget.child;
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (_) => _setPressed(true),
      onPointerUp: (_) => _setPressed(false),
      onPointerCancel: (_) => _setPressed(false),
      child: AnimatedScale(
        scale: _pressed ? 0.974 : 1.0,
        duration: _pressed
            ? const Duration(milliseconds: 95)
            : const Duration(milliseconds: 220),
        curve: _pressed ? Curves.easeOutCubic : Curves.easeOutBack,
        child: widget.child,
      ),
    );
  }
}

class _MinxSectionEmptyState extends StatelessWidget {
  const _MinxSectionEmptyState({
    required this.icon,
    required this.accent,
    required this.title,
    required this.subtitle,
  });

  final IconData icon;
  final Color accent;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 30),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 24, color: accent),
          const SizedBox(height: 12),
          Text(
            title,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 15.5,
              fontWeight: FontWeight.w700,
              color: MinxPalette.label(context),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            subtitle,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12.5,
              color: MinxPalette.secondaryLabel(context),
            ),
          ),
        ],
      ),
    );
  }
}
