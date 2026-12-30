import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoIcons;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/models/home_feed.dart';
import '../../../core/models/media_track.dart';
import '../../../core/models/music_style.dart';
import '../../../core/theme/skift_scroll_behavior.dart';
import '../../../shared/widgets/animated_playing_bars.dart';
import '../../../shared/widgets/skift_skeleton.dart';
import '../../../shared/widgets/track_artwork.dart';
import '../../shell/widgets/apple_x_dock.dart';
import '../../splash/skift_splash_screen.dart';
import 'apple_x_top_picks.dart';
import 'orca_shuffle.dart';

/// 2026 AppleX **Home** view matching Apple Music Home:
/// - Fixed Skift wordmark and profile button above the scrollable feed
/// - "Top Picks for You" large tall editorial feature cards (Discovery Station,
///   Favorites Mix, and top curated albums/tracks)
/// - Crisp horizontal square-cover editorial shelves for Listen Again & live
///   YouTube Music / SoundCloud / Vault recommendations.
class AppleXHomeView extends ConsumerWidget {
  const AppleXHomeView({
    super.key,
    required this.offlineMode,
    required this.preferredSource,
    required this.feedAsync,
    required this.extraYtmShelves,
    required this.loadingMoreYtmShelves,
    required this.liveRecentTracks,
    required this.loadedTracks,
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
  });

  final bool offlineMode;
  final PreferredSoundSource preferredSource;
  final AsyncValue<PulseFeedData> feedAsync;
  final List<MusicShelf> extraYtmShelves;
  final bool loadingMoreYtmShelves;
  final List<MediaTrack> liveRecentTracks;
  final List<MediaTrack> loadedTracks;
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

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final bg = dark ? const Color(0xFF000000) : const Color(0xFFF7F7F9);
    final ink = dark ? Colors.white : const Color(0xFF0E1217);
    final muted = dark ? Colors.white.withAlpha(148) : const Color(0xFF606874);
    final topInset = MediaQuery.paddingOf(context).top;
    final bottomInset = MediaQuery.paddingOf(context).bottom;

    final feed = feedAsync.valueOrNull;
    final allShelves = <MusicShelf>[
      if (feed != null) ...[
        ...feed.ytmShelves,
        ...extraYtmShelves,
        ...feed.soundCloudShelves,
      ],
    ];

    final recentTracks = liveRecentTracks.isNotEmpty
        ? liveRecentTracks
        : (feed?.listenAgainTracks ?? const <MediaTrack>[]);

    // Build Top Picks feature cards (prefer diverse albums/playlists first, then top tracks)
    final topPickCollections = <YtmHomeCardItem>[];
    final seenPickIds = <String>{};
    for (final shelf in allShelves) {
      for (final item in shelf.items) {
        if ((item.artworkUrl.trim().isNotEmpty ||
                item.localCoverPath.trim().isNotEmpty) &&
            seenPickIds.add(item.id)) {
          topPickCollections.add(item);
          if (topPickCollections.length >= 6) break;
        }
      }
      if (topPickCollections.length >= 6) break;
    }

    final feedView = Expanded(
      child: RefreshIndicator(
        color: appleXAccent(context, forceDark: dark),
        backgroundColor: dark ? const Color(0xFF1C1C1E) : Colors.white,
        onRefresh: onRefresh,
        child: CustomScrollView(
          key: const Key('apple_x_home_scroll'),
          controller: scrollController,
          physics: AlwaysScrollableScrollPhysics(
            parent: SkiftScrollPhysics.vertical,
          ),
          slivers: [
            // "Top Picks for You" bespoke editorial carousel
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(18, 4, 18, 12),
                child: Text(
                  'Top Picks for You',
                  key: const Key('apple_x_top_picks_heading'),
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.45,
                    color: ink,
                  ),
                ),
              ),
            ),
            SliverToBoxAdapter(
              child: AppleXTopPicksCarousel(
                loadedTracks: loadedTracks,
                recentTracks: recentTracks,
                featuredItems: topPickCollections,
                likedCount: likedCount ?? 0,
                onShuffleDiscovery: () {
                  if (loadedTracks.isNotEmpty) {
                    onShuffleTracks?.call(loadedTracks);
                  } else {
                    onRetryOnline();
                  }
                },
                onOpenLiked: onOpenLiked,
                onPlayTrack: (t) => onPlayTrack(t, loadedTracks),
                onOpenCollection: (item) => onOpenCollection?.call(item),
              ),
            ),

            // Listen Again / Recently Played square shelf
            if (recentTracks.isNotEmpty)
              SliverToBoxAdapter(
                child: _AppleXTrackShelf(
                  title: 'Listen Again',
                  tracks: recentTracks,
                  activeTrackId: activeTrackId,
                  isPlaying: isPlaying,
                  dark: dark,
                  onPlayTrack: (t) => onPlayTrack(t, recentTracks),
                  onTrackMore: (t) => onOpenTrackOptions(t, recentTracks),
                ),
              ),

            // Loading shimmer when initial feed is loading
            if (feedAsync.isLoading && allShelves.isEmpty)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 24, 16, 0),
                  child: SizedBox(
                    height: 190,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: 3,
                      separatorBuilder: (_, __) => const SizedBox(width: 12),
                      itemBuilder: (_, __) => const SkiftShimmer(
                        child: SkeletonBox(
                          width: 156,
                          height: 156,
                          radius: 10,
                        ),
                      ),
                    ),
                  ),
                ),
              ),

            // Dynamic Home Shelves (YTM + SoundCloud)
            SliverList.builder(
              itemCount: allShelves.length,
              itemBuilder: (context, idx) {
                final shelf = allShelves[idx];
                if (shelf.items.isNotEmpty) {
                  return _AppleXCollectionShelf(
                    title: shelf.title,
                    items: shelf.items,
                    activeTrackId: activeTrackId,
                    isPlaying: isPlaying,
                    dark: dark,
                    onTapItem: (item) {
                      if (item.track != null) {
                        final queue = shelf.items
                            .map((e) => e.track)
                            .whereType<MediaTrack>()
                            .toList(growable: false);
                        onPlayTrack(
                          item.track!,
                          queue.isEmpty ? loadedTracks : queue,
                        );
                      } else {
                        onOpenCollection?.call(item);
                      }
                    },
                    onLongPressItem: (item) {
                      if (item.track != null) {
                        onOpenTrackOptions(item.track!, loadedTracks);
                      }
                    },
                  );
                }
                if (shelf.tracks.isNotEmpty) {
                  return _AppleXTrackShelf(
                    title: shelf.title,
                    tracks: shelf.tracks,
                    activeTrackId: activeTrackId,
                    isPlaying: isPlaying,
                    dark: dark,
                    onPlayTrack: (t) => onPlayTrack(t, shelf.tracks),
                    onTrackMore: (t) => onOpenTrackOptions(t, shelf.tracks),
                  );
                }
                return const SizedBox.shrink();
              },
            ),

            // SoundCloud Trending or Vault fallback shelf
            if (feed != null &&
                feed.soundCloudTrending.isNotEmpty &&
                allShelves.isEmpty)
              SliverToBoxAdapter(
                child: _AppleXTrackShelf(
                  title: 'Trending Now',
                  tracks: feed.soundCloudTrending,
                  activeTrackId: activeTrackId,
                  isPlaying: isPlaying,
                  dark: dark,
                  onPlayTrack: (t) =>
                      onPlayTrack(t, feed.soundCloudTrending),
                  onTrackMore: (t) =>
                      onOpenTrackOptions(t, feed.soundCloudTrending),
                ),
              ),

            if (loadingMoreYtmShelves)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 18),
                  child: Center(
                    child: SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: appleXAccent(context, forceDark: dark),
                      ),
                    ),
                  ),
                ),
              ),

            if (offlineMode && allShelves.isEmpty && recentTracks.isEmpty)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(24, 32, 24, 16),
                  child: Column(
                    children: [
                      Text(
                        'Offline mode is active',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: ink,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Open Library to play your downloads and local tracks.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 13.5,
                          color: muted,
                        ),
                      ),
                    ],
                  ),
                ),
              ),

            SliverToBoxAdapter(
              child: SizedBox(height: 176 + bottomInset),
            ),
          ],
        ),
      ),
    );

    return ColoredBox(
      key: const Key('apple_x_home_view'),
      color: bg,
      child: Column(
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(18, topInset + 10, 16, 12),
            child: Row(
              children: [
                const Expanded(
                  key: Key('apple_x_home_title'),
                  child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: OrcaWordmark(
                      child: SplashHomeLogo(
                        logoKey: Key('home_skift_logo'),
                      ),
                    ),
                  ),
                ),
                AppleXProfileAvatarButton(
                  key: const Key('apple_x_home_more_btn'),
                  onTap: onOpenProfile,
                ),
              ],
            ),
          ),
          feedView,
        ],
      ),
    );
  }
}

class _AppleXTrackShelf extends StatelessWidget {
  const _AppleXTrackShelf({
    required this.title,
    required this.tracks,
    required this.activeTrackId,
    required this.isPlaying,
    required this.dark,
    required this.onPlayTrack,
    required this.onTrackMore,
  });

  final String title;
  final List<MediaTrack> tracks;
  final String? activeTrackId;
  final bool isPlaying;
  final bool dark;
  final ValueChanged<MediaTrack> onPlayTrack;
  final ValueChanged<MediaTrack> onTrackMore;

  @override
  Widget build(BuildContext context) {
    final ink = dark ? Colors.white : const Color(0xFF0E1217);
    final muted = dark ? Colors.white.withAlpha(142) : const Color(0xFF606874);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 26, 18, 12),
          child: Text(
            title,
            style: TextStyle(
              fontSize: 21,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.35,
              color: ink,
            ),
          ),
        ),
        SizedBox(
          height: 210,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: tracks.length,
            separatorBuilder: (_, __) => const SizedBox(width: 12),
            itemBuilder: (context, idx) {
              final track = tracks[idx];
              final isCurrent = activeTrackId == track.id;
              return GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => onPlayTrack(track),
                onLongPress: () => onTrackMore(track),
                child: SizedBox(
                  width: 156,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Stack(
                        alignment: Alignment.center,
                        children: [
                          DecoratedBox(
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: Colors.white.withAlpha(dark ? 22 : 16),
                                width: 0.5,
                              ),
                            ),
                            child: TrackArtwork(
                              imageUrl: track.artworkUrl,
                              localPath: track.localCoverPath,
                              seed: track.accentSeed,
                              size: 156,
                              radius: 10,
                            ),
                          ),
                          if (isCurrent)
                            Positioned(
                              right: 8,
                              bottom: 8,
                              child: Container(
                                width: 28,
                                height: 28,
                                decoration: const BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: Color(0xCC000000),
                                ),
                                alignment: Alignment.center,
                                child: isPlaying
                                    ? const AnimatedPlayingBars(
                                        color: kAppleXAccent,
                                        width: 13,
                                        height: 12,
                                      )
                                    : const Icon(
                                        CupertinoIcons.pause_fill,
                                        size: 13,
                                        color: Colors.white,
                                      ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 7),
                      Text(
                        context.musicTitle(track.title),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
                          color: isCurrent
                              ? appleXAccent(context, forceDark: dark)
                              : ink,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        context.musicArtist(track.artist),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13,
                          color: muted,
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
    );
  }
}

class _AppleXCollectionShelf extends StatelessWidget {
  const _AppleXCollectionShelf({
    required this.title,
    required this.items,
    required this.activeTrackId,
    required this.isPlaying,
    required this.dark,
    required this.onTapItem,
    required this.onLongPressItem,
  });

  final String title;
  final List<YtmHomeCardItem> items;
  final String? activeTrackId;
  final bool isPlaying;
  final bool dark;
  final ValueChanged<YtmHomeCardItem> onTapItem;
  final ValueChanged<YtmHomeCardItem> onLongPressItem;

  @override
  Widget build(BuildContext context) {
    final ink = dark ? Colors.white : const Color(0xFF0E1217);
    final muted = dark ? Colors.white.withAlpha(142) : const Color(0xFF606874);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 26, 18, 12),
          child: Text(
            title,
            style: TextStyle(
              fontSize: 21,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.35,
              color: ink,
            ),
          ),
        ),
        SizedBox(
          height: 210,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: items.length,
            separatorBuilder: (_, __) => const SizedBox(width: 12),
            itemBuilder: (context, idx) {
              final item = items[idx];
              final isCurrent =
                  item.track != null && activeTrackId == item.track!.id;
              return GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => onTapItem(item),
                onLongPress: () => onLongPressItem(item),
                child: SizedBox(
                  width: 156,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      DecoratedBox(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: Colors.white.withAlpha(dark ? 22 : 16),
                            width: 0.5,
                          ),
                        ),
                        child: TrackArtwork(
                          imageUrl: item.artworkUrl,
                          localPath: item.localCoverPath,
                          seed: item.id.hashCode.abs(),
                          size: 156,
                          radius: 10,
                        ),
                      ),
                      const SizedBox(height: 7),
                      Text(
                        item.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
                          color: isCurrent
                              ? appleXAccent(context, forceDark: dark)
                              : ink,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        item.subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13,
                          color: muted,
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
    );
  }
}
