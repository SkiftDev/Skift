import 'media_track.dart';

/// Primary online music catalog powering the Home experience.
enum PreferredSoundSource {
  ytMusic(
    storageKey: 'yt_music',
    label: 'YT Music',
    displayName: 'YouTube Music',
    tagline: 'Official releases, albums & video',
    svgAsset: 'assets/icons/yt_music.svg',
  ),
  soundCloud(
    storageKey: 'soundcloud',
    label: 'SoundCloud',
    displayName: 'SoundCloud',
    tagline: 'Indie, remixes, streams & charts',
    svgAsset: 'assets/icons/soundcloud.svg',
  );

  const PreferredSoundSource({
    required this.storageKey,
    required this.label,
    required this.displayName,
    required this.tagline,
    required this.svgAsset,
  });

  final String storageKey;
  final String label;
  final String displayName;
  final String tagline;
  final String svgAsset;

  static PreferredSoundSource fromStorageKey(String? raw) {
    if (raw == PreferredSoundSource.soundCloud.storageKey) {
      return PreferredSoundSource.soundCloud;
    }
    return PreferredSoundSource.ytMusic;
  }
}

/// Mood / activity filter chip returned by YouTube Music's `FEmusic_home`
/// `chipCloudRenderer` (e.g., Energize, Relax, Workout, Commute, Focus).
class YtmHomeChip {
  const YtmHomeChip({
    required this.label,
    required this.params,
  });

  final String label;
  final String params;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'label': label,
        'params': params,
      };

  static YtmHomeChip? tryFromJson(Map<String, dynamic> json) {
    final label = (json['label'] ?? '').toString().trim();
    final params = (json['params'] ?? '').toString().trim();
    if (label.isEmpty || params.isEmpty) return null;
    return YtmHomeChip(label: label, params: params);
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is YtmHomeChip && label == other.label && params == other.params;

  @override
  int get hashCode => Object.hash(label, params);
}

/// Content kind of an item inside a YouTube Music Home shelf.
enum YtmHomeItemKind {
  song,
  video,
  album,
  playlist,
  artist;

  static YtmHomeItemKind fromName(String? raw) {
    for (final v in values) {
      if (v.name == raw) return v;
    }
    return YtmHomeItemKind.song;
  }
}

/// Layout style of a YouTube Music Home shelf.
enum YtmShelfLayout {
  /// Standard horizontal card carousel (albums, playlists, videos, artists).
  carousel,

  /// YouTube Music's iconic 4-row-per-column swipeable song list (Quick picks / Song mixes).
  quickPicksColumns;

  static YtmShelfLayout fromName(String? raw) {
    if (raw == quickPicksColumns.name) return quickPicksColumns;
    return carousel;
  }
}

/// Rich item inside a YouTube Music Home shelf — supports playable songs/videos
/// as well as browsable albums, community playlists, mixes, and artists.
class YtmHomeCardItem {
  const YtmHomeCardItem({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.artworkUrl,
    required this.kind,
    this.localCoverPath = '',
    this.videoId = '',
    this.browseId = '',
    this.playlistId = '',
    this.isLandscape = false,
    this.track,
  });

  final String id;
  final String title;
  final String subtitle;
  final String artworkUrl;
  final String localCoverPath;
  final YtmHomeItemKind kind;
  final String videoId;
  final String browseId;
  final String playlistId;
  final bool isLandscape;
  final MediaTrack? track;

  String get effectiveLocalCoverPath {
    final direct = localCoverPath.trim();
    if (direct.isNotEmpty) return direct;
    return track?.localCoverPath.trim() ?? '';
  }

  bool get isPlayableTrack =>
      (kind == YtmHomeItemKind.song || kind == YtmHomeItemKind.video) &&
      (track != null || videoId.isNotEmpty);

  bool get isBrowsableCollection =>
      kind == YtmHomeItemKind.album ||
      kind == YtmHomeItemKind.playlist ||
      kind == YtmHomeItemKind.artist;

  String get badgeLabel => switch (kind) {
        YtmHomeItemKind.album => 'ALBUM',
        YtmHomeItemKind.playlist => 'PLAYLIST',
        YtmHomeItemKind.artist => 'ARTIST',
        YtmHomeItemKind.video => 'VIDEO',
        YtmHomeItemKind.song => 'SONG',
      };

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'title': title,
        'subtitle': subtitle,
        'artworkUrl': artworkUrl,
        if (localCoverPath.isNotEmpty) 'localCoverPath': localCoverPath,
        'kind': kind.name,
        if (videoId.isNotEmpty) 'videoId': videoId,
        if (browseId.isNotEmpty) 'browseId': browseId,
        if (playlistId.isNotEmpty) 'playlistId': playlistId,
        if (isLandscape) 'isLandscape': true,
        if (track != null) 'track': track!.toJson(),
      };

  static YtmHomeCardItem? tryFromJson(Map<String, dynamic> json) {
    final id = (json['id'] ?? '').toString().trim();
    final title = (json['title'] ?? '').toString().trim();
    if (id.isEmpty || title.isEmpty) return null;
    MediaTrack? parsedTrack;
    final rawTrack = json['track'];
    if (rawTrack is Map<String, dynamic>) {
      parsedTrack = MediaTrack.tryFromJson(rawTrack);
    } else if (rawTrack is Map) {
      parsedTrack = MediaTrack.tryFromJson(Map<String, dynamic>.from(rawTrack));
    }
    return YtmHomeCardItem(
      id: id,
      title: title,
      subtitle: (json['subtitle'] ?? '').toString().trim(),
      artworkUrl: (json['artworkUrl'] ?? '').toString().trim(),
      localCoverPath: (json['localCoverPath'] ?? '').toString().trim(),
      kind: YtmHomeItemKind.fromName(json['kind']?.toString()),
      videoId: (json['videoId'] ?? '').toString().trim(),
      browseId: (json['browseId'] ?? '').toString().trim(),
      playlistId: (json['playlistId'] ?? '').toString().trim(),
      isLandscape: json['isLandscape'] == true,
      track: parsedTrack,
    );
  }
}

/// Paginated response from YouTube Music's `FEmusic_home` browse endpoint.
class YtmHomeFeedPage {
  const YtmHomeFeedPage({
    this.chips = const <YtmHomeChip>[],
    this.shelves = const <MusicShelf>[],
    this.continuationToken,
    this.visitorData = '',
  });

  final List<YtmHomeChip> chips;
  final List<MusicShelf> shelves;
  final String? continuationToken;
  final String visitorData;

  bool get hasMore =>
      continuationToken != null && continuationToken!.trim().isNotEmpty;
}

class MusicShelf {
  const MusicShelf({
    required this.title,
    required this.subtitle,
    required this.tracks,
    this.items = const <YtmHomeCardItem>[],
    this.layout = YtmShelfLayout.carousel,
    this.moreBrowseId = '',
  });

  final String title;
  final String subtitle;
  final List<MediaTrack> tracks;
  final List<YtmHomeCardItem> items;
  final YtmShelfLayout layout;
  final String moreBrowseId;

  bool get hasContent => tracks.isNotEmpty || items.isNotEmpty;

  factory MusicShelf.fromYtmShelfJson(Map<String, dynamic> json) {
    final rawItems = json['items'] ?? json['tracks'] ?? const <dynamic>[];
    final tracks = <MediaTrack>[];
    if (rawItems is List) {
      for (final raw in rawItems) {
        if (raw is Map<String, dynamic>) {
          final vid = (raw['videoId'] ?? raw['providerId'] ?? '').toString();
          if (vid.isNotEmpty) {
            tracks.add(MediaTrack.fromYtmJson(raw));
          }
        }
      }
    }
    return MusicShelf(
      title: (json['title'] ?? 'Discover').toString().trim(),
      subtitle: (json['subtitle'] ?? 'YouTube Music').toString().trim(),
      tracks: tracks,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'title': title,
      'subtitle': subtitle,
      'tracks': tracks.map((t) => t.toJson()).toList(growable: false),
      if (items.isNotEmpty)
        'items': items.map((i) => i.toJson()).toList(growable: false),
      if (layout != YtmShelfLayout.carousel) 'layout': layout.name,
      if (moreBrowseId.isNotEmpty) 'moreBrowseId': moreBrowseId,
    };
  }

  static MusicShelf? tryFromJson(Map<String, dynamic> json) {
    final rawTracks = json['tracks'];
    final parsed = <MediaTrack>[];
    if (rawTracks is List) {
      for (final raw in rawTracks) {
        if (raw is Map<String, dynamic>) {
          final track = MediaTrack.tryFromJson(raw);
          if (track != null) parsed.add(track);
        } else if (raw is Map) {
          final track = MediaTrack.tryFromJson(Map<String, dynamic>.from(raw));
          if (track != null) parsed.add(track);
        }
      }
    }
    final rawItems = json['items'];
    final parsedItems = <YtmHomeCardItem>[];
    if (rawItems is List) {
      for (final raw in rawItems) {
        if (raw is Map<String, dynamic>) {
          final item = YtmHomeCardItem.tryFromJson(raw);
          if (item != null) parsedItems.add(item);
        } else if (raw is Map) {
          final item =
              YtmHomeCardItem.tryFromJson(Map<String, dynamic>.from(raw));
          if (item != null) parsedItems.add(item);
        }
      }
    }
    if (parsed.isEmpty && parsedItems.isEmpty) return null;
    final rawTitle = (json['title'] ?? 'Discover').toString().trim();
    final rawSubtitle = (json['subtitle'] ?? '').toString().trim();
    return MusicShelf(
      title: rawTitle.isNotEmpty ? rawTitle : 'Discover',
      subtitle: rawSubtitle,
      tracks: parsed,
      items: parsedItems,
      layout: YtmShelfLayout.fromName(json['layout']?.toString()),
      moreBrowseId: (json['moreBrowseId'] ?? '').toString().trim(),
    );
  }
}

class PulseFeedData {
  const PulseFeedData({
    required this.ytmShelves,
    required this.soundCloudTrending,
    required this.serverVaultTracks,
    required this.isFromLiveServer,
    this.isOffline = false,
    this.statusBanner,
    this.personalized = false,
    this.tasteSummary = '',
    this.listenAgainTracks = const [],
    this.source = PreferredSoundSource.ytMusic,
    this.soundCloudShelves = const [],
    this.ytmHomeChips = const [],
    this.ytmContinuationToken,
    this.ytmVisitorData = '',
  });

  const PulseFeedData.offline({
    String? message,
    this.source = PreferredSoundSource.ytMusic,
  })  : ytmShelves = const [],
        soundCloudTrending = const [],
        soundCloudShelves = const [],
        serverVaultTracks = const [],
        isFromLiveServer = false,
        isOffline = true,
        personalized = false,
        tasteSummary = '',
        listenAgainTracks = const [],
        ytmHomeChips = const [],
        ytmContinuationToken = null,
        ytmVisitorData = '',
        statusBanner = message ??
            'You appear to be offline. Connect to stream online catalogs or play your Local Music Library.';

  final List<MusicShelf> ytmShelves;
  final List<MediaTrack> soundCloudTrending;
  final List<MusicShelf> soundCloudShelves;
  final List<MediaTrack> serverVaultTracks;
  final bool isFromLiveServer;
  final bool isOffline;
  final String? statusBanner;
  final bool personalized;
  final String tasteSummary;
  final List<MediaTrack> listenAgainTracks;
  final PreferredSoundSource source;
  final List<YtmHomeChip> ytmHomeChips;
  final String? ytmContinuationToken;
  final String ytmVisitorData;

  bool get isEmpty =>
      ytmShelves.every((s) => !s.hasContent) &&
      soundCloudTrending.isEmpty &&
      soundCloudShelves.every((s) => !s.hasContent) &&
      serverVaultTracks.isEmpty;

  MediaTrack? get featuredTrack {
    if (source == PreferredSoundSource.soundCloud) {
      if (soundCloudTrending.isNotEmpty) return soundCloudTrending.first;
      for (final shelf in soundCloudShelves) {
        if (shelf.tracks.isNotEmpty) return shelf.tracks.first;
      }
    }
    for (final shelf in ytmShelves) {
      if (shelf.tracks.isNotEmpty) return shelf.tracks.first;
    }
    if (soundCloudTrending.isNotEmpty) return soundCloudTrending.first;
    if (serverVaultTracks.isNotEmpty) return serverVaultTracks.first;
    return null;
  }

  Map<String, dynamic> toCacheJson({int? savedAtMs}) {
    return <String, dynamic>{
      'v': 1,
      'savedAtMs': savedAtMs ?? DateTime.now().millisecondsSinceEpoch,
      'source': source.storageKey,
      'personalized': personalized,
      'tasteSummary': tasteSummary,
      'ytmShelves': ytmShelves.map((s) => s.toJson()).toList(growable: false),
      'soundCloudTrending':
          soundCloudTrending.map((t) => t.toJson()).toList(growable: false),
      'soundCloudShelves':
          soundCloudShelves.map((s) => s.toJson()).toList(growable: false),
      'serverVaultTracks':
          serverVaultTracks.map((t) => t.toJson()).toList(growable: false),
      'listenAgainTracks':
          listenAgainTracks.map((t) => t.toJson()).toList(growable: false),
      if (ytmHomeChips.isNotEmpty)
        'ytmHomeChips':
            ytmHomeChips.map((c) => c.toJson()).toList(growable: false),
    };
  }

  static PulseFeedData? tryFromCacheJson(
    Map<String, dynamic> json, {
    int? maxAgeMs,
    int? nowMs,
  }) {
    final savedAtRaw = json['savedAtMs'];
    final savedAtMs = savedAtRaw is int
        ? savedAtRaw
        : int.tryParse(savedAtRaw?.toString() ?? '') ?? 0;
    if (maxAgeMs != null && maxAgeMs > 0 && savedAtMs > 0) {
      final current = nowMs ?? DateTime.now().millisecondsSinceEpoch;
      if (current - savedAtMs > maxAgeMs) {
        return null;
      }
    }

    List<MusicShelf> parseShelves(dynamic raw) {
      if (raw is! List) return const <MusicShelf>[];
      final out = <MusicShelf>[];
      for (final item in raw) {
        if (item is Map<String, dynamic>) {
          final shelf = MusicShelf.tryFromJson(item);
          if (shelf != null) out.add(shelf);
        } else if (item is Map) {
          final shelf = MusicShelf.tryFromJson(Map<String, dynamic>.from(item));
          if (shelf != null) out.add(shelf);
        }
      }
      return out;
    }

    List<MediaTrack> parseTracks(dynamic raw) {
      if (raw is! List) return const <MediaTrack>[];
      final out = <MediaTrack>[];
      for (final item in raw) {
        if (item is Map<String, dynamic>) {
          final track = MediaTrack.tryFromJson(item);
          if (track != null) out.add(track);
        } else if (item is Map) {
          final track = MediaTrack.tryFromJson(Map<String, dynamic>.from(item));
          if (track != null) out.add(track);
        }
      }
      return out;
    }

    List<YtmHomeChip> parseChips(dynamic raw) {
      if (raw is! List) return const <YtmHomeChip>[];
      final out = <YtmHomeChip>[];
      for (final item in raw) {
        if (item is Map<String, dynamic>) {
          final chip = YtmHomeChip.tryFromJson(item);
          if (chip != null) out.add(chip);
        } else if (item is Map) {
          final chip = YtmHomeChip.tryFromJson(Map<String, dynamic>.from(item));
          if (chip != null) out.add(chip);
        }
      }
      return out;
    }

    final source = PreferredSoundSource.fromStorageKey(
      json['source']?.toString(),
    );
    final feed = PulseFeedData(
      ytmShelves: parseShelves(json['ytmShelves']),
      soundCloudTrending: parseTracks(json['soundCloudTrending']),
      soundCloudShelves: parseShelves(json['soundCloudShelves']),
      serverVaultTracks: parseTracks(json['serverVaultTracks']),
      isFromLiveServer: false,
      isOffline: false,
      personalized: json['personalized'] == true,
      tasteSummary: (json['tasteSummary'] ?? '').toString(),
      listenAgainTracks: parseTracks(json['listenAgainTracks']),
      ytmHomeChips: parseChips(json['ytmHomeChips']),
      source: source,
    );

    if (feed.isEmpty) return null;
    return feed;
  }
}
