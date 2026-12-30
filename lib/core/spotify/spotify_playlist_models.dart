import 'dart:convert';

import '../models/media_track.dart';

/// Origin music service for an imported or synced playlist inside Library.
enum PlaylistImportSource {
  spotify(
    id: 'spotify',
    label: 'Spotify',
    shortLabel: 'SPOTIFY',
    detailHeaderLabel: 'SPOTIFY PLAYLIST',
    hintUrl: 'https://open.spotify.com/playlist/37i9dQZF1DX...',
  ),
  tidal(
    id: 'tidal',
    label: 'Tidal',
    shortLabel: 'TIDAL',
    detailHeaderLabel: 'TIDAL PLAYLIST',
    hintUrl: 'https://tidal.com/browse/playlist/xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx',
  ),
  youtubeMusic(
    id: 'youtube_music',
    label: 'YouTube Music',
    shortLabel: 'YOUTUBE',
    detailHeaderLabel: 'YOUTUBE MUSIC PLAYLIST',
    hintUrl: 'https://music.youtube.com/playlist?list=PL...',
  ),
  deezer(
    id: 'deezer',
    label: 'Deezer',
    shortLabel: 'DEEZER',
    detailHeaderLabel: 'DEEZER PLAYLIST',
    hintUrl: 'https://www.deezer.com/playlist/908622995',
  ),
  appleMusic(
    id: 'apple_music',
    label: 'Apple Music',
    shortLabel: 'APPLE',
    detailHeaderLabel: 'APPLE MUSIC PLAYLIST',
    hintUrl: 'https://music.apple.com/us/playlist/todays-hits/pl.f4d106fed2bd41149aaacabb233eb5eb',
  ),
  soundcloud(
    id: 'soundcloud',
    label: 'SoundCloud',
    shortLabel: 'SC',
    detailHeaderLabel: 'SOUNDCLOUD PLAYLIST',
    hintUrl: 'https://soundcloud.com/artist/sets/my-playlist',
  ),
  qobuz(
    id: 'qobuz',
    label: 'Qobuz',
    shortLabel: 'QOBUZ',
    detailHeaderLabel: 'QOBUZ PLAYLIST',
    hintUrl: 'https://open.qobuz.com/playlist/1234567',
  ),
  tracklist(
    id: 'tracklist',
    label: 'Tracklist / M3U',
    shortLabel: 'M3U',
    detailHeaderLabel: 'IMPORTED TRACKLIST',
    hintUrl: 'Daft Punk - Instant Crush\nThe Weeknd - Blinding Lights\n#EXTM3U also supported',
  );

  const PlaylistImportSource({
    required this.id,
    required this.label,
    required this.shortLabel,
    required this.detailHeaderLabel,
    required this.hintUrl,
  });

  final String id;
  final String label;
  final String shortLabel;
  final String detailHeaderLabel;
  final String hintUrl;

  static PlaylistImportSource fromId(String? raw) {
    final normalized = (raw ?? '').trim().toLowerCase();
    for (final value in values) {
      if (value.id == normalized) return value;
    }
    return PlaylistImportSource.spotify;
  }
}

/// A synced or imported external playlist stored inside Skift Library
/// (Spotify OAuth/link, Tidal, YouTube Music, Deezer, Apple Music, SoundCloud,
/// Qobuz, or pasted M3U/tracklist).
class SpotifySyncedPlaylist {
  const SpotifySyncedPlaylist({
    required this.id,
    required this.name,
    required this.tracks,
    this.description = '',
    this.imageUrl = '',
    this.ownerName = '',
    this.totalTracks = 0,
    this.isPublic = false,
    this.isCollaborative = false,
    this.isLikedSongsCollection = false,
    this.snapshotId = '',
    this.source = PlaylistImportSource.spotify,
    this.sourceUrl = '',
    this.isPinned = false,
  });

  final String id;
  final String name;
  final String description;
  final String imageUrl;
  final String ownerName;
  final int totalTracks;
  final bool isPublic;
  final bool isCollaborative;
  final bool isLikedSongsCollection;
  final String snapshotId;
  final PlaylistImportSource source;
  final String sourceUrl;
  final bool isPinned;
  final List<MediaTrack> tracks;

  SpotifySyncedPlaylist copyWith({
    String? name,
    String? description,
    String? imageUrl,
    String? ownerName,
    int? totalTracks,
    bool? isPublic,
    bool? isCollaborative,
    bool? isLikedSongsCollection,
    String? snapshotId,
    PlaylistImportSource? source,
    String? sourceUrl,
    bool? isPinned,
    List<MediaTrack>? tracks,
  }) {
    return SpotifySyncedPlaylist(
      id: id,
      name: name ?? this.name,
      description: description ?? this.description,
      imageUrl: imageUrl ?? this.imageUrl,
      ownerName: ownerName ?? this.ownerName,
      totalTracks: totalTracks ?? this.totalTracks,
      isPublic: isPublic ?? this.isPublic,
      isCollaborative: isCollaborative ?? this.isCollaborative,
      isLikedSongsCollection:
          isLikedSongsCollection ?? this.isLikedSongsCollection,
      snapshotId: snapshotId ?? this.snapshotId,
      source: source ?? this.source,
      sourceUrl: sourceUrl ?? this.sourceUrl,
      isPinned: isPinned ?? this.isPinned,
      tracks: tracks != null ? List<MediaTrack>.unmodifiable(tracks) : this.tracks,
    );
  }

  int get effectiveTrackCount =>
      tracks.isNotEmpty ? tracks.length : totalTracks;

  String get subtitle {
    final count = effectiveTrackCount;
    final countLabel = '$count ${count == 1 ? 'track' : 'tracks'}';
    if (isLikedSongsCollection) {
      return 'Spotify · $countLabel';
    }
    final cleanedOwner = ownerName.trim();
    if (source == PlaylistImportSource.spotify) {
      if (cleanedOwner.isNotEmpty) {
        return '$cleanedOwner · $countLabel';
      }
      return 'Spotify · $countLabel';
    }
    if (cleanedOwner.isNotEmpty &&
        cleanedOwner.toLowerCase() != source.label.toLowerCase()) {
      return '${source.label} · $cleanedOwner · $countLabel';
    }
    return '${source.label} · $countLabel';
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'name': name,
        'description': description,
        'imageUrl': imageUrl,
        'ownerName': ownerName,
        'totalTracks': totalTracks,
        'isPublic': isPublic,
        'isCollaborative': isCollaborative,
        'isLikedSongsCollection': isLikedSongsCollection,
        'snapshotId': snapshotId,
        'source': source.id,
        'sourceUrl': sourceUrl,
        'isPinned': isPinned,
        'tracks': tracks.map((t) => t.toJson()).toList(growable: false),
      };

  static SpotifySyncedPlaylist? tryFromJson(dynamic raw) {
    if (raw is! Map) return null;
    final id = (raw['id'] ?? '').toString().trim();
    final name = (raw['name'] ?? '').toString().trim();
    if (id.isEmpty || name.isEmpty) return null;

    final rawTracks = raw['tracks'];
    final tracks = <MediaTrack>[];
    if (rawTracks is List) {
      for (final item in rawTracks) {
        if (item is Map) {
          final parsed = MediaTrack.tryFromJson(
            Map<String, dynamic>.from(item),
          );
          if (parsed != null) tracks.add(parsed);
        }
      }
    }

    return SpotifySyncedPlaylist(
      id: id,
      name: name,
      description: (raw['description'] ?? '').toString().trim(),
      imageUrl: (raw['imageUrl'] ?? raw['cover_url'] ?? '').toString().trim(),
      ownerName: (raw['ownerName'] ?? '').toString().trim(),
      totalTracks: int.tryParse((raw['totalTracks'] ?? '').toString()) ??
          tracks.length,
      isPublic: raw['isPublic'] == true,
      isCollaborative: raw['isCollaborative'] == true,
      isLikedSongsCollection: raw['isLikedSongsCollection'] == true,
      snapshotId: (raw['snapshotId'] ?? '').toString().trim(),
      source: PlaylistImportSource.fromId(raw['source']?.toString()),
      sourceUrl: (raw['sourceUrl'] ?? '').toString().trim(),
      isPinned: raw['isPinned'] == true,
      tracks: List<MediaTrack>.unmodifiable(tracks),
    );
  }
}

/// Live state of the user's Spotify playlist sync inside Skift.
class SpotifySyncState {
  const SpotifySyncState({
    this.playlists = const <SpotifySyncedPlaylist>[],
    this.isSyncing = false,
    this.isHydrated = false,
    this.syncedPlaylistCount = 0,
    this.totalPlaylistCount = 0,
    this.lastSyncedAt,
    this.syncedForUserId,
    this.errorMessage,
    this.statusMessage,
    this.isWebSessionConnected = false,
  });

  final List<SpotifySyncedPlaylist> playlists;
  final bool isSyncing;
  final bool isHydrated;
  final int syncedPlaylistCount;
  final int totalPlaylistCount;
  final DateTime? lastSyncedAt;
  final String? syncedForUserId;
  final String? errorMessage;
  final String? statusMessage;
  final bool isWebSessionConnected;

  int get totalTracks {
    var total = 0;
    for (final pl in playlists) {
      total += pl.effectiveTrackCount;
    }
    return total;
  }

  bool get hasPlaylists => playlists.isNotEmpty;

  SpotifySyncState copyWith({
    List<SpotifySyncedPlaylist>? playlists,
    bool? isSyncing,
    bool? isHydrated,
    int? syncedPlaylistCount,
    int? totalPlaylistCount,
    DateTime? lastSyncedAt,
    bool clearLastSyncedAt = false,
    String? syncedForUserId,
    bool clearSyncedForUserId = false,
    String? errorMessage,
    bool clearError = false,
    String? statusMessage,
    bool clearStatus = false,
    bool? isWebSessionConnected,
  }) {
    return SpotifySyncState(
      playlists: playlists ?? this.playlists,
      isSyncing: isSyncing ?? this.isSyncing,
      isHydrated: isHydrated ?? this.isHydrated,
      syncedPlaylistCount: syncedPlaylistCount ?? this.syncedPlaylistCount,
      totalPlaylistCount: totalPlaylistCount ?? this.totalPlaylistCount,
      lastSyncedAt:
          clearLastSyncedAt ? null : (lastSyncedAt ?? this.lastSyncedAt),
      syncedForUserId: clearSyncedForUserId
          ? null
          : (syncedForUserId ?? this.syncedForUserId),
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      statusMessage: clearStatus ? null : (statusMessage ?? this.statusMessage),
      isWebSessionConnected:
          isWebSessionConnected ?? this.isWebSessionConnected,
    );
  }

  String encodeCache() => jsonEncode(<String, dynamic>{
        'syncedForUserId': syncedForUserId,
        'lastSyncedAt': lastSyncedAt?.toUtc().toIso8601String(),
        'playlists': playlists.map((p) => p.toJson()).toList(growable: false),
      });

  static SpotifySyncState decodeCache(String raw) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) {
        return const SpotifySyncState(isHydrated: true);
      }
      final rawPlaylists = decoded['playlists'];
      final playlists = <SpotifySyncedPlaylist>[];
      if (rawPlaylists is List) {
        for (final item in rawPlaylists) {
          final parsed = SpotifySyncedPlaylist.tryFromJson(item);
          if (parsed != null) playlists.add(parsed);
        }
      }
      return SpotifySyncState(
        playlists: List<SpotifySyncedPlaylist>.unmodifiable(playlists),
        isHydrated: true,
        syncedPlaylistCount: playlists.length,
        totalPlaylistCount: playlists.length,
        syncedForUserId: (decoded['syncedForUserId'] ?? '').toString().trim().isEmpty
            ? null
            : decoded['syncedForUserId'].toString().trim(),
        lastSyncedAt:
            DateTime.tryParse((decoded['lastSyncedAt'] ?? '').toString()),
      );
    } catch (_) {
      return const SpotifySyncState(isHydrated: true);
    }
  }
}
