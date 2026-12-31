import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/models/music_style.dart';
import '../../../core/models/home_feed.dart';
import '../../../core/models/media_track.dart';
import '../../../core/models/ytm_region_filter.dart';
import '../../../core/providers/skift_providers.dart';
import '../../../core/theme/cover_color_extractor.dart';
import '../../../core/theme/skift_scroll_behavior.dart';
import '../../../shared/widgets/animated_playing_bars.dart';
import '../../../shared/widgets/skift_skeleton.dart';
import '../../../shared/widgets/minx_m3e_kit.dart';
import '../../../shared/widgets/track_artwork.dart';
import '../../../shared/widgets/tyfs_widgets.dart';
import '../../search/ytm_search_screen.dart';
import '../../splash/skift_splash_screen.dart';
import 'home_card_burst.dart';
import 'orca_shuffle.dart';
import 'home_refresh_indicator.dart';
import 'surprise_me_motion_button.dart';
import 'ytm_home_shelves.dart';

enum _HomeShelfMode {
  quickPicksPager,
  richItemsCarousel,
  trackCarousel,
  groupedList,
}

/// Isolated profile avatar badge matching Skift Classic UI's guest/user
/// header avatar so auth changes never rebuild the Home feed.
class _MinxProfileAvatarBadge extends ConsumerWidget {
  const _MinxProfileAvatarBadge();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authProvider.select((a) => a.user));
    final avatarUrl = ref.watch(
      appSettingsProvider.select((s) => s.effectiveAvatarUrlFor(user)),
    );
    return TyfsAvatarBadge(
      size: 26.6,
      initials: user?.initials,
      imageUrl: avatarUrl,
    );
  }
}

typedef _HomeShelfEntry = ({MusicShelf shelf, _HomeShelfMode mode});

/// MinX-M3E **Home** view.
///
/// Built for locked 60/120fps scrolling and ultra-clean first-time polish:
/// - Borderless pinned header with a ValueNotifier-driven scroll hairline
///   (zero parent rebuilds while scrolling).
/// - Zero offscreen blurs, zero `ShaderMask` saveLayers, and lazy
///   `SliverList.builder` shelf construction with `RepaintBoundary` isolation.
/// - Compact `Shuffle Mix` + `Surprise Me` discovery strip replacing redundant
///   single-track recaps.
/// - Symmetrical M3E Quick Access bento, unobstructed gallery rails, swipeable
///   4-row Quick Picks, circular Artists, 16:9 Videos, and inset grouped lists.
class MinxHomeView extends ConsumerStatefulWidget {
  const MinxHomeView({
    this.cardLoad = 0,
    required this.offlineMode,
    required this.preferredSource,
    required this.feedAsync,
    required this.extraYtmShelves,
    required this.loadingMoreYtmShelves,
    required this.liveRecentTracks,
    required this.loadedTracks,
    this.favorites = const <String>{},
    this.likedCount,
    required this.activeTrackId,
    required this.isPlaying,
    required this.scrollController,
    required this.onRefresh,
    required this.onPlayTrack,
    required this.onOpenTrackOptions,
    required this.onOpenLiked,
    required this.onOpenProfile,
    required this.onRetryOnline,
    this.onOpenCollection,
    this.onShuffleTracks,
    this.activeYtmChip,
    this.ytmChipFeedAsync,
    this.activeGenre,
    this.genreTracksAsync,
    super.key,
  });

  final int cardLoad;
  final bool offlineMode;
  final PreferredSoundSource preferredSource;
  final AsyncValue<PulseFeedData> feedAsync;
  final List<MusicShelf> extraYtmShelves;
  final bool loadingMoreYtmShelves;
  final List<MediaTrack> liveRecentTracks;
  final List<MediaTrack> loadedTracks;
  final Set<String> favorites;
  final int? likedCount;
  final String? activeTrackId;
  final bool isPlaying;
  final ScrollController scrollController;
  final Future<void> Function() onRefresh;
  final void Function(MediaTrack track, List<MediaTrack> queueContext)
      onPlayTrack;
  final void Function(MediaTrack track, List<MediaTrack> queueContext)
      onOpenTrackOptions;
  final VoidCallback onOpenLiked;
  final VoidCallback onOpenProfile;
  final VoidCallback onRetryOnline;
  final void Function(YtmHomeCardItem item)? onOpenCollection;
  final void Function(List<MediaTrack> tracks)? onShuffleTracks;
  final YtmHomeChip? activeYtmChip;
  final AsyncValue<YtmHomeFeedPage>? ytmChipFeedAsync;
  final HomeGenreSpec? activeGenre;
  final AsyncValue<List<MediaTrack>>? genreTracksAsync;

  @override
  ConsumerState<MinxHomeView> createState() => _MinxHomeViewState();
}

class _MinxHomeViewState extends ConsumerState<MinxHomeView> {
  final ValueNotifier<double> _headerDividerOpacity =
      ValueNotifier<double>(0.0);
  final math.Random _rng = math.Random();

  // Deterministic memoization for Quick Access & planned feed shelves
  List<MediaTrack>? _quickRecentRef;
  int _quickRecentLen = -1;
  String? _quickRecentFirstId;
  List<MediaTrack>? _quickLoadedRef;
  int _quickLoadedLen = -1;
  String? _quickLoadedFirstId;
  int _quickColsKey = -1;
  List<MediaTrack> _cachedDedupQuick = const [];

  PulseFeedData? _shelvesFeedRef;
  List<MusicShelf>? _shelvesExtraRef;
  int _shelvesExtraLen = -1;
  bool _shelvesOffline = false;
  PreferredSoundSource? _shelvesSource;
  Set<String>? _shelvesHiddenRegionsRef;
  int _shelvesHiddenRegionsLen = -1;
  List<String>? _shelvesHiddenKeywordsRef;
  int _shelvesHiddenKeywordsLen = -1;
  List<MusicShelf> _cachedFilteredShelves = const [];
  List<_HomeShelfEntry>? _cachedPlannedShelves;

  @override
  void initState() {
    super.initState();
    widget.scrollController.addListener(_handleScroll);
  }

  @override
  void didUpdateWidget(covariant MinxHomeView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.scrollController != widget.scrollController) {
      oldWidget.scrollController.removeListener(_handleScroll);
      widget.scrollController.addListener(_handleScroll);
      _handleScroll();
    }
  }

  @override
  void dispose() {
    widget.scrollController.removeListener(_handleScroll);
    _headerDividerOpacity.dispose();
    super.dispose();
  }

  /// Updates only the hairline divider's ValueNotifier — zero widget tree
  /// rebuilds during scrolling.
  void _handleScroll() {
    if (!widget.scrollController.hasClients) return;
    final next = (widget.scrollController.offset / 18.0).clamp(0.0, 1.0);
    if ((next - _headerDividerOpacity.value).abs() > 0.04) {
      _headerDividerOpacity.value = next;
    }
  }

  void _triggerShuffle(List<MediaTrack> pool) {
    if (pool.isEmpty) return;
    if (widget.onShuffleTracks != null) {
      widget.onShuffleTracks!(pool);
      return;
    }
    final shuffled = List<MediaTrack>.from(pool)..shuffle(_rng);
    widget.onPlayTrack(shuffled.first, shuffled);
  }

  /// Picks a fresh discovery track outside recent history when possible and
  /// queues an exploratory rotation around it.
  void _triggerSurprise(List<MediaTrack> pool) {
    if (pool.isEmpty) return;
    final recentIds = <String>{
      for (final t in widget.liveRecentTracks) t.id,
      if (widget.activeTrackId != null) widget.activeTrackId!,
    };
    final fresh =
        pool.where((t) => !recentIds.contains(t.id)).toList(growable: false);
    final candidates = fresh.isNotEmpty ? fresh : pool;
    final picked = candidates[_rng.nextInt(candidates.length)];
    final queue = <MediaTrack>[
      picked,
      ...pool.where((t) => t.id != picked.id),
    ];
    widget.onPlayTrack(picked, queue);
  }

  void _openCollection(BuildContext context, YtmHomeCardItem item) {
    if (widget.onOpenCollection != null) {
      widget.onOpenCollection!(item);
      return;
    }
    unawaited(
      YtmCollectionSheet.show(
        context,
        item: item,
        onTrackMore: widget.onOpenTrackOptions,
      ),
    );
  }

  ({IconData? icon, String? label, Color? accent}) _cleanCardBadge(
    MediaTrack track,
    BuildContext context,
    bool showTrackIndicators,
  ) {
    if (!showTrackIndicators) {
      return (icon: null, label: null, accent: null);
    }
    final spec = minxTrackBadgeSpec(track, context);
    if (spec.label == 'Stream') {
      return (icon: null, label: null, accent: null);
    }
    return (icon: spec.icon, label: spec.label, accent: spec.accent);
  }

  List<_HomeShelfEntry> _planShelves(List<MusicShelf> shelves) {
    final planned = <_HomeShelfEntry>[];
    var lastWasListCard = false;

    for (final shelf in shelves) {
      final hasRichItems = shelf.items.isNotEmpty &&
          shelf.items.any(
            (i) =>
                i.isBrowsableCollection ||
                i.isLandscape ||
                i.kind == YtmHomeItemKind.video,
          );

      if (shelf.layout == YtmShelfLayout.quickPicksColumns &&
          shelf.tracks.length >= 4) {
        planned.add((shelf: shelf, mode: _HomeShelfMode.quickPicksPager));
        lastWasListCard = true;
        continue;
      }

      if (hasRichItems) {
        planned.add((shelf: shelf, mode: _HomeShelfMode.richItemsCarousel));
        lastWasListCard = false;
        continue;
      }

      if (shelf.tracks.isEmpty) continue;

      if (lastWasListCard) {
        planned.add((shelf: shelf, mode: _HomeShelfMode.trackCarousel));
        lastWasListCard = false;
      } else {
        planned.add((shelf: shelf, mode: _HomeShelfMode.groupedList));
        lastWasListCard = true;
      }
    }

    return planned;
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion = ref.watch(
      appSettingsProvider.select((s) => s.reduceMotion),
    );
    final showTrackIndicators = !ref.watch(
      appSettingsProvider.select((s) => s.miscHideHomeTrackIndicators),
    );
    final hiddenYtRegions = ref.watch(
      appSettingsProvider.select((s) => s.hiddenYtRegions),
    );
    final hiddenYtKeywords = ref.watch(
      appSettingsProvider.select((s) => s.hiddenYtKeywords),
    );
    final selectedGenreId = ref.watch(homeSelectedGenreProvider);
    final selectedYtmChip = ref.watch(ytmSelectedHomeChipProvider);
    final haptics = ref.watch(
      appSettingsProvider.select((s) => s.hapticsEnabled),
    );
    final bottomInset = MinxPalette.bottomScrollClearance(context);
    final dark = MinxPalette.isDark(context);
    final expressive = MinxPalette.isExpressive(context);
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);

    final liveYtmChips = (!widget.offlineMode && !_isSoundCloud)
        ? (widget.feedAsync.valueOrNull?.ytmHomeChips ?? const <YtmHomeChip>[])
        : const <YtmHomeChip>[];
    final genres = HomeGenreSpec.forSource(widget.preferredSource);

    final filterRailHeight = 46.0 + ((textScale - 1.0).clamp(0.0, 0.5) * 14.0);

    return ColoredBox(
      color: expressive ? Colors.transparent : MinxPalette.canvas(context),
      child: Column(
        children: [
          // 1. Pinned borderless header
          RepaintBoundary(
            child: MinxGlassHeader(
              key: const Key('minx_home_header'),
              padding: const EdgeInsets.fromLTRB(20, 10, 16, 8),
              leading: const OrcaWordmark(
                child: SplashHomeLogo(logoKey: Key('minx_home_skift_logo')),
              ),
              badge: widget.offlineMode
                  ? MinxFidelityBadge(
                      label: 'Offline',
                      icon: Icons.cloud_off_rounded,
                      accent: dark
                          ? const Color(0xFFDFB885)
                          : const Color(0xFF9E753E),
                      filled: true,
                    )
                  : null,
              actions: [
                MinxGlassIconButton(
                  key: const Key('minx_home_search_btn'),
                  icon: Icons.search_rounded,
                  tooltip: 'Search',
                  size: 38,
                  iconSize: 22,
                  transparent: true,
                  onTap: () => YtmSearchScreen.open(context),
                ),
                MinxGlassIconButton(
                  key: const Key('minx_home_profile_btn'),
                  icon: Icons.person_outline_rounded,
                  iconWidget: const _MinxProfileAvatarBadge(),
                  tooltip: 'Account & Settings',
                  size: 38,
                  transparent: true,
                  onTap: widget.onOpenProfile,
                ),
              ],
            ),
          ),

          // 2. Lightweight mood / genre filter rail (zero ShaderMask saveLayer)
          if (!widget.offlineMode)
            SplashReveal(
              child: SizedBox(
                height: filterRailHeight,
                child: ListView.separated(
                  primary: false,
                  scrollDirection: Axis.horizontal,
                  physics: SkiftScrollPhysics.horizontal,
                  addAutomaticKeepAlives: false,
                  padding: const EdgeInsets.fromLTRB(20, 2, 20, 8),
                  itemCount: (liveYtmChips.isNotEmpty
                          ? liveYtmChips.length
                          : genres.length) +
                      1,
                  separatorBuilder: (_, __) => const SizedBox(width: 8),
                  itemBuilder: (context, index) {
                    final isAll = index == 0;
                    if (liveYtmChips.isNotEmpty) {
                      final chip = isAll ? null : liveYtmChips[index - 1];
                      final active = isAll
                          ? (selectedYtmChip == null && selectedGenreId == null)
                          : selectedYtmChip?.params == chip!.params;
                      return Center(
                        child: MinxGlassPill(
                          label: isAll ? 'All' : chip!.label,
                          selected: active,
                          onTap: () {
                            if (haptics) HapticFeedback.selectionClick();
                            ref.read(homeSelectedGenreProvider.notifier).state =
                                null;
                            ref
                                .read(ytmSelectedHomeChipProvider.notifier)
                                .state = (isAll || active) ? null : chip;
                          },
                        ),
                      );
                    }
                    final genre = isAll ? null : genres[index - 1];
                    final active = isAll
                        ? (selectedGenreId == null && selectedYtmChip == null)
                        : selectedGenreId == genre!.id;
                    return Center(
                      child: MinxGlassPill(
                        label: isAll ? 'All' : genre!.label,
                        selected: active,
                        onTap: () {
                          if (haptics) HapticFeedback.selectionClick();
                          ref.read(ytmSelectedHomeChipProvider.notifier).state =
                              null;
                          ref.read(homeSelectedGenreProvider.notifier).state =
                              (isAll || active) ? null : genre!.id;
                        },
                      ),
                    );
                  },
                ),
              ),
            ),

          // Scroll-reactive hairline driven solely by ValueNotifier (zero rebuilds)
          ValueListenableBuilder<double>(
            valueListenable: _headerDividerOpacity,
            builder: (context, opacity, child) {
              if (opacity <= 0.01) return const SizedBox(height: 0.65);
              return Opacity(opacity: opacity, child: child);
            },
            child: Container(
              height: 0.65,
              color: MinxPalette.separator(context),
            ),
          ),

          // 3. High-FPS lazy CustomScrollView (no AnimatedSwitcher opacity wrapper)
          SplashReveal.feed(
            child: HomeRefreshIndicator(
              key: const Key('home_feed_refresh_indicator'),
              offline: widget.offlineMode,
              reduceMotion: reduceMotion,
              onRefresh: widget.onRefresh,
              child: CustomScrollView(
                controller: widget.scrollController,
                primary: false,
                scrollCacheExtent: const ScrollCacheExtent.pixels(420),
                physics: SkiftScrollPhysics.vertical,
                slivers: [
                  if (widget.activeGenre != null &&
                      widget.genreTracksAsync != null)
                    ..._buildGenreFilterSlivers(
                      context,
                      reduceMotion,
                      showTrackIndicators,
                    )
                  else if (widget.activeYtmChip != null &&
                      widget.ytmChipFeedAsync != null)
                    ..._buildChipFeedSlivers(
                      context,
                      reduceMotion,
                      showTrackIndicators,
                      hiddenYtRegions,
                      hiddenYtKeywords,
                    )
                  else
                    ..._buildMainFeedSlivers(
                      context,
                      reduceMotion,
                      showTrackIndicators,
                      hiddenYtRegions,
                      hiddenYtKeywords,
                    ),
                  SliverToBoxAdapter(child: SizedBox(height: bottomInset)),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _buildGenreFilterSlivers(
    BuildContext context,
    bool reduceMotion,
    bool showTrackIndicators,
  ) {
    final async = widget.genreTracksAsync!;
    return [
      SliverToBoxAdapter(
        child: MinxSectionHeader(
          title: widget.activeGenre!.label,
          subtitle: _isSoundCloud
              ? null
              : 'Curated ${widget.preferredSource.label} picks',
          actionLabel: 'Reset',
          onAction: () {
            ref.read(homeSelectedGenreProvider.notifier).state = null;
          },
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 10),
        ),
      ),
      SliverToBoxAdapter(
        child: SkiftSkeletonHandoff(
          isLoading: async.isLoading && !async.hasValue,
          reduceMotion: reduceMotion,
          skeleton: _MRHomeSkeleton(reduceMotion: reduceMotion),
          child: async.when(
            loading: () => const SizedBox.shrink(),
            error: (_, __) => _MREmptyCard(
              icon: Icons.wifi_off_rounded,
              title: 'Unable to load ${widget.activeGenre!.label}',
              subtitle: 'Pull down to refresh and try again.',
              actionLabel: 'Retry',
              onAction: widget.onRetryOnline,
            ),
            data: (tracks) {
              if (tracks.isEmpty) {
                return const _MREmptyCard(
                  icon: Icons.music_note_rounded,
                  title: 'No tracks found',
                  subtitle: 'Try another genre pill or refresh the feed.',
                );
              }
              return Padding(
                padding: const EdgeInsets.fromLTRB(20, 2, 20, 0),
                child: RepaintBoundary(
                  child: Column(
                    children: [
                      _MinxFilterActionBar(
                        onPlayAll: () =>
                            widget.onPlayTrack(tracks.first, tracks),
                        onShuffle: () => _triggerShuffle(tracks),
                      ),
                      const SizedBox(height: 12),
                      MinxGroupedCard(
                        dividerIndent: 72,
                        children: [
                          for (final t in tracks)
                            MinxMediaRow(
                              coverBuilder: _shuffleCover(t.id),
                              track: t,
                              showBadge: showTrackIndicators,
                              hideGenericStreamBadge: true,
                              isActive: widget.activeTrackId == t.id,
                              isPlaying: widget.activeTrackId == t.id &&
                                  widget.isPlaying,
                              onTap: () => widget.onPlayTrack(t, tracks),
                              onMore: () =>
                                  widget.onOpenTrackOptions(t, tracks),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ),
    ];
  }

  List<Widget> _buildChipFeedSlivers(
    BuildContext context,
    bool reduceMotion,
    bool showTrackIndicators,
    Set<String> hiddenYtRegions,
    List<String> hiddenYtKeywords,
  ) {
    final async = widget.ytmChipFeedAsync!;
    return [
      SliverToBoxAdapter(
        child: MinxSectionHeader(
          title: widget.activeYtmChip!.label,
          subtitle: 'Curated mood mix',
          actionLabel: 'Reset',
          onAction: () {
            ref.read(ytmSelectedHomeChipProvider.notifier).state = null;
          },
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 6),
        ),
      ),
      async.when(
        loading: () => SliverToBoxAdapter(
          child: _MRHomeSkeleton(reduceMotion: reduceMotion),
        ),
        error: (_, __) => SliverToBoxAdapter(
          child: _MREmptyCard(
            icon: Icons.cloud_off_rounded,
            title: 'Mood feed unavailable',
            subtitle: 'Check your connection or retry.',
            actionLabel: 'Retry',
            onAction: widget.onRetryOnline,
          ),
        ),
        data: (chipFeed) {
          final visibleShelves = chipFeed.shelves
              .map(
                (s) => filterYtmShelf(
                  s,
                  hiddenRegionIds: hiddenYtRegions,
                  customKeywords: hiddenYtKeywords,
                ),
              )
              .where((s) => s.hasContent)
              .toList(growable: false);
          if (visibleShelves.isEmpty) {
            return const SliverToBoxAdapter(
              child: _MREmptyCard(
                icon: Icons.music_note_rounded,
                title: 'No picks in this mood yet',
                subtitle: 'Switch back to All or try another mood filter.',
              ),
            );
          }
          final entries = _planShelves(visibleShelves);
          return SliverSkeletonReveal(
            reduceMotion: reduceMotion,
            sliver: SliverList.builder(
              addAutomaticKeepAlives: false,
              addRepaintBoundaries: true,
              itemCount: entries.length,
              itemBuilder: (context, idx) =>
                  _buildShelfEntry(context, entries[idx], showTrackIndicators),
            ),
          );
        },
      ),
    ];
  }

  List<Widget> _buildMainFeedSlivers(
    BuildContext context,
    bool reduceMotion,
    bool showTrackIndicators,
    Set<String> hiddenYtRegions,
    List<String> hiddenYtKeywords,
  ) {
    return widget.feedAsync.when(
      loading: () => [
        SliverToBoxAdapter(
          child: _MRHomeSkeleton(reduceMotion: reduceMotion),
        ),
      ],
      error: (_, __) => [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.only(top: 24),
            child: _MREmptyCard(
              icon: Icons.wifi_off_rounded,
              title: widget.offlineMode
                  ? 'Local crate is empty'
                  : 'Feed unavailable',
              subtitle: widget.offlineMode
                  ? 'Add local tracks or download music to listen offline.'
                  : 'Could not reach ${widget.preferredSource.displayName} right now.',
              actionLabel: widget.offlineMode ? null : 'Retry',
              onAction: widget.offlineMode ? null : widget.onRetryOnline,
            ),
          ),
        ),
      ],
      data: (feed) {
        final width = MediaQuery.sizeOf(context).width;
        final quickColumns = width >= 680 ? 3 : 2;
        final maxQuickTracks = (quickColumns * 3) - 1;

        final recentFirstId = widget.liveRecentTracks.isNotEmpty
            ? widget.liveRecentTracks.first.id
            : null;
        final loadedFirstId = widget.loadedTracks.isNotEmpty
            ? widget.loadedTracks.first.id
            : null;
        final quickValid =
            identical(_quickRecentRef, widget.liveRecentTracks) &&
                _quickRecentLen == widget.liveRecentTracks.length &&
                _quickRecentFirstId == recentFirstId &&
                identical(_quickLoadedRef, widget.loadedTracks) &&
                _quickLoadedLen == widget.loadedTracks.length &&
                _quickLoadedFirstId == loadedFirstId &&
                _quickColsKey == quickColumns;
        final List<MediaTrack> dedupQuick;
        if (quickValid) {
          dedupQuick = _cachedDedupQuick;
        } else {
          final quickTracks = <MediaTrack>[
            ...widget.liveRecentTracks,
            ...widget.loadedTracks,
          ];
          final seenQuick = <String>{};
          final built = <MediaTrack>[];
          for (final t in quickTracks) {
            if (seenQuick.add(t.id)) built.add(t);
            if (built.length >= maxQuickTracks) break;
          }
          // Keep multi-row grids symmetrical (no lone orphan tile on last row)
          final totalTiles = 1 + built.length;
          if (totalTiles > quickColumns && totalTiles % quickColumns != 0) {
            final trim = totalTiles % quickColumns;
            if (built.length - trim >= quickColumns - 1) {
              built.removeRange(built.length - trim, built.length);
            }
          }
          _quickRecentRef = widget.liveRecentTracks;
          _quickRecentLen = widget.liveRecentTracks.length;
          _quickRecentFirstId = recentFirstId;
          _quickLoadedRef = widget.loadedTracks;
          _quickLoadedLen = widget.loadedTracks.length;
          _quickLoadedFirstId = loadedFirstId;
          _quickColsKey = quickColumns;
          _cachedDedupQuick = built;
          dedupQuick = built;
        }

        final shelvesValid = identical(_shelvesFeedRef, feed) &&
            identical(_shelvesExtraRef, widget.extraYtmShelves) &&
            _shelvesExtraLen == widget.extraYtmShelves.length &&
            _shelvesOffline == widget.offlineMode &&
            _shelvesSource == widget.preferredSource &&
            identical(_shelvesHiddenRegionsRef, hiddenYtRegions) &&
            _shelvesHiddenRegionsLen == hiddenYtRegions.length &&
            identical(_shelvesHiddenKeywordsRef, hiddenYtKeywords) &&
            _shelvesHiddenKeywordsLen == hiddenYtKeywords.length &&
            _cachedPlannedShelves != null;

        final List<MusicShelf> shelves;
        final plannedShelves = shelvesValid
            ? _cachedPlannedShelves!
            : () {
                final rawShelves = <MusicShelf>[
                  if (widget.preferredSource ==
                      PreferredSoundSource.soundCloud) ...[
                    if (feed.soundCloudTrending.isNotEmpty)
                      MusicShelf(
                        title: 'Trending on SoundCloud',
                        subtitle: 'Live charts',
                        tracks: feed.soundCloudTrending,
                      ),
                    ...feed.soundCloudShelves,
                  ] else ...[
                    ...feed.ytmShelves.map(
                      (s) => filterYtmShelf(
                        s,
                        hiddenRegionIds: hiddenYtRegions,
                        customKeywords: hiddenYtKeywords,
                      ),
                    ),
                    if (!widget.offlineMode)
                      ...widget.extraYtmShelves.map(
                        (s) => filterYtmShelf(
                          s,
                          hiddenRegionIds: hiddenYtRegions,
                          customKeywords: hiddenYtKeywords,
                        ),
                      ),
                  ],
                  if (feed.serverVaultTracks.isNotEmpty)
                    MusicShelf(
                      title: 'Skift Vault',
                      subtitle: 'Cloud collection',
                      tracks: feed.serverVaultTracks,
                    ),
                ];
                final filtered = rawShelves
                    .where((s) => s.hasContent)
                    .toList(growable: false);
                final planned = _planShelves(filtered);
                _shelvesFeedRef = feed;
                _shelvesExtraRef = widget.extraYtmShelves;
                _shelvesExtraLen = widget.extraYtmShelves.length;
                _shelvesOffline = widget.offlineMode;
                _shelvesSource = widget.preferredSource;
                _shelvesHiddenRegionsRef = hiddenYtRegions;
                _shelvesHiddenRegionsLen = hiddenYtRegions.length;
                _shelvesHiddenKeywordsRef = hiddenYtKeywords;
                _shelvesHiddenKeywordsLen = hiddenYtKeywords.length;
                _cachedFilteredShelves = filtered;
                _cachedPlannedShelves = planned;
                return planned;
              }();
        shelves = _cachedFilteredShelves;

        final discoveryPool = widget.loadedTracks.isNotEmpty
            ? widget.loadedTracks
            : (dedupQuick.isNotEmpty
                ? dedupQuick
                : (shelves.isNotEmpty ? shelves.first.tracks : <MediaTrack>[]));

        final textScale = MediaQuery.textScalerOf(context).scale(1.0);
        final quickTileHeight =
            64.0 + ((textScale - 1.0).clamp(0.0, 0.5) * 14.0);
        final quickRows = ((1 + dedupQuick.length) / quickColumns).ceil();
        final effectiveLikedCount =
            widget.likedCount ?? widget.favorites.length;

        final expressive = MinxPalette.isExpressive(context);
        Widget quickTile(int index) {
          if (index == 0) {
            return _MRQuickTile(
              key: const Key('minx_home_liked_tile'),
              title: 'Liked Songs',
              subtitle: effectiveLikedCount == 0
                  ? 'Your favorites'
                  : '$effectiveLikedCount saved',
              icon: Icons.favorite_rounded,
              accent: MinxPalette.useExpressiveIcons(context)
                  ? (MinxPalette.isDark(context)
                      ? const Color(0xFFE598AC)
                      : const Color(0xFFB8546E))
                  : MinxPalette.liveAccent(context),
              onTap: widget.onOpenLiked,
            );
          }
          final t = dedupQuick[index - 1];
          if (expressive) {
            final queue =
                widget.loadedTracks.isEmpty ? dedupQuick : widget.loadedTracks;
            return MinxMediaRow(
              track: t,
              coverSize: 40,
              isActive: widget.activeTrackId == t.id,
              isPlaying: widget.activeTrackId == t.id && widget.isPlaying,
              showBadge: showTrackIndicators,
              hideGenericStreamBadge: true,
              trailing: t.durationSec > 0
                  ? Text(
                      t.formattedDuration,
                      style: TextStyle(
                        fontSize: 12,
                        color: MinxPalette.secondaryLabel(context),
                      ),
                    )
                  : null,
              onTap: () => widget.onPlayTrack(t, queue),
              onMore: () => widget.onOpenTrackOptions(t, queue),
              onLongPress: () => widget.onOpenTrackOptions(t, queue),
            );
          }
          return _MRQuickTrackTile(
            track: t,
            isActive: widget.activeTrackId == t.id,
            isPlaying: widget.activeTrackId == t.id && widget.isPlaying,
            onTap: () => widget.onPlayTrack(
              t,
              widget.loadedTracks.isEmpty ? dedupQuick : widget.loadedTracks,
            ),
            onLongPress: () => widget.onOpenTrackOptions(
              t,
              widget.loadedTracks.isEmpty ? dedupQuick : widget.loadedTracks,
            ),
          );
        }

        return [
          // 1. Sleek compact Instant Discovery Strip (Shuffle Mix + Surprise Me)
          if (discoveryPool.isNotEmpty)
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 4),
              sliver: SliverToBoxAdapter(
                child: RepaintBoundary(
                  child: _MinxInstantDiscoveryStrip(
                    key: const Key('minx_home_action_deck'),
                    trackCount: discoveryPool.length,
                    offlineMode: widget.offlineMode,
                    onShuffleMix: () => _triggerShuffle(discoveryPool),
                    onSurpriseMe: () => _triggerSurprise(discoveryPool),
                  ),
                ),
              ),
            ),

          if (expressive && discoveryPool.isNotEmpty)
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
              sliver: SliverToBoxAdapter(
                child: _FeaturedMix(
                  key: ValueKey(
                    CoverColorExtractor.cacheKeyFor(discoveryPool.first),
                  ),
                  track: discoveryPool.first,
                  onPlay: () =>
                      widget.onPlayTrack(discoveryPool.first, discoveryPool),
                  onMore: () => widget.onOpenTrackOptions(
                    discoveryPool.first,
                    discoveryPool,
                  ),
                ),
              ),
            ),
          SliverToBoxAdapter(
            child: MinxSectionHeader(
              title: expressive ? 'Quick play' : 'Quick Access',
              subtitle: expressive
                  ? null
                  : widget.offlineMode
                      ? 'Available offline'
                      : _isSoundCloud
                          ? null
                          : widget.liveRecentTracks.isNotEmpty
                              ? 'Pick up where you left off'
                              : 'Instant shortcuts',
              padding: EdgeInsets.fromLTRB(
                20,
                discoveryPool.isNotEmpty ? 16 : 12,
                20,
                10,
              ),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            sliver: SliverToBoxAdapter(
              child: expressive
                  ? MinxGroupedCard(
                      key: const Key('expressive_quick_play'),
                      showDividers: false,
                      padding: const EdgeInsets.all(4),
                      children: List.generate(1 + dedupQuick.length, quickTile),
                    )
                  : SizedBox(
                      height:
                          quickRows * quickTileHeight + (quickRows - 1) * 10,
                      child: HomeCardBurst(
                        load: widget.cardLoad,
                        reduceMotion: reduceMotion,
                        child: HomeCardGrid(
                          columns: quickColumns,
                          firstTrackIndex: 1, // Liked Songs occupies slot zero.
                          gap: 10,
                          children:
                              List.generate(1 + dedupQuick.length, quickTile),
                        ),
                      ),
                    ),
            ),
          ),

          // 3. Recently Played horizontal gallery rail
          if (widget.liveRecentTracks.isNotEmpty)
            SliverToBoxAdapter(
              child: RepaintBoundary(
                child: _buildRecentRail(context, showTrackIndicators),
              ),
            ),

          // 4. Lazy editorial feed shelves (built only as scrolled into view)
          if (plannedShelves.isNotEmpty)
            SliverList.builder(
              addAutomaticKeepAlives: false,
              addRepaintBoundaries: true,
              itemCount: plannedShelves.length,
              itemBuilder: (context, idx) => _buildShelfEntry(
                context,
                plannedShelves[idx],
                showTrackIndicators,
              ),
            ),

          // 5. Subtle infinite scroll pill
          if (widget.loadingMoreYtmShelves)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 20),
                child: Center(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: MinxPalette.groupedSurface(context),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: MinxPalette.glassBorder(context),
                        width: 0.7,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: MinxPalette.secondaryLabel(context),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          'Loading more',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: MinxPalette.secondaryLabel(context),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),

          if (shelves.isEmpty && widget.liveRecentTracks.isEmpty)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.only(top: 16),
                child: _MREmptyCard(
                  icon: Icons.queue_music_rounded,
                  title: 'Nothing queued yet',
                  subtitle: widget.offlineMode
                      ? 'Import audio files from Library → Local Files to get started.'
                      : 'Pull down to refresh your live catalog.',
                  actionLabel: widget.offlineMode ? null : 'Refresh',
                  onAction: widget.offlineMode ? null : widget.onRetryOnline,
                ),
              ),
            ),
        ]
            .map(
              (sliver) => SliverSkeletonReveal(
                reduceMotion: reduceMotion,
                sliver: sliver,
              ),
            )
            .toList(growable: false);
      },
    );
  }

  bool get _isSoundCloud =>
      !widget.offlineMode &&
      widget.preferredSource == PreferredSoundSource.soundCloud;

  String? _shelfSubtitle(MusicShelf shelf, {String? fallback}) {
    if (_isSoundCloud) return null;
    return shelf.subtitle.isNotEmpty ? shelf.subtitle : fallback;
  }

  Widget _buildShelfEntry(
    BuildContext context,
    _HomeShelfEntry entry,
    bool showTrackIndicators,
  ) {
    return switch (entry.mode) {
      _HomeShelfMode.quickPicksPager => _buildQuickPicksPager(
          context,
          entry.shelf,
          showTrackIndicators: showTrackIndicators,
        ),
      _HomeShelfMode.richItemsCarousel => _buildRichItemsCarousel(
          context,
          entry.shelf,
          showTrackIndicators: showTrackIndicators,
        ),
      _HomeShelfMode.trackCarousel => _buildShelfBlock(
          context,
          entry.shelf,
          showTrackIndicators,
        ),
      _HomeShelfMode.groupedList => _buildGroupedShelfList(
          context,
          entry.shelf,
          showTrackIndicators,
        ),
    };
  }

  Widget _buildRecentRail(
    BuildContext context,
    bool showTrackIndicators,
  ) {
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    const cardWidth = 152.0;
    final railHeight =
        cardWidth + 52.0 + ((textScale - 1.0).clamp(0.0, 0.5) * 18.0);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        MinxSectionHeader(
          title: 'Recently Played',
          actionLabel: widget.liveRecentTracks.length > 1 ? 'Play all' : null,
          onAction: widget.liveRecentTracks.length > 1
              ? () => widget.onPlayTrack(
                    widget.liveRecentTracks.first,
                    widget.liveRecentTracks,
                  )
              : null,
          padding: const EdgeInsets.fromLTRB(20, 24, 20, 12),
        ),
        SizedBox(
          height: railHeight,
          child: ListView.builder(
            primary: false,
            scrollDirection: Axis.horizontal,
            physics: SkiftScrollPhysics.horizontal,
            scrollCacheExtent: const ScrollCacheExtent.pixels(260),
            addAutomaticKeepAlives: false,
            padding: const EdgeInsets.fromLTRB(20, 0, 6, 0),
            itemExtent: cardWidth + 14.0,
            itemCount: widget.liveRecentTracks.length.clamp(0, 16),
            itemBuilder: (context, idx) {
              final t = widget.liveRecentTracks[idx];
              final badge = _cleanCardBadge(t, context, showTrackIndicators);
              return Padding(
                padding: const EdgeInsets.only(right: 14),
                child: RepaintBoundary(
                  child: MinxMediaCard(
                    coverBuilder: _shuffleCover(t.id),
                    width: cardWidth,
                    title: context.musicTitle(t.title),
                    subtitle: context.musicArtist(t.artist),
                    badgeText: badge.label,
                    badgeIcon: badge.icon,
                    badgeAccent: badge.accent,
                    isActive: widget.activeTrackId == t.id,
                    isPlaying: widget.activeTrackId == t.id && widget.isPlaying,
                    artwork: TrackArtwork(
                      imageUrl: t.effectiveArtwork,
                      localPath: t.localCoverPath,
                      seed: t.accentSeed,
                      size: cardWidth,
                      radius: 0,
                      isLive: t.isLive,
                      fallbackVideoId: t.videoId ?? '',
                    ),
                    onTap: () => widget.onPlayTrack(t, widget.liveRecentTracks),
                    onLongPress: () =>
                        widget.onOpenTrackOptions(t, widget.liveRecentTracks),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildQuickPicksPager(
    BuildContext context,
    MusicShelf shelf, {
    required bool showTrackIndicators,
  }) {
    final tracks = shelf.tracks;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        MinxSectionHeader(
          title: shelf.title,
          subtitle: _shelfSubtitle(shelf, fallback: '${tracks.length} tracks'),
          actionLabel: 'Play all',
          onAction: () => widget.onPlayTrack(tracks.first, tracks),
          padding: const EdgeInsets.fromLTRB(20, 24, 20, 12),
        ),
        _MinxQuickPicksPager(
          tracks: tracks,
          activeTrackId: widget.activeTrackId,
          isPlaying: widget.isPlaying,
          showTrackIndicators: showTrackIndicators,
          onPlayTrack: (t) => widget.onPlayTrack(t, tracks),
          onMore: (t) => widget.onOpenTrackOptions(t, tracks),
        ),
      ],
    );
  }

  Widget _buildRichItemsCarousel(
    BuildContext context,
    MusicShelf shelf, {
    required bool showTrackIndicators,
  }) {
    final items = shelf.items;
    final playableQueue = <MediaTrack>[
      for (final item in items)
        if (item.track != null) item.track!,
    ];
    final hasLandscape = items.any(
      (i) => i.isLandscape || i.kind == YtmHomeItemKind.video,
    );
    final allArtists = items.every((i) => i.kind == YtmHomeItemKind.artist);
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final extraText = (textScale - 1.0).clamp(0.0, 0.5) * 18.0;
    final railHeight = allArtists
        ? (136.0 + 54.0 + extraText)
        : (hasLandscape
            ? (132.0 + 58.0 + extraText)
            : (152.0 + 54.0 + extraText));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        MinxSectionHeader(
          title: shelf.title,
          subtitle: _shelfSubtitle(shelf),
          actionLabel: playableQueue.isNotEmpty ? 'Play all' : null,
          onAction: playableQueue.isNotEmpty
              ? () => widget.onPlayTrack(playableQueue.first, playableQueue)
              : null,
          padding: const EdgeInsets.fromLTRB(20, 24, 20, 12),
        ),
        SizedBox(
          height: railHeight,
          child: ListView.separated(
            primary: false,
            scrollDirection: Axis.horizontal,
            physics: SkiftScrollPhysics.horizontal,
            scrollCacheExtent: const ScrollCacheExtent.pixels(260),
            addAutomaticKeepAlives: false,
            padding: const EdgeInsets.symmetric(horizontal: 20),
            itemCount: items.length.clamp(0, 18),
            separatorBuilder: (_, __) => const SizedBox(width: 14),
            itemBuilder: (context, idx) {
              final item = items[idx];
              if (item.kind == YtmHomeItemKind.artist) {
                return _MinxArtistCircleCard(
                  item: item,
                  onTap: () => _openCollection(context, item),
                );
              }
              if (item.isLandscape || item.kind == YtmHomeItemKind.video) {
                final track = item.track;
                return _MinxVideoWideCard(
                  item: item,
                  isActive: track != null && widget.activeTrackId == track.id,
                  isPlaying: track != null &&
                      widget.activeTrackId == track.id &&
                      widget.isPlaying,
                  onTap: () {
                    if (track != null) {
                      widget.onPlayTrack(
                        track,
                        playableQueue.isEmpty ? [track] : playableQueue,
                      );
                    } else {
                      _openCollection(context, item);
                    }
                  },
                  onLongPress: track == null
                      ? null
                      : () => widget.onOpenTrackOptions(
                            track,
                            playableQueue.isEmpty ? [track] : playableQueue,
                          ),
                );
              }
              final track = item.track;
              final badge = track != null
                  ? _cleanCardBadge(track, context, showTrackIndicators)
                  : (
                      icon: item.kind == YtmHomeItemKind.album
                          ? Icons.album_rounded
                          : Icons.queue_music_rounded,
                      label: item.kind == YtmHomeItemKind.album
                          ? 'Album'
                          : 'Playlist',
                      accent: null,
                    );
              return MinxMediaCard(
                coverBuilder: _shuffleCover(
                  item.isBrowsableCollection ? null : track?.id,
                ),
                width: 152,
                title: item.track == null
                    ? item.title
                    : context.musicTitle(item.title),
                subtitle: item.subtitle.isNotEmpty
                    ? (item.track == null
                        ? item.subtitle
                        : context.musicArtist(item.subtitle))
                    : item.badgeLabel,
                badgeText: showTrackIndicators ? badge.label : null,
                badgeIcon: showTrackIndicators ? badge.icon : null,
                badgeAccent: badge.accent,
                isActive: track != null && widget.activeTrackId == track.id,
                isPlaying: track != null &&
                    widget.activeTrackId == track.id &&
                    widget.isPlaying,
                artwork: TrackArtwork(
                  imageUrl: item.artworkUrl,
                  localPath: item.effectiveLocalCoverPath,
                  seed: item.id.hashCode,
                  size: 152,
                  radius: 0,
                  fallbackVideoId: item.videoId,
                ),
                onTap: () {
                  if (item.isBrowsableCollection || track == null) {
                    _openCollection(context, item);
                  } else {
                    widget.onPlayTrack(
                      track,
                      playableQueue.isEmpty ? [track] : playableQueue,
                    );
                  }
                },
                onLongPress: track == null
                    ? null
                    : () => widget.onOpenTrackOptions(
                          track,
                          playableQueue.isEmpty ? [track] : playableQueue,
                        ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildShelfBlock(
    BuildContext context,
    MusicShelf shelf,
    bool showTrackIndicators,
  ) {
    final tracks = shelf.tracks;
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    const cardWidth = 152.0;
    final railHeight =
        cardWidth + 52.0 + ((textScale - 1.0).clamp(0.0, 0.5) * 18.0);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        MinxSectionHeader(
          title: shelf.title,
          subtitle: _shelfSubtitle(shelf, fallback: '${tracks.length} tracks'),
          actionLabel: 'Play all',
          onAction: () => widget.onPlayTrack(tracks.first, tracks),
          padding: const EdgeInsets.fromLTRB(20, 24, 20, 12),
        ),
        SizedBox(
          height: railHeight,
          child: ListView.builder(
            primary: false,
            scrollDirection: Axis.horizontal,
            physics: SkiftScrollPhysics.horizontal,
            scrollCacheExtent: const ScrollCacheExtent.pixels(260),
            addAutomaticKeepAlives: false,
            padding: const EdgeInsets.fromLTRB(20, 0, 6, 0),
            itemExtent: cardWidth + 14.0,
            itemCount: tracks.length.clamp(0, 18),
            itemBuilder: (context, idx) {
              final t = tracks[idx];
              final badge = _cleanCardBadge(t, context, showTrackIndicators);
              return Padding(
                padding: const EdgeInsets.only(right: 14),
                child: RepaintBoundary(
                  child: MinxMediaCard(
                    coverBuilder: _shuffleCover(t.id),
                    width: cardWidth,
                    title: context.musicTitle(t.title),
                    subtitle: context.musicArtist(t.artist),
                    badgeText: badge.label,
                    badgeIcon: badge.icon,
                    badgeAccent: badge.accent,
                    isActive: widget.activeTrackId == t.id,
                    isPlaying: widget.activeTrackId == t.id && widget.isPlaying,
                    artwork: TrackArtwork(
                      imageUrl: t.effectiveArtwork,
                      localPath: t.localCoverPath,
                      seed: t.accentSeed,
                      size: cardWidth,
                      radius: 0,
                      isLive: t.isLive,
                      fallbackVideoId: t.videoId ?? '',
                    ),
                    onTap: () => widget.onPlayTrack(t, tracks),
                    onLongPress: () => widget.onOpenTrackOptions(t, tracks),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildGroupedShelfList(
    BuildContext context,
    MusicShelf shelf,
    bool showTrackIndicators,
  ) {
    final preview = shelf.tracks.take(5).toList(growable: false);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          MinxSectionHeader(
            title: shelf.title,
            subtitle: _shelfSubtitle(shelf),
            actionLabel: 'Play all',
            onAction: () =>
                widget.onPlayTrack(shelf.tracks.first, shelf.tracks),
            padding: const EdgeInsets.fromLTRB(0, 24, 0, 12),
          ),
          MinxGroupedCard(
            dividerIndent: 72,
            children: [
              for (final t in preview)
                MinxMediaRow(
                  coverBuilder: _shuffleCover(t.id),
                  track: t,
                  showBadge: showTrackIndicators,
                  hideGenericStreamBadge: true,
                  isActive: widget.activeTrackId == t.id,
                  isPlaying: widget.activeTrackId == t.id && widget.isPlaying,
                  onTap: () => widget.onPlayTrack(t, shelf.tracks),
                  onMore: () => widget.onOpenTrackOptions(t, shelf.tracks),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Compact, zero-overhead Instant Discovery Strip (`Shuffle Mix` + `Surprise Me`)
/// giving instant one-tap radio/mix playback without repeating tracks already
/// visible in Quick Access, Recently Played, or the Mini-Player.
class _MinxInstantDiscoveryStrip extends StatelessWidget {
  const _MinxInstantDiscoveryStrip({
    required this.trackCount,
    required this.offlineMode,
    required this.onShuffleMix,
    required this.onSurpriseMe,
    super.key,
  });

  final int trackCount;
  final bool offlineMode;
  final VoidCallback onShuffleMix;
  final VoidCallback onSurpriseMe;

  @override
  Widget build(BuildContext context) {
    final expressive = MinxPalette.isExpressive(context);
    final dark = MinxPalette.isDark(context);
    if (expressive) {
      final hour = DateTime.now().hour;
      final greeting = hour < 12
          ? 'Rise and shine'
          : hour < 18
              ? 'Good afternoon'
              : 'Good evening';
      return Row(
        children: [
          Expanded(
            child: Text(
              greeting,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 24,
                height: 1.1,
                fontWeight: FontWeight.w800,
                letterSpacing: -.65,
                color: MinxPalette.label(context),
              ),
            ),
          ),
          const SizedBox(width: 8),
          IconButton.filledTonal(
            key: const Key('minx_home_shuffle_mix_btn'),
            tooltip: 'Shuffle Mix',
            icon: const Icon(Icons.shuffle_rounded),
            onPressed: onShuffleMix,
          ),
          const SizedBox(width: 4),
          IconButton.filledTonal(
            key: const Key('minx_home_surprise_btn'),
            tooltip: 'Surprise Me',
            icon: const Icon(Icons.auto_awesome_rounded),
            onPressed: onSurpriseMe,
          ),
        ],
      );
    }
    final radius = BorderRadius.circular(14);
    final badgeRadius = BorderRadius.circular(9);

    // Eye-friendly smoked satin-slate & emerald-teal accent (harmonizes with
    // dark canvas and pairs seamlessly beside the aurora Surprise Me tile).
    final shuffleAccent =
        dark ? const Color(0xFF4CE0B3) : const Color(0xFF0D8A6A);
    final shuffleFg = dark ? const Color(0xFFF3F6FA) : const Color(0xFF141923);
    final shuffleMuted =
        dark ? const Color(0xFF98A4B8) : const Color(0xFF536073);
    final shuffleGradient = dark
        ? const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color(0xFF1D272E),
              Color(0xFF171D26),
              Color(0xFF131720),
            ],
          )
        : const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color(0xFFF4FAF8),
              Color(0xFFEBF3F7),
            ],
          );
    final shuffleBorder = dark
        ? Color.lerp(
            Colors.white.withAlpha(28),
            shuffleAccent.withAlpha(78),
            0.45,
          )!
        : Color.lerp(
            Colors.black.withAlpha(18),
            shuffleAccent.withAlpha(68),
            0.45,
          )!;

    return Row(
      children: [
        Expanded(
          child: Material(
            color: Colors.transparent,
            borderRadius: radius,
            clipBehavior: Clip.antiAlias,
            child: Ink(
              decoration: BoxDecoration(
                borderRadius: radius,
                gradient: shuffleGradient,
                border: Border.all(color: shuffleBorder, width: 0.9),
              ),
              child: InkWell(
                key: const Key('minx_home_shuffle_mix_btn'),
                borderRadius: radius,
                onTap: () {
                  HapticFeedback.selectionClick();
                  onShuffleMix();
                },
                splashColor: shuffleAccent.withAlpha(36),
                highlightColor: shuffleAccent.withAlpha(20),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 11,
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 30,
                        height: 30,
                        decoration: BoxDecoration(
                          borderRadius: badgeRadius,
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: dark
                                ? [
                                    shuffleAccent.withAlpha(56),
                                    shuffleAccent.withAlpha(24),
                                  ]
                                : [
                                    shuffleAccent.withAlpha(36),
                                    shuffleAccent.withAlpha(18),
                                  ],
                          ),
                          border: Border.all(
                            color: shuffleAccent.withAlpha(dark ? 88 : 72),
                            width: 0.8,
                          ),
                        ),
                        child: Icon(
                          Icons.shuffle_rounded,
                          size: 16.5,
                          color: shuffleAccent,
                        ),
                      ),
                      const SizedBox(width: 9),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              'Shuffle Mix',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                                letterSpacing: -0.25,
                                color: shuffleFg,
                              ),
                            ),
                            Text(
                              offlineMode
                                  ? '$trackCount offline'
                                  : '$trackCount ready',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11,
                                letterSpacing: -0.1,
                                color: shuffleMuted,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: SurpriseMeMotionButton(
            key: const Key('minx_home_surprise_btn'),
            borderRadius: radius,
            expressive: expressive,
            onTap: onSurpriseMe,
          ),
        ),
      ],
    );
  }
}

/// Properly lifecycle-managed swipeable Quick Picks pager (4 rows per page).
class _MinxQuickPicksPager extends StatefulWidget {
  const _MinxQuickPicksPager({
    required this.tracks,
    required this.activeTrackId,
    required this.isPlaying,
    required this.showTrackIndicators,
    required this.onPlayTrack,
    required this.onMore,
  });

  final List<MediaTrack> tracks;
  final String? activeTrackId;
  final bool isPlaying;
  final bool showTrackIndicators;
  final ValueChanged<MediaTrack> onPlayTrack;
  final ValueChanged<MediaTrack> onMore;

  @override
  State<_MinxQuickPicksPager> createState() => _MinxQuickPicksPagerState();
}

class _MinxQuickPicksPagerState extends State<_MinxQuickPicksPager> {
  static const int _rowsPerPage = 4;
  PageController? _controller;
  double _lastFraction = 0.89;

  PageController _ensureController(double fraction) {
    if (_controller != null && (_lastFraction - fraction).abs() < 0.01) {
      return _controller!;
    }
    final initialPage =
        _controller?.hasClients == true ? (_controller!.page?.round() ?? 0) : 0;
    _controller?.dispose();
    _lastFraction = fraction;
    _controller = PageController(
      initialPage: initialPage,
      viewportFraction: fraction,
    );
    return _controller!;
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final fraction = width >= 680 ? 0.56 : 0.89;
    final controller = _ensureController(fraction);
    final pageCount = (widget.tracks.length / _rowsPerPage).ceil().clamp(1, 6);
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final rowH = 66.0 + ((textScale - 1.0).clamp(0.0, 0.5) * 14.0);
    final visibleRows = widget.tracks.length.clamp(1, _rowsPerPage);
    final pagerHeight = (visibleRows * rowH) + 4.0;

    return SizedBox(
      height: pagerHeight,
      child: PageView.builder(
        controller: controller,
        padEnds: false,
        physics: SkiftScrollPhysics.horizontal,
        itemCount: pageCount,
        itemBuilder: (context, pageIdx) {
          final start = pageIdx * _rowsPerPage;
          final end = (start + _rowsPerPage).clamp(0, widget.tracks.length);
          final pageTracks = widget.tracks.sublist(start, end);
          return Padding(
            padding: EdgeInsets.only(
              left: pageIdx == 0 ? 20 : 10,
              right: pageIdx == pageCount - 1 ? 20 : 2,
            ),
            child: Align(
              alignment: Alignment.topCenter,
              child: MinxGroupedCard(
                dividerIndent: 72,
                children: [
                  for (final t in pageTracks)
                    MinxMediaRow(
                      coverBuilder: _shuffleCover(t.id),
                      track: t,
                      showBadge: widget.showTrackIndicators,
                      hideGenericStreamBadge: true,
                      isActive: widget.activeTrackId == t.id,
                      isPlaying:
                          widget.activeTrackId == t.id && widget.isPlaying,
                      onTap: () => widget.onPlayTrack(t),
                      onMore: () => widget.onMore(t),
                    ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _MinxPillButton extends StatelessWidget {
  const _MinxPillButton({
    required this.icon,
    required this.label,
    required this.primary,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool primary;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final dark = MinxPalette.isDark(context);
    final expressive = MinxPalette.isExpressive(context);
    final bg = primary
        ? MinxPalette.monoPillBg(context)
        : (!dark && !expressive
            ? const Color(0xFFF2F2F7)
            : MinxPalette.elevatedFill(context));
    final fg =
        primary ? MinxPalette.monoPillFg(context) : MinxPalette.label(context);
    final radius = BorderRadius.circular(expressive ? 999 : 12);

    return Material(
      color: bg,
      borderRadius: radius,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        borderRadius: radius,
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        splashColor: fg.withAlpha(22),
        highlightColor: fg.withAlpha(12),
        child: Container(
          height: 40,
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
              Icon(icon, size: 18, color: fg),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13.5,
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

class _MinxFilterActionBar extends StatelessWidget {
  const _MinxFilterActionBar({
    required this.onPlayAll,
    required this.onShuffle,
  });

  final VoidCallback onPlayAll;
  final VoidCallback onShuffle;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: _MinxPillButton(
            icon: Icons.play_arrow_rounded,
            label: 'Play all',
            primary: true,
            onTap: onPlayAll,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _MinxPillButton(
            icon: Icons.shuffle_rounded,
            label: 'Shuffle',
            primary: false,
            onTap: onShuffle,
          ),
        ),
      ],
    );
  }
}

/// Circular editorial Artist portrait card matching MinX-M3E cleanliness.
class _MinxArtistCircleCard extends StatelessWidget {
  const _MinxArtistCircleCard({
    required this.item,
    required this.onTap,
  });

  final YtmHomeCardItem item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final fg = MinxPalette.label(context);
    final muted = MinxPalette.secondaryLabel(context);

    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(18),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        child: SizedBox(
          width: 136,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 136,
                height: 136,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: MinxPalette.glassBorder(context),
                    width: 0.85,
                  ),
                ),
                child: ClipOval(
                  child: TrackArtwork(
                    imageUrl: item.artworkUrl,
                    localPath: item.effectiveLocalCoverPath,
                    seed: item.id.hashCode,
                    size: 136,
                    radius: 0,
                    fallbackVideoId: item.videoId,
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                context.musicArtist(item.title),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  letterSpacing: -0.2,
                  color: fg,
                ),
              ),
              const SizedBox(height: 1),
              Text(
                item.subtitle.isNotEmpty ? item.subtitle : 'Artist',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 11.5, color: muted),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Widescreen 16:9 music video card with clean frosted play glyph.
class _MinxVideoWideCard extends StatelessWidget {
  const _MinxVideoWideCard({
    required this.item,
    required this.isActive,
    required this.isPlaying,
    required this.onTap,
    this.onLongPress,
  });

  final YtmHomeCardItem item;
  final bool isActive;
  final bool isPlaying;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final expressive = MinxPalette.isExpressive(context);
    final radius = expressive ? 20.0 : MinxPalette.radiusCover;
    final fg = MinxPalette.label(context);
    final muted = MinxPalette.secondaryLabel(context);

    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(radius),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        borderRadius: BorderRadius.circular(radius),
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        onLongPress: onLongPress,
        child: SizedBox(
          width: 228,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 228,
                height: 128,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(radius),
                  border: Border.all(
                    color: isActive
                        ? MinxPalette.activeTrackInk(context).withAlpha(90)
                        : MinxPalette.glassBorder(context),
                    width: isActive ? 1.0 : 0.75,
                  ),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(radius - 0.5),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      TrackArtwork(
                        imageUrl: item.artworkUrl,
                        localPath: item.effectiveLocalCoverPath,
                        seed: item.id.hashCode,
                        size: 228,
                        radius: 0,
                        cropYoutubeLetterbox: false,
                        fallbackVideoId: item.videoId,
                      ),
                      Positioned(
                        right: 8,
                        bottom: 8,
                        child: Container(
                          width: 30,
                          height: 30,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: Colors.black.withAlpha(178),
                            border: Border.all(
                              color: Colors.white.withAlpha(72),
                              width: 0.7,
                            ),
                          ),
                          child: Center(
                            child: isActive && isPlaying
                                ? const AnimatedPlayingBars(
                                    color: Colors.white,
                                    width: 13,
                                    height: 10,
                                  )
                                : const Icon(
                                    Icons.play_arrow_rounded,
                                    size: 17,
                                    color: Colors.white,
                                  ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                item.track == null
                    ? item.title
                    : context.musicTitle(item.title),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: isActive ? FontWeight.w700 : FontWeight.w600,
                  letterSpacing: -0.2,
                  color: isActive ? MinxPalette.activeTrackInk(context) : fg,
                ),
              ),
              const SizedBox(height: 1),
              Text(
                item.subtitle.isNotEmpty
                    ? (item.track == null
                        ? item.subtitle
                        : context.musicArtist(item.subtitle))
                    : 'Music Video',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12, color: muted),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MRQuickTile extends StatelessWidget {
  const _MRQuickTile({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.accent,
    required this.onTap,
    super.key,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final Color accent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final dark = MinxPalette.isDark(context);
    final expressive = MinxPalette.isExpressive(context);
    final tileRadius = expressive ? 18.0 : 14.0;
    final iconRadius = expressive ? 12.0 : 10.0;

    return Material(
      color: MinxPalette.groupedSurface(context),
      borderRadius: BorderRadius.circular(tileRadius),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        borderRadius: BorderRadius.circular(tileRadius),
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(tileRadius),
            border: Border.all(
              color: MinxPalette.glassBorder(context),
              width: 0.75,
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: accent.withAlpha(dark ? 42 : 30),
                  borderRadius: BorderRadius.circular(iconRadius),
                  border: Border.all(
                    color: accent.withAlpha(dark ? 78 : 56),
                    width: 0.7,
                  ),
                ),
                child: Icon(icon, size: 20, color: accent),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.2,
                        color: MinxPalette.label(context),
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11.5,
                        color: MinxPalette.secondaryLabel(context),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MRQuickTrackTile extends StatelessWidget {
  const _MRQuickTrackTile({
    required this.track,
    required this.isActive,
    required this.isPlaying,
    required this.onTap,
    required this.onLongPress,
  });

  final MediaTrack track;
  final bool isActive;
  final bool isPlaying;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  @override
  Widget build(BuildContext context) {
    final dark = MinxPalette.isDark(context);
    final expressive = MinxPalette.isExpressive(context);
    final fg = MinxPalette.label(context);
    final tileRadius = expressive ? 18.0 : 14.0;
    final artRadius = expressive ? 12.0 : 9.0;
    final activeColor = MinxPalette.activeTrackInk(context);
    final bg = isActive
        ? Color.alphaBlend(
            activeColor.withAlpha(dark ? 22 : 16),
            MinxPalette.groupedSurface(context),
          )
        : MinxPalette.groupedSurface(context);

    return Material(
      color: bg,
      borderRadius: BorderRadius.circular(tileRadius),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        borderRadius: BorderRadius.circular(tileRadius),
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        onLongPress: onLongPress,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(tileRadius),
            border: Border.all(
              color: isActive
                  ? activeColor.withAlpha(88)
                  : MinxPalette.glassBorder(context),
              width: isActive ? 0.95 : 0.75,
            ),
          ),
          child: Row(
            children: [
              SizedBox(
                width: 44,
                height: 44,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    TrackArtwork(
                      imageUrl: track.effectiveArtwork,
                      localPath: track.localCoverPath,
                      seed: track.accentSeed,
                      size: 44,
                      radius: artRadius,
                      isLive: track.isLive,
                      fallbackVideoId: track.videoId ?? '',
                    ),
                    if (isActive)
                      ClipRRect(
                        borderRadius: BorderRadius.circular(artRadius),
                        child: ColoredBox(
                          color: Colors.black.withAlpha(128),
                          child: Center(
                            child: isPlaying
                                ? const AnimatedPlayingBars(
                                    color: Colors.white,
                                    width: 13,
                                    height: 10,
                                  )
                                : const Icon(
                                    Icons.play_arrow_rounded,
                                    size: 18,
                                    color: Colors.white,
                                  ),
                          ),
                        ),
                      ),
                  ],
                ),
              ).orcaSong(track.id, onTap),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      context.musicTitle(track.title),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight:
                            isActive ? FontWeight.w700 : FontWeight.w600,
                        letterSpacing: -0.2,
                        color: isActive ? activeColor : fg,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      track.artist.isNotEmpty
                          ? context.musicArtist(track.artist)
                          : 'Track',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11.5,
                        color: MinxPalette.secondaryLabel(context),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Sculpted shimmer loading skeleton mirroring the MinX-M3E Home layout
/// (Instant Discovery Strip + Quick Access Bento + Gallery Shelf).
class _MRHomeSkeleton extends StatelessWidget {
  const _MRHomeSkeleton({this.reduceMotion = false});

  final bool reduceMotion;

  @override
  Widget build(BuildContext context) {
    final expressive = MinxPalette.isExpressive(context);
    final stripRadius = expressive ? 20.0 : 14.0;
    final tileRadius = expressive ? 18.0 : 14.0;
    final cardRadius = expressive ? 20.0 : 12.0;

    final body = Padding(
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: SkeletonBox(height: 56, radius: stripRadius)),
              const SizedBox(width: 10),
              Expanded(child: SkeletonBox(height: 56, radius: stripRadius)),
            ],
          ),
          const SizedBox(height: 20),
          const SkeletonBox(width: 124, height: 18, radius: 6),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(child: SkeletonBox(height: 64, radius: tileRadius)),
              const SizedBox(width: 10),
              Expanded(child: SkeletonBox(height: 64, radius: tileRadius)),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(child: SkeletonBox(height: 64, radius: tileRadius)),
              const SizedBox(width: 10),
              Expanded(child: SkeletonBox(height: 64, radius: tileRadius)),
            ],
          ),
          const SizedBox(height: 26),
          const SkeletonBox(width: 148, height: 18, radius: 6),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SkeletonBox(height: 152, radius: cardRadius),
                    const SizedBox(height: 8),
                    const SkeletonBox(width: 112, height: 13, radius: 5),
                    const SizedBox(height: 5),
                    const SkeletonBox(width: 76, height: 11, radius: 5),
                  ],
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SkeletonBox(height: 152, radius: cardRadius),
                    const SizedBox(height: 8),
                    const SkeletonBox(width: 104, height: 13, radius: 5),
                    const SizedBox(height: 5),
                    const SkeletonBox(width: 68, height: 11, radius: 5),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );

    if (reduceMotion) return body;
    return SkiftShimmer(child: body);
  }
}

class _MREmptyCard extends StatelessWidget {
  const _MREmptyCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final dark = MinxPalette.isDark(context);
    final expressive = MinxPalette.isExpressive(context);
    final radius = expressive ? 26.0 : MinxPalette.radiusCard + 4;
    final iconAccent = expressive
        ? MinxPalette.expressivePrimary(context)
        : MinxPalette.label(context);

    return Container(
      margin: const EdgeInsets.fromLTRB(20, 12, 20, 0),
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
      decoration: BoxDecoration(
        color: MinxPalette.groupedSurface(context),
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(
          color: MinxPalette.glassBorder(context),
          width: 0.75,
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              color: iconAccent.withAlpha(dark ? 28 : 18),
              borderRadius: BorderRadius.circular(expressive ? 16 : 14),
            ),
            child: Center(
              child: Icon(icon, size: 24, color: iconAccent),
            ),
          ),
          const SizedBox(height: 14),
          Text(
            title,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 16.5,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.25,
              color: MinxPalette.label(context),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            subtitle,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 13,
              height: 1.35,
              color: MinxPalette.secondaryLabel(context),
            ),
          ),
          if (actionLabel != null && onAction != null) ...[
            const SizedBox(height: 18),
            Material(
              color: MinxPalette.monoPillBg(context),
              shape: const StadiumBorder(),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                customBorder: const StadiumBorder(),
                onTap: () {
                  HapticFeedback.selectionClick();
                  onAction!();
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 10,
                  ),
                  child: Text(
                    actionLabel!,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: MinxPalette.monoPillFg(context),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

MinxCoverBuilder _shuffleCover(String? id) =>
    (cover, onTap) => cover.orcaSong(id, onTap);

class _FeaturedMix extends StatefulWidget {
  const _FeaturedMix({
    required this.track,
    required this.onPlay,
    required this.onMore,
    super.key,
  });
  final MediaTrack track;
  final VoidCallback onPlay;
  final VoidCallback onMore;

  @override
  State<_FeaturedMix> createState() => _FeaturedMixState();
}

class _FeaturedMixState extends State<_FeaturedMix> {
  late final _palette = CoverColorExtractor.resolve(widget.track);

  @override
  Widget build(BuildContext context) {
    final track = widget.track;
    return FutureBuilder<CoverAtmosphere>(
      future: _palette,
      initialData: CoverColorExtractor.peekCached(track),
      builder: (context, snapshot) {
        final cover = snapshot.data;
        final scheme = ColorScheme.fromSeed(
          seedColor: cover == null || cover.isDefault
              ? MinxPalette.expressivePrimary(context)
              : cover.glowColor,
          brightness: Theme.of(context).brightness,
        );
        final ink = scheme.onPrimaryContainer;
        return LayoutBuilder(
          builder: (context, constraints) {
            final side = (constraints.maxWidth * .45).clamp(96.0, 220.0);
            return Material(
              key: const Key('expressive_featured_mix'),
              color: scheme.primaryContainer,
              animationDuration: const Duration(milliseconds: 250),
              borderRadius: BorderRadius.circular(24),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: widget.onPlay,
                onLongPress: widget.onMore,
                child: Stack(
                  children: [
                    Row(
                      children: [
                        TrackArtwork(
                          imageUrl: track.effectiveArtwork,
                          localPath: track.localCoverPath,
                          seed: track.accentSeed,
                          size: side,
                          radius: 0,
                          isLive: track.isLive,
                          fallbackVideoId: track.videoId ?? '',
                        ),
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(14, 14, 12, 58),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  context.musicTitle(track.title),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: ink,
                                    fontSize: side < 150 ? 17 : 21,
                                    height: 1.1,
                                    letterSpacing: -.5,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                const SizedBox(height: 5),
                                Text(
                                  context.musicArtist(track.artist),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: ink.withAlpha(210),
                                    fontSize: 13,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                    Positioned(
                      right: 6,
                      bottom: 6,
                      child: IconButton.filled(
                        tooltip: 'Play featured track',
                        style: IconButton.styleFrom(
                          fixedSize: const Size.square(48),
                          backgroundColor: scheme.primary,
                          foregroundColor: scheme.onPrimary,
                          shape: const StarBorder(
                            points: 10,
                            innerRadiusRatio: .83,
                            pointRounding: .7,
                            valleyRounding: .3,
                          ),
                        ),
                        onPressed: widget.onPlay,
                        icon: const Icon(Icons.play_arrow_rounded, size: 28),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }
}
