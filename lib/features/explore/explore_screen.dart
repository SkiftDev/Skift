import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/models/music_style.dart';
import '../../shared/widgets/library_interactions.dart';

import '../../core/auth/auth_models.dart';
import '../../core/downloads/music_download_controller.dart';
import '../../core/models/media_track.dart';
import '../../core/models/radio_station.dart';
import '../../core/providers/skift_providers.dart';
import '../discovery/discovery_sheet.dart';
import '../discovery/smart_playlists_page.dart';
import '../stats/listening_journal_page.dart';
import '../../core/share/music_share_service.dart';
import '../../core/theme/skift_scroll_behavior.dart';
import '../../core/theme/skift_theme.dart';
import '../../shared/widgets/animated_playing_bars.dart';
import '../../shared/widgets/classic_settings_icons.dart';
import '../../shared/widgets/skift_floating_more_modal.dart';
import '../../shared/widgets/source_badge.dart';
import '../../core/local/local_playlists_controller.dart';
import '../../shared/widgets/track_artwork.dart';
import '../../shared/widgets/track_download_share_actions.dart';
import '../../shared/widgets/tyfs_icons.dart';
import '../deck/widgets/sound_lab_minimal_widgets.dart';
import '../player/widgets/playback_sessions_sheet.dart';
import '../search/song_catalog.dart';
import '../search/ytm_search_screen.dart';
import 'widgets/apple_x_library_view.dart';
import 'widgets/device_library_section.dart';
import 'widgets/device_library_sheets.dart';
import 'widgets/hi_res_library_tools_sheet.dart';
import 'widgets/library_icon.dart';
import 'widgets/library_motion.dart';
import 'widgets/minx_library_view.dart';
import 'widgets/library_artwork.dart';
import 'widgets/library_collection.dart';
import 'widgets/collection_hero.dart';
import 'widgets/playlist_detail_page.dart';
import 'widgets/spotify_playlists_section.dart';
import 'widgets/wifi_transfer_sheet.dart';

enum _MoodMotif {
  lateNight,
  cityPop,
  slowedReverb,
  manilaFm,
  lofiTape,
  electronic,
}

class _MoodSpec {
  const _MoodSpec({
    required this.title,
    required this.accent,
    required this.motif,
    required this.artworkAsset,
    required this.keywords,
  });

  final String title;
  final Color accent;
  final _MoodMotif motif;
  final String artworkAsset;
  final List<String> keywords;
}

class _LibraryPlaylistSpec {
  const _LibraryPlaylistSpec({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.svgAsset,
    required this.accent,
    required this.tracks,
  });

  final String id;
  final String title;
  final String subtitle;
  final String svgAsset;
  final Color accent;
  final List<MediaTrack> tracks;
}

/// Full-screen personal music Library screen:
/// - No music search bar, no promo hub cards, no top-right radio button, no microtexts
/// - SVG-icon tabs for Liked Songs, YT Music, SoundCloud, Device Files, Saved Radio, Playlists
/// - Editorial Moods & Genres visual cards that filter your personal library
class ExploreScreen extends StatelessWidget {
  const ExploreScreen({super.key});

  @override
  Widget build(BuildContext context) =>
      const LibraryInteractions(child: _LibraryBody());
}

class _LibraryBody extends ConsumerStatefulWidget {
  const _LibraryBody();

  @override
  ConsumerState<_LibraryBody> createState() => _ExploreScreenState();
}

enum _LibrarySortOrder {
  recent('Recent'),
  titleAz('A–Z'),
  artistAz('Artist');

  const _LibrarySortOrder(this.label);
  final String label;

  _LibrarySortOrder get next =>
      _LibrarySortOrder.values[(index + 1) % _LibrarySortOrder.values.length];
}

class _ExploreScreenState extends ConsumerState<_LibraryBody> {
  LibraryTab? _openedSection;
  int _handledOpenSeq = 0;
  String? _selectedMood;
  String _hubQuery = '';
  String _sectionQuery = '';
  _LibrarySortOrder _sortOrder = _LibrarySortOrder.recent;
  DeviceLibraryViewState _deviceViewState = const DeviceLibraryViewState();
  final ScrollController _scrollController = ScrollController();
  final TextEditingController _deviceFilterController = TextEditingController();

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
  void dispose() {
    _scrollController.dispose();
    _deviceFilterController.dispose();
    super.dispose();
  }

  void _openClassicSection(LibraryTab tab) {
    HapticFeedback.selectionClick();
    setState(() {
      _sectionQuery = '';
      _sortOrder = _LibrarySortOrder.recent;
      _openedSection = tab;
    });
    ref.read(libraryTabProvider.notifier).state = tab;
  }

  void _closeClassicSection() {
    if (_openedSection == null) return;
    HapticFeedback.selectionClick();
    setState(() {
      _sectionQuery = '';
      _openedSection = null;
    });
  }

  List<MediaTrack> _applyQueryAndSort(
    List<MediaTrack> tracks, {
    String query = '',
  }) {
    final q = query.trim().toLowerCase();
    final result = q.isEmpty
        ? List<MediaTrack>.from(tracks)
        : tracks
            .where(
              (t) =>
                  t.title.toLowerCase().contains(q) ||
                  t.artist.toLowerCase().contains(q) ||
                  t.album.toLowerCase().contains(q),
            )
            .toList();
    switch (_sortOrder) {
      case _LibrarySortOrder.recent:
        break;
      case _LibrarySortOrder.titleAz:
        result.sort(
          (a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()),
        );
      case _LibrarySortOrder.artistAz:
        result.sort((a, b) {
          final cmp = a.artist.toLowerCase().compareTo(b.artist.toLowerCase());
          if (cmp != 0) return cmp;
          return a.title.toLowerCase().compareTo(b.title.toLowerCase());
        });
    }
    return result;
  }

  Future<void> _showCustomPathDialog(BuildContext context) async {
    final chosen = await LibraryInteractions.dialog<String>(
      context: context,
      builder: (_) => _CustomFolderPathDialog(
        initialPath:
            !kIsWeb && Platform.isAndroid ? '/storage/emulated/0/Music' : '',
      ),
    );

    if (chosen != null && chosen.isNotEmpty) {
      await ref.read(localLibraryProvider.notifier).addFolderPath(chosen);
    }
  }

  static const _moods = <_MoodSpec>[
    _MoodSpec(
      title: 'Late Night',
      accent: Color(0xFF47319C),
      motif: _MoodMotif.lateNight,
      artworkAsset: 'assets/illustrations/mood_late_night.webp',
      keywords: [
        'night',
        'midnight',
        'dark',
        'moon',
        'dream',
        'ghost',
        'chill',
      ],
    ),
    _MoodSpec(
      title: 'Electronic',
      accent: Color(0xFFA21D60),
      motif: _MoodMotif.electronic,
      artworkAsset: 'assets/illustrations/mood_electronic.webp',
      keywords: [
        'electronic',
        'edm',
        'house',
        'synth',
        'techno',
        'remix',
        'bass',
      ],
    ),
    _MoodSpec(
      title: 'City Pop',
      accent: Color(0xFFAB4D15),
      motif: _MoodMotif.cityPop,
      artworkAsset: 'assets/illustrations/mood_city_pop.webp',
      keywords: ['city', 'pop', 'neon', 'tokyo', 'retro', 'funk', 'dance'],
    ),
    _MoodSpec(
      title: 'Slowed Reverb',
      accent: Color(0xFF145488),
      motif: _MoodMotif.slowedReverb,
      artworkAsset: 'assets/illustrations/mood_slowed_reverb.webp',
      keywords: ['slowed', 'reverb', 'acoustic', 'soft', 'sad', 'ballad'],
    ),
    _MoodSpec(
      title: 'Lo-Fi Tape',
      accent: Color(0xFF09665E),
      motif: _MoodMotif.lofiTape,
      artworkAsset: 'assets/illustrations/mood_lofi_tape.webp',
      keywords: ['lofi', 'lo-fi', 'tape', 'study', 'beats', 'chill', 'jazz'],
    ),
    _MoodSpec(
      title: 'Manila FM',
      accent: Color(0xFF9F352B),
      motif: _MoodMotif.manilaFm,
      artworkAsset: 'assets/illustrations/mood_manila_fm.webp',
      keywords: ['manila', 'fm', 'radio', 'live', 'opm', 'pinoy'],
    ),
  ];

  // Navigation, query edits and playback changes reuse the same track lists.
  // Recompute only when the underlying collections or feed change.
  static final _collections = Provider.autoDispose<
      ({
        List<MediaTrack> downloadedTracks,
        List<MediaTrack> likedSongs,
        List<MediaTrack> savedYtm,
        List<MediaTrack> savedSoundCloud,
        List<MediaTrack> deviceFiles,
        List<MediaTrack> savedRadio,
        List<MediaTrack> allLibraryTracks,
      })>((ref) {
    final offlineMode = ref.watch(
      appSettingsProvider.select((s) => s.offlineMode),
    );
    final favoriteIds = ref.watch(favoriteTrackIdsProvider);
    final taste = ref.watch(listeningTasteProvider);
    final localLib = ref.watch(localLibraryProvider);
    final downloadState = ref.watch(musicDownloadProvider);
    final downloadedTracks = downloadState.sortedRecords
        .map((r) => r.toMediaTrack())
        .toList(growable: false);
    final feed = offlineMode ? null : ref.watch(pulseFeedProvider).valueOrNull;
    final config = ref.watch(appConfigProvider);
    final radioStations = offlineMode
        ? const <RadioStation>[]
        : (ref.watch(radioStationsProvider).valueOrNull ?? const []);
    final radioVault = ref.watch(radioVaultProvider);

    final feedTracks = <MediaTrack>[
      if (feed != null) ...[
        for (final shelf in feed.ytmShelves) ...shelf.tracks,
        ...feed.soundCloudTrending,
        for (final shelf in feed.soundCloudShelves) ...shelf.tracks,
        ...feed.serverVaultTracks,
      ],
    ];
    final radioTracks = radioStations
        .map((s) => s.toMediaTrack(config.apiBaseUrl))
        .toList(growable: false);
    final vaultedRadioTracks = <MediaTrack>[
      ...radioVault.saved.map((s) => s.toMediaTrack(config.apiBaseUrl)),
      ...radioVault.custom.map((s) => s.toMediaTrack(config.apiBaseUrl)),
    ];

    final knownById = _collectAllKnownTrackMap(
      taste: taste,
      localTracks: localLib.tracks,
      downloadedTracks: downloadedTracks,
      feedTracks: feedTracks,
      radioTracks: <MediaTrack>[...vaultedRadioTracks, ...radioTracks],
    );

    final likedSongs = _resolveLikedSongs(
      favoriteIds: favoriteIds,
      taste: taste,
      knownById: knownById,
    );
    final savedYtm = _resolveSavedByProvider(
      provider: TrackProvider.ytmusic,
      likedSongs: likedSongs,
      taste: taste,
      knownById: knownById,
      radioTracks: radioTracks,
      vaultedRadioTracks: vaultedRadioTracks,
      favoriteIds: favoriteIds,
    );
    final savedSoundCloud = _resolveSavedByProvider(
      provider: TrackProvider.soundcloud,
      likedSongs: likedSongs,
      taste: taste,
      knownById: knownById,
      radioTracks: radioTracks,
      vaultedRadioTracks: vaultedRadioTracks,
      favoriteIds: favoriteIds,
    );
    final deviceFiles = localLib.tracks;
    final savedRadio = _resolveSavedByProvider(
      provider: TrackProvider.radio,
      likedSongs: likedSongs,
      taste: taste,
      knownById: knownById,
      radioTracks: radioTracks,
      vaultedRadioTracks: vaultedRadioTracks,
      favoriteIds: favoriteIds,
    );

    // Unique tracks across the entire library for 1-tap Shuffle All & Recently Added
    final allLibraryTracks = <MediaTrack>[];
    final seenIds = <String>{};
    for (final list in [
      downloadedTracks,
      likedSongs,
      deviceFiles,
      savedYtm,
      savedSoundCloud,
      savedRadio,
    ]) {
      for (final t in list) {
        if (seenIds.add(t.id)) {
          allLibraryTracks.add(t);
        }
      }
    }
    return (
      downloadedTracks: downloadedTracks,
      likedSongs: likedSongs,
      savedYtm: savedYtm,
      savedSoundCloud: savedSoundCloud,
      deviceFiles: deviceFiles,
      savedRadio: savedRadio,
      allLibraryTracks: allLibraryTracks,
    );
  });

  static MediaTrack _mergeTrackMetadata(
    MediaTrack primary,
    MediaTrack? fallback,
  ) {
    if (fallback == null) return primary;
    final videoId = (primary.videoId != null && primary.videoId!.isNotEmpty)
        ? primary.videoId
        : fallback.videoId;
    final scId = (primary.scId != null && primary.scId! > 0)
        ? primary.scId
        : fallback.scId;
    final serverDbId = (primary.serverDbId != null && primary.serverDbId! > 0)
        ? primary.serverDbId
        : fallback.serverDbId;
    final durationSec =
        primary.durationSec > 0 ? primary.durationSec : fallback.durationSec;
    final artworkUrl = primary.artworkUrl.isNotEmpty
        ? primary.artworkUrl
        : fallback.artworkUrl;
    final localFilePath = primary.localFilePath.isNotEmpty
        ? primary.localFilePath
        : fallback.localFilePath;
    final localCoverPath = primary.localCoverPath.isNotEmpty
        ? primary.localCoverPath
        : fallback.localCoverPath;
    final relativeStreamPath = primary.relativeStreamPath.isNotEmpty
        ? primary.relativeStreamPath
        : fallback.relativeStreamPath;
    final directStreamUrl = primary.directStreamUrl.isNotEmpty
        ? primary.directStreamUrl
        : fallback.directStreamUrl;
    final album = primary.album.isNotEmpty ? primary.album : fallback.album;
    return MediaTrack(
      id: primary.id,
      title: primary.title.isNotEmpty ? primary.title : fallback.title,
      artist: primary.artist.isNotEmpty ? primary.artist : fallback.artist,
      provider: primary.provider,
      album: album,
      videoId: videoId,
      scId: scId,
      serverDbId: serverDbId,
      durationSec: durationSec,
      artworkUrl: artworkUrl,
      localFilePath: localFilePath,
      localCoverPath: localCoverPath,
      relativeStreamPath: relativeStreamPath,
      directStreamUrl: directStreamUrl,
      isFavorite: primary.isFavorite || fallback.isFavorite,
      isLive: primary.isLive || fallback.isLive,
      isLosslessAvailable:
          primary.isLosslessAvailable || fallback.isLosslessAvailable,
      stemStatus: primary.stemStatus != 'none'
          ? primary.stemStatus
          : fallback.stemStatus,
      accentSeed:
          primary.accentSeed != 0 ? primary.accentSeed : fallback.accentSeed,
    );
  }

  static Map<String, MediaTrack> _collectAllKnownTrackMap({
    required ListeningTasteState taste,
    required List<MediaTrack> localTracks,
    required List<MediaTrack> downloadedTracks,
    required List<MediaTrack> feedTracks,
    required List<MediaTrack> radioTracks,
  }) {
    final byId = <String, MediaTrack>{};
    for (final t in [
      ...localTracks,
      ...downloadedTracks,
      ...feedTracks,
      ...radioTracks,
      ...taste.likedTracks.map((e) => e.toMediaTrack()),
      ...taste.recentTracks,
    ]) {
      if (t.id.isNotEmpty) {
        final existing = byId[t.id];
        byId[t.id] = existing == null ? t : _mergeTrackMetadata(existing, t);
      }
    }
    return byId;
  }

  static List<MediaTrack> _resolveLikedSongs({
    required Set<String> favoriteIds,
    required ListeningTasteState taste,
    required Map<String, MediaTrack> knownById,
  }) {
    final seen = <String>{};
    final out = <MediaTrack>[];

    for (final entry in taste.likedTracks) {
      final raw = entry.toMediaTrack();
      if (raw.id.isNotEmpty && seen.add(raw.id)) {
        out.add(_mergeTrackMetadata(raw, knownById[raw.id]));
      }
    }
    for (final track in knownById.values) {
      if ((favoriteIds.contains(track.id) || track.isFavorite) &&
          seen.add(track.id)) {
        out.add(track);
      }
    }
    return out;
  }

  static List<MediaTrack> _resolveSavedByProvider({
    required TrackProvider provider,
    required List<MediaTrack> likedSongs,
    required ListeningTasteState taste,
    required Map<String, MediaTrack> knownById,
    required List<MediaTrack> radioTracks,
    required List<MediaTrack> vaultedRadioTracks,
    required Set<String> favoriteIds,
  }) {
    final seen = <String>{};
    final out = <MediaTrack>[];

    for (final t in likedSongs) {
      if (t.provider == provider && seen.add(t.id)) {
        out.add(t);
      }
    }
    for (final t in taste.recentTracks) {
      if (t.provider == provider && seen.add(t.id)) {
        out.add(_mergeTrackMetadata(t, knownById[t.id]));
      }
    }
    if (provider == TrackProvider.radio) {
      for (final station in vaultedRadioTracks) {
        if (seen.add(station.id)) {
          out.add(station);
        }
      }
      for (final station in radioTracks) {
        if (favoriteIds.contains(station.id) && seen.add(station.id)) {
          out.add(station);
        }
      }
    }
    return out;
  }

  List<MediaTrack> _applyMoodFilter(List<MediaTrack> list) {
    final moodName = _selectedMood;
    if (moodName == null) return list;
    final spec = _moods.where((m) => m.title == moodName).firstOrNull;
    if (spec == null) return list;

    final filtered = list.where((t) {
      final hay = '${t.title} ${t.artist} ${t.album} ${t.provider.badgeLabel}'
          .toLowerCase();
      return spec.keywords.any(hay.contains);
    }).toList(growable: false);
    return filtered;
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final reduceMotion = ref.watch(
      appSettingsProvider.select((s) => s.reduceMotion),
    );
    final showMoodsGenres = ref.watch(
      appSettingsProvider.select((s) => s.libraryShowMoodsGenres),
    );
    ref.listen<LibraryTab>(libraryTabProvider, (previous, next) {
      if (previous != null && previous != next && _openedSection != next) {
        setState(() {
          _sectionQuery = '';
          _sortOrder = _LibrarySortOrder.recent;
          _openedSection = next;
        });
      }
    });
    ref.listen<({int seq, LibraryTab tab})?>(libraryOpenRequestProvider,
        (previous, next) {
      if (next == null || next.seq == _handledOpenSeq) return;
      _handledOpenSeq = next.seq;
      setState(() {
        _sectionQuery = '';
        _sortOrder = _LibrarySortOrder.recent;
        _openedSection = next.tab;
      });
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        if (ref.read(libraryOpenRequestProvider)?.seq == next.seq) {
          ref.read(libraryOpenRequestProvider.notifier).state = null;
        }
      });
    });
    final currentTrackId = ref.watch(
      audioControllerProvider.select((s) => s.currentTrack?.id),
    );
    final isPlaying = ref.watch(
      audioControllerProvider.select((s) => s.isPlaying),
    );
    final favoriteIds = ref.watch(favoriteTrackIdsProvider);
    final taste = ref.watch(listeningTasteProvider);
    final localLib = ref.watch(localLibraryProvider);
    final downloadState = ref.watch(musicDownloadProvider);
    final (
      :downloadedTracks,
      :likedSongs,
      :savedYtm,
      :savedSoundCloud,
      :deviceFiles,
      :savedRadio,
      :allLibraryTracks,
    ) = ref.watch(_collections);

    final playlists = <_LibraryPlaylistSpec>[
      _LibraryPlaylistSpec(
        id: 'pl_liked',
        title: 'Liked Songs',
        subtitle: '${likedSongs.length} saved tracks',
        svgAsset: 'assets/icons/lib_liked.svg',
        accent: SkiftPalette.electricViolet,
        tracks: likedSongs,
      ),
      _LibraryPlaylistSpec(
        id: 'pl_downloads',
        title: 'Downloads',
        subtitle: '${downloadedTracks.length} downloaded songs',
        svgAsset: 'assets/icons/lib_downloads.svg',
        accent: const Color(0xFF10B981),
        tracks: downloadedTracks,
      ),
      _LibraryPlaylistSpec(
        id: 'pl_device',
        title: 'Device Files',
        subtitle: '${deviceFiles.length} local files',
        svgAsset: 'assets/icons/lib_device.svg',
        accent: SkiftPalette.iceCyan,
        tracks: deviceFiles,
      ),
      _LibraryPlaylistSpec(
        id: 'pl_soundcloud',
        title: 'Saved SoundCloud',
        subtitle: '${savedSoundCloud.length} tracks & mixes',
        svgAsset: 'assets/icons/soundcloud.svg',
        accent: SkiftPalette.tangerine,
        tracks: savedSoundCloud,
      ),
      _LibraryPlaylistSpec(
        id: 'pl_recent',
        title: 'Recently Played',
        subtitle: '${taste.recentTracks.length} tracks in history',
        svgAsset: 'assets/icons/lib_playlists.svg',
        accent: SkiftPalette.wordmarkLilac,
        tracks: taste.recentTracks,
      ),
    ];

    final activeTab = ref.watch(libraryTabProvider);
    final localLibCtrl = ref.read(localLibraryProvider.notifier);
    final customPlaylists = ref.watch(localPlaylistsProvider);
    final authState = ref.watch(authProvider);
    final spotifySync = ref.watch(spotifySyncProvider);
    final isSpotifyConnected =
        authState.user?.provider == AuthProviderType.spotify;

    final recentlyAdded = allLibraryTracks.take(12).toList(growable: false);

    void toggleLike(MediaTrack track) {
      HapticFeedback.lightImpact();
      final isFav = favoriteIds.contains(track.id) ||
          taste.likedTracks.any((e) => e.trackId == track.id);
      final next = {...favoriteIds};
      if (isFav) {
        next.remove(track.id);
      } else {
        next.add(track.id);
      }
      ref.read(favoriteTrackIdsProvider.notifier).state = next;
      ref.read(listeningTasteProvider.notifier).toggleLikedTrack(track, !isFav);
    }

    void likeTracksBatch(List<MediaTrack> tracks) {
      if (tracks.isEmpty) return;
      final next = {...favoriteIds};
      final tasteCtrl = ref.read(listeningTasteProvider.notifier);
      var added = 0;
      for (final track in tracks) {
        final alreadyLiked = next.contains(track.id) ||
            taste.likedTracks.any((e) => e.trackId == track.id);
        if (!alreadyLiked) {
          next.add(track.id);
          tasteCtrl.toggleLikedTrack(track, true);
          added++;
        }
      }
      ref.read(favoriteTrackIdsProvider.notifier).state = next;
      showTrackActionFeedback(
        context,
        added > 0
            ? 'Added $added track${added == 1 ? '' : 's'} to Liked Songs'
            : 'Selected tracks are already liked',
      );
    }

    void queueTracksBatch(List<MediaTrack> tracks) {
      if (tracks.isEmpty) return;
      final added =
          ref.read(audioControllerProvider.notifier).addAllToQueue(tracks);
      showTrackActionFeedback(
        context,
        added > 0
            ? 'Added $added track${added == 1 ? '' : 's'} to Up Next'
            : 'Selected tracks are already in Up Next',
      );
    }

    void openTrackOptions(MediaTrack track, List<MediaTrack> queue) {
      HapticFeedback.selectionClick();
      if (track.isLocal) {
        LocalTrackActionSheet.show(
          context,
          track: track,
          queue: queue,
        );
        return;
      }
      showSkiftFloatingMoreModal<void>(
        context,
        barrierLabel: 'Track options',
        builder: (_) => _LibraryTrackActionSheet(
          track: track,
          queue: queue,
          useProviderIcon: (_openedSection ?? activeTab) == LibraryTab.liked,
        ),
      );
    }

    final uiStyle = ref.watch(
      appSettingsProvider.select((s) => s.uiStyle),
    );
    Future<void> openCreatePlaylistFlow() async {
      HapticFeedback.selectionClick();
      final name = await showPlaylistNameDialog(
        context,
        title: 'New playlist',
        confirmLabel: 'Create',
      );
      if (name == null || !context.mounted) return;
      final created =
          await ref.read(localPlaylistsProvider.notifier).createPlaylist(name);
      if (!context.mounted) return;
      await PlaylistDetailPage.open(
        context,
        playlistId: created.id,
        title: created.name,
        subtitle: '0 tracks',
        tracks: created.tracks,
        svgAsset: 'assets/icons/lib_playlists.svg',
        accent: tokens.accent,
        isCustom: true,
      );
    }

    if (uiStyle.isMinxM3e || uiStyle.isAppleX) {
      final mrPlaylists = <MinxLibraryPlaylistItem>[
        for (final p in customPlaylists)
          MinxLibraryPlaylistItem(
            id: p.id,
            title: p.name,
            subtitle:
                '${p.tracks.length} ${p.tracks.length == 1 ? 'track' : 'tracks'}',
            icon: Icons.queue_music_rounded,
            accent: tokens.accent,
            tracks: p.tracks,
            onTap: () => PlaylistDetailPage.open(
              context,
              playlistId: p.id,
              title: p.name,
              subtitle: '${p.tracks.length} tracks',
              tracks: p.tracks,
              svgAsset: 'assets/icons/lib_playlists.svg',
              accent: tokens.accent,
              isCustom: true,
            ),
          ),
        for (final p in spotifySync.playlists)
          MinxLibraryPlaylistItem(
            id: p.id,
            title: p.name,
            subtitle: 'Spotify',
            icon: Icons.graphic_eq_rounded,
            accent: tokens.accent,
            tracks: p.tracks,
            onTap: () => SpotifyPlaylistDetailPage.open(context, p),
          ),
        // Empty automatic collections already have dedicated Library rows.
        for (final p in playlists.where(
          (p) => !uiStyle.isAppleX || p.tracks.isNotEmpty,
        ))
          MinxLibraryPlaylistItem(
            id: p.id,
            title: p.title,
            subtitle: p.subtitle,
            icon: switch (p.id) {
              'pl_liked' => Icons.favorite_rounded,
              'pl_downloads' => Icons.arrow_downward_rounded,
              'pl_device' => Icons.folder_rounded,
              'pl_radio' => Icons.radio_rounded,
              _ => Icons.queue_music_rounded,
            },
            accent: p.accent,
            tracks: p.tracks,
            onTap: () => PlaylistDetailPage.open(
              context,
              playlistId: p.id,
              title: p.title,
              subtitle: p.subtitle,
              svgAsset: p.svgAsset,
              accent: p.accent,
              tracks: p.tracks,
            ),
          ),
      ];
      if (uiStyle.isAppleX) {
        return AppleXLibraryView(
          combinedTracks: allLibraryTracks,
          activeTab: activeTab,
          likedSongs: likedSongs,
          downloadedTracks: downloadedTracks,
          deviceFiles: deviceFiles,
          savedYtm: savedYtm,
          savedSoundCloud: savedSoundCloud,
          savedRadio: savedRadio,
          playlists: mrPlaylists,
          onCreatePlaylist: openCreatePlaylistFlow,
          onToggleLike: toggleLike,
          likedIds: {
            ...favoriteIds,
            ...taste.likedTracks.map((t) => t.trackId),
          },
          currentTrackId: currentTrackId,
          isPlaying: isPlaying,
          onSelectTab: (tab) => ref.read(libraryTabProvider.notifier).state = tab,
          onPlayTrack: (track, queue) => ref
              .read(audioControllerProvider.notifier)
              .playTrack(track, queue: queue),
          onShuffleTracks: (tracks) {
            if (tracks.isEmpty) return;
            final shuffled = List<MediaTrack>.from(tracks)..shuffle();
            ref
                .read(audioControllerProvider.notifier)
                .playTrack(shuffled.first, queue: shuffled);
          },
          onOpenTrackOptions: openTrackOptions,
          onOpenLocalImport: localLibCtrl.pickAndAddFolder,
          onManageFolders: () => LocalVaultManagerSheet.show(
            context,
            onEnterCustomPath: () => _showCustomPathDialog(context),
          ),
          onOpenTools: () => HiResLibraryToolsSheet.show(context),
          onOpenWifiTransfer: () => WifiTransferSheet.show(context),
        );
      }
      return MinxLibraryView(
        combinedTracks: allLibraryTracks,
        activeTab: activeTab,
        likedSongs: likedSongs,
        downloadedTracks: downloadedTracks,
        deviceFiles: deviceFiles,
        savedYtm: savedYtm,
        savedSoundCloud: savedSoundCloud,
        savedRadio: savedRadio,
        playlists: mrPlaylists,
        onCreatePlaylist: openCreatePlaylistFlow,
        onToggleLike: toggleLike,
        likedIds: {...favoriteIds, ...taste.likedTracks.map((t) => t.trackId)},
        currentTrackId: currentTrackId,
        isPlaying: isPlaying,
        onSelectTab: (tab) => ref.read(libraryTabProvider.notifier).state = tab,
        onPlayTrack: (track, queue) => ref
            .read(audioControllerProvider.notifier)
            .playTrack(track, queue: queue),
        onShuffleTracks: (tracks) {
          if (tracks.isEmpty) return;
          final shuffled = List<MediaTrack>.from(tracks)..shuffle();
          ref
              .read(audioControllerProvider.notifier)
              .playTrack(shuffled.first, queue: shuffled);
        },
        onOpenTrackOptions: openTrackOptions,
        onOpenLocalImport: () => _showCustomPathDialog(context),
        onOpenTools: () => HiResLibraryToolsSheet.show(context),
        onOpenWifiTransfer: () => WifiTransferSheet.show(context),
      );
    }

    final fg = SoundLabMinimalPalette.primaryText(context);
    final muted = SoundLabMinimalPalette.subtleText(context);
    final hairline = SoundLabMinimalPalette.hairline(context);
    final bottomInset = MediaQuery.paddingOf(context).bottom + 188;
    final totalPlaylistsCount = customPlaylists.length +
        spotifySync.playlists.length +
        playlists.length;

    List<MediaTrack> tracksFor(LibraryTab tab) => switch (tab) {
          LibraryTab.liked => likedSongs,
          LibraryTab.downloads => downloadedTracks,
          LibraryTab.ytmusic => savedYtm,
          LibraryTab.soundcloud => savedSoundCloud,
          LibraryTab.device => deviceFiles,
          LibraryTab.radio => savedRadio,
          LibraryTab.playlists => const <MediaTrack>[],
        };

    void playShuffled(List<MediaTrack> list) {
      if (list.isEmpty) return;
      HapticFeedback.mediumImpact();
      final shuffled = List<MediaTrack>.from(list)..shuffle();
      ref
          .read(audioControllerProvider.notifier)
          .playTrack(shuffled.first, queue: shuffled);
    }

    final allPlaylistSpecs = <_LibraryPlaylistSpec>[
      for (final cp in customPlaylists)
        _LibraryPlaylistSpec(
          id: cp.id,
          title: cp.name,
          subtitle:
              '${cp.tracks.length} ${cp.tracks.length == 1 ? 'track' : 'tracks'}',
          svgAsset: 'assets/icons/lib_playlists.svg',
          accent: tokens.accent,
          tracks: cp.tracks,
        ),
      ...playlists,
    ];

    Widget buildClassicRootHub() {
      final totalCount = allLibraryTracks.length;
      final hq = _hubQuery.trim().toLowerCase();
      final searchTracks = hq.isEmpty
          ? const <MediaTrack>[]
          : allLibraryTracks
              .where(
                (t) =>
                    t.title.toLowerCase().contains(hq) ||
                    t.artist.toLowerCase().contains(hq) ||
                    t.album.toLowerCase().contains(hq),
              )
              .toList(growable: false);
      final searchPlaylists = hq.isEmpty
          ? const <_LibraryPlaylistSpec>[]
          : allPlaylistSpecs
              .where(
                (p) =>
                    p.title.toLowerCase().contains(hq) ||
                    p.subtitle.toLowerCase().contains(hq),
              )
              .toList(growable: false);
      final moodTracks = _selectedMood == null
          ? const <MediaTrack>[]
          : _applyMoodFilter(allLibraryTracks);
      final showHubSearch = totalCount > 0 ||
          customPlaylists.isNotEmpty ||
          spotifySync.playlists.isNotEmpty;

      return Column(
        key: const Key('classic_lib_root'),
        children: [
          // 1. Large Library header + count pill + clean Classic icon actions
          Padding(
            key: const Key('classic_library_header'),
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'Library',
                          style: context.text.headlineLarge?.copyWith(
                            fontFamily: 'Urbanist',
                            color: fg,
                            fontSize: 28,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.7,
                            height: 1.05,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                _LibraryHeaderActionButton(
                  key: const Key('classic_library_import_btn'),
                  svgString: ClassicSettingsIcons.musicFolder,
                  semanticLabel: 'Add Folder',
                  onTap: () {
                    HapticFeedback.selectionClick();
                    _showCustomPathDialog(context);
                  },
                ),
                _LibraryHeaderActionButton(
                  key: const Key('classic_library_search_btn'),
                  icon: Icons.search_rounded,
                  semanticLabel: 'Global Search',
                  onTap: () {
                    HapticFeedback.selectionClick();
                    YtmSearchScreen.open(context);
                  },
                ),
              ],
            ),
          ),

          // 2. Scrollable Classic Library Hub (same structure & logic as MinX-M3E)
          Expanded(
            child: CustomScrollView(
              controller: _scrollController,
              primary: false,
              scrollCacheExtent: const ScrollCacheExtent.pixels(750),
              physics: SkiftScrollPhysics.vertical,
              slivers: [
                // Instant Cross-Library Filter Bar
                if (showHubSearch)
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(18, 4, 18, 12),
                    sliver: SliverToBoxAdapter(
                      child: _ClassicSectionSearchBar(
                        key: const Key('classic_lib_hub_search'),
                        hintText: 'Find songs, artists, playlists…',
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
                            const _ClassicHubSectionLabel(
                              title: 'Matching Playlists',
                              uppercase: true,
                              padding: EdgeInsets.fromLTRB(4, 2, 4, 8),
                            ),
                            _ClassicGroupedTrackSurface(
                              children:
                                  List.generate(searchPlaylists.length, (idx) {
                                final pl = searchPlaylists[idx];
                                final isCustom =
                                    customPlaylists.any((c) => c.id == pl.id);
                                return LibraryMenuRow(
                                  glyph: pl.id == 'pl_recent'
                                      ? LibraryGlyph.recent
                                      : LibraryGlyph.forAsset(pl.svgAsset),
                                  title: pl.title,
                                  count: pl.tracks.length,
                                  divider: idx < searchPlaylists.length - 1,
                                  onTap: () {
                                    HapticFeedback.selectionClick();
                                    PlaylistDetailPage.open(
                                      context,
                                      playlistId: pl.id,
                                      title: pl.title,
                                      subtitle: pl.subtitle,
                                      tracks: pl.tracks,
                                      svgAsset: pl.svgAsset,
                                      accent: pl.accent,
                                      isCustom: isCustom,
                                    );
                                  },
                                );
                              }),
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
                            _ClassicHubSectionLabel(
                              title: 'Matching Tracks',
                              subtitle: '${searchTracks.length} found',
                              uppercase: true,
                              padding: const EdgeInsets.fromLTRB(4, 2, 4, 8),
                            ),
                            _ClassicGroupedTrackSurface(
                              children: List.generate(
                                searchTracks.length > 40
                                    ? 40
                                    : searchTracks.length,
                                (idx) {
                                  final t = searchTracks[idx];
                                  final isCurrent = currentTrackId == t.id;
                                  final isLiked = favoriteIds.contains(t.id) ||
                                      taste.likedTracks
                                          .any((e) => e.trackId == t.id);
                                  final shownCount = searchTracks.length > 40
                                      ? 40
                                      : searchTracks.length;
                                  return _LibraryTrackRow(
                                    track: t,
                                    isCurrent: isCurrent,
                                    isPlaying: isCurrent && isPlaying,
                                    isLiked: isLiked,
                                    showDivider: idx < shownCount - 1,
                                    onTap: () {
                                      HapticFeedback.selectionClick();
                                      ref
                                          .read(
                                            audioControllerProvider.notifier,
                                          )
                                          .playTrack(t, queue: searchTracks);
                                    },
                                    onToggleLike: () => toggleLike(t),
                                    onMore: () =>
                                        openTrackOptions(t, searchTracks),
                                  );
                                },
                              ),
                            ),
                          ],
                        ),
                      ),
                    )
                  else if (searchPlaylists.isEmpty)
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(18, 8, 18, 12),
                      sliver: SliverToBoxAdapter(
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 20,
                            vertical: 28,
                          ),
                          decoration: BoxDecoration(
                            color: isDark
                                ? const Color(0xFF0E0F13)
                                : SoundLabMinimalPalette.lightCard,
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(color: hairline, width: 0.7),
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.search_off_rounded,
                                size: 28,
                                color: muted,
                              ),
                              const SizedBox(height: 10),
                              Text(
                                'Nothing matches "$_hubQuery"',
                                textAlign: TextAlign.center,
                                style: context.text.titleSmall?.copyWith(
                                  color: fg,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Try another track title, artist, or playlist name.',
                                textAlign: TextAlign.center,
                                style: context.text.bodySmall?.copyWith(
                                  color: muted,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                ] else ...[
                  if (allLibraryTracks.isNotEmpty)
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 18),
                        child: LibraryPlaybackActions(
                          onPlay: () {
                            HapticFeedback.mediumImpact();
                            ref
                                .read(audioControllerProvider.notifier)
                                .playTrack(
                                  recentlyAdded.first,
                                  queue: recentlyAdded,
                                );
                          },
                          onShuffle: () => playShuffled(allLibraryTracks),
                        ),
                      ),
                    ),
                  SliverToBoxAdapter(
                    child: LibraryMenu(
                      counts: {
                        LibraryTab.liked: likedSongs.length,
                        LibraryTab.downloads: downloadedTracks.length,
                        LibraryTab.device: deviceFiles.length,
                        LibraryTab.playlists: totalPlaylistsCount,
                        LibraryTab.radio: savedRadio.length,
                        LibraryTab.ytmusic: savedYtm.length,
                        LibraryTab.soundcloud: savedSoundCloud.length,
                      },
                      onOpen: _openClassicSection,
                      onSmart: () => SmartPlaylistsPage.show(context),
                      onJournal: () => ListeningJournalPage.show(context),
                      onSessions: () => PlaybackSessionsSheet.show(context),
                    ),
                  ),
                  // Recently Added horizontal artwork rail
                  if (recentlyAdded.isNotEmpty)
                    SliverToBoxAdapter(
                      child: Padding(
                        key: const Key('library_recently_added_rail'),
                        padding: const EdgeInsets.only(top: 22),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _ClassicHubSectionLabel(
                              title: 'Recently Added',
                              subtitle:
                                  '${recentlyAdded.length} in your library',
                              actionLabel: 'Shuffle',
                              onAction: () => playShuffled(recentlyAdded),
                              padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
                            ),
                            SizedBox(
                              height: 186,
                              child: ListView.separated(
                                primary: false,
                                scrollDirection: Axis.horizontal,
                                physics: SkiftScrollPhysics.horizontal,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 20,
                                ),
                                itemCount: recentlyAdded.length,
                                separatorBuilder: (_, __) =>
                                    const SizedBox(width: 12),
                                itemBuilder: (context, idx) {
                                  final item = recentlyAdded[idx];
                                  final isCurrent = currentTrackId == item.id;
                                  return Semantics(
                                    button: true,
                                    label:
                                        'Play ${context.musicTitle(item.title)} by ${context.musicArtist(item.artist)}',
                                    child: GestureDetector(
                                      behavior: HitTestBehavior.opaque,
                                      onTap: () {
                                        HapticFeedback.selectionClick();
                                        ref
                                            .read(
                                              audioControllerProvider.notifier,
                                            )
                                            .playTrack(
                                              item,
                                              queue: recentlyAdded,
                                            );
                                      },
                                      onLongPress: () => openTrackOptions(
                                        item,
                                        recentlyAdded,
                                      ),
                                      child: SizedBox(
                                        width: 138,
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Stack(
                                              children: [
                                                Container(
                                                  decoration: BoxDecoration(
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                      15,
                                                    ),
                                                    border: Border.all(
                                                      color: isCurrent
                                                          ? libraryAccent(
                                                              context,
                                                            )
                                                          : hairline,
                                                      width:
                                                          isCurrent ? 1.5 : 0.7,
                                                    ),
                                                  ),
                                                  child: TrackArtwork(
                                                    imageUrl:
                                                        item.effectiveArtwork,
                                                    localPath:
                                                        item.localCoverPath,
                                                    seed: item.accentSeed,
                                                    size: 136,
                                                    radius: 14,
                                                    isLive: item.isLive,
                                                    fallbackVideoId:
                                                        item.videoId ?? '',
                                                  ),
                                                ),
                                                Positioned(
                                                  right: 7,
                                                  bottom: 7,
                                                  child: Container(
                                                    width: 26,
                                                    height: 26,
                                                    decoration: BoxDecoration(
                                                      color: Colors.black
                                                          .withAlpha(155),
                                                      shape: BoxShape.circle,
                                                      border: Border.all(
                                                        color: Colors.white
                                                            .withAlpha(45),
                                                        width: 0.7,
                                                      ),
                                                    ),
                                                    child: Center(
                                                      child: isCurrent &&
                                                              isPlaying
                                                          ? const AnimatedPlayingBars(
                                                              color:
                                                                  Colors.white,
                                                              width: 12,
                                                              height: 10,
                                                            )
                                                          : const Icon(
                                                              Icons
                                                                  .play_arrow_rounded,
                                                              size: 16,
                                                              color:
                                                                  Colors.white,
                                                            ),
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                            const SizedBox(height: 7),
                                            Text(
                                              context.musicTitle(item.title),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: context.text.bodySmall
                                                  ?.copyWith(
                                                color: isCurrent
                                                    ? libraryAccent(context)
                                                    : fg,
                                                fontWeight: FontWeight.w700,
                                                fontSize: 12.5,
                                              ),
                                            ),
                                            Text(
                                              context.musicArtist(item.artist),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: context.text.bodySmall
                                                  ?.copyWith(
                                                color: muted,
                                                fontSize: 11,
                                              ),
                                            ),
                                          ],
                                        ),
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

                  // Optional Editorial Moods & Genres Section (toggled in Settings)
                  if (showMoodsGenres) ...[
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(18, 16, 18, 6),
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(minHeight: 48),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  'Moods & Genres',
                                  key: const Key('library_moods_heading'),
                                  style: context.text.titleLarge?.copyWith(
                                    color: fg,
                                    fontSize: 22,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: -0.6,
                                  ),
                                ),
                              ),
                              Visibility(
                                visible: _selectedMood != null,
                                maintainSize: true,
                                maintainAnimation: true,
                                maintainState: true,
                                child: TextButton(
                                  key: const Key('library_mood_clear'),
                                  onPressed: () {
                                    HapticFeedback.selectionClick();
                                    setState(() => _selectedMood = null);
                                  },
                                  style: TextButton.styleFrom(
                                    foregroundColor: fg,
                                  ),
                                  child: const Text('Clear'),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 18),
                        child: _MoodGrid(
                          key: const Key('library_moods_bento_grid'),
                          moods: _moods,
                          reduceMotion: reduceMotion ||
                              MediaQuery.disableAnimationsOf(context),
                          selectedMood: _selectedMood,
                          onToggleMood: (title) {
                            HapticFeedback.selectionClick();
                            setState(() {
                              _selectedMood =
                                  _selectedMood == title ? null : title;
                            });
                          },
                        ),
                      ),
                    ),
                    if (_selectedMood != null)
                      SliverPadding(
                        padding: const EdgeInsets.fromLTRB(18, 12, 18, 0),
                        sliver: SliverToBoxAdapter(
                          child: moodTracks.isEmpty
                              ? _LibraryEmptyBanner(
                                  tab: LibraryTab.liked,
                                  activeMood: _selectedMood,
                                  onClearMood: () =>
                                      setState(() => _selectedMood = null),
                                  onPrimaryAction: () =>
                                      setState(() => _selectedMood = null),
                                )
                              : _ClassicGroupedTrackSurface(
                                  children:
                                      List.generate(moodTracks.length, (idx) {
                                    final t = moodTracks[idx];
                                    final isCurrent = currentTrackId == t.id;
                                    final isLiked =
                                        favoriteIds.contains(t.id) ||
                                            taste.likedTracks
                                                .any((e) => e.trackId == t.id);
                                    return _LibraryTrackRow(
                                      track: t,
                                      isCurrent: isCurrent,
                                      isPlaying: isCurrent && isPlaying,
                                      isLiked: isLiked,
                                      showDivider: idx < moodTracks.length - 1,
                                      onTap: () {
                                        HapticFeedback.selectionClick();
                                        ref
                                            .read(
                                              audioControllerProvider.notifier,
                                            )
                                            .playTrack(t, queue: moodTracks);
                                      },
                                      onToggleLike: () => toggleLike(t),
                                      onMore: () =>
                                          openTrackOptions(t, moodTracks),
                                    );
                                  }),
                                ),
                        ),
                      ),
                  ],
                ],

                SliverToBoxAdapter(child: SizedBox(height: bottomInset)),
              ],
            ),
          ),
        ],
      );
    }

    Widget buildClassicStandaloneSection(LibraryTab section) {
      final rawSectionTracks = tracksFor(section);
      final filteredSectionTracks = section == LibraryTab.device
          ? _deviceViewState.visibleTracks(
              rawSectionTracks,
              localLib,
              _deviceFilterController.text,
              {...favoriteIds, ...taste.likedTracks.map((t) => t.trackId)},
            )
          : _applyQueryAndSort(
              rawSectionTracks,
              query: _sectionQuery,
            );
      final sq = _sectionQuery.trim().toLowerCase();
      final filteredCustomPlaylists = sq.isEmpty
          ? customPlaylists
          : customPlaylists
              .where((cp) => cp.name.toLowerCase().contains(sq))
              .toList(growable: false);
      final filteredSmartPlaylists = sq.isEmpty
          ? playlists
          : playlists
              .where(
                (pl) =>
                    pl.title.toLowerCase().contains(sq) ||
                    pl.subtitle.toLowerCase().contains(sq),
              )
              .toList(growable: false);
      final synced = sq.isEmpty
          ? spotifySync.playlists
          : spotifySync.playlists
              .where((p) => p.name.toLowerCase().contains(sq))
              .toList(growable: false);
      final playlistMatches = filteredSmartPlaylists.length +
          filteredCustomPlaylists.length +
          synced.length;
      return CollectionFrame(
        key: ValueKey<String>('classic_lib_sec_${section.name}'),
        backKey: const Key('classic_lib_section_back_btn'),
        onBack: _closeClassicSection,
        glyph: section.glyph,
        plainBackground: section == LibraryTab.playlists,
        coverTrack: section == LibraryTab.playlists
            ? null
            : rawSectionTracks
                .where((t) => t.effectiveArtwork.trim().isNotEmpty)
                .firstOrNull,
        actions: [
          if (isStreamingSection(section) &&
              !ref.watch(
                appSettingsProvider.select((v) => v.offlineMode),
              ))
            SourceSearchButton(section),
          if (section == LibraryTab.device) ...[
            if (localLib.folderPaths.isNotEmpty) ...[
              _LocalVaultHeaderButton(
                key: const Key('local_vault_button'),
                hasActiveVaultFilter: _deviceViewState.formatFilter != null ||
                    _deviceViewState.selectedFolderScope != null,
                onTap: () {
                  LocalVaultManagerSheet.show(
                    context,
                    onEnterCustomPath: () => _showCustomPathDialog(context),
                    activeFormatFilter: _deviceViewState.formatFilter,
                    activeFolderScope: _deviceViewState.selectedFolderScope,
                    onSelectFormat: (fmt) {
                      setState(() {
                        _deviceViewState = fmt == null
                            ? _deviceViewState.copyWith(
                                clearFormatFilter: true,
                              )
                            : _deviceViewState.copyWith(
                                formatFilter: fmt,
                              );
                      });
                    },
                    onSelectFolderScope: (folder) {
                      setState(() {
                        _deviceViewState = folder == null
                            ? _deviceViewState.copyWith(
                                clearFolderScope: true,
                              )
                            : _deviceViewState.copyWith(
                                selectedFolderScope: folder,
                              );
                      });
                    },
                  );
                },
              ),
              const SizedBox(width: 6),
            ],
            CollectionAction(
              key: const Key('classic_lib_device_tools_header_btn'),
              label: 'Hi-Res Library Tools',
              icon: Icons.handyman_outlined,
              onPressed: () {
                HapticFeedback.selectionClick();
                HiResLibraryToolsSheet.show(context);
              },
            ),
            CollectionAction(
              key: const Key('local_add_folder_icon_button'),
              label: 'Locate music folder',
              icon: Icons.create_new_folder_outlined,
              onPressed: () {
                HapticFeedback.selectionClick();
                localLibCtrl.pickAndAddFolder();
              },
            ),
          ] else if (section == LibraryTab.playlists) ...[
            CollectionAction(
              key: const Key('create_custom_playlist_button'),
              onPressed: openCreatePlaylistFlow,
              label: 'New playlist',
              icon: Icons.add_rounded,
            ),
          ] else if (section == LibraryTab.downloads) ...[
            LibraryTransferButton(
              key: const Key('classic_lib_downloads_wifi_header_btn'),
              onTap: () => WifiTransferSheet.show(context),
            ),
          ],
        ],
        child: RefreshIndicator(
          color: fg,
          backgroundColor: SoundLabMinimalPalette.capsuleFill(context),
          notificationPredicate: (section == LibraryTab.device ||
                  (section == LibraryTab.playlists && isSpotifyConnected))
              ? defaultScrollNotificationPredicate
              : (_) => false,
          onRefresh: () async {
            if (section == LibraryTab.playlists && isSpotifyConnected) {
              await ref.read(spotifySyncProvider.notifier).syncAllPlaylists();
            } else {
              await localLibCtrl.rescanAllFolders();
            }
          },
          child: CustomScrollView(
            primary: false,
            physics: SkiftScrollPhysics.vertical,
            slivers: [
              SliverToBoxAdapter(
                child: LibraryCollectionHeader(
                  reduceMotion: reduceMotion,
                  key: const Key('classic_library_collection_hero'),
                  section: section,
                  playlistCount: playlistMatches,
                  tracks: section == LibraryTab.playlists
                      ? allLibraryTracks
                      : rawSectionTracks,
                  visible: filteredSectionTracks,
                  onPlay: () {
                    HapticFeedback.mediumImpact();
                    ref.read(audioControllerProvider.notifier).playTrack(
                          filteredSectionTracks.first,
                          queue: filteredSectionTracks,
                        );
                  },
                  onShuffle: () => playShuffled(filteredSectionTracks),
                ),
              ),
// Inline Section Search Bar + 1-tap Sort cycle pill (non-Device tabs)
              if (section != LibraryTab.device &&
                  ((section == LibraryTab.playlists &&
                          totalPlaylistsCount > 0) ||
                      (section != LibraryTab.playlists &&
                          rawSectionTracks.isNotEmpty)))
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(18, 0, 18, 12),
                  sliver: SliverToBoxAdapter(
                    child: Row(
                      children: [
                        Expanded(
                          child: _ClassicSectionSearchBar(
                            key: ValueKey<String>(
                              'classic_lib_search_${section.name}',
                            ),
                            hintText: section.filterHint,
                            onChanged: (v) => setState(() => _sectionQuery = v),
                          ),
                        ),
                        if (section != LibraryTab.playlists &&
                            rawSectionTracks.length > 1) ...[
                          const SizedBox(width: 8),
                          Semantics(
                            button: true,
                            label: 'Sort by ${_sortOrder.label}',
                            child: GestureDetector(
                              key: const Key('library_sort_cycle_btn'),
                              behavior: HitTestBehavior.opaque,
                              onTap: () {
                                HapticFeedback.selectionClick();
                                setState(
                                  () => _sortOrder = _sortOrder.next,
                                );
                              },
                              child: Container(
                                height: 42,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 11,
                                ),
                                decoration: BoxDecoration(
                                  color: isDark
                                      ? const Color(0xFF0E0F13)
                                      : SoundLabMinimalPalette.lightCard,
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: hairline,
                                    width: 0.75,
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.swap_vert_rounded,
                                      size: 16,
                                      color: muted,
                                    ),
                                    const SizedBox(width: 4),
                                    Text(
                                      _sortOrder.label,
                                      style: context.text.bodySmall?.copyWith(
                                        fontFamily: 'Urbanist',
                                        color: fg,
                                        fontWeight: FontWeight.w700,
                                        fontSize: 12,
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

              // Section Content: Playlists OR Downloads OR Device OR Track List
              if (section == LibraryTab.playlists) ...[
                if (sq.isEmpty)
                  const SliverToBoxAdapter(
                    child: PlaylistSyncOptions(),
                  ),
                if (filteredCustomPlaylists.isNotEmpty || sq.isEmpty)
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(20, 2, 18, 10),
                      child: Row(
                        children: [
                          const Expanded(
                            child: _ClassicHubSectionLabel(
                              title: 'Your Playlists',
                              padding: EdgeInsets.zero,
                            ),
                          ),
                          if (filteredCustomPlaylists.isNotEmpty)
                            TextButton.icon(
                              onPressed: openCreatePlaylistFlow,
                              style: TextButton.styleFrom(
                                foregroundColor: fg,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 4,
                                ),
                                minimumSize: const Size(0, 32),
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                textStyle: const TextStyle(
                                  fontFamily: 'Urbanist',
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              icon: const Icon(Icons.add_rounded, size: 16),
                              label: const Text('New'),
                            ),
                        ],
                      ),
                    ),
                  ),
                if (filteredCustomPlaylists.isEmpty && sq.isEmpty)
                  SliverToBoxAdapter(
                    child: PlaylistCreatePromptCard(
                      onCreate: openCreatePlaylistFlow,
                    ),
                  )
                else if (playlistMatches == 0)
                  SliverToBoxAdapter(
                    child: CollectionEmpty(
                      section: section,
                      query: _sectionQuery,
                      onBrowse: openCreatePlaylistFlow,
                    ),
                  )
                else if (filteredCustomPlaylists.isNotEmpty)
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(18, 0, 18, 20),
                    sliver: SliverToBoxAdapter(
                      child: CollectionPlaylistGroup(
                        children: [
                          for (final cp in filteredCustomPlaylists)
                            Builder(
                              builder: (context) {
                                final sub =
                                    '${cp.tracks.length} ${cp.tracks.length == 1 ? 'track' : 'tracks'}';
                                return CollectionPlaylistRow(
                                  title: cp.name,
                                  subtitle: sub,
                                  tracks: cp.tracks,
                                  glyph: LibraryGlyph.playlists,
                                  pinned: cp.isPinned,
                                  onTap: () {
                                    HapticFeedback.selectionClick();
                                    PlaylistDetailPage.open(
                                      context,
                                      playlistId: cp.id,
                                      title: cp.name,
                                      subtitle: sub,
                                      tracks: cp.tracks,
                                      svgAsset: 'assets/icons/lib_playlists.svg',
                                      accent: tokens.accent,
                                      isCustom: true,
                                    );
                                  },
                                  onMore: () {
                                    HapticFeedback.selectionClick();
                                    showPlaylistActionMenu(
                                      context,
                                      ref: ref,
                                      playlistId: cp.id,
                                      title: cp.name,
                                      tracks: cp.tracks,
                                      isCustom: true,
                                      isPinned: cp.isPinned,
                                      onRequestReorder: () {
                                        PlaylistDetailPage.open(
                                          context,
                                          playlistId: cp.id,
                                          title: cp.name,
                                          subtitle: sub,
                                          tracks: cp.tracks,
                                          svgAsset:
                                              'assets/icons/lib_playlists.svg',
                                          accent: tokens.accent,
                                          isCustom: true,
                                        );
                                      },
                                    );
                                  },
                                );
                              },
                            ),
                        ],
                      ),
                    ),
                  ),
                if (synced.isNotEmpty) ...[
                  const SliverToBoxAdapter(
                    child: _ClassicHubSectionLabel(
                      title: 'Synced Playlists',
                      padding: EdgeInsets.fromLTRB(20, 2, 18, 10),
                    ),
                  ),
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(18, 0, 18, 20),
                    sliver: SliverList.separated(
                      itemCount: synced.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 10),
                      itemBuilder: (context, idx) {
                        final spPlaylist = synced[idx];
                        return SpotifyPlaylistTile(
                          playlist: spPlaylist,
                          onOpen: () {
                            HapticFeedback.selectionClick();
                            SpotifyPlaylistDetailPage.open(
                              context,
                              spPlaylist,
                            );
                          },
                          onMenu: spPlaylist.isLikedSongsCollection
                              ? null
                              : () {
                                  final ctrl = ref.read(
                                    spotifySyncProvider.notifier,
                                  );
                                  showPlaylistActionMenu(
                                    context,
                                    ref: ref,
                                    playlistId: spPlaylist.id,
                                    title: spPlaylist.name,
                                    tracks: spPlaylist.tracks,
                                    isCustom: false,
                                    isPinned: spPlaylist.isPinned,
                                    onTogglePin: () =>
                                        ctrl.togglePinPlaylist(spPlaylist.id),
                                    onRename: (nextName) => ctrl.renamePlaylist(
                                      spPlaylist.id,
                                      nextName,
                                    ),
                                    onEditDetails: () async {
                                      final edited =
                                          await showPlaylistDetailsDialog(
                                        context,
                                        title: 'Edit playlist',
                                        initialName: spPlaylist.name,
                                        initialDescription:
                                            spPlaylist.description,
                                      );
                                      if (edited != null) {
                                        await ctrl.updatePlaylistDetails(
                                          spPlaylist.id,
                                          name: edited.name,
                                          description: edited.description,
                                        );
                                      }
                                    },
                                    onRequestReorder: () {
                                      SpotifyPlaylistDetailPage.open(
                                        context,
                                        spPlaylist,
                                        startReordering: true,
                                      );
                                    },
                                    onDeletePlaylist: () =>
                                        ctrl.removePlaylist(spPlaylist.id),
                                  );
                                },
                        );
                      },
                    ),
                  ),
                ],
                if (filteredSmartPlaylists.isNotEmpty) ...[
                  const SliverToBoxAdapter(
                    child: _ClassicHubSectionLabel(
                      title: 'Skift Collections',
                      padding: EdgeInsets.fromLTRB(20, 2, 18, 10),
                    ),
                  ),
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(18, 0, 18, 12),
                    sliver: SliverToBoxAdapter(
                      child: CollectionPlaylistGroup(
                        children: [
                          for (final pl in filteredSmartPlaylists)
                            CollectionPlaylistRow(
                              title: pl.title,
                              subtitle: pl.subtitle,
                              tracks: pl.tracks,
                              glyph: playlistGlyph(pl.id),
                              onTap: () {
                                HapticFeedback.selectionClick();
                                PlaylistDetailPage.open(
                                  context,
                                  playlistId: pl.id,
                                  title: pl.title,
                                  subtitle: pl.subtitle,
                                  tracks: pl.tracks,
                                  svgAsset: pl.svgAsset,
                                  accent: pl.accent,
                                  isCustom: false,
                                );
                              },
                              onMore: () {
                                HapticFeedback.selectionClick();
                                showPlaylistActionMenu(
                                  context,
                                  ref: ref,
                                  playlistId: pl.id,
                                  title: pl.title,
                                  tracks: pl.tracks,
                                  isCustom: false,
                                );
                              },
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
              ] else if (section == LibraryTab.downloads) ...[
                ..._buildDownloadsSlivers(
                  context: context,
                  tokens: tokens,
                  downloadState: downloadState,
                  visibleTracks: filteredSectionTracks,
                  currentTrackId: currentTrackId,
                  isPlaying: isPlaying,
                  favoriteIds: favoriteIds,
                  taste: taste,
                  onToggleLike: toggleLike,
                  onOpenOptions: openTrackOptions,
                ),
              ] else if (section == LibraryTab.device) ...[
                ...buildDeviceLibrarySlivers(
                  context: context,
                  tokens: tokens,
                  libState: localLib,
                  libCtrl: localLibCtrl,
                  viewState: _deviceViewState,
                  onViewStateChanged: (next) =>
                      setState(() => _deviceViewState = next),
                  searchController: _deviceFilterController,
                  onSearchChanged: () => setState(() {}),
                  filteredTracks: filteredSectionTracks,
                  isPlaying: isPlaying,
                  activeMood: null,
                  currentTrackId: currentTrackId,
                  favoriteIds: favoriteIds,
                  likedTrackIds:
                      taste.likedTracks.map((e) => e.trackId).toSet(),
                  onEnterCustomPath: () => _showCustomPathDialog(context),
                  onPlayTrack: (track, queue) {
                    ref
                        .read(audioControllerProvider.notifier)
                        .playTrack(track, queue: queue);
                  },
                  onQueueTracks: queueTracksBatch,
                  onToggleLike: toggleLike,
                  onLikeTracks: likeTracksBatch,
                ),
              ] else if (filteredSectionTracks.isEmpty)
                SliverToBoxAdapter(
                  child: CollectionEmpty(
                    section: section,
                    query: _sectionQuery.trim(),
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
                        : () => ref.read(activeTabProvider.notifier).state =
                            section == LibraryTab.radio ? 2 : 0,
                  ),
                )
              else
                SliverPadding(
                  padding: const EdgeInsets.symmetric(horizontal: 18),
                  sliver: SliverList.builder(
                    itemCount: filteredSectionTracks.length,
                    itemBuilder: (context, idx) {
                      final track = filteredSectionTracks[idx];
                      final isCurrent = currentTrackId == track.id;
                      final isLiked = favoriteIds.contains(track.id) ||
                          taste.likedTracks.any((e) => e.trackId == track.id);
                      return CollectionTrackRow(
                        track: track,
                        device: false,
                        current: isCurrent,
                        playing: isPlaying,
                        liked: isLiked,
                        divider: idx < filteredSectionTracks.length - 1,
                        showProvider: section == LibraryTab.liked,
                        badge: section == LibraryTab.radio ? 'LIVE' : '',
                        onTap: () {
                          HapticFeedback.selectionClick();
                          ref.read(audioControllerProvider.notifier).playTrack(
                                track,
                                queue: filteredSectionTracks,
                              );
                        },
                        onLike: () => toggleLike(track),
                        onMore: () =>
                            openTrackOptions(track, filteredSectionTracks),
                      );
                    },
                  ),
                ),

              SliverToBoxAdapter(child: SizedBox(height: bottomInset)),
            ],
          ),
        ),
      );
    }

    final openedSection = _openedSection;
    return PopScope(
      canPop: openedSection == null,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _openedSection != null) {
          _closeClassicSection();
        }
      },
      child: SizedBox.expand(
        key: const Key('library_fullscreen_root'),
        child: ColoredBox(
          color: SoundLabMinimalPalette.canvas(context),
          child: LibraryStage(
            hub: SafeArea(
              left: false,
              right: false,
              bottom: false,
              child: buildClassicRootHub(),
            ),
            section: openedSection,
            reduceMotion:
                reduceMotion || MediaQuery.disableAnimationsOf(context),
            detail: openedSection == null
                ? null
                : buildClassicStandaloneSection(openedSection),
          ),
        ),
      ),
    );
  }

  List<Widget> _buildDownloadsSlivers({
    required BuildContext context,
    required SkiftThemeTokens tokens,
    required MusicDownloadState downloadState,
    required List<MediaTrack> visibleTracks,
    required String? currentTrackId,
    required bool isPlaying,
    required Set<String> favoriteIds,
    required ListeningTasteState taste,
    required ValueChanged<MediaTrack> onToggleLike,
    required void Function(MediaTrack track, List<MediaTrack> queue)
        onOpenOptions,
  }) {
    final inFlightTasks = downloadState.activeTasks.values
        .where((t) => t.isInFlight)
        .toList(growable: false);

    return [
      if (inFlightTasks.isNotEmpty)
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
          sliver: SliverList.separated(
            itemCount: inFlightTasks.length,
            separatorBuilder: (_, __) => const SizedBox(height: 8),
            itemBuilder: (context, idx) {
              final task = inFlightTasks[idx];
              return Container(
                key: Key('downloads_inflight_${task.trackId}'),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Theme.of(context).brightness == Brightness.dark
                      ? tokens.surface
                      : SoundLabMinimalPalette.lightCard,
                  borderRadius: BorderRadius.circular(16),
                  border:
                      Border.all(color: libraryAccent(context).withAlpha(110)),
                ),
                child: Row(
                  children: [
                    SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(
                        value: task.progress,
                        strokeWidth: 2.2,
                        color: libraryAccent(context),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            context.musicTitle(task.title),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: context.text.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                              color: tokens.ink,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${context.musicArtist(task.artist)} · ${task.statusLabel}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: context.text.bodySmall?.copyWith(
                              color: tokens.inkMuted,
                            ),
                          ),
                          const SizedBox(height: 6),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(999),
                            child: LinearProgressIndicator(
                              value: task.progress,
                              minHeight: 3,
                              backgroundColor: tokens.border.withAlpha(110),
                              valueColor: AlwaysStoppedAnimation<Color>(
                                libraryAccent(context),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    TextButton(
                      onPressed: () {
                        HapticFeedback.selectionClick();
                        ref
                            .read(musicDownloadProvider.notifier)
                            .cancelDownload(task.trackId);
                      },
                      style: TextButton.styleFrom(
                        foregroundColor: tokens.inkMuted,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      child: const Text('Cancel'),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      if (visibleTracks.isEmpty && _sectionQuery.trim().isNotEmpty)
        SliverToBoxAdapter(
          child: CollectionEmpty(
            section: LibraryTab.downloads,
            query: _sectionQuery.trim(),
          ),
        )
      else if (visibleTracks.isEmpty && inFlightTasks.isEmpty)
        SliverToBoxAdapter(
          child: CollectionEmpty(
            section: LibraryTab.downloads,
            query: '',
            onBrowse: () => ref.read(activeTabProvider.notifier).state = 0,
            onSecondaryAction: () => WifiTransferSheet.show(context),
          ),
        )
      else if (visibleTracks.isNotEmpty)
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: 18),
          sliver: SliverList.builder(
            itemCount: visibleTracks.length,
            itemBuilder: (context, idx) {
              final track = visibleTracks[idx];
              final rec = downloadState.recordFor(track);
              final isCurrent = currentTrackId == track.id;
              final isLiked = favoriteIds.contains(track.id) ||
                  taste.likedTracks.any((e) => e.trackId == track.id);
              final format = rec?.formatLabel.split('·').first.trim() ?? '';
              return CollectionTrackRow(
                track: track,
                device: false,
                current: isCurrent,
                playing: isPlaying,
                liked: isLiked,
                divider: idx < visibleTracks.length - 1,
                badge: format.isEmpty ? 'Offline' : format,
                onTap: () {
                  HapticFeedback.selectionClick();
                  ref
                      .read(audioControllerProvider.notifier)
                      .playTrack(track, queue: visibleTracks);
                },
                onLike: () => onToggleLike(track),
                onMore: () => onOpenOptions(track, visibleTracks),
              );
            },
          ),
        ),
    ];
  }
}

class _ClassicGroupedTrackSurface extends StatelessWidget {
  const _ClassicGroupedTrackSurface({required this.children});

  final List<Widget> children;

  static BoxDecoration decoration(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final hairline = SoundLabMinimalPalette.hairline(context);

    return BoxDecoration(
      color:
          isDark ? const Color(0xFF0E0F13) : SoundLabMinimalPalette.lightCard,
      borderRadius: BorderRadius.circular(18),
      border: Border.all(
        color: isDark ? Colors.white.withAlpha(15) : hairline,
        width: 0.7,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: decoration(context),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: children,
      ),
    );
  }
}

class _ClassicHubSectionLabel extends StatelessWidget {
  const _ClassicHubSectionLabel({
    required this.title,
    this.subtitle,
    this.actionLabel,
    this.onAction,
    this.uppercase = false,
    this.padding = const EdgeInsets.fromLTRB(20, 18, 20, 8),
  });

  final String title;
  final String? subtitle;
  final String? actionLabel;
  final VoidCallback? onAction;
  final bool uppercase;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final fg = SoundLabMinimalPalette.primaryText(context);
    final muted = SoundLabMinimalPalette.subtleText(context);

    return Padding(
      padding: padding,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  uppercase ? title.toUpperCase() : title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: uppercase
                      ? context.text.labelSmall?.copyWith(
                          fontFamily: 'Urbanist',
                          color: muted,
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.9,
                        )
                      : context.text.titleLarge?.copyWith(
                          fontFamily: 'Urbanist',
                          color: fg,
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.35,
                        ),
                ),
                if (subtitle != null && !uppercase) ...[
                  const SizedBox(height: 1),
                  Text(
                    subtitle!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.text.bodySmall?.copyWith(
                      color: muted,
                      fontSize: 11.5,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (subtitle != null && uppercase)
            Text(
              subtitle!,
              style: SkiftTheme.mono(
                color: muted,
                size: 10.5,
                weight: FontWeight.w700,
              ),
            ),
          if (actionLabel != null && onAction != null)
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onAction,
              child: Padding(
                padding: const EdgeInsets.only(left: 10, top: 4, bottom: 2),
                child: Text(
                  actionLabel!,
                  style: context.text.bodySmall?.copyWith(
                    fontFamily: 'Urbanist',
                    color: libraryAccent(context),
                    fontWeight: FontWeight.w700,
                    fontSize: 12.5,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _ClassicSectionSearchBar extends StatefulWidget {
  const _ClassicSectionSearchBar({
    required this.hintText,
    required this.onChanged,
    super.key,
  });

  final String hintText;
  final ValueChanged<String> onChanged;

  @override
  State<_ClassicSectionSearchBar> createState() =>
      _ClassicSectionSearchBarState();
}

class _ClassicSectionSearchBarState extends State<_ClassicSectionSearchBar> {
  final TextEditingController _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final fg = SoundLabMinimalPalette.primaryText(context);
    final muted = SoundLabMinimalPalette.subtleText(context);
    final hairline = SoundLabMinimalPalette.hairline(context);

    return Container(
      height: 42,
      padding: const EdgeInsets.symmetric(horizontal: 13),
      decoration: BoxDecoration(
        color:
            isDark ? const Color(0xFF0E0F13) : SoundLabMinimalPalette.lightCard,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isDark ? Colors.white.withAlpha(15) : hairline,
          width: 0.75,
        ),
      ),
      child: Row(
        children: [
          Icon(Icons.search_rounded, size: 18, color: muted),
          const SizedBox(width: 8),
          Expanded(
            child: TextField(
              key: const Key('classic_lib_search_input'),
              controller: _controller,
              onChanged: widget.onChanged,
              maxLines: 1,
              textAlignVertical: TextAlignVertical.center,
              style: context.text.bodyMedium?.copyWith(
                color: fg,
                fontSize: 13.5,
                height: 1.25,
              ),
              decoration: InputDecoration(
                isDense: true,
                isCollapsed: true,
                filled: false,
                fillColor: Colors.transparent,
                contentPadding: EdgeInsets.zero,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                disabledBorder: InputBorder.none,
                hintText: widget.hintText,
                hintStyle: context.text.bodyMedium?.copyWith(
                  color: muted.withAlpha(165),
                  fontSize: 13.5,
                  height: 1.25,
                ),
              ),
            ),
          ),
          ValueListenableBuilder<TextEditingValue>(
            valueListenable: _controller,
            builder: (context, value, _) {
              if (value.text.isEmpty) return const SizedBox.shrink();
              return GestureDetector(
                key: const Key('classic_lib_search_clear'),
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  _controller.clear();
                  widget.onChanged('');
                },
                child: Padding(
                  padding: const EdgeInsets.all(4),
                  child: Icon(Icons.close_rounded, size: 16, color: muted),
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

class _LibraryHeaderActionButton extends StatelessWidget {
  const _LibraryHeaderActionButton({
    this.icon,
    this.svgString,
    required this.semanticLabel,
    required this.onTap,
    super.key,
  });

  final IconData? icon;
  final String? svgString;
  final String semanticLabel;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final fg = SoundLabMinimalPalette.primaryText(context);
    return IconButton(
      tooltip: semanticLabel,
      onPressed: onTap,
      icon: svgString == null
          ? Icon(icon, size: 23, color: fg)
          : SvgPicture.string(
              svgString!,
              width: 21,
              height: 21,
              colorFilter: ColorFilter.mode(fg, BlendMode.srcIn),
            ),
    );
  }
}

class _LibraryTrackRow extends StatelessWidget {
  const _LibraryTrackRow({
    required this.track,
    required this.isCurrent,
    required this.isLiked,
    required this.onTap,
    required this.onToggleLike,
    required this.onMore,
    this.isPlaying = false,
    this.showDivider = true,
  });

  final MediaTrack track;
  final bool isCurrent;
  final bool isPlaying;
  final bool isLiked;
  final bool showDivider;
  final VoidCallback onTap;
  final VoidCallback onToggleLike;
  final VoidCallback onMore;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final fg = SoundLabMinimalPalette.primaryText(context);
    final muted = SoundLabMinimalPalette.subtleText(context);
    final hairline = SoundLabMinimalPalette.hairline(context);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            color: isCurrent
                ? (isDark
                    ? Colors.white.withAlpha(11)
                    : Colors.black.withAlpha(8))
                : Colors.transparent,
            child: Row(
              children: [
                Stack(
                  children: [
                    TrackArtwork(
                      imageUrl: track.artworkUrl,
                      localPath: track.localCoverPath,
                      seed: track.accentSeed,
                      size: 48,
                      radius: 11,
                      isLive: track.isLive,
                    ),
                    if (isPlaying)
                      Positioned.fill(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: Colors.black.withAlpha(125),
                            borderRadius: BorderRadius.circular(11),
                          ),
                          child: const Center(
                            child: AnimatedPlayingBars(
                              color: Colors.white,
                              width: 16,
                              height: 13,
                            ),
                          ),
                        ),
                      ),
                  ],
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
                          fontWeight:
                              isCurrent ? FontWeight.w800 : FontWeight.w700,
                          color: isCurrent ? libraryAccent(context) : fg,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Row(
                        children: [
                          SourceBadge(
                            provider: track.provider,
                            compact: true,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              context.musicArtist(track.artist),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: context.text.bodySmall?.copyWith(
                                color: muted,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                Text(
                  track.formattedDuration,
                  style: SkiftTheme.mono(color: muted, size: 10.5),
                ),
                const SizedBox(width: 4),
                Semantics(
                  button: true,
                  label: isLiked ? 'Unlike track' : 'Like track',
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: onToggleLike,
                    child: SizedBox(
                      width: 34,
                      height: 34,
                      child: Center(
                        child: TyfsIcon(
                          isLiked
                              ? TyfsIconGlyph.heartFilled
                              : TyfsIconGlyph.heart,
                          size: 19,
                          color: isLiked ? libraryAccent(context) : muted,
                        ),
                      ),
                    ),
                  ),
                ),
                Semantics(
                  button: true,
                  label: 'Track options',
                  child: GestureDetector(
                    key: Key('library_track_more_${track.id}'),
                    behavior: HitTestBehavior.opaque,
                    onTap: onMore,
                    child: SizedBox(
                      width: 32,
                      height: 34,
                      child: Center(
                        child: TyfsIcon(
                          TyfsIconGlyph.moreVertical,
                          size: 16,
                          color: muted,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        if (showDivider)
          Padding(
            padding: const EdgeInsets.only(left: 72, right: 12),
            child: Divider(height: 0.6, thickness: 0.6, color: hairline),
          ),
      ],
    );
  }
}

class _CustomFolderPathDialog extends StatefulWidget {
  const _CustomFolderPathDialog({required this.initialPath});

  final String initialPath;

  @override
  State<_CustomFolderPathDialog> createState() =>
      _CustomFolderPathDialogState();
}

class _CustomFolderPathDialogState extends State<_CustomFolderPathDialog> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialPath);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return AlertDialog(
      backgroundColor: tokens.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(24),
        side: BorderSide(color: tokens.border),
      ),
      title: Text(
        'Enter music folder path',
        style: context.text.titleLarge?.copyWith(fontWeight: FontWeight.w800),
      ),
      content: TextField(
        controller: _controller,
        autofocus: true,
        style: SkiftTheme.mono(color: tokens.ink, size: 12.5),
        decoration: InputDecoration(
          hintText: '/storage/emulated/0/Music',
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide(color: tokens.border),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide(color: tokens.border),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide(color: libraryAccent(context), width: 1.3),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text('Cancel', style: TextStyle(color: tokens.inkMuted)),
        ),
        FilledButton(
          style: collectionActionStyle(
            minHeight: 42,
            fontSize: 14,
            padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 18),
          ),
          onPressed: () => Navigator.of(context).pop(_controller.text.trim()),
          child: const Text('Link folder'),
        ),
      ],
    );
  }
}

class _LibraryTrackActionSheet extends ConsumerWidget {
  const _LibraryTrackActionSheet({
    required this.track,
    required this.queue,
    this.useProviderIcon = false,
  });

  final MediaTrack track;
  final List<MediaTrack> queue;
  final bool useProviderIcon;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.tokens;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primaryInk = isDark ? Colors.white : const Color(0xFF0E1015);
    final mutedInk =
        isDark ? Colors.white.withAlpha(156) : const Color(0xFF5A6070);
    final emeraldTint =
        isDark ? const Color(0xFF4ADE80) : const Color(0xFF0F9D58);
    final favs = ref.watch(favoriteTrackIdsProvider);
    final taste = ref.watch(listeningTasteProvider);
    final isFav = favs.contains(track.id) ||
        taste.likedTracks.any((e) => e.trackId == track.id);
    final downloadState = ref.watch(musicDownloadProvider);
    final canDownload = MusicDownloadController.canDownloadTrack(track);
    final downloadRecord = canDownload ? downloadState.recordFor(track) : null;
    final downloadTask =
        canDownload ? downloadState.activeTaskFor(track) : null;
    final isDownloading = downloadTask?.isInFlight == true;
    final isDownloaded = downloadRecord != null;

    return SkiftFloatingMoreModal(
      key: Key('library_track_more_modal_${track.id}'),
      maxWidth: 292,
      header: Row(
        children: [
          TrackArtwork(
            imageUrl: track.artworkUrl,
            localPath: track.localCoverPath,
            seed: track.accentSeed,
            size: 42,
            radius: 10,
            isLive: track.isLive,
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
          const SizedBox(width: 8),
          SourceBadge(
            provider: track.provider,
            useIcon: useProviderIcon,
          ),
        ],
      ),
      children: [
        SkiftFloatingMoreItem(
          icon: Icons.play_arrow_rounded,
          classicSvg: ClassicSettingsIcons.playTriangle,
          iconColor: libraryAccent(context),
          label: 'Play now',
          onTap: () {
            Navigator.of(context).pop();
            ref
                .read(audioControllerProvider.notifier)
                .playTrack(track, queue: queue);
          },
        ),
        SkiftFloatingMoreItem(
          icon: Icons.playlist_play_rounded,
          classicSvg: ClassicSettingsIcons.playNextList,
          label: 'Play next',
          onTap: () {
            ref.read(audioControllerProvider.notifier).playNext(track);
            Navigator.of(context).pop();
            showTrackActionFeedback(
              context,
              'Playing "${context.musicTitle(track.title)}" next',
            );
          },
        ),
        if (!track.isLive)
          SkiftFloatingMoreItem(
            icon: Icons.tune_rounded,
            label: 'Discovery controls',
            onTap: () => DiscoverySheet.show(context, track),
          ),
        SkiftFloatingMoreItem(
          icon: Icons.queue_music_rounded,
          classicSvg: ClassicSettingsIcons.addToQueueList,
          label: 'Add to Up Next',
          onTap: () {
            ref.read(audioControllerProvider.notifier).addToQueue(track);
            Navigator.of(context).pop();
          },
        ),
        SkiftFloatingMoreItem(
          icon: isFav ? Icons.favorite_rounded : Icons.favorite_outline_rounded,
          classicSvg: ClassicSettingsIcons.heart,
          iconColor: isFav ? tokens.coral : null,
          label: isFav ? 'Remove from Liked music' : 'Add to Liked music',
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
                    color: libraryAccent(context),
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
          label: 'Share',
          onTap: () async {
            final shareService = ref.read(musicShareServiceProvider);
            Navigator.of(context).pop();
            final res = await shareService.shareTrack(track);
            if ((res.outcome == ShareMusicOutcome.copiedToClipboard ||
                    res.outcome == ShareMusicOutcome.failed) &&
                context.mounted) {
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

class _LibraryEmptyBanner extends StatelessWidget {
  const _LibraryEmptyBanner({
    required this.tab,
    required this.activeMood,
    required this.onClearMood,
    required this.onPrimaryAction,
  });

  final LibraryTab tab;
  final String? activeMood;
  final VoidCallback onClearMood;
  final VoidCallback onPrimaryAction;

  @override
  Widget build(BuildContext context) {
    final (String title, String message, String ctaLabel) = activeMood != null
        ? (
            'No $activeMood matches here',
            'Clear the mood filter or switch tabs to browse your other saved collections.',
            'Clear filter',
          )
        : switch (tab) {
            LibraryTab.liked => (
                'No liked songs yet',
                'Tap the heart button on any song while listening to collect it here.',
                'Browse Home',
              ),
            LibraryTab.downloads => (
                'No downloaded songs yet',
                'Tap the 3-dot menu on any YouTube Music track and choose Download music to save it here for offline playback.',
                'Browse Music',
              ),
            LibraryTab.ytmusic => (
                'No saved YT Music tracks',
                'Tracks you play or heart from YouTube Music appear in this list automatically.',
                'Open Home',
              ),
            LibraryTab.soundcloud => (
                'No saved SoundCloud music',
                'Heart any SoundCloud track or mix to pin it into your SoundCloud library.',
                'Open Home',
              ),
            LibraryTab.device => (
                'No device files linked yet',
                'Link a local music folder to list your downloaded MP3, FLAC, and M4A tracks.',
                'Locate Folder',
              ),
            LibraryTab.radio => (
                'No saved radio stations',
                'Heart any live radio broadcast while tuned in to keep it pinned here.',
                'Open Radio Tuner',
              ),
            LibraryTab.playlists => (
                'No playlists yet',
                'Your playlists grow automatically as you like songs and link local folders.',
                'Open Home',
              ),
          };

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final fg = SoundLabMinimalPalette.primaryText(context);
    final muted = SoundLabMinimalPalette.subtleText(context);
    final hairline = SoundLabMinimalPalette.hairline(context);

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: isDark
            ? const Color(0xFF0E0F12)
            : SoundLabMinimalPalette.capsuleFill(context),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: hairline, width: 0.7),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: context.text.titleSmall?.copyWith(
                    color: fg,
                    fontWeight: FontWeight.w800,
                    fontSize: 15,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  message,
                  style: context.text.bodySmall?.copyWith(
                    color: muted,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 12),
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: activeMood != null ? onClearMood : onPrimaryAction,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 15,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: isDark ? const Color(0xFFF2F3F5) : fg,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      ctaLabel,
                      style: context.text.bodySmall?.copyWith(
                        color: isDark ? const Color(0xFF0A0B0E) : Colors.white,
                        fontWeight: FontWeight.w800,
                        fontSize: 12,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _MoodGrid extends StatelessWidget {
  const _MoodGrid({
    required this.moods,
    required this.selectedMood,
    required this.reduceMotion,
    required this.onToggleMood,
    super.key,
  });

  final List<_MoodSpec> moods;
  final String? selectedMood;
  final bool reduceMotion;
  final ValueChanged<String> onToggleMood;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        const gap = 10.0;
        final width = constraints.maxWidth;
        final largeText = MediaQuery.textScalerOf(context).scale(17) > 23;
        final columns = width < 280 || (largeText && width < 480)
            ? 1
            : width >= 600
                ? 3
                : 2;
        final cardWidth = (width - (columns - 1) * gap) / columns;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final mood in moods)
              SizedBox(
                key: Key('mood_card_${mood.motif.name}'),
                width: cardWidth,
                height: (cardWidth * 0.61).clamp(100.0, 230.0),
                child: _EditorialMoodCard(
                  spec: mood,
                  selected: selectedMood == mood.title,
                  reduceMotion: reduceMotion,
                  onTap: () => onToggleMood(mood.title),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _EditorialMoodCard extends StatefulWidget {
  const _EditorialMoodCard({
    required this.spec,
    required this.selected,
    required this.reduceMotion,
    required this.onTap,
  });

  final _MoodSpec spec;
  final bool selected;
  final bool reduceMotion;
  final VoidCallback onTap;

  @override
  State<_EditorialMoodCard> createState() => _EditorialMoodCardState();
}

class _EditorialMoodCardState extends State<_EditorialMoodCard> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final spec = widget.spec;
    // Keep the subject above the caption when cropping the original posters.
    final alignment = switch (spec.motif) {
      _MoodMotif.lateNight => Alignment.bottomCenter,
      _MoodMotif.manilaFm => const Alignment(0, 0.72),
      _MoodMotif.electronic => const Alignment(0, 0.52),
      _MoodMotif.cityPop => const Alignment(0, 0.24),
      _ => Alignment.centerRight,
    };
    return Semantics(
      selected: widget.selected,
      button: true,
      child: AnimatedScale(
        scale: _pressed && !widget.reduceMotion ? 0.966 : 1,
        duration: widget.reduceMotion
            ? Duration.zero
            : const Duration(milliseconds: 150),
        curve: Curves.easeOutCubic,
        child: Material(
          color: spec.accent,
          borderRadius: BorderRadius.circular(13),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: widget.onTap,
            onHighlightChanged: (value) => setState(() => _pressed = value),
            child: Stack(
              fit: StackFit.expand,
              children: [
                Transform.flip(
                  flipX: spec.motif == _MoodMotif.lateNight ||
                      spec.motif == _MoodMotif.manilaFm,
                  child: Image.asset(
                    spec.artworkAsset,
                    fit: BoxFit.cover,
                    alignment: alignment,
                    excludeFromSemantics: true,
                    errorBuilder: (_, __, ___) =>
                        ColoredBox(color: spec.accent),
                  ),
                ),
                DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.bottomLeft,
                      end: Alignment.topRight,
                      colors: [
                        spec.accent,
                        spec.accent.withAlpha(195),
                        spec.accent.withAlpha(12),
                      ],
                      stops: const [0, 0.35, 0.88],
                    ),
                  ),
                ),
                const DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Colors.transparent, Color(0x99000000)],
                      stops: [0.38, 1],
                    ),
                  ),
                ),
                Align(
                  alignment: Alignment.bottomLeft,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(12, 8, 10, 11),
                    child: Text(
                      spec.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: context.text.titleMedium?.copyWith(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.45,
                        height: 1.08,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
                if (widget.selected)
                  const Positioned(
                    left: 10,
                    top: 8,
                    child: Icon(
                      Icons.check_rounded,
                      size: 24,
                      color: Colors.white,
                      shadows: [Shadow(blurRadius: 5, color: Colors.black54)],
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

class _LocalVaultHeaderButton extends StatelessWidget {
  const _LocalVaultHeaderButton({
    required this.hasActiveVaultFilter,
    required this.onTap,
    super.key,
  });

  final bool hasActiveVaultFilter;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return CollectionAction(
      label: 'Audio Vault (Crate)',
      icon: Icons.tune_rounded,
      active: hasActiveVaultFilter,
      onPressed: onTap,
    );
  }
}
