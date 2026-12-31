import '../../shared/widgets/classic_heading.dart';
import '../../shared/widgets/classic_backdrop.dart';
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/local/local_playlists_controller.dart';
import '../../core/models/music_style.dart';
import '../../core/models/audio_fx_state.dart' show StreamQuality;
import '../../core/models/home_feed.dart';
import '../../core/models/media_track.dart';
import '../../core/models/ytm_search_models.dart';
import '../../core/providers/skift_providers.dart';
import '../deck/widgets/sound_lab_minimal_widgets.dart';
import '../discovery/discovery_sheet.dart';
import '../../core/theme/skift_scroll_behavior.dart';
import '../../core/theme/skift_theme.dart';
import '../../shared/widgets/genre_character_kit.dart';
import '../../shared/widgets/skift_skeleton.dart';
import '../../shared/widgets/library_interactions.dart';
import '../../shared/widgets/marquee_text.dart';
import '../../shared/widgets/track_artwork.dart';
import '../../shared/widgets/track_download_share_actions.dart';
import '../../shared/widgets/tyfs_icons.dart';
import '../player/now_playing_sheet.dart';
import '../profile/profile_menu_sheet.dart';
import '../shell/widgets/apple_x_dock.dart';
import 'song_catalog.dart';
import 'song_search.dart';
import 'widgets/apple_x_search_view.dart';
import 'widgets/ytm_artist_channel_sheet.dart';

part 'widgets/song_results.dart';

enum _SearchStage { idle, typing, submitted }

/// Search device files, downloads, saved lyrics and both streaming services.
class YtmSearchScreen extends ConsumerStatefulWidget {
  const YtmSearchScreen({
    super.key,
    this.initialQuery = '',
    this.initialSource = SongSource.all,
    this.returnOnPlay = false,
    this.autoFocus = true,
    this.routeAnimation,
    this.appleXTabFocus,
    this.onExitSearchTab,
  });

  final String initialQuery;
  final SongSource initialSource;
  final bool returnOnPlay;
  final bool autoFocus;
  final Animation<double>? routeAnimation;
  final FocusNode? appleXTabFocus;
  final VoidCallback? onExitSearchTab;

  static Future<void> open(
    BuildContext context, {
    String initialQuery = '',
    SongSource initialSource = SongSource.all,
    bool returnOnPlay = false,
    bool autoFocus = true,
  }) {
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    final libraryRoute = LibraryInteractions.route(
      context,
      (_, animation, __) => YtmSearchScreen(
        initialQuery: initialQuery,
        initialSource: initialSource,
        returnOnPlay: returnOnPlay,
        autoFocus: autoFocus,
        routeAnimation: animation,
      ),
    );
    if (libraryRoute != null) {
      return Navigator.of(context).push<void>(libraryRoute);
    }
    return Navigator.of(context).push<void>(
      PageRouteBuilder<void>(
        transitionDuration: disableAnimations
            ? Duration.zero
            : const Duration(milliseconds: 150),
        reverseTransitionDuration: disableAnimations
            ? Duration.zero
            : const Duration(milliseconds: 120),
        pageBuilder: (_, animation, __) => YtmSearchScreen(
          initialQuery: initialQuery,
          initialSource: initialSource,
          returnOnPlay: returnOnPlay,
          autoFocus: autoFocus,
          routeAnimation: animation,
        ),
        transitionsBuilder: (_, animation, __, child) {
          if (disableAnimations) return child;
          return FadeTransition(
            opacity: CurvedAnimation(
              parent: animation,
              curve: Curves.easeOutCubic,
            ),
            child: child,
          );
        },
      ),
    );
  }

  @override
  ConsumerState<YtmSearchScreen> createState() => _YtmSearchScreenState();
}

class _YtmSearchScreenState extends ConsumerState<YtmSearchScreen> {
  final TextEditingController _controller = TextEditingController();
  late final FocusNode _focusNode = widget.appleXTabFocus ?? FocusNode();
  final ValueNotifier<String> _queryNotifier = ValueNotifier<String>('');
  final ScrollController _appleXScrollCtrl = ScrollController();
  bool _appleXRecentExpanded = false;
  bool _appleXEditing = false;

  Animation<double>? _routeAnimation;
  bool _didRequestInitialFocus = false;

  Timer? _debounce;
  int _suggestSeq = 0;
  int _searchSeq = 0;

  _SearchStage _stage = _SearchStage.idle;
  String _submittedQuery = '';
  YtmSearchCategory _category = YtmSearchCategory.songs;

  // Instant typing state
  bool _loadingSuggestions = false;
  YtmInstantSuggestions _suggestions = const YtmInstantSuggestions.empty();

  // Submitted full-search state (cached + paginated per category for the active query)
  bool _loadingResults = false;
  String? _searchError;
  late SongSource _source = widget.initialSource;
  final _sourceAnchor = GlobalKey();
  final Map<SongSource, RemoteSongs> _pages = {};
  final Map<YtmSearchCategory, List<MediaTrack>> _trackResults = {};
  List<YtmArtistResult>? _artistResults;
  List<YtmAlbumResult>? _albumResults;
  List<YtmPlaylistResult>? _playlistResults;
  final Map<YtmSearchCategory, String?> _continuationTokens = {};
  final Map<YtmSearchCategory, bool> _loadingMore = {};
  final Map<YtmSearchCategory, Set<String>> _seenKeys = {};
  final Map<YtmSearchCategory, int> _paginationEpochs = {};

  static const List<String> _starterQueries = [
    'The Weeknd',
    'SZA',
    'Bruno Mars',
    'Billie Eilish',
    'Laufey',
    'Kendrick Lamar',
    'Arctic Monkeys',
    'Frank Ocean',
  ];

  @override
  void initState() {
    super.initState();
    _focusNode.addListener(_onSearchFocus);
    if (_source.streaming && ref.read(appSettingsProvider).offlineMode) {
      _source = SongSource.all;
    }
    if (_source != SongSource.all) _revealSource();
    final initial = widget.initialQuery.trim();
    if (initial.isNotEmpty) {
      _controller.text = initial;
      _queryNotifier.value = initial;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _submitSearch(initial);
      });
    }
  }

  void _revealSource() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final tab = _sourceAnchor.currentContext;
      if (mounted && tab != null) Scrollable.ensureVisible(tab, alignment: .5);
    });
  }

  void _onSearchFocus() {
    if (mounted &&
        _focusNode.hasFocus &&
        !_appleXEditing &&
        context.tokens.isAppleX) {
      setState(() => _appleXEditing = true);
    }
  }

  void _leaveAppleXSearch() {
    _focusNode.unfocus();
    _controller.clear();
    _onQueryChanged('');
    setState(() {
      _appleXEditing = false;
      _source = SongSource.all;
    });
    _revealSource();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _scheduleInitialFocusIfNeeded();
  }

  void _scheduleInitialFocusIfNeeded() {
    if (!widget.autoFocus ||
        _didRequestInitialFocus ||
        widget.initialQuery.trim().isNotEmpty) {
      return;
    }
    final route = ModalRoute.of(context);
    final anim = widget.routeAnimation ?? route?.animation;
    if (anim == null || anim.status == AnimationStatus.completed) {
      _detachRouteAnimationListener();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _requestInitialFocus();
      });
      return;
    }
    if (_routeAnimation == anim) return;
    _detachRouteAnimationListener();
    _routeAnimation = anim;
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
    _routeAnimation?.removeStatusListener(_onRouteAnimationStatus);
    _routeAnimation = null;
  }

  void _requestInitialFocus() {
    if (!mounted ||
        !widget.autoFocus ||
        _didRequestInitialFocus ||
        widget.initialQuery.trim().isNotEmpty) {
      return;
    }
    final route = ModalRoute.of(context);
    if (route != null && !route.isCurrent) return;
    final anim = widget.routeAnimation ?? route?.animation;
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
    _debounce?.cancel();
    _queryNotifier.dispose();
    _appleXScrollCtrl.dispose();
    _controller.dispose();
    _focusNode.removeListener(_onSearchFocus);
    if (widget.appleXTabFocus == null) _focusNode.dispose();
    super.dispose();
  }

  void _onQueryChanged(String value) {
    final trimmed = value.trim();
    if (_stage == _SearchStage.idle &&
        trimmed.isNotEmpty &&
        _source != SongSource.all &&
        context.tokens.isAppleX) {
      _revealSource();
    }
    _debounce?.cancel();
    _queryNotifier.value = value;
    _suggestions = const YtmInstantSuggestions.empty();
    if (_stage == _SearchStage.submitted) _resetResults();

    if (ref.read(appSettingsProvider).offlineMode || _localOnly) {
      _suggestSeq++;
      final nextStage =
          trimmed.isEmpty ? _SearchStage.idle : _SearchStage.typing;
      _submittedQuery = trimmed;
      if (_stage != nextStage ||
          _loadingSuggestions ||
          _loadingResults ||
          _searchError != null ||
          !_suggestions.isEmpty) {
        setState(() {
          _stage = nextStage;
          _loadingSuggestions = false;
          _loadingResults = false;
          _searchError = null;
          _suggestions = const YtmInstantSuggestions.empty();
        });
      }
      return;
    }

    if (trimmed.isEmpty) {
      _suggestSeq++;
      if (_stage != _SearchStage.idle ||
          _loadingSuggestions ||
          !_suggestions.isEmpty) {
        setState(() {
          _stage = _SearchStage.idle;
          _loadingSuggestions = false;
          _suggestions = const YtmInstantSuggestions.empty();
        });
      }
      return;
    }

    if (_stage != _SearchStage.typing || !_loadingSuggestions) {
      setState(() {
        _stage = _SearchStage.typing;
        _loadingSuggestions = true;
      });
    }

    final seq = ++_suggestSeq;
    _debounce = Timer(const Duration(milliseconds: 140), () {
      _fetchInstantSuggestions(trimmed, seq);
    });
  }

  bool get _suggestSoundCloud =>
      _source == SongSource.soundCloud ||
      (_source == SongSource.all &&
          ref.read(appSettingsProvider).preferredSoundSource ==
              PreferredSoundSource.soundCloud);

  Future<void> _fetchInstantSuggestions(String query, int seq) async {
    if (!mounted || seq != _suggestSeq) return;
    if (ref.read(appSettingsProvider).offlineMode) {
      if (!mounted) return;
      setState(() {
        _loadingSuggestions = false;
        _suggestions = const YtmInstantSuggestions.empty();
      });
      return;
    }
    if (context.tokens.isAppleX && _source == SongSource.all) {
      await _fetchAppleXAll(query, seq);
      return;
    }
    try {
      if (_suggestSoundCloud) {
        final sc = ref.read(directSoundCloudClientProvider);
        final tracks = await sc.searchTracks(query, limit: 8);
        if (!mounted || seq != _suggestSeq) return;
        setState(() {
          _suggestions = YtmInstantSuggestions(
            query: query,
            keywords: const [],
            topSongs: tracks,
            topArtists: const [],
            topAlbums: const [],
          );
          _loadingSuggestions = false;
        });
        unawaited(
          TrackArtwork.prewarmUrlsSilent(
            tracks.map((t) => t.artworkUrl),
            targetPixels: const [192],
            maxCount: 6,
            maxConcurrency: 3,
          ),
        );
        return;
      }
      final ytm = ref.read(directYtMusicClientProvider);
      final result = await ytm.fetchSearchSuggestions(query);
      if (!mounted || seq != _suggestSeq) return;
      setState(() {
        _suggestions = result;
        _loadingSuggestions = false;
      });
      final suggestionArtUrls = <String>[
        for (final a in result.topArtists) a.artworkUrl,
        for (final s in result.topSongs) s.artworkUrl,
        for (final al in result.topAlbums) al.artworkUrl,
        for (final pl in result.topPlaylists) pl.artworkUrl,
      ];
      if (suggestionArtUrls.isNotEmpty) {
        unawaited(
          TrackArtwork.prewarmUrlsSilent(
            suggestionArtUrls,
            targetPixels: const [192],
            maxCount: 6,
            maxConcurrency: 3,
          ),
        );
      }
    } catch (_) {
      if (!mounted || seq != _suggestSeq) return;
      setState(() {
        _loadingSuggestions = false;
      });
    }
  }

  // Publish each service independently. A slow or unavailable service must
  // neither hide the other results nor replace a newer query or source.
  Future<void> _fetchAppleXAll(String query, int seq) async {
    final yt = ref.read(directYtMusicClientProvider);
    final cloud = ref.read(directSoundCloudClientProvider);
    final cloudFirst = _suggestSoundCloud;
    var youtube = const YtmInstantSuggestions.empty();
    List<MediaTrack> soundCloud = const [];
    var remaining = 2;
    Future<void> load(Future<void> Function() request) async {
      try {
        await request().timeout(const Duration(seconds: 8));
      } catch (_) {
        // The submit action and local results remain available.
      }
      if (!mounted || seq != _suggestSeq) return;
      final first = cloudFirst ? soundCloud : youtube.topSongs;
      final second = cloudFirst ? youtube.topSongs : soundCloud;
      final ids = <(TrackProvider, String)>{};
      final songs = <MediaTrack>[
        for (var i = 0; i < first.length || i < second.length; i++)
          for (final tracks in [first, second])
            if (i < tracks.length &&
                ids.add((tracks[i].provider, tracks[i].id)))
              tracks[i],
      ];
      setState(() {
        _loadingSuggestions = --remaining > 0;
        _suggestions = YtmInstantSuggestions(
          query: query,
          keywords: youtube.keywords,
          topArtists: youtube.topArtists,
          topSongs: songs,
          topAlbums: youtube.topAlbums,
          topPlaylists: youtube.topPlaylists,
        );
      });
    }

    await Future.wait([
      load(() async {
        youtube = await yt.fetchSearchSuggestions(query);
      }),
      load(() async {
        soundCloud = await cloud.searchTracks(query, limit: 8);
      }),
    ]);
  }

  void _fillQueryWithoutSubmit(String query) {
    HapticFeedback.selectionClick();
    _controller.value = TextEditingValue(
      text: query,
      selection: TextSelection.collapsed(offset: query.length),
    );
    _focusNode.requestFocus();
    _onQueryChanged(query);
  }

  void _submitSearch(String rawQuery) {
    final query = rawQuery.trim();
    if (query.isEmpty) return;
    _debounce?.cancel();
    _suggestSeq++;
    _focusNode.unfocus();
    _controller.value = TextEditingValue(
      text: query,
      selection: TextSelection.collapsed(offset: query.length),
    );
    _queryNotifier.value = query;
    final settings = ref.read(appSettingsProvider);
    if (!settings.offlineMode &&
        !_localOnly &&
        settings.miscSaveSearchHistory) {
      unawaited(ref.read(recentSearchesProvider.notifier).addQuery(query));
    }
    setState(() {
      _resetResults();
      _stage = _SearchStage.submitted;
      _submittedQuery = query;
      _loadingSuggestions = false;
    });
    _startSongSearch();
  }

  bool get _localOnly => _source != SongSource.all && !_source.streaming;

  void _resetResults() {
    _searchSeq++;
    _category = YtmSearchCategory.songs;
    _searchError = null;
    _loadingResults = false;
    _trackResults.clear();
    _artistResults = null;
    _albumResults = null;
    _playlistResults = null;
    _continuationTokens.clear();
    _loadingMore.clear();
    _seenKeys.clear();
    _paginationEpochs.clear();
    _pages.clear();
  }

  void _selectSource(SongSource source) {
    if (source == _source) return;
    HapticFeedback.selectionClick();
    setState(() {
      _source = source;
      _category = YtmSearchCategory.songs;
      _loadingResults = false;
      _searchError = null;
      _searchSeq++;
      _suggestions = const YtmInstantSuggestions.empty();
    });
    if (context.tokens.isAppleX) _revealSource();
    if (_stage == _SearchStage.submitted) {
      _startSongSearch();
    } else {
      _onQueryChanged(_controller.text);
    }
  }

  void _startSongSearch() {
    if (ref.read(appSettingsProvider).offlineMode) return;
    for (final source in [SongSource.youtube, SongSource.soundCloud]) {
      if (!_source.includes(source)) continue;
      final page = _pages.putIfAbsent(source, () => RemoteSongs(source));
      if (!page.started) unawaited(_loadSongs(page));
    }
  }

  Future<void> _loadSongs(RemoteSongs page) async {
    if (page.loading ||
        ref.read(appSettingsProvider).offlineMode ||
        !_source.includes(page.source)) {
      return;
    }
    bool current() =>
        mounted &&
        identical(_pages[page.source], page) &&
        !ref.read(appSettingsProvider).offlineMode;
    setState(() {
      page.started = true;
      page.loading = true;
      page.failed = false;
    });
    try {
      final result = await page
          .fetch(ref, _submittedQuery)
          .timeout(const Duration(seconds: 14));
      if (!mounted || !current()) return;
      if (page.hits.isEmpty && _source.includes(page.source)) {
        await TrackArtwork.prewarmUrls(
          context,
          result.items.map((t) => t.artworkUrl),
          displaySize: 52,
          maxCount: 10,
          timeout: const Duration(milliseconds: 450),
        );
      }
      if (current()) setState(() => page.append(result));
    } catch (_) {
      if (current()) setState(() => page.failed = true);
    } finally {
      if (current()) setState(() => page.loading = false);
    }
  }

  Future<void> _selectCategory(YtmSearchCategory next) async {
    if (_category == next &&
        (next == YtmSearchCategory.songs || _hasCachedCategory(next))) {
      return;
    }
    HapticFeedback.selectionClick();
    setState(() {
      _searchSeq++;
      _loadingResults = false;
      _category = next;
      _searchError = null;
    });
    if (next == YtmSearchCategory.songs) return;
    if (!_hasCachedCategory(next) && _submittedQuery.isNotEmpty) {
      await _loadCategoryResults(_submittedQuery, next);
    }
  }

  bool _hasCachedCategory(YtmSearchCategory cat) {
    return switch (cat) {
      YtmSearchCategory.songs ||
      YtmSearchCategory.videos =>
        _trackResults.containsKey(cat),
      YtmSearchCategory.artists => _artistResults != null,
      YtmSearchCategory.albums => _albumResults != null,
      YtmSearchCategory.playlists => _playlistResults != null,
    };
  }

  Future<void> _loadCategoryResults(
    String query,
    YtmSearchCategory cat,
  ) async {
    if (ref.read(appSettingsProvider).offlineMode) {
      if (!mounted) return;
      setState(() {
        _loadingResults = false;
        _searchError = null;
      });
      return;
    }
    final seq = ++_searchSeq;
    setState(() {
      _loadingResults = true;
      _searchError = null;
    });

    try {
      final ytm = ref.read(directYtMusicClientProvider);
      switch (cat) {
        case YtmSearchCategory.songs:
          return; // Independent, multi-source cursors in _loadSongs.
        case YtmSearchCategory.videos:
          final page = await ytm.searchPage(query, filter: 'videos', limit: 25);
          if (!mounted || seq != _searchSeq) return;
          await TrackArtwork.prewarmUrls(
            context,
            page.items.map((t) => t.artworkUrl),
            displaySize: 52,
            maxCount: 10,
          );
          if (!mounted || seq != _searchSeq) return;
          setState(() {
            _trackResults[YtmSearchCategory.videos] =
                List<MediaTrack>.from(page.items);
            _seenKeys[YtmSearchCategory.videos] = page.items
                .map((t) => (t.videoId ?? t.id))
                .where((k) => k.isNotEmpty)
                .toSet();
            _continuationTokens[YtmSearchCategory.videos] =
                page.continuationToken;
            _loadingMore[YtmSearchCategory.videos] = false;
            _paginationEpochs[YtmSearchCategory.videos] = seq;
            _loadingResults = false;
          });
        case YtmSearchCategory.artists:
          final page = await ytm.searchArtistsPage(query, limit: 25);
          if (!mounted || seq != _searchSeq) return;
          await TrackArtwork.prewarmUrls(
            context,
            page.items.map((a) => a.artworkUrl),
            displaySize: 54,
            maxCount: 10,
          );
          if (!mounted || seq != _searchSeq) return;
          setState(() {
            _artistResults = List<YtmArtistResult>.from(page.items);
            _seenKeys[YtmSearchCategory.artists] = page.items
                .map(
                  (a) =>
                      a.browseId.isNotEmpty ? a.browseId : a.name.toLowerCase(),
                )
                .toSet();
            _continuationTokens[YtmSearchCategory.artists] =
                page.continuationToken;
            _loadingMore[YtmSearchCategory.artists] = false;
            _paginationEpochs[YtmSearchCategory.artists] = seq;
            _loadingResults = false;
          });
        case YtmSearchCategory.albums:
          final page = await ytm.searchAlbumsPage(query, limit: 25);
          if (!mounted || seq != _searchSeq) return;
          await TrackArtwork.prewarmUrls(
            context,
            page.items.map((a) => a.artworkUrl),
            displaySize: 54,
            maxCount: 10,
          );
          if (!mounted || seq != _searchSeq) return;
          setState(() {
            _albumResults = List<YtmAlbumResult>.from(page.items);
            _seenKeys[YtmSearchCategory.albums] = page.items
                .map(
                  (a) => a.browseId.isNotEmpty
                      ? a.browseId
                      : '${a.title.toLowerCase()}|${a.artist.toLowerCase()}',
                )
                .toSet();
            _continuationTokens[YtmSearchCategory.albums] =
                page.continuationToken;
            _loadingMore[YtmSearchCategory.albums] = false;
            _paginationEpochs[YtmSearchCategory.albums] = seq;
            _loadingResults = false;
          });
        case YtmSearchCategory.playlists:
          final page = await ytm.searchPlaylistsPage(query, limit: 25);
          if (!mounted || seq != _searchSeq) return;
          await TrackArtwork.prewarmUrls(
            context,
            page.items.map((p) => p.artworkUrl),
            displaySize: 54,
            maxCount: 10,
          );
          if (!mounted || seq != _searchSeq) return;
          setState(() {
            _playlistResults = List<YtmPlaylistResult>.from(page.items);
            _seenKeys[YtmSearchCategory.playlists] = page.items
                .map(
                  (p) => p.browseId.isNotEmpty
                      ? p.browseId
                      : p.title.toLowerCase(),
                )
                .toSet();
            _continuationTokens[YtmSearchCategory.playlists] =
                page.continuationToken;
            _loadingMore[YtmSearchCategory.playlists] = false;
            _paginationEpochs[YtmSearchCategory.playlists] = seq;
            _loadingResults = false;
          });
      }
    } catch (_) {
      if (!mounted || seq != _searchSeq) return;
      setState(() {
        _loadingResults = false;
        _searchError =
            'Could not reach YouTube Music. Check your connection and retry.';
      });
    }
  }

  bool _hasMoreFor(YtmSearchCategory cat) {
    if (ref.read(appSettingsProvider).offlineMode) {
      return false;
    }
    final tok = _continuationTokens[cat];
    return tok != null && tok.isNotEmpty;
  }

  Future<void> _loadMoreForCategory(YtmSearchCategory cat) async {
    if (_loadingMore[cat] == true || !_hasMoreFor(cat)) return;
    final token = _continuationTokens[cat];
    if (token == null || token.isEmpty) return;
    final epoch = _paginationEpochs[cat];
    final activeQuery = _submittedQuery;

    setState(() {
      _loadingMore[cat] = true;
    });

    try {
      final ytm = ref.read(directYtMusicClientProvider);
      switch (cat) {
        case YtmSearchCategory.songs:
        case YtmSearchCategory.videos:
          final page = await ytm.searchPage(
            activeQuery,
            filter: cat.filterParam,
            continuationToken: token,
            limit: 30,
          );
          if (!mounted ||
              _paginationEpochs[cat] != epoch ||
              _submittedQuery != activeQuery) {
            return;
          }
          final seen = _seenKeys.putIfAbsent(cat, () => <String>{});
          final current = List<MediaTrack>.from(_trackResults[cat] ?? const []);
          var added = 0;
          for (final item in page.items) {
            final key = item.videoId ?? item.id;
            if (key.isNotEmpty && seen.add(key)) {
              current.add(item);
              added++;
            }
          }
          setState(() {
            _trackResults[cat] = current;
            _continuationTokens[cat] =
                (page.continuationToken != token && added > 0)
                    ? page.continuationToken
                    : null;
            _loadingMore[cat] = false;
          });
        case YtmSearchCategory.artists:
          final page = await ytm.searchArtistsPage(
            activeQuery,
            continuationToken: token,
            limit: 25,
          );
          if (!mounted ||
              _paginationEpochs[cat] != epoch ||
              _submittedQuery != activeQuery) {
            return;
          }
          final seen = _seenKeys.putIfAbsent(cat, () => <String>{});
          final current =
              List<YtmArtistResult>.from(_artistResults ?? const []);
          var added = 0;
          for (final item in page.items) {
            final key = item.browseId.isNotEmpty
                ? item.browseId
                : item.name.toLowerCase();
            if (seen.add(key)) {
              current.add(item);
              added++;
            }
          }
          setState(() {
            _artistResults = current;
            _continuationTokens[cat] =
                (page.continuationToken != token && added > 0)
                    ? page.continuationToken
                    : null;
            _loadingMore[cat] = false;
          });
        case YtmSearchCategory.albums:
          final page = await ytm.searchAlbumsPage(
            activeQuery,
            continuationToken: token,
            limit: 25,
          );
          if (!mounted ||
              _paginationEpochs[cat] != epoch ||
              _submittedQuery != activeQuery) {
            return;
          }
          final seen = _seenKeys.putIfAbsent(cat, () => <String>{});
          final current = List<YtmAlbumResult>.from(_albumResults ?? const []);
          var added = 0;
          for (final item in page.items) {
            final key = item.browseId.isNotEmpty
                ? item.browseId
                : '${item.title.toLowerCase()}|${item.artist.toLowerCase()}';
            if (seen.add(key)) {
              current.add(item);
              added++;
            }
          }
          setState(() {
            _albumResults = current;
            _continuationTokens[cat] =
                (page.continuationToken != token && added > 0)
                    ? page.continuationToken
                    : null;
            _loadingMore[cat] = false;
          });
        case YtmSearchCategory.playlists:
          final page = await ytm.searchPlaylistsPage(
            activeQuery,
            continuationToken: token,
            limit: 25,
          );
          if (!mounted ||
              _paginationEpochs[cat] != epoch ||
              _submittedQuery != activeQuery) {
            return;
          }
          final seen = _seenKeys.putIfAbsent(cat, () => <String>{});
          final current =
              List<YtmPlaylistResult>.from(_playlistResults ?? const []);
          var added = 0;
          for (final item in page.items) {
            final key = item.browseId.isNotEmpty
                ? item.browseId
                : item.title.toLowerCase();
            if (seen.add(key)) {
              current.add(item);
              added++;
            }
          }
          setState(() {
            _playlistResults = current;
            _continuationTokens[cat] =
                (page.continuationToken != token && added > 0)
                    ? page.continuationToken
                    : null;
            _loadingMore[cat] = false;
          });
      }
    } catch (_) {
      if (!mounted || _paginationEpochs[cat] != epoch) return;
      setState(() {
        _loadingMore[cat] = false;
      });
    }
  }

  bool _handleInfiniteScroll(
    ScrollNotification notification,
    YtmSearchCategory cat,
  ) {
    if (notification.metrics.pixels >=
        notification.metrics.maxScrollExtent - 420) {
      if (_hasMoreFor(cat) && _loadingMore[cat] != true) {
        unawaited(_loadMoreForCategory(cat));
      }
    }
    return false;
  }

  Widget _buildPaginationFooter(
    SkiftThemeTokens tokens,
    YtmSearchCategory cat,
  ) {
    final isLoading = _loadingMore[cat] == true;
    final hasMore = _hasMoreFor(cat);
    if (!isLoading && !hasMore) return const SizedBox.shrink();
    return Padding(
      key: Key('ytm_pagination_footer_${cat.filterParam}'),
      padding: const EdgeInsets.symmetric(vertical: 18),
      child: Center(
        child: isLoading
            ? Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    width: 15,
                    height: 15,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: tokens.accent,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    'Loading more results…',
                    style: context.text.bodySmall?.copyWith(
                      color: tokens.inkMuted,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              )
            : GestureDetector(
                onTap: () => unawaited(_loadMoreForCategory(cat)),
                child: Text(
                  'Load more results',
                  style: context.text.bodySmall?.copyWith(
                    color: tokens.accent,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
      ),
    );
  }

  bool _returnedToCaller = false;
  bool _inExternalSheet = false;

  void _returnToCallerIfNeeded() {
    if (!widget.returnOnPlay || _returnedToCaller || !mounted) return;
    _returnedToCaller = true;
    final searchRoute = ModalRoute.of(context);
    final nav = Navigator.of(context);
    if (searchRoute != null && searchRoute.isActive) {
      var passedSearch = false;
      nav.popUntil((route) {
        if (passedSearch || route.isFirst) return true;
        if (route == searchRoute) {
          passedSearch = true;
          return false;
        }
        return false;
      });
    } else if (nav.canPop()) {
      nav.pop();
    }
  }

  void _playTrack(MediaTrack track) {
    HapticFeedback.lightImpact();
    final audio = ref.read(audioControllerProvider.notifier);
    if (_source.streaming) {
      unawaited(audio.playStreamVersion(track));
    } else {
      // Play searched song as a single-track seed so Related Autoplay queues
      // tailored similar music next instead of playing other search matches.
      unawaited(audio.playTrack(track, queue: [track]));
    }
    _returnToCallerIfNeeded();
  }

  void _openCollectionSheet({
    required String title,
    required String subtitle,
    required String browseId,
    required String fallbackQuery,
    required String artworkUrl,
    required String badgeLabel,
    bool circularArtwork = false,
    String fallbackArtist = '',
    String fallbackAlbum = '',
  }) {
    HapticFeedback.selectionClick();
    final isArtistChannel = circularArtwork ||
        badgeLabel.toUpperCase() == 'ARTIST' ||
        browseId.trim().startsWith('UC');
    if (isArtistChannel && browseId.trim().isNotEmpty) {
      _inExternalSheet = true;
      YtmArtistChannelSheet.show(
        context,
        sourceOverride: PreferredSoundSource.ytMusic,
        browseId: browseId,
        artistName: title,
        subtitle: subtitle,
        artworkUrl: artworkUrl,
        onTrackMore: _openTrackActions,
      ).whenComplete(() {
        _inExternalSheet = false;
      });
      return;
    }
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _CollectionBrowseSheet(
        title: title,
        subtitle: subtitle,
        browseId: browseId,
        fallbackQuery: fallbackQuery,
        artworkUrl: artworkUrl,
        badgeLabel: badgeLabel,
        circularArtwork: circularArtwork,
        fallbackArtist: fallbackArtist,
        fallbackAlbum: fallbackAlbum,
        onPlayed: widget.returnOnPlay ? _returnToCallerIfNeeded : null,
      ),
    );
  }

  void _openTrackActions(MediaTrack track, List<MediaTrack> queue) {
    HapticFeedback.selectionClick();
    showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _SearchTrackActionSheet(
        track: track,
        queue: queue,
        streamVersion: _source.streaming && queue.length == 1,
        onPlayed: widget.returnOnPlay ? _returnToCallerIfNeeded : null,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final offlineMode = ref.watch(
      appSettingsProvider.select((s) => s.offlineMode),
    );
    if (widget.returnOnPlay) {
      ref.listen<int>(
        audioControllerProvider.select((s) => s.manualPlaySeq),
        (prev, next) {
          if (_inExternalSheet && prev != null && next != prev) {
            _returnToCallerIfNeeded();
          }
        },
      );
    }
    ref.listen<bool>(appSettingsProvider.select((s) => s.offlineMode),
        (_, offline) {
      _debounce?.cancel();
      _suggestSeq++;
      _resetResults();
      _loadingSuggestions = false;
      _suggestions = const YtmInstantSuggestions.empty();
      if (offline && _source.streaming) _source = SongSource.all;
      if (!offline &&
          _source == SongSource.all &&
          _controller.text.trim().isNotEmpty) {
        // Keep private, offline queries on the device until explicitly submitted.
        _stage = _SearchStage.typing;
      }
    });
    final playbackSnap = ref.watch(
      audioControllerProvider.select(
        (s) => (
          track: s.currentTrack,
          isPlaying: s.isPlaying,
          isBuffering: s.isBuffering,
          duration: s.duration,
        ),
      ),
    );
    final audioCtrl = ref.read(audioControllerProvider.notifier);
    final activeTrack = playbackSnap.track;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    if (tokens.isAppleX) {
      return _buildAppleXSearchScreen(
        context: context,
        tokens: tokens,
        offlineMode: offlineMode,
        activeTrack: activeTrack,
        isDark: isDark,
      );
    }

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: isDark
          ? SystemUiOverlayStyle.light
          : SystemUiOverlayStyle.dark.copyWith(
              statusBarColor: Colors.transparent,
              systemNavigationBarColor: SoundLabMinimalPalette.lightCanvas,
              systemNavigationBarIconBrightness: Brightness.dark,
            ),
      child: Scaffold(
        key: const Key('ytm_standalone_search_screen'),
        resizeToAvoidBottomInset: false,
        backgroundColor:
            isDark ? tokens.canvas : SoundLabMinimalPalette.lightCanvas,
        body: SafeArea(
          bottom: false,
          child: Column(
            children: [
              _SearchTopBar(
                controller: _controller,
                focusNode: _focusNode,
                offlineMode: offlineMode,
                source: _source,
                onChanged: _onQueryChanged,
                onSubmitted: (q) => _submitSearch(q),
                onClear: () {
                  HapticFeedback.selectionClick();
                  _controller.clear();
                  _onQueryChanged('');
                  _focusNode.requestFocus();
                },
                onBack: () {
                  HapticFeedback.selectionClick();
                  Navigator.of(context).pop();
                },
              ),
              if (offlineMode) _buildOfflineSearchBanner(context, tokens),
              _SourceBar(
                selectedKey: _sourceAnchor,
                source: _source,
                offline: offlineMode,
                onChanged: _selectSource,
              ),
              if (_stage == _SearchStage.typing && _loadingSuggestions)
                LinearProgressIndicator(
                  minHeight: 2,
                  backgroundColor: Colors.transparent,
                  valueColor: AlwaysStoppedAnimation<Color>(
                    isDark ? tokens.accent : SoundLabMinimalPalette.lightInk,
                  ),
                )
              else
                Divider(
                  height: 1,
                  color: isDark
                      ? tokens.border.withAlpha(110)
                      : SoundLabMinimalPalette.lightHairline,
                ),
              if (!offlineMode &&
                  _source.includes(SongSource.youtube) &&
                  _stage == _SearchStage.submitted)
                _buildCategoryBar(tokens),
              Expanded(
                child: offlineMode ||
                        _localOnly ||
                        (_stage == _SearchStage.submitted &&
                            _category == YtmSearchCategory.songs)
                    ? ValueListenableBuilder<String>(
                        valueListenable: _queryNotifier,
                        builder: (_, query, child) => _SongResults(
                          key: ValueKey((_source, query, offlineMode)),
                          query: query,
                          source: _source,
                          offline: offlineMode,
                          activeTrack: activeTrack,
                          pages: _pages,
                          onLoad: _loadSongs,
                          onCorrect: _submitSearch,
                          onMore: _openTrackActions,
                          onPlayed: widget.returnOnPlay
                              ? _returnToCallerIfNeeded
                              : null,
                        ),
                      )
                    : switch (_stage) {
                        _SearchStage.idle => _buildIdleView(context, tokens),
                        _SearchStage.typing => _buildInstantSuggestionsView(
                            context,
                            tokens,
                            activeTrack,
                          ),
                        _SearchStage.submitted => _buildSubmittedResultsView(
                            context,
                            tokens,
                            activeTrack,
                          ),
                      },
              ),
              if (activeTrack != null)
                _SearchMiniPlayerBar(
                  key: const Key('ytm_search_mini_player'),
                  track: activeTrack,
                  isPlaying: playbackSnap.isPlaying,
                  isBuffering: playbackSnap.isBuffering,
                  duration: playbackSnap.duration,
                  positionListenable: audioCtrl.positionListenable,
                  onTap: widget.returnOnPlay
                      ? _returnToCallerIfNeeded
                      : activeTrack.isLive ||
                              activeTrack.provider == TrackProvider.radio
                          ? () {}
                          : () => NowPlayingSheet.show(context),
                  onPlayPause: () {
                    HapticFeedback.lightImpact();
                    audioCtrl.togglePlayPause();
                  },
                  onNext: () {
                    HapticFeedback.selectionClick();
                    audioCtrl.skipNext();
                  },
                ),
            ],
          ),
        ).withClassicArt(context),
      ),
    );
  }

  Widget _buildAppleXSearchScreen({
    required BuildContext context,
    required SkiftThemeTokens tokens,
    required bool offlineMode,
    required MediaTrack? activeTrack,
    required bool isDark,
  }) {
    final embedded = widget.appleXTabFocus != null;
    final visible = !embedded || widget.onExitSearchTab != null;
    final pickerMode = widget.returnOnPlay && !embedded;
    final active = pickerMode ||
        _appleXEditing ||
        _stage != _SearchStage.idle ||
        _source != SongSource.all;
    final keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 0;
    final safe = MediaQuery.paddingOf(context);
    final idle = _stage == _SearchStage.idle && !offlineMode && !_localOnly;
    final browse = idle && !active;
    final showDock = !embedded && !pickerMode && !keyboardOpen;
    final dockInset =
        showDock ? safe.bottom + (activeTrack != null ? 156 : 90) : 0.0;
    return PopScope(
      canPop: pickerMode || !visible || (!active && !embedded),
      onPopInvokedWithResult: (popped, _) {
        if (popped || !visible) return;
        if (active) {
          _leaveAppleXSearch();
        } else {
          widget.onExitSearchTab?.call();
        }
      },
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: (isDark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark)
            .copyWith(
          statusBarColor: Colors.transparent,
          systemNavigationBarColor: Colors.transparent,
          systemNavigationBarIconBrightness:
              isDark ? Brightness.light : Brightness.dark,
        ),
        child: Scaffold(
          key: const Key('ytm_standalone_search_screen'),
          resizeToAvoidBottomInset: false,
          backgroundColor: isDark ? Colors.black : const Color(0xFFF7F7F9),
          body: Stack(
            fit: StackFit.expand,
            children: [
              Padding(
                padding: EdgeInsets.only(
                    top: safe.top, bottom: browse ? 0 : dockInset),
                child: AppleXSearchSection(
                  key: const Key('apple_x_search_section'),
                  controller: _controller,
                  focusNode: _focusNode,
                  offlineMode: offlineMode,
                  source: _source,
                  selectedKey: _sourceAnchor,
                  active: active,
                  onChanged: _onQueryChanged,
                  onSubmitted: _submitSearch,
                  onClear: () {
                    _controller.clear();
                    _onQueryChanged('');
                    _focusNode.requestFocus();
                  },
                  onBack: pickerMode
                      ? () {
                          HapticFeedback.selectionClick();
                          Navigator.of(context).pop();
                        }
                      : _leaveAppleXSearch,
                  onOpenMenu: () => ProfileMenuSheet.show(context),
                  onSource: _selectSource,
                  child: browse
                      ? _appleXBrowse(isDark, dockInset)
                      : idle
                          ? _appleXRecentQueries()
                          : Column(
                              children: [
                                if (offlineMode)
                                  _buildOfflineSearchBanner(context, tokens),
                                if (!offlineMode &&
                                    _source.includes(SongSource.youtube) &&
                                    _stage == _SearchStage.submitted)
                                  _buildCategoryBar(tokens),
                                Expanded(
                                  child: offlineMode ||
                                          _localOnly ||
                                          (_stage == _SearchStage.submitted &&
                                              _category ==
                                                  YtmSearchCategory.songs)
                                      ? ValueListenableBuilder<String>(
                                          valueListenable: _queryNotifier,
                                          builder: (_, query, child) =>
                                              _SongResults(
                                            key: ValueKey(
                                                (_source, query, offlineMode)),
                                            query: query,
                                            source: _source,
                                            offline: offlineMode,
                                            activeTrack: activeTrack,
                                            pages: _pages,
                                            onLoad: _loadSongs,
                                            onCorrect: _submitSearch,
                                            onMore: _openTrackActions,
                                            onPlayed: widget.returnOnPlay
                                                ? _returnToCallerIfNeeded
                                                : null,
                                          ),
                                        )
                                      : switch (_stage) {
                                          _SearchStage.idle =>
                                            const SizedBox.shrink(),
                                          _SearchStage.typing =>
                                            _buildAppleXSuggestions(
                                                activeTrack),
                                          _SearchStage.submitted =>
                                            _buildSubmittedResultsView(
                                              context,
                                              tokens,
                                              activeTrack,
                                            ),
                                        },
                                ),
                              ],
                            ),
                ),
              ),
              if (showDock)
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: RepaintBoundary(
                    child: AppleXFloatingOverlayDock(
                      searchActive: true,
                      forceDark: isDark,
                      onSearchTap: _focusNode.requestFocus,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _appleXRecentQueries() {
    final recent = ref.watch(recentSearchesProvider);
    return ListView(
      key: const Key('apple_x_search_recent_queries'),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      children: [
        if (recent.isNotEmpty) ...[
          Text('Recent Searches', style: context.text.titleMedium),
          for (final query in recent)
            _KeywordSuggestionRow(
              query: query,
              highlight: '',
              isHistory: true,
              onTap: () => _submitSearch(query),
              onFill: () => _fillQueryWithoutSubmit(query),
              onRemove: () =>
                  ref.read(recentSearchesProvider.notifier).removeQuery(query),
            ),
        ] else
          Padding(
            padding: const EdgeInsets.only(top: 24),
            child: Text(
              _source == SongSource.all
                  ? 'Search your library, YT Music and SoundCloud'
                  : 'Search ${_source.label}',
              textAlign: TextAlign.center,
              style: context.text.bodyMedium
                  ?.copyWith(color: context.tokens.inkMuted),
            ),
          ),
        const _KeyboardBottomSpacer(),
      ],
    );
  }

  Widget _appleXBrowse(bool isDark, double dockInset) {
    final recent = ref.watch(recentSearchesProvider);
    final taste = ref.watch(listeningTasteProvider).profile;
    final pulseFeed = ref.watch(pulseFeedProvider).valueOrNull;
    final localTracks = ref.watch(
      localLibraryProvider.select((s) => s.tracks),
    );
    final sampleTracks = <MediaTrack>[
      if (pulseFeed != null) ...pulseFeed.listenAgainTracks,
      if (pulseFeed != null) ...pulseFeed.soundCloudTrending,
      ...localTracks.take(40),
    ];
    final quickArtists = <String>[
      ...taste.artists.take(8),
      for (final s in _starterQueries)
        if (!taste.artists.any((a) => a.toLowerCase() == s.toLowerCase())) s,
    ].take(8).toList(growable: false);

    return CustomScrollView(
      key: const Key('ytm_idle_search_scroll'),
      controller: _appleXScrollCtrl,
      physics: SkiftScrollPhysics.vertical,
      slivers: [
        if (recent.isNotEmpty)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 8, 14, 2),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: GestureDetector(
                          key: const Key('apple_x_recent_toggle'),
                          behavior: HitTestBehavior.opaque,
                          onTap: () {
                            HapticFeedback.selectionClick();
                            setState(
                              () => _appleXRecentExpanded =
                                  !_appleXRecentExpanded,
                            );
                          },
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              vertical: 4,
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  'Recent Searches',
                                  style: TextStyle(
                                    fontFamily: 'Urbanist',
                                    fontSize: 15.5,
                                    fontWeight: FontWeight.w700,
                                    color: isDark
                                        ? Colors.white
                                        : const Color(0xFF0E1217),
                                  ),
                                ),
                                const SizedBox(width: 4),
                                AnimatedRotation(
                                  turns: _appleXRecentExpanded ? 0.5 : 0.0,
                                  duration: const Duration(
                                    milliseconds: 200,
                                  ),
                                  curve: Curves.easeOutCubic,
                                  child: Icon(
                                    Icons.keyboard_arrow_down_rounded,
                                    size: 20,
                                    color: isDark
                                        ? Colors.white.withAlpha(170)
                                        : const Color(0xFF5A6270),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      if (_appleXRecentExpanded)
                        GestureDetector(
                          key: const Key(
                            'apple_x_recent_clear_button',
                          ),
                          onTap: () {
                            HapticFeedback.selectionClick();
                            ref
                                .read(recentSearchesProvider.notifier)
                                .clearAll();
                            setState(
                              () => _appleXRecentExpanded = false,
                            );
                          },
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 4,
                            ),
                            child: Text(
                              'Clear',
                              style: TextStyle(
                                fontFamily: 'Urbanist',
                                fontSize: 13.5,
                                fontWeight: FontWeight.w600,
                                color: appleXAccent(
                                  context,
                                  forceDark: isDark,
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                  AnimatedSize(
                    duration: const Duration(milliseconds: 220),
                    curve: Curves.easeOutCubic,
                    alignment: Alignment.topCenter,
                    child: _appleXRecentExpanded
                        ? Column(
                            key: const Key(
                              'apple_x_recent_list_expanded',
                            ),
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              for (final q in recent.take(6))
                                _KeywordSuggestionRow(
                                  query: q,
                                  highlight: '',
                                  isHistory: true,
                                  onTap: () => _submitSearch(q),
                                  onFill: () => _fillQueryWithoutSubmit(q),
                                  onRemove: () => ref
                                      .read(
                                        recentSearchesProvider.notifier,
                                      )
                                      .removeQuery(q),
                                ),
                            ],
                          )
                        : const SizedBox.shrink(),
                  ),
                ],
              ),
            ),
          ),
        if (quickArtists.isNotEmpty)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.only(top: 10, bottom: 4),
              child: AppleXArtistQuickStrip(
                artists: quickArtists,
                tracks: sampleTracks,
                onSelectArtist: _submitSearch,
              ),
            ),
          ),
        ...buildAppleXBrowseCategorySlivers(
          context: context,
          onSelectQuery: _submitSearch,
        ),
        SliverToBoxAdapter(
          child: SizedBox(height: dockInset),
        ),
      ],
    );
  }

  Widget _buildOfflineSearchBanner(
    BuildContext context,
    SkiftThemeTokens tokens,
  ) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bannerBg = isDark ? tokens.surface : SoundLabMinimalPalette.lightCard;
    final bannerBorder = isDark
        ? tokens.border.withAlpha(110)
        : SoundLabMinimalPalette.lightHairline;
    final muted = isDark ? tokens.inkMuted : SoundLabMinimalPalette.lightMuted;
    return Container(
      key: const Key('ytm_search_offline_banner'),
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      decoration: BoxDecoration(
        color: bannerBg,
        border: Border(
          top: BorderSide(color: bannerBorder),
          bottom: BorderSide(color: bannerBorder),
        ),
      ),
      child: Row(
        children: [
          TyfsIcon(
            TyfsIconGlyph.wifiOff,
            size: 14,
            color: tokens.sunnyYellow,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Offline mode · Searching files and downloads',
              style: context.text.bodySmall?.copyWith(
                color: muted,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCategoryBar(SkiftThemeTokens tokens) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final activeBg = tokens.isAppleX
        ? AppleXSearchSection.accentFor(isDark)
        : isDark
            ? tokens.accent
            : const Color(0xFF34312C);
    final activeFg = tokens.isAppleX
        ? (isDark ? Colors.black : Colors.white)
        : isDark
            ? tokens.onAccent
            : const Color(0xFFF8F6F3);
    final inactiveBg = tokens.isAppleX
        ? (isDark ? const Color(0xFF1C1C1E) : const Color(0xFFE9E9ED))
        : isDark
            ? tokens.surface
            : SoundLabMinimalPalette.lightCard;
    final inactiveBorder = tokens.isAppleX
        ? Colors.transparent
        : isDark
            ? tokens.border
            : SoundLabMinimalPalette.lightHairline;
    final inactiveFg = isDark ? tokens.ink : SoundLabMinimalPalette.lightInk;
    return SizedBox(
      key: const Key('ytm_search_category_bar'),
      height: 50,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        itemCount: YtmSearchCategory.values.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final cat = YtmSearchCategory.values[index];
          final selected = _category == cat;
          return GestureDetector(
            key: Key('ytm_cat_${cat.filterParam}'),
            onTap: () => _selectCategory(cat),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              padding: const EdgeInsets.symmetric(horizontal: 16),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: selected ? activeBg : inactiveBg,
                borderRadius: BorderRadius.circular(999),
                border: Border.all(
                  color: selected ? activeBg : inactiveBorder,
                ),
              ),
              child: Text(
                cat.label,
                style: context.text.titleSmall?.copyWith(
                  color: selected ? activeFg : inactiveFg,
                  fontSize: 13,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildIdleView(BuildContext context, SkiftThemeTokens tokens) {
    final recent = ref.watch(recentSearchesProvider);
    final taste = ref.watch(listeningTasteProvider).profile;
    final reduceMotion = ref.watch(
      appSettingsProvider.select((s) => s.reduceMotion),
    );
    final hapticsEnabled = ref.watch(
      appSettingsProvider.select((s) => s.hapticsEnabled),
    );
    final showGenreShowcase = ref.watch(
      appSettingsProvider.select((s) => s.searchGenreShowcaseEnabled),
    );
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final ink = isDark ? tokens.ink : SoundLabMinimalPalette.lightInk;
    final muted = isDark ? tokens.inkMuted : SoundLabMinimalPalette.lightMuted;
    final chipBg = isDark ? tokens.surface : SoundLabMinimalPalette.lightCard;
    final chipBorder =
        isDark ? tokens.border : SoundLabMinimalPalette.lightHairline;
    final clearColor = isDark ? tokens.accent : SoundLabMinimalPalette.lightInk;

    final quickChips = <String>[
      ...taste.artists.take(4),
      for (final s in _starterQueries)
        if (!taste.artists.any((a) => a.toLowerCase() == s.toLowerCase())) s,
    ].take(8).toList();

    return CustomScrollView(
      key: const Key('ytm_idle_search_scroll'),
      scrollCacheExtent: const ScrollCacheExtent.pixels(360),
      physics: SkiftScrollPhysics.vertical,
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      slivers: [
        if (tokens.isClassic)
          const SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.fromLTRB(18, 16, 18, 4),
              child: ClassicHeading('Search'),
            ),
          ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          sliver: SliverMainAxisGroup(
            slivers: [
              if (recent.isNotEmpty) ...[
                SliverToBoxAdapter(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(
                            'RECENT SEARCHES',
                            style: SkiftTheme.mono(
                              color: muted,
                              size: 10.5,
                              weight: FontWeight.w700,
                            ),
                          ),
                          const Spacer(),
                          GestureDetector(
                            onTap: () {
                              HapticFeedback.selectionClick();
                              ref
                                  .read(recentSearchesProvider.notifier)
                                  .clearAll();
                            },
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                vertical: 4,
                                horizontal: 6,
                              ),
                              child: Text(
                                'Clear',
                                style: context.text.bodySmall?.copyWith(
                                  color: clearColor,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                    ],
                  ),
                ),
                SliverList(
                  delegate: SliverChildBuilderDelegate(
                    (context, index) {
                      final q = recent[index];
                      return _KeywordSuggestionRow(
                        query: q,
                        highlight: '',
                        isHistory: true,
                        onTap: () => _submitSearch(q),
                        onFill: () => _fillQueryWithoutSubmit(q),
                        onRemove: () => ref
                            .read(recentSearchesProvider.notifier)
                            .removeQuery(q),
                      );
                    },
                    childCount: recent.length,
                  ),
                ),
                const SliverToBoxAdapter(child: SizedBox(height: 18)),
              ],
              SliverToBoxAdapter(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (tokens.isClassic)
                      ClassicTag(taste.artists.isNotEmpty
                          ? 'QUICK PICKS FOR YOU'
                          : 'POPULAR SEARCHES')
                    else
                    Text(
                      taste.artists.isNotEmpty
                          ? 'QUICK PICKS FOR YOU'
                          : 'POPULAR SEARCHES',
                      style: SkiftTheme.mono(
                        color: muted,
                        size: 10.5,
                        weight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final chip in quickChips)
                          GestureDetector(
                            onTap: () => _submitSearch(chip),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 9,
                              ),
                              decoration: BoxDecoration(
                                color: chipBg,
                                borderRadius: BorderRadius.circular(999),
                                border: Border.all(color: chipBorder),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  TyfsIcon(
                                    TyfsIconGlyph.search,
                                    size: 13,
                                    color: muted,
                                  ),
                                  const SizedBox(width: 7),
                                  Text(
                                    chip,
                                    style: context.text.bodySmall?.copyWith(
                                      color: ink,
                                      fontWeight: FontWeight.w600,
                                      fontSize: 13,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
                    if (showGenreShowcase) const SizedBox(height: 24),
                  ],
                ),
              ),
              if (showGenreShowcase)
                ...GenreCharacterSearchShowcase.buildSlivers(
                  tokens: tokens,
                  reduceMotion: reduceMotion,
                  hapticsEnabled: hapticsEnabled,
                  onSelectQuery: _submitSearch,
                ),
            ],
          ),
        ),
        const SliverToBoxAdapter(
          child: _KeyboardBottomSpacer(
            key: Key('ytm_keyboard_bottom_spacer'),
          ),
        ),
      ],
    );
  }

  Widget _buildAppleXSuggestions(MediaTrack? activeTrack) {
    final localIndex =
        _source == SongSource.all ? ref.watch(songIndexProvider) : null;
    final history = ref.watch(recentSearchesProvider);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final ink = dark ? Colors.white : const Color(0xFF101014);
    final muted = dark ? const Color(0xFF98989F) : const Color(0xFF67676C);
    return ValueListenableBuilder<String>(
      valueListenable: _queryNotifier,
      builder: (context, value, _) {
        final query = value.trim();
        final local = localIndex?.find(query, SongSource.all, limit: 2) ??
            const <SongHit>[];
        final seen = <String>{};
        final keywords = [
          query,
          ..._suggestions.keywords,
          ...history
              .where((h) => h.toLowerCase().contains(query.toLowerCase())),
        ]
            .map((s) => s.trim())
            .where((s) => s.isNotEmpty && seen.add(s.toLowerCase()))
            .take(3);
        Widget song(MediaTrack track, SongSource source) => _SongResultTile(
              track: track,
              sourceLabel: source.label,
              isActive: activeTrack?.id == track.id &&
                  activeTrack?.provider == track.provider,
              onTap: () => _playTrack(track),
              onMore: () => _openTrackActions(track, [track]),
            );
        final songs = _suggestions.topSongs;
        Widget onlineSong(MediaTrack track) => song(
              track,
              track.provider == TrackProvider.soundcloud
                  ? SongSource.soundCloud
                  : SongSource.youtube,
            );
        return ListView(
          key: const Key('ytm_instant_suggestions_list'),
          padding: const EdgeInsets.symmetric(horizontal: 16),
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          physics: SkiftScrollPhysics.vertical,
          children: [
            for (final keyword in keywords)
              InkWell(
                key: keyword == query
                    ? const Key('ytm_search_see_all_button')
                    : null,
                onTap: () => _submitSearch(keyword),
                child: Container(
                  constraints: const BoxConstraints(minHeight: 48),
                  decoration: BoxDecoration(
                    border: Border(
                        bottom:
                            BorderSide(color: ink.withAlpha(49), width: .5)),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.search, color: ink, size: 21),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _HighlightedSuggestionText(
                          text: keyword,
                          highlight: query,
                          baseColor: muted,
                          mutedColor: ink,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            if (_loadingSuggestions && _suggestions.isEmpty && local.isEmpty)
              _AppleXSearchLoading(key: ValueKey((_source, query))),
            for (final artist in _suggestions.topArtists.take(2))
              _ArtistResultTile(
                artist: artist,
                onTap: () => _openCollectionSheet(
                  title: artist.name,
                  subtitle: artist.subtitle,
                  browseId: artist.browseId,
                  fallbackQuery: artist.name,
                  artworkUrl: artist.artworkUrl,
                  badgeLabel: 'ARTIST',
                  circularArtwork: true,
                  fallbackArtist: artist.name,
                ),
              ),
            for (final hit in local) song(hit.track, hit.source),
            if (songs.isNotEmpty) onlineSong(songs.first),
            for (final playlist in _suggestions.topPlaylists.take(2))
              _PlaylistResultTile(
                playlist: playlist,
                onTap: () => _openCollectionSheet(
                  title: playlist.title,
                  subtitle: playlist.formattedSubtitle,
                  browseId: playlist.browseId,
                  fallbackQuery: playlist.title,
                  artworkUrl: playlist.artworkUrl,
                  badgeLabel: 'PLAYLIST',
                ),
              ),
            for (final album in _suggestions.topAlbums.take(2))
              _AlbumResultTile(
                album: album,
                onTap: () => _openCollectionSheet(
                  title: album.title,
                  subtitle: album.formattedSubtitle,
                  browseId: album.browseId,
                  fallbackQuery: '${album.title} ${album.artist}'.trim(),
                  artworkUrl: album.artworkUrl,
                  badgeLabel: 'ALBUM',
                  fallbackArtist: album.artist,
                  fallbackAlbum: album.title,
                ),
              ),
            for (final track in songs.skip(1)) onlineSong(track),
            const _KeyboardBottomSpacer(key: Key('ytm_keyboard_bottom_spacer')),
          ],
        );
      },
    );
  }

  Widget _buildInstantSuggestionsView(
    BuildContext context,
    SkiftThemeTokens tokens,
    MediaTrack? activeTrack,
  ) {
    final recent = ref.watch(recentSearchesProvider);
    final localIndex =
        _source == SongSource.all ? ref.watch(songIndexProvider) : null;
    return ValueListenableBuilder<String>(
      valueListenable: _queryNotifier,
      builder: (context, rawQuery, _) {
        final typed = rawQuery.trim();
        final typedLower = typed.toLowerCase();
        final local = localIndex?.find(typed, SongSource.all, limit: 2) ??
            const <SongHit>[];
        final matchingRecent = typedLower.isEmpty
            ? const <String>[]
            : recent
                .where((r) => r.toLowerCase().contains(typedLower))
                .take(3)
                .toList(growable: false);
        final recentSet = matchingRecent.map((e) => e.toLowerCase()).toSet();
        final smartKeywords = _suggestions.keywords
            .where((kw) => !recentSet.contains(kw.toLowerCase()))
            .toList(growable: false);
        final hasTopMatches = _suggestions.topArtists.isNotEmpty ||
            _suggestions.topSongs.isNotEmpty ||
            _suggestions.topAlbums.isNotEmpty ||
            _suggestions.topPlaylists.isNotEmpty;
        final hasAny = local.isNotEmpty ||
            matchingRecent.isNotEmpty ||
            !_suggestions.isEmpty;

        return CustomScrollView(
          key: const Key('ytm_instant_suggestions_list'),
          scrollCacheExtent: const ScrollCacheExtent.pixels(420),
          physics: SkiftScrollPhysics.vertical,
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              sliver: SliverMainAxisGroup(
                slivers: [
                  for (final hit in local)
                    SliverToBoxAdapter(
                      child: _SongResultTile(
                        track: hit.track,
                        sourceLabel: hit.source.label,
                        compact: true,
                        isActive: hit.isPlaying(activeTrack),
                        onTap: () => _playTrack(hit.track),
                        onMore: () => _openTrackActions(hit.track, [hit.track]),
                      ),
                    ),
                  // 0. Instant zero-latency matching recent history
                  if (matchingRecent.isNotEmpty)
                    SliverList(
                      delegate: SliverChildBuilderDelegate(
                        (context, index) {
                          final hist = matchingRecent[index];
                          return _KeywordSuggestionRow(
                            query: hist,
                            highlight: typed,
                            isHistory: true,
                            onTap: () => _submitSearch(hist),
                            onFill: () => _fillQueryWithoutSubmit(hist),
                            onRemove: () => ref
                                .read(recentSearchesProvider.notifier)
                                .removeQuery(hist),
                          );
                        },
                        childCount: matchingRecent.length,
                      ),
                    ),

                  // 1. Smart YouTube + YTM autocomplete keyword suggestions
                  if (smartKeywords.isNotEmpty)
                    SliverList(
                      delegate: SliverChildBuilderDelegate(
                        (context, index) {
                          final kw = smartKeywords[index];
                          return _KeywordSuggestionRow(
                            query: kw,
                            highlight: typed,
                            onTap: () => _submitSearch(kw),
                            onFill: () => _fillQueryWithoutSubmit(kw),
                          );
                        },
                        childCount: smartKeywords.length,
                      ),
                    ),

                  // 2. Closest Artist + Song + Album + Playlist instant matches
                  if (hasTopMatches) ...[
                    SliverToBoxAdapter(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (_suggestions.keywords.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 10),
                              child: Divider(
                                height: 1,
                                color: Theme.of(context).brightness ==
                                        Brightness.dark
                                    ? tokens.border.withAlpha(120)
                                    : SoundLabMinimalPalette.lightHairline,
                              ),
                            ),
                          Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: Text(
                              'TOP MATCHES',
                              style: SkiftTheme.mono(
                                color: Theme.of(context).brightness ==
                                        Brightness.dark
                                    ? tokens.inkMuted
                                    : SoundLabMinimalPalette.lightMuted,
                                size: 10,
                                weight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (_suggestions.topArtists.isNotEmpty)
                      SliverList(
                        delegate: SliverChildBuilderDelegate(
                          (context, index) {
                            final artist = _suggestions.topArtists[index];
                            return _ArtistResultTile(
                              artist: artist,
                              compact: true,
                              onTap: () => _openCollectionSheet(
                                title: artist.name,
                                subtitle: artist.subtitle,
                                browseId: artist.browseId,
                                fallbackQuery: artist.name,
                                artworkUrl: artist.artworkUrl,
                                badgeLabel: 'ARTIST',
                                circularArtwork: true,
                                fallbackArtist: artist.name,
                              ),
                            );
                          },
                          childCount: _suggestions.topArtists.length,
                        ),
                      ),
                    if (_suggestions.topSongs.isNotEmpty)
                      SliverList(
                        delegate: SliverChildBuilderDelegate(
                          (context, index) {
                            final song = _suggestions.topSongs[index];
                            return _SongResultTile(
                              track: song,
                              sourceLabel: _suggestSoundCloud
                                  ? 'SoundCloud'
                                  : 'YT Music',
                              isActive: activeTrack?.id == song.id,
                              compact: true,
                              onTap: () => _playTrack(song),
                              onMore: () => _openTrackActions(song, [song]),
                            );
                          },
                          childCount: _suggestions.topSongs.length,
                        ),
                      ),
                    if (_suggestions.topAlbums.isNotEmpty)
                      SliverList(
                        delegate: SliverChildBuilderDelegate(
                          (context, index) {
                            final album = _suggestions.topAlbums[index];
                            return _AlbumResultTile(
                              album: album,
                              compact: true,
                              onTap: () => _openCollectionSheet(
                                title: album.title,
                                subtitle: album.formattedSubtitle,
                                browseId: album.browseId,
                                fallbackQuery:
                                    '${album.title} ${album.artist}'.trim(),
                                artworkUrl: album.artworkUrl,
                                badgeLabel: album.typeLabel.toUpperCase(),
                                fallbackArtist: album.artist,
                                fallbackAlbum: album.title,
                              ),
                            );
                          },
                          childCount: _suggestions.topAlbums.length,
                        ),
                      ),
                    if (_suggestions.topPlaylists.isNotEmpty)
                      SliverList(
                        delegate: SliverChildBuilderDelegate(
                          (context, index) {
                            final pl = _suggestions.topPlaylists[index];
                            return _PlaylistResultTile(
                              playlist: pl,
                              onTap: () => _openCollectionSheet(
                                title: pl.title,
                                subtitle: pl.formattedSubtitle,
                                browseId: pl.browseId,
                                fallbackQuery: pl.title,
                                artworkUrl: pl.artworkUrl,
                                badgeLabel: 'PLAYLIST',
                              ),
                            );
                          },
                          childCount: _suggestions.topPlaylists.length,
                        ),
                      ),
                  ],

                  if (!hasAny && _loadingSuggestions)
                    SliverPadding(
                      padding: const EdgeInsets.only(top: 8),
                      sliver: SliverList(
                        delegate: SliverChildBuilderDelegate(
                          (context, i) => Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: SkiftShimmer(
                              child: Row(
                                children: [
                                  const SkeletonBox(
                                    width: 44,
                                    height: 44,
                                    radius: 10,
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        SkeletonBox(
                                          width: 150 + (i % 3) * 35.0,
                                          height: 13,
                                          radius: 6,
                                        ),
                                        const SizedBox(height: 6),
                                        const SkeletonBox(
                                          width: 100,
                                          height: 10,
                                          radius: 5,
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          childCount: 5,
                        ),
                      ),
                    ),

                  // Always-available submit action row
                  if (typed.isNotEmpty)
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: InkWell(
                          key: const Key('ytm_search_see_all_button'),
                          borderRadius: BorderRadius.circular(14),
                          onTap: () => _submitSearch(typed),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 13,
                            ),
                            decoration: BoxDecoration(
                              color: Theme.of(context).brightness ==
                                      Brightness.dark
                                  ? tokens.surface
                                  : SoundLabMinimalPalette.lightCard,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: Theme.of(context).brightness ==
                                        Brightness.dark
                                    ? tokens.border
                                    : SoundLabMinimalPalette.lightHairline,
                              ),
                            ),
                            child: Row(
                              children: [
                                TyfsIcon(
                                  TyfsIconGlyph.search,
                                  size: 16,
                                  color: Theme.of(context).brightness ==
                                          Brightness.dark
                                      ? tokens.accent
                                      : SoundLabMinimalPalette.lightInk,
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Text(
                                    'See all results for "$typed"',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: context.text.titleSmall?.copyWith(
                                      color: Theme.of(context).brightness ==
                                              Brightness.dark
                                          ? tokens.accent
                                          : SoundLabMinimalPalette.lightInk,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                                TyfsIcon(
                                  TyfsIconGlyph.chevronRight,
                                  size: 16,
                                  color: Theme.of(context).brightness ==
                                          Brightness.dark
                                      ? tokens.accent
                                      : SoundLabMinimalPalette.lightInk,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SliverToBoxAdapter(
              child: _KeyboardBottomSpacer(
                key: Key('ytm_keyboard_bottom_spacer'),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildSubmittedResultsView(
    BuildContext context,
    SkiftThemeTokens tokens,
    MediaTrack? activeTrack,
  ) {
    if (_loadingResults && !_hasCachedCategory(_category)) {
      if (tokens.isAppleX) {
        return _AppleXSearchLoading(key: ValueKey(_category));
      }
      return ListView.builder(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 40),
        itemCount: 8,
        itemBuilder: (_, i) => Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: SkiftShimmer(
            child: Row(
              children: [
                SkeletonBox(
                  width: 52,
                  height: 52,
                  radius: _category == YtmSearchCategory.artists ? 26 : 10,
                  circle: _category == YtmSearchCategory.artists,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SkeletonBox(
                        width: 160 + (i % 3) * 32.0,
                        height: 14,
                        radius: 6,
                      ),
                      const SizedBox(height: 7),
                      const SkeletonBox(width: 110, height: 11, radius: 5),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    if (_searchError != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TyfsIcon(
                TyfsIconGlyph.wifiOff,
                size: 36,
                color: tokens.inkMuted,
              ),
              const SizedBox(height: 12),
              Text(
                _searchError!,
                textAlign: TextAlign.center,
                style: context.text.bodyMedium?.copyWith(
                  color: tokens.inkMuted,
                ),
              ),
              const SizedBox(height: 16),
              GestureDetector(
                onTap: () => _loadCategoryResults(_submittedQuery, _category),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                  decoration: BoxDecoration(
                    color: Theme.of(context).brightness == Brightness.dark
                        ? tokens.accent
                        : const Color(0xFF34312C),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    'Retry',
                    style: context.text.titleSmall?.copyWith(
                      color: Theme.of(context).brightness == Brightness.dark
                          ? tokens.onAccent
                          : const Color(0xFFF8F6F3),
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return switch (_category) {
      YtmSearchCategory.songs || YtmSearchCategory.videos => _buildTrackList(
          context,
          tokens,
          _trackResults[_category] ?? const [],
          activeTrack,
        ),
      YtmSearchCategory.artists => _buildArtistList(
          context,
          tokens,
          _artistResults ?? const [],
        ),
      YtmSearchCategory.albums => _buildAlbumList(
          context,
          tokens,
          _albumResults ?? const [],
        ),
      YtmSearchCategory.playlists => _buildPlaylistList(
          context,
          tokens,
          _playlistResults ?? const [],
        ),
    };
  }

  Widget _buildTrackList(
    BuildContext context,
    SkiftThemeTokens tokens,
    List<MediaTrack> items,
    MediaTrack? activeTrack,
  ) {
    final miscCfg = ref.watch(
      appSettingsProvider.select(
        (s) => (
          includeLive: s.miscIncludeLiveTracks,
          hideDuplicates: s.miscHideDuplicateTracks,
          skipShort: s.miscSkipShortTracks,
          compactRows: s.miscCompactTrackRows,
        ),
      ),
    );
    var visibleItems = items;
    if (!miscCfg.includeLive) {
      visibleItems = visibleItems
          .where(
            (t) =>
                !t.isLive &&
                !RegExp(
                  r'\b(live at|live from|live version|\(live\)|\[live\]|concert)\b',
                  caseSensitive: false,
                ).hasMatch(t.title),
          )
          .toList();
    }
    if (miscCfg.hideDuplicates) {
      final seen = <String>{};
      visibleItems = visibleItems.where((t) {
        final key =
            '${t.title.trim().toLowerCase()}|${t.artist.trim().toLowerCase()}';
        return seen.add(key);
      }).toList();
    }
    if (miscCfg.skipShort) {
      visibleItems = visibleItems
          .where((t) => t.durationSec <= 0 || t.durationSec >= 30)
          .toList();
    }
    if (visibleItems.isEmpty) {
      return _buildEmptyState(
        context,
        tokens,
        'No ${_category.label.toLowerCase()} found for "$_submittedQuery"',
      );
    }
    final showFooter =
        _hasMoreFor(_category) || _loadingMore[_category] == true;
    final footerIndex = visibleItems.length;
    final spacerIndex = footerIndex + (showFooter ? 1 : 0);
    return NotificationListener<ScrollNotification>(
      onNotification: (n) => _handleInfiniteScroll(n, _category),
      child: ListView.builder(
        key: Key('ytm_results_${_category.filterParam}'),
        scrollCacheExtent: const ScrollCacheExtent.pixels(650),
        physics: SkiftScrollPhysics.vertical,
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
        itemCount: spacerIndex + 1,
        itemBuilder: (context, index) {
          if (index == spacerIndex) {
            return const _KeyboardBottomSpacer(
              key: Key('ytm_keyboard_bottom_spacer'),
            );
          }
          final itemIdx = index;
          if (itemIdx >= visibleItems.length) {
            return _buildPaginationFooter(tokens, _category);
          }
          final track = visibleItems[itemIdx];
          return _SongResultTile(
            track: track,
            compact: miscCfg.compactRows,
            isActive: activeTrack?.id == track.id,
            onTap: () => _playTrack(track),
            onMore: () => _openTrackActions(track, [track]),
          );
        },
      ),
    );
  }

  Widget _buildArtistList(
    BuildContext context,
    SkiftThemeTokens tokens,
    List<YtmArtistResult> items,
  ) {
    if (items.isEmpty) {
      return _buildEmptyState(
        context,
        tokens,
        'No artists found for "$_submittedQuery"',
      );
    }
    final showFooter = _hasMoreFor(YtmSearchCategory.artists) ||
        _loadingMore[YtmSearchCategory.artists] == true;
    final spacerIndex = items.length + (showFooter ? 1 : 0);
    return NotificationListener<ScrollNotification>(
      onNotification: (n) =>
          _handleInfiniteScroll(n, YtmSearchCategory.artists),
      child: ListView.builder(
        key: const Key('ytm_results_artists'),
        scrollCacheExtent: const ScrollCacheExtent.pixels(650),
        physics: SkiftScrollPhysics.vertical,
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
        itemCount: spacerIndex + 1,
        itemBuilder: (context, index) {
          if (index == spacerIndex) {
            return const _KeyboardBottomSpacer(
              key: Key('ytm_keyboard_bottom_spacer'),
            );
          }
          if (index >= items.length) {
            return _buildPaginationFooter(tokens, YtmSearchCategory.artists);
          }
          final artist = items[index];
          return _ArtistResultTile(
            artist: artist,
            onTap: () => _openCollectionSheet(
              title: artist.name,
              subtitle: artist.subtitle,
              browseId: artist.browseId,
              fallbackQuery: artist.name,
              artworkUrl: artist.artworkUrl,
              badgeLabel: 'ARTIST',
              circularArtwork: true,
              fallbackArtist: artist.name,
            ),
          );
        },
      ),
    );
  }

  Widget _buildAlbumList(
    BuildContext context,
    SkiftThemeTokens tokens,
    List<YtmAlbumResult> items,
  ) {
    if (items.isEmpty) {
      return _buildEmptyState(
        context,
        tokens,
        'No albums found for "$_submittedQuery"',
      );
    }
    final showFooter = _hasMoreFor(YtmSearchCategory.albums) ||
        _loadingMore[YtmSearchCategory.albums] == true;
    final spacerIndex = items.length + (showFooter ? 1 : 0);
    return NotificationListener<ScrollNotification>(
      onNotification: (n) => _handleInfiniteScroll(n, YtmSearchCategory.albums),
      child: ListView.builder(
        key: const Key('ytm_results_albums'),
        scrollCacheExtent: const ScrollCacheExtent.pixels(650),
        physics: SkiftScrollPhysics.vertical,
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
        itemCount: spacerIndex + 1,
        itemBuilder: (context, index) {
          if (index == spacerIndex) {
            return const _KeyboardBottomSpacer(
              key: Key('ytm_keyboard_bottom_spacer'),
            );
          }
          if (index >= items.length) {
            return _buildPaginationFooter(tokens, YtmSearchCategory.albums);
          }
          final album = items[index];
          return _AlbumResultTile(
            album: album,
            onTap: () => _openCollectionSheet(
              title: album.title,
              subtitle: album.formattedSubtitle,
              browseId: album.browseId,
              fallbackQuery: '${album.title} ${album.artist}'.trim(),
              artworkUrl: album.artworkUrl,
              badgeLabel: album.typeLabel.toUpperCase(),
              fallbackArtist: album.artist,
              fallbackAlbum: album.title,
            ),
          );
        },
      ),
    );
  }

  Widget _buildPlaylistList(
    BuildContext context,
    SkiftThemeTokens tokens,
    List<YtmPlaylistResult> items,
  ) {
    if (items.isEmpty) {
      return _buildEmptyState(
        context,
        tokens,
        'No playlists found for "$_submittedQuery"',
      );
    }
    final showFooter = _hasMoreFor(YtmSearchCategory.playlists) ||
        _loadingMore[YtmSearchCategory.playlists] == true;
    final spacerIndex = items.length + (showFooter ? 1 : 0);
    return NotificationListener<ScrollNotification>(
      onNotification: (n) =>
          _handleInfiniteScroll(n, YtmSearchCategory.playlists),
      child: ListView.builder(
        key: const Key('ytm_results_playlists'),
        scrollCacheExtent: const ScrollCacheExtent.pixels(650),
        physics: SkiftScrollPhysics.vertical,
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
        itemCount: spacerIndex + 1,
        itemBuilder: (context, index) {
          if (index == spacerIndex) {
            return const _KeyboardBottomSpacer(
              key: Key('ytm_keyboard_bottom_spacer'),
            );
          }
          if (index >= items.length) {
            return _buildPaginationFooter(tokens, YtmSearchCategory.playlists);
          }
          final pl = items[index];
          return _PlaylistResultTile(
            playlist: pl,
            onTap: () => _openCollectionSheet(
              title: pl.title,
              subtitle: pl.formattedSubtitle,
              browseId: pl.browseId,
              fallbackQuery: pl.title,
              artworkUrl: pl.artworkUrl,
              badgeLabel: 'PLAYLIST',
            ),
          );
        },
      ),
    );
  }

  Widget _buildEmptyState(
    BuildContext context,
    SkiftThemeTokens tokens,
    String message,
  ) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TyfsIcon(
              TyfsIconGlyph.search,
              size: 34,
              color: tokens.inkMuted.withAlpha(160),
            ),
            const SizedBox(height: 12),
            Text(
              message,
              textAlign: TextAlign.center,
              style: context.text.bodyMedium?.copyWith(color: tokens.inkMuted),
            ),
          ],
        ),
      ),
    );
  }
}

class _KeywordSuggestionRow extends StatelessWidget {
  const _KeywordSuggestionRow({
    required this.query,
    required this.highlight,
    required this.onTap,
    required this.onFill,
    this.isHistory = false,
    this.onRemove,
  });

  final String query;
  final String highlight;
  final VoidCallback onTap;
  final VoidCallback onFill;
  final bool isHistory;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final ink = isDark ? tokens.ink : SoundLabMinimalPalette.lightInk;
    final muted = isDark ? tokens.inkMuted : SoundLabMinimalPalette.lightMuted;
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
        child: Row(
          children: [
            if (isHistory)
              Icon(
                Icons.history_rounded,
                size: 18,
                color: muted,
              )
            else
              TyfsIcon(
                TyfsIconGlyph.search,
                size: 16,
                color: muted,
              ),
            const SizedBox(width: 14),
            Expanded(
              child: _HighlightedSuggestionText(
                text: query,
                highlight: highlight,
                baseColor: ink,
                mutedColor: muted,
              ),
            ),
            if (onRemove != null)
              InkWell(
                borderRadius: BorderRadius.circular(999),
                onTap: onRemove,
                child: Padding(
                  padding: const EdgeInsets.all(6),
                  child: TyfsIcon(
                    TyfsIconGlyph.close,
                    size: 13,
                    color: muted,
                  ),
                ),
              ),
            InkWell(
              borderRadius: BorderRadius.circular(999),
              onTap: onFill,
              child: Padding(
                padding: const EdgeInsets.all(6),
                child: Transform.flip(
                  flipX: true,
                  child: TyfsIcon(
                    TyfsIconGlyph.arrowUpRight,
                    size: 15,
                    color: muted,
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

class _HighlightedSuggestionText extends StatelessWidget {
  const _HighlightedSuggestionText({
    required this.text,
    required this.highlight,
    required this.baseColor,
    required this.mutedColor,
  });

  final String text;
  final String highlight;
  final Color baseColor;
  final Color mutedColor;

  @override
  Widget build(BuildContext context) {
    final q = highlight.trim().toLowerCase();
    final lower = text.toLowerCase();

    final boldStyle = context.text.bodyMedium?.copyWith(
      color: baseColor,
      fontSize: 14.5,
      fontWeight: FontWeight.w700,
    );
    final typedStyle = boldStyle?.copyWith(
      color: mutedColor,
      fontWeight: FontWeight.w500,
    );

    if (q.isEmpty) {
      return Text(
        text,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: boldStyle,
      );
    }

    // Exact substring match (classic YouTube search bar diff highlight)
    final idx = lower.indexOf(q);
    if (idx >= 0) {
      final before = text.substring(0, idx);
      final match = text.substring(idx, idx + q.length);
      final after = text.substring(idx + q.length);
      return Text.rich(
        TextSpan(
          style: boldStyle,
          children: [
            if (before.isNotEmpty) TextSpan(text: before),
            TextSpan(text: match, style: typedStyle),
            if (after.isNotEmpty) TextSpan(text: after),
          ],
        ),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      );
    }

    // Multi-word token highlighting (e.g. "weeknd blin" -> "the weeknd blinding lights")
    final tokens = q.split(RegExp(r'\s+')).where((t) => t.length >= 2).toList();
    if (tokens.isEmpty) {
      return Text(
        text,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: boldStyle,
      );
    }
    final ranges = <({int start, int end})>[];
    for (final tok in tokens) {
      final hit = lower.indexOf(tok);
      if (hit >= 0) {
        ranges.add((start: hit, end: hit + tok.length));
      }
    }
    if (ranges.isEmpty) {
      return Text(
        text,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: boldStyle,
      );
    }
    ranges.sort((a, b) => a.start.compareTo(b.start));
    final merged = <({int start, int end})>[];
    for (final r in ranges) {
      if (merged.isEmpty || r.start > merged.last.end) {
        merged.add(r);
      } else if (r.end > merged.last.end) {
        merged[merged.length - 1] = (start: merged.last.start, end: r.end);
      }
    }

    final spans = <TextSpan>[];
    var cursor = 0;
    for (final r in merged) {
      if (r.start > cursor) {
        spans.add(TextSpan(text: text.substring(cursor, r.start)));
      }
      spans.add(
        TextSpan(text: text.substring(r.start, r.end), style: typedStyle),
      );
      cursor = r.end;
    }
    if (cursor < text.length) {
      spans.add(TextSpan(text: text.substring(cursor)));
    }

    return Text.rich(
      TextSpan(style: boldStyle, children: spans),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );
  }
}

class _SongResultTile extends StatelessWidget {
  const _SongResultTile({
    required this.track,
    required this.isActive,
    required this.onTap,
    required this.onMore,
    this.sourceLabel,
    this.onSources,
    this.offline = false,
    this.compact = false,
  });

  final MediaTrack track;
  final bool isActive;
  final VoidCallback onTap;
  final VoidCallback onMore;
  final String? sourceLabel;
  final VoidCallback? onSources;
  final bool offline;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    if (tokens.isAppleX) {
      return AppleXSearchMatch(
        title: context.musicTitle(track.title),
        subtitle: [
          'Song',
          context.musicArtist(track.artist),
          if (sourceLabel != null) sourceLabel!,
        ].join(' · '),
        artwork: offline ? '' : track.artworkUrl,
        localPath: track.localCoverPath,
        active: isActive,
        onTap: onTap,
        onMore: onMore,
        onSources: onSources,
      );
    }
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final ink = isDark ? tokens.ink : SoundLabMinimalPalette.lightInk;
    final muted = isDark ? tokens.inkMuted : SoundLabMinimalPalette.lightMuted;
    final activeColor =
        isDark ? tokens.accent : SoundLabMinimalPalette.lightStudioGreen;
    final artSize = compact ? 46.0 : 52.0;
    final subParts = <String>[
      if (sourceLabel != null) sourceLabel! else if (compact) 'Song',
      context.musicArtist(track.artist),
      if (!compact && track.album.isNotEmpty) track.album,
      if (track.durationSec > 0) track.formattedDuration,
    ];

    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: onTap,
      child: Container(
        padding: EdgeInsets.symmetric(
          horizontal: 8,
          vertical: compact ? 7 : 8,
        ),
        margin: const EdgeInsets.only(bottom: 4),
        decoration: BoxDecoration(
          color: isActive
              ? (isDark ? tokens.surfaceHigh : SoundLabMinimalPalette.lightWell)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: isActive
                ? (isDark
                    ? tokens.accent.withAlpha(110)
                    : SoundLabMinimalPalette.lightHairline)
                : Colors.transparent,
          ),
        ),
        child: Row(
          children: [
            TrackArtwork(
              imageUrl: offline ? '' : track.artworkUrl,
              localPath: track.localCoverPath,
              seed: track.accentSeed,
              size: artSize,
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
                      color: isActive ? activeColor : ink,
                      fontWeight: FontWeight.w700,
                      fontSize: compact ? 14 : 14.5,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subParts.join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.text.bodySmall?.copyWith(
                      color: muted,
                      fontSize: 12.5,
                    ),
                  ),
                ],
              ),
            ),
            if (onSources != null)
              IconButton(
                tooltip: 'Choose version',
                onPressed: onSources,
                icon: Icon(
                  Icons.layers_outlined,
                  size: 20,
                  color:
                      isDark ? tokens.accent : SoundLabMinimalPalette.lightInk,
                ),
              ),
            IconButton(
              tooltip: 'More actions',
              onPressed: onMore,
              icon: TyfsIcon(
                TyfsIconGlyph.moreVertical,
                size: 16,
                color: muted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ArtistResultTile extends StatelessWidget {
  const _ArtistResultTile({
    required this.artist,
    required this.onTap,
    this.compact = false,
  });

  final YtmArtistResult artist;
  final VoidCallback onTap;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    if (tokens.isAppleX) {
      return AppleXSearchMatch(
        title: context.musicArtist(artist.name),
        subtitle: artist.subtitle,
        artwork: artist.artworkUrl,
        artist: true,
        onTap: onTap,
      );
    }
    final artSize = compact ? 46.0 : 54.0;

    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: onTap,
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: 8,
          vertical: compact ? 7 : 9,
        ),
        child: Row(
          children: [
            TrackArtwork(
              imageUrl: artist.artworkUrl,
              seed: artist.name.hashCode,
              size: artSize,
              radius: artSize / 2,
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
                      color: tokens.ink,
                      fontWeight: FontWeight.w700,
                      fontSize: compact ? 14 : 15,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    artist.subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.text.bodySmall?.copyWith(
                      color: tokens.inkMuted,
                      fontSize: 12.5,
                    ),
                  ),
                ],
              ),
            ),
            TyfsIcon(
              TyfsIconGlyph.chevronRight,
              size: 16,
              color: tokens.inkMuted,
            ),
          ],
        ),
      ),
    );
  }
}

class _AlbumResultTile extends StatelessWidget {
  const _AlbumResultTile({
    required this.album,
    required this.onTap,
    this.compact = false,
  });

  final YtmAlbumResult album;
  final VoidCallback onTap;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    if (tokens.isAppleX) {
      return AppleXSearchMatch(
        title: album.title,
        subtitle: album.formattedSubtitle,
        artwork: album.artworkUrl,
        onTap: onTap,
      );
    }
    final artSize = compact ? 46.0 : 54.0;

    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: onTap,
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: 8,
          vertical: compact ? 7 : 9,
        ),
        child: Row(
          children: [
            TrackArtwork(
              imageUrl: album.artworkUrl,
              seed: album.title.hashCode,
              size: artSize,
              radius: 10,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    album.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.text.titleSmall?.copyWith(
                      color: tokens.ink,
                      fontWeight: FontWeight.w700,
                      fontSize: compact ? 14 : 14.5,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    album.formattedSubtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.text.bodySmall?.copyWith(
                      color: tokens.inkMuted,
                      fontSize: 12.5,
                    ),
                  ),
                ],
              ),
            ),
            TyfsIcon(
              TyfsIconGlyph.chevronRight,
              size: 16,
              color: tokens.inkMuted,
            ),
          ],
        ),
      ),
    );
  }
}

class _PlaylistResultTile extends StatelessWidget {
  const _PlaylistResultTile({
    required this.playlist,
    required this.onTap,
  });

  final YtmPlaylistResult playlist;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    if (tokens.isAppleX) {
      return AppleXSearchMatch(
        title: playlist.title,
        subtitle: playlist.author.isEmpty
            ? 'Playlist'
            : 'Playlist · ${playlist.author}',
        artwork: playlist.artworkUrl,
        onTap: onTap,
      );
    }

    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 9),
        child: Row(
          children: [
            TrackArtwork(
              imageUrl: playlist.artworkUrl,
              seed: playlist.title.hashCode,
              size: 54,
              radius: 10,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    playlist.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.text.titleSmall?.copyWith(
                      color: tokens.ink,
                      fontWeight: FontWeight.w700,
                      fontSize: 14.5,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    playlist.formattedSubtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.text.bodySmall?.copyWith(
                      color: tokens.inkMuted,
                      fontSize: 12.5,
                    ),
                  ),
                ],
              ),
            ),
            TyfsIcon(
              TyfsIconGlyph.chevronRight,
              size: 16,
              color: tokens.inkMuted,
            ),
          ],
        ),
      ),
    );
  }
}

/// Playable collection modal for tapping an Artist, Album, or Playlist inside
/// standalone Search. Loads tracks via InnerTube `browse` with automatic
/// song-search fallback so every tap leads to playable music.
class _CollectionBrowseSheet extends ConsumerStatefulWidget {
  const _CollectionBrowseSheet({
    required this.title,
    required this.subtitle,
    required this.browseId,
    required this.fallbackQuery,
    required this.artworkUrl,
    required this.badgeLabel,
    this.circularArtwork = false,
    this.fallbackArtist = '',
    this.fallbackAlbum = '',
    this.onPlayed,
  });

  final String title;
  final String subtitle;
  final String browseId;
  final String fallbackQuery;
  final String artworkUrl;
  final String badgeLabel;
  final bool circularArtwork;
  final String fallbackArtist;
  final String fallbackAlbum;
  final VoidCallback? onPlayed;

  @override
  ConsumerState<_CollectionBrowseSheet> createState() =>
      _CollectionBrowseSheetState();
}

class _CollectionBrowseSheetState
    extends ConsumerState<_CollectionBrowseSheet> {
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
    _load();
  }

  Future<void> _load() async {
    if (ref.read(appSettingsProvider).offlineMode) {
      if (!mounted) return;
      setState(() {
        _tracks = const [];
        _loading = false;
      });
      return;
    }
    try {
      final ytm = ref.read(directYtMusicClientProvider);
      final list = await ytm.fetchBrowseTracks(
        widget.browseId,
        fallbackQuery: widget.fallbackQuery,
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
      setState(() {
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final sheetBg =
        isDark ? SkiftPalette.graphite : SoundLabMinimalPalette.lightCanvas;
    final border =
        isDark ? tokens.border : SoundLabMinimalPalette.lightHairline;
    final ink = isDark ? tokens.ink : SoundLabMinimalPalette.lightInk;
    final muted = isDark ? tokens.inkMuted : SoundLabMinimalPalette.lightMuted;
    final playBg = tokens.useClassicPeach ? tokens.classicControl : isDark ? tokens.accent : const Color(0xFF34312C);
    final playFg = tokens.useClassicPeach ? tokens.onClassicControl : isDark ? tokens.onAccent : const Color(0xFFF8F6F3);
    final shuffleBg =
        isDark ? tokens.surfaceHigh : SoundLabMinimalPalette.lightCard;
    final activeTrack = ref.watch(
      audioControllerProvider.select((s) => s.currentTrack),
    );

    return DraggableScrollableSheet(
      initialChildSize: 0.82,
      minChildSize: 0.45,
      maxChildSize: 0.94,
      expand: false,
      builder: (context, scrollController) {
        return Material(
          color: sheetBg,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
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
                      size: 68,
                      radius: widget.circularArtwork ? 34 : 14,
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          tokens.isClassic ? ClassicTag(widget.badgeLabel)
                              : Text(
                            widget.badgeLabel,
                            style: SkiftTheme.mono(
                              color: isDark ? tokens.accent : muted,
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
                              color: ink,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            widget.subtitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: context.text.bodySmall?.copyWith(
                              color: muted,
                            ),
                          ),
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
                            HapticFeedback.lightImpact();
                            unawaited(
                              ref
                                  .read(audioControllerProvider.notifier)
                                  .playTrack(_tracks.first, queue: _tracks),
                            );
                            widget.onPlayed?.call();
                          },
                          child: Container(
                            height: 42,
                            decoration: BoxDecoration(
                              color: playBg,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                TyfsIcon(
                                  TyfsIconGlyph.play,
                                  size: 15,
                                  color: playFg,
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  'Play all',
                                  style: context.text.titleSmall?.copyWith(
                                    color: playFg,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: GestureDetector(
                          onTap: () {
                            HapticFeedback.lightImpact();
                            final shuffled = List<MediaTrack>.from(_tracks)
                              ..shuffle();
                            unawaited(
                              ref
                                  .read(audioControllerProvider.notifier)
                                  .playTrack(shuffled.first, queue: shuffled),
                            );
                            widget.onPlayed?.call();
                          },
                          child: Container(
                            height: 42,
                            decoration: BoxDecoration(
                              color: shuffleBg,
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(color: border),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                TyfsIcon(
                                  TyfsIconGlyph.shuffle,
                                  size: 15,
                                  color: ink,
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  'Shuffle',
                                  style: context.text.titleSmall?.copyWith(
                                    color: ink,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          ),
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
                      key: const Key('ytm_search_save_playlist_button'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor:
                            _savedPlaylist != null ? tokens.accent : ink,
                        side: BorderSide(
                          color: _savedPlaylist != null
                              ? tokens.accent.withAlpha(140)
                              : border,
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
              Divider(height: 1, color: border),
              Expanded(
                child: _loading
                    ? ListView.builder(
                        controller: scrollController,
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
                        itemCount: 6,
                        itemBuilder: (_, __) => const Padding(
                          padding: EdgeInsets.only(bottom: 12),
                          child: SkiftShimmer(
                            child: Row(
                              children: [
                                SkeletonBox(width: 48, height: 48, radius: 10),
                                SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      SkeletonBox(
                                        width: 170,
                                        height: 13,
                                        radius: 6,
                                      ),
                                      SizedBox(height: 6),
                                      SkeletonBox(
                                        width: 110,
                                        height: 10,
                                        radius: 5,
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      )
                    : _tracks.isEmpty
                        ? Center(
                            child: Text(
                              'No playable tracks available right now.',
                              style: context.text.bodyMedium?.copyWith(
                                color: tokens.inkMuted,
                              ),
                            ),
                          )
                        : ListView.builder(
                            controller: scrollController,
                            padding: const EdgeInsets.fromLTRB(12, 8, 12, 28),
                            itemCount: _tracks.length,
                            itemBuilder: (context, index) {
                              final t = _tracks[index];
                              return _SongResultTile(
                                track: t,
                                isActive: activeTrack?.id == t.id,
                                onTap: () {
                                  HapticFeedback.lightImpact();
                                  unawaited(
                                    ref
                                        .read(audioControllerProvider.notifier)
                                        .playTrack(t, queue: _tracks),
                                  );
                                  widget.onPlayed?.call();
                                },
                                onMore: () {
                                  showModalBottomSheet<void>(
                                    context: context,
                                    useSafeArea: true,
                                    backgroundColor: Colors.transparent,
                                    builder: (_) => _SearchTrackActionSheet(
                                      track: t,
                                      queue: _tracks,
                                      onPlayed: widget.onPlayed,
                                    ),
                                  );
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

class _SearchTrackActionSheet extends ConsumerWidget {
  const _SearchTrackActionSheet({
    required this.track,
    required this.queue,
    this.streamVersion = false,
    this.onPlayed,
  });

  final MediaTrack track;
  final List<MediaTrack> queue;
  final bool streamVersion;
  final VoidCallback? onPlayed;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.tokens;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final sheetBg =
        isDark ? SkiftPalette.graphite : SoundLabMinimalPalette.lightCanvas;
    final ink = isDark ? tokens.ink : SoundLabMinimalPalette.lightInk;
    final muted = isDark ? tokens.inkMuted : SoundLabMinimalPalette.lightMuted;
    final favs = ref.watch(favoriteTrackIdsProvider);
    final isFav = favs.contains(track.id);
    final offline = ref.watch(appSettingsProvider.select((s) => s.offlineMode));

    return Material(
      color: sheetBg,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
      clipBehavior: Clip.antiAlias,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(18, 12, 18, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                TrackArtwork(
                  imageUrl: offline ? '' : track.artworkUrl,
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
                          color: ink,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        context.musicArtist(track.artist),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: context.text.bodySmall?.copyWith(
                          color: muted,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: TyfsIcon(
                TyfsIconGlyph.play,
                size: 18,
                color: isDark ? tokens.accent : SoundLabMinimalPalette.lightInk,
              ),
              title: Text(
                'Play now',
                style: context.text.titleSmall?.copyWith(color: ink),
              ),
              onTap: () {
                final audio = ref.read(audioControllerProvider.notifier);
                if (streamVersion) {
                  unawaited(audio.playStreamVersion(track));
                } else {
                  unawaited(audio.playTrack(track, queue: queue));
                }
                if (onPlayed != null) {
                  onPlayed!();
                } else {
                  Navigator.of(context).pop();
                }
              },
            ),
            if (!track.isLive)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.tune_rounded),
                title: const Text('Discovery controls'),
                onTap: () => DiscoverySheet.show(context, track),
              ),
            if (!track.isLive)
              ListTile(
                key: const Key('search_track_menu_play_next'),
                contentPadding: EdgeInsets.zero,
                leading: Icon(
                  Icons.playlist_play_rounded,
                  size: 20,
                  color: tokens.ink,
                ),
                title: Text(
                  'Play next',
                  style: context.text.titleSmall?.copyWith(color: tokens.ink),
                ),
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
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading:
                  TyfsIcon(TyfsIconGlyph.queue, size: 18, color: tokens.ink),
              title: Text(
                'Add to Queue',
                style: context.text.titleSmall?.copyWith(color: tokens.ink),
              ),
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
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: TyfsIcon(
                isFav ? TyfsIconGlyph.heartFilled : TyfsIconGlyph.heart,
                size: 18,
                color: isFav ? tokens.coral : tokens.ink,
              ),
              title: Text(
                isFav ? 'Remove from Liked music' : 'Add to Liked music',
                style: context.text.titleSmall?.copyWith(color: tokens.ink),
              ),
              onTap: () {
                final next = Set<String>.from(favs);
                final nowLiked = !isFav;
                if (nowLiked) {
                  next.add(track.id);
                } else {
                  next.remove(track.id);
                }
                ref.read(favoriteTrackIdsProvider.notifier).state = next;
                ref
                    .read(listeningTasteProvider.notifier)
                    .toggleLikedTrack(track, nowLiked);
                Navigator.of(context).pop();
              },
            ),
            if (!offline && track.provider == TrackProvider.ytmusic)
              const _SearchQualityMenu(),
            TrackDownloadActionTile(track: track),
            TrackShareActionTile(track: track),
          ],
        ),
      ).withClassicArt(context),
    );
  }
}

/// Isolated bottom inset spacer so keyboard height animations rebuild ONLY
/// this tiny SizedBox instead of the entire search screen and scroll views.
class _KeyboardBottomSpacer extends StatelessWidget {
  const _KeyboardBottomSpacer({super.key});

  static const double _baseHeight = 40.0;

  @override
  Widget build(BuildContext context) {
    final inset = MediaQuery.viewInsetsOf(context).bottom;
    return SizedBox(height: _baseHeight + inset);
  }
}

/// Pauses child tickers (e.g., MarqueeText) when the soft keyboard covers the
/// bottom of the screen, isolated so only this wrapper reads `viewInsets`.
class _KeyboardTickerGate extends StatelessWidget {
  const _KeyboardTickerGate({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final covered = MediaQuery.viewInsetsOf(context).bottom > 80.0;
    return TickerMode(enabled: !covered, child: child);
  }
}

/// Isolated search header whose focus ring and clear button react directly to
/// [focusNode] and [controller] without rebuilding `_YtmSearchScreenState`.
class _SearchTopBar extends StatelessWidget {
  const _SearchTopBar({
    required this.controller,
    required this.focusNode,
    required this.offlineMode,
    required this.source,
    required this.onChanged,
    required this.onSubmitted,
    required this.onClear,
    required this.onBack,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final bool offlineMode;
  final SongSource source;
  final ValueChanged<String> onChanged;
  final ValueChanged<String> onSubmitted;
  final VoidCallback onClear;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final ink = isDark ? tokens.ink : SoundLabMinimalPalette.lightInk;
    final muted = isDark ? tokens.inkMuted : SoundLabMinimalPalette.lightMuted;
    final barBg = isDark ? tokens.surface : SoundLabMinimalPalette.lightCard;
    final barBorder =
        isDark ? tokens.border : SoundLabMinimalPalette.lightHairline;
    final focusBorder = isDark
        ? tokens.accent.withAlpha(140)
        : SoundLabMinimalPalette.lightInk.withAlpha(120);
    final row = Row(
      children: [
        const SizedBox(width: 4),
        Semantics(
          button: true,
          label: 'Back',
          child: InkWell(
            key: const Key('ytm_search_back_button'),
            borderRadius: BorderRadius.circular(999),
            onTap: onBack,
            child: Padding(
              padding: const EdgeInsets.all(15),
              child: TyfsIcon(
                TyfsIconGlyph.chevronLeft,
                size: 18,
                color: ink,
              ),
            ),
          ),
        ),
        const SizedBox(width: 2),
        Expanded(
          child: TextField(
            key: const Key('ytm_search_input'),
            controller: controller,
            focusNode: focusNode,
            autofocus: false,
            textInputAction: TextInputAction.search,
            style: context.text.bodyMedium?.copyWith(
              color: ink,
              fontSize: 15,
              fontWeight: FontWeight.w500,
            ),
            cursorColor: isDark ? tokens.accent : ink,
            decoration: InputDecoration(
              hintText: switch (source) {
                SongSource.all => offlineMode
                    ? 'Search offline music'
                    : 'Search music and library',
                SongSource.lyrics => 'Find a saved lyric',
                _ => 'Search ${source.label}',
              },
              hintStyle: context.text.bodyMedium?.copyWith(
                color: muted,
                fontSize: 14.5,
              ),
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
              filled: false,
              isDense: true,
              contentPadding: EdgeInsets.zero,
            ),
            onChanged: onChanged,
            onSubmitted: onSubmitted,
          ),
        ),
        ValueListenableBuilder<TextEditingValue>(
          valueListenable: controller,
          builder: (context, value, _) {
            if (value.text.isEmpty) {
              return const SizedBox(width: 14);
            }
            return Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Semantics(
                  button: true,
                  label: 'Clear search',
                  child: InkWell(
                    key: const Key('ytm_search_clear_button'),
                    borderRadius: BorderRadius.circular(999),
                    onTap: onClear,
                    child: Padding(
                      padding: const EdgeInsets.all(16.5),
                      child: TyfsIcon(
                        TyfsIconGlyph.close,
                        size: 15,
                        color: muted,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 4),
              ],
            );
          },
        ),
      ],
    );

    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 8, 14, 10),
      child: ListenableBuilder(
        listenable: focusNode,
        builder: (context, child) {
          return Container(
            constraints: const BoxConstraints(minHeight: 48),
            decoration: BoxDecoration(
              color: barBg,
              borderRadius: BorderRadius.circular(999),
              border: Border.all(
                color: focusNode.hasFocus ? focusBorder : barBorder,
              ),
            ),
            child: child,
          );
        },
        child: row,
      ),
    );
  }
}

class _SearchMiniPlayerBar extends StatelessWidget {
  const _SearchMiniPlayerBar({
    super.key,
    required this.track,
    required this.isPlaying,
    required this.isBuffering,
    required this.duration,
    required this.positionListenable,
    required this.onTap,
    required this.onPlayPause,
    required this.onNext,
  });

  final MediaTrack track;
  final bool isPlaying;
  final bool isBuffering;
  final Duration duration;
  final ValueListenable<Duration> positionListenable;
  final VoidCallback onTap;
  final VoidCallback onPlayPause;
  final VoidCallback onNext;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final fg = isDark ? Colors.white : SoundLabMinimalPalette.lightInk;
    final muted = isDark
        ? Colors.white.withAlpha(206)
        : SoundLabMinimalPalette.lightMuted;
    final barBg = isDark ? tokens.sheet : SoundLabMinimalPalette.lightCard;
    final barBorder = isDark
        ? tokens.border.withAlpha(120)
        : SoundLabMinimalPalette.lightHairline;
    final progressColor =
        isDark ? tokens.accent : SoundLabMinimalPalette.lightInk;

    return RepaintBoundary(
      child: GestureDetector(
        onTap: onTap,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: barBg,
            border: Border(
              top: BorderSide(
                color: barBorder,
                width: 0.75,
              ),
            ),
          ),
          child: SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (!track.isLive && track.provider != TrackProvider.radio)
                  RepaintBoundary(
                    child: ValueListenableBuilder<Duration>(
                      valueListenable: positionListenable,
                      builder: (context, pos, _) {
                        final totalMs = duration.inMilliseconds;
                        final progress = totalMs > 0
                            ? (pos.inMilliseconds / totalMs).clamp(0.0, 1.0)
                            : 0.0;
                        return LinearProgressIndicator(
                          value: progress,
                          minHeight: 2,
                          backgroundColor: Colors.transparent,
                          valueColor:
                              AlwaysStoppedAnimation<Color>(progressColor),
                        );
                      },
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 8, 10, 8),
                  child: Row(
                    children: [
                      TrackArtwork(
                        imageUrl: track.artworkUrl,
                        localPath: track.localCoverPath,
                        seed: track.accentSeed,
                        size: 40,
                        radius: 8,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            _KeyboardTickerGate(
                              child: MarqueeText(
                                context.musicTitle(track.title),
                                style: context.text.titleSmall?.copyWith(
                                  color: fg,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 13.5,
                                ),
                              ),
                            ),
                            Text(
                              context.musicArtist(track.artist),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: context.text.bodySmall?.copyWith(
                                color: muted,
                                fontSize: 11.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        style: tokens.isClassic
                            ? IconButton.styleFrom(backgroundColor: tokens.navigationFill)
                            : null,
                        onPressed: onPlayPause,
                        icon: isBuffering && !isPlaying
                            ? SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: tokens.isClassic ? tokens.navigationInk : tokens.accent,
                                ),
                              )
                            : TyfsIcon(
                                isPlaying
                                    ? TyfsIconGlyph.pause
                                    : TyfsIconGlyph.play,
                                size: 18,
                                color: tokens.isClassic ? tokens.navigationInk : fg,
                              ),
                      ),
                      IconButton(
                        onPressed: onNext,
                        icon: TyfsIcon(
                          TyfsIconGlyph.skipNext,
                          size: 18,
                          color: muted,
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
    );
  }
}
