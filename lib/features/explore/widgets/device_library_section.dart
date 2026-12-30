import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/models/music_style.dart';
import '../../../core/local/local_library_controller.dart';
import '../../../core/local/local_library_models.dart';
import '../../../core/local/local_track_parser.dart';
import '../../../core/models/media_track.dart';
import '../../../core/theme/skift_scroll_behavior.dart';
import '../../../core/theme/skift_theme.dart';
import '../../../shared/widgets/inline_svg_icons.dart';
import '../../../shared/widgets/jigg_icon.dart';
import '../../../shared/widgets/skift_skeleton.dart';
import '../../../shared/widgets/source_badge.dart';
import '../../../shared/widgets/tactile_card.dart';
import '../../../shared/widgets/track_artwork.dart';
import '../../../shared/widgets/tyfs_icons.dart';
import 'device_library_sheets.dart';
import 'library_collection.dart';
import 'library_artwork.dart';

/// UI state snapshot for the upgraded Library → Device Files tab.
class DeviceLibraryViewState {
  const DeviceLibraryViewState({
    this.browseMode = LocalBrowseMode.tracks,
    this.viewLayout = LocalViewLayout.list,
    this.sortOption = LocalSortOption.title,
    this.sortAscending = true,
    this.quickFilter = LocalQuickFilter.all,
    this.formatFilter,
    this.selectedFolderScope,
    this.selectionMode = false,
    this.selectedTrackIds = const {},
  });

  final LocalBrowseMode browseMode;
  final LocalViewLayout viewLayout;
  final LocalSortOption sortOption;
  final bool sortAscending;
  final LocalQuickFilter quickFilter;
  final String? formatFilter;
  final String? selectedFolderScope;
  final bool selectionMode;
  final Set<String> selectedTrackIds;

  List<MediaTrack> visibleTracks(
    List<MediaTrack> tracks,
    LocalLibraryState library,
    String query,
    Set<String> favoriteIds,
  ) =>
      LocalLibraryOrganizer.filterAndSortTracks(
        tracks: tracks,
        metaById: library.trackMetaById,
        linkedFolders: library.folderPaths,
        query: query,
        folderScopePath: selectedFolderScope,
        quickFilter: quickFilter,
        formatFilter: formatFilter,
        favoriteIds: favoriteIds,
        sortOption: sortOption,
        sortAscending: sortAscending,
      );

  bool get hasActiveFilters =>
      quickFilter != LocalQuickFilter.all ||
      (formatFilter != null && formatFilter!.isNotEmpty) ||
      (selectedFolderScope != null && selectedFolderScope!.isNotEmpty);

  DeviceLibraryViewState copyWith({
    LocalBrowseMode? browseMode,
    LocalViewLayout? viewLayout,
    LocalSortOption? sortOption,
    bool? sortAscending,
    LocalQuickFilter? quickFilter,
    String? formatFilter,
    bool clearFormatFilter = false,
    String? selectedFolderScope,
    bool clearFolderScope = false,
    bool? selectionMode,
    Set<String>? selectedTrackIds,
  }) {
    return DeviceLibraryViewState(
      browseMode: browseMode ?? this.browseMode,
      viewLayout: viewLayout ?? this.viewLayout,
      sortOption: sortOption ?? this.sortOption,
      sortAscending: sortAscending ?? this.sortAscending,
      quickFilter: quickFilter ?? this.quickFilter,
      formatFilter:
          clearFormatFilter ? null : (formatFilter ?? this.formatFilter),
      selectedFolderScope: clearFolderScope
          ? null
          : (selectedFolderScope ?? this.selectedFolderScope),
      selectionMode: selectionMode ?? this.selectionMode,
      selectedTrackIds: selectedTrackIds ?? this.selectedTrackIds,
    );
  }
}

/// Builds the full upgraded set of slivers for `Library → Device Files`.
List<Widget> buildDeviceLibrarySlivers({
  required BuildContext context,
  required SkiftThemeTokens tokens,
  required LocalLibraryState libState,
  required LocalLibraryController libCtrl,
  required DeviceLibraryViewState viewState,
  required ValueChanged<DeviceLibraryViewState> onViewStateChanged,
  required TextEditingController searchController,
  required VoidCallback onSearchChanged,
  required List<MediaTrack> filteredTracks,
  required bool isPlaying,
  required String? activeMood,
  required String? currentTrackId,
  required Set<String> favoriteIds,
  required Set<String> likedTrackIds,
  required VoidCallback onEnterCustomPath,
  required void Function(MediaTrack track, List<MediaTrack> queue) onPlayTrack,
  required void Function(List<MediaTrack> tracks) onQueueTracks,
  required ValueChanged<MediaTrack> onToggleLike,
  required ValueChanged<List<MediaTrack>> onLikeTracks,
}) {
  final isAndroid = !kIsWeb && Platform.isAndroid;
  final allFavoriteIds = <String>{...favoriteIds, ...likedTrackIds};

  final albumGroups = viewState.browseMode != LocalBrowseMode.albums
      ? const <LocalAlbumGroup>[]
      : LocalLibraryOrganizer.groupByAlbums(
          tracks: filteredTracks,
          metaById: libState.trackMetaById,
          linkedFolders: libState.folderPaths,
        );
  final artistGroups = viewState.browseMode != LocalBrowseMode.artists
      ? const <LocalArtistGroup>[]
      : LocalLibraryOrganizer.groupByArtists(
          tracks: filteredTracks,
          metaById: libState.trackMetaById,
          linkedFolders: libState.folderPaths,
        );
  final folderGroups = viewState.browseMode != LocalBrowseMode.folders
      ? const <LocalFolderGroup>[]
      : LocalLibraryOrganizer.groupByFolders(
          tracks: filteredTracks,
          metaById: libState.trackMetaById,
          linkedFolders: libState.folderPaths,
        );

  final selectedTracks = filteredTracks
      .where((t) => viewState.selectedTrackIds.contains(t.id))
      .toList(growable: false);

  void toggleSelectionFor(String trackId) {
    HapticFeedback.selectionClick();
    final next = Set<String>.from(viewState.selectedTrackIds);
    if (next.contains(trackId)) {
      next.remove(trackId);
    } else {
      next.add(trackId);
    }
    onViewStateChanged(
      viewState.copyWith(
        selectionMode: next.isNotEmpty || viewState.selectionMode,
        selectedTrackIds: next,
      ),
    );
  }

  void openTrackSheet(MediaTrack track, List<MediaTrack> queue) {
    LocalTrackActionSheet.show(
      context,
      track: track,
      queue: queue,
      onFilterToFolder: (folderPath) {
        onViewStateChanged(
          viewState.copyWith(
            browseMode: LocalBrowseMode.tracks,
            selectedFolderScope: folderPath,
          ),
        );
      },
    );
  }

  final screenWidth = MediaQuery.sizeOf(context).width;
  final gridColumns = screenWidth >= 720 ? 3 : 2;

  return [
    // Error / Permission Notice
    if (libState.errorMessage != null)
      SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 14),
          child: TactileCard(
            borderColor: tokens.danger,
            padding: const EdgeInsets.all(14),
            radius: 20,
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    libState.errorMessage!,
                    style: context.text.bodySmall?.copyWith(
                      color: tokens.danger,
                    ),
                  ),
                ),
                if (libState.permissionDenied)
                  TextButton(
                    onPressed: () => libCtrl.ensureAudioPermission(),
                    child: const Text('Allow'),
                  ),
              ],
            ),
          ),
        ),
      ),

    // Upgraded Empty / Onboarding Vault Card
    if (libState.folderPaths.isEmpty && !libState.isScanning)
      SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: _DeviceVaultEmptyCard(
            isAndroid: isAndroid,
            hiddenCount: libState.hiddenFilePaths.length,
            onLocateFolder: () {
              HapticFeedback.mediumImpact();
              libCtrl.pickAndAddFolder();
            },
            onAddQuickFolder: (path) => libCtrl.addFolderPath(path),
            onEnterCustomPath: onEnterCustomPath,
            onRestoreHidden: () => libCtrl.restoreAllHiddenTracks(),
          ),
        ),
      )
    else ...[
      // 1. Private Cover Vault Auto-Download Status Bar (shown only while syncing)
      if (libState.isSyncingCovers)
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
            child: Container(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
              decoration: BoxDecoration(
                color: tokens.surface,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: tokens.accent.withAlpha(120),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      AnimatedCoverSyncSvg(
                        key: const Key('local_cover_sync_svg'),
                        size: 16,
                        color: tokens.accent,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'AUTO-FETCHING PRIVATE COVERS · ${libState.coversResolved}/${libState.coversTotal}',
                          style: SkiftTheme.mono(
                            color: tokens.ink,
                            size: 10,
                            weight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 7),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(999),
                    child: TweenAnimationBuilder<double>(
                      tween: Tween<double>(
                        end: libState.coversTotal > 0
                            ? (libState.coversResolved / libState.coversTotal)
                                .clamp(0.0, 1.0)
                            : 0.0,
                      ),
                      duration: MediaQuery.disableAnimationsOf(context)
                          ? Duration.zero
                          : const Duration(milliseconds: 180),
                      curve: Curves.easeOut,
                      builder: (context, progress, _) => LinearProgressIndicator(
                        value: progress,
                        minHeight: 3.5,
                        backgroundColor: tokens.surfaceHigh,
                        valueColor: AlwaysStoppedAnimation<Color>(tokens.accent),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),

      // 2. Compact Single-Row Browse Mode Bar (Tracks / Albums / Artists / Folders)
      if (libState.tracks.isNotEmpty)
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 0, 18, 8),
            child: _LocalBrowseModeBar(
              key: const Key('local_browse_mode_bar'),
              activeMode: viewState.browseMode,
              onSelectMode: (mode) {
                HapticFeedback.selectionClick();
                onViewStateChanged(
                  viewState.copyWith(
                    browseMode: mode,
                    selectionMode: false,
                    selectedTrackIds: const {},
                  ),
                );
              },
            ),
          ),
        ),

      // 3. Compact Search + Unified Single-Row Filters & View Tools
      if (libState.tracks.isNotEmpty)
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 0, 18, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _DeviceSearchField(
                  controller: searchController,
                  hintText: 'Search device files',
                  onChanged: onSearchChanged,
                ),
                const SizedBox(height: 8),

                // Single Unified Row: Minimal Filter Chips + Compact View Tools
                Row(
                  children: [
                    Expanded(
                      child: SizedBox(
                        height: 38,
                        child: ListView(
                          scrollDirection: Axis.horizontal,
                          physics: SkiftScrollPhysics.horizontal,
                          children: [
                            if (viewState.selectedFolderScope != null) ...[
                              _SmartFilterChip(
                                key: const Key('local_clear_folder_scope_chip'),
                                label:
                                    '${folderDisplayName(viewState.selectedFolderScope!)} ×',
                                selected: true,
                                accentColor: tokens.isMinimal
                                    ? tokens.accent
                                    : SkiftPalette.iceCyan,
                                onTap: () {
                                  HapticFeedback.selectionClick();
                                  onViewStateChanged(
                                    viewState.copyWith(clearFolderScope: true),
                                  );
                                },
                              ),
                              const SizedBox(width: 6),
                            ],
                            if (viewState.formatFilter != null) ...[
                              _SmartFilterChip(
                                key: const Key('local_clear_format_chip'),
                                label: '${viewState.formatFilter} ×',
                                selected: true,
                                accentColor: localFormatTint(
                                  viewState.formatFilter!,
                                  tokens,
                                ),
                                onTap: () {
                                  HapticFeedback.selectionClick();
                                  onViewStateChanged(
                                    viewState.copyWith(clearFormatFilter: true),
                                  );
                                },
                              ),
                              const SizedBox(width: 6),
                            ],
                            for (final filter in const [
                              LocalQuickFilter.all,
                              LocalQuickFilter.lossless,
                              LocalQuickFilter.favorites,
                            ]) ...[
                              _SmartFilterChip(
                                key: Key('local_quick_filter_${filter.name}'),
                                label: filter.label,
                                selected: viewState.quickFilter == filter,
                                onTap: () {
                                  HapticFeedback.selectionClick();
                                  onViewStateChanged(
                                    viewState.copyWith(quickFilter: filter),
                                  );
                                },
                              ),
                              const SizedBox(width: 6),
                            ],
                          ],
                        ),
                      ),
                    ),
                    if (viewState.browseMode == LocalBrowseMode.tracks) ...[
                      const SizedBox(width: 4),
                      _CompactToolButton(
                        key: const Key('local_sort_button'),
                        tooltip:
                            'Sort: ${viewState.sortOption.label} (${viewState.sortAscending ? 'Ascending' : 'Descending'})',
                        active: viewState.sortOption != LocalSortOption.title ||
                            !viewState.sortAscending,
                        icon: Icons.sort_rounded,
                        onTap: () {
                          HapticFeedback.selectionClick();
                          LocalSortSheet.show(
                            context,
                            currentOption: viewState.sortOption,
                            ascending: viewState.sortAscending,
                            onSelect: (opt, asc) {
                              onViewStateChanged(
                                viewState.copyWith(
                                  sortOption: opt,
                                  sortAscending: asc,
                                  quickFilter: viewState.quickFilter ==
                                          LocalQuickFilter.recent
                                      ? LocalQuickFilter.all
                                      : viewState.quickFilter,
                                ),
                              );
                            },
                          );
                        },
                      ),
                      const SizedBox(width: 6),
                      _CompactToolButton(
                        key: const Key('local_layout_toggle_button'),
                        tooltip: viewState.viewLayout == LocalViewLayout.list
                            ? 'Switch to artwork grid'
                            : 'Switch to compact list',
                        active: viewState.viewLayout == LocalViewLayout.grid,
                        icon: viewState.viewLayout == LocalViewLayout.list
                            ? Icons.grid_view_rounded
                            : Icons.view_agenda_outlined,
                        onTap: () {
                          HapticFeedback.selectionClick();
                          onViewStateChanged(
                            viewState.copyWith(
                              viewLayout:
                                  viewState.viewLayout == LocalViewLayout.list
                                      ? LocalViewLayout.grid
                                      : LocalViewLayout.list,
                            ),
                          );
                        },
                      ),
                      const SizedBox(width: 6),
                      _CompactToolButton(
                        key: const Key('local_multiselect_button'),
                        tooltip: viewState.selectionMode
                            ? 'Exit multi-select'
                            : 'Select multiple tracks',
                        active: viewState.selectionMode,
                        icon: Icons.checklist_rounded,
                        onTap: () {
                          HapticFeedback.selectionClick();
                          onViewStateChanged(
                            viewState.copyWith(
                              selectionMode: !viewState.selectionMode,
                              selectedTrackIds: const {},
                            ),
                          );
                        },
                      ),
                    ] else ...[
                      const SizedBox(width: 6),
                      Text(
                        _compactCountLabel(
                          mode: viewState.browseMode,
                          albumCount: albumGroups.length,
                          artistCount: artistGroups.length,
                          folderCount: folderGroups.length,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: SkiftTheme.mono(
                          color: tokens.inkMuted,
                          size: 9.5,
                          letterSpacing: 0.4,
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ),

      // 6. Multi-Select Batch Action Bar
      if (viewState.selectionMode &&
          viewState.browseMode == LocalBrowseMode.tracks &&
          filteredTracks.isNotEmpty)
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
            child: _MultiSelectActionBar(
              key: const Key('local_selection_action_bar'),
              selectedCount: selectedTracks.length,
              totalCount: filteredTracks.length,
              onSelectAll: () {
                HapticFeedback.selectionClick();
                final allSelected =
                    selectedTracks.length == filteredTracks.length;
                onViewStateChanged(
                  viewState.copyWith(
                    selectedTrackIds: allSelected
                        ? const {}
                        : filteredTracks.map((t) => t.id).toSet(),
                  ),
                );
              },
              onDone: () {
                HapticFeedback.selectionClick();
                onViewStateChanged(
                  viewState.copyWith(
                    selectionMode: false,
                    selectedTrackIds: const {},
                  ),
                );
              },
              onPlaySelected: selectedTracks.isEmpty
                  ? null
                  : () {
                      HapticFeedback.mediumImpact();
                      onPlayTrack(selectedTracks.first, selectedTracks);
                      onViewStateChanged(
                        viewState.copyWith(
                          selectionMode: false,
                          selectedTrackIds: const {},
                        ),
                      );
                    },
              onQueueSelected: selectedTracks.isEmpty
                  ? null
                  : () {
                      HapticFeedback.selectionClick();
                      onQueueTracks(selectedTracks);
                      onViewStateChanged(
                        viewState.copyWith(
                          selectionMode: false,
                          selectedTrackIds: const {},
                        ),
                      );
                    },
              onLikeSelected: selectedTracks.isEmpty
                  ? null
                  : () {
                      HapticFeedback.lightImpact();
                      onLikeTracks(selectedTracks);
                      onViewStateChanged(
                        viewState.copyWith(
                          selectionMode: false,
                          selectedTrackIds: const {},
                        ),
                      );
                    },
              onFetchCoversSelected: selectedTracks.isEmpty
                  ? null
                  : () {
                      HapticFeedback.selectionClick();
                      libCtrl.syncCoversForTrackIds(
                        selectedTracks.map((t) => t.id),
                        forceRefresh: true,
                      );
                      onViewStateChanged(
                        viewState.copyWith(
                          selectionMode: false,
                          selectedTrackIds: const {},
                        ),
                      );
                    },
            ),
          ),
        ),

      // 7. Scanning Skeleton OR Empty Result OR Active Browse Mode Content
      if (libState.isScanning)
        const SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: 20),
            child: TrackListSkeleton(itemCount: 7),
          ),
        )
      else if (filteredTracks.isEmpty)
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: TactileCard(
              padding: const EdgeInsets.all(18),
              radius: 22,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    libState.tracks.isEmpty
                        ? 'No supported audio files (FLAC, WAV, MP3, M4A, OGG, OPUS, AAC) were found in the linked folder(s).'
                        : activeMood != null &&
                                searchController.text.trim().isEmpty &&
                                !viewState.hasActiveFilters
                            ? 'No $activeMood matches in your linked local tracks.'
                            : 'No device files match your current filters.',
                    style: context.text.bodySmall?.copyWith(
                      color: tokens.inkMuted,
                      height: 1.45,
                    ),
                  ),
                  if (libState.tracks.isNotEmpty &&
                      (viewState.hasActiveFilters ||
                          searchController.text.trim().isNotEmpty)) ...[
                    const SizedBox(height: 12),
                    GestureDetector(
                      key: const Key('local_reset_filters_button'),
                      behavior: HitTestBehavior.opaque,
                      onTap: () {
                        HapticFeedback.selectionClick();
                        searchController.clear();
                        onSearchChanged();
                        onViewStateChanged(
                          viewState.copyWith(
                            quickFilter: LocalQuickFilter.all,
                            clearFormatFilter: true,
                            clearFolderScope: true,
                          ),
                        );
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 7,
                        ),
                        decoration: BoxDecoration(
                          color: tokens.accent,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          'Reset Filters',
                          style: context.text.bodySmall?.copyWith(
                            color: tokens.onAccent,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        )
      else if (viewState.browseMode == LocalBrowseMode.tracks &&
          viewState.viewLayout == LocalViewLayout.grid)
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          sliver: SliverGrid(
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: gridColumns,
              mainAxisSpacing: 10,
              crossAxisSpacing: 10,
              childAspectRatio: 0.77,
            ),
            delegate: SliverChildBuilderDelegate(
              (context, idx) {
                final track = filteredTracks[idx];
                final meta = libState.metaFor(track);
                final isCurrent = currentTrackId == track.id;
                final isSelected =
                    viewState.selectedTrackIds.contains(track.id);
                final loadingCover =
                    libState.pendingCoverTrackIds.contains(track.id);
                return _DeviceTrackGridCard(
                  key: Key('local_track_grid_card_${track.id}'),
                  track: track,
                  meta: meta,
                  isCurrent: isCurrent,
                  selectionMode: viewState.selectionMode,
                  isSelected: isSelected,
                  isLoadingCover: loadingCover,
                  onTap: () {
                    if (viewState.selectionMode) {
                      toggleSelectionFor(track.id);
                    } else {
                      HapticFeedback.selectionClick();
                      onPlayTrack(track, filteredTracks);
                    }
                  },
                  onLongPress: () => toggleSelectionFor(track.id),
                  onMore: () => openTrackSheet(track, filteredTracks),
                );
              },
              childCount: filteredTracks.length,
            ),
          ),
        )
      else if (viewState.browseMode == LocalBrowseMode.tracks)
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: 18),
          sliver: SliverList.builder(
            itemCount: filteredTracks.length,
            itemBuilder: (context, idx) {
              final track = filteredTracks[idx];
              final meta = libState.metaFor(track);
              final isCurrent = currentTrackId == track.id;
              final isLiked = allFavoriteIds.contains(track.id);
              final isSelected = viewState.selectedTrackIds.contains(track.id);
              final loadingCover =
                  libState.pendingCoverTrackIds.contains(track.id);
              return CollectionTrackRow(
                key: Key('local_track_row_${track.id}'),
                track: track,
                device: true,
                current: isCurrent,
                playing: isPlaying,
                liked: isLiked,
                selected: viewState.selectionMode ? isSelected : null,
                loading: loadingCover,
                badge: meta.badgeLabel,
                fileSize:
                    meta.sizeBytes > 0 ? formatByteSize(meta.sizeBytes) : null,
                edited: meta.hasCustomMetadata,
                divider: idx < filteredTracks.length - 1,
                onTap: () {
                  if (viewState.selectionMode) {
                    toggleSelectionFor(track.id);
                  } else {
                    HapticFeedback.selectionClick();
                    onPlayTrack(track, filteredTracks);
                  }
                },
                onLongPress: () => toggleSelectionFor(track.id),
                onLike: () => onToggleLike(track),
                onMore: () => openTrackSheet(track, filteredTracks),
              );
            },
          ),
        )
      else if (viewState.browseMode == LocalBrowseMode.albums)
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          sliver: SliverGrid(
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: gridColumns,
              mainAxisSpacing: 10,
              crossAxisSpacing: 10,
              childAspectRatio: 0.75,
            ),
            delegate: SliverChildBuilderDelegate(
              (context, idx) {
                final album = albumGroups[idx];
                return _DeviceAlbumCard(
                  key: Key('local_album_card_${album.key}'),
                  album: album,
                  onTap: () {
                    HapticFeedback.selectionClick();
                    LocalCollectionDetailPage.open(
                      context,
                      kind: LocalCollectionKind.album,
                      collectionKey: album.key,
                      title: album.title,
                      subtitle: album.year.isNotEmpty
                          ? '${context.musicArtist(album.artist)} · ${album.year}'
                          : context.musicArtist(album.artist),
                      tracks: album.tracks,
                    );
                  },
                  onPlay: () {
                    HapticFeedback.mediumImpact();
                    onPlayTrack(album.tracks.first, album.tracks);
                  },
                );
              },
              childCount: albumGroups.length,
            ),
          ),
        )
      else if (viewState.browseMode == LocalBrowseMode.artists)
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          sliver: SliverList.separated(
            itemCount: artistGroups.length,
            separatorBuilder: (_, __) => const SizedBox(height: 8),
            itemBuilder: (context, idx) {
              final artist = artistGroups[idx];
              return _DeviceArtistCard(
                key: Key('local_artist_card_${artist.key}'),
                artist: artist,
                onTap: () {
                  HapticFeedback.selectionClick();
                  LocalCollectionDetailPage.open(
                    context,
                    kind: LocalCollectionKind.artist,
                    collectionKey: artist.key,
                    title: artist.name,
                    subtitle: artist.albumCount > 0
                        ? '${artist.albumCount} album${artist.albumCount == 1 ? '' : 's'} · ${artist.tracks.length} tracks'
                        : '${artist.tracks.length} local tracks',
                    tracks: artist.tracks,
                  );
                },
                onShuffle: () {
                  HapticFeedback.mediumImpact();
                  final shuffled = [...artist.tracks]..shuffle();
                  onPlayTrack(shuffled.first, shuffled);
                },
              );
            },
          ),
        )
      else
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          sliver: SliverList.separated(
            itemCount: folderGroups.length,
            separatorBuilder: (_, __) => const SizedBox(height: 8),
            itemBuilder: (context, idx) {
              final folder = folderGroups[idx];
              return _DeviceFolderCard(
                key: Key('local_folder_card_${folder.displayName}_$idx'),
                folder: folder,
                onTap: () {
                  HapticFeedback.selectionClick();
                  LocalCollectionDetailPage.open(
                    context,
                    kind: LocalCollectionKind.folder,
                    collectionKey: folder.path,
                    title: folder.displayName,
                    subtitle: folder.relativeLabel,
                    tracks: folder.tracks,
                    folderPath: folder.path,
                  );
                },
                onPlay: () {
                  HapticFeedback.mediumImpact();
                  onPlayTrack(folder.tracks.first, folder.tracks);
                },
              );
            },
          ),
        ),
    ],
  ];
}

// ============================================================================
// Private Sub-Widgets
// ============================================================================

class _DeviceVaultEmptyCard extends StatelessWidget {
  const _DeviceVaultEmptyCard({
    required this.isAndroid,
    required this.hiddenCount,
    required this.onLocateFolder,
    required this.onAddQuickFolder,
    required this.onEnterCustomPath,
    required this.onRestoreHidden,
  });

  final bool isAndroid;
  final int hiddenCount;
  final VoidCallback onLocateFolder;
  final ValueChanged<String> onAddQuickFolder;
  final VoidCallback onEnterCustomPath;
  final VoidCallback onRestoreHidden;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final dividerColor = isDark
        ? Colors.white.withAlpha(24)
        : context.tokens.ink.withAlpha(24);
    final labelColor = isDark
        ? Colors.white.withAlpha(128)
        : context.tokens.inkMuted;

    final folderTiles = <Widget>[
      if (isAndroid) ...[
        _EmptyQuickChip(
          title: 'Music',
          subtitle: '/Music',
          icon: Icons.library_music_rounded,
          tint: const Color(0xFF6BA6FF),
          onTap: () => onAddQuickFolder('/storage/emulated/0/Music'),
        ),
        _EmptyQuickChip(
          title: 'Downloads',
          subtitle: '/Download',
          icon: Icons.download_rounded,
          tint: const Color(0xFF56D4E8),
          onTap: () => onAddQuickFolder('/storage/emulated/0/Download'),
        ),
        _EmptyQuickChip(
          title: 'Documents',
          subtitle: '/Documents',
          icon: Icons.folder_copy_rounded,
          tint: const Color(0xFFA78BFA),
          onTap: () => onAddQuickFolder('/storage/emulated/0/Documents'),
        ),
      ],
      _EmptyQuickChip(
        title: 'Custom Path',
        subtitle: 'Enter Path',
        icon: Icons.drive_file_move_outline,
        tint: isDark ? const Color(0xFFE5E7EB) : const Color(0xFF4B5563),
        onTap: onEnterCustomPath,
      ),
    ];

    final rows = <Widget>[];
    for (var i = 0; i < folderTiles.length; i += 2) {
      final hasPair = i + 1 < folderTiles.length;
      rows.add(
        Row(
          children: [
            Expanded(child: folderTiles[i]),
            if (hasPair) ...[
              const SizedBox(width: 8),
              Expanded(child: folderTiles[i + 1]),
            ],
          ],
        ),
      );
      if (i + 2 < folderTiles.length) {
        rows.add(const SizedBox(height: 8));
      }
    }

    return CollectionEmptyCard(
      key: const Key('local_library_empty_card'),
      icon: Icons.folder_open_rounded,
      title: 'No music folders linked',
      message:
          'Choose a folder on this device to browse your MP3, FLAC, and M4A tracks.',
      primaryKey: const Key('local_locate_folder_button'),
      primaryLabel: 'Locate Music Folder',
      primaryIcon: Icons.create_new_folder_rounded,
      onPrimary: onLocateFolder,
      footer: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 2, bottom: 12),
            child: Row(
              children: [
                Expanded(child: Divider(height: 1, thickness: 0.7, color: dividerColor)),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  child: Text(
                    'QUICK FOLDERS',
                    style: TextStyle(
                      fontFamily: 'Urbanist',
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1.0,
                      color: labelColor,
                    ),
                  ),
                ),
                Expanded(child: Divider(height: 1, thickness: 0.7, color: dividerColor)),
              ],
            ),
          ),
          ...rows,
          if (hiddenCount > 0) ...[
            const SizedBox(height: 8),
            _EmptyQuickChip(
              title: 'Restore $hiddenCount Hidden',
              subtitle: 'Show hidden tracks again',
              icon: Icons.visibility_outlined,
              tint: const Color(0xFFFBBF24),
              onTap: onRestoreHidden,
            ),
          ],
        ],
      ),
    );
  }
}

class _DeviceSearchField extends StatefulWidget {
  const _DeviceSearchField({
    required this.controller,
    required this.hintText,
    required this.onChanged,
  });

  final TextEditingController controller;
  final String hintText;
  final VoidCallback onChanged;

  @override
  State<_DeviceSearchField> createState() => _DeviceSearchFieldState();
}

class _DeviceSearchFieldState extends State<_DeviceSearchField> {
  final FocusNode _focusNode = FocusNode();

  @override
  void initState() {
    super.initState();
    _focusNode.addListener(_onFocusChanged);
  }

  void _onFocusChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _focusNode
      ..removeListener(_onFocusChanged)
      ..dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final focused = _focusNode.hasFocus;
    final hasText = widget.controller.text.isNotEmpty;

    return AnimatedContainer(
      key: const Key('local_search_bar_container'),
      duration: const Duration(milliseconds: 150),
      height: 42,
      decoration: BoxDecoration(
        color: tokens.ink.withAlpha(15),
        borderRadius: BorderRadius.circular(11),
        border: Border.all(
          color: focused ? libraryAccent(context) : Colors.transparent,
          width: focused ? 1.3 : 1.0,
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          SizedBox(
            width: 36,
            height: 38,
            child: Center(
              child: TyfsIcon(
                TyfsIconGlyph.search,
                key: const Key('local_search_bar_icon'),
                size: 15,
                color: focused ? tokens.accent : tokens.inkMuted,
              ),
            ),
          ),
          Expanded(
            child: TextField(
              key: const Key('local_filter_search_field'),
              controller: widget.controller,
              focusNode: _focusNode,
              textAlignVertical: TextAlignVertical.center,
              onChanged: (_) => widget.onChanged(),
              style: context.text.bodyMedium?.copyWith(
                color: tokens.ink,
                fontSize: 13.5,
              ),
              cursorColor: tokens.accent,
              decoration: InputDecoration(
                hintText: widget.hintText,
                hintStyle: context.text.bodyMedium?.copyWith(
                  color: tokens.inkMuted,
                  fontSize: 13.5,
                ),
                isCollapsed: true,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                filled: false,
                contentPadding: const EdgeInsets.symmetric(vertical: 10),
              ),
            ),
          ),
          if (hasText)
            JiggTapRegion(
              child: GestureDetector(
                key: const Key('local_search_clear_button'),
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  widget.controller.clear();
                  widget.onChanged();
                },
                child: SizedBox(
                  width: 36,
                  height: 42,
                  child: Center(
                    child: JiggAnimatedChild(
                      motion: JiggMotion.elasticPop,
                      child: Icon(
                        Icons.close_rounded,
                        size: 17,
                        color: tokens.inkMuted,
                      ),
                    ),
                  ),
                ),
              ),
            )
          else
            const SizedBox(width: 10),
        ],
      ),
    );
  }
}

class _LocalBrowseModeBar extends StatelessWidget {
  const _LocalBrowseModeBar({
    required this.activeMode,
    required this.onSelectMode,
    super.key,
  });

  final LocalBrowseMode activeMode;
  final ValueChanged<LocalBrowseMode> onSelectMode;

  static String _svgAssetFor(LocalBrowseMode mode) {
    return switch (mode) {
      LocalBrowseMode.tracks => 'assets/icons/local_tracks.svg',
      LocalBrowseMode.albums => 'assets/icons/local_albums.svg',
      LocalBrowseMode.artists => 'assets/icons/local_artists.svg',
      LocalBrowseMode.folders => 'assets/icons/local_folders.svg',
    };
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final isLight = Theme.of(context).brightness == Brightness.light;
    final tint = libraryAccent(context);
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: tokens.ink.withAlpha(16),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          for (final mode in LocalBrowseMode.values)
            Expanded(
              child: GestureDetector(
                key: Key('local_mode_${mode.name}'),
                behavior: HitTestBehavior.opaque,
                onTap: () => onSelectMode(mode),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 160),
                  curve: Curves.easeOutCubic,
                  padding: const EdgeInsets.symmetric(
                    vertical: 8,
                    horizontal: 4,
                  ),
                  decoration: BoxDecoration(
                    color: activeMode == mode
                        ? (isLight ? Colors.white : tokens.surfaceHigh)
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      KeyedSubtree(
                        key: Key('local_mode_icon_${mode.name}'),
                        child: buildInlineOrAssetSvg(
                          _svgAssetFor(mode),
                          size: 18,
                          colorFilter: ColorFilter.mode(
                            activeMode == mode ? tint : tokens.inkMuted,
                            BlendMode.srcIn,
                          ),
                          iconFamily: tokens.iconFamily,
                          lightSurface: activeMode == mode
                              ? tint.computeLuminance() < 0.22
                              : isLight,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Flexible(
                        child: Text(
                          mode.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: context.text.bodySmall?.copyWith(
                            color: activeMode == mode ? tint : tokens.inkMuted,
                            fontWeight: activeMode == mode
                                ? FontWeight.w800
                                : FontWeight.w700,
                            fontSize: 12,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _MultiSelectActionBar extends StatelessWidget {
  const _MultiSelectActionBar({
    required this.selectedCount,
    required this.totalCount,
    required this.onSelectAll,
    required this.onDone,
    required this.onPlaySelected,
    required this.onQueueSelected,
    required this.onLikeSelected,
    required this.onFetchCoversSelected,
    super.key,
  });

  final int selectedCount;
  final int totalCount;
  final VoidCallback onSelectAll;
  final VoidCallback onDone;
  final VoidCallback? onPlaySelected;
  final VoidCallback? onQueueSelected;
  final VoidCallback? onLikeSelected;
  final VoidCallback? onFetchCoversSelected;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final allSelected = selectedCount == totalCount && totalCount > 0;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: tokens.surfaceHigh,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: tokens.accent.withAlpha(155)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '$selectedCount of $totalCount selected',
                  style: context.text.titleSmall?.copyWith(
                    color: tokens.ink,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              GestureDetector(
                key: const Key('local_select_all_button'),
                behavior: HitTestBehavior.opaque,
                onTap: onSelectAll,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  child: Text(
                    allSelected ? 'Clear' : 'Select All',
                    style: context.text.bodySmall?.copyWith(
                      color: tokens.accent,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 4),
              GestureDetector(
                key: const Key('local_select_done_button'),
                behavior: HitTestBehavior.opaque,
                onTap: onDone,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  child: Text(
                    'Done',
                    style: context.text.bodySmall?.copyWith(
                      color: tokens.inkMuted,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            physics: SkiftScrollPhysics.horizontal,
            child: Row(
              children: [
                _BatchChip(
                  key: const Key('local_batch_play'),
                  icon: TyfsIconGlyph.play,
                  label: 'Play',
                  primary: true,
                  onTap: onPlaySelected,
                ),
                const SizedBox(width: 7),
                _BatchChip(
                  key: const Key('local_batch_queue'),
                  icon: TyfsIconGlyph.queue,
                  label: 'Add to Queue',
                  onTap: onQueueSelected,
                ),
                const SizedBox(width: 7),
                _BatchChip(
                  key: const Key('local_batch_like'),
                  icon: TyfsIconGlyph.heartFilled,
                  label: 'Like All',
                  onTap: onLikeSelected,
                ),
                const SizedBox(width: 7),
                _BatchChip(
                  key: const Key('local_batch_covers'),
                  icon: TyfsIconGlyph.refresh,
                  label: 'Fetch Art',
                  onTap: onFetchCoversSelected,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _DeviceTrackGridCard extends StatelessWidget {
  const _DeviceTrackGridCard({
    required this.track,
    required this.meta,
    required this.isCurrent,
    required this.selectionMode,
    required this.isSelected,
    required this.isLoadingCover,
    required this.onTap,
    required this.onLongPress,
    required this.onMore,
    super.key,
  });

  final MediaTrack track;
  final LocalTrackMeta meta;
  final bool isCurrent;
  final bool selectionMode;
  final bool isSelected;
  final bool isLoadingCover;
  final VoidCallback onTap;
  final VoidCallback onLongPress;
  final VoidCallback onMore;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      onLongPress: onLongPress,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: isSelected
              ? tokens.accent.withAlpha(24)
              : (isCurrent ? tokens.surfaceHigh : tokens.surface),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: isSelected
                ? tokens.accent
                : (isCurrent ? tokens.accent.withAlpha(150) : tokens.border),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final artSize = constraints.maxWidth < constraints.maxHeight
                      ? constraints.maxWidth
                      : constraints.maxHeight;
                  return Stack(
                    fit: StackFit.expand,
                    children: [
                      Center(
                        child: TrackArtwork(
                          imageUrl: track.artworkUrl,
                          localPath: track.localCoverPath,
                          seed: track.accentSeed,
                          size: artSize,
                          radius: 13,
                          deviceCover: true,
                          isLoadingCover: isLoadingCover,
                        ),
                      ),
                      Positioned(
                        left: 6,
                        top: 6,
                        child: SourceBadge(
                          provider: TrackProvider.local,
                          customLabel: meta.badgeLabel,
                          compact: true,
                        ),
                      ),
                      Positioned(
                        right: 6,
                        top: 6,
                        child: selectionMode
                            ? Container(
                                width: 22,
                                height: 22,
                                decoration: BoxDecoration(
                                  color: isSelected
                                      ? tokens.accent
                                      : tokens.sheet.withAlpha(200),
                                  borderRadius: BorderRadius.circular(7),
                                  border: Border.all(
                                    color: isSelected
                                        ? tokens.accent
                                        : tokens.border,
                                  ),
                                ),
                                child: isSelected
                                    ? Icon(
                                        Icons.check_rounded,
                                        size: 14,
                                        color: tokens.onAccent,
                                      )
                                    : null,
                              )
                            : GestureDetector(
                                key: Key('library_track_more_${track.id}'),
                                behavior: HitTestBehavior.opaque,
                                onTap: onMore,
                                child: Container(
                                  width: 26,
                                  height: 26,
                                  decoration: BoxDecoration(
                                    color: tokens.sheet.withAlpha(210),
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(color: tokens.border),
                                  ),
                                  child: Center(
                                    child: TyfsIcon(
                                      TyfsIconGlyph.moreVertical,
                                      size: 13,
                                      color: tokens.ink,
                                    ),
                                  ),
                                ),
                              ),
                      ),
                    ],
                  );
                },
              ),
            ),
            const SizedBox(height: 8),
            Text(
              context.musicTitle(track.title),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: context.text.titleSmall?.copyWith(
                fontWeight: FontWeight.w800,
                fontSize: 12.5,
                color: isCurrent ? tokens.accent : tokens.ink,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              context.musicArtist(track.artist),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: context.text.bodySmall?.copyWith(
                color: tokens.inkMuted,
                fontSize: 11,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DeviceAlbumCard extends StatelessWidget {
  const _DeviceAlbumCard({
    required this.album,
    required this.onTap,
    required this.onPlay,
    super.key,
  });

  final LocalAlbumGroup album;
  final VoidCallback onTap;
  final VoidCallback onPlay;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: tokens.surface,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: tokens.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final artSize = constraints.maxWidth < constraints.maxHeight
                      ? constraints.maxWidth
                      : constraints.maxHeight;
                  return Stack(
                    fit: StackFit.expand,
                    children: [
                      Center(
                        child: TrackArtwork(
                          imageUrl: album.leadTrack.artworkUrl,
                          localPath: album.leadTrack.localCoverPath,
                          seed: album.leadTrack.accentSeed,
                          size: artSize,
                          radius: 13,
                        ),
                      ),
                      if (album.isLossless)
                        const Positioned(
                          left: 6,
                          top: 6,
                          child: SourceBadge(
                            provider: TrackProvider.local,
                            customLabel: 'FLAC',
                            compact: true,
                          ),
                        ),
                      Positioned(
                        right: 6,
                        bottom: 6,
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: onPlay,
                          child: Container(
                            width: 30,
                            height: 38,
                            decoration: BoxDecoration(
                              color: tokens.accent,
                              shape: BoxShape.circle,
                            ),
                            child: Center(
                              child: TyfsIcon(
                                TyfsIconGlyph.play,
                                size: 12,
                                color: tokens.onAccent,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
            const SizedBox(height: 8),
            Text(
              album.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: context.text.titleSmall?.copyWith(
                fontWeight: FontWeight.w800,
                fontSize: 12.5,
                color: tokens.ink,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              context.musicArtist(album.artist),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: context.text.bodySmall?.copyWith(
                color: tokens.inkMuted,
                fontSize: 11,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              '${album.tracks.length} track${album.tracks.length == 1 ? '' : 's'}${album.totalBytes > 0 ? ' · ${formatByteSize(album.totalBytes)}' : ''}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: SkiftTheme.mono(
                color: tokens.inkMuted,
                size: 9,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DeviceArtistCard extends StatelessWidget {
  const _DeviceArtistCard({
    required this.artist,
    required this.onTap,
    required this.onShuffle,
    super.key,
  });

  final LocalArtistGroup artist;
  final VoidCallback onTap;
  final VoidCallback onShuffle;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final metaParts = <String>[
      '${artist.tracks.length} track${artist.tracks.length == 1 ? '' : 's'}',
      if (artist.albumCount > 0)
        '${artist.albumCount} album${artist.albumCount == 1 ? '' : 's'}',
      if (artist.losslessCount > 0) '${artist.losslessCount} lossless',
    ];

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(11),
        decoration: BoxDecoration(
          color: tokens.surface,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: tokens.border),
        ),
        child: Row(
          children: [
            TrackArtwork(
              imageUrl: artist.leadTrack.artworkUrl,
              localPath: artist.leadTrack.localCoverPath,
              seed: artist.leadTrack.accentSeed,
              size: 50,
              radius: 25,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    context.musicArtist(artist.name),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.text.titleSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: tokens.ink,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    metaParts.join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.text.bodySmall?.copyWith(
                      color: tokens.inkMuted,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onShuffle,
              child: Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: tokens.surfaceHigh,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: tokens.border),
                ),
                child: Center(
                  child: TyfsIcon(
                    TyfsIconGlyph.shuffle,
                    size: 14,
                    color: tokens.ink,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 6),
            TyfsIcon(
              TyfsIconGlyph.chevronRight,
              size: 15,
              color: tokens.inkMuted,
            ),
          ],
        ),
      ),
    );
  }
}

class _DeviceFolderCard extends StatelessWidget {
  const _DeviceFolderCard({
    required this.folder,
    required this.onTap,
    required this.onPlay,
    super.key,
  });

  final LocalFolderGroup folder;
  final VoidCallback onTap;
  final VoidCallback onPlay;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final folderTint = tokens.isMinimal ? tokens.accent : SkiftPalette.iceCyan;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: tokens.surface,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: tokens.border),
        ),
        child: Row(
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: folderTint.withAlpha(24),
                borderRadius: BorderRadius.circular(13),
                border: Border.all(color: folderTint.withAlpha(110)),
              ),
              child: Center(
                child: TyfsIcon(
                  TyfsIconGlyph.folderMusic,
                  size: 21,
                  color: folderTint,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    folder.displayName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.text.titleSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: tokens.ink,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    folder.relativeLabel,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.text.bodySmall?.copyWith(
                      color: tokens.inkMuted,
                      fontSize: 11,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${folder.tracks.length} tracks${folder.totalBytes > 0 ? ' · ${formatByteSize(folder.totalBytes)}' : ''}${folder.formats.isNotEmpty ? ' · ${folder.formats.take(3).join('/')}' : ''}',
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
            const SizedBox(width: 8),
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onPlay,
              child: Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: tokens.accent,
                  shape: BoxShape.circle,
                ),
                child: Center(
                  child: TyfsIcon(
                    TyfsIconGlyph.play,
                    size: 13,
                    color: tokens.onAccent,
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

class _SmartFilterChip extends StatelessWidget {
  const _SmartFilterChip({
    required this.label,
    required this.selected,
    required this.onTap,
    this.accentColor,
    super.key,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final Color? accentColor;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final tint = accentColor ?? libraryAccent(context);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
        decoration: BoxDecoration(
          color: selected ? tint.withAlpha(30) : Colors.transparent,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Center(
          child: Text(
            label,
            style: context.text.bodySmall?.copyWith(
              color: selected ? tint : tokens.inkMuted,
              fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
              fontSize: 11,
            ),
          ),
        ),
      ),
    );
  }
}

class _CompactToolButton extends StatelessWidget {
  const _CompactToolButton({
    required this.tooltip,
    required this.active,
    required this.icon,
    required this.onTap,
    super.key,
  });

  final String tooltip;
  final bool active;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Semantics(
      button: true,
      label: tooltip,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          width: 35,
          height: 38,
          decoration: BoxDecoration(
            color: active
                ? libraryAccent(context).withAlpha(30)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(9),
          ),
          child: Center(
            child: Icon(
              icon,
              size: 16,
              color: active ? libraryAccent(context) : tokens.ink,
            ),
          ),
        ),
      ),
    );
  }
}

class _BatchChip extends StatelessWidget {
  const _BatchChip({
    required this.icon,
    required this.label,
    required this.onTap,
    this.primary = false,
    super.key,
  });

  final TyfsIconGlyph icon;
  final String label;
  final VoidCallback? onTap;
  final bool primary;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final enabled = onTap != null;
    final bg = primary ? tokens.accent : tokens.surface;
    final fg = primary ? tokens.onAccent : tokens.ink;
    return Opacity(
      opacity: enabled ? 1.0 : 0.45,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: primary ? tokens.accent : tokens.border),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              TyfsIcon(icon, size: 12.5, color: fg),
              const SizedBox(width: 5),
              Text(
                label,
                style: context.text.bodySmall?.copyWith(
                  color: fg,
                  fontWeight: FontWeight.w800,
                  fontSize: 11,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EmptyQuickChip extends StatelessWidget {
  const _EmptyQuickChip({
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
    final tokens = context.tokens;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final tileFill =
        isDark ? Colors.white.withAlpha(14) : Colors.white.withAlpha(210);
    final tileBorder =
        isDark ? Colors.white.withAlpha(28) : tokens.border;
    final titleColor = isDark ? Colors.white : tokens.ink;
    final subColor = isDark ? Colors.white.withAlpha(145) : tokens.inkMuted;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        child: Ink(
          padding: const EdgeInsets.fromLTRB(10, 10, 9, 10),
          decoration: BoxDecoration(
            color: tileFill,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: tileBorder, width: 0.8),
          ),
          child: Row(
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: tint.withAlpha(isDark ? 36 : 28),
                  borderRadius: BorderRadius.circular(9),
                  border: Border.all(
                    color: tint.withAlpha(isDark ? 64 : 46),
                    width: 0.7,
                  ),
                ),
                child: Icon(icon, size: 17, color: tint),
              ),
              const SizedBox(width: 9),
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
                        fontSize: 12.8,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.15,
                        color: titleColor,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 10.5,
                        color: subColor,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                Icons.add_rounded,
                size: 16,
                color: isDark ? Colors.white.withAlpha(135) : tokens.inkMuted,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class AnimatedCoverSyncSvg extends StatefulWidget {
  const AnimatedCoverSyncSvg({
    required this.size,
    required this.color,
    super.key,
  });

  final double size;
  final Color color;

  @override
  State<AnimatedCoverSyncSvg> createState() => _AnimatedCoverSyncSvgState();
}

class _AnimatedCoverSyncSvgState extends State<AnimatedCoverSyncSvg>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1250),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.reset();
    } else if (!_controller.isAnimating) {
      _controller.repeat();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Theme packs can substitute a photo glyph. Only rotate the sync arrows,
    // following their counterclockwise direction.
    return RepaintBoundary(
      child: RotationTransition(
        turns: ReverseAnimation(_controller),
        child: SvgPicture.string(
          kInlineSvgIcons['assets/icons/cover_sync.svg']!,
          width: widget.size,
          height: widget.size,
          colorFilter: ColorFilter.mode(widget.color, BlendMode.srcIn),
        ),
      ),
    );
  }
}

String _compactCountLabel({
  required LocalBrowseMode mode,
  required int albumCount,
  required int artistCount,
  required int folderCount,
}) {
  return switch (mode) {
    LocalBrowseMode.tracks => '',
    LocalBrowseMode.albums => '$albumCount ALBUMS',
    LocalBrowseMode.artists => '$artistCount ARTISTS',
    LocalBrowseMode.folders => '$folderCount FOLDERS',
  };
}
