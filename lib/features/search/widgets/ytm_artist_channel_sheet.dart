import '../../../shared/widgets/classic_heading.dart';
import '../../../shared/widgets/classic_backdrop.dart';
import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../player/widgets/player_artwork_boundary.dart';
import '../../../core/local/local_playlists_controller.dart';
import '../../../core/models/music_style.dart';
import '../../../core/audio/audio_output_service.dart';
import '../../../core/downloads/music_download_controller.dart';
import '../../../core/models/artwork_url_resolver.dart';
import '../../../core/models/home_feed.dart';
import '../../../core/models/media_track.dart';
import '../../../core/models/navigation_bar_style.dart';
import '../../../core/models/ytm_search_models.dart';
import '../../../core/providers/skift_providers.dart';
import '../../../core/theme/cover_color_extractor.dart';
import '../../../core/theme/skift_scroll_behavior.dart';
import '../../../core/theme/skift_theme.dart';
import '../../../shared/widgets/animated_playing_bars.dart';
import '../../../shared/widgets/classic_settings_icons.dart';
import '../../../shared/widgets/jigg_icon.dart';
import '../../../shared/widgets/skift_floating_more_modal.dart';
import '../../../shared/widgets/skift_skeleton.dart';
import '../../../shared/widgets/track_artwork.dart';
import '../../../shared/widgets/track_download_share_actions.dart';
import '../../../shared/widgets/tyfs_icons.dart';
import '../../player/now_playing_sheet.dart';
import '../../player/widgets/connect_device_sheet.dart';
import '../../shell/mobile_shell.dart';

export '../../../core/models/ytm_search_models.dart' show splitArtistCredits;

const _artistSheetRadius = BorderRadius.vertical(top: Radius.circular(28));

enum _ArtistSectionFilter {
  all('All'),
  songs('Top songs'),
  albums('Albums'),
  singles('Singles'),
  videos('Videos'),
  similar('Similar'),
  about('About');

  const _ArtistSectionFilter(this.label);
  final String label;
}

bool _artistMatchesName(String trackArtist, String targetArtist) {
  final target = targetArtist.trim().toLowerCase();
  if (target.isEmpty) return false;
  final raw = trackArtist.trim().toLowerCase();
  if (raw == target) return true;
  final credits = splitArtistCredits(trackArtist);
  return credits.any((c) => c.toLowerCase() == target);
}

/// Full atmospheric YouTube Music / Multi-Source Artist Channel modal:
/// - Edge-to-edge parallax artist portrait with adaptive cover-extracted
///   ambient backdrop gradient
/// - Floating frosted-glass top navigation pill (Back, Share, Artist Radio,
///   Artist Bio/Info) + sticky collapsed title bar on scroll
/// - Centered hero title, live playing status, and signature 3-button transport
///   cluster (Shuffle, luminous Play/Pause, Star/Follow)
/// - Frosted glass Featured / Recent Release showcase card
/// - Quick section filter pills (`All`, `Top songs`, `Albums`, `Singles`, ...)
/// - `Top songs` (5 preview rows + `Show all`), discography & related carousels,
///   expandable `About`, and docked frosted mini-player bar
class YtmArtistChannelSheet extends ConsumerStatefulWidget {
  const YtmArtistChannelSheet({
    super.key,
    required this.browseId,
    required this.artistName,
    this.subtitle = '',
    this.artworkUrl = '',
    this.onTrackMore,
    this.openedFromPlayer = false,
    this.sourceOverride,
    this.initialTrack,
    this.routeAnimation,
  });

  final String browseId;
  final String artistName;
  final String subtitle;
  final String artworkUrl;
  final void Function(MediaTrack track, List<MediaTrack> queue)? onTrackMore;
  final bool openedFromPlayer;
  final PreferredSoundSource? sourceOverride;
  final MediaTrack? initialTrack;
  final Animation<double>? routeAnimation;

  static Future<void> show(
    BuildContext context, {
    required String browseId,
    required String artistName,
    String subtitle = '',
    String artworkUrl = '',
    void Function(MediaTrack track, List<MediaTrack> queue)? onTrackMore,
    bool openedFromPlayer = false,
    PreferredSoundSource? sourceOverride,
    MediaTrack? initialTrack,
  }) {
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    return Navigator.of(context, rootNavigator: true).push<void>(
      PageRouteBuilder<void>(
        opaque: true,
        fullscreenDialog: true,
        barrierColor: Colors.black.withAlpha(120),
        transitionDuration: disableAnimations
            ? Duration.zero
            : const Duration(milliseconds: 320),
        reverseTransitionDuration: disableAnimations
            ? Duration.zero
            : const Duration(milliseconds: 250),
        pageBuilder: (_, animation, __) => YtmArtistChannelSheet(
          browseId: browseId,
          artistName: artistName,
          subtitle: subtitle,
          artworkUrl: artworkUrl,
          onTrackMore: onTrackMore,
          openedFromPlayer: openedFromPlayer,
          sourceOverride: sourceOverride,
          initialTrack: initialTrack,
          routeAnimation: animation,
        ),
        transitionsBuilder: (context, animation, secondaryAnimation, child) {
          if (disableAnimations) return child;
          final slide = Tween<Offset>(
            begin: const Offset(0, 1),
            end: Offset.zero,
          ).animate(
            CurvedAnimation(
              parent: animation,
              curve: Curves.easeOutCubic,
              reverseCurve: Curves.easeInCubic,
            ),
          );
          return SlideTransition(position: slide, child: child);
        },
      ),
    );
  }

  /// Opens the artist view for any [MediaTrack] (from Now Playing or any track
  /// row). Automatically splits multi-artist credits into a quick chooser when
  /// multiple artists are credited, or opens the single artist directly.
  static Future<void> showForTrack(
    BuildContext context, {
    required MediaTrack track,
    bool openedFromPlayer = false,
    void Function(MediaTrack track, List<MediaTrack> queue)? onTrackMore,
  }) async {
    final credits = splitArtistCredits(track.artist);
    final effectiveName =
        credits.isNotEmpty ? credits.first : track.artist.trim();
    if (effectiveName.isEmpty) return;

    if (credits.length <= 1) {
      return show(
        context,
        browseId: track.artistBrowseId,
        artistName: effectiveName,
        artworkUrl: track.effectiveArtwork,
        openedFromPlayer: openedFromPlayer,
        initialTrack: track,
        onTrackMore: onTrackMore,
      );
    }

    final picked =
        await showModalBottomSheet<
            ({int index, String browseId, String artworkUrl, String subtitle})>(
      context: context,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => _MultiArtistPickerSheet(
        artists: credits,
        track: track,
      ),
    );
    if (picked == null || !context.mounted) return;
    final chosen = credits[picked.index];
    final effectiveBrowseId = picked.browseId.isNotEmpty
        ? picked.browseId
        : (picked.index == 0 ? track.artistBrowseId : '');
    final effectiveArt = picked.artworkUrl.isNotEmpty
        ? picked.artworkUrl
        : (picked.index == 0 ? track.effectiveArtwork : '');
    return show(
      context,
      browseId: effectiveBrowseId,
      artistName: chosen,
      subtitle: picked.subtitle,
      artworkUrl: effectiveArt,
      openedFromPlayer: openedFromPlayer,
      initialTrack: track,
      onTrackMore: onTrackMore,
    );
  }

  /// Silently preloads artist metadata and decodes portrait thumbnails for
  /// every credited artist on [track] (and optionally [nextTrack]) before the
  /// user ever opens the picker or artist page.
  static void prewarmTrackArtists(
    BuildContext context,
    WidgetRef ref, {
    required MediaTrack? track,
    MediaTrack? nextTrack,
  }) {
    if (!context.mounted || track == null || track.isLive) return;
    final settings = ref.read(appSettingsProvider);
    if (settings.offlineMode) return;

    final ytm = ref.read(directYtMusicClientProvider);
    void warmPortrait(String artUrl, List<int> pixels) {
      final clean = artUrl.trim();
      if (clean.isEmpty) return;
      unawaited(
        TrackArtwork.prewarmUrlsSilent([clean], targetPixels: pixels),
      );
    }

    void warmForTrack(MediaTrack target, List<int> pixels, int maxCredits) {
      if (target.isLive) return;
      final credits = splitArtistCredits(target.artist);
      if (credits.isEmpty) return;
      if (settings.preferredSoundSource == PreferredSoundSource.soundCloud) {
        for (var i = 0; i < credits.length && i < maxCredits; i++) {
          final name = credits[i];
          final cached = ytm.peekCachedArtistByName(name);
          if (cached != null) {
            warmPortrait(cached.artworkUrl, pixels);
            continue;
          }
          unawaited(
            ytm.resolveArtistByName(name).then((meta) {
              if (meta != null) {
                warmPortrait(meta.artworkUrl, pixels);
              }
              return meta;
            }).catchError((_) => null),
          );
        }
        return;
      }
      for (var i = 0; i < credits.length && i < maxCredits; i++) {
        unawaited(
          ytm
              .prefetchArtistChannel(
                browseId: i == 0 ? target.artistBrowseId : '',
                artistName: credits[i],
                fallbackArtwork: i == 0 ? target.effectiveArtwork : '',
                onArtworkResolved: (artUrl) => warmPortrait(artUrl, pixels),
              )
              .catchError((_) => null),
        );
      }
    }

    warmForTrack(track, const [192], 4);
    if (nextTrack != null && !nextTrack.isLive && nextTrack.id != track.id) {
      warmForTrack(nextTrack, const [192], 3);
    }
  }

  @override
  ConsumerState<YtmArtistChannelSheet> createState() =>
      _YtmArtistChannelSheetState();
}

class _YtmArtistChannelSheetState extends ConsumerState<YtmArtistChannelSheet> {
  static final RegExp _kReleaseYearRe = RegExp(r'\b(19|20)\d{2}\b');

  final ScrollController _scrollController = ScrollController();
  final ValueNotifier<double> _heroParallax = ValueNotifier<double>(0.0);
  final ValueNotifier<double> _headerCollapse = ValueNotifier<double>(0.0);
  double _heroHeight = 400.0;

  Animation<double>? _attachedRouteAnim;
  bool _transitionSettled = false;
  bool _isDismissing = false;
  String? _pendingAtmosphereArt;
  List<String>? _pendingPrewarmUrls;

  bool _loadingChannel = true;
  bool _loadingAllSongs = false;
  final _catalogRevision = ValueNotifier<int>(0);
  final _usedTokens = <String>{};
  List<String> _tokens = const [];
  bool _pageFailed = false;
  bool get _hasMore => _tokens.isNotEmpty;
  bool get _showingCatalog =>
      _sectionFilter == _ArtistSectionFilter.songs ||
      (_songsExpanded && _sectionFilter == _ArtistSectionFilter.all);
  bool _loadingRadio = false;
  bool _downloadingTop = false;
  bool _songsExpanded = false;
  bool _aboutExpanded = false;
  _ArtistSectionFilter _sectionFilter = _ArtistSectionFilter.all;

  String _resolvedBrowseId = '';
  String _resolvedArt = '';
  String _resolvedSubtitle = '';
  YtmArtistChannelData? _channel;
  List<MediaTrack> _allSongs = const [];
  CoverAtmosphere _atmosphere = CoverAtmosphere.defaultObsidian;
  String _lastAtmosphereKey = '';

  // Memoized derived values invalidated on artist/channel/song changes
  List<MediaTrack>? _cachedLocalMatches;
  YtmArtistChannelData? _featuredReleaseChannel;
  ({YtmAlbumResult album, String badgeLabel})? _cachedFeaturedRelease;
  YtmArtistChannelData? _filtersChannel;
  bool _filtersHasSongs = false;
  bool _filtersHasMore = false;
  List<_ArtistSectionFilter> _cachedAvailableFilters = const [
    _ArtistSectionFilter.all,
  ];

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    _initArtistData();
  }

  void _initArtistData() {
    _resolvedBrowseId = widget.browseId.trim();
    _resolvedArt = widget.artworkUrl.trim();
    _resolvedSubtitle = widget.subtitle.trim();
    _invalidateDerivedCaches();
    final hydrated = _hydrateFromCacheSync();
    _seedFallbackAtmosphere();
    if (!hydrated) {
      unawaited(_loadChannel());
    }
  }

  void _invalidateDerivedCaches() {
    _cachedLocalMatches = null;
    _featuredReleaseChannel = null;
    _cachedFeaturedRelease = null;
    _filtersChannel = null;
    _filtersHasSongs = false;
    _filtersHasMore = false;
    _cachedAvailableFilters = const [_ArtistSectionFilter.all];
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _attachRouteAnimationIfNeeded();
  }

  @override
  void didUpdateWidget(covariant YtmArtistChannelSheet oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.routeAnimation != widget.routeAnimation) {
      _attachRouteAnimationIfNeeded();
    }
    if (oldWidget.browseId != widget.browseId ||
        oldWidget.artistName != widget.artistName ||
        oldWidget.artworkUrl != widget.artworkUrl ||
        oldWidget.initialTrack?.id != widget.initialTrack?.id) {
      _channel = null;
      _allSongs = const [];
      _tokens = const [];
      _usedTokens.clear();
      _pageFailed = false;
      _loadingChannel = true;
      _loadingAllSongs = false;
      _songsExpanded = false;
      _aboutExpanded = false;
      _sectionFilter = _ArtistSectionFilter.all;
      _lastAtmosphereKey = '';
      _pendingAtmosphereArt = null;
      _pendingPrewarmUrls = null;
      _initArtistData();
    }
  }

  void _attachRouteAnimationIfNeeded() {
    if (_transitionSettled || _isDismissing) return;
    final route = ModalRoute.of(context);
    if (route != null && !route.isCurrent) return;
    final anim = widget.routeAnimation ?? route?.animation;
    if (anim == null || anim.status == AnimationStatus.completed) {
      _detachRouteAnimationListener();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || _transitionSettled || _isDismissing) return;
        final currentRoute = ModalRoute.of(context);
        if (currentRoute != null && !currentRoute.isCurrent) return;
        final currentAnim = widget.routeAnimation ?? currentRoute?.animation;
        if (currentAnim != null &&
            (currentAnim.status == AnimationStatus.forward ||
                currentAnim.status == AnimationStatus.dismissed)) {
          _attachRouteAnimationIfNeeded();
          return;
        }
        _transitionSettled = true;
        _flushDeferredWork();
      });
      return;
    }
    if (_attachedRouteAnim == anim) return;
    _detachRouteAnimationListener();
    _attachedRouteAnim = anim;
    anim.addStatusListener(_onRouteAnimationStatus);
  }

  void _onRouteAnimationStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed) {
      _detachRouteAnimationListener();
      if (!mounted || _isDismissing) return;
      final route = ModalRoute.of(context);
      if (route != null && !route.isCurrent) return;
      _transitionSettled = true;
      _flushDeferredWork();
    } else if (status == AnimationStatus.reverse ||
        status == AnimationStatus.dismissed) {
      _isDismissing = true;
      _pendingAtmosphereArt = null;
      _pendingPrewarmUrls = null;
      _detachRouteAnimationListener();
    }
  }

  void _detachRouteAnimationListener() {
    _attachedRouteAnim?.removeStatusListener(_onRouteAnimationStatus);
    _attachedRouteAnim = null;
  }

  void _flushDeferredWork() {
    if (!mounted || _isDismissing) return;
    final route = ModalRoute.of(context);
    if (route != null && !route.isCurrent) return;
    final pendingArt = _pendingAtmosphereArt;
    if (pendingArt != null) {
      _pendingAtmosphereArt = null;
      unawaited(_resolveAtmosphereForArt(pendingArt));
    }
    final pendingUrls = _pendingPrewarmUrls;
    if (pendingUrls != null && pendingUrls.isNotEmpty) {
      _pendingPrewarmUrls = null;
      unawaited(
        TrackArtwork.prewarmUrlsSilent(
          pendingUrls,
          targetPixels: const [192],
          maxCount: 10,
          maxConcurrency: 4,
        ),
      );
    }
  }

  void _scheduleAtmosphereForArt(String artUrl) {
    final clean = artUrl.trim();
    if (clean.isEmpty || clean == _lastAtmosphereKey) return;
    if (_transitionSettled) {
      unawaited(_resolveAtmosphereForArt(clean));
    } else {
      _pendingAtmosphereArt = clean;
    }
  }

  void _scheduleSilentArtworkPrewarm(
    YtmArtistChannelData? channel,
    List<MediaTrack> songs,
  ) {
    final featured = _memoizedFeaturedRelease(channel);
    final urls = <String>[
      if (featured != null && featured.album.artworkUrl.isNotEmpty)
        featured.album.artworkUrl,
      for (final s in songs.take(8))
        if (s.effectiveArtwork.isNotEmpty) s.effectiveArtwork,
    ];
    if (urls.isEmpty) return;
    if (_transitionSettled) {
      unawaited(
        TrackArtwork.prewarmUrlsSilent(
          urls,
          targetPixels: const [192],
          maxCount: 10,
          maxConcurrency: 4,
        ),
      );
    } else {
      _pendingPrewarmUrls = urls;
    }
  }

  void _onScroll() {
    if (!_scrollController.hasClients) return;
    if (_showingCatalog && _hasMore && !_pageFailed &&
        _scrollController.position.extentAfter < 480) {
      unawaited(_loadNextPage());
    }
    final offset = _scrollController.offset;
    final parallaxY = (offset * 0.24).clamp(0.0, 96.0);
    if ((parallaxY - _heroParallax.value).abs() >= 0.25 ||
        ((parallaxY == 0.0 || parallaxY == 96.0) &&
            _heroParallax.value != parallaxY)) {
      _heroParallax.value = parallaxY;
    }
    final rawT = ((offset - (_heroHeight * 0.40)) / 108.0).clamp(0.0, 1.0);
    final collapseT = Curves.easeInOutCubic.transform(rawT);
    if ((collapseT - _headerCollapse.value).abs() >= 0.004 ||
        ((collapseT == 0.0 || collapseT == 1.0) &&
            _headerCollapse.value != collapseT)) {
      _headerCollapse.value = collapseT;
    }
  }

  bool _hydrateFromCacheSync() {
    final settings = ref.read(appSettingsProvider);
    if (settings.offlineMode) return false;
    final localMatches = _collectMatchingLibraryTracks();

    if ((widget.sourceOverride ?? settings.preferredSoundSource) == PreferredSoundSource.soundCloud) {
      final sc = ref.read(directSoundCloudClientProvider);
      final cachedSc = sc.peekCachedSearchTracks(widget.artistName, limit: 30);
      if (cachedSc == null) return false;
      final merged = _mergeUniqueTracks(cachedSc, localMatches);
      _allSongs = merged;
      if (_resolvedArt.isEmpty && merged.isNotEmpty) {
        _resolvedArt = merged.first.effectiveArtwork;
      }
      _songsExpanded = true;
      _loadingChannel = false;
      return true;
    }

    final ytm = ref.read(directYtMusicClientProvider);
    final cached = ytm.peekCachedArtistChannel(
      browseId: _resolvedBrowseId,
      artistName: widget.artistName,
    );
    if (cached == null) {
      final meta = ytm.peekCachedArtistByName(widget.artistName);
      if (meta != null &&
          (_resolvedBrowseId.isEmpty || _resolvedBrowseId == meta.browseId)) {
        _resolvedBrowseId = meta.browseId;
        if (meta.artworkUrl.isNotEmpty) _resolvedArt = meta.artworkUrl;
        if (meta.subtitle.isNotEmpty) _resolvedSubtitle = meta.subtitle;
      }
      return false;
    }

    _channel = cached;
    if (_resolvedBrowseId.isEmpty && cached.browseId.isNotEmpty) {
      _resolvedBrowseId = cached.browseId;
    }
    if (cached.artworkUrl.isNotEmpty) {
      _resolvedArt = cached.artworkUrl;
    }
    if (cached.subscribersText.isNotEmpty) {
      _resolvedSubtitle = '${cached.subscribersText} subscribers';
    }

    final full = cached.hasMoreSongs
        ? ytm.peekCachedBrowseTracks(cached.songsBrowseId, params: cached.songsParams)
        : null;
    _allSongs = _mergeUniqueTracks(cached.topSongs, full ?? const []);
    _allSongs = _mergeUniqueTracks(_allSongs, localMatches);
    _loadingChannel = false;
    if (cached.hasMoreSongs) _tokens = const [''];
    _scheduleSilentArtworkPrewarm(cached, _allSongs);
    return true;
  }

  @override
  void dispose() {
    _detachRouteAnimationListener();
    _scrollController
      ..removeListener(_onScroll)
      ..dispose();
    _catalogRevision.dispose();
    _heroParallax.dispose();
    _headerCollapse.dispose();
    super.dispose();
  }

  void _seedFallbackAtmosphere() {
    // Deterministic rich palette from artist name until artwork pixels resolve.
    final hue = (widget.artistName.hashCode.abs() % 360).toDouble();
    final seeded = HSLColor.fromAHSL(1.0, hue, 0.45, 0.36).toColor();
    _atmosphere = CoverAtmosphere.fromSeedColor(seeded);
    _scheduleAtmosphereForArt(_resolvedArt);
  }

  Future<void> _resolveAtmosphereForArt(String artUrl) async {
    final clean = artUrl.trim();
    if (clean.isEmpty || clean == _lastAtmosphereKey) return;
    _lastAtmosphereKey = clean;

    final isRemote = clean.startsWith('http://') ||
        clean.startsWith('https://') ||
        clean.startsWith('//');
    final probeTrack = MediaTrack(
      id: 'artist_art_${clean.hashCode}',
      title: widget.artistName,
      artist: widget.artistName,
      provider: TrackProvider.ytmusic,
      artworkUrl: isRemote ? clean : '',
      localCoverPath: isRemote ? '' : clean,
    );
    final extracted = await CoverColorExtractor.resolve(probeTrack);
    if (!mounted || extracted.isDefault) return;
    setState(() => _atmosphere = extracted);
  }

  List<MediaTrack> _collectMatchingLibraryTracks() {
    final cached = _cachedLocalMatches;
    if (cached != null) return cached;

    final out = <MediaTrack>[];
    final seenIds = <String>{};

    void addIfMatch(MediaTrack t) {
      if (_artistMatchesName(t.artist, widget.artistName) &&
          seenIds.add(t.id)) {
        out.add(t);
      }
    }

    final initial = widget.initialTrack;
    if (initial != null) addIfMatch(initial);

    final localTracks = ref.read(localLibraryProvider).tracks;
    for (final t in localTracks) {
      addIfMatch(t);
    }

    final playback = ref.read(audioControllerProvider);
    if (playback.currentTrack != null) addIfMatch(playback.currentTrack!);
    for (final t in playback.queue) {
      addIfMatch(t);
    }
    _cachedLocalMatches = out;
    return out;
  }

  List<MediaTrack> _mergeUniqueTracks(
    List<MediaTrack> primary,
    List<MediaTrack> secondary,
  ) {
    final merged = <MediaTrack>[];
    final seen = <String>{};
    for (final t in [...primary, ...secondary]) {
      final key = (t.videoId != null && t.videoId!.isNotEmpty)
          ? 'ytm:${t.videoId}'
          : t.id;
      if (seen.add(key)) merged.add(t);
    }
    return merged;
  }

  Future<void> _loadChannel() async {
    final localMatches = _collectMatchingLibraryTracks();

    if (ref.read(appSettingsProvider).offlineMode) {
      if (!mounted) return;
      setState(() {
        _allSongs = localMatches;
        _songsExpanded = true;
        _loadingChannel = false;
      });
      if (_resolvedArt.isEmpty && localMatches.isNotEmpty) {
        final art = localMatches.first.effectiveArtwork;
        if (art.isNotEmpty) {
          _resolvedArt = art;
          _scheduleAtmosphereForArt(art);
        }
      }
      return;
    }

    try {
      if ((widget.sourceOverride ?? ref.read(appSettingsProvider).preferredSoundSource) ==
          PreferredSoundSource.soundCloud) {
        final sc = ref.read(directSoundCloudClientProvider);
        final list = await sc.searchTracks(widget.artistName, limit: 30);
        if (!mounted) return;
        final merged = _mergeUniqueTracks(list, localMatches);
        final bestArt = _resolvedArt.isNotEmpty
            ? _resolvedArt
            : (merged.isNotEmpty ? merged.first.effectiveArtwork : '');
        setState(() {
          _allSongs = merged;
          _resolvedArt = bestArt;
          _songsExpanded = true;
          _loadingChannel = false;
        });
        _scheduleAtmosphereForArt(bestArt);
        return;
      }

      final ytm = ref.read(directYtMusicClientProvider);
      final channel = await ytm.prefetchArtistChannel(
        browseId: _resolvedBrowseId,
        artistName: widget.artistName,
        fallbackArtwork: _resolvedArt,
      );
      if (!mounted) return;
      if (channel != null && _resolvedBrowseId.isEmpty) {
        _resolvedBrowseId = channel.browseId;
      }

      if (channel == null) {
        var fallback = <MediaTrack>[];
        if (_resolvedBrowseId.isNotEmpty) {
          _tokens = const [''];
          try {
            final first = await ytm.fetchArtistSongsPage(
              _resolvedBrowseId, fallbackArtist: widget.artistName,
              fallbackArtwork: _resolvedArt,
            );
            _tokens = first.continuations;
            fallback = first.tracks;
          } catch (_) {
            _pageFailed = true;
          }
        }
        if (fallback.isEmpty && mounted) {
          fallback = await ytm.search(widget.artistName, limit: 30);
        }
        if (!mounted) return;
        fallback = fallback
            .where(
              (MediaTrack t) => _artistMatchesName(t.artist, widget.artistName),
            )
            .toList();
        final merged = _mergeUniqueTracks(fallback, localMatches);
        final bestArt = _resolvedArt.isNotEmpty
            ? _resolvedArt
            : (merged.isNotEmpty ? merged.first.effectiveArtwork : '');
        setState(() {
          _allSongs = merged;
          _resolvedArt = bestArt;
          _songsExpanded = true;
          _loadingChannel = false;
        });
        _scheduleAtmosphereForArt(bestArt);
        return;
      }

      final bestArt = channel.artworkUrl.isNotEmpty
          ? channel.artworkUrl
          : _resolvedArt;
      final mergedSongs = _mergeUniqueTracks(channel.topSongs, localMatches);
      setState(() {
        _channel = channel;
        _allSongs = mergedSongs;
        if (channel.hasMoreSongs) _tokens = const [''];
        _resolvedArt = bestArt;
        _loadingChannel = false;
      });
      _scheduleAtmosphereForArt(bestArt);
      _scheduleSilentArtworkPrewarm(channel, mergedSongs);

    } catch (_) {
      if (!mounted) return;
      setState(() {
        _allSongs = localMatches;
        _loadingChannel = false;
      });
    }
  }

  Future<void>? _pendingPage;
  Future<void> _loadNextPage() => _pendingPage ??= _requestPage().whenComplete(() {
    _pendingPage = null;
  });

  Future<void> _requestPage() async {
    if (!mounted || _loadingAllSongs || !_hasMore) return;
    setState(() {
      _loadingAllSongs = true;
      _pageFailed = false;
    });
    _catalogRevision.value++;
    final client = ref.read(directYtMusicClientProvider);
    final channel = _channel;
    try {
      for (final token in _tokens) {
        try {
          final page = await client.fetchArtistSongsPage(
            channel?.songsBrowseId ?? _resolvedBrowseId,
            params: channel?.songsParams ?? '',
            continuation: token,
            fallbackArtist: channel?.name ?? widget.artistName,
            fallbackArtwork: _resolvedArt,
          );
          if (!mounted) return;
          if (page.tracks.isEmpty && page.continuations.isEmpty &&
              token != _tokens.last) {
            continue;
          }
          _usedTokens.add(token);
          _tokens = page.continuations.where((t) => !_usedTokens.contains(t)).toList();
          _allSongs = _mergeUniqueTracks(_effectiveSongs, page.tracks);
          return;
        } catch (_) {
          if (!mounted) return;
          if (token == _tokens.last) rethrow;
        }
      }
    } catch (_) {
      _pageFailed = true;
    } finally {
      if (mounted) {
        setState(() => _loadingAllSongs = false);
        _catalogRevision.value++;
      }
    }
  }

  int _playRequest = 0;

  // Only explicit artist transport actions request the rest of the queue.
  // Start immediately, then append each page while the queue still belongs
  // to this request. Never restart playback to extend it.
  Future<void> _playCatalog({required bool shuffle}) async {
    final request = ++_playRequest;
    final queue = List<MediaTrack>.of(_effectiveSongs);
    if (queue.isEmpty) return;
    if (shuffle) queue.shuffle();
    final controller = ref.read(audioControllerProvider.notifier);
    await controller.playTrack(queue.first, queue: queue);
    final expected = List<MediaTrack>.of(queue);
    bool unchanged() => mounted && request == _playRequest &&
        identical(ref.read(audioControllerProvider.notifier), controller) &&
        listEquals(ref.read(audioControllerProvider).queue, expected);

    // Preserve the previous artist queue limit. Browsing remains uncapped.
    var pages = 0;
    while (unchanged() && expected.length < 1000) {
      if (_effectiveSongs.length == expected.length) {
        if (!_hasMore || pages >= 30) return;
        pages++;
        await _loadNextPage();
        if (!unchanged() || _pageFailed) return;
      }
      final additions = _effectiveSongs.skip(expected.length)
          .take(1000 - expected.length).toList();
      if (additions.isEmpty) continue;
      if (shuffle) additions.shuffle();
      controller.addAllToQueue(additions);
      expected.addAll(additions);
    }
  }

  Widget _pageButton() => TextButton(
    key: const Key('artist_catalog_next_page'),
    onPressed: _loadingAllSongs ? null : _loadNextPage,
    child: Text(_loadingAllSongs ? 'Loading...' : _pageFailed ? 'Retry' : 'Load more songs'),
  );

  List<MediaTrack> get _effectiveSongs =>
      _allSongs.isNotEmpty ? _allSongs : (_channel?.topSongs ?? const []);

  ({YtmAlbumResult album, String badgeLabel})? _memoizedFeaturedRelease(
    YtmArtistChannelData? channel,
  ) {
    if (identical(_featuredReleaseChannel, channel)) {
      return _cachedFeaturedRelease;
    }
    _featuredReleaseChannel = channel;
    _cachedFeaturedRelease = _pickFeaturedRelease(channel);
    return _cachedFeaturedRelease;
  }

  List<_ArtistSectionFilter> _memoizedAvailableFilters(
    YtmArtistChannelData? channel,
    bool hasSongs,
    bool hasMore,
  ) {
    if (identical(_filtersChannel, channel) &&
        _filtersHasSongs == hasSongs &&
        _filtersHasMore == hasMore) {
      return _cachedAvailableFilters;
    }
    _filtersChannel = channel;
    _filtersHasSongs = hasSongs;
    _filtersHasMore = hasMore;
    _cachedAvailableFilters = <_ArtistSectionFilter>[
      _ArtistSectionFilter.all,
      if (hasSongs || hasMore) _ArtistSectionFilter.songs,
      if (channel != null &&
          channel.shelves.any((s) => s.kind == YtmArtistShelfKind.albums))
        _ArtistSectionFilter.albums,
      if (channel != null &&
          channel.shelves.any((s) => s.kind == YtmArtistShelfKind.singles))
        _ArtistSectionFilter.singles,
      if (channel != null &&
          channel.shelves.any((s) => s.kind == YtmArtistShelfKind.videos))
        _ArtistSectionFilter.videos,
      if (channel != null &&
          channel.shelves.any((s) => s.kind == YtmArtistShelfKind.artists))
        _ArtistSectionFilter.similar,
      if ((channel?.description ?? '').isNotEmpty) _ArtistSectionFilter.about,
    ];
    return _cachedAvailableFilters;
  }

  ({YtmAlbumResult album, String badgeLabel})? _pickFeaturedRelease(
    YtmArtistChannelData? channel,
  ) {
    if (channel == null) return null;
    final candidates = <({YtmAlbumResult album, String badgeLabel, int year})>[];
    for (final shelf in channel.shelves) {
      if (shelf.kind != YtmArtistShelfKind.albums &&
          shelf.kind != YtmArtistShelfKind.singles) {
        continue;
      }
      final isSingleShelf = shelf.kind == YtmArtistShelfKind.singles;
      for (final alb in shelf.albums) {
        final yearMatch = _kReleaseYearRe.firstMatch(alb.year);
        final parsedYear =
            yearMatch != null ? int.tryParse(yearMatch.group(0)!) ?? 0 : 0;
        final type = alb.typeLabel.trim().isNotEmpty
            ? alb.typeLabel.trim()
            : (isSingleShelf ? 'Single' : 'Album');
        candidates.add(
          (
            album: alb,
            badgeLabel: 'Recent $type',
            year: parsedYear,
          ),
        );
      }
    }
    if (candidates.isEmpty) return null;
    candidates.sort((a, b) => b.year.compareTo(a.year));
    final best = candidates.first;
    return (album: best.album, badgeLabel: best.badgeLabel);
  }

  Future<void> _startArtistRadio(
    String displayName,
    List<MediaTrack> songs,
  ) async {
    if (_loadingRadio) return;
    JiggFeedback.playTap(ref);
    final channel = _channel;
    final radioId = channel?.radioPlaylistId.trim() ?? '';
    final seedSong = songs.isNotEmpty ? songs.first : widget.initialTrack;

    if (radioId.isEmpty && (seedSong?.videoId ?? '').isEmpty) {
      if (songs.isNotEmpty) {
        final shuffled = List<MediaTrack>.from(songs)..shuffle(math.Random());
        await ref
            .read(audioControllerProvider.notifier)
            .playTrack(shuffled.first, queue: shuffled);
      }
      return;
    }

    setState(() => _loadingRadio = true);
    try {
      final ytm = ref.read(directYtMusicClientProvider);
      final radioPage = await ytm.fetchRadioSession(
        videoId: seedSong?.videoId ?? '',
        playlistId: radioId,
      );
      if (!mounted) return;
      final tracks = radioPage.tracks.isNotEmpty ? radioPage.tracks : songs;
      if (tracks.isNotEmpty) {
        await ref
            .read(audioControllerProvider.notifier)
            .playTrack(tracks.first, queue: tracks);
        if (mounted) {
          showTrackActionFeedback(
            context,
            'Started $displayName Radio (${tracks.length} tracks).',
          );
        }
      }
    } catch (_) {
      if (mounted && songs.isNotEmpty) {
        final shuffled = List<MediaTrack>.from(songs)..shuffle(math.Random());
        await ref
            .read(audioControllerProvider.notifier)
            .playTrack(shuffled.first, queue: shuffled);
      }
    } finally {
      if (mounted) setState(() => _loadingRadio = false);
    }
  }

  Future<void> _shareArtist(String displayName) async {
    JiggFeedback.playTap(ref);
    final url = _resolvedBrowseId.startsWith('UC')
        ? 'https://music.youtube.com/channel/$_resolvedBrowseId'
        : '';
    final text = url.isNotEmpty
        ? 'Listen to $displayName on YouTube Music\n$url'
        : 'Listen to $displayName on Skift';
    try {
      await Clipboard.setData(ClipboardData(text: text));
      if (mounted) {
        showTrackActionFeedback(
          context,
          url.isNotEmpty
              ? 'Copied $displayName channel link.'
              : 'Copied $displayName details.',
        );
      }
    } catch (_) {}
  }

  Future<void> _queueArtistNext(
    String displayName,
    List<MediaTrack> songs,
  ) async {
    JiggFeedback.playTap(ref);
    final batch = songs.take(10).toList(growable: false);
    if (batch.isEmpty) {
      if (mounted) {
        showTrackActionFeedback(
          context,
          'No tracks by $displayName available to queue yet.',
        );
      }
      return;
    }
    final playback = ref.read(audioControllerProvider);
    final ctrl = ref.read(audioControllerProvider.notifier);
    if (playback.currentTrack == null) {
      await ctrl.playTrack(batch.first, queue: batch);
      if (mounted) {
        showTrackActionFeedback(
          context,
          'Playing ${batch.length} top ${batch.length == 1 ? 'song' : 'songs'} by $displayName.',
        );
      }
      return;
    }
    for (final track in batch.reversed) {
      ctrl.playNext(track);
    }
    if (mounted) {
      showTrackActionFeedback(
        context,
        'Queued ${batch.length} ${batch.length == 1 ? 'song' : 'songs'} by $displayName up next.',
      );
    }
  }

  Future<void> _addArtistToQueue(
    String displayName,
    List<MediaTrack> songs,
  ) async {
    JiggFeedback.playTap(ref);
    final batch = songs.take(12).toList(growable: false);
    if (batch.isEmpty) return;
    final playback = ref.read(audioControllerProvider);
    final ctrl = ref.read(audioControllerProvider.notifier);
    if (playback.currentTrack == null) {
      await ctrl.playTrack(batch.first, queue: batch);
    } else {
      for (final track in batch) {
        ctrl.addToQueue(track);
      }
    }
    if (mounted) {
      showTrackActionFeedback(
        context,
        'Added ${batch.length} songs by $displayName to queue.',
      );
    }
  }

  Future<void> _downloadTopTracks(
    String displayName,
    List<MediaTrack> songs,
  ) async {
    if (_downloadingTop) return;
    if (ref.read(appSettingsProvider).offlineMode) {
      if (mounted) {
        showTrackActionFeedback(
          context,
          'Disable Offline Mode to download tracks.',
          isError: true,
        );
      }
      return;
    }
    final dlCtrl = ref.read(musicDownloadProvider.notifier);
    final dlState = ref.read(musicDownloadProvider);
    final targets = songs
        .where((t) {
          if (t.isLive || !MusicDownloadController.canDownloadTrack(t)) {
            return false;
          }
          final rec = dlState.recordFor(t);
          final task = dlState.activeTaskFor(t);
          if (rec != null || task?.isInFlight == true) {
            return false;
          }
          return true;
        })
        .take(5)
        .toList(growable: false);
    if (targets.isEmpty) {
      if (mounted) {
        showTrackActionFeedback(
          context,
          'Top tracks by $displayName are already saved.',
        );
      }
      return;
    }
    setState(() => _downloadingTop = true);
    if (mounted) {
      showTrackActionFeedback(
        context,
        'Downloading ${targets.length} top ${targets.length == 1 ? 'track' : 'tracks'} by $displayName...',
      );
    }
    var saved = 0;
    try {
      for (final t in targets) {
        if (!mounted) break;
        final res = await dlCtrl.downloadTrack(t);
        if (res.success) saved++;
      }
    } finally {
      if (mounted) {
        setState(() => _downloadingTop = false);
        showTrackActionFeedback(
          context,
          saved > 0
              ? 'Saved $saved ${saved == 1 ? 'track' : 'tracks'} by $displayName offline.'
              : 'Could not save tracks by $displayName right now.',
          isError: saved == 0,
        );
      }
    }
  }

  void _openCatalogSearchSheet(
    String displayName,
    String displayArt,
    List<MediaTrack> songs,
    YtmArtistChannelData? channel,
  ) {
    JiggFeedback.playTap(ref);
    if (_hasMore && _usedTokens.isEmpty) unawaited(_loadNextPage());
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => ValueListenableBuilder<int>(
        valueListenable: _catalogRevision,
        builder: (_, __, ___) => _ArtistCatalogSearchSheet(
        artistName: displayName,
        artworkUrl: displayArt,
        initialSongs: _effectiveSongs,
        more: _hasMore ? _pageButton() : null,
        shelves: channel?.shelves ?? const [],
        atmosphere: _atmosphere,
        onPlayTrack: (track, queue) {
          JiggFeedback.playTap(ref);
          unawaited(
            ref
                .read(audioControllerProvider.notifier)
                .playTrack(track, queue: queue),
          );
        },
        onOpenRelease: _openAlbumOrPlaylist,
        onTrackMore: _openTrackMenu,
        ),
      ),
    );
  }

  Future<void> _toggleArtistStar(String displayName) async {
    JiggFeedback.playTap(ref);
    final added = await ref
        .read(followedArtistsProvider.notifier)
        .toggle(
          browseId: _resolvedBrowseId,
          artistName: displayName,
        );
    if (mounted) {
      showTrackActionFeedback(
        context,
        added
            ? 'Starred $displayName.'
            : 'Removed $displayName from starred artists.',
      );
    }
  }

  void _openArtistActionsSheet(
    String displayName,
    String displayArt,
    String subsLabel,
    YtmArtistChannelData? channel,
    List<MediaTrack> songs,
    bool isFollowed,
  ) {
    JiggFeedback.playTap(ref);
    showSkiftFloatingMoreModal<void>(
      context,
      alignment: Alignment.topRight,
      padding: const EdgeInsets.fromLTRB(16, 56, 16, 20),
      barrierLabel: 'Artist options',
      builder: (ctx) => _ArtistHeaderActionsSheet(
        artistName: displayName,
        artworkUrl: displayArt,
        subsLabel: subsLabel,
        songCount: songs.length,
        shelvesCount: channel?.shelves.length ?? 0,
        isFollowed: isFollowed,
        isDownloading: _downloadingTop,
        onToggleFollow: () {
          Navigator.of(ctx).pop();
          unawaited(_toggleArtistStar(displayName));
        },
        onAddToQueue: () {
          Navigator.of(ctx).pop();
          unawaited(_addArtistToQueue(displayName, songs));
        },
        onDownloadTop: () {
          Navigator.of(ctx).pop();
          unawaited(_downloadTopTracks(displayName, songs));
        },
        onShare: () {
          Navigator.of(ctx).pop();
          unawaited(_shareArtist(displayName));
        },
        onOpenBio: () {
          Navigator.of(ctx).pop();
          _openArtistInfoSheet(
            displayName,
            displayArt,
            subsLabel,
            channel,
            songs,
          );
        },
      ),
    );
  }

  void _openArtistInfoSheet(
    String displayName,
    String displayArt,
    String subsLabel,
    YtmArtistChannelData? channel,
    List<MediaTrack> songs,
  ) {
    JiggFeedback.playTap(ref);
    showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _ArtistInfoBioSheet(
        name: displayName,
        artworkUrl: displayArt,
        subsLabel: subsLabel,
        description: channel?.description ?? '',
        songCount: songs.length,
        shelves: channel?.shelves ?? const [],
      ),
    );
  }

  void _openTrackMenu(MediaTrack track, List<MediaTrack> queue) {
    if (widget.onTrackMore != null) {
      widget.onTrackMore!(track, queue);
      return;
    }
    HapticFeedback.selectionClick();
    showSkiftFloatingMoreModal<void>(
      context,
      barrierLabel: 'Track options',
      builder: (_) => _ArtistDefaultTrackActionSheet(
        track: track,
        queue: queue,
      ),
    );
  }

  void _openAlbumOrPlaylist({
    required String title,
    required String subtitle,
    required String browseId,
    required String artworkUrl,
    required String badgeLabel,
    String fallbackArtist = '',
    String fallbackAlbum = '',
  }) {
    JiggFeedback.playTap(ref);
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _ArtistReleaseTracksSheet(
        title: title,
        subtitle: subtitle,
        browseId: browseId,
        artworkUrl: artworkUrl,
        badgeLabel: badgeLabel,
        fallbackArtist: fallbackArtist,
        fallbackAlbum: fallbackAlbum,
        atmosphere: _atmosphere,
        onTrackMore: _openTrackMenu,
      ),
    );
  }

  void _openExpandedShelf(YtmArtistShelf shelf, String artistName) {
    JiggFeedback.playTap(ref);
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _ArtistExpandedShelfSheet(
        shelf: shelf,
        artistName: artistName,
        onOpenRelease: _openAlbumOrPlaylist,
        onOpenArtist: (a) => YtmArtistChannelSheet.show(
          context,
          browseId: a.browseId,
          artistName: a.name,
          subtitle: a.subtitle,
          artworkUrl: a.artworkUrl,
          onTrackMore: widget.onTrackMore,
          openedFromPlayer: widget.openedFromPlayer,
        ),
        onTrackMore: _openTrackMenu,
      ),
    );
  }

  bool _shelfMatchesFilter(YtmArtistShelf shelf) {
    return switch (_sectionFilter) {
      _ArtistSectionFilter.all => true,
      _ArtistSectionFilter.albums => shelf.kind == YtmArtistShelfKind.albums,
      _ArtistSectionFilter.singles => shelf.kind == YtmArtistShelfKind.singles,
      _ArtistSectionFilter.videos => shelf.kind == YtmArtistShelfKind.videos,
      _ArtistSectionFilter.similar => shelf.kind == YtmArtistShelfKind.artists,
      _ArtistSectionFilter.songs || _ArtistSectionFilter.about => false,
    };
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final playback = ref.watch(
      audioControllerProvider.select(
        (s) => (
          track: s.currentTrack,
          isPlaying: s.isPlaying,
        ),
      ),
    );
    final activeTrack = playback.track;

    final channel = _channel;
    final displayName =
        (channel?.name ?? '').isNotEmpty ? channel!.name : widget.artistName;
    final displayArt = (channel?.artworkUrl ?? '').isNotEmpty
        ? channel!.artworkUrl
        : _resolvedArt;
    final subsLabel = (channel?.subscribersText ?? '').isNotEmpty
        ? '${channel!.subscribersText} subscribers'
        : _resolvedSubtitle;

    final followIdKey = _resolvedBrowseId.trim().isNotEmpty
        ? 'id:${_resolvedBrowseId.trim()}'
        : '';
    final followNameKey = 'name:${displayName.trim().toLowerCase()}';
    final isFollowed = ref.watch(
      followedArtistsProvider.select(
        (set) =>
            (followIdKey.isNotEmpty && set.contains(followIdKey)) ||
            set.contains(followNameKey),
      ),
    );

    final songs = _effectiveSongs;
    final visibleSongs = _songsExpanded ||
            _sectionFilter == _ArtistSectionFilter.songs
        ? songs
        : songs.take(5).toList(growable: false);
    final canExpandSongs =
        songs.length > 5 || _hasMore;

    final isArtistCurrentlyActive =
        activeTrack != null && _artistMatchesName(activeTrack.artist, displayName);
    final isArtistActivelyPlaying = isArtistCurrentlyActive && playback.isPlaying;

    final featuredRelease = _memoizedFeaturedRelease(channel);
    final availableFilters = _memoizedAvailableFilters(
      channel,
      songs.isNotEmpty,
      _hasMore,
    );

    final mediaPadding = MediaQuery.paddingOf(context);
    final mediaViewPadding = MediaQuery.viewPaddingOf(context);
    final safeTop = math.max(mediaPadding.top, mediaViewPadding.top);
    final safeBottom = math.max(mediaPadding.bottom, mediaViewPadding.bottom);
    final screenH = MediaQuery.sizeOf(context).height;
    final heroHeight = (screenH * 0.50).clamp(340.0, 460.0);
    _heroHeight = heroHeight;

    final topPad = math.max(22.0, safeTop + 16.0);
    final staticHeaderVeil = DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          stops: const [0.0, 0.44, 0.62, 0.78, 0.90, 1.0],
          colors: [
            Color.lerp(
              Colors.black,
              _atmosphere.darkTop,
              0.48,
            )!
                .withAlpha(228),
            _atmosphere.darkTop.withAlpha(210),
            _atmosphere.darkTop.withAlpha(165),
            _atmosphere.darkTop.withAlpha(96),
            _atmosphere.darkTop.withAlpha(34),
            Colors.transparent,
          ],
        ),
      ),
    );
    final headerTitlePill = GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        if (_scrollController.hasClients) {
          unawaited(
            _scrollController.animateTo(
              0,
              duration: const Duration(milliseconds: 360),
              curve: Curves.easeOutCubic,
            ),
          );
        }
      },
      child: Container(
        height: 40,
        padding: const EdgeInsets.fromLTRB(6, 4, 12, 4),
        decoration: _liquidGlassDecoration(
          radius: 999,
          tint: _atmosphere.glowColor,
          elevated: true,
          smoked: true,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (displayArt.isNotEmpty) ...[
              TrackArtwork(
                imageUrl: displayArt,
                seed: displayName.hashCode,
                size: 28,
                radius: 14,
              ),
              const SizedBox(width: 8),
            ],
            Flexible(
              child: Text(
                context.musicArtist(displayName),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: context.text.titleSmall?.copyWith(
                  color: Colors.white,
                  fontWeight: FontWeight.w800,
                  fontSize: 13.5,
                ),
              ),
            ),
          ],
        ),
      ),
    );

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: Colors.transparent,
        resizeToAvoidBottomInset: false,
        body: SizedBox.expand(
          key: Key('ytm_artist_channel_sheet_${widget.browseId}'),
          child: Stack(
            fit: StackFit.expand,
            children: [
              // Isolated animated base fill so atmosphere fades never invalidate
              // the scroll view, hero portrait, or sticky header.
              Positioned.fill(
                child: RepaintBoundary(
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 420),
                    curve: Curves.easeOutCubic,
                    color: Color.lerp(
                      const Color(0xFF090B10),
                      _atmosphere.darkBottom,
                      0.72,
                    ),
                  ),
                ),
              ),
              // 0. Static Cached Liquid Glass Cover Canvas (only the low-res
              //    portrait passes through ImageFilter.blur; smooth radial/linear
              //    blooms composite directly above inside the same RepaintBoundary)
              Positioned.fill(
                child: PlayerArtworkBoundary(
                  child: ClipRect(
                    child: KeyedSubtree(
                      key: const Key('artist_liquid_glass_backdrop'),
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          Transform.scale(
                            scale: 1.18,
                            child: ImageFiltered(
                              imageFilter: ImageFilter.blur(
                                sigmaX: 28,
                                sigmaY: 28,
                                tileMode: TileMode.clamp,
                              ),
                              child: _ArtistHeroBackdrop(
                                imageUrl: displayArt,
                                artistName: displayName,
                                atmosphere: displayArt.isEmpty
                                    ? _atmosphere
                                    : CoverAtmosphere.defaultObsidian,
                                lowResForBlur: true,
                              ),
                            ),
                          ),
                          DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: RadialGradient(
                                center: const Alignment(-0.55, -0.22),
                                radius: 1.08,
                                colors: [
                                  Color.lerp(
                                    _atmosphere.glowColor,
                                    Colors.white,
                                    0.20,
                                  )!
                                      .withAlpha(105),
                                  Colors.transparent,
                                ],
                              ),
                            ),
                          ),
                          DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: RadialGradient(
                                center: const Alignment(0.68, 0.48),
                                radius: 1.05,
                                colors: [
                                  _atmosphere.glowColor.withAlpha(88),
                                  Colors.transparent,
                                ],
                              ),
                            ),
                          ),
                          DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                                stops: const [0.0, 0.48, 1.0],
                                colors: [
                                  Colors.white.withAlpha(18),
                                  Colors.transparent,
                                  _atmosphere.darkBottom.withAlpha(48),
                                ],
                              ),
                            ),
                          ),
                          // Velvet optical liquid-glass glaze (cached inside the
                          // same RepaintBoundary so scroll frames do zero redraw)
                          DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                stops: const [0.0, 0.34, 0.70, 1.0],
                                colors: [
                                  Colors.black.withAlpha(20),
                                  _atmosphere.darkTop.withAlpha(62),
                                  _atmosphere.darkMid.withAlpha(108),
                                  _atmosphere.darkBottom.withAlpha(154),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),

              // Keep motion above the blurred cover but behind the portrait and songs.
              if (tokens.isClassic)
                Positioned.fill(
                  child: ClassicArt(
                    key: const Key('artist_background_art'),
                    artistHeroHeight: heroHeight + 20,
                  ),
                ),

              // 1. Main Scrollable Editorial Artist Canvas
              CustomScrollView(
                controller: _scrollController,
                physics: SkiftScrollPhysics.sheet,
                scrollCacheExtent: const ScrollCacheExtent.pixels(640),
                slivers: [
                  // Hero Portrait + Cached Gradient Blend into Liquid Glass
                  SliverToBoxAdapter(
                    child: ClipRect(
                      child: SizedBox(
                        height: heroHeight + 20,
                        child: Stack(
                          fit: StackFit.expand,
                          clipBehavior: Clip.hardEdge,
                          children: [
                            // Parallax Hero Artwork (pure GPU translate, cached ShaderMask)
                            ClipRect(
                              child: ValueListenableBuilder<double>(
                                valueListenable: _heroParallax,
                                builder: (_, parallaxY, child) {
                                  return Transform.translate(
                                    offset: Offset(0, parallaxY),
                                    child: child,
                                  );
                                },
                                child: RepaintBoundary(
                                  child: ShaderMask(
                                    blendMode: BlendMode.dstIn,
                                    shaderCallback: (rect) =>
                                        const LinearGradient(
                                      begin: Alignment.topCenter,
                                      end: Alignment.bottomCenter,
                                      stops: [
                                        0.0,
                                        0.36,
                                        0.48,
                                        0.60,
                                        0.72,
                                        0.84,
                                        0.94,
                                        1.0,
                                      ],
                                      colors: [
                                        Colors.white,
                                        Colors.white,
                                        Color(0xEBFFFFFF),
                                        Color(0xC2FFFFFF),
                                        Color(0x85FFFFFF),
                                        Color(0x42FFFFFF),
                                        Color(0x14FFFFFF),
                                        Colors.transparent,
                                      ],
                                    ).createShader(rect),
                                    child: _ArtistHeroBackdrop(
                                      imageUrl: displayArt,
                                      artistName: displayName,
                                      atmosphere: displayArt.isEmpty
                                          ? _atmosphere
                                          : CoverAtmosphere.defaultObsidian,
                                    ),
                                  ),
                                ),
                              ),
                            ),

                            // Subtle readability vignette behind top bar & title
                            DecoratedBox(
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  begin: Alignment.topCenter,
                                  end: Alignment.bottomCenter,
                                  stops: const [0.0, 0.14, 0.30, 0.62, 0.86, 1.0],
                                  colors: [
                                    Colors.black.withAlpha(118),
                                    Colors.black.withAlpha(48),
                                    Colors.transparent,
                                    Colors.black.withAlpha(64),
                                    Colors.black.withAlpha(32),
                                    Colors.transparent,
                                  ],
                                ),
                              ),
                            ),

                            // Ambient Glow Halo behind Hero Transport
                            Positioned(
                              left: 0,
                              right: 0,
                              bottom: 18,
                              height: 150,
                              child: IgnorePointer(
                                child: DecoratedBox(
                                  decoration: BoxDecoration(
                                    gradient: RadialGradient(
                                      center: Alignment.center,
                                      radius: 0.72,
                                      colors: [
                                        _atmosphere.glowColor.withAlpha(92),
                                        Colors.transparent,
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),

                            // Centered Artist Name + Status + Transport Cluster
                            Positioned(
                              left: 20,
                              right: 20,
                              bottom: 14,
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  if (isArtistCurrentlyActive) ...[
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 4,
                                      ),
                                      margin: const EdgeInsets.only(bottom: 8),
                                      decoration: BoxDecoration(
                                        color: Colors.white.withAlpha(26),
                                        borderRadius:
                                            BorderRadius.circular(999),
                                        border: Border.all(
                                          color: Colors.white.withAlpha(55),
                                        ),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          AnimatedPlayingBars(
                                            animate: isArtistActivelyPlaying,
                                            color: tokens.accent,
                                            width: 13,
                                            height: 11,
                                          ),
                                          const SizedBox(width: 6),
                                          Text(
                                            isArtistActivelyPlaying
                                                ? 'NOW PLAYING'
                                                : 'PAUSED',
                                            style: SkiftTheme.mono(
                                              color: Colors.white,
                                              size: 9.5,
                                              weight: FontWeight.w800,
                                              letterSpacing: 0.9,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                  if (tokens.isClassic)
                                    const ClassicBloom(size: 25),
                                  Text(
                                    context.musicArtist(displayName),
                                    textAlign: TextAlign.center,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: context.text.headlineMedium?.copyWith(
                                          color: Colors.white,
                                          fontSize: 32,
                                          fontWeight: FontWeight.w800,
                                          letterSpacing: -0.7,
                                          height: 1.08,
                                          shadows: [
                                            Shadow(
                                              color:
                                                  Colors.black.withAlpha(140),
                                              blurRadius: 18,
                                              offset: const Offset(0, 4),
                                            ),
                                          ],
                                        ) ??
                                        const TextStyle(
                                          color: Colors.white,
                                          fontSize: 32,
                                          fontWeight: FontWeight.w800,
                                          letterSpacing: -0.7,
                                        ),
                                  ),
                                  if (subsLabel.isNotEmpty) ...[
                                    const SizedBox(height: 5),
                                    Text(
                                      subsLabel,
                                      textAlign: TextAlign.center,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: context.text.bodySmall?.copyWith(
                                        color: Colors.white.withAlpha(185),
                                        fontSize: 12.2,
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                  ],
                                  const SizedBox(height: 18),
                                  // Reference 3-Button Centered Transport Cluster
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      _GlassCircleIconButton(
                                        key: const Key('artist_channel_shuffle'),
                                        size: 48,
                                        tooltip: 'Shuffle $displayName',
                                        onTap: songs.isEmpty
                                            ? null
                                            : () {
                                                JiggFeedback.playTap(ref);
                                                unawaited(_playCatalog(shuffle: true));
                                              },
                                        child: Icon(
                                          Icons.shuffle_rounded,
                                          size: 21,
                                          color: songs.isEmpty
                                              ? Colors.white.withAlpha(105)
                                              : Colors.white,
                                        ),
                                      ),
                                      const SizedBox(width: 18),
                                      GestureDetector(
                                        key:
                                            const Key('artist_channel_play_all'),
                                        onTap: songs.isEmpty
                                            ? null
                                            : () {
                                                JiggFeedback.playTap(ref);
                                                final ctrl = ref.read(
                                                  audioControllerProvider
                                                      .notifier,
                                                );
                                                if (isArtistCurrentlyActive) {
                                                  unawaited(
                                                    ctrl.togglePlayPause(),
                                                  );
                                                } else {
                                                  unawaited(_playCatalog(shuffle: false));
                                                }
                                              },
                                        child: AnimatedContainer(
                                          duration:
                                              const Duration(milliseconds: 220),
                                          width: 68,
                                          height: 68,
                                          decoration: BoxDecoration(
                                            shape: BoxShape.circle,
                                            color: songs.isEmpty
                                                ? Colors.white.withAlpha(180)
                                                : (tokens.useClassicPeach ? tokens.classicControl : Colors.white),
                                            boxShadow: [
                                              BoxShadow(
                                                color: Colors.black
                                                    .withAlpha(95),
                                                blurRadius: 22,
                                                offset: const Offset(0, 8),
                                              ),
                                              BoxShadow(
                                                color: _atmosphere.glowColor
                                                    .withAlpha(110),
                                                blurRadius: 24,
                                                spreadRadius: 1,
                                              ),
                                            ],
                                          ),
                                          child: Center(
                                            child: isArtistActivelyPlaying
                                                ? Icon(
                                                    Icons.pause_rounded,
                                                    size: 32,
                                                    color:
                                                        _atmosphere.darkBottom,
                                                  )
                                                : Padding(
                                                    padding:
                                                        const EdgeInsets.only(
                                                      left: 3,
                                                    ),
                                                    child: TyfsIcon(
                                                      TyfsIconGlyph.play,
                                                      size: 24,
                                                      color: _atmosphere
                                                          .darkBottom,
                                                    ),
                                                  ),
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 18),
                                      _GlassCircleIconButton(
                                        key: const Key(
                                          'artist_channel_hero_radio',
                                        ),
                                        size: 48,
                                        isActive: _loadingRadio,
                                        tooltip:
                                            'Start $displayName endless radio mix',
                                        onTap: songs.isEmpty &&
                                                (_channel?.radioPlaylistId ??
                                                        '')
                                                    .isEmpty
                                            ? null
                                            : () => unawaited(
                                                  _startArtistRadio(
                                                    displayName,
                                                    songs,
                                                  ),
                                                ),
                                        child: _loadingRadio
                                            ? const SizedBox(
                                                width: 18,
                                                height: 18,
                                                child:
                                                    CircularProgressIndicator(
                                                  strokeWidth: 2,
                                                  color: Colors.white,
                                                ),
                                              )
                                            : Icon(
                                                Icons.sensors_rounded,
                                                size: 22,
                                                color: songs.isEmpty &&
                                                        (_channel
                                                                    ?.radioPlaylistId ??
                                                                '')
                                                            .isEmpty
                                                    ? Colors.white.withAlpha(
                                                        105,
                                                      )
                                                    : Colors.white,
                                              ),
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
                    ),

                    if (_loadingChannel)
                      const SliverToBoxAdapter(
                        child: Padding(
                          padding: EdgeInsets.fromLTRB(18, 12, 18, 28),
                          child: TrackListSkeleton(itemCount: 7),
                        ),
                      )
                    else ...[
                      // 2. Featured / Recent Release Glass Card (Reference Signature)
                      if (featuredRelease != null &&
                          (_sectionFilter == _ArtistSectionFilter.all ||
                              _sectionFilter == _ArtistSectionFilter.albums ||
                              _sectionFilter == _ArtistSectionFilter.singles))
                        SliverToBoxAdapter(
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(18, 8, 18, 10),
                            child: _FeaturedReleaseGlassCard(
                              album: featuredRelease.album,
                              badgeLabel: featuredRelease.badgeLabel,
                              onTap: () => _openAlbumOrPlaylist(
                                title: featuredRelease.album.title,
                                subtitle:
                                    featuredRelease.album.formattedSubtitle,
                                browseId: featuredRelease.album.browseId,
                                artworkUrl: featuredRelease.album.artworkUrl,
                                badgeLabel: featuredRelease.album.typeLabel
                                    .toUpperCase(),
                                fallbackArtist: displayName,
                                fallbackAlbum: featuredRelease.album.title,
                              ),
                            ),
                          ),
                        ),

                      // 3. Unique Section Filter Pills
                      if (availableFilters.length > 2)
                        SliverToBoxAdapter(
                          child: SizedBox(
                            height: 44,
                            child: ListView.separated(
                              scrollDirection: Axis.horizontal,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 18,
                                vertical: 4,
                              ),
                              itemCount: availableFilters.length,
                              separatorBuilder: (_, __) =>
                                  const SizedBox(width: 8),
                              itemBuilder: (context, idx) {
                                final filter = availableFilters[idx];
                                final selected = _sectionFilter == filter;
                                return GestureDetector(
                                  onTap: () {
                                    HapticFeedback.selectionClick();
                                    setState(() => _sectionFilter = filter);
                                    if (_showingCatalog && _usedTokens.isEmpty) {
                                      unawaited(_loadNextPage());
                                    }
                                  },
                                  child: AnimatedContainer(
                                    duration: const Duration(milliseconds: 180),
                                    height: 34,
                                    alignment: Alignment.center,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 15,
                                    ),
                                    decoration: selected
                                        ? BoxDecoration(
                                            color: Colors.white,
                                            borderRadius:
                                                BorderRadius.circular(999),
                                            border: Border.all(
                                              color: Colors.white,
                                            ),
                                          )
                                        : _liquidGlassDecoration(
                                            radius: 999,
                                            tint: _atmosphere.glowColor,
                                          ),
                                    child: Text(
                                      filter.label,
                                      textAlign: TextAlign.center,
                                      textHeightBehavior:
                                          const TextHeightBehavior(
                                        applyHeightToFirstAscent: false,
                                        applyHeightToLastDescent: false,
                                      ),
                                      style: context.text.bodySmall?.copyWith(
                                        color: selected
                                            ? _atmosphere.darkBottom
                                            : Colors.white.withAlpha(228),
                                        fontWeight: FontWeight.w700,
                                        fontSize: 12,
                                        height: 1.0,
                                      ),
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                        ),

                      // 4. Top Songs Section
                      if ((songs.isNotEmpty || _hasMore) &&
                          (_sectionFilter == _ArtistSectionFilter.all ||
                              _sectionFilter == _ArtistSectionFilter.songs)) ...[
                        SliverToBoxAdapter(
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(18, 14, 18, 8),
                            child: Row(
                              children: [
                                Text(
                                  'Top songs',
                                  style: context.text.titleMedium?.copyWith(
                                    color: Colors.white,
                                    fontSize: 19,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: -0.3,
                                  ),
                                ),
                                const Spacer(),
                                if (canExpandSongs &&
                                    _sectionFilter !=
                                        _ArtistSectionFilter.songs)
                                  GestureDetector(
                                    key: const Key(
                                      'artist_channel_show_all_songs',
                                    ),
                                    onTap: () {
                                      JiggFeedback.playTap(ref);
                                      if (!_songsExpanded && _usedTokens.isEmpty) {
                                        unawaited(_loadNextPage());
                                      }
                                      setState(() {
                                        _songsExpanded = !_songsExpanded;
                                      });
                                    },
                                    child: Container(
                                      height: 28,
                                      alignment: Alignment.center,
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 12,
                                      ),
                                      decoration: _liquidGlassDecoration(
                                        radius: 999,
                                        tint: _atmosphere.glowColor,
                                      ),
                                      child: Text(
                                        _loadingAllSongs && !_songsExpanded
                                            ? 'Loading…'
                                            : (_songsExpanded
                                                ? 'Show less'
                                                : 'Show all'),
                                        textAlign: TextAlign.center,
                                        textHeightBehavior:
                                            const TextHeightBehavior(
                                          applyHeightToFirstAscent: false,
                                          applyHeightToLastDescent: false,
                                        ),
                                        style: SkiftTheme.mono(
                                          color: Colors.white,
                                          size: 10.5,
                                          weight: FontWeight.w700,
                                        ).copyWith(height: 1.0),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                        SliverFixedExtentList.builder(
                          itemExtent: 66.0,
                          itemCount: visibleSongs.length,
                          itemBuilder: (context, idx) {
                            final track = visibleSongs[idx];
                            final isCurrent = activeTrack?.id == track.id;
                            return RepaintBoundary(
                              child: _DownloadedAwareArtistSongRow(
                                track: track,
                                index: idx,
                                isCurrent: isCurrent,
                                isPlaying: isCurrent && playback.isPlaying,
                                accent: tokens.accent,
                                onTap: () {
                                  JiggFeedback.playTap(ref);
                                  ref
                                      .read(audioControllerProvider.notifier)
                                      .playTrack(track, queue: songs);
                                },
                                onMore: () {
                                  JiggFeedback.playTap(ref);
                                  _openTrackMenu(track, songs);
                                },
                              ),
                            );
                          },
                        ),
                        if (_hasMore && (_showingCatalog || songs.isEmpty))
                          SliverToBoxAdapter(child: _pageButton()),
                        if (!_songsExpanded &&
                            _sectionFilter != _ArtistSectionFilter.songs &&
                            songs.length > 5)
                          SliverToBoxAdapter(
                            child: Padding(
                              padding: const EdgeInsets.fromLTRB(18, 6, 18, 10),
                              child: GestureDetector(
                                onTap: () {
                                  JiggFeedback.playTap(ref);
                                  setState(() => _songsExpanded = true);
                                  if (_usedTokens.isEmpty) unawaited(_loadNextPage());
                                },
                                child: Container(
                                  height: 40,
                                  alignment: Alignment.center,
                                  decoration: _liquidGlassDecoration(
                                    radius: 14,
                                    tint: _atmosphere.glowColor,
                                  ),
                                  child: Text(
                                    'Show all ${songs.length} songs',
                                    style: context.text.bodySmall?.copyWith(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ] else if (songs.isEmpty &&
                          (channel?.shelves.isEmpty ?? true)) ...[
                        SliverToBoxAdapter(
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
                            child: Container(
                              padding: const EdgeInsets.all(18),
                              decoration: BoxDecoration(
                                color: Colors.white.withAlpha(16),
                                borderRadius: BorderRadius.circular(18),
                                border: Border.all(
                                  color: Colors.white.withAlpha(30),
                                ),
                              ),
                              child: Column(
                                children: [
                                  Icon(
                                    Icons.music_note_rounded,
                                    color: Colors.white.withAlpha(185),
                                    size: 28,
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    'No tracks found for $displayName',
                                    textAlign: TextAlign.center,
                                    style: context.text.titleSmall?.copyWith(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    ref.read(appSettingsProvider).offlineMode
                                        ? 'Offline mode is enabled and no local songs matched this artist.'
                                        : 'Try pulling fresh results or check your connection.',
                                    textAlign: TextAlign.center,
                                    style: context.text.bodySmall?.copyWith(
                                      color: Colors.white.withAlpha(170),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],

                      // 5. Discography, Videos & Related Artists Shelves
                      if (channel != null)
                        for (final shelf in channel.shelves)
                          if (_shelfMatchesFilter(shelf))
                            SliverToBoxAdapter(
                              child: _ArtistCarouselSection(
                                shelf: shelf,
                                onMore: shelf.hasMore
                                    ? () =>
                                        _openExpandedShelf(shelf, displayName)
                                    : null,
                                onTapAlbum: (alb) => _openAlbumOrPlaylist(
                                  title: alb.title,
                                  subtitle: alb.formattedSubtitle,
                                  browseId: alb.browseId,
                                  artworkUrl: alb.artworkUrl,
                                  badgeLabel: alb.typeLabel.toUpperCase(),
                                  fallbackArtist: displayName,
                                  fallbackAlbum: alb.title,
                                ),
                                onTapPlaylist: (pl) => _openAlbumOrPlaylist(
                                  title: pl.title,
                                  subtitle: pl.formattedSubtitle,
                                  browseId: pl.browseId,
                                  artworkUrl: pl.artworkUrl,
                                  badgeLabel: 'PLAYLIST',
                                  fallbackArtist: pl.author,
                                ),
                                onTapVideo: (vid) {
                                  JiggFeedback.playTap(ref);
                                  ref
                                      .read(audioControllerProvider.notifier)
                                      .playTrack(vid, queue: shelf.videos);
                                },
                                onTapArtist: (art) {
                                  JiggFeedback.playTap(ref);
                                  YtmArtistChannelSheet.show(
                                    context,
                                    browseId: art.browseId,
                                    artistName: art.name,
                                    subtitle: art.subtitle,
                                    artworkUrl: art.artworkUrl,
                                    onTrackMore: widget.onTrackMore,
                                    openedFromPlayer: widget.openedFromPlayer,
                                  );
                                },
                              ),
                            ),

                      // 6. About / Artist Biography Glass Card
                      if ((channel?.description ?? '').isNotEmpty &&
                          (_sectionFilter == _ArtistSectionFilter.all ||
                              _sectionFilter == _ArtistSectionFilter.about))
                        SliverToBoxAdapter(
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(18, 18, 18, 14),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'About',
                                  style: context.text.titleMedium?.copyWith(
                                    color: Colors.white,
                                    fontSize: 18,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                const SizedBox(height: 10),
                                GestureDetector(
                                  onTap: () {
                                    JiggFeedback.playTap(ref);
                                    setState(
                                      () => _aboutExpanded = !_aboutExpanded,
                                    );
                                  },
                                  child: Container(
                                    width: double.infinity,
                                    padding: const EdgeInsets.all(16),
                                    decoration: _liquidGlassDecoration(
                                      radius: 18,
                                      tint: _atmosphere.glowColor,
                                      elevated: true,
                                    ),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          channel!.description,
                                          maxLines: _aboutExpanded ? null : 4,
                                          overflow: _aboutExpanded
                                              ? TextOverflow.visible
                                              : TextOverflow.ellipsis,
                                          style: context.text.bodySmall
                                              ?.copyWith(
                                            color: Colors.white.withAlpha(200),
                                            height: 1.5,
                                          ),
                                        ),
                                        const SizedBox(height: 8),
                                        Text(
                                          _aboutExpanded
                                              ? 'Show less'
                                              : 'Read more',
                                          style: SkiftTheme.mono(
                                            color: Colors.white,
                                            size: 10.5,
                                            weight: FontWeight.w700,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                    ],

                    SliverToBoxAdapter(
                      child: SizedBox(
                        height: (activeTrack != null ? 92.0 : 28.0) + safeBottom,
                      ),
                    ),
                  ],
                ),

                // 2. Feathered Liquid Glass Top Header + Floating Pill Title
                //    Static buttons & pill stay mounted outside the scroll
                //    ValueListenableBuilder so scrolling only updates two GPU opacities.
                Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  child: RepaintBoundary(
                    child: Stack(
                      children: [
                        Positioned.fill(
                          child: IgnorePointer(
                            child: ValueListenableBuilder<double>(
                              valueListenable: _headerCollapse,
                              builder: (_, collapseT, child) => Opacity(
                                opacity: collapseT,
                                child: child,
                              ),
                              child: staticHeaderVeil,
                            ),
                          ),
                        ),
                        Padding(
                          padding: EdgeInsets.fromLTRB(16, topPad, 16, 28),
                          child: Row(
                            children: [
                              _GlassCircleIconButton(
                                key: const Key('artist_channel_back_button'),
                                size: 40,
                                highContrastHeader: true,
                                tooltip: 'Back',
                                onTap: () {
                                  HapticFeedback.selectionClick();
                                  Navigator.of(context).pop();
                                },
                                child: const Icon(
                                  Icons.chevron_left_rounded,
                                  size: 24,
                                  color: Colors.white,
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Align(
                                  alignment: Alignment.centerLeft,
                                  child: ValueListenableBuilder<double>(
                                    valueListenable: _headerCollapse,
                                    builder: (_, collapseT, child) => Opacity(
                                      opacity: collapseT,
                                      child: IgnorePointer(
                                        ignoring: collapseT < 0.4,
                                        child: child,
                                      ),
                                    ),
                                    child: headerTitlePill,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              // Unified Liquid Glass Right Pill (Search | Play Next | More Tools)
                              _GlassActionPill(
                                children: [
                                  _GlassPillIconTap(
                                    key: const Key('artist_channel_search'),
                                    tooltip: 'Search artist catalog',
                                    onTap: () => _openCatalogSearchSheet(
                                      displayName,
                                      displayArt,
                                      songs,
                                      channel,
                                    ),
                                    child: const Icon(
                                      Icons.search_rounded,
                                      size: 19,
                                      color: Colors.white,
                                    ),
                                  ),
                                  _GlassPillIconTap(
                                    key: const Key('artist_channel_queue_next'),
                                    tooltip: 'Play artist next',
                                    onTap: () => unawaited(
                                      _queueArtistNext(displayName, songs),
                                    ),
                                    child: const Icon(
                                      Icons.playlist_play_rounded,
                                      size: 21,
                                      color: Colors.white,
                                    ),
                                  ),
                                  _GlassPillIconTap(
                                    key: const Key('artist_channel_more'),
                                    tooltip: 'Artist tools & options',
                                    onTap: () => _openArtistActionsSheet(
                                      displayName,
                                      displayArt,
                                      subsLabel,
                                      channel,
                                      songs,
                                      isFollowed,
                                    ),
                                    child: _downloadingTop
                                        ? const SizedBox(
                                            width: 16,
                                            height: 16,
                                            child: CircularProgressIndicator(
                                              strokeWidth: 2,
                                              color: Colors.white,
                                            ),
                                          )
                                        : const Icon(
                                            Icons.more_horiz_rounded,
                                            size: 20,
                                            color: Colors.white,
                                          ),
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

                // 3. Homepage Floating Liquid Glass Mini-Player
                if (activeTrack != null)
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: math.max(8.0, safeBottom),
                    child: RepaintBoundary(
                      child: _ArtistHomepageMiniPlayer(
                        key: const Key('artist_channel_mini_player'),
                        track: activeTrack,
                        isPlaying: playback.isPlaying,
                        onExpand: () {
                          JiggFeedback.playTap(ref);
                          if (widget.openedFromPlayer) {
                            Navigator.of(context).pop();
                          } else {
                            NowPlayingSheet.show(context);
                          }
                        },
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

class _ArtistHeroBackdrop extends StatelessWidget {
  const _ArtistHeroBackdrop({
    required this.imageUrl,
    required this.artistName,
    required this.atmosphere,
    this.lowResForBlur = false,
  });

  static final Map<String, bool> _localFileExistsCache = <String, bool>{};

  static bool _cachedFileExists(String path) {
    final hit = _localFileExistsCache[path];
    if (hit != null) return hit;
    if (_localFileExistsCache.length >= 64) {
      _localFileExistsCache.remove(_localFileExistsCache.keys.first);
    }
    final exists = File(path).existsSync();
    _localFileExistsCache[path] = exists;
    return exists;
  }

  final String imageUrl;
  final String artistName;
  final CoverAtmosphere atmosphere;
  final bool lowResForBlur;

  @override
  Widget build(BuildContext context) {
    final clean = imageUrl.trim();
    Widget fallback() {
      final initial = artistName.trim().isNotEmpty
          ? artistName.trim().substring(0, 1).toUpperCase()
          : '?';
      return DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              atmosphere.glowColor,
              atmosphere.darkTop,
              atmosphere.darkMid,
            ],
          ),
        ),
        child: Center(
          child: Text(
            initial,
            style: TextStyle(
              color: Colors.white.withAlpha(42),
              fontSize: 132,
              fontWeight: FontWeight.w900,
            ),
          ),
        ),
      );
    }

    if (clean.isEmpty) return fallback();

    final isRemote = clean.startsWith('http://') ||
        clean.startsWith('https://') ||
        clean.startsWith('//');

    final targetW = lowResForBlur ? 180 :
        (MediaQuery.sizeOf(context).width * MediaQuery.devicePixelRatioOf(context))
            .ceil().clamp(192, 720);

    if (!isRemote && !kIsWeb) {
      if (_cachedFileExists(clean)) {
        return Image.file(
          File(clean),
          fit: BoxFit.cover,
          alignment: const Alignment(0, -0.25),
          cacheWidth: targetW,
          errorBuilder: (_, __, ___) => fallback(),
        );
      }
      return fallback();
    }

    final resolvedUrl = ArtworkUrlResolver.candidatesFor(
      clean, maxTargetPx: lowResForBlur ? 192 : targetW,
    ).firstOrNull ?? clean;
    return CachedNetworkImage(
      imageUrl: resolvedUrl,
      fit: BoxFit.cover,
      alignment: const Alignment(0, -0.25),
      memCacheWidth: targetW,
      placeholder: (_, __) => fallback(),
      errorWidget: (_, __, ___) => fallback(),
    );
  }
}

BoxDecoration _liquidGlassDecoration({
  required double radius,
  Color? tint,
  bool elevated = false,
  bool isCircle = false,
  bool smoked = false,
}) {
  if (smoked) {
    final midTint = tint != null
        ? Color.lerp(const Color(0xB40E1118), tint, 0.14)!
        : const Color(0xB40E1118);
    return BoxDecoration(
      shape: isCircle ? BoxShape.circle : BoxShape.rectangle,
      borderRadius: isCircle ? null : BorderRadius.circular(radius),
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        stops: const [0.0, 0.45, 1.0],
        colors: [
          const Color(0xA6161922),
          midTint,
          const Color(0xC7080A0F),
        ],
      ),
      border: Border.all(
        color: Colors.white.withAlpha(88),
        width: 0.95,
      ),
      boxShadow: elevated
          ? [
              BoxShadow(
                color: Colors.black.withAlpha(72),
                blurRadius: 18,
                offset: const Offset(0, 6),
              ),
            ]
          : null,
    );
  }
  final midTint = tint != null
      ? Color.lerp(Colors.white, tint, 0.32)!.withAlpha(24)
      : Colors.white.withAlpha(20);
  return BoxDecoration(
    shape: isCircle ? BoxShape.circle : BoxShape.rectangle,
    borderRadius: isCircle ? null : BorderRadius.circular(radius),
    gradient: LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      stops: const [0.0, 0.45, 1.0],
      colors: [
        Colors.white.withAlpha(46),
        midTint,
        Colors.white.withAlpha(10),
      ],
    ),
    border: Border.all(
      color: Colors.white.withAlpha(72),
      width: 0.95,
    ),
    boxShadow: elevated
        ? [
            BoxShadow(
              color: Colors.black.withAlpha(44),
              blurRadius: 20,
              offset: const Offset(0, 8),
            ),
          ]
        : null,
  );
}

class _GlassCircleIconButton extends StatelessWidget {
  const _GlassCircleIconButton({
    required this.size,
    required this.child,
    this.onTap,
    this.tooltip,
    this.isActive = false,
    this.highContrastHeader = false,
    super.key,
  });

  final double size;
  final Widget child;
  final VoidCallback? onTap;
  final String? tooltip;
  final bool isActive;
  final bool highContrastHeader;

  @override
  Widget build(BuildContext context) {
    final colors = isActive
        ? [
            Colors.white.withAlpha(74),
            Colors.white.withAlpha(38),
            Colors.white.withAlpha(22),
          ]
        : highContrastHeader
            ? const [
                Color(0xA6161922),
                Color(0xB80E1117),
                Color(0xCC07090E),
              ]
            : [
                Colors.black.withAlpha(64),
                Colors.black.withAlpha(88),
                Colors.black.withAlpha(118),
              ];
    final btn = GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            stops: const [0.0, 0.5, 1.0],
            colors: colors,
          ),
          border: Border.all(
            color: isActive
                ? Colors.white.withAlpha(108)
                : (highContrastHeader
                    ? Colors.white.withAlpha(90)
                    : Colors.white.withAlpha(76)),
            width: 0.95,
          ),
          boxShadow: highContrastHeader
              ? [
                  BoxShadow(
                    color: Colors.black.withAlpha(70),
                    blurRadius: 16,
                    offset: const Offset(0, 5),
                  ),
                ]
              : null,
        ),
        child: Center(child: child),
      ),
    );
    if (tooltip == null) return btn;
    return Tooltip(message: tooltip!, child: btn);
  }
}

class _GlassActionPill extends StatelessWidget {
  const _GlassActionPill({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 40,
      padding: const EdgeInsets.symmetric(horizontal: 6),
      decoration: _liquidGlassDecoration(
        radius: 999,
        elevated: true,
        smoked: true,
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: children),
    );
  }
}

class _GlassPillIconTap extends StatelessWidget {
  const _GlassPillIconTap({
    required this.child,
    required this.onTap,
    required this.tooltip,
    super.key,
  });

  final Widget child;
  final VoidCallback onTap;
  final String tooltip;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: SizedBox(
          width: 36,
          height: 36,
          child: Center(child: child),
        ),
      ),
    );
  }
}

class _FeaturedReleaseGlassCard extends StatelessWidget {
  const _FeaturedReleaseGlassCard({
    required this.album,
    required this.badgeLabel,
    required this.onTap,
  });

  final YtmAlbumResult album;
  final String badgeLabel;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      key: const Key('artist_featured_release_card'),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: _liquidGlassDecoration(
          radius: 22,
          elevated: true,
        ),
        child: Row(
              children: [
                Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(14),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withAlpha(80),
                        blurRadius: 14,
                        offset: const Offset(0, 6),
                      ),
                    ],
                  ),
                  child: TrackArtwork(
                    imageUrl: album.artworkUrl,
                    seed: album.title.hashCode,
                    size: 74,
                    radius: 14,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (album.year.isNotEmpty)
                        Text(
                          album.year,
                          style: context.text.bodySmall?.copyWith(
                            color: Colors.white.withAlpha(175),
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      const SizedBox(height: 2),
                      Text(
                        album.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: context.text.titleMedium?.copyWith(
                          color: Colors.white,
                          fontSize: 16.5,
                          fontWeight: FontWeight.w700,
                          height: 1.15,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        badgeLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: context.text.bodySmall?.copyWith(
                          color: Colors.white.withAlpha(175),
                          fontSize: 12.5,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Colors.white.withAlpha(24),
                    border: Border.all(color: Colors.white.withAlpha(42)),
                  ),
                  child: Icon(
                    Icons.chevron_right_rounded,
                    size: 20,
                    color: Colors.white.withAlpha(230),
                  ),
                ),
              ],
            ),
          ),
    );
  }
}

class _ArtistHomepageMiniPlayer extends ConsumerWidget {
  const _ArtistHomepageMiniPlayer({
    super.key,
    required this.track,
    required this.isPlaying,
    required this.onExpand,
  });

  final MediaTrack track;
  final bool isPlaying;
  final VoidCallback onExpand;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final audioCtrl = ref.read(audioControllerProvider.notifier);
    final playbackMeta = ref.watch(
      audioControllerProvider.select(
        (s) => (
          isBuffering: s.isBuffering,
          duration: s.duration,
        ),
      ),
    );
    final navPrefs = ref.watch(
      appSettingsProvider.select(
        (s) => (
          style: s.navigationBarStyle,
          pillAccent: s.floatingNavPillAccent,
          pillSurface: s.floatingNavPillSurface,
        ),
      ),
    );
    final outputSnap = ref.watch(
      audioOutputProvider.select(
        (o) => (
          name: o.activeDeviceName,
          isExternal: o.isExternalActive,
        ),
      ),
    );
    final isFloatingNav = navPrefs.style == NavigationBarStyle.floatingPill;
    final miniPillSurface = navPrefs.pillSurface.isGlass
        ? navPrefs.pillSurface
        : FloatingNavPillSurface.liquidGlass;
    final darkTheme = Theme.of(context).brightness == Brightness.dark
        ? Theme.of(context)
        : SkiftTheme.dark();

    return Theme(
      data: darkTheme,
      child: YtMusicGlassMiniPlayer(
        title: context.musicTitle(track.title),
        artist: context.musicArtist(track.artist),
        artworkUrl: track.artworkUrl,
        localCoverPath: track.localCoverPath,
        seed: track.accentSeed,
        isLive: track.isLive || track.provider == TrackProvider.radio,
        isPlaying: isPlaying,
        isBuffering: playbackMeta.isBuffering,
        duration: playbackMeta.duration,
        positionListenable: audioCtrl.positionListenable,
        floating: true,
        pillSurface: miniPillSurface,
        floatingEmeraldAccent: isFloatingNav &&
            navPrefs.pillAccent == FloatingNavPillAccent.emerald,
        connectedDeviceName: outputSnap.name,
        isExternalDeviceActive: outputSnap.isExternal,
        onExpand: onExpand,
        onOpenConnectDevice: () {
          JiggFeedback.playTap(ref);
          ConnectDeviceSheet.show(context);
        },
        onPlayPause: () {
          JiggFeedback.playTap(ref);
          unawaited(audioCtrl.togglePlayPause());
        },
        onNext: () {
          JiggFeedback.playTap(ref);
          unawaited(audioCtrl.skipNext());
        },
        onPrevious: () {
          JiggFeedback.playTap(ref);
          unawaited(audioCtrl.skipPrevious());
        },
      ),
    );
  }
}

/// Isolates `musicDownloadProvider` observation to a single song row so
/// download progress updates never rebuild the entire artist channel page.
class _DownloadedAwareArtistSongRow extends ConsumerWidget {
  const _DownloadedAwareArtistSongRow({
    required this.track,
    required this.index,
    required this.isCurrent,
    required this.isPlaying,
    required this.accent,
    required this.onTap,
    required this.onMore,
  });

  final MediaTrack track;
  final int index;
  final bool isCurrent;
  final bool isPlaying;
  final Color accent;
  final VoidCallback onTap;
  final VoidCallback onMore;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isDownloaded = ref.watch(
      musicDownloadProvider.select((s) => s.recordFor(track) != null),
    );
    return _ArtistSongRow(
      track: track,
      index: index,
      isCurrent: isCurrent,
      isPlaying: isPlaying,
      isDownloaded: isDownloaded,
      accent: accent,
      onTap: onTap,
      onMore: onMore,
    );
  }
}

class _ArtistSongRow extends StatelessWidget {
  const _ArtistSongRow({
    required this.track,
    required this.index,
    required this.isCurrent,
    required this.onTap,
    this.isPlaying = false,
    this.isDownloaded = false,
    this.accent,
    this.onMore,
  });

  final MediaTrack track;
  final int index;
  final bool isCurrent;
  final bool isPlaying;
  final bool isDownloaded;
  final Color? accent;
  final VoidCallback onTap;
  final VoidCallback? onMore;

  @override
  Widget build(BuildContext context) {
    final activeColor = accent ?? Colors.white;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        height: 62,
        margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
        decoration: isCurrent
            ? _liquidGlassDecoration(radius: 14, tint: activeColor)
            : null,
        child: Row(
          children: [
            if (isCurrent)
              Stack(
                alignment: Alignment.center,
                children: [
                  TrackArtwork(
                    imageUrl: track.effectiveArtwork,
                    localPath: track.localCoverPath,
                    seed: track.accentSeed,
                    fallbackVideoId: track.videoId ?? '',
                    size: 48,
                    radius: 10,
                  ),
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: Colors.black.withAlpha(130),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Center(
                      child: AnimatedPlayingBars(
                        animate: isPlaying,
                        color: activeColor,
                        width: 16,
                        height: 14,
                      ),
                    ),
                  ),
                ],
              )
            else
              TrackArtwork(
                imageUrl: track.effectiveArtwork,
                localPath: track.localCoverPath,
                seed: track.accentSeed,
                fallbackVideoId: track.videoId ?? '',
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
                      color: isCurrent ? activeColor : Colors.white,
                      fontWeight: FontWeight.w700,
                      fontSize: 14.2,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    [
                      context.musicArtist(track.artist),
                      if (track.album.isNotEmpty) track.album,
                    ].join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.text.bodySmall?.copyWith(
                      color: Colors.white.withAlpha(168),
                      fontSize: 12.2,
                    ),
                  ),
                ],
              ),
            ),
            if (isDownloaded) ...[
              const SizedBox(width: 6),
              Icon(
                Icons.download_done_rounded,
                size: 16,
                color: Colors.white.withAlpha(195),
              ),
            ],
            if (track.durationSec > 0) ...[
              const SizedBox(width: 8),
              Text(
                track.formattedDuration,
                style: SkiftTheme.mono(
                  color: Colors.white.withAlpha(160),
                  size: 10.5,
                  weight: FontWeight.w600,
                ),
              ),
            ],
            if (onMore != null)
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: onMore,
                child: SizedBox(
                  width: 38,
                  height: 48,
                  child: Center(
                    child: Icon(
                      Icons.more_vert_rounded,
                      size: 18,
                      color: Colors.white.withAlpha(180),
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

class _ArtistCarouselSection extends StatelessWidget {
  const _ArtistCarouselSection({
    required this.shelf,
    this.onMore,
    required this.onTapAlbum,
    required this.onTapPlaylist,
    required this.onTapVideo,
    required this.onTapArtist,
  });

  final YtmArtistShelf shelf;
  final VoidCallback? onMore;
  final void Function(YtmAlbumResult) onTapAlbum;
  final void Function(YtmPlaylistResult) onTapPlaylist;
  final void Function(MediaTrack) onTapVideo;
  final void Function(YtmArtistResult) onTapArtist;

  @override
  Widget build(BuildContext context) {
    final isVideos = shelf.kind == YtmArtistShelfKind.videos;
    final isArtists = shelf.kind == YtmArtistShelfKind.artists;
    final cardWidth = isVideos ? 204.0 : (isArtists ? 114.0 : 142.0);
    final artHeight = isVideos ? 114.0 : (isArtists ? 106.0 : 142.0);
    final listHeight = artHeight + 56.0;

    final itemCount = switch (shelf.kind) {
      YtmArtistShelfKind.albums ||
      YtmArtistShelfKind.singles =>
        shelf.albums.length,
      YtmArtistShelfKind.playlists => shelf.playlists.length,
      YtmArtistShelfKind.videos => shelf.videos.length,
      YtmArtistShelfKind.artists => shelf.artists.length,
    };

    return Padding(
      padding: const EdgeInsets.only(top: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 0, 18, 10),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    shelf.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.text.titleMedium?.copyWith(
                      color: Colors.white,
                      fontSize: 18.5,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.25,
                    ),
                  ),
                ),
                if (onMore != null)
                  GestureDetector(
                    onTap: onMore,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 11,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withAlpha(20),
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: Colors.white.withAlpha(36)),
                      ),
                      child: Text(
                        'More',
                        style: SkiftTheme.mono(
                          color: Colors.white,
                          size: 10.5,
                          weight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          RepaintBoundary(
            child: SizedBox(
              height: listHeight,
              child: ListView.builder(
                scrollDirection: Axis.horizontal,
                scrollCacheExtent: const ScrollCacheExtent.pixels(360),
                padding: const EdgeInsets.fromLTRB(18, 0, 6, 0),
                itemExtent: cardWidth + 12.0,
                itemCount: itemCount,
                itemBuilder: (context, idx) {
                  final Widget card = switch (shelf.kind) {
                    YtmArtistShelfKind.albums || YtmArtistShelfKind.singles =>
                      _buildAlbumCard(context, shelf.albums[idx], cardWidth),
                    YtmArtistShelfKind.playlists =>
                      _buildPlaylistCard(context, shelf.playlists[idx], cardWidth),
                    YtmArtistShelfKind.videos => _buildVideoCard(
                        context,
                        shelf.videos[idx],
                        cardWidth,
                        artHeight,
                      ),
                    YtmArtistShelfKind.artists => _buildArtistCard(
                        context,
                        shelf.artists[idx],
                        cardWidth,
                        artHeight,
                      ),
                  };
                  return Padding(
                    padding: const EdgeInsets.only(right: 12),
                    child: RepaintBoundary(child: card),
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAlbumCard(
    BuildContext context,
    YtmAlbumResult alb,
    double cardWidth,
  ) {
    return GestureDetector(
      onTap: () => onTapAlbum(alb),
      child: SizedBox(
        width: cardWidth,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: Colors.white.withAlpha(28),
                ),
              ),
              child: TrackArtwork(
                imageUrl: alb.artworkUrl,
                seed: alb.title.hashCode,
                size: cardWidth,
                radius: 14,
              ),
            ),
            const SizedBox(height: 7),
            Text(
              alb.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: context.text.bodyMedium?.copyWith(
                color: Colors.white,
                fontWeight: FontWeight.w700,
                fontSize: 13,
              ),
            ),
            Text(
              [
                if (alb.year.isNotEmpty) alb.year,
                if (alb.typeLabel.isNotEmpty) alb.typeLabel,
              ].join(' · '),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: context.text.bodySmall?.copyWith(
                color: Colors.white.withAlpha(168),
                fontSize: 11.4,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPlaylistCard(
    BuildContext context,
    YtmPlaylistResult pl,
    double cardWidth,
  ) {
    return GestureDetector(
      onTap: () => onTapPlaylist(pl),
      child: SizedBox(
        width: cardWidth,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: Colors.white.withAlpha(28),
                ),
              ),
              child: TrackArtwork(
                imageUrl: pl.artworkUrl,
                seed: pl.title.hashCode,
                size: cardWidth,
                radius: 14,
              ),
            ),
            const SizedBox(height: 7),
            Text(
              pl.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: context.text.bodyMedium?.copyWith(
                color: Colors.white,
                fontWeight: FontWeight.w700,
                fontSize: 13,
              ),
            ),
            Text(
              pl.formattedSubtitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: context.text.bodySmall?.copyWith(
                color: Colors.white.withAlpha(168),
                fontSize: 11.4,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildVideoCard(
    BuildContext context,
    MediaTrack vid,
    double cardWidth,
    double artHeight,
  ) {
    return GestureDetector(
      onTap: () => onTapVideo(vid),
      child: SizedBox(
        width: cardWidth,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Stack(
              alignment: Alignment.center,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: SizedBox(
                    width: cardWidth,
                    height: artHeight,
                    child: TrackArtwork(
                      imageUrl: vid.effectiveArtwork,
                      seed: vid.accentSeed,
                      size: cardWidth,
                      radius: 14,
                    ),
                  ),
                ),
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Colors.black.withAlpha(140),
                    border: Border.all(
                      color: Colors.white.withAlpha(75),
                    ),
                  ),
                  child: const Icon(
                    Icons.play_arrow_rounded,
                    color: Colors.white,
                    size: 20,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 7),
            Text(
              context.musicTitle(vid.title),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: context.text.bodyMedium?.copyWith(
                color: Colors.white,
                fontWeight: FontWeight.w700,
                fontSize: 13,
              ),
            ),
            Text(
              context.musicArtist(vid.artist),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: context.text.bodySmall?.copyWith(
                color: Colors.white.withAlpha(168),
                fontSize: 11.4,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildArtistCard(
    BuildContext context,
    YtmArtistResult art,
    double cardWidth,
    double artHeight,
  ) {
    return GestureDetector(
      onTap: () => onTapArtist(art),
      child: SizedBox(
        width: cardWidth,
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.all(2),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: Colors.white.withAlpha(55),
                ),
              ),
              child: TrackArtwork(
                imageUrl: art.artworkUrl,
                seed: art.name.hashCode,
                size: artHeight,
                radius: artHeight / 2,
              ),
            ),
            const SizedBox(height: 7),
            Text(
              context.musicArtist(art.name),
              maxLines: 1,
              textAlign: TextAlign.center,
              overflow: TextOverflow.ellipsis,
              style: context.text.bodyMedium?.copyWith(
                color: Colors.white,
                fontWeight: FontWeight.w700,
                fontSize: 12.4,
              ),
            ),
            Text(
              art.subtitle,
              maxLines: 1,
              textAlign: TextAlign.center,
              overflow: TextOverflow.ellipsis,
              style: context.text.bodySmall?.copyWith(
                color: Colors.white.withAlpha(160),
                fontSize: 10.6,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MultiArtistPickerSheet extends ConsumerStatefulWidget {
  const _MultiArtistPickerSheet({
    required this.artists,
    required this.track,
  });

  final List<String> artists;
  final MediaTrack track;

  @override
  ConsumerState<_MultiArtistPickerSheet> createState() =>
      _MultiArtistPickerSheetState();
}

class _MultiArtistPickerSheetState
    extends ConsumerState<_MultiArtistPickerSheet> {
  late final List<String> _browseIds;
  late final List<String> _artworkUrls;
  late final List<String> _subtitles;

  @override
  void initState() {
    super.initState();
    _browseIds = List<String>.filled(widget.artists.length, '');
    _artworkUrls = List<String>.filled(widget.artists.length, '');
    _subtitles = List<String>.filled(widget.artists.length, '');
    _hydrateSync();
    unawaited(_resolveMissingArtists());
  }

  void _hydrateSync() {
    final ytm = ref.read(directYtMusicClientProvider);
    for (var i = 0; i < widget.artists.length; i++) {
      final name = widget.artists[i];
      final hintId = i == 0 ? widget.track.artistBrowseId : '';
      final cachedChannel = ytm.peekCachedArtistChannel(
        browseId: hintId,
        artistName: name,
      );
      if (cachedChannel != null) {
        _browseIds[i] = cachedChannel.browseId;
        _artworkUrls[i] = cachedChannel.artworkUrl;
        if (cachedChannel.subscribersText.isNotEmpty) {
          _subtitles[i] = '${cachedChannel.subscribersText} subscribers';
        }
      }
      if (_artworkUrls[i].isEmpty ||
          _browseIds[i].isEmpty ||
          _subtitles[i].isEmpty) {
        final cachedMeta = ytm.peekCachedArtistByName(name);
        if (cachedMeta != null) {
          if (_browseIds[i].isEmpty) _browseIds[i] = cachedMeta.browseId;
          if (_artworkUrls[i].isEmpty) _artworkUrls[i] = cachedMeta.artworkUrl;
          if (_subtitles[i].isEmpty &&
              cachedMeta.subtitle.isNotEmpty &&
              cachedMeta.subtitle != 'Artist') {
            _subtitles[i] = cachedMeta.subtitle;
          }
        }
      }
      if (_browseIds[i].isEmpty && hintId.isNotEmpty) {
        _browseIds[i] = hintId;
      }
    }
  }

  Future<void> _resolveMissingArtists() async {
    final settings = ref.read(appSettingsProvider);
    if (settings.offlineMode) return;
    final ytm = ref.read(directYtMusicClientProvider);
    await Future.wait<void>(
      List<Future<void>>.generate(widget.artists.length, (i) async {
        if (_artworkUrls[i].isNotEmpty && _browseIds[i].isNotEmpty) return;
        final name = widget.artists[i];
        try {
          final meta = await ytm.resolveArtistByName(name);
          if (!mounted) return;
          if (meta != null) {
            if (_browseIds[i].isEmpty && meta.browseId.isNotEmpty) {
              _browseIds[i] = meta.browseId;
            }
            if (meta.artworkUrl.isNotEmpty) {
              setState(() {
                if (_artworkUrls[i].isEmpty) _artworkUrls[i] = meta.artworkUrl;
                if (_subtitles[i].isEmpty &&
                    meta.subtitle.isNotEmpty &&
                    meta.subtitle != 'Artist') {
                  _subtitles[i] = meta.subtitle;
                }
              });
              // Pre-warm full channel & portrait in background so tapping opens instantly.
              unawaited(
                ytm
                    .prefetchArtistChannel(
                      browseId: meta.browseId,
                      artistName: name,
                      fallbackArtwork: meta.artworkUrl,
                      onArtworkResolved: (artUrl) => unawaited(
                        TrackArtwork.prewarmUrlsSilent(
                          [artUrl],
                          targetPixels: const [192],
                        ),
                      ),
                    )
                    .catchError((_) => null),
              );
              return;
            }
          }
          final channel = await ytm.prefetchArtistChannel(
            browseId: _browseIds[i],
            artistName: name,
          );
          if (!mounted || channel == null) return;
          setState(() {
            if (_browseIds[i].isEmpty) _browseIds[i] = channel.browseId;
            if (_artworkUrls[i].isEmpty && channel.artworkUrl.isNotEmpty) {
              _artworkUrls[i] = channel.artworkUrl;
            }
            if (_subtitles[i].isEmpty && channel.subscribersText.isNotEmpty) {
              _subtitles[i] = '${channel.subscribersText} subscribers';
            }
          });
        } catch (_) {}
      }),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Material(
      key: const Key('artist_credits_picker_sheet'),
      color: context.modalSheetColor,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
      clipBehavior: Clip.antiAlias,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 10, 18, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'ARTISTS ON THIS TRACK',
                style: SkiftTheme.mono(
                  color: tokens.accent,
                  size: 10.5,
                  weight: FontWeight.w800,
                  letterSpacing: 0.9,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                context.musicTitle(widget.track.title),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: context.text.titleMedium?.copyWith(
                  color: tokens.ink,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 12),
              Material(
                type: MaterialType.transparency,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (var i = 0; i < widget.artists.length; i++)
                      ListTile(
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                        leading: _artworkUrls[i].isNotEmpty
                            ? Container(
                                key: Key('artist_picker_avatar_$i'),
                                padding: const EdgeInsets.all(1.5),
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: tokens.border,
                                  ),
                                ),
                                child: TrackArtwork(
                                  imageUrl: _artworkUrls[i],
                                  seed: widget.artists[i].hashCode,
                                  size: 42,
                                  radius: 21,
                                ),
                              )
                            : CircleAvatar(
                                radius: 22,
                                backgroundColor: tokens.accent.withAlpha(32),
                                child: Text(
                                  widget.artists[i]
                                      .substring(0, 1)
                                      .toUpperCase(),
                                  style: TextStyle(
                                    color: tokens.accent,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                        title: Text(
                          context.musicArtist(widget.artists[i]),
                          style: context.text.titleSmall?.copyWith(
                            color: tokens.ink,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        subtitle: Text(
                          _subtitles[i].isNotEmpty
                              ? '${i == 0 ? 'Primary artist' : 'Featured artist'} · ${_subtitles[i]}'
                              : (i == 0 ? 'Primary artist' : 'Featured artist'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: context.text.bodySmall?.copyWith(
                            color: tokens.inkMuted,
                          ),
                        ),
                        trailing: Icon(
                          Icons.chevron_right_rounded,
                          color: tokens.inkMuted,
                        ),
                        onTap: () {
                          HapticFeedback.selectionClick();
                          final picked = (
                            index: i,
                            browseId: _browseIds[i],
                            artworkUrl: _artworkUrls[i],
                            subtitle: _subtitles[i],
                          );
                          Navigator.of(context).pop(picked);
                        },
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

class _ArtistHeaderActionsSheet extends StatelessWidget {
  const _ArtistHeaderActionsSheet({
    required this.artistName,
    required this.artworkUrl,
    required this.subsLabel,
    required this.songCount,
    required this.shelvesCount,
    required this.isFollowed,
    required this.isDownloading,
    required this.onToggleFollow,
    required this.onAddToQueue,
    required this.onDownloadTop,
    required this.onShare,
    required this.onOpenBio,
  });

  final String artistName;
  final String artworkUrl;
  final String subsLabel;
  final int songCount;
  final int shelvesCount;
  final bool isFollowed;
  final bool isDownloading;
  final VoidCallback onToggleFollow;
  final VoidCallback onAddToQueue;
  final VoidCallback onDownloadTop;
  final VoidCallback onShare;
  final VoidCallback onOpenBio;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primaryInk = isDark ? Colors.white : const Color(0xFF0E1015);
    final mutedInk = isDark
        ? Colors.white.withAlpha(156)
        : const Color(0xFF5A6070);

    return SkiftFloatingMoreModal(
      key: const Key('artist_actions_sheet'),
      maxWidth: 296,
      header: Row(
        children: [
          TrackArtwork(
            imageUrl: artworkUrl,
            seed: artistName.hashCode,
            size: 42,
            radius: 21,
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  context.musicArtist(artistName),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.titleSmall?.copyWith(
                    color: primaryInk,
                    fontWeight: FontWeight.w700,
                    fontSize: 14,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subsLabel.isNotEmpty
                      ? '$subsLabel · $songCount tracks'
                      : '$songCount tracks · $shelvesCount sections',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.bodySmall?.copyWith(
                    color: mutedInk,
                    fontSize: 11.8,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      children: [
        SkiftFloatingMoreItem(
          icon: isFollowed ? Icons.star_rounded : Icons.star_border_rounded,
          classicSvg: isFollowed
              ? ClassicSettingsIcons.starFilled
              : ClassicSettingsIcons.star,
          iconColor: isFollowed ? tokens.accent : null,
          label: isFollowed ? 'Starred artist' : 'Star artist',
          subtitle: isFollowed
              ? 'Remove $artistName from starred artists'
              : 'Save $artistName to your starred artists',
          onTap: onToggleFollow,
        ),
        SkiftFloatingMoreItem(
          icon: Icons.queue_music_rounded,
          classicSvg: ClassicSettingsIcons.addToQueueList,
          label: 'Add top tracks to queue',
          subtitle: 'Append top songs to the end of Up Next',
          onTap: onAddToQueue,
        ),
        SkiftFloatingMoreItem(
          icon: Icons.download_for_offline_rounded,
          classicSvg: ClassicSettingsIcons.downloadCircle,
          leadingWidget: isDownloading
              ? SizedBox(
                  width: 19,
                  height: 19,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.2,
                    color: tokens.accent,
                  ),
                )
              : null,
          label: 'Download top 5 songs',
          subtitle: isDownloading
              ? 'Downloading offline copies...'
              : 'Save top hits for offline listening',
          onTap: onDownloadTop,
        ),
        SkiftFloatingMoreItem(
          icon: Icons.ios_share_rounded,
          classicSvg: ClassicSettingsIcons.shareUpload,
          label: 'Share artist',
          subtitle: 'Copy channel link & details',
          onTap: onShare,
        ),
        SkiftFloatingMoreItem(
          icon: Icons.info_outline_rounded,
          classicSvg: ClassicSettingsIcons.infoCircle,
          label: 'Artist bio & stats',
          subtitle: 'Subscribers, biography & discography totals',
          onTap: onOpenBio,
        ),
      ],
    );
  }
}

class _ArtistCatalogSearchSheet extends StatefulWidget {
  const _ArtistCatalogSearchSheet({
    required this.artistName,
    required this.artworkUrl,
    required this.initialSongs,
    required this.more,
    required this.shelves,
    required this.atmosphere,
    required this.onPlayTrack,
    required this.onOpenRelease,
    required this.onTrackMore,
  });

  final String artistName;
  final String artworkUrl;
  final List<MediaTrack> initialSongs;
  final Widget? more;
  final List<YtmArtistShelf> shelves;
  final CoverAtmosphere atmosphere;
  final void Function(MediaTrack track, List<MediaTrack> queue) onPlayTrack;
  final void Function({
    required String title,
    required String subtitle,
    required String browseId,
    required String artworkUrl,
    required String badgeLabel,
    String fallbackArtist,
    String fallbackAlbum,
  }) onOpenRelease;
  final void Function(MediaTrack track, List<MediaTrack> queue) onTrackMore;

  @override
  State<_ArtistCatalogSearchSheet> createState() =>
      _ArtistCatalogSearchSheetState();
}

class _ArtistKeyboardBottomSpacer extends StatelessWidget {
  const _ArtistKeyboardBottomSpacer();

  @override
  Widget build(BuildContext context) {
    final inset = MediaQuery.viewInsetsOf(context).bottom;
    return SizedBox(height: 24.0 + inset);
  }
}

class _ArtistCatalogSearchSheetState extends State<_ArtistCatalogSearchSheet> {
  final TextEditingController _queryCtrl = TextEditingController();
  final FocusNode _focusNode = FocusNode();
  final ValueNotifier<String> _queryNotifier = ValueNotifier<String>('');
  final ValueNotifier<int> _shownNotifier = ValueNotifier<int>(40);

  Animation<double>? _modalRouteAnim;
  bool _didRequestInitialFocus = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _scheduleInitialFocusIfNeeded();
  }

  void _scheduleInitialFocusIfNeeded() {
    if (_didRequestInitialFocus) return;
    final route = ModalRoute.of(context);
    final anim = route?.animation;
    if (anim == null || anim.status == AnimationStatus.completed) {
      _detachRouteAnimationListener();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _requestInitialFocus();
      });
      return;
    }
    if (_modalRouteAnim == anim) return;
    _detachRouteAnimationListener();
    _modalRouteAnim = anim;
    anim.addStatusListener(_onRouteAnimationStatus);
  }

  void _onRouteAnimationStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed) {
      _detachRouteAnimationListener();
      _requestInitialFocus();
    } else if (status == AnimationStatus.reverse ||
        status == AnimationStatus.dismissed) {
      _detachRouteAnimationListener();
    }
  }

  void _detachRouteAnimationListener() {
    _modalRouteAnim?.removeStatusListener(_onRouteAnimationStatus);
    _modalRouteAnim = null;
  }

  void _requestInitialFocus() {
    if (!mounted || _didRequestInitialFocus) return;
    final route = ModalRoute.of(context);
    if (route != null && !route.isCurrent) return;
    final anim = route?.animation;
    if (anim != null &&
        (anim.status == AnimationStatus.forward ||
            anim.status == AnimationStatus.dismissed)) {
      _scheduleInitialFocusIfNeeded();
      return;
    }
    _didRequestInitialFocus = true;
    _focusNode.requestFocus();
  }

  @override
  void dispose() {
    _detachRouteAnimationListener();
    _queryNotifier.dispose();
    _shownNotifier.dispose();
    _focusNode.dispose();
    _queryCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      initialChildSize: 0.86,
      minChildSize: 0.55,
      maxChildSize: 0.96,
      expand: false,
      builder: (context, scrollCtrl) {
        return Material(
          key: const Key('artist_catalog_search_sheet'),
          color: SkiftPalette.graphite,
          borderRadius: _artistSheetRadius,
          clipBehavior: Clip.antiAlias,
          child: SafeArea(
            top: false,
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 12, 18, 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Search ${context.musicArtist(widget.artistName)}',
                        style: context.text.titleMedium?.copyWith(
                          color: Colors.white,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Container(
                        decoration: _liquidGlassDecoration(
                          radius: 16,
                          tint: widget.atmosphere.glowColor,
                        ),
                        child: TextField(
                          key: const Key('artist_catalog_search_input'),
                          controller: _queryCtrl,
                          focusNode: _focusNode,
                          autofocus: false,
                          style: const TextStyle(color: Colors.white),
                          cursorColor: Colors.white,
                          decoration: InputDecoration(
                            hintText: 'Songs, albums, singles, videos...',
                            hintStyle: TextStyle(
                              color: Colors.white.withAlpha(140),
                            ),
                            prefixIcon: Icon(
                              Icons.search_rounded,
                              color: Colors.white.withAlpha(190),
                            ),
                            suffixIcon: ValueListenableBuilder<TextEditingValue>(
                              valueListenable: _queryCtrl,
                              builder: (_, val, __) {
                                if (val.text.isEmpty) {
                                  return const SizedBox.shrink();
                                }
                                return IconButton(
                                  onPressed: () {
                                    _queryCtrl.clear();
                                    _queryNotifier.value = '';
                                    _focusNode.requestFocus();
                                  },
                                  icon: Icon(
                                    Icons.close_rounded,
                                    color: Colors.white.withAlpha(190),
                                  ),
                                );
                              },
                            ),
                            border: InputBorder.none,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 12,
                            ),
                          ),
                          onChanged: (v) => _queryNotifier.value = v,
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: ValueListenableBuilder<String>(
                    valueListenable: _queryNotifier,
                    builder: (context, rawQuery, _) {
                      return ValueListenableBuilder<int>(
                        valueListenable: _shownNotifier,
                        builder: (context, shown, _) {
                          final q = rawQuery.trim().toLowerCase();
                          final filteredSongs = q.isEmpty
                              ? widget.initialSongs
                              : widget.initialSongs.where((s) {
                                  return s.title.toLowerCase().contains(q) ||
                                      s.album.toLowerCase().contains(q) ||
                                      s.artist.toLowerCase().contains(q);
                                }).toList(growable: false);

                          final releases =
                              <({YtmAlbumResult album, String badge})>[];
                          final videos = <MediaTrack>[];
                          for (final shelf in widget.shelves) {
                            if (shelf.kind == YtmArtistShelfKind.albums ||
                                shelf.kind == YtmArtistShelfKind.singles) {
                              final badge =
                                  shelf.kind == YtmArtistShelfKind.singles
                                      ? 'Single'
                                      : 'Album';
                              for (final alb in shelf.albums) {
                                if (q.isEmpty ||
                                    alb.title.toLowerCase().contains(q) ||
                                    alb.year.toLowerCase().contains(q)) {
                                  releases.add((album: alb, badge: badge));
                                }
                              }
                            } else if (shelf.kind == YtmArtistShelfKind.videos) {
                              for (final vid in shelf.videos) {
                                if (q.isEmpty ||
                                    vid.title.toLowerCase().contains(q)) {
                                  videos.add(vid);
                                }
                              }
                            }
                          }

                          if (filteredSongs.isEmpty &&
                              releases.isEmpty &&
                              videos.isEmpty &&
                              widget.more == null) {
                            return Center(
                              child: Text(
                                'No matches for "$rawQuery".',
                                style: context.text.bodyMedium?.copyWith(
                                  color: Colors.white.withAlpha(160),
                                ),
                              ),
                            );
                          }

                          final visibleSongCount =
                              math.min(filteredSongs.length, shown);
                          final visibleReleaseCount =
                              math.min(releases.length, 20);
                          final visibleVideoCount = math.min(videos.length, 15);

                          return CustomScrollView(
                            controller: scrollCtrl,
                            keyboardDismissBehavior:
                                ScrollViewKeyboardDismissBehavior.onDrag,
                            slivers: [
                              SliverPadding(
                                padding:
                                    const EdgeInsets.fromLTRB(16, 4, 16, 0),
                                sliver: SliverMainAxisGroup(
                                  slivers: [
                                    if (filteredSongs.isNotEmpty) ...[
                                      SliverToBoxAdapter(
                                        child: Padding(
                                          padding: const EdgeInsets.fromLTRB(
                                            4,
                                            6,
                                            4,
                                            6,
                                          ),
                                          child: Text(
                                            'SONGS',
                                            style: SkiftTheme.mono(
                                              color:
                                                  Colors.white.withAlpha(165),
                                              size: 10.5,
                                              weight: FontWeight.w700,
                                              letterSpacing: 0.9,
                                            ),
                                          ),
                                        ),
                                      ),
                                      SliverList(
                                        delegate: SliverChildBuilderDelegate(
                                          (context, idx) {
                                            final song = filteredSongs[idx];
                                            return ListTile(
                                              contentPadding:
                                                  const EdgeInsets.symmetric(
                                                horizontal: 6,
                                              ),
                                              leading: TrackArtwork(
                                                imageUrl: song.effectiveArtwork,
                                                localPath: song.localCoverPath,
                                                seed: song.title.hashCode,
                                                size: 44,
                                                radius: 8,
                                                fallbackVideoId:
                                                    song.videoId ?? '',
                                              ),
                                              title: Text(
                                                context.musicTitle(song.title),
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(
                                                  color: Colors.white,
                                                  fontWeight: FontWeight.w700,
                                                ),
                                              ),
                                              subtitle: Text(
                                                song.album.isNotEmpty
                                                    ? '${context.musicArtist(song.artist)} · ${song.album}'
                                                    : context.musicArtist(song.artist),
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: TextStyle(
                                                  color: Colors.white
                                                      .withAlpha(155),
                                                  fontSize: 12,
                                                ),
                                              ),
                                              trailing: IconButton(
                                                icon: Icon(
                                                  Icons.more_vert_rounded,
                                                  color: Colors.white
                                                      .withAlpha(170),
                                                ),
                                                onPressed: () =>
                                                    widget.onTrackMore(
                                                  song,
                                                  filteredSongs,
                                                ),
                                              ),
                                              onTap: () {
                                                Navigator.of(context).pop();
                                                widget.onPlayTrack(
                                                  song,
                                                  filteredSongs,
                                                );
                                              },
                                            );
                                          },
                                          childCount: visibleSongCount,
                                        ),
                                      ),
                                    ],
                                    if (filteredSongs.length > shown)
                                      SliverToBoxAdapter(
                                        child: TextButton(
                                          onPressed: () =>
                                              _shownNotifier.value = shown + 40,
                                          child: const Text('Show more songs'),
                                        ),
                                      )
                                    else if (widget.more != null)
                                      SliverToBoxAdapter(child: widget.more!),
                                    if (releases.isNotEmpty) ...[
                                      SliverToBoxAdapter(
                                        child: Padding(
                                          padding: const EdgeInsets.fromLTRB(
                                            4,
                                            14,
                                            4,
                                            6,
                                          ),
                                          child: Text(
                                            'RELEASES',
                                            style: SkiftTheme.mono(
                                              color:
                                                  Colors.white.withAlpha(165),
                                              size: 10.5,
                                              weight: FontWeight.w700,
                                              letterSpacing: 0.9,
                                            ),
                                          ),
                                        ),
                                      ),
                                      SliverList(
                                        delegate: SliverChildBuilderDelegate(
                                          (context, idx) {
                                            final entry = releases[idx];
                                            return ListTile(
                                              contentPadding:
                                                  const EdgeInsets.symmetric(
                                                horizontal: 6,
                                              ),
                                              leading: TrackArtwork(
                                                imageUrl:
                                                    entry.album.artworkUrl,
                                                seed:
                                                    entry.album.title.hashCode,
                                                size: 44,
                                                radius: 8,
                                              ),
                                              title: Text(
                                                entry.album.title,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(
                                                  color: Colors.white,
                                                  fontWeight: FontWeight.w700,
                                                ),
                                              ),
                                              subtitle: Text(
                                                entry.album.year.isNotEmpty
                                                    ? '${entry.badge} · ${entry.album.year}'
                                                    : entry.badge,
                                                maxLines: 1,
                                                style: TextStyle(
                                                  color: Colors.white
                                                      .withAlpha(155),
                                                  fontSize: 12,
                                                ),
                                              ),
                                              trailing: Icon(
                                                Icons.chevron_right_rounded,
                                                color:
                                                    Colors.white.withAlpha(150),
                                              ),
                                              onTap: () {
                                                Navigator.of(context).pop();
                                                widget.onOpenRelease(
                                                  title: entry.album.title,
                                                  subtitle: entry
                                                          .album.year.isNotEmpty
                                                      ? '${widget.artistName} · ${entry.album.year}'
                                                      : widget.artistName,
                                                  browseId:
                                                      entry.album.browseId,
                                                  artworkUrl:
                                                      entry.album.artworkUrl,
                                                  badgeLabel: entry.badge,
                                                  fallbackArtist:
                                                      widget.artistName,
                                                  fallbackAlbum:
                                                      entry.album.title,
                                                );
                                              },
                                            );
                                          },
                                          childCount: visibleReleaseCount,
                                        ),
                                      ),
                                    ],
                                    if (videos.isNotEmpty) ...[
                                      SliverToBoxAdapter(
                                        child: Padding(
                                          padding: const EdgeInsets.fromLTRB(
                                            4,
                                            14,
                                            4,
                                            6,
                                          ),
                                          child: Text(
                                            'VIDEOS',
                                            style: SkiftTheme.mono(
                                              color:
                                                  Colors.white.withAlpha(165),
                                              size: 10.5,
                                              weight: FontWeight.w700,
                                              letterSpacing: 0.9,
                                            ),
                                          ),
                                        ),
                                      ),
                                      SliverList(
                                        delegate: SliverChildBuilderDelegate(
                                          (context, idx) {
                                            final vid = videos[idx];
                                            return ListTile(
                                              contentPadding:
                                                  const EdgeInsets.symmetric(
                                                horizontal: 6,
                                              ),
                                              leading: TrackArtwork(
                                                imageUrl: vid.effectiveArtwork,
                                                localPath: vid.localCoverPath,
                                                seed: vid.title.hashCode,
                                                size: 44,
                                                radius: 8,
                                                fallbackVideoId:
                                                    vid.videoId ?? '',
                                              ),
                                              title: Text(
                                                context.musicTitle(vid.title),
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(
                                                  color: Colors.white,
                                                  fontWeight: FontWeight.w700,
                                                ),
                                              ),
                                              subtitle: Text(
                                                'Video · ${context.musicArtist(vid.artist)}',
                                                maxLines: 1,
                                                style: TextStyle(
                                                  color: Colors.white
                                                      .withAlpha(155),
                                                  fontSize: 12,
                                                ),
                                              ),
                                              onTap: () {
                                                Navigator.of(context).pop();
                                                widget.onPlayTrack(vid, videos);
                                              },
                                            );
                                          },
                                          childCount: visibleVideoCount,
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                              const SliverToBoxAdapter(
                                child: _ArtistKeyboardBottomSpacer(),
                              ),
                            ],
                          );
                        },
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _ArtistInfoBioSheet extends StatelessWidget {
  const _ArtistInfoBioSheet({
    required this.name,
    required this.artworkUrl,
    required this.subsLabel,
    required this.description,
    required this.songCount,
    required this.shelves,
  });

  final String name;
  final String artworkUrl;
  final String subsLabel;
  final String description;
  final int songCount;
  final List<YtmArtistShelf> shelves;

  @override
  Widget build(BuildContext context) {
    final releaseCount = shelves
        .where(
          (s) =>
              s.kind == YtmArtistShelfKind.albums ||
              s.kind == YtmArtistShelfKind.singles,
        )
        .fold<int>(0, (sum, s) => sum + s.albums.length);

    return Material(
      color: SkiftPalette.graphite,
      borderRadius: _artistSheetRadius,
      clipBehavior: Clip.antiAlias,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    TrackArtwork(
                      imageUrl: artworkUrl,
                      seed: name.hashCode,
                      size: 64,
                      radius: 32,
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'ARTIST PROFILE',
                            style: SkiftTheme.mono(
                              color: Colors.white.withAlpha(175),
                              size: 10,
                              weight: FontWeight.w700,
                              letterSpacing: 0.9,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            name,
                            style: context.text.titleLarge?.copyWith(
                              color: Colors.white,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          if (subsLabel.isNotEmpty)
                            Text(
                              subsLabel,
                              style: context.text.bodySmall?.copyWith(
                                color: Colors.white.withAlpha(175),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    _ArtistStatPill(label: 'TRACKS', value: '$songCount'),
                    const SizedBox(width: 10),
                    _ArtistStatPill(label: 'RELEASES', value: '$releaseCount'),
                    const SizedBox(width: 10),
                    _ArtistStatPill(
                      label: 'SECTIONS',
                      value: '${shelves.length}',
                    ),
                  ],
                ),
                if (description.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  Text(
                    description,
                    style: context.text.bodyMedium?.copyWith(
                      color: Colors.white.withAlpha(210),
                      height: 1.5,
                    ),
                  ),
                ] else ...[
                  const SizedBox(height: 16),
                  Text(
                    'No biography is available for this artist yet.',
                    style: context.text.bodySmall?.copyWith(
                      color: Colors.white.withAlpha(160),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ArtistStatPill extends StatelessWidget {
  const _ArtistStatPill({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
        decoration: BoxDecoration(
          color: Colors.white.withAlpha(18),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: Colors.white.withAlpha(30)),
        ),
        child: Column(
          children: [
            Text(
              value,
              style: context.text.titleMedium?.copyWith(
                color: Colors.white,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              style: SkiftTheme.mono(
                color: Colors.white.withAlpha(165),
                size: 9.5,
                weight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ArtistDefaultTrackActionSheet extends ConsumerWidget {
  const _ArtistDefaultTrackActionSheet({
    required this.track,
    required this.queue,
  });

  final MediaTrack track;
  final List<MediaTrack> queue;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.tokens;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primaryInk = isDark ? Colors.white : const Color(0xFF0E1015);
    final mutedInk = isDark
        ? Colors.white.withAlpha(156)
        : const Color(0xFF5A6070);
    final emeraldTint =
        isDark ? const Color(0xFF4ADE80) : const Color(0xFF0F9D58);
    final ctrl = ref.read(audioControllerProvider.notifier);
    final isFav = ref.watch(
      favoriteTrackIdsProvider.select((ids) => ids.contains(track.id)),
    );
    final canDownload = MusicDownloadController.canDownloadTrack(track);
    final downloadState = ref.watch(musicDownloadProvider);
    final downloadRecord = canDownload ? downloadState.recordFor(track) : null;
    final downloadTask = canDownload ? downloadState.activeTaskFor(track) : null;
    final isDownloading = downloadTask?.isInFlight == true;
    final isDownloaded = downloadRecord != null;

    return SkiftFloatingMoreModal(
      key: Key('artist_track_more_modal_${track.id}'),
      maxWidth: 292,
      header: Row(
        children: [
          TrackArtwork(
            imageUrl: track.effectiveArtwork,
            localPath: track.localCoverPath,
            seed: track.accentSeed,
            size: 42,
            radius: 10,
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  context.musicTitle(track.title),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.titleSmall?.copyWith(
                    color: primaryInk,
                    fontWeight: FontWeight.w700,
                    fontSize: 14,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  context.musicArtist(track.artist),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.bodySmall?.copyWith(
                    color: mutedInk,
                    fontSize: 11.8,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      children: [
        SkiftFloatingMoreItem(
          icon: Icons.play_arrow_rounded,
          classicSvg: ClassicSettingsIcons.playTriangle,
          iconColor: tokens.accent,
          label: 'Play now',
          onTap: () {
            Navigator.of(context).pop();
            unawaited(ctrl.playTrack(track, queue: queue));
          },
        ),
        if (!track.isLive)
          SkiftFloatingMoreItem(
            icon: Icons.playlist_play_rounded,
            classicSvg: ClassicSettingsIcons.playNextList,
            label: 'Play next',
            onTap: () {
              ctrl.playNext(track);
              Navigator.of(context).pop();
              showTrackActionFeedback(
                context,
                'Playing "${context.musicTitle(track.title)}" next.',
              );
            },
          ),
        SkiftFloatingMoreItem(
          icon: Icons.queue_music_rounded,
          classicSvg: ClassicSettingsIcons.addToQueueList,
          label: 'Add to queue',
          onTap: () {
            ctrl.addToQueue(track);
            Navigator.of(context).pop();
            showTrackActionFeedback(
              context,
              'Added "${context.musicTitle(track.title)}" to queue.',
            );
          },
        ),
        SkiftFloatingMoreItem(
          icon: isFav ? Icons.favorite_rounded : Icons.favorite_border_rounded,
          classicSvg: ClassicSettingsIcons.heart,
          iconColor: isFav ? tokens.accent : null,
          label: isFav ? 'Remove from favorites' : 'Add to favorites',
          onTap: () {
            final next = Set<String>.from(
              ref.read(favoriteTrackIdsProvider),
            );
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
        if (canDownload)
          SkiftFloatingMoreItem(
            key: const Key('track_option_download'),
            icon: isDownloaded
                ? Icons.download_done_rounded
                : Icons.download_for_offline_rounded,
            classicSvg: isDownloaded
                ? ClassicSettingsIcons.checkCircle
                : ClassicSettingsIcons.downloadCircle,
            iconColor: isDownloaded ? emeraldTint : null,
            leadingWidget: isDownloading
                ? AnimatedDownloadingIcon(
                    progress: downloadTask?.progress,
                    color: tokens.accent,
                    size: 22,
                    strokeWidth: 2.2,
                  )
                : null,
            label: isDownloading
                ? 'Cancel download'
                : isDownloaded
                    ? 'Remove download'
                    : 'Download',
            onTap: () {
              final dlCtrl = ref.read(musicDownloadProvider.notifier);
              Navigator.of(context).pop();
              if (isDownloading && downloadTask != null) {
                dlCtrl.cancelDownload(downloadTask.trackId);
                return;
              }
              if (isDownloaded) {
                unawaited(
                  dlCtrl.deleteDownload(track).then((removed) {
                    if (removed && context.mounted) {
                      showTrackActionFeedback(
                        context,
                        'Removed "${context.musicTitle(track.title)}" from downloads.',
                      );
                    }
                  }),
                );
                return;
              }
              unawaited(promptDownloadWithQualityPicker(context, ref, track));
            },
          ),
        SkiftFloatingMoreItem(
          trailing: trackCopyLinkButton(context, ref, track),
          key: const Key('track_option_share'),
          icon: Icons.ios_share_rounded,
          classicSvg: ClassicSettingsIcons.shareUpload,
          label: 'Share track',
          onTap: () async {
            final share = ref.read(musicShareServiceProvider);
            Navigator.of(context).pop();
            final res = await share.shareTrack(track);
            if (context.mounted) {
              showTrackActionFeedback(
                context,
                res.feedbackMessage,
                isError: !res.isSuccess,
              );
            }
          },
        ),
      ],
    );
  }
}

class _ArtistExpandedShelfSheet extends ConsumerStatefulWidget {
  const _ArtistExpandedShelfSheet({
    required this.shelf,
    required this.artistName,
    required this.onOpenRelease,
    required this.onOpenArtist,
    this.onTrackMore,
  });

  final YtmArtistShelf shelf;
  final String artistName;
  final void Function({
    required String title,
    required String subtitle,
    required String browseId,
    required String artworkUrl,
    required String badgeLabel,
    String fallbackArtist,
    String fallbackAlbum,
  }) onOpenRelease;
  final void Function(YtmArtistResult) onOpenArtist;
  final void Function(MediaTrack track, List<MediaTrack> queue)? onTrackMore;

  @override
  ConsumerState<_ArtistExpandedShelfSheet> createState() =>
      _ArtistExpandedShelfSheetState();
}

class _ArtistExpandedShelfSheetState
    extends ConsumerState<_ArtistExpandedShelfSheet> {
  bool _loading = true;
  late YtmArtistShelf _expanded;

  @override
  void initState() {
    super.initState();
    _expanded = widget.shelf;
    unawaited(_loadMore());
  }

  Future<void> _loadMore() async {
    try {
      final ytm = ref.read(directYtMusicClientProvider);
      final fetched = await ytm.fetchArtistShelfItems(
        widget.shelf.moreBrowseId,
        title: widget.shelf.title,
        kind: widget.shelf.kind,
        params: widget.shelf.moreParams,
        fallbackArtist: widget.artistName,
      );
      if (!mounted) return;
      setState(() {
        if (fetched != null && !fetched.isEmpty) {
          _expanded = fetched;
        }
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final activeTrack = ref.watch(
      audioControllerProvider.select((s) => s.currentTrack),
    );

    return DraggableScrollableSheet(
      initialChildSize: 0.86,
      minChildSize: 0.5,
      maxChildSize: 0.96,
      expand: false,
      builder: (context, scrollController) {
        return Material(
          color: SkiftPalette.graphite,
          borderRadius: _artistSheetRadius,
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 14, 18, 10),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            widget.artistName.toUpperCase(),
                            style: SkiftTheme.mono(
                              color: tokens.accent,
                              size: 10,
                              weight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            _expanded.title,
                            style: context.text.titleLarge?.copyWith(
                              color: Colors.white,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: SkiftSkeletonHandoff(
                  isLoading: _loading,
                  skeleton: const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 18),
                    child: TrackListSkeleton(itemCount: 6),
                  ),
                  child: _loading
                      ? const SizedBox.shrink()
                      : _buildBody(scrollController, activeTrack, tokens),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildBody(
    ScrollController scrollController,
    MediaTrack? activeTrack,
    SkiftThemeTokens tokens,
  ) {
    if (_expanded.kind == YtmArtistShelfKind.videos) {
      return ListView.builder(
        controller: scrollController,
        itemCount: _expanded.videos.length,
        itemBuilder: (ctx, idx) {
          final track = _expanded.videos[idx];
          return _ArtistSongRow(
            track: track,
            index: idx,
            isCurrent: activeTrack?.id == track.id,
            accent: tokens.accent,
            onTap: () {
              JiggFeedback.playTap(ref);
              ref
                  .read(audioControllerProvider.notifier)
                  .playTrack(track, queue: _expanded.videos);
            },
            onMore: widget.onTrackMore == null
                ? null
                : () {
                    JiggFeedback.playTap(ref);
                    widget.onTrackMore!(track, _expanded.videos);
                  },
          );
        },
      );
    }

    if (_expanded.kind == YtmArtistShelfKind.albums ||
        _expanded.kind == YtmArtistShelfKind.singles) {
      return GridView.builder(
        controller: scrollController,
        padding: const EdgeInsets.fromLTRB(18, 6, 18, 28),
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 2,
          crossAxisSpacing: 14,
          mainAxisSpacing: 16,
          childAspectRatio: 0.78,
        ),
        itemCount: _expanded.albums.length,
        itemBuilder: (ctx, idx) {
          final alb = _expanded.albums[idx];
          return GestureDetector(
            onTap: () => widget.onOpenRelease(
              title: alb.title,
              subtitle: alb.formattedSubtitle,
              browseId: alb.browseId,
              artworkUrl: alb.artworkUrl,
              badgeLabel: alb.typeLabel.toUpperCase(),
              fallbackArtist: widget.artistName,
              fallbackAlbum: alb.title,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: LayoutBuilder(
                    builder: (c, box) => TrackArtwork(
                      imageUrl: alb.artworkUrl,
                      seed: alb.title.hashCode,
                      size: box.maxWidth,
                      radius: 14,
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  alb.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.bodyMedium?.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                    fontSize: 12.8,
                  ),
                ),
                Text(
                  [
                    if (alb.year.isNotEmpty) alb.year,
                    if (alb.typeLabel.isNotEmpty) alb.typeLabel,
                  ].join(' · '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.bodySmall?.copyWith(
                    color: Colors.white.withAlpha(170),
                    fontSize: 11.2,
                  ),
                ),
              ],
            ),
          );
        },
      );
    }

    if (_expanded.kind == YtmArtistShelfKind.playlists) {
      return GridView.builder(
        controller: scrollController,
        padding: const EdgeInsets.fromLTRB(18, 6, 18, 28),
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 2,
          crossAxisSpacing: 14,
          mainAxisSpacing: 16,
          childAspectRatio: 0.78,
        ),
        itemCount: _expanded.playlists.length,
        itemBuilder: (ctx, idx) {
          final pl = _expanded.playlists[idx];
          return GestureDetector(
            onTap: () => widget.onOpenRelease(
              title: pl.title,
              subtitle: pl.formattedSubtitle,
              browseId: pl.browseId,
              artworkUrl: pl.artworkUrl,
              badgeLabel: 'PLAYLIST',
              fallbackArtist: pl.author,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: LayoutBuilder(
                    builder: (c, box) => TrackArtwork(
                      imageUrl: pl.artworkUrl,
                      seed: pl.title.hashCode,
                      size: box.maxWidth,
                      radius: 14,
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  pl.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.bodyMedium?.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                    fontSize: 12.8,
                  ),
                ),
                Text(
                  pl.formattedSubtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.bodySmall?.copyWith(
                    color: Colors.white.withAlpha(170),
                    fontSize: 11.2,
                  ),
                ),
              ],
            ),
          );
        },
      );
    }

    return Material(
      type: MaterialType.transparency,
      child: ListView.builder(
        controller: scrollController,
        itemCount: _expanded.artists.length,
        itemBuilder: (ctx, idx) {
          final a = _expanded.artists[idx];
          return ListTile(
            leading: TrackArtwork(
              imageUrl: a.artworkUrl,
              seed: a.name.hashCode,
              size: 46,
              radius: 23,
            ),
            title: Text(context.musicArtist(a.name), style: const TextStyle(color: Colors.white)),
            subtitle: Text(
              a.subtitle,
              style: TextStyle(color: Colors.white.withAlpha(170)),
            ),
            onTap: () => widget.onOpenArtist(a),
          );
        },
      ),
    );
  }
}

class _ArtistReleaseTracksSheet extends ConsumerStatefulWidget {
  const _ArtistReleaseTracksSheet({
    required this.title,
    required this.subtitle,
    required this.browseId,
    required this.artworkUrl,
    required this.badgeLabel,
    required this.atmosphere,
    this.fallbackArtist = '',
    this.fallbackAlbum = '',
    this.onTrackMore,
  });

  final String title;
  final String subtitle;
  final String browseId;
  final String artworkUrl;
  final String badgeLabel;
  final CoverAtmosphere atmosphere;
  final String fallbackArtist;
  final String fallbackAlbum;
  final void Function(MediaTrack track, List<MediaTrack> queue)? onTrackMore;

  @override
  ConsumerState<_ArtistReleaseTracksSheet> createState() =>
      _ArtistReleaseTracksSheetState();
}

class _ArtistReleaseTracksSheetState
    extends ConsumerState<_ArtistReleaseTracksSheet> {
  bool _loading = true;
  List<MediaTrack> _tracks = const [];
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
          .saveRemotePlaylist(widget.title, _tracks);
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
    unawaited(_load());
  }

  Future<void> _load() async {
    try {
      final ytm = ref.read(directYtMusicClientProvider);
      final list = await ytm.fetchBrowseTracks(
        widget.browseId,
        fallbackQuery: '${widget.title} ${widget.fallbackArtist}'.trim(),
        fallbackArtwork: widget.artworkUrl,
        fallbackArtist: widget.fallbackArtist,
        fallbackAlbum: widget.fallbackAlbum,
        limit: 1000,
      );
      if (!mounted) return;
      setState(() {
        _tracks = list;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final playback = ref.watch(
      audioControllerProvider.select(
        (s) => (track: s.currentTrack, isPlaying: s.isPlaying),
      ),
    );
    final activeTrack = playback.track;
    final downloadState = ref.watch(musicDownloadProvider);

    return DraggableScrollableSheet(
      initialChildSize: 0.86,
      minChildSize: 0.45,
      maxChildSize: 0.96,
      expand: false,
      builder: (context, scrollController) {
        return Material(
          color: SkiftPalette.graphite,
          borderRadius: _artistSheetRadius,
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 16, 18, 12),
                child: Row(
                  children: [
                    TrackArtwork(
                      imageUrl: widget.artworkUrl,
                      seed: widget.title.hashCode,
                      size: 72,
                      radius: 14,
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            widget.badgeLabel,
                            style: SkiftTheme.mono(
                              color: tokens.accent,
                              size: 10,
                              weight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            widget.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: context.text.titleLarge?.copyWith(
                              color: Colors.white,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          if (widget.subtitle.isNotEmpty) ...[
                            const SizedBox(height: 2),
                            Text(
                              widget.subtitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: context.text.bodySmall?.copyWith(
                                color: Colors.white.withAlpha(175),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              if (_tracks.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 0, 18, 12),
                  child: Row(
                    children: [
                      Expanded(
                        child: GestureDetector(
                          onTap: () {
                            JiggFeedback.playTap(ref);
                            ref
                                .read(audioControllerProvider.notifier)
                                .playTrack(_tracks.first, queue: _tracks);
                          },
                          child: Container(
                            height: 44,
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                TyfsIcon(
                                  TyfsIconGlyph.play,
                                  size: 15,
                                  color: widget.atmosphere.darkBottom,
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  'Play all (${_tracks.length})',
                                  style: context.text.titleSmall?.copyWith(
                                    color: widget.atmosphere.darkBottom,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      _GlassCircleIconButton(
                        size: 44,
                        tooltip: 'Shuffle release',
                        onTap: () {
                          JiggFeedback.playTap(ref);
                          final shuffled = List<MediaTrack>.from(_tracks)
                            ..shuffle(math.Random());
                          ref
                              .read(audioControllerProvider.notifier)
                              .playTrack(shuffled.first, queue: shuffled);
                        },
                        child: const Icon(
                          Icons.shuffle_rounded,
                          size: 18,
                          color: Colors.white,
                        ),
                      ),
                    ],
                  ),
                ),
              if (_tracks.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 0, 18, 12),
                  child: SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      key: const Key('ytm_artist_save_playlist_button'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: _savedPlaylist != null
                            ? tokens.accent
                            : Colors.white,
                        side: BorderSide(
                          color: _savedPlaylist != null
                              ? tokens.accent.withAlpha(160)
                              : Colors.white.withAlpha(48),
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
                child: SkiftSkeletonHandoff(
                  isLoading: _loading,
                  skeleton: const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 18),
                    child: TrackListSkeleton(itemCount: 6),
                  ),
                  child: _loading
                      ? const SizedBox.shrink()
                      : ListView.builder(
                          controller: scrollController,
                          itemCount: _tracks.length,
                          itemBuilder: (ctx, idx) {
                            final track = _tracks[idx];
                            final isCurrent = activeTrack?.id == track.id;
                            return _ArtistSongRow(
                              track: track,
                              index: idx,
                              isCurrent: isCurrent,
                              isPlaying: isCurrent && playback.isPlaying,
                              isDownloaded:
                                  downloadState.recordFor(track) != null,
                              accent: tokens.accent,
                              onTap: () {
                                JiggFeedback.playTap(ref);
                                ref
                                    .read(audioControllerProvider.notifier)
                                    .playTrack(track, queue: _tracks);
                              },
                              onMore: widget.onTrackMore == null
                                  ? null
                                  : () {
                                    JiggFeedback.playTap(ref);
                                    widget.onTrackMore!(track, _tracks);
                                  },
                            );
                          },
                        ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
