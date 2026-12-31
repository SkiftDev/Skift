import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show PointMode;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/models/music_style.dart';
import '../../core/models/audio_fx_state.dart';
import '../../core/models/home_feed.dart';
import '../../core/models/media_track.dart';
import '../../core/models/ytm_region_filter.dart';
import '../../core/providers/skift_providers.dart';
import '../discovery/discovery_sheet.dart';
import '../../core/theme/skift_scroll_behavior.dart';
import '../../shared/widgets/classic_heading.dart';
import '../../core/theme/skift_theme.dart';
import '../../shared/widgets/animated_playing_bars.dart';
import '../../shared/widgets/genre_character_kit.dart';
import '../../shared/widgets/skift_offline_view.dart';
import '../../shared/widgets/skift_skeleton.dart';
import '../../shared/widgets/source_badge.dart';
import '../../shared/widgets/track_artwork.dart';
import '../../shared/widgets/minx_track_menu_sheet.dart';
import '../../shared/widgets/track_download_share_actions.dart';
import '../../shared/widgets/tyfs_icons.dart';
import '../../shared/widgets/tyfs_widgets.dart';
import '../player/now_playing_sheet.dart';
import '../profile/profile_menu_sheet.dart';
import '../search/ytm_search_screen.dart';
import '../splash/skift_splash_screen.dart';
import 'widgets/home_card_burst.dart';
import '../../shared/widgets/classic_backdrop.dart';
import 'widgets/orca_shuffle.dart';
import 'widgets/home_refresh_indicator.dart';
import 'widgets/apple_x_home_view.dart';
import 'widgets/minx_home_view.dart';
import 'widgets/suggested_genres_bar.dart';
import 'widgets/ytm_home_shelves.dart';

/// Award-winning YT Music Home Layout redesigned in TYFS Visual Style:
/// 1. TYFS circular glass top utility bar (Brand, Search, Profile Menu Avatar)
/// 2. Redesigned Audio Effects tab bar with duotone SVG icons
/// 3. YT Music 3x3 swipeable Speed Dial with Liked Music (Electric Violet) & Mix tile
/// 4. YT Music Featured Editorial Shelves ("MUSIC THAT'S HOT AND HAPPENING!")
/// 5. TYFS Curved "Sonic Story" Live Telemetry Bento Sheet
/// 6. YT Music SoundCloud & Vault Quick-List Rows with TYFS Track Action Sheet
class PulseScreen extends ConsumerStatefulWidget {
  const PulseScreen({super.key});

  /// Builds a YT Music-style Home feed exclusively from on-device local tracks
  /// when Offline Mode is enabled in Settings.
  static PulseFeedData buildOfflineLocalFeed(
    List<MediaTrack> localTracks, {
    List<MediaTrack> liveRecentTracks = const [],
  }) {
    if (localTracks.isEmpty) {
      return const PulseFeedData(
        ytmShelves: [],
        soundCloudTrending: [],
        serverVaultTracks: [],
        isFromLiveServer: false,
        isOffline: true,
        statusBanner: 'Offline Mode active · Add a local music folder in Library.',
      );
    }

    final localById = <String, MediaTrack>{
      for (final t in localTracks) t.id: t,
    };
    final recentLocalSeen = <String>{};
    final recentLocal = <MediaTrack>[];
    for (final t in liveRecentTracks) {
      final resolved = localById[t.id];
      if (resolved != null && recentLocalSeen.add(resolved.id)) {
        recentLocal.add(resolved);
      }
    }

    final shelves = <MusicShelf>[
      MusicShelf(
        title: 'Quick picks',
        subtitle: 'OFFLINE · ON YOUR DEVICE',
        tracks: localTracks,
      ),
    ];

    final lossless =
        localTracks.where((t) => t.isLosslessAvailable).toList(growable: false);
    if (lossless.isNotEmpty) {
      shelves.add(
        MusicShelf(
          title: 'Lossless masters',
          subtitle: 'LOCAL FLAC & WAV',
          tracks: lossless,
        ),
      );
    }

    final byArtist = <String, List<MediaTrack>>{};
    for (final track in localTracks) {
      final artist = track.artist.trim();
      final lower = artist.toLowerCase();
      if (artist.isEmpty ||
          lower == 'unknown artist' ||
          lower == 'local artist' ||
          lower == 'local file') {
        continue;
      }
      byArtist.putIfAbsent(artist, () => <MediaTrack>[]).add(track);
    }
    final topArtists = byArtist.entries
        .where((e) => e.value.length >= 2)
        .toList()
      ..sort((a, b) => b.value.length.compareTo(a.value.length));
    for (final entry in topArtists.take(3)) {
      shelves.add(
        MusicShelf(
          title: 'More from ${entry.key}',
          subtitle: 'FROM YOUR LIBRARY',
          tracks: entry.value,
        ),
      );
    }

    return PulseFeedData(
      ytmShelves: shelves,
      soundCloudTrending: const [],
      serverVaultTracks: localTracks,
      listenAgainTracks: recentLocal,
      isFromLiveServer: false,
      isOffline: false,
      statusBanner:
          'Offline Mode · ${localTracks.length} local ${localTracks.length == 1 ? 'track' : 'tracks'} on this device',
    );
  }

  @override
  ConsumerState<PulseScreen> createState() => _PulseScreenState();
}

class _PulseScreenState extends ConsumerState<PulseScreen> {
  final ScrollController _feedScrollController = ScrollController();
  final PageController _speedDialController = PageController();
  final ValueNotifier<int> _speedDialPageNotifier = ValueNotifier<int>(0);

  // Endless FEmusic_home continuation state for YT Music Home
  final List<MusicShelf> _extraYtmShelves = <MusicShelf>[];
  int _extraYtmShelvesRevision = 0;
  String? _ytmContinuationToken;
  String _ytmVisitorData = '';
  String _syncedYtmFeedSig = '';
  bool _loadingMoreYtmShelves = false;

  // Deterministic memoization caches (invalidated by explicit input keys)
  bool? _recentCacheOffline;
  PreferredSoundSource? _recentCacheSource;
  List<MediaTrack>? _recentCacheRawRef;
  int _recentCacheRawLen = -1;
  String? _recentCacheRawFirstId;
  List<MediaTrack>? _recentCacheOfflineTracksRef;
  int _recentCacheOfflineTracksLen = -1;
  List<MediaTrack> _cachedLiveRecentTracks = const <MediaTrack>[];

  PulseFeedData? _collectCacheFeedRef;
  List<MediaTrack>? _collectCacheRecentRef;
  int _collectCacheRecentLen = -1;
  String? _collectCacheRecentFirstId;
  bool? _collectCacheOffline;
  PreferredSoundSource? _collectCacheSource;
  List<MediaTrack> _cachedCollectedTracks = const <MediaTrack>[];

  PulseFeedData? _shelvesCacheFeedRef;
  int _shelvesCacheExtraLen = -1;
  int _shelvesCacheExtraRev = -1;
  bool? _shelvesCacheOffline;
  Set<String>? _shelvesCacheHiddenRegionsRef;
  int _shelvesCacheHiddenRegionsLen = -1;
  List<String>? _shelvesCacheHiddenKeywordsRef;
  int _shelvesCacheHiddenKeywordsLen = -1;
  List<MusicShelf> _cachedFilteredYtmShelves = const <MusicShelf>[];

  @override
  void initState() {
    super.initState();
    _feedScrollController.addListener(_handleFeedScroll);
  }

  @override
  void dispose() {
    _feedScrollController.removeListener(_handleFeedScroll);
    _feedScrollController.dispose();
    _speedDialController.dispose();
    _speedDialPageNotifier.dispose();
    super.dispose();
  }

  void _syncYtmContinuationState(PulseFeedData feed) {
    final sig =
        '${feed.ytmShelves.length}|${feed.ytmShelves.isNotEmpty ? feed.ytmShelves.first.title : ''}|${feed.ytmContinuationToken ?? ''}';
    if (sig == _syncedYtmFeedSig) return;
    _syncedYtmFeedSig = sig;
    _extraYtmShelves.clear();
    _extraYtmShelvesRevision++;
    _ytmContinuationToken = feed.ytmContinuationToken;
    _ytmVisitorData = feed.ytmVisitorData;
    _loadingMoreYtmShelves = false;
  }

  void _handleFeedScroll() {
    if (_loadingMoreYtmShelves) return;
    final tok = _ytmContinuationToken;
    if (tok == null || tok.isEmpty) return;
    if (!_feedScrollController.hasClients) return;
    final pos = _feedScrollController.position;
    if (pos.maxScrollExtent <= 0 ||
        pos.pixels < pos.maxScrollExtent - 520) {
      return;
    }
    final settings = ref.read(appSettingsProvider);
    if (settings.offlineMode ||
        settings.preferredSoundSource != PreferredSoundSource.ytMusic) {
      return;
    }
    if (ref.read(ytmSelectedHomeChipProvider) != null ||
        ref.read(homeSelectedGenreProvider) != null) {
      return;
    }
    unawaited(_loadMoreYtmHomeShelves());
  }

  Future<void> _loadMoreYtmHomeShelves() async {
    final token = _ytmContinuationToken;
    if (_loadingMoreYtmShelves || token == null || token.isEmpty) return;
    setState(() => _loadingMoreYtmShelves = true);
    try {
      final ytm = ref.read(directYtMusicClientProvider);
      final page = await ytm.fetchYtmHomePage(
        continuationToken: token,
        visitorData: _ytmVisitorData,
      );
      if (!mounted) return;
      final existingTitles = _extraYtmShelves
          .map((s) => s.title.toLowerCase())
          .toSet();
      final incoming = <MusicShelf>[];
      for (final s in page.shelves) {
        if (s.hasContent &&
            (existingTitles.add(s.title.toLowerCase()) ||
                s.layout == YtmShelfLayout.quickPicksColumns)) {
          incoming.add(s);
        }
      }
      setState(() {
        _extraYtmShelves.addAll(incoming);
        _extraYtmShelvesRevision++;
        _ytmContinuationToken = page.continuationToken;
        if (page.visitorData.isNotEmpty) {
          _ytmVisitorData = page.visitorData;
        }
        _loadingMoreYtmShelves = false;
      });
    } catch (_) {
      if (mounted) {
        setState(() => _loadingMoreYtmShelves = false);
      }
    }
  }

  List<MediaTrack> _collectAllTracks(
    PulseFeedData feed, {
    List<MediaTrack> liveRecentTracks = const [],
    bool excludeLocal = false,
    PreferredSoundSource? activeOnlineSource,
  }) {
    final seen = <String>{};
    final result = <MediaTrack>[];
    void addAll(Iterable<MediaTrack> items) {
      for (final t in items) {
        if ((excludeLocal || activeOnlineSource != null) && t.isLocalOrigin) {
          continue;
        }
        if (activeOnlineSource == PreferredSoundSource.ytMusic &&
            t.provider == TrackProvider.soundcloud) {
          continue;
        }
        if (activeOnlineSource == PreferredSoundSource.soundCloud &&
            t.provider == TrackProvider.ytmusic) {
          continue;
        }
        if (seen.add(t.id)) result.add(t);
      }
    }

    // Prioritize live recently-played tracks first so newly played songs appear
    // in Speed Dial immediately without reloading or flashing the home feed.
    addAll(liveRecentTracks.take(6));
    addAll(feed.listenAgainTracks.take(4));
    if (activeOnlineSource != PreferredSoundSource.soundCloud) {
      for (final shelf in feed.ytmShelves) {
        addAll(shelf.tracks);
      }
    }
    if (activeOnlineSource != PreferredSoundSource.ytMusic) {
      addAll(feed.soundCloudTrending);
      for (final shelf in feed.soundCloudShelves) {
        addAll(shelf.tracks);
      }
    }
    addAll(feed.serverVaultTracks);
    return result;
  }

  void _openLikedSheet(BuildContext context, List<MediaTrack> allTracks) {
    HapticFeedback.selectionClick();
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _LikedMusicSheet(allTracks: allTracks),
    );
  }

  void _openTrackOptions(
    BuildContext context,
    MediaTrack track,
    List<MediaTrack> queue,
  ) {
    HapticFeedback.selectionClick();
    showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _TrackActionSheet(track: track, queue: queue),
    );
  }

  bool _isRetryingOnline = false;
  PulseFeedData? _refreshPreview;
  int _cardLoad = 0;

  Future<void> _forceRefreshOnlineFeed(
    PreferredSoundSource source, {
    PulseFeedData? preview,
  }) async {
    if (_isRetryingOnline) return;
    if (mounted) {
      setState(() {
        _isRetryingOnline = true;
        _refreshPreview = preview;
      });
    }
    try {
      _extraYtmShelves.clear();
      _extraYtmShelvesRevision++;
      _speedDialPageNotifier.value = 0;
      _ytmContinuationToken = null;
      _syncedYtmFeedSig = '';
      final currentOverlay = ref.read(homeFeedLiveOverlayProvider);
      if (currentOverlay.containsKey(source)) {
        final updated = Map<PreferredSoundSource, PulseFeedData>.from(
          currentOverlay,
        )..remove(source);
        ref.read(homeFeedLiveOverlayProvider.notifier).state = updated;
      }

      final activeChip = ref.read(ytmSelectedHomeChipProvider);
      if (activeChip != null) {
        ref.invalidate(ytmMoodChipFeedProvider(activeChip.params));
      }
      ref.invalidate(homeGenreTracksProvider);
      ref.invalidate(radioStationsProvider);

      ref.read(homeFeedRefreshEpochProvider.notifier).state++;
      await ref.read(pulseFeedProvider.future);
      _cardLoad++;
    } catch (_) {
      // Offline/network errors are surfaced cleanly by pulseFeedProvider state.
    } finally {
      if (mounted) {
        setState(() {
          _isRetryingOnline = false;
          _refreshPreview = null;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final reduceCardMotion = MediaQuery.disableAnimationsOf(context) ||
        ref.watch(appSettingsProvider.select((s) => s.reduceMotion));
    return OrcaHome(
      reduceMotion: reduceCardMotion,
      child: _buildHome(context, reduceCardMotion),
    );
  }

  Widget _buildHome(BuildContext context, bool reduceCardMotion) {
    final tokens = context.tokens;
    ref.listen<bool>(
      appSettingsProvider.select((s) => s.offlineMode),
      (prev, next) {
        if (prev == true && next == false) {
          final source = ref.read(appSettingsProvider).preferredSoundSource;
          unawaited(_forceRefreshOnlineFeed(source));
          ref.invalidate(radioStationsProvider);
        }
      },
    );
    final offlineMode = ref.watch(
      appSettingsProvider.select((s) => s.offlineMode),
    );
    final preferredSource = ref.watch(
      appSettingsProvider.select((s) => s.preferredSoundSource),
    );
    final isSoundCloudHome =
        !offlineMode && preferredSource == PreferredSoundSource.soundCloud;
    final selectedGenreId = ref.watch(homeSelectedGenreProvider);
    final activeGenre = HomeGenreSpec.findById(preferredSource, selectedGenreId);
    final activeYtmChip = (!offlineMode && !isSoundCloudHome)
        ? ref.watch(ytmSelectedHomeChipProvider)
        : null;
    final ranker = ref.watch(discoveryRankerProvider);
    final customize = !offlineMode && ranker.active;
    final extraShelves = customize
        ? _extraYtmShelves.map(ranker.shelf).where((s) => s.hasContent).toList()
        : _extraYtmShelves;
    final ytmChipFeedAsync = activeYtmChip == null
        ? null
        : ref.watch(ytmMoodChipFeedProvider(activeYtmChip.params)).whenData(
            (page) => !customize ? page : YtmHomeFeedPage(
              chips: page.chips,
              shelves: page.shelves.map(ranker.shelf).where((s) => s.hasContent).toList(),
              visitorData: page.visitorData,
              continuationToken: page.continuationToken,
            ),
          );
    final genreTracksAsync = activeGenre == null
        ? const AsyncValue<List<MediaTrack>>.data(<MediaTrack>[])
        : ref.watch(homeGenreTracksProvider).whenData(ranker.rank);
    final recent = ref.watch(
      listeningTasteProvider.select((s) => s.recentTracks),
    );
    final rawRecentTracks = customize
        ? recent.where((t) => !ranker.settings.hides(t.artist)).toList()
        : recent;

    // Watch local library & download providers ONLY in Offline Mode so online
    // downloads and folder scans never rebuild the Home feed.
    final List<MediaTrack> offlineTracks;
    final List<MediaTrack> liveRecentTracks;
    if (offlineMode) {
      final localTracks = ref.watch(
        localLibraryProvider.select((s) => s.tracks),
      );
      final downloadState = ref.watch(musicDownloadProvider);
      offlineTracks = <MediaTrack>[
        ...downloadState.sortedRecords.map((r) => r.toMediaTrack()),
        ...localTracks,
      ];
      final offlineById = <String, MediaTrack>{
        for (final t in offlineTracks) t.id: t,
      };
      final seenIds = <String>{};
      final resolved = <MediaTrack>[];
      for (final t in rawRecentTracks) {
        final hydrated = offlineById[t.id];
        if (hydrated != null) {
          if (seenIds.add(hydrated.id)) resolved.add(hydrated);
        } else if (t.isLocal || downloadState.isDownloaded(t)) {
          if (seenIds.add(t.id)) resolved.add(t);
        }
      }
      liveRecentTracks = resolved;
      // Invalidate online recent cache so toggling back online recomputes cleanly.
      _recentCacheOffline = true;
      _recentCacheRawRef = null;
      _recentCacheOfflineTracksRef = null;
    } else {
      offlineTracks = const <MediaTrack>[];
      final rawFirstId =
          rawRecentTracks.isNotEmpty ? rawRecentTracks.first.id : null;
      if (_recentCacheOffline == false &&
          _recentCacheSource == preferredSource &&
          identical(_recentCacheRawRef, rawRecentTracks) &&
          _recentCacheRawLen == rawRecentTracks.length &&
          _recentCacheRawFirstId == rawFirstId &&
          identical(_recentCacheOfflineTracksRef, offlineTracks) &&
          _recentCacheOfflineTracksLen == 0) {
        liveRecentTracks = _cachedLiveRecentTracks;
      } else {
        final filtered = rawRecentTracks
            .where((t) {
              if (t.isLocalOrigin) return false;
              if (preferredSource == PreferredSoundSource.soundCloud) {
                return t.provider == TrackProvider.soundcloud;
              }
              return t.provider != TrackProvider.soundcloud;
            })
            .toList(growable: false);
        _recentCacheOffline = false;
        _recentCacheSource = preferredSource;
        _recentCacheRawRef = rawRecentTracks;
        _recentCacheRawLen = rawRecentTracks.length;
        _recentCacheRawFirstId = rawFirstId;
        _recentCacheOfflineTracksRef = offlineTracks;
        _recentCacheOfflineTracksLen = 0;
        _cachedLiveRecentTracks = filtered;
        liveRecentTracks = filtered;
      }
    }

    final preloadedFeed =
        (offlineMode || ref.watch(homeFeedRefreshEpochProvider) > 0)
            ? null
            : ref.watch(
                initialOnlineCachedHomeFeedProvider
                    .select((m) => m[preferredSource]),
              );
    final liveOverlayFeed = offlineMode
        ? null
        : ref.watch(
            homeFeedLiveOverlayProvider.select((m) => m[preferredSource]),
          );
    final AsyncValue<PulseFeedData> rawFeedAsync = offlineMode
        ? AsyncValue.data(
            PulseScreen.buildOfflineLocalFeed(
              offlineTracks,
              liveRecentTracks: liveRecentTracks,
            ),
          )
        : ref.watch(pulseFeedProvider);
    final AsyncValue<PulseFeedData> sourceFeed = offlineMode
        ? rawFeedAsync
        : (_isRetryingOnline
            ? (_refreshPreview?.source == preferredSource
                ? AsyncValue.data(_refreshPreview!)
                : const AsyncValue<PulseFeedData>.loading())
            : (liveOverlayFeed != null
                ? AsyncValue.data(liveOverlayFeed)
                : (rawFeedAsync.isLoading && preloadedFeed != null
                    ? AsyncValue.data(preloadedFeed)
                    : rawFeedAsync)));
    Future<void> refreshHome() async {
      if (offlineMode) {
        await ref.read(localLibraryProvider.notifier).rescanAllFolders();
        if (mounted) setState(() => _cardLoad++);
        return;
      }
      final current = sourceFeed.valueOrNull;
      await _forceRefreshOnlineFeed(
        preferredSource,
        preview: current != null && !current.isOffline && !current.isEmpty
            ? current
            : null,
      );
    }

    final feedAsync = customize ? sourceFeed.whenData(ranker.feed) : sourceFeed;
    final hiddenYtRegions = ref.watch(
      appSettingsProvider.select((s) => s.hiddenYtRegions),
    );
    final hiddenYtKeywords = ref.watch(
      appSettingsProvider.select((s) => s.hiddenYtKeywords),
    );
    final playbackSnap = ref.watch(
      audioControllerProvider.select(
        (s) => (
          trackId: s.currentTrack?.id,
          isPlaying: s.isPlaying,
        ),
      ),
    );
    final likedCount = ref.watch(
      favoriteTrackIdsProvider.select((s) => s.length),
    );
    final loadedTracks = feedAsync.maybeWhen(
      data: (feed) {
        final recentFirstId =
            liveRecentTracks.isNotEmpty ? liveRecentTracks.first.id : null;
        if (identical(_collectCacheFeedRef, feed) &&
            identical(_collectCacheRecentRef, liveRecentTracks) &&
            _collectCacheRecentLen == liveRecentTracks.length &&
            _collectCacheRecentFirstId == recentFirstId &&
            _collectCacheOffline == offlineMode &&
            _collectCacheSource == preferredSource) {
          return _cachedCollectedTracks;
        }
        final collected = _collectAllTracks(
          feed,
          liveRecentTracks: liveRecentTracks,
          excludeLocal: !offlineMode,
          activeOnlineSource: offlineMode ? null : preferredSource,
        );
        _collectCacheFeedRef = feed;
        _collectCacheRecentRef = liveRecentTracks;
        _collectCacheRecentLen = liveRecentTracks.length;
        _collectCacheRecentFirstId = recentFirstId;
        _collectCacheOffline = offlineMode;
        _collectCacheSource = preferredSource;
        _cachedCollectedTracks = collected;
        return collected;
      },
      orElse: () => const <MediaTrack>[],
    );

    final uiStyle = ref.watch(
      appSettingsProvider.select((s) => s.uiStyle),
    );
    if (uiStyle.isAppleX) {
      return AppleXHomeView(
        offlineMode: offlineMode,
        preferredSource: preferredSource,
        feedAsync: feedAsync,
        extraYtmShelves: offlineMode ? const <MusicShelf>[] : extraShelves,
        loadingMoreYtmShelves: !offlineMode && _loadingMoreYtmShelves,
        liveRecentTracks: liveRecentTracks,
        loadedTracks: loadedTracks,
        likedCount: likedCount,
        activeTrackId: playbackSnap.trackId,
        isPlaying: playbackSnap.isPlaying,
        scrollController: _feedScrollController,
        activeYtmChip: activeYtmChip,
        ytmChipFeedAsync: ytmChipFeedAsync,
        onRefresh: refreshHome,
        onPlayTrack: (track, queue) {
          ref
              .read(audioControllerProvider.notifier)
              .playTrack(track, queue: queue);
        },
        onOpenTrackOptions: (track, queue) {
          _openTrackOptions(context, track, queue);
        },
        onOpenCollection: (item) => YtmCollectionSheet.show(
          context,
          item: item,
          onTrackMore: (t, q) => _openTrackOptions(context, t, q),
        ),
        onShuffleTracks: (tracks) {
          if (tracks.isEmpty) return;
          final shuffled = List<MediaTrack>.from(tracks)..shuffle();
          ref
              .read(audioControllerProvider.notifier)
              .playTrack(shuffled.first, queue: shuffled);
        },
        onOpenLiked: () => _openLikedSheet(context, loadedTracks),
        onOpenProfile: () => ProfileMenuSheet.show(
          context,
          onOpenLiked: () => _openLikedSheet(context, loadedTracks),
        ),
        onRetryOnline: () => unawaited(_forceRefreshOnlineFeed(preferredSource)),
      );
    }
    if (uiStyle.isMinxM3e) {
      return MinxHomeView(
        cardLoad: _cardLoad,
        offlineMode: offlineMode,
        preferredSource: preferredSource,
        feedAsync: feedAsync,
        extraYtmShelves: offlineMode ? const <MusicShelf>[] : extraShelves,
        loadingMoreYtmShelves: !offlineMode && _loadingMoreYtmShelves,
        liveRecentTracks: liveRecentTracks,
        loadedTracks: loadedTracks,
        likedCount: likedCount,
        activeTrackId: playbackSnap.trackId,
        isPlaying: playbackSnap.isPlaying,
        scrollController: _feedScrollController,
        activeYtmChip: activeYtmChip,
        ytmChipFeedAsync: ytmChipFeedAsync,
        activeGenre: activeGenre,
        genreTracksAsync: genreTracksAsync,
        onRefresh: refreshHome,
        onPlayTrack: (track, queue) {
          ref
              .read(audioControllerProvider.notifier)
              .playTrack(track, queue: queue);
        },
        onOpenTrackOptions: (track, queue) {
          _openTrackOptions(context, track, queue);
        },
        onOpenCollection: (item) => YtmCollectionSheet.show(
          context,
          item: item,
          onTrackMore: (t, q) => _openTrackOptions(context, t, q),
        ),
        onShuffleTracks: (tracks) {
          if (tracks.isEmpty) return;
          final shuffled = List<MediaTrack>.from(tracks)..shuffle();
          ref
              .read(audioControllerProvider.notifier)
              .playTrack(shuffled.first, queue: shuffled);
        },
        onOpenLiked: () => _openLikedSheet(context, loadedTracks),
        onOpenProfile: () => ProfileMenuSheet.show(
          context,
          onOpenLiked: () => _openLikedSheet(context, loadedTracks),
        ),
        onRetryOnline: () => unawaited(_forceRefreshOnlineFeed(preferredSource)),
      );
    }

    return Column(
      children: [
        // 1. Pinned Home Header (stays fixed during feed scroll & pull-to-refresh)
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 10, 18, 10),
          child: Row(
            children: [
              const Expanded(
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: OrcaWordmark(
                    child: SplashHomeLogo(logoKey: Key('home_skift_logo')),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Semantics(
                button: true,
                label: 'Open search',
                child: GestureDetector(
                  key: const Key('home_search_button'),
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    HapticFeedback.selectionClick();
                    YtmSearchScreen.open(context);
                  },
                  child: SizedBox(
                    width: 38,
                    height: 38,
                    child: Center(
                      child: TyfsIcon(
                        TyfsIconGlyph.search,
                        size: 20,
                        strokeWidth: 1.85,
                        color: tokens.ink,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Semantics(
                button: true,
                label: 'Open account and settings menu',
                child: GestureDetector(
                  key: const Key('home_profile_avatar_button'),
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    if (ref.read(appSettingsProvider).hapticsEnabled) {
                      HapticFeedback.selectionClick();
                    }
                    ProfileMenuSheet.show(
                      context,
                      onOpenLiked: () =>
                          _openLikedSheet(context, loadedTracks),
                    );
                  },
                  child: const SizedBox(
                    width: 38,
                    height: 38,
                    child: Center(
                      child: _HomeProfileAvatarBadge(),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),

        // 2. Pinned Suggested Genres Rectangular Tabs Rail
        const SplashReveal(child: SuggestedGenresBar()),
        const SizedBox(height: 10),

        // 3. Scrollable & Pull-to-Refresh Feed starting cleanly right below the Sound Effects tabs
        SplashReveal.feed(
          child: ClipRect(
            child: HomeRefreshIndicator(
              key: const Key('home_feed_refresh_indicator'),
              offline: offlineMode,
              reduceMotion: ref.watch(
                appSettingsProvider.select((s) => s.reduceMotion),
              ),
              onRefresh: refreshHome,
              child: CustomScrollView(
                controller: _feedScrollController,
                primary: false,
                scrollCacheExtent: const ScrollCacheExtent.pixels(420),
                physics: SkiftScrollPhysics.vertical,
                slivers: [
                  SliverToBoxAdapter(
                    child: HomeGenreStageBanner(
                      activeLabel: activeYtmChip?.label ?? activeGenre?.label,
                      sourceTag: offlineMode
                          ? 'Offline Library'
                          : preferredSource.label,
                      reduceMotion: ref.watch(
                        appSettingsProvider.select((s) => s.reduceMotion),
                      ),
                      hapticsEnabled: ref.watch(
                        appSettingsProvider.select((s) => s.hapticsEnabled),
                      ),
                      onClear: () {
                        ref.read(ytmSelectedHomeChipProvider.notifier).state =
                            null;
                        ref.read(homeSelectedGenreProvider.notifier).state =
                            null;
                      },
                    ),
                  ),
                  const SliverToBoxAdapter(child: SizedBox(height: 4)),

                  feedAsync.when(
            skipLoadingOnReload:
                !_isRetryingOnline &&
                feedAsync.valueOrNull?.isOffline != true &&
                feedAsync.valueOrNull?.isEmpty != true,
            skipLoadingOnRefresh:
                !_isRetryingOnline &&
                feedAsync.valueOrNull?.isOffline != true &&
                feedAsync.valueOrNull?.isEmpty != true,
            loading: () => const SliverToBoxAdapter(
              child: PulseHomeSkeleton(),
            ),
            error: (_, __) => SliverPadding(
              padding: EdgeInsets.fromLTRB(18, 4, 18, MediaQuery.paddingOf(context).bottom + 196),
              sliver: SliverToBoxAdapter(
                child: SkiftOfflineView(
                  isRetrying: _isRetryingOnline,
                  onRetry: () =>
                      unawaited(_forceRefreshOnlineFeed(preferredSource)),
                  onOpenLocalLibrary: () {
                    ref.read(libraryTabProvider.notifier).state =
                        LibraryTab.device;
                    ref.read(activeTabProvider.notifier).state = 1;
                  },
                ),
              ),
            ),
            data: (feed) {
              if (!offlineMode && !isSoundCloudHome) {
                _syncYtmContinuationState(feed);
              }
              final allTracks = loadedTracks;
              final hasAnyYtmShelfContent = !isSoundCloudHome &&
                  feed.ytmShelves.any((s) => s.hasContent);
              if (feed.isOffline ||
                  (allTracks.isEmpty && !hasAnyYtmShelfContent)) {
                if (offlineMode) {
                  return SliverPadding(
                    padding: EdgeInsets.fromLTRB(18, 8, 18, MediaQuery.paddingOf(context).bottom + 196),
                    sliver: SliverToBoxAdapter(
                      child: SkiftOfflineView(
                        key: const Key('offline_mode_empty_local_card'),
                        title: 'Offline Mode is on',
                        message:
                            'Add your device music folder in Local Library to browse and play all your local songs here on Home.',
                        onRetry: () => ref
                            .read(localLibraryProvider.notifier)
                            .rescanAllFolders(),
                        onOpenLocalLibrary: () {
                          ref.read(libraryTabProvider.notifier).state =
                              LibraryTab.device;
                          ref.read(activeTabProvider.notifier).state = 1;
                        },
                      ),
                    ),
                  );
                }
                return SliverList(
                  delegate: SliverChildListDelegate([
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 18),
                      child: SkiftOfflineView(
                        isRetrying: _isRetryingOnline,
                        message: feed.statusBanner ??
                            'Connect to the internet to load online music catalogs, or play tracks from your Local Music Library.',
                        onRetry: () =>
                            unawaited(_forceRefreshOnlineFeed(preferredSource)),
                        onOpenLocalLibrary: () {
                          ref.read(libraryTabProvider.notifier).state =
                              LibraryTab.device;
                          ref.read(activeTabProvider.notifier).state = 1;
                        },
                      ),
                    ),
                    Consumer(
                      builder: (context, localRef, _) {
                        final localTracks = localRef.watch(
                          localLibraryProvider.select((s) => s.tracks),
                        );
                        if (localTracks.isEmpty) {
                          return const SizedBox.shrink();
                        }
                        final localPreview = localTracks.take(8).toList();
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const SizedBox(height: 24),
                            _YtShelfHeader(
                              eyebrow: 'AVAILABLE OFFLINE · PRIVATE COVERS',
                              title: 'Local library',
                              onPlayAll: () {
                                HapticFeedback.mediumImpact();
                                localRef
                                    .read(audioControllerProvider.notifier)
                                    .playTrack(
                                      localTracks.first,
                                      queue: localTracks,
                                    );
                              },
                            ),
                            const SizedBox(height: 10),
                            Padding(
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 18),
                              child: Column(
                                children: localPreview.map((track) {
                                  return Padding(
                                    padding: const EdgeInsets.only(bottom: 8),
                                    child: _YtMusicTrackRow(
                                      track: track,
                                      isCurrent:
                                          playbackSnap.trackId == track.id,
                                      onTap: () => localRef
                                          .read(
                                            audioControllerProvider.notifier,
                                          )
                                          .playTrack(
                                            track,
                                            queue: localTracks,
                                          ),
                                      onMore: () => _openTrackOptions(
                                        context,
                                        track,
                                        localTracks,
                                      ),
                                    ),
                                  );
                                }).toList(),
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                    SizedBox(height: MediaQuery.paddingOf(context).bottom + 196),
                  ]),
                );
              }

              // 2.4 Active YouTube Music Mood / Activity Chip Feed (real FEmusic_home params)
              if (activeYtmChip != null && ytmChipFeedAsync != null) {
                return SliverList(
                  delegate: SliverChildListDelegate([
                    Padding(
                      key: const Key('ytm_mood_chip_results_header'),
                      padding: const EdgeInsets.fromLTRB(18, 2, 18, 16),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'YOUTUBE MUSIC · MOOD FEED',
                                  style: SkiftTheme.mono(
                                    color: tokens.inkMuted,
                                    size: 9.5,
                                    letterSpacing: 1.0,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  activeYtmChip.label,
                                  style: context.text.headlineMedium?.copyWith(
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          GestureDetector(
                            key: const Key('ytm_mood_chip_clear_button'),
                            onTap: () {
                              HapticFeedback.selectionClick();
                              ref
                                  .read(ytmSelectedHomeChipProvider.notifier)
                                  .state = null;
                            },
                            child: Builder(
                              builder: (context) {
                                final darkMode = Theme.of(context).brightness ==
                                    Brightness.dark;
                                return Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 6,
                                  ),
                                  decoration: BoxDecoration(
                                    color: darkMode
                                        ? tokens.surfaceHigh
                                        : const Color(0xFFF8F6F3),
                                    borderRadius: BorderRadius.circular(
                                      darkMode ? 8.5 : 999,
                                    ),
                                    border: Border.all(
                                      color: darkMode
                                          ? tokens.border
                                          : const Color(0xFFD4CFC6),
                                    ),
                                  ),
                                  child: Text(
                                    'All',
                                    style: context.text.bodySmall?.copyWith(
                                      color: darkMode
                                          ? tokens.ink
                                          : const Color(0xFF2B2824),
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                        ],
                      ),
                    ),
                    SkiftSkeletonHandoff(
                      isLoading:
                          ytmChipFeedAsync.isLoading && !ytmChipFeedAsync.hasValue,
                      skeleton: const PulseHomeSkeleton(),
                      child: ytmChipFeedAsync.when(
                        loading: () => const SizedBox.shrink(),
                      error: (_, __) => Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 18),
                        child: Text(
                          'Could not load ${activeYtmChip.label} right now. Tap All to return.',
                          style: context.text.bodySmall,
                        ),
                      ),
                      data: (chipPage) {
                        if (chipPage.shelves.isEmpty) {
                          return Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 18),
                            child: Text(
                              'No shelves returned for ${activeYtmChip.label} right now.',
                              style: context.text.bodySmall,
                            ),
                          );
                        }
                        final visibleChipShelves = chipPage.shelves
                            .map(
                              (s) => filterYtmShelf(
                                s,
                                hiddenRegionIds: hiddenYtRegions,
                                customKeywords: hiddenYtKeywords,
                              ),
                            )
                            .where((s) => s.hasContent)
                            .toList(growable: false);
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            for (final shelf in visibleChipShelves) ...[
                              YtmHomeShelfSection(
                                shelf: shelf,
                                activeTrackId: playbackSnap.trackId,
                                onPlayTrack: (track, queue) => ref
                                    .read(audioControllerProvider.notifier)
                                    .playTrack(track, queue: queue),
                                onOpenCollection: (item) =>
                                    YtmCollectionSheet.show(
                                  context,
                                  item: item,
                                  onTrackMore: (t, q) =>
                                      _openTrackOptions(context, t, q),
                                ),
                                onTrackMore: (t, q) =>
                                    _openTrackOptions(context, t, q),
                              ),
                              const SizedBox(height: 26),
                            ],
                          ],
                        );
                      },
                    ),
                    ),
                    SizedBox(height: MediaQuery.paddingOf(context).bottom + 196),
                  ]),
                );
              }

              // 2.5 Active Suggested Genre Filtered View
              if (activeGenre != null) {
                final localGenreMatches = allTracks.where((t) {
                  final hay =
                      '${t.title} ${t.artist} ${t.album}'.toLowerCase();
                  return activeGenre.keywords.any(hay.contains);
                }).toList(growable: false);

                return SliverList(
                  delegate: SliverChildListDelegate([
                    Padding(
                      key: const Key('home_genre_results_header'),
                      padding: const EdgeInsets.fromLTRB(18, 2, 18, 12),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                if (!isSoundCloudHome) ...[
                                  Text(
                                    offlineMode
                                        ? 'OFFLINE GENRE FILTER'
                                        : 'YOUTUBE MUSIC GENRE',
                                    style: SkiftTheme.mono(
                                      color: tokens.inkMuted,
                                      size: 9.5,
                                      letterSpacing: 1.0,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                ],
                                Text(
                                  activeGenre.label,
                                  style: context.text.headlineMedium?.copyWith(
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          GestureDetector(
                            key: const Key('home_genre_clear_button'),
                            onTap: () {
                              HapticFeedback.selectionClick();
                              ref
                                  .read(homeSelectedGenreProvider.notifier)
                                  .state = null;
                            },
                            child: Builder(
                              builder: (context) {
                                final darkMode = Theme.of(context).brightness ==
                                    Brightness.dark;
                                return Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 6,
                                  ),
                                  decoration: BoxDecoration(
                                    color: darkMode
                                        ? tokens.surfaceHigh
                                        : const Color(0xFFF8F6F3),
                                    borderRadius: BorderRadius.circular(
                                      darkMode ? 8.5 : 999,
                                    ),
                                    border: Border.all(
                                      color: darkMode
                                          ? tokens.border
                                          : const Color(0xFFD4CFC6),
                                    ),
                                  ),
                                  child: Text(
                                    'All genres',
                                    style: context.text.bodySmall?.copyWith(
                                      color: darkMode
                                          ? tokens.ink
                                          : const Color(0xFF2B2824),
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                        ],
                      ),
                    ),
                    SkiftSkeletonHandoff(
                      isLoading:
                          genreTracksAsync.isLoading && !genreTracksAsync.hasValue,
                      skeleton: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 18),
                        child: Column(
                          children: List.generate(
                            6,
                            (_) => const Padding(
                              padding: EdgeInsets.only(bottom: 10),
                              child: SkiftShimmer(
                                child: SkeletonBox(
                                  height: 60,
                                  radius: 14,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      child: genreTracksAsync.when(
                        loading: () => const SizedBox.shrink(),
                      error: (_, __) => Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 18),
                        child: Text(
                          'Could not load ${activeGenre.label} right now. Tap All genres to return.',
                          style: context.text.bodySmall,
                        ),
                      ),
                      data: (fetched) {
                        final filteredFetched = offlineMode
                            ? fetched
                            : fetched
                                .where(
                                  (t) =>
                                      !t.isLocalOrigin &&
                                      (isSoundCloudHome
                                          ? t.provider != TrackProvider.ytmusic
                                          : t.provider !=
                                              TrackProvider.soundcloud),
                                )
                                .toList(growable: false);
                        final list = filteredFetched.isNotEmpty
                            ? filteredFetched
                            : (localGenreMatches.isNotEmpty
                                ? localGenreMatches
                                : allTracks.take(12).toList(growable: false));
                        return Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 18),
                          child: Column(
                            children: [
                              if (list.isNotEmpty) ...[
                                Align(
                                  alignment: Alignment.centerLeft,
                                  child: Padding(
                                    padding: const EdgeInsets.only(bottom: 12),
                                    child: GestureDetector(
                                      onTap: () {
                                        HapticFeedback.mediumImpact();
                                        ref
                                            .read(
                                              audioControllerProvider.notifier,
                                            )
                                            .playTrack(list.first, queue: list);
                                      },
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 14,
                                          vertical: 9,
                                        ),
                                        decoration: BoxDecoration(
                                          color: isSoundCloudHome &&
                                                  !tokens.isMinimal
                                              ? const Color(0xFFFF5500)
                                              : tokens.pureControl,
                                          borderRadius:
                                              BorderRadius.circular(10),
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            TyfsIcon(
                                              TyfsIconGlyph.play,
                                              size: 13,
                                              color: isSoundCloudHome &&
                                                      !tokens.isMinimal
                                                  ? Colors.white
                                                  : tokens.onPureControl,
                                            ),
                                            const SizedBox(width: 7),
                                            Text(
                                              'Play ${activeGenre.label}',
                                              style: context.text.bodySmall
                                                  ?.copyWith(
                                                color: isSoundCloudHome &&
                                                        !tokens.isMinimal
                                                    ? Colors.white
                                                    : tokens.onPureControl,
                                                fontWeight: FontWeight.w800,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                              ...list.map(
                                (track) => Padding(
                                  padding: const EdgeInsets.only(bottom: 8),
                                  child: isSoundCloudHome
                                      ? _SoundCloudStreamRow(
                                          track: track,
                                          isCurrent:
                                              playbackSnap.trackId == track.id,
                                          onTap: () => ref
                                              .read(
                                                audioControllerProvider.notifier,
                                              )
                                              .playTrack(track, queue: list),
                                          onMore: () => _openTrackOptions(
                                            context,
                                            track,
                                            list,
                                          ),
                                        )
                                      : _YtMusicTrackRow(
                                          track: track,
                                          isCurrent:
                                              playbackSnap.trackId == track.id,
                                          onTap: () => ref
                                              .read(
                                                audioControllerProvider.notifier,
                                              )
                                              .playTrack(track, queue: list),
                                          onMore: () => _openTrackOptions(
                                            context,
                                            track,
                                            list,
                                          ),
                                        ),
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                    ),
                    SizedBox(height: MediaQuery.paddingOf(context).bottom + 196),
                  ]),
                );
              }

              // 3A. SOUNDCLOUD HOMEPAGE LAYOUT (when SoundCloud is selected)
              if (isSoundCloudHome) {
                final scTrendingRaw = feed.soundCloudTrending
                    .where(
                      (t) =>
                          !t.isLocalOrigin &&
                          t.provider != TrackProvider.ytmusic,
                    )
                    .toList(growable: false);
                final scTrending = scTrendingRaw.isNotEmpty
                    ? scTrendingRaw
                    : allTracks;
                final scShelvesClean = <MusicShelf>[
                  for (final shelf in feed.soundCloudShelves)
                    if (shelf.tracks
                        .where(
                          (t) =>
                              !t.isLocalOrigin &&
                              t.provider != TrackProvider.ytmusic,
                        )
                        .isNotEmpty)
                      MusicShelf(
                        title: shelf.title,
                        subtitle: shelf.subtitle,
                        tracks: shelf.tracks
                            .where(
                              (t) =>
                                  !t.isLocalOrigin &&
                                  t.provider != TrackProvider.ytmusic,
                            )
                            .toList(growable: false),
                      ),
                ];
                final spotlight = scTrending.first;
                final chartShelf = scShelvesClean.isNotEmpty
                    ? scShelvesClean.first
                    : MusicShelf(
                        title: 'Top 50 Charts',
                        subtitle: 'SOUNDCLOUD CHARTS',
                        tracks: scTrending.take(10).toList(growable: false),
                      );
                final extraScShelves = scShelvesClean.length > 1
                    ? scShelvesClean.sublist(1)
                    : const <MusicShelf>[];
                final streamTracks = scTrending.length > 1
                    ? scTrending.skip(1).take(8).toList(growable: false)
                    : scTrending;

                return SliverList(
                  delegate: SliverChildListDelegate([
                    // SC Hero Header
                    Padding(
                      key: const Key('home_soundcloud_feed'),
                      padding: const EdgeInsets.symmetric(horizontal: 18),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              'Trending stream',
                              style: context.text.headlineMedium?.copyWith(
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          GestureDetector(
                            onTap: () {
                              HapticFeedback.mediumImpact();
                              final shuffled = [...allTracks]..shuffle();
                              ref
                                  .read(audioControllerProvider.notifier)
                                  .playTrack(shuffled.first, queue: shuffled);
                            },
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 7,
                              ),
                              decoration: BoxDecoration(
                                color: tokens.surfaceHigh,
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(color: tokens.border),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  TyfsIcon(
                                    TyfsIconGlyph.shuffle,
                                    size: 13,
                                    color: tokens.ink,
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    'Shuffle',
                                    style: context.text.bodySmall?.copyWith(
                                      color: tokens.ink,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),

                    // 1. SoundCloud Featured Waveform Spotlight Card
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 18),
                      child: _SoundCloudSpotlightCard(
                        key: const Key('sc_home_spotlight_card'),
                        track: spotlight,
                        isPlaying: playbackSnap.trackId == spotlight.id &&
                            playbackSnap.isPlaying,
                        onPlay: () {
                          HapticFeedback.mediumImpact();
                          ref
                              .read(audioControllerProvider.notifier)
                              .playTrack(spotlight, queue: scTrending);
                        },
                        onMore: () => _openTrackOptions(
                          context,
                          spotlight,
                          scTrending,
                        ),
                      ),
                    ),
                    const SizedBox(height: 24),

                    // 2. Ranked SoundCloud Top 50 Charts Carousel
                    _YtShelfHeader(
                      title: chartShelf.title,
                      onPlayAll: chartShelf.tracks.isEmpty
                          ? null
                          : () {
                              HapticFeedback.mediumImpact();
                              ref
                                  .read(audioControllerProvider.notifier)
                                  .playTrack(
                                    chartShelf.tracks.first,
                                    queue: chartShelf.tracks,
                                  );
                            },
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      key: const Key('sc_home_charts_shelf'),
                      height: 214,
                      child: ListView.separated(
                        primary: false,
                        padding: const EdgeInsets.symmetric(horizontal: 18),
                        scrollDirection: Axis.horizontal,
                        scrollCacheExtent: const ScrollCacheExtent.pixels(420),
                        physics: SkiftScrollPhysics.horizontal,
                        itemCount: chartShelf.tracks.length,
                        separatorBuilder: (_, __) => const SizedBox(width: 12),
                        itemBuilder: (context, idx) {
                          final track = chartShelf.tracks[idx];
                          return RepaintBoundary(
                            child: _SoundCloudChartCard(
                              rank: idx + 1,
                              track: track,
                              isCurrent: playbackSnap.trackId == track.id,
                              onTap: () {
                                HapticFeedback.selectionClick();
                                ref
                                    .read(audioControllerProvider.notifier)
                                    .playTrack(
                                      track,
                                      queue: chartShelf.tracks,
                                    );
                              },
                            ),
                          );
                        },
                      ),
                    ),
                    const SizedBox(height: 26),

                    // 2.5 SoundCloud Curated Genre Playlists Deck (EDM, House, Trap, Electronic, DnB & more)
                    if (extraScShelves.isNotEmpty) ...[
                      _YtShelfHeader(
                        title: 'Genre playlists',
                        onPlayAll: () {
                          HapticFeedback.mediumImpact();
                          final combined = <MediaTrack>[
                            for (final s in extraScShelves)
                              ...s.tracks.take(4),
                          ];
                          if (combined.isEmpty) return;
                          ref
                              .read(audioControllerProvider.notifier)
                              .playTrack(combined.first, queue: combined);
                        },
                      ),
                      const SizedBox(height: 12),
                      SizedBox(
                        key: const Key('sc_home_genre_playlists'),
                        height: 194,
                        child: ListView.separated(
                          primary: false,
                          padding: const EdgeInsets.symmetric(horizontal: 18),
                          scrollDirection: Axis.horizontal,
                          scrollCacheExtent:
                              const ScrollCacheExtent.pixels(480),
                          physics: SkiftScrollPhysics.horizontal,
                          itemCount: extraScShelves.length,
                          separatorBuilder: (_, __) =>
                              const SizedBox(width: 12),
                          itemBuilder: (context, idx) {
                            final shelf = extraScShelves[idx];
                            final isCurrentShelf = shelf.tracks.any(
                              (t) => t.id == playbackSnap.trackId,
                            );
                            return RepaintBoundary(
                              child: _SoundCloudGenrePlaylistCard(
                                shelf: shelf,
                                isActive: isCurrentShelf,
                                onTap: () {
                                  HapticFeedback.mediumImpact();
                                  ref
                                      .read(audioControllerProvider.notifier)
                                      .playTrack(
                                        shelf.tracks.first,
                                        queue: shelf.tracks,
                                      );
                                },
                              ),
                            );
                          },
                        ),
                      ),
                      const SizedBox(height: 26),
                    ],

                    // 3. Creator Stream Waveform Feed
                    _YtShelfHeader(
                      title: 'Creator stream',
                      onPlayAll: streamTracks.isEmpty
                          ? null
                          : () {
                              HapticFeedback.mediumImpact();
                              ref
                                  .read(audioControllerProvider.notifier)
                                  .playTrack(
                                    streamTracks.first,
                                    queue: streamTracks,
                                  );
                            },
                    ),
                    const SizedBox(height: 10),
                    Padding(
                      key: const Key('sc_home_stream_feed'),
                      padding: const EdgeInsets.symmetric(horizontal: 18),
                      child: Column(
                        children: streamTracks
                            .map(
                              (track) => Padding(
                                padding: const EdgeInsets.only(bottom: 8),
                                child: _SoundCloudStreamRow(
                                  track: track,
                                  isCurrent: playbackSnap.trackId == track.id,
                                  onTap: () => ref
                                      .read(audioControllerProvider.notifier)
                                      .playTrack(track, queue: streamTracks),
                                  onMore: () => _openTrackOptions(
                                    context,
                                    track,
                                    streamTracks,
                                  ),
                                ),
                              ),
                            )
                            .toList(growable: false),
                      ),
                    ),
                    const SizedBox(height: 22),

                    // 4. SoundCloud Genre Discovery Shelves
                    for (final shelf in extraScShelves) ...[
                      _YtShelfHeader(
                        title: shelf.title,
                        onPlayAll: shelf.tracks.isEmpty
                            ? null
                            : () {
                                HapticFeedback.mediumImpact();
                                ref
                                    .read(audioControllerProvider.notifier)
                                    .playTrack(
                                      shelf.tracks.first,
                                      queue: shelf.tracks,
                                    );
                              },
                      ),
                      const SizedBox(height: 12),
                      SizedBox(
                        height: 214,
                        child: ListView.separated(
                          primary: false,
                          padding: const EdgeInsets.symmetric(horizontal: 18),
                          scrollDirection: Axis.horizontal,
                          scrollCacheExtent:
                              const ScrollCacheExtent.pixels(420),
                          physics: SkiftScrollPhysics.horizontal,
                          itemCount: shelf.tracks.length,
                          separatorBuilder: (_, __) =>
                              const SizedBox(width: 12),
                          itemBuilder: (context, idx) {
                            final track = shelf.tracks[idx];
                            return RepaintBoundary(
                              child: _YtEditorialHitCard(
                                track: track,
                                isCurrent: playbackSnap.trackId == track.id,
                                onTap: () {
                                  HapticFeedback.selectionClick();
                                  ref
                                      .read(audioControllerProvider.notifier)
                                      .playTrack(track, queue: shelf.tracks);
                                },
                              ),
                            );
                          },
                        ),
                      ),
                      const SizedBox(height: 26),
                    ],

                    // 5. Audio telemetry Bento Sheet
                    RepaintBoundary(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        child: _SonicStoryBentoSheet(
                          key: const Key('home_audio_telemetry_sheet'),
                          vaultTrackCount: feed.serverVaultTracks.length,
                          onOpenFx: () => NowPlayingSheet.show(
                            context,
                            initialTab: NowPlayingTab.fx,
                          ),
                          onCycleQuality: () {
                            HapticFeedback.selectionClick();
                            ref.read(audioFxProvider.notifier).cycleQuality();
                          },
                          onOpenPlayer: () => NowPlayingSheet.show(context),
                          onOpenLiked: () =>
                              _openLikedSheet(context, allTracks),
                          onOpenRadio: () {
                            HapticFeedback.selectionClick();
                            ref.read(activeTabProvider.notifier).state = 2;
                          },
                          onOpenDeck: () {
                            HapticFeedback.selectionClick();
                            ref.read(activeTabProvider.notifier).state = 3;
                          },
                        ),
                      ),
                    ),
                    SizedBox(height: MediaQuery.paddingOf(context).bottom + 196),
                  ]),
                );
              }

              final speedDialPageCount =
                  ((allTracks.length + 2) / 9).ceil().clamp(1, 3);
              if (_speedDialPageNotifier.value >= speedDialPageCount) {
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (!mounted) return;
                  final clamped = _speedDialPageNotifier.value
                      .clamp(0, speedDialPageCount - 1);
                  if (_speedDialPageNotifier.value != clamped) {
                    _speedDialPageNotifier.value = clamped;
                  }
                  if (_speedDialController.hasClients) {
                    final curPage =
                        _speedDialController.page?.round() ?? clamped;
                    if (curPage >= speedDialPageCount) {
                      _speedDialController.jumpToPage(clamped);
                    }
                  }
                });
              }

              final List<MusicShelf> filteredYtmShelves;
              final extraLen = offlineMode ? 0 : _extraYtmShelves.length;
              final extraRev = offlineMode ? 0 : _extraYtmShelvesRevision;
              if (identical(_shelvesCacheFeedRef, feed) &&
                  _shelvesCacheExtraLen == extraLen &&
                  _shelvesCacheExtraRev == extraRev &&
                  _shelvesCacheOffline == offlineMode &&
                  identical(_shelvesCacheHiddenRegionsRef, hiddenYtRegions) &&
                  _shelvesCacheHiddenRegionsLen == hiddenYtRegions.length &&
                  identical(_shelvesCacheHiddenKeywordsRef, hiddenYtKeywords) &&
                  _shelvesCacheHiddenKeywordsLen == hiddenYtKeywords.length) {
                filteredYtmShelves = _cachedFilteredYtmShelves;
              } else {
                final built = <MusicShelf>[];
                final combined = <MusicShelf>[
                  ...feed.ytmShelves,
                  if (!offlineMode) ...extraShelves,
                ];
                for (final shelf in combined) {
                  if (!shelf.hasContent) continue;
                  final filteredTracks = offlineMode
                      ? shelf.tracks
                      : shelf.tracks
                          .where(
                            (t) =>
                                !t.isLocalOrigin &&
                                t.provider != TrackProvider.soundcloud,
                          )
                          .toList(growable: false);
                  final filteredShelf = filterYtmShelf(
                    MusicShelf(
                      title: shelf.title,
                      subtitle: shelf.subtitle,
                      tracks: filteredTracks,
                      items: shelf.items,
                      layout: shelf.layout,
                      moreBrowseId: shelf.moreBrowseId,
                    ),
                    hiddenRegionIds: hiddenYtRegions,
                    customKeywords: hiddenYtKeywords,
                  );
                  if (filteredShelf.hasContent) {
                    built.add(filteredShelf);
                  }
                }
                _shelvesCacheFeedRef = feed;
                _shelvesCacheExtraLen = extraLen;
                _shelvesCacheExtraRev = extraRev;
                _shelvesCacheOffline = offlineMode;
                _shelvesCacheHiddenRegionsRef = hiddenYtRegions;
                _shelvesCacheHiddenRegionsLen = hiddenYtRegions.length;
                _shelvesCacheHiddenKeywordsRef = hiddenYtKeywords;
                _shelvesCacheHiddenKeywordsLen = hiddenYtKeywords.length;
                _cachedFilteredYtmShelves = built;
                filteredYtmShelves = built;
              }

              final feedListenAgain = offlineMode
                  ? feed.listenAgainTracks
                  : feed.listenAgainTracks
                      .where(
                        (t) =>
                            !t.isLocalOrigin &&
                            t.provider != TrackProvider.soundcloud,
                      )
                      .toList(growable: false);
              final listenAgain = liveRecentTracks.isNotEmpty
                  ? liveRecentTracks
                  : feedListenAgain;

              final vaultTracks = offlineMode
                  ? feed.serverVaultTracks
                  : feed.serverVaultTracks
                      .where(
                        (t) =>
                            !t.isLocalOrigin &&
                            t.provider != TrackProvider.soundcloud,
                      )
                      .toList(growable: false);

              return SliverSkeletonReveal(
                reduceMotion: reduceCardMotion,
                sliver: SliverMainAxisGroup(
                slivers: [
                  // 3. HERO CENTERPIECE: YT Music 3x3 Swipeable Speed Dial
                  if (allTracks.isNotEmpty)
                    SliverToBoxAdapter(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          ClassicMasthead(
                            key: ValueKey(_cardLoad),
                            reduceMotion: ref.watch(
                              appSettingsProvider.select((s) => s.reduceMotion),
                            ),
                            cleanMode: ref.watch(
                              appSettingsProvider
                                  .select((s) => s.classicCleanMode),
                            ),
                            onShuffle: () {
                              if (ref.read(appSettingsProvider).hapticsEnabled) {
                                HapticFeedback.selectionClick();
                              }
                              final queue = [...allTracks]..shuffle();
                              ref.read(audioControllerProvider.notifier)
                                  .playTrack(queue.first, queue: queue);
                            },
                          ),
                          // Swipeable 3-page 3x3 Speed Dial Grid
                          LayoutBuilder(
                            builder: (context, constraints) {
                              final gridWidth = constraints.maxWidth - 36;
                              final gridHeight = gridWidth.clamp(290.0, 420.0);
                              return SizedBox(
                                height: gridHeight,
                                child: HomeCardBurst(
                                  load: _cardLoad,
                                  reduceMotion: reduceCardMotion,
                                  child: PageView.builder(
                                    key: const Key('home_speed_dial_grid'),
                                    controller: _speedDialController,
                                    physics: SkiftScrollPhysics.page,
                                    itemCount: speedDialPageCount,
                                    onPageChanged: (p) =>
                                        _speedDialPageNotifier.value = p,
                                    itemBuilder: (context, pageIdx) {
                                      return RepaintBoundary(
                                        child: Padding(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 18,
                                          ),
                                          child: _SpeedDialGridPage(
                                            pageIndex: pageIdx,
                                            pageCount: speedDialPageCount,
                                            tracks: allTracks,
                                            activeTrackId: playbackSnap.trackId,
                                            isPlaying: playbackSnap.isPlaying,
                                            likedCount: likedCount,
                                            onPlayTrack: (track) {
                                              HapticFeedback.selectionClick();
                                              ref
                                                  .read(
                                                    audioControllerProvider
                                                        .notifier,
                                                  )
                                                  .playTrack(
                                                    track,
                                                    queue: allTracks,
                                                  );
                                            },
                                            onOpenLiked: () => _openLikedSheet(
                                              context,
                                              allTracks,
                                            ),
                                            onShuffleMore: () {
                                              if (allTracks.isEmpty) return;
                                              HapticFeedback.mediumImpact();
                                              final shuffled = [...allTracks]
                                                ..shuffle();
                                              ref
                                                  .read(
                                                    audioControllerProvider
                                                        .notifier,
                                                  )
                                                  .playTrack(
                                                    shuffled.first,
                                                    queue: shuffled,
                                                  );
                                            },
                                          ),
                                        ),
                                      );
                                    },
                                  ),
                                ),
                              );
                            },
                          ),
                          const SizedBox(height: 12),
                          // YT Music Speed Dial Page Indicator Dots (isolated ValueNotifier)
                          if (speedDialPageCount > 1)
                            ValueListenableBuilder<int>(
                              valueListenable: _speedDialPageNotifier,
                              builder: (context, rawPage, _) {
                                final safeSpeedDialPage =
                                    rawPage.clamp(0, speedDialPageCount - 1);
                                return Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: List.generate(
                                    speedDialPageCount,
                                    (i) {
                                      final active = i == safeSpeedDialPage;
                                      return GestureDetector(
                                        onTap: () =>
                                            _speedDialController.animateToPage(
                                          i,
                                          duration:
                                              const Duration(milliseconds: 260),
                                          curve: Curves.easeOutCubic,
                                        ),
                                        child: AnimatedContainer(
                                          duration:
                                              const Duration(milliseconds: 200),
                                          margin: const EdgeInsets.symmetric(
                                            horizontal: 4,
                                          ),
                                          width: active ? 30 : 8,
                                          height: 7,
                                          decoration: BoxDecoration(
                                            color: active
                                                ? (tokens.isMinimal
                                                    ? tokens.pureControl
                                                    : const Color(0xffab91ff))
                                                : tokens.inkMuted.withAlpha(115),
                                            borderRadius:
                                                BorderRadius.circular(999),
                                          ),
                                        ),
                                      );
                                    },
                                  ),
                                );
                              },
                            ),
                          const SizedBox(height: 26),
                        ],
                      ),
                    ),

                  // 4. Listen Again Shelf (fixed-extent horizontal ListView.builder)
                  if (listenAgain.isNotEmpty)
                    SliverToBoxAdapter(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _YtShelfHeader(
                            title: 'Listen again',
                            onPlayAll: () {
                              HapticFeedback.mediumImpact();
                              ref
                                  .read(audioControllerProvider.notifier)
                                  .playTrack(
                                    listenAgain.first,
                                    queue: listenAgain,
                                  );
                            },
                          ),
                          const SizedBox(height: 12),
                          SizedBox(
                            height: 214,
                            child: ListView.builder(
                              padding: const EdgeInsets.fromLTRB(18, 0, 6, 0),
                              scrollDirection: Axis.horizontal,
                              scrollCacheExtent:
                                  const ScrollCacheExtent.pixels(420),
                              physics: SkiftScrollPhysics.horizontal,
                              addAutomaticKeepAlives: false,
                              itemExtent: 182.0 + 12.0,
                              itemCount: listenAgain.length,
                              itemBuilder: (context, idx) {
                                final track = listenAgain[idx];
                                return Padding(
                                  padding: const EdgeInsets.only(right: 12),
                                  child: RepaintBoundary(
                                    child: _YtEditorialHitCard(
                                      track: track,
                                      isCurrent:
                                          playbackSnap.trackId == track.id,
                                      onTap: () {
                                        HapticFeedback.selectionClick();
                                        ref
                                            .read(
                                              audioControllerProvider.notifier,
                                            )
                                            .playTrack(
                                              track,
                                              queue: listenAgain,
                                            );
                                      },
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                          const SizedBox(height: 26),
                        ],
                      ),
                    ),

                  // 5. Real YouTube Music Home Shelves (lazy SliverList.builder)
                  if (filteredYtmShelves.isNotEmpty)
                    SliverList.builder(
                      addAutomaticKeepAlives: false,
                      addRepaintBoundaries: true,
                      itemCount: filteredYtmShelves.length,
                      itemBuilder: (context, idx) {
                        final filteredShelf = filteredYtmShelves[idx];
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 26),
                          child: YtmHomeShelfSection(
                            shelf: filteredShelf,
                            activeTrackId: playbackSnap.trackId,
                            onPlayTrack: (track, queue) => ref
                                .read(audioControllerProvider.notifier)
                                .playTrack(track, queue: queue),
                            onOpenCollection: (item) => YtmCollectionSheet.show(
                              context,
                              item: item,
                              onTrackMore: (t, q) =>
                                  _openTrackOptions(context, t, q),
                            ),
                            onTrackMore: (t, q) =>
                                _openTrackOptions(context, t, q),
                          ),
                        );
                      },
                    ),

                  if (!offlineMode && _loadingMoreYtmShelves)
                    const SliverToBoxAdapter(
                      child: Padding(
                        padding: EdgeInsets.fromLTRB(18, 0, 18, 22),
                        child: SkiftShimmer(
                          child: SkeletonBox(height: 180, radius: 14),
                        ),
                      ),
                    ),

                  // 6. TYFS Curved "Sonic Story" Live Telemetry Bento Sheet
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 26),
                      child: RepaintBoundary(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                          child: _SonicStoryBentoSheet(
                            key: const Key('home_audio_telemetry_sheet'),
                            vaultTrackCount: feed.serverVaultTracks.length,
                            onOpenFx: () => NowPlayingSheet.show(
                              context,
                              initialTab: NowPlayingTab.fx,
                            ),
                            onCycleQuality: () {
                              HapticFeedback.selectionClick();
                              ref.read(audioFxProvider.notifier).cycleQuality();
                            },
                            onOpenPlayer: () => NowPlayingSheet.show(context),
                            onOpenLiked: () =>
                                _openLikedSheet(context, allTracks),
                            onOpenRadio: () {
                              HapticFeedback.selectionClick();
                              ref.read(activeTabProvider.notifier).state = 2;
                            },
                            onOpenDeck: () {
                              HapticFeedback.selectionClick();
                              ref.read(activeTabProvider.notifier).state = 3;
                            },
                          ),
                        ),
                      ),
                    ),
                  ),

                  // Server Vault Tracks (lazy SliverList.builder)
                  if (vaultTracks.isNotEmpty) ...[
                    SliverToBoxAdapter(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _YtShelfHeader(
                            eyebrow: offlineMode
                                ? 'ALL LOCAL MUSIC · PLAYABLE OFFLINE'
                                : 'SERVER & STEM-READY MASTERS',
                            title:
                                offlineMode ? 'On this device' : 'Skift crate',
                            onPlayAll: () {
                              HapticFeedback.mediumImpact();
                              ref
                                  .read(audioControllerProvider.notifier)
                                  .playTrack(
                                    vaultTracks.first,
                                    queue: vaultTracks,
                                  );
                            },
                          ),
                          const SizedBox(height: 10),
                        ],
                      ),
                    ),
                    SliverPadding(
                      padding: const EdgeInsets.symmetric(horizontal: 18),
                      sliver: SliverList.builder(
                        addAutomaticKeepAlives: false,
                        addRepaintBoundaries: true,
                        itemCount: vaultTracks.length,
                        itemBuilder: (context, idx) {
                          final track = vaultTracks[idx];
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: _YtMusicTrackRow(
                              track: track,
                              isCurrent: playbackSnap.trackId == track.id,
                              onTap: () => ref
                                  .read(audioControllerProvider.notifier)
                                  .playTrack(track, queue: vaultTracks),
                              onMore: () => _openTrackOptions(
                                context,
                                track,
                                vaultTracks,
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ],

                  if (feed.statusBanner != null)
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(18, 14, 18, 0),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 11,
                          ),
                          decoration: BoxDecoration(
                            color: tokens.surface,
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(color: tokens.border),
                          ),
                          child: Row(
                            children: [
                              Container(
                                width: 8,
                                height: 8,
                                decoration: BoxDecoration(
                                  color: tokens.accent,
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  feed.statusBanner!,
                                  style: context.text.bodySmall,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),

                  // Clearance for Glass Mini-Player + Floating TYFS Pill Dock
                  SliverToBoxAdapter(
                    child: SizedBox(
                      height: MediaQuery.paddingOf(context).bottom + 196,
                    ),
                  ),
                ],
              ),
              );
            },
          ),
                ],
              ),
            ),
          ),
        ),
      ],
    ).withClassicArt(context);
  }
}

/// 3x3 YT Music Speed Dial Grid page.
/// - Page 0, Slot 6 (bottom-left): TYFS Electric Violet "Liked music" tile
/// - Last page (3rd slide), Slot 8 (bottom-right): TYFS dark 3-dot random music player tile
/// - All remaining slots: Full-bleed artwork tiles with bottom title overlay
/// Isolated profile avatar badge so `authProvider` changes never rebuild the
/// entire Home feed.
class _HomeProfileAvatarBadge extends ConsumerWidget {
  const _HomeProfileAvatarBadge();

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

class _SpeedDialGridPage extends StatelessWidget {
  const _SpeedDialGridPage({
    required this.pageIndex,
    required this.pageCount,
    required this.tracks,
    required this.activeTrackId,
    required this.isPlaying,
    required this.likedCount,
    required this.onPlayTrack,
    required this.onOpenLiked,
    required this.onShuffleMore,
  });

  final int pageIndex;
  final int pageCount;
  final List<MediaTrack> tracks;
  final String? activeTrackId;
  final bool isPlaying;
  final int likedCount;
  final ValueChanged<MediaTrack> onPlayTrack;
  final VoidCallback onOpenLiked;
  final VoidCallback onShuffleMore;

  @override
  Widget build(BuildContext context) {
    if (tracks.isEmpty) {
      return const SizedBox.shrink();
    }
    MediaTrack trackAt(int offset) => tracks[offset % tracks.length];

    Widget buildSlot(int slot) {
      if (pageIndex == 0 && slot == 6) {
        return _LikedMusicSpeedDialTile(
          likedCount: likedCount,
          onTap: onOpenLiked,
        );
      }
      if (pageIndex == pageCount - 1 && slot == 8) {
        return _MoreMixSpeedDialTile(onTap: onShuffleMore);
      }

      final trackOffset = pageIndex == 0
          ? (slot < 6 ? slot : slot - 1)
          : (8 + (pageIndex - 1) * 9 + slot);
      final track = trackAt(trackOffset);
      final isActive = activeTrackId == track.id;

      return _SpeedDialTrackTile(
        track: track,
        isActive: isActive,
        isPlaying: isActive && isPlaying,
        onTap: () => onPlayTrack(track),
      );
    }

    return HomeCardGrid(
      columns: 3,
      gap: 8,
      children: List.generate(9, buildSlot),
    );
  }
}

class _SpeedDialTrackTile extends StatelessWidget {
  const _SpeedDialTrackTile({
    required this.track,
    required this.isActive,
    required this.isPlaying,
    required this.onTap,
  });

  final MediaTrack track;
  final bool isActive;
  final bool isPlaying;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(15),
          border: Border.all(
            color: isActive ? context.tokens.accent : Colors.transparent,
            width: isActive ? 2 : 0,
          ),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(13),
          child: Stack(
            fit: StackFit.expand,
            children: [
              LayoutBuilder(
                builder: (_, c) => TrackArtwork(
                  imageUrl: track.artworkUrl,
                  localPath: track.localCoverPath,
                  seed: track.accentSeed,
                  size: c.maxWidth,
                  radius: 0,
                  isLive: track.isLive,
                ),
              ),
              // YT Music crisp bottom legibility scrim
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Colors.transparent,
                      Color(0x28000000),
                      Color(0xDA000000),
                    ],
                    stops: [0.35, 0.68, 1.0],
                  ),
                ),
              ),
              if (isActive)
                Positioned(
                  top: 6,
                  right: 6,
                  child: Container(
                    padding: EdgeInsets.symmetric(
                      horizontal: isPlaying ? 6 : 5,
                      vertical: isPlaying ? 4 : 3,
                    ),
                    decoration: BoxDecoration(
                      color: context.tokens.accent,
                      borderRadius: BorderRadius.circular(999),
                      boxShadow: isPlaying
                          ? [
                              BoxShadow(
                                color: context.tokens.accent.withAlpha(115),
                                blurRadius: 8,
                                offset: const Offset(0, 1),
                              ),
                            ]
                          : null,
                    ),
                    child: isPlaying
                        ? AnimatedPlayingBars(
                            key: const Key('speed_dial_playing_indicator'),
                            width: 13,
                            height: 10,
                            color: context.tokens.onAccent,
                          )
                        : TyfsIcon(
                            TyfsIconGlyph.play,
                            size: 11,
                            color: context.tokens.onAccent,
                          ),
                  ),
                ),
              Positioned(
                left: 7,
                right: 7,
                bottom: 7,
                child: Text(
                  context.musicTitle(track.title),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.titleSmall?.copyWith(
                    color: Colors.white,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    shadows: const [
                      Shadow(color: Colors.black87, blurRadius: 6),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ).orcaSong(track.id, onTap);
  }
}

/// YT Music's iconic bottom-left "Liked music" Speed Dial card featuring a
/// smooth abstract obsidian-cobalt-cyan-vermilion mesh gradient with subtle
/// analog film-grain texture.
class _LikedMusicSpeedDialTile extends StatelessWidget {
  const _LikedMusicSpeedDialTile({
    required this.likedCount,
    required this.onTap,
  });

  final int likedCount;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: GestureDetector(
        key: const Key('speed_dial_liked_tile'),
        onTap: onTap,
        child: ClipRRect(
        borderRadius: BorderRadius.circular(15),
        child: Stack(
          fit: StackFit.expand,
          children: [
            // Layered abstract mesh gradient + fine noisy film-grain texture
            const CustomPaint(
              painter: _LikedMeshGradientPainter(),
            ),
            // Subtle bottom readability scrim so white typography stays crisp
            // over the luminous sunset-coral & frosted-ice lower mesh bloom
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  stops: [0.46, 1.0],
                  colors: [
                    Color(0x00000000),
                    Color(0x8A05060C),
                  ],
                ),
              ),
            ),
            // Hairline translucent specular glass rim
            DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(15),
                border: Border.all(
                  color: Colors.white.withAlpha(42),
                  width: 0.85,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(9),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Spacer(),
                  const Center(
                    child: SizedBox(
                      width: 54,
                      height: 50,
                      child: CustomPaint(
                        painter: _SculptedLikedHeartPainter(),
                      ),
                    ),
                  ),
                  const Spacer(),
                  // Signature progress accent bar
                  ClipRRect(
                    borderRadius: BorderRadius.circular(999),
                    child: SizedBox(
                      height: 3.2,
                      child: Row(
                        children: [
                          const Expanded(
                            flex: 4,
                            child: ColoredBox(color: Colors.white),
                          ),
                          Expanded(
                            flex: 6,
                            child: ColoredBox(color: Colors.white.withAlpha(88)),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Liked music',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: context.text.titleSmall?.copyWith(
                            color: Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            shadows: const [
                              Shadow(
                                color: Color(0x88000000),
                                blurRadius: 6,
                                offset: Offset(0, 1),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const TyfsIcon(
                        TyfsIconGlyph.chevronRight,
                        size: 12,
                        color: Colors.white,
                        strokeWidth: 2,
                      ),
                    ],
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

/// Smooth multi-lobe abstract mesh gradient (velvet obsidian -> deep sapphire
/// -> Arctic ice cyan -> fiery crimson-vermilion -> glowing sunset coral)
/// finished with subtle deterministic film grain.
class _LikedMeshGradientPainter extends CustomPainter {
  const _LikedMeshGradientPainter();

  // Precomputed once with fixed seed 1337 so paint() never allocates math.Random
  // while producing identical pixel coordinates across every paint.
  static final ({List<Offset> light, List<Offset> dark}) _kGrainFracs = () {
    final rng = math.Random(1337);
    const grainCount = 460;
    final light = <Offset>[];
    final dark = <Offset>[];
    for (var i = 0; i < grainCount; i++) {
      final pt = Offset(rng.nextDouble(), rng.nextDouble());
      if (i.isEven) {
        light.add(pt);
      } else {
        dark.add(pt);
      }
    }
    return (
      light: List<Offset>.unmodifiable(light),
      dark: List<Offset>.unmodifiable(dark),
    );
  }();

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;

    // 1. Deep velvet midnight base
    canvas.drawRect(rect, Paint()..color = const Color(0xFF03050B));

    void drawLobe({
      required Offset centerFrac,
      required double radiusScale,
      required List<Color> colors,
      required List<double> stops,
    }) {
      canvas.drawRect(
        rect,
        Paint()
          ..shader = RadialGradient(
            center: Alignment(
              (centerFrac.dx - 0.5) * 2.0,
              (centerFrac.dy - 0.5) * 2.0,
            ),
            radius: radiusScale * 1.05,
            colors: colors,
            stops: stops,
          ).createShader(rect)
          ..blendMode = BlendMode.srcOver,
      );
    }

    // 2. Upper-right oceanic cobalt -> cerulean sweep
    drawLobe(
      centerFrac: const Offset(0.86, 0.14),
      radiusScale: 0.96,
      colors: const [
        Color(0xFF2882A8),
        Color(0xEE124070),
        Color(0xBB071C3C),
        Color(0x0003050B),
      ],
      stops: const [0.0, 0.36, 0.68, 1.0],
    );

    // 3. Right / lower-right luminous Arctic pearl-cyan mist bloom
    drawLobe(
      centerFrac: const Offset(1.0, 0.66),
      radiusScale: 0.92,
      colors: const [
        Color(0xFFF0F7FA),
        Color(0xE8B9E1F0),
        Color(0xAA4395B8),
        Color(0x000A2647),
      ],
      stops: const [0.0, 0.34, 0.66, 1.0],
    );

    // 4. Bottom-left fiery crimson -> vermilion flare
    drawLobe(
      centerFrac: const Offset(0.02, 0.92),
      radiusScale: 0.88,
      colors: const [
        Color(0xFFD9260E),
        Color(0xF0EB4E22),
        Color(0x99F26F38),
        Color(0x0003050B),
      ],
      stops: const [0.0, 0.38, 0.70, 1.0],
    );

    // 5. Bottom-center warm sunset tangerine-apricot bridge
    drawLobe(
      centerFrac: const Offset(0.48, 0.98),
      radiusScale: 0.80,
      colors: const [
        Color(0xFFF77D3E),
        Color(0xDCF69B66),
        Color(0x55F7BD96),
        Color(0x00F7BD96),
      ],
      stops: const [0.0, 0.40, 0.72, 1.0],
    );

    // 6. Top-left deep obsidian shadow contour carving dramatic contrast
    drawLobe(
      centerFrac: const Offset(0.14, 0.14),
      radiusScale: 0.76,
      colors: const [
        Color(0xFF010206),
        Color(0xF203060E),
        Color(0x80060F24),
        Color(0x00060F24),
      ],
      stops: const [0.0, 0.44, 0.74, 1.0],
    );

    // 7. Subtle organic film-grain / noisy texture overlay (cached normalized coords)
    final lightDots = List<Offset>.generate(
      _kGrainFracs.light.length,
      (i) => Offset(
        _kGrainFracs.light[i].dx * size.width,
        _kGrainFracs.light[i].dy * size.height,
      ),
      growable: false,
    );
    final darkDots = List<Offset>.generate(
      _kGrainFracs.dark.length,
      (i) => Offset(
        _kGrainFracs.dark[i].dx * size.width,
        _kGrainFracs.dark[i].dy * size.height,
      ),
      growable: false,
    );
    canvas.drawPoints(
      PointMode.points,
      lightDots,
      Paint()
        ..color = Colors.white.withAlpha(16)
        ..strokeWidth = 1.15
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawPoints(
      PointMode.points,
      darkDots,
      Paint()
        ..color = Colors.black.withAlpha(18)
        ..strokeWidth = 1.15
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(covariant _LikedMeshGradientPainter oldDelegate) => false;
}

/// Bespoke 3D liquid-glass sculpted heart centerpiece crafted for the abstract
/// mesh Liked tile: plump Bezier silhouette, subsurface cyan/vermilion bounce
/// caustics, specular glass crescent highlight, and beveled crystal rim.
class _SculptedLikedHeartPainter extends CustomPainter {
  const _SculptedLikedHeartPainter();

  Path _buildHeartPath(Size s) {
    final w = s.width;
    final h = s.height;
    return Path()
      ..moveTo(w * 0.50, h * 0.30)
      ..cubicTo(
        w * 0.44,
        h * 0.12,
        w * 0.14,
        h * 0.10,
        w * 0.11,
        h * 0.36,
      )
      ..cubicTo(
        w * 0.08,
        h * 0.58,
        w * 0.31,
        h * 0.76,
        w * 0.50,
        h * 0.90,
      )
      ..cubicTo(
        w * 0.69,
        h * 0.76,
        w * 0.92,
        h * 0.58,
        w * 0.89,
        h * 0.36,
      )
      ..cubicTo(
        w * 0.86,
        h * 0.10,
        w * 0.56,
        h * 0.12,
        w * 0.50,
        h * 0.30,
      )
      ..close();
  }

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final rect = Offset.zero & size;
    final heart = _buildHeartPath(size);

    // 1. Subtle ambient back-aura blending cool cyan & warm coral behind jewel
    canvas.drawCircle(
      Offset(w * 0.62, h * 0.36),
      w * 0.34,
      Paint()
        ..color = const Color(0x40A8E4F7)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 12),
    );
    canvas.drawCircle(
      Offset(w * 0.36, h * 0.66),
      w * 0.32,
      Paint()
        ..color = const Color(0x48FF6E3D)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 12),
    );

    // 2. Sculpted cast drop shadow lifting the jewel off the mesh canvas
    canvas.drawPath(
      heart.shift(const Offset(0, 4.2)),
      Paint()
        ..color = Colors.black.withAlpha(115)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6.5),
    );

    // 3. Liquid-glass body fill + internal subsurface light bounce & caustics
    canvas.save();
    canvas.clipPath(heart);

    // Pearlescent frosted glass base body
    canvas.drawRect(
      rect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          stops: [0.0, 0.45, 0.78, 1.0],
          colors: [
            Color(0xFAFFFFFF),
            Color(0xE8E3F2FA),
            Color(0xDCE8D6D4),
            Color(0xE6F7BFA8),
          ],
        ).createShader(rect),
    );

    // Subsurface warm vermilion bounce light hugging the lower-left volume
    canvas.drawCircle(
      Offset(w * 0.24, h * 0.72),
      w * 0.46,
      Paint()
        ..shader = const RadialGradient(
          colors: [
            Color(0x90FF5E2B),
            Color(0x38FF8852),
            Color(0x00FF8852),
          ],
          stops: [0.0, 0.48, 1.0],
        ).createShader(
          Rect.fromCircle(
            center: Offset(w * 0.24, h * 0.72),
            radius: w * 0.46,
          ),
        ),
    );

    // Subsurface Arctic ice-cyan refraction on the upper-right lobe
    canvas.drawCircle(
      Offset(w * 0.78, h * 0.32),
      w * 0.44,
      Paint()
        ..shader = const RadialGradient(
          colors: [
            Color(0x888CE0FA),
            Color(0x2E439CC2),
            Color(0x00439CC2),
          ],
          stops: [0.0, 0.50, 1.0],
        ).createShader(
          Rect.fromCircle(
            center: Offset(w * 0.78, h * 0.32),
            radius: w * 0.44,
          ),
        ),
    );

    // Pillowed 3D inner depth shadow near core-bottom for sculptural volume
    canvas.drawCircle(
      Offset(w * 0.50, h * 0.58),
      w * 0.36,
      Paint()
        ..shader = const RadialGradient(
          colors: [
            Color(0x28060B1A),
            Color(0x00060B1A),
          ],
        ).createShader(
          Rect.fromCircle(
            center: Offset(w * 0.50, h * 0.58),
            radius: w * 0.36,
          ),
        ),
    );

    // Glossy left-lobe curved specular ribbon (liquid-glass reflection)
    final leftSpec = Path()
      ..moveTo(w * 0.21, h * 0.43)
      ..cubicTo(
        w * 0.19,
        h * 0.28,
        w * 0.30,
        h * 0.20,
        w * 0.41,
        h * 0.25,
      );
    canvas.drawPath(
      leftSpec,
      Paint()
        ..color = Colors.white.withAlpha(155)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4.6
        ..strokeCap = StrokeCap.round
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.2),
    );
    canvas.drawPath(
      leftSpec,
      Paint()
        ..color = Colors.white.withAlpha(235)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0
        ..strokeCap = StrokeCap.round,
    );

    // Secondary delicate specular accent on the right upper lobe
    final rightSpec = Path()
      ..moveTo(w * 0.65, h * 0.22)
      ..quadraticBezierTo(w * 0.77, h * 0.23, w * 0.80, h * 0.34);
    canvas.drawPath(
      rightSpec,
      Paint()
        ..color = Colors.white.withAlpha(185)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6
        ..strokeCap = StrokeCap.round,
    );

    // Crisp pinpoint specular star glint on upper-left shoulder
    canvas.drawCircle(
      Offset(w * 0.27, h * 0.27),
      1.7,
      Paint()..color = Colors.white,
    );

    // Lower-right crystal internal caustic rim glow
    final bottomCaustic = Path()
      ..moveTo(w * 0.52, h * 0.82)
      ..quadraticBezierTo(w * 0.72, h * 0.68, w * 0.81, h * 0.48);
    canvas.drawPath(
      bottomCaustic,
      Paint()
        ..color = const Color(0xAAFFFFFF)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0
        ..strokeCap = StrokeCap.round
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.4),
    );

    canvas.restore();

    // 4. Razor-sharp beveled crystal edge rim
    canvas.drawPath(
      heart,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color(0xF5FFFFFF),
            Color(0x95BCE8F7),
            Color(0xC0FFD5BE),
          ],
        ).createShader(rect)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.35
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(covariant _SculptedLikedHeartPainter oldDelegate) => false;
}

/// YT Music's bottom-right 3-dot Speed Dial tile styled with TYFS glowing dots.
class _MoreMixSpeedDialTile extends StatelessWidget {
  const _MoreMixSpeedDialTile({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return GestureDetector(
      key: const Key('speed_dial_mix_tile'),
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(15),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              tokens.surfaceHigh,
              tokens.surface,
            ],
          ),
          border: Border.all(color: tokens.border),
        ),
        child: Stack(
          children: [
            Align(
              alignment: const Alignment(-0.46, -0.46),
              child: _GlowDot(
                color: tokens.monochromeArt
                    ? tokens.ink
                    : SkiftPalette.neonMagenta,
              ),
            ),
            Align(
              alignment: Alignment.center,
              child: _GlowDot(
                color: tokens.monochromeArt
                    ? tokens.inkMuted
                    : SkiftPalette.electricViolet,
              ),
            ),
            Align(
              alignment: const Alignment(0.46, 0.46),
              child: _GlowDot(
                color: tokens.monochromeArt
                    ? tokens.ink.withAlpha(190)
                    : tokens.sunnyYellow,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _GlowDot extends StatelessWidget {
  const _GlowDot({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 17,
      height: 17,
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
        boxShadow: [
          BoxShadow(
            color: color.withAlpha(110),
            blurRadius: 10,
          ),
        ],
      ),
    );
  }
}

class _YtShelfHeader extends StatelessWidget {
  const _YtShelfHeader({
    this.eyebrow = '',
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
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 18),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (eyebrow.trim().isNotEmpty) ...[
                  Text(
                    eyebrow.toUpperCase(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: SkiftTheme.mono(
                      color: tokens.inkMuted,
                      size: 10,
                      letterSpacing: 0.9,
                    ),
                  ),
                  const SizedBox(height: 2),
                ],
                Text(
                  title,
                  style: context.text.headlineMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ),
          if (onPlayAll != null) ...[
            const SizedBox(width: 10),
            GestureDetector(
              onTap: onPlayAll,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: isDark ? Colors.transparent : const Color(0xFFF8F6F3),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: isDark ? tokens.border : const Color(0xFFD4CFC6),
                  ),
                ),
                child: Text(
                  'Play all',
                  style: context.text.bodySmall?.copyWith(
                    color: isDark ? tokens.ink : const Color(0xFF2B2824),
                    fontWeight: FontWeight.w700,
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

/// Large horizontal YT Music featured card ("HITS OF 2026 SO FAR" layout)
/// upgraded with TYFS bold typography and crisp top-left play glyph.
class _YtEditorialHitCard extends StatelessWidget {
  const _YtEditorialHitCard({
    required this.track,
    required this.isCurrent,
    required this.onTap,
  });

  final MediaTrack track;
  final bool isCurrent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return GestureDetector(
      onTap: onTap,
      child: SizedBox(
        width: 182,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              height: 158,
              width: 182,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: isCurrent ? tokens.accent : tokens.border,
                  width: isCurrent ? 1.8 : 1,
                ),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(18.5),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    TrackArtwork(
                      imageUrl: track.artworkUrl,
                      localPath: track.localCoverPath,
                      seed: track.accentSeed,
                      size: 182,
                      radius: 0,
                      isLive: track.isLive,
                    ),
                    const DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            Color(0x30000000),
                            Colors.transparent,
                            Color(0xD8000000),
                          ],
                          stops: [0.0, 0.42, 1.0],
                        ),
                      ),
                    ),
                    // Top-left circular play glyph (YT Music Hits badge)
                    Positioned(
                      left: 10,
                      top: 10,
                      child: Container(
                        width: 28,
                        height: 28,
                        decoration: BoxDecoration(
                          color: Colors.black.withAlpha(140),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: Colors.white.withAlpha(110),
                          ),
                        ),
                        child: const Center(
                          child: TyfsIcon(
                            TyfsIconGlyph.play,
                            size: 13.5,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      right: 10,
                      top: 10,
                      child: SourceBadge(
                        provider: track.provider,
                        compact: true,
                      ),
                    ),
                    if (track.isLosslessAvailable)
                      Positioned(
                        left: 10,
                        bottom: 10,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: tokens.accent,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            'HI-RES',
                            style: SkiftTheme.mono(
                              color: tokens.onAccent,
                              size: 8.5,
                              weight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ).orcaSong(track.id, onTap),
            const SizedBox(height: 8),
            Text(
              context.musicTitle(track.title),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: context.text.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              context.musicArtist(track.artist),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: context.text.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}

/// Interactive TYFS Curved "Sonic Story" Bento Sheet directly echoing TYFS
/// Screen 3 (Electric Violet, Sunny Yellow Donut, Tangerine Spectrum, Acid Lime
/// Scalloped Seal, Coral Red Comparison Card) backed by live Skift audio state.
///
/// Plays a choreographed one-shot (non-looping) telemetry reveal every time
/// the user scrolls this sheet into the visible viewport, re-arming cleanly
/// only after it leaves the viewport completely.
class _SonicStoryBentoSheet extends ConsumerStatefulWidget {
  const _SonicStoryBentoSheet({
    required this.vaultTrackCount,
    required this.onOpenFx,
    required this.onCycleQuality,
    required this.onOpenPlayer,
    required this.onOpenLiked,
    required this.onOpenRadio,
    required this.onOpenDeck,
    super.key,
  });

  final int vaultTrackCount;
  final VoidCallback onOpenFx;
  final VoidCallback onCycleQuality;
  final VoidCallback onOpenPlayer;
  final VoidCallback onOpenLiked;
  final VoidCallback onOpenRadio;
  final VoidCallback onOpenDeck;

  @override
  ConsumerState<_SonicStoryBentoSheet> createState() =>
      _SonicStoryBentoSheetState();
}

class _SonicStoryBentoSheetState extends ConsumerState<_SonicStoryBentoSheet>
    with SingleTickerProviderStateMixin {
  static const Duration _triggerDelay = Duration(milliseconds: 160);
  static const Duration _revealDuration = Duration(milliseconds: 1450);
  static const double _kScrollThrottlePx = 24.0;

  late final AnimationController _ctrl;
  ScrollableState? _scrollable;
  ScrollPosition? _scrollPosition;
  ValueNotifier<bool>? _scrollingNotifier;
  double? _lastEvalScrollOffset;
  Timer? _delayTimer;
  bool _inView = false;
  bool _deactivated = false;
  bool _visibilityCheckScheduled = false;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: _revealDuration,
      value: 0.0,
    );
    _scheduleVisibilityCheck();
  }

  @override
  void activate() {
    super.activate();
    _deactivated = false;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _deactivated = false;
    final nextScrollable = Scrollable.maybeOf(context);
    final nextPos = nextScrollable?.position;
    _scrollable = nextScrollable;
    if (_scrollPosition != nextPos) {
      _detachScrollListeners();
      _scrollPosition = nextPos;
      _scrollingNotifier = nextPos?.isScrollingNotifier;
      _scrollPosition?.addListener(_onScrollChanged);
      _scrollingNotifier?.addListener(_onScrollActivityChanged);
    }
    _scheduleVisibilityCheck();
  }

  void _detachScrollListeners() {
    _scrollPosition?.removeListener(_onScrollChanged);
    _scrollingNotifier?.removeListener(_onScrollActivityChanged);
    _scrollPosition = null;
    _scrollingNotifier = null;
    _scrollable = null;
    _lastEvalScrollOffset = null;
  }

  @override
  void deactivate() {
    _deactivated = true;
    _delayTimer?.cancel();
    _delayTimer = null;
    _detachScrollListeners();
    super.deactivate();
  }

  @override
  void dispose() {
    _deactivated = true;
    _delayTimer?.cancel();
    _delayTimer = null;
    _detachScrollListeners();
    _ctrl.dispose();
    super.dispose();
  }

  void _onScrollChanged() {
    if (!mounted || _deactivated) return;
    final pixels = _scrollPosition?.pixels;
    if (_lastEvalScrollOffset != null &&
        pixels != null &&
        (pixels - _lastEvalScrollOffset!).abs() < _kScrollThrottlePx) {
      return;
    }
    _scheduleVisibilityCheck();
  }

  void _onScrollActivityChanged() {
    if (!mounted || _deactivated) return;
    // Always force a final visibility evaluation when scrolling settles so
    // slow incremental scrolls (< 24px steps) near the threshold never stall.
    if (_scrollingNotifier?.value == false) {
      _lastEvalScrollOffset = null;
      _scheduleVisibilityCheck();
    }
  }

  void _scheduleVisibilityCheck() {
    if (_visibilityCheckScheduled || _deactivated) return;
    _visibilityCheckScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _visibilityCheckScheduled = false;
      if (!mounted || _deactivated) return;
      _evaluateVisibility();
    });
  }

  void _evaluateVisibility() {
    if (!mounted || _deactivated) return;
    _lastEvalScrollOffset = _scrollPosition?.pixels;
    final renderObject = context.findRenderObject();
    if (renderObject is! RenderBox ||
        !renderObject.attached ||
        !renderObject.hasSize) {
      return;
    }

    final reduceMotion = ref.read(appSettingsProvider).reduceMotion;
    if (reduceMotion) {
      _delayTimer?.cancel();
      _delayTimer = null;
      _inView = true;
      if (_ctrl.value != 1.0) {
        _ctrl.value = 1.0;
      }
      return;
    }

    final scrollable = _scrollable;
    final scrollableBox = (scrollable != null && scrollable.mounted)
        ? scrollable.context.findRenderObject()
        : null;
    final double viewportHeight;
    final double top;
    if (scrollableBox is RenderBox &&
        scrollableBox.attached &&
        scrollableBox.hasSize) {
      viewportHeight = scrollableBox.size.height;
      top = renderObject.localToGlobal(Offset.zero, ancestor: scrollableBox).dy;
    } else {
      final view = WidgetsBinding.instance.platformDispatcher.implicitView;
      viewportHeight =
          view != null ? (view.physicalSize.height / view.devicePixelRatio) : 800.0;
      top = renderObject.localToGlobal(Offset.zero).dy;
    }

    final height = renderObject.size.height;
    final bottom = top + height;

    // Completely outside viewport -> cancel any pending reveal and re-arm off-screen.
    if (bottom <= 0.0 || top >= viewportHeight) {
      _delayTimer?.cancel();
      _delayTimer = null;
      if (_inView) {
        _inView = false;
        _ctrl.stop();
        _ctrl.value = 0.0;
      }
      return;
    }

    // Account for Home's floating bottom dock (~96px) so slow scrolls don't
    // fire while the telemetry cards are still tucked behind the dock.
    final dockInset = (viewportHeight * 0.12).clamp(48.0, 96.0);
    final usableBottom = (viewportHeight - dockInset).clamp(120.0, viewportHeight);
    final visibleTop = top.clamp(0.0, usableBottom);
    final visibleBottom = bottom.clamp(0.0, usableBottom);
    final visiblePx = visibleBottom - visibleTop;
    final triggerThreshold = (height * 0.36).clamp(96.0, 175.0);

    if (!_inView && visiblePx >= triggerThreshold && _delayTimer == null) {
      _delayTimer = Timer(_triggerDelay, () {
        _delayTimer = null;
        if (!mounted || _deactivated || _inView) return;
        _inView = true;
        _ctrl.forward(from: 0.0);
      });
    } else if (!_inView && visiblePx < triggerThreshold * 0.6) {
      // User backed away before the smooth onset delay elapsed.
      _delayTimer?.cancel();
      _delayTimer = null;
    }
  }

  double _seg(
    double t,
    double start,
    double end, [
    Curve curve = Curves.easeOutQuart,
  ]) {
    if (t <= start) return 0.0;
    if (t >= end) return 1.0;
    return curve.transform(((t - start) / (end - start)).clamp(0.0, 1.0));
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion = ref.watch(
      appSettingsProvider.select((s) => s.reduceMotion),
    );
    if (reduceMotion && _ctrl.value != 1.0) {
      _ctrl.value = 1.0;
    }

    final fx = ref.watch(audioFxProvider);
    final likedCount = ref.watch(
      favoriteTrackIdsProvider.select((s) => s.length),
    );
    final localCount = ref.watch(
      localLibraryProvider.select((s) => s.tracks.length),
    );
    final seed = ref.watch(
      audioControllerProvider.select((s) => s.currentTrack?.accentSeed ?? 42),
    );
    final savedCount = likedCount + widget.vaultTrackCount + localCount;

    return AnimatedBuilder(
      animation: _ctrl,
      builder: (context, _) {
        final t = reduceMotion ? 1.0 : _ctrl.value;

        final speedCountT = _seg(t, 0.00, 0.50, Curves.easeOutExpo);
        final dialRevealT = _seg(t, 0.06, 0.68, Curves.linear);
        final spectrumBarsT = _seg(t, 0.14, 0.84, Curves.linear);
        final sealSpinT = _seg(t, 0.26, 0.80, Curves.easeOutCubic);
        final savedCountT = _seg(t, 0.28, 0.86, Curves.easeOutCubic);
        final radioBar1T = _seg(t, 0.36, 0.88, Curves.easeOutQuart);
        final radioBar2T = _seg(t, 0.48, 1.00, Curves.easeOutQuart);

        final animatedSpeed =
            t >= 0.99 ? fx.speed : (fx.speed * speedCountT);
        final animatedSaved =
            t >= 0.99 ? savedCount : (savedCount * savedCountT).round();

        return TyfsCurvedSheet(
          padding: const EdgeInsets.fromLTRB(14, 24, 14, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Row(
                  children: [
                    Text(
                      'Audio telemetry',
                      style: context.text.titleLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const Spacer(),
                    TyfsCircleButton(
                      icon: TyfsIconGlyph.arrowUpRight,
                      size: 36,
                      iconSize: 16,
                      semanticLabel: 'Open Sound Lab',
                      onTap: widget.onOpenDeck,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              // Row 1: Electric Violet Vibe Card + Sunny Yellow Quality Donut
              Row(
                children: [
                  Expanded(
                    child: GestureDetector(
                      onTap: widget.onOpenFx,
                      child: Container(
                        height: 136,
                        padding: const EdgeInsets.all(15),
                        decoration: BoxDecoration(
                          color: SkiftPalette.electricViolet,
                          borderRadius: BorderRadius.circular(26),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Text(
                                  'Vibe FX',
                                  style: context.text.bodySmall?.copyWith(
                                    color: Colors.white.withAlpha(225),
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                const Spacer(),
                                Container(
                                  width: 26,
                                  height: 26,
                                  decoration: BoxDecoration(
                                    color: Colors.white.withAlpha(36),
                                    shape: BoxShape.circle,
                                  ),
                                  child: const Center(
                                    child: TyfsIcon(
                                      TyfsIconGlyph.arrowUpRight,
                                      size: 13,
                                      color: Colors.white,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const Spacer(),
                            Text(
                              '${animatedSpeed.toStringAsFixed(2)}x',
                              style: SkiftTheme.display(
                                color: Colors.white,
                                size: 28,
                                weight: FontWeight.w700,
                                height: 1.0,
                                letterSpacing: -1.1,
                                fontFamily: context.tokens.fontFamily,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              fx.activeMacro.label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: SkiftTheme.mono(
                                color: Colors.white.withAlpha(220),
                                size: 9.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  SizedBox(
                    width: 136,
                    height: 136,
                    child: TyfsDonutMetric(
                      title: 'Stream\nQuality',
                      centerValue: fx.quality == StreamQuality.lossless
                          ? 'FLAC'
                          : (fx.quality == StreamQuality.opus
                              ? 'OPUS'
                              : 'AUTO'),
                      subLabel: fx.quality == StreamQuality.lossless
                          ? '96kHz'
                          : (fx.quality == StreamQuality.opus
                              ? '256k'
                              : 'HI-RES'),
                      satelliteLabel:
                          fx.quality == StreamQuality.lossless ? '24b' : 'HQ',
                      revealProgress: dialRevealT,
                      onTap: widget.onCycleQuality,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              // Row 2: Tangerine Orange Wide Spectrum Banner
              TyfsSpectrumBannerCard(
                title: 'Harmonic Engine',
                pillValue: 'Pitch ${fx.pitch.toStringAsFixed(2)}x',
                pillSubtitle: fx.selectedAutoEq?.model ?? 'AUTOEQ FLAT',
                seed: seed,
                revealProgress: spectrumBarsT,
                onTap: widget.onOpenPlayer,
              ),
              const SizedBox(height: 10),
              // Row 3: Neon Magenta Scalloped Seal + Vivid Rose Radio Card
              Row(
                children: [
                  Transform.rotate(
                    angle: -0.14 * (1 - sealSpinT),
                    child: TyfsScallopedSeal(
                      size: 126,
                      onTap: widget.onOpenLiked,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            'Saved',
                            style: context.text.bodySmall?.copyWith(
                              color: SkiftPalette.deepPlumInk,
                              fontWeight: FontWeight.w600,
                              fontSize: 11,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '$animatedSaved',
                            style: SkiftTheme.display(
                              color: SkiftPalette.deepPlumInk,
                              size: 28,
                              weight: FontWeight.w800,
                              height: 1.0,
                              letterSpacing: -1.0,
                              fontFamily: context.tokens.fontFamily,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'LIKED + CRATE',
                            textAlign: TextAlign.center,
                            style: SkiftTheme.mono(
                              color: SkiftPalette.deepPlumInk,
                              size: 8,
                              weight: FontWeight.w800,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: GestureDetector(
                      onTap: widget.onOpenRadio,
                      child: Container(
                        height: 126,
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: SkiftPalette.coralRed,
                          borderRadius: BorderRadius.circular(26),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Text(
                                  'Live Radio',
                                  style: context.text.titleSmall?.copyWith(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const Spacer(),
                                const TyfsIcon(
                                  TyfsIconGlyph.arrowUpRight,
                                  size: 14,
                                  color: Colors.white,
                                ),
                              ],
                            ),
                            const Spacer(),
                            TyfsHatchedBar(
                              height: 14,
                              fraction: 0.22 + (0.66 * radioBar1T),
                            ),
                            const SizedBox(height: 7),
                            Container(
                              height: 12,
                              width: 24 + (72 * radioBar2T),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(999),
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              '30k+ Global Relays',
                              style: SkiftTheme.mono(
                                color: Colors.white.withAlpha(225),
                                size: 9,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Crisp YT Music track list row with square artwork, source micro-badge,
/// bold title, muted artist/metadata, and TYFS vertical 3-dot overflow button.
class _YtMusicTrackRow extends StatelessWidget {
  const _YtMusicTrackRow({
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
    return Material(
      color: isCurrent ? tokens.surfaceHigh : Colors.transparent,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
          child: Row(
            children: [
              TrackArtwork(
                imageUrl: track.artworkUrl,
                localPath: track.localCoverPath,
                seed: track.accentSeed,
                size: 52,
                radius: 11,
                isLive: track.isLive,
              ).orcaSong(track.id, onTap),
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
                        fontWeight: FontWeight.w700,
                        color: isCurrent ? tokens.accent : tokens.ink,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Row(
                      children: [
                        SourceBadge(provider: track.provider, compact: true),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            '${context.musicArtist(track.artist)} · ${track.formattedDuration}',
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
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: onMore,
                child: Padding(
                  padding: const EdgeInsets.all(8),
                  child: TyfsIcon(
                    TyfsIconGlyph.moreVertical,
                    size: 18,
                    color: tokens.inkMuted,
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

/// Interactive bottom sheet opened when tapping the Violet "Liked music" tile.
class _LikedMusicSheet extends ConsumerWidget {
  const _LikedMusicSheet({required this.allTracks});

  final List<MediaTrack> allTracks;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.tokens;
    final favIds = ref.watch(favoriteTrackIdsProvider);
    final localTracks = ref.watch(localLibraryProvider).tracks;
    final tasteLiked = ref.watch(listeningTasteProvider).likedTracks;
    final seenIds = <String>{};
    final liked = <MediaTrack>[];
    for (final t in [
      ...allTracks,
      ...localTracks,
      ...tasteLiked.map((e) => e.toMediaTrack()),
    ]) {
      if (favIds.contains(t.id) && seenIds.add(t.id)) {
        liked.add(t);
      }
    }

    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.72,
      ),
      child: Material(
        color: context.modalSheetColor,
        clipBehavior: Clip.antiAlias,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(30)),
        ),
        child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: SkiftPalette.electricViolet,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: const Center(
                    child: TyfsIcon(
                      TyfsIconGlyph.heartFilled,
                      size: 20,
                      color: Colors.white,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Liked music', style: context.text.titleLarge),
                      Text(
                        '${liked.length} saved tracks',
                        style: context.text.bodySmall,
                      ),
                    ],
                  ),
                ),
                if (liked.isNotEmpty)
                  GestureDetector(
                    onTap: () {
                      HapticFeedback.mediumImpact();
                      ref
                          .read(audioControllerProvider.notifier)
                          .playTrack(liked.first, queue: liked);
                      Navigator.of(context).pop();
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 15,
                        vertical: 9,
                      ),
                      decoration: BoxDecoration(
                        color: Theme.of(context).brightness == Brightness.dark
                            ? tokens.pureControl
                            : const Color(0xFF34312C),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        'Play all',
                        style: context.text.titleSmall?.copyWith(
                          color: Theme.of(context).brightness == Brightness.dark
                              ? tokens.onPureControl
                              : const Color(0xFFF8F6F3),
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            if (liked.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 28),
                child: Text(
                  'Tap the heart icon in Now Playing to build your Liked collection.',
                  textAlign: TextAlign.center,
                  style: context.text.bodySmall,
                ),
              )
            else
              Flexible(
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: liked.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 6),
                  itemBuilder: (context, idx) {
                    final track = liked[idx];
                    return ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: TrackArtwork(
                        imageUrl: track.artworkUrl,
                        localPath: track.localCoverPath,
                        seed: track.accentSeed,
                        size: 46,
                        radius: 10,
                      ),
                      title: Text(
                        context.musicTitle(track.title),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: context.text.titleSmall,
                      ),
                      subtitle: Text(
                        context.musicArtist(track.artist),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: context.text.bodySmall,
                      ),
                      trailing: IconButton(
                        icon: const TyfsIcon(
                          TyfsIconGlyph.heartFilled,
                          size: 18,
                          color: SkiftPalette.coralRed,
                        ),
                        onPressed: () {
                          final next = {...favIds}..remove(track.id);
                          ref.read(favoriteTrackIdsProvider.notifier).state =
                              next;
                          ref
                              .read(listeningTasteProvider.notifier)
                              .toggleLikedTrack(track, false);
                        },
                      ),
                      onTap: () {
                        ref
                            .read(audioControllerProvider.notifier)
                            .playTrack(track, queue: liked);
                        Navigator.of(context).pop();
                      },
                    );
                  },
                ),
              ),
          ],
        ),
      ),
    ),
    );
  }
}

/// Clean TYFS Track Action bottom sheet triggered by `⋮` on any YT Music row.
class _TrackActionSheet extends ConsumerWidget {
  const _TrackActionSheet({
    required this.track,
    required this.queue,
  });

  final MediaTrack track;
  final List<MediaTrack> queue;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.tokens;
    if (tokens.isMinxM3e) {
      return MinxTrackMenuSheet(track: track, queue: queue);
    }
    final favs = ref.watch(favoriteTrackIdsProvider);
    final isFav = favs.contains(track.id);

    return Material(
      color: context.modalSheetColor,
      clipBehavior: Clip.antiAlias,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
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
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: context.text.titleMedium,
                      ),
                      Text(
                        context.musicArtist(track.artist),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: context.text.bodySmall,
                      ),
                    ],
                  ),
                ),
                SourceBadge(provider: track.provider),
              ],
            ),
            const SizedBox(height: 16),
            _SheetActionTile(
              icon: TyfsIconGlyph.play,
              label: 'Play now',
              onTap: () {
                ref
                    .read(audioControllerProvider.notifier)
                    .playTrack(track, queue: queue);
                Navigator.of(context).pop();
              },
            ),
            if (!track.isLive)
              ListTile(
                key: const Key('pulse_track_menu_play_next'),
                leading: const Icon(Icons.playlist_play_rounded),
                title: const Text('Play next'),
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
            if (!track.isLive)
              _SheetActionTile(
                icon: TyfsIconGlyph.queue,
                label: 'Add to queue',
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
            _SheetActionTile(
              icon: isFav ? TyfsIconGlyph.heartFilled : TyfsIconGlyph.heart,
              iconColor: isFav ? SkiftPalette.coralRed : tokens.ink,
              label: isFav ? 'Remove from Liked music' : 'Add to Liked music',
              onTap: () {
                final next = {...favs};
                if (isFav) {
                  next.remove(track.id);
                } else {
                  next.add(track.id);
                }
                ref.read(favoriteTrackIdsProvider.notifier).state = next;
                ref
                    .read(listeningTasteProvider.notifier)
                    .toggleLikedTrack(track, !isFav);
                Navigator.of(context).pop();
              },
            ),
            if (!track.isLive)
              ListTile(
                leading: const Icon(Icons.tune_rounded),
                title: const Text('Discovery controls'),
                onTap: () => DiscoverySheet.show(context, track),
              ),
            _SheetActionTile(
              icon: TyfsIconGlyph.lyrics,
              label: 'Open synced lyrics',
              onTap: () {
                ref
                    .read(audioControllerProvider.notifier)
                    .playTrack(track, queue: queue);
                Navigator.of(context).pop();
                NowPlayingSheet.show(
                  context,
                  initialTab: NowPlayingTab.lyrics,
                );
              },
            ),
            _SheetActionTile(
              icon: TyfsIconGlyph.slidersDeck,
              label: 'Open Vibe FX lab',
              onTap: () {
                ref
                    .read(audioControllerProvider.notifier)
                    .playTrack(track, queue: queue);
                Navigator.of(context).pop();
                NowPlayingSheet.show(context, initialTab: NowPlayingTab.fx);
              },
            ),
            TrackDownloadActionTile(
              track: track,
              useCircularBadge: true,
            ),
            TrackShareActionTile(
              track: track,
              useCircularBadge: true,
            ),
          ],
        ),
      ).withClassicArt(context),
    );
  }
}

class _SheetActionTile extends StatelessWidget {
  const _SheetActionTile({
    required this.icon,
    required this.label,
    required this.onTap,
    this.iconColor,
  });

  final TyfsIconGlyph icon;
  final String label;
  final VoidCallback onTap;
  final Color? iconColor;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final highlight = tokens.useClassicPeach && icon == TyfsIconGlyph.play;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Container(
        width: 38,
        height: 38,
        decoration: BoxDecoration(
          color: highlight ? tokens.classicControl : tokens.surfaceHigh,
          shape: BoxShape.circle,
        ),
        child: Center(
          child: TyfsIcon(icon, size: 17, color: highlight ? tokens.onClassicControl : (iconColor ?? tokens.ink)),
        ),
      ),
      title: Text(label, style: context.text.titleSmall),
      onTap: onTap,
    );
  }
}

/// SoundCloud Featured #1 Trending Spotlight card with waveform visualizer bar
/// and warm SoundCloud orange play CTA.
class _SoundCloudSpotlightCard extends StatelessWidget {
  const _SoundCloudSpotlightCard({
    required this.track,
    required this.isPlaying,
    required this.onPlay,
    required this.onMore,
    super.key,
  });

  final MediaTrack track;
  final bool isPlaying;
  final VoidCallback onPlay;
  final VoidCallback onMore;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final scOrange =
        tokens.isMinimal ? tokens.pureControl : const Color(0xFFFF5500);
    final scOnOrange =
        tokens.isMinimal ? tokens.onPureControl : Colors.white;

    return GestureDetector(
      onTap: onPlay,
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: isDark
                ? [
                    tokens.isMinimal
                        ? tokens.surfaceHigh
                        : const Color(0xFF231814),
                    tokens.surface,
                  ]
                : [
                    tokens.isMinimal
                        ? tokens.surface
                        : const Color(0xFFFFF4EE),
                    tokens.surface,
                  ],
          ),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: tokens.isMinimal
                ? tokens.border
                : const Color(0xFFFF5500).withAlpha(isDark ? 95 : 80),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                TrackArtwork(
                  imageUrl: track.artworkUrl,
                  localPath: track.localCoverPath,
                  seed: track.accentSeed,
                  size: 82,
                  radius: 14,
                ).orcaSong(track.id, onPlay),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: scOrange.withAlpha(isDark ? 42 : 28),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              'TRENDING #1',
                              style: SkiftTheme.mono(
                                color: tokens.isMinimal
                                    ? tokens.ink
                                    : const Color(0xFFFF6A1A),
                                size: 8.5,
                                weight: FontWeight.w800,
                                letterSpacing: 0.6,
                              ),
                            ),
                          ),
                          const Spacer(),
                          GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: onMore,
                            child: Padding(
                              padding: const EdgeInsets.all(4),
                              child: TyfsIcon(
                                TyfsIconGlyph.moreVertical,
                                size: 17,
                                color: tokens.inkMuted,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        context.musicTitle(track.title),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: context.text.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.3,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${context.musicArtist(track.artist)} · ${track.formattedDuration}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: context.text.bodySmall,
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 13),
            Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: scOrange,
                    shape: BoxShape.circle,
                  ),
                  child: Center(
                    child: isPlaying
                        ? AnimatedPlayingBars(
                            width: 14,
                            height: 12,
                            color: scOnOrange,
                          )
                        : TyfsIcon(
                            TyfsIconGlyph.play,
                            size: 15,
                            color: scOnOrange,
                          ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: SizedBox(
                    height: 28,
                    child: CustomPaint(
                      painter: _SoundCloudMiniWaveformPainter(
                        seed: track.accentSeed,
                        activeColor: scOrange,
                        inactiveColor: tokens.inkMuted.withAlpha(85),
                        barCount: 38,
                        progressFraction: isPlaying ? 0.52 : 0.28,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Ranked SoundCloud Top 50 Chart Card with crisp `#01..#50` badge.
class _SoundCloudChartCard extends StatelessWidget {
  const _SoundCloudChartCard({
    required this.rank,
    required this.track,
    required this.isCurrent,
    required this.onTap,
  });

  final int rank;
  final MediaTrack track;
  final bool isCurrent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final badgeBg =
        tokens.isMinimal ? tokens.pureControl : const Color(0xFFFF5500);
    final badgeFg = tokens.isMinimal ? tokens.onPureControl : Colors.white;

    return GestureDetector(
      onTap: onTap,
      child: SizedBox(
        width: 148,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Stack(
              children: [
                TrackArtwork(
                  imageUrl: track.artworkUrl,
                  localPath: track.localCoverPath,
                  seed: track.accentSeed,
                  size: 148,
                  radius: 16,
                ),
                Positioned(
                  top: 8,
                  left: 8,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 3.5,
                    ),
                    decoration: BoxDecoration(
                      color: rank <= 3
                          ? badgeBg
                          : Colors.black.withAlpha(185),
                      borderRadius: BorderRadius.circular(7),
                    ),
                    child: Text(
                      '#${rank.toString().padLeft(2, '0')}',
                      style: SkiftTheme.mono(
                        color: rank <= 3 ? badgeFg : Colors.white,
                        size: 10,
                        weight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
              ],
            ).orcaSong(track.id, onTap),
            const SizedBox(height: 9),
            Text(
              context.musicTitle(track.title),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: context.text.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
                color: isCurrent
                    ? (tokens.isMinimal
                        ? tokens.ink
                        : const Color(0xFFFF6A1A))
                    : tokens.ink,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              context.musicArtist(track.artist),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: context.text.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}

/// SoundCloud Creator Stream row featuring artwork, creator metadata, and an
/// inline SoundCloud waveform strip.
class _SoundCloudStreamRow extends StatelessWidget {
  const _SoundCloudStreamRow({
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
    final scColor =
        tokens.isMinimal ? tokens.ink : const Color(0xFFFF5500);

    return Material(
      color: isCurrent ? tokens.surfaceHigh : tokens.surface,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.fromLTRB(9, 9, 6, 9),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: isCurrent
                  ? scColor.withAlpha(135)
                  : tokens.border.withAlpha(160),
            ),
          ),
          child: Row(
            children: [
              TrackArtwork(
                imageUrl: track.artworkUrl,
                localPath: track.localCoverPath,
                seed: track.accentSeed,
                size: 54,
                radius: 10,
              ).orcaSong(track.id, onTap),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      context.musicArtist(track.artist),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.text.bodySmall?.copyWith(
                        fontSize: 10.5,
                        color: tokens.inkMuted,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      context.musicTitle(track.title),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.text.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: isCurrent ? scColor : tokens.ink,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Row(
                      children: [
                        Expanded(
                          child: SizedBox(
                            height: 14,
                            child: CustomPaint(
                              painter: _SoundCloudMiniWaveformPainter(
                                seed: track.accentSeed,
                                activeColor: scColor,
                                inactiveColor: tokens.inkMuted.withAlpha(75),
                                barCount: 28,
                                progressFraction: isCurrent ? 0.55 : 0.22,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          track.formattedDuration,
                          style: SkiftTheme.mono(
                            color: tokens.inkMuted,
                            size: 9.5,
                            weight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: onMore,
                child: Padding(
                  padding: const EdgeInsets.all(8),
                  child: TyfsIcon(
                    TyfsIconGlyph.moreVertical,
                    size: 18,
                    color: tokens.inkMuted,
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

class _SoundCloudMiniWaveformPainter extends CustomPainter {
  const _SoundCloudMiniWaveformPainter({
    required this.seed,
    required this.activeColor,
    required this.inactiveColor,
    required this.barCount,
    required this.progressFraction,
  });

  final int seed;
  final Color activeColor;
  final Color inactiveColor;
  final int barCount;
  final double progressFraction;

  @override
  void paint(Canvas canvas, Size size) {
    final step = size.width / barCount;
    final barW = math.max(1.8, step * 0.55);
    final activePaint = Paint()..color = activeColor;
    final inactivePaint = Paint()..color = inactiveColor;
    final split = (barCount * progressFraction).round();

    for (var i = 0; i < barCount; i++) {
      final amp = 0.25 +
          0.42 * (0.5 + 0.5 * math.sin(i * 0.72 + (seed % 11))) +
          0.30 * (0.5 + 0.5 * math.cos(i * 1.41 + (seed % 7)));
      final h = (size.height * amp).clamp(3.0, size.height);
      final left = i * step + (step - barW) / 2;
      final top = size.height - h;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(left, top, barW, h),
          const Radius.circular(1.5),
        ),
        i < split ? activePaint : inactivePaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _SoundCloudMiniWaveformPainter oldDelegate) =>
      oldDelegate.seed != seed ||
      oldDelegate.activeColor != activeColor ||
      oldDelegate.inactiveColor != inactiveColor ||
      oldDelegate.progressFraction != progressFraction;
}

class _SoundCloudGenrePlaylistCard extends StatelessWidget {
  const _SoundCloudGenrePlaylistCard({
    required this.shelf,
    required this.isActive,
    required this.onTap,
  });

  final MusicShelf shelf;
  final bool isActive;
  final VoidCallback onTap;

  String get _genreTag {
    final cleaned = shelf.subtitle
        .replaceAll('SOUNDCLOUD', '')
        .replaceAll('PLAYLIST', '')
        .trim();
    return cleaned.isEmpty ? 'PLAYLIST' : cleaned;
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final scColor = tokens.isMinimal ? tokens.ink : const Color(0xFFFF5500);
    final tracks = shelf.tracks;
    final mosaicTracks = tracks.take(4).toList(growable: false);

    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 168,
        decoration: BoxDecoration(
          color: isActive ? tokens.surfaceHigh : tokens.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isActive
                ? scColor.withAlpha(170)
                : tokens.border.withAlpha(175),
            width: isActive ? 1.25 : 0.9,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              height: 122,
              width: double.infinity,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (mosaicTracks.length >= 4)
                    Column(
                      children: [
                        Expanded(
                          child: Row(
                            children: [
                              Expanded(
                                child: TrackArtwork(
                                  imageUrl: mosaicTracks[0].artworkUrl,
                                  localPath: mosaicTracks[0].localCoverPath,
                                  seed: mosaicTracks[0].accentSeed,
                                  size: 84,
                                  radius: 0,
                                ),
                              ),
                              const SizedBox(width: 1),
                              Expanded(
                                child: TrackArtwork(
                                  imageUrl: mosaicTracks[1].artworkUrl,
                                  localPath: mosaicTracks[1].localCoverPath,
                                  seed: mosaicTracks[1].accentSeed,
                                  size: 84,
                                  radius: 0,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 1),
                        Expanded(
                          child: Row(
                            children: [
                              Expanded(
                                child: TrackArtwork(
                                  imageUrl: mosaicTracks[2].artworkUrl,
                                  localPath: mosaicTracks[2].localCoverPath,
                                  seed: mosaicTracks[2].accentSeed,
                                  size: 84,
                                  radius: 0,
                                ),
                              ),
                              const SizedBox(width: 1),
                              Expanded(
                                child: TrackArtwork(
                                  imageUrl: mosaicTracks[3].artworkUrl,
                                  localPath: mosaicTracks[3].localCoverPath,
                                  seed: mosaicTracks[3].accentSeed,
                                  size: 84,
                                  radius: 0,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    )
                  else
                    TrackArtwork(
                      imageUrl: mosaicTracks.first.artworkUrl,
                      localPath: mosaicTracks.first.localCoverPath,
                      seed: mosaicTracks.first.accentSeed,
                      size: 168,
                      radius: 0,
                    ),
                  DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Colors.black.withAlpha(25),
                          Colors.black.withAlpha(155),
                        ],
                      ),
                    ),
                  ),
                  Positioned(
                    top: 8,
                    left: 8,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black.withAlpha(175),
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(
                          color: scColor.withAlpha(140),
                          width: 0.7,
                        ),
                      ),
                      child: Text(
                        _genreTag,
                        style: SkiftTheme.mono(
                          color: Colors.white,
                          size: 8.5,
                          weight: FontWeight.w800,
                          letterSpacing: 0.7,
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    right: 8,
                    bottom: 8,
                    child: Container(
                      width: 30,
                      height: 30,
                      decoration: BoxDecoration(
                        color: scColor,
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withAlpha(90),
                            blurRadius: 8,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      child: Center(
                        child: TyfsIcon(
                          TyfsIconGlyph.play,
                          size: 13,
                          color: tokens.isMinimal
                              ? tokens.surface
                              : Colors.white,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      shelf.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.text.titleSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                        fontSize: 12.5,
                        color: isActive ? scColor : tokens.ink,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '${tracks.length} ${tracks.length == 1 ? 'TRACK' : 'TRACKS'} · PLAYLIST',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: SkiftTheme.mono(
                        color: tokens.inkMuted,
                        size: 9,
                        weight: FontWeight.w700,
                        letterSpacing: 0.5,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
