import '../models/media_track.dart';
import 'local_track_parser.dart';

/// Browse tabs inside Library → Device Files.
enum LocalBrowseMode {
  tracks('Tracks'),
  albums('Albums'),
  artists('Artists'),
  folders('Folders');

  const LocalBrowseMode(this.label);
  final String label;
}

/// Visual layout density for the Tracks browse view.
enum LocalViewLayout {
  list('List'),
  grid('Grid');

  const LocalViewLayout(this.label);
  final String label;
}

/// Sort options for local device tracks.
enum LocalSortOption {
  title('Title', 'A–Z', true),
  artist('Artist', 'Artist', true),
  album('Album', 'Album', true),
  recentlyAdded('Recently Modified', 'Recent', false),
  fileSize('File Size', 'Size', false),
  duration('Duration', 'Length', false),
  quality('Audio Quality', 'Quality', false);

  const LocalSortOption(this.label, this.shortLabel, this.defaultAscending);

  final String label;
  final String shortLabel;
  final bool defaultAscending;
}

/// Smart quick-filter categories for local device files.
enum LocalQuickFilter {
  all('All'),
  lossless('Lossless'),
  highRes('Hi-Res'),
  favorites('Favorites'),
  missingArt('No Cover'),
  recent('Recent');

  const LocalQuickFilter(this.label);
  final String label;
}

/// Rich file-level and technical audio metadata associated with a local track.
class LocalTrackMeta {
  const LocalTrackMeta({
    required this.trackId,
    required this.filePath,
    required this.parentFolder,
    this.rootFolder = '',
    this.format = 'AUDIO',
    this.sizeBytes = 0,
    this.modifiedEpochMs = 0,
    this.sampleRateHz = 0,
    this.bitDepth = 0,
    this.channels = 0,
    this.year = '',
    this.genre = '',
    this.trackNumber = 0,
    this.hasCustomMetadata = false,
    this.coverSource = '',
  });

  final String trackId;
  final String filePath;
  final String parentFolder;
  final String rootFolder;
  final String format;
  final int sizeBytes;
  final int modifiedEpochMs;
  final int sampleRateHz;
  final int bitDepth;
  final int channels;
  final String year;
  final String genre;
  final int trackNumber;
  final bool hasCustomMetadata;
  final String coverSource;

  bool get isLossless =>
      format == 'FLAC' || format == 'WAV' || isLosslessAudioPath(filePath);

  bool get isHighRes =>
      isHighResAudioSpec(sampleRateHz: sampleRateHz, bitDepth: bitDepth);

  String get badgeLabel => isHighRes ? 'HI-RES' : format;

  String get audioSpecLabel => formatAudioSpecLabel(
        format: format,
        sampleRateHz: sampleRateHz,
        bitDepth: bitDepth,
      );

  String get fileName {
    final normalized = filePath.replaceAll('\\', '/');
    final idx = normalized.lastIndexOf('/');
    return idx >= 0 && idx < normalized.length - 1
        ? normalized.substring(idx + 1)
        : normalized;
  }

  String get parentFolderName =>
      parentFolder.isEmpty ? 'Device' : folderDisplayName(parentFolder);

  /// Synthesizes clean fallback metadata for legacy cached tracks or unit tests
  /// where only a [MediaTrack] was seeded.
  factory LocalTrackMeta.fallbackFor(
    MediaTrack track, {
    List<String> linkedFolders = const [],
  }) {
    final path = track.localFilePath;
    final parent = parentDirectoryPath(path);
    final fmt = path.isNotEmpty
        ? localAudioFormatLabel(path)
        : (track.isLosslessAvailable ? 'FLAC' : 'LOCAL');
    final matchedRoot = _matchRootFolder(path, linkedFolders);
    return LocalTrackMeta(
      trackId: track.id,
      filePath: path,
      parentFolder: parent,
      rootFolder: matchedRoot,
      format: fmt,
    );
  }

  LocalTrackMeta copyWith({
    String? parentFolder,
    String? rootFolder,
    String? format,
    int? sizeBytes,
    int? modifiedEpochMs,
    int? sampleRateHz,
    int? bitDepth,
    int? channels,
    String? year,
    String? genre,
    int? trackNumber,
    bool? hasCustomMetadata,
    String? coverSource,
  }) {
    return LocalTrackMeta(
      trackId: trackId,
      filePath: filePath,
      parentFolder: parentFolder ?? this.parentFolder,
      rootFolder: rootFolder ?? this.rootFolder,
      format: format ?? this.format,
      sizeBytes: sizeBytes ?? this.sizeBytes,
      modifiedEpochMs: modifiedEpochMs ?? this.modifiedEpochMs,
      sampleRateHz: sampleRateHz ?? this.sampleRateHz,
      bitDepth: bitDepth ?? this.bitDepth,
      channels: channels ?? this.channels,
      year: year ?? this.year,
      genre: genre ?? this.genre,
      trackNumber: trackNumber ?? this.trackNumber,
      hasCustomMetadata: hasCustomMetadata ?? this.hasCustomMetadata,
      coverSource: coverSource ?? this.coverSource,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'trackId': trackId,
      'filePath': filePath,
      'parentFolder': parentFolder,
      'rootFolder': rootFolder,
      'format': format,
      'sizeBytes': sizeBytes,
      'modifiedEpochMs': modifiedEpochMs,
      'sampleRateHz': sampleRateHz,
      'bitDepth': bitDepth,
      'channels': channels,
      'year': year,
      'genre': genre,
      'trackNumber': trackNumber,
      'hasCustomMetadata': hasCustomMetadata,
      'coverSource': coverSource,
    };
  }

  factory LocalTrackMeta.fromJson(Map<String, dynamic> json) {
    int readInt(Object? v) {
      if (v is int) return v;
      if (v is num) return v.round();
      if (v is String) return int.tryParse(v) ?? 0;
      return 0;
    }

    String readStr(Object? v, [String fallback = '']) {
      if (v == null) return fallback;
      final s = v.toString().trim();
      return s.isEmpty ? fallback : s;
    }

    final filePath = readStr(json['filePath']);
    return LocalTrackMeta(
      trackId: readStr(json['trackId']),
      filePath: filePath,
      parentFolder:
          readStr(json['parentFolder'], parentDirectoryPath(filePath)),
      rootFolder: readStr(json['rootFolder']),
      format: readStr(
        json['format'],
        filePath.isNotEmpty ? localAudioFormatLabel(filePath) : 'AUDIO',
      ),
      sizeBytes: readInt(json['sizeBytes']),
      modifiedEpochMs: readInt(json['modifiedEpochMs']),
      sampleRateHz: readInt(json['sampleRateHz']),
      bitDepth: readInt(json['bitDepth']),
      channels: readInt(json['channels']),
      year: readStr(json['year']),
      genre: readStr(json['genre']),
      trackNumber: readInt(json['trackNumber']),
      hasCustomMetadata: json['hasCustomMetadata'] == true,
      coverSource: readStr(json['coverSource']),
    );
  }
}

/// User-edited app-level tag overrides persisted across folder rescans.
class LocalTrackMetadataOverride {
  const LocalTrackMetadataOverride({
    required this.title,
    required this.artist,
    this.album = '',
    this.genre = '',
    this.year = '',
  });

  final String title;
  final String artist;
  final String album;
  final String genre;
  final String year;

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'title': title,
      'artist': artist,
      'album': album,
      'genre': genre,
      'year': year,
    };
  }

  factory LocalTrackMetadataOverride.fromJson(Map<String, dynamic> json) {
    String s(Object? v) => (v ?? '').toString().trim();
    return LocalTrackMetadataOverride(
      title: s(json['title']),
      artist: s(json['artist']),
      album: s(json['album']),
      genre: s(json['genre']),
      year: s(json['year']),
    );
  }
}

/// Aggregated statistics for the Device Vault Overview Bento.
class LocalLibraryStats {
  const LocalLibraryStats({
    required this.totalTracks,
    required this.uniqueArtists,
    required this.uniqueAlbums,
    required this.uniqueFolders,
    required this.totalBytes,
    required this.totalDurationSec,
    required this.losslessCount,
    required this.highResCount,
    required this.coversCount,
    required this.missingCoversCount,
    required this.formatCounts,
  });

  final int totalTracks;
  final int uniqueArtists;
  final int uniqueAlbums;
  final int uniqueFolders;
  final int totalBytes;
  final int totalDurationSec;
  final int losslessCount;
  final int highResCount;
  final int coversCount;
  final int missingCoversCount;
  final List<MapEntry<String, int>> formatCounts;

  double get coverCoverage =>
      totalTracks <= 0 ? 0.0 : (coversCount / totalTracks).clamp(0.0, 1.0);
}

class LocalAlbumGroup {
  const LocalAlbumGroup({
    required this.key,
    required this.title,
    required this.artist,
    required this.tracks,
    required this.leadTrack,
    required this.totalBytes,
    required this.totalDurationSec,
    required this.losslessCount,
    this.year = '',
  });

  final String key;
  final String title;
  final String artist;
  final List<MediaTrack> tracks;
  final MediaTrack leadTrack;
  final int totalBytes;
  final int totalDurationSec;
  final int losslessCount;
  final String year;

  bool get isLossless => losslessCount > 0;
}

class LocalArtistGroup {
  const LocalArtistGroup({
    required this.key,
    required this.name,
    required this.tracks,
    required this.albumCount,
    required this.leadTrack,
    required this.totalBytes,
    required this.totalDurationSec,
    required this.losslessCount,
  });

  final String key;
  final String name;
  final List<MediaTrack> tracks;
  final int albumCount;
  final MediaTrack leadTrack;
  final int totalBytes;
  final int totalDurationSec;
  final int losslessCount;
}

class LocalFolderGroup {
  const LocalFolderGroup({
    required this.path,
    required this.displayName,
    required this.relativeLabel,
    required this.tracks,
    required this.leadTrack,
    required this.totalBytes,
    required this.totalDurationSec,
    required this.losslessCount,
    required this.formats,
  });

  final String path;
  final String displayName;
  final String relativeLabel;
  final List<MediaTrack> tracks;
  final MediaTrack leadTrack;
  final int totalBytes;
  final int totalDurationSec;
  final int losslessCount;
  final List<String> formats;
}

/// Pure-Dart query, sort, stats, and grouping engine for Local/Device tracks.
class LocalLibraryOrganizer {
  const LocalLibraryOrganizer._();

  static const String untitledAlbumLabel = 'Singles & Loose Tracks';

  static LocalTrackMeta resolveMeta(
    MediaTrack track,
    Map<String, LocalTrackMeta> metaById, {
    List<String> linkedFolders = const [],
  }) {
    return metaById[track.id] ??
        LocalTrackMeta.fallbackFor(track, linkedFolders: linkedFolders);
  }

  static LocalLibraryStats computeStats({
    required List<MediaTrack> tracks,
    required Map<String, LocalTrackMeta> metaById,
    List<String> linkedFolders = const [],
  }) {
    final artists = <String>{};
    final albums = <String>{};
    final folders = <String>{};
    final formats = <String, int>{};

    var totalBytes = 0;
    var totalDurationSec = 0;
    var losslessCount = 0;
    var highResCount = 0;
    var coversCount = 0;

    for (final track in tracks) {
      final meta = resolveMeta(track, metaById, linkedFolders: linkedFolders);
      final cleanArtist = track.artist.trim();
      if (cleanArtist.isNotEmpty) {
        artists.add(cleanArtist.toLowerCase());
      }
      final cleanAlbum = track.album.trim();
      if (cleanAlbum.isNotEmpty) {
        albums.add(cleanAlbum.toLowerCase());
      }
      final folderKey = meta.parentFolder.isNotEmpty
          ? _normalizePathKey(meta.parentFolder)
          : 'device_root';
      folders.add(folderKey);

      final fmt = meta.format.isNotEmpty ? meta.format : 'AUDIO';
      formats[fmt] = (formats[fmt] ?? 0) + 1;

      totalBytes += meta.sizeBytes;
      totalDurationSec += track.durationSec;
      if (meta.isLossless || track.isLosslessAvailable) losslessCount++;
      if (meta.isHighRes) highResCount++;
      if (track.localCoverPath.isNotEmpty) coversCount++;
    }

    final sortedFormats = formats.entries.toList(growable: false)
      ..sort((a, b) {
        final byCount = b.value.compareTo(a.value);
        return byCount != 0 ? byCount : a.key.compareTo(b.key);
      });

    return LocalLibraryStats(
      totalTracks: tracks.length,
      uniqueArtists: artists.length,
      uniqueAlbums: albums.length,
      uniqueFolders: folders.length,
      totalBytes: totalBytes,
      totalDurationSec: totalDurationSec,
      losslessCount: losslessCount,
      highResCount: highResCount,
      coversCount: coversCount,
      missingCoversCount: tracks.length - coversCount,
      formatCounts: sortedFormats,
    );
  }

  /// Counts tracks inside a linked root folder (including subfolders).
  static int countTracksInRootFolder({
    required String rootFolder,
    required List<MediaTrack> tracks,
    required Map<String, LocalTrackMeta> metaById,
  }) {
    final normRoot = _normalizePathKey(rootFolder);
    if (normRoot.isEmpty) return 0;
    var count = 0;
    for (final t in tracks) {
      final meta = metaById[t.id];
      if (meta != null &&
          meta.rootFolder.isNotEmpty &&
          _normalizePathKey(meta.rootFolder) == normRoot) {
        count++;
        continue;
      }
      if (_isPathInsideRoot(t.localFilePath, normRoot)) {
        count++;
      }
    }
    return count;
  }

  static int totalBytesInRootFolder({
    required String rootFolder,
    required List<MediaTrack> tracks,
    required Map<String, LocalTrackMeta> metaById,
  }) {
    final normRoot = _normalizePathKey(rootFolder);
    if (normRoot.isEmpty) return 0;
    var bytes = 0;
    for (final t in tracks) {
      final meta = metaById[t.id];
      final matches = (meta != null &&
              meta.rootFolder.isNotEmpty &&
              _normalizePathKey(meta.rootFolder) == normRoot) ||
          _isPathInsideRoot(t.localFilePath, normRoot);
      if (matches && meta != null) {
        bytes += meta.sizeBytes;
      }
    }
    return bytes;
  }

  /// Filters and sorts local tracks according to active query, folder scope,
  /// smart quick filter, codec format filter, favorites set, and sort mode.
  static List<MediaTrack> filterAndSortTracks({
    required List<MediaTrack> tracks,
    required Map<String, LocalTrackMeta> metaById,
    List<String> linkedFolders = const [],
    String query = '',
    String? folderScopePath,
    LocalQuickFilter quickFilter = LocalQuickFilter.all,
    String? formatFilter,
    Set<String> favoriteIds = const {},
    LocalSortOption sortOption = LocalSortOption.title,
    bool sortAscending = true,
  }) {
    final cleanQuery = query.trim().toLowerCase();
    final normScope =
        folderScopePath != null ? _normalizePathKey(folderScopePath) : '';
    final cleanFmt = formatFilter?.trim().toUpperCase() ?? '';

    final filtered = <MediaTrack>[];
    for (final track in tracks) {
      final meta = resolveMeta(track, metaById, linkedFolders: linkedFolders);

      // Folder scope filter
      if (normScope.isNotEmpty) {
        final matchesRoot = meta.rootFolder.isNotEmpty &&
            _normalizePathKey(meta.rootFolder) == normScope;
        final matchesPath = _isPathInsideRoot(track.localFilePath, normScope);
        if (!matchesRoot && !matchesPath) continue;
      }

      // Format filter (e.g. FLAC, MP3, M4A)
      if (cleanFmt.isNotEmpty && meta.format.toUpperCase() != cleanFmt) {
        continue;
      }

      // Smart quick filter
      switch (quickFilter) {
        case LocalQuickFilter.all:
        case LocalQuickFilter.recent:
          break;
        case LocalQuickFilter.lossless:
          if (!meta.isLossless && !track.isLosslessAvailable) continue;
        case LocalQuickFilter.highRes:
          if (!meta.isHighRes) continue;
        case LocalQuickFilter.favorites:
          if (!favoriteIds.contains(track.id)) continue;
        case LocalQuickFilter.missingArt:
          if (track.localCoverPath.isNotEmpty) continue;
      }

      // Multi-field search query
      if (cleanQuery.isNotEmpty) {
        final hay =
            '${track.title} ${track.artist} ${track.album} ${meta.format} ${meta.parentFolderName} ${meta.fileName} ${meta.genre} ${meta.year}'
                .toLowerCase();
        if (!hay.contains(cleanQuery)) continue;
      }

      filtered.add(track);
    }

    final effectiveSort = quickFilter == LocalQuickFilter.recent
        ? LocalSortOption.recentlyAdded
        : sortOption;
    final effectiveAsc =
        quickFilter == LocalQuickFilter.recent ? false : sortAscending;

    filtered.sort((a, b) {
      final ma = resolveMeta(a, metaById, linkedFolders: linkedFolders);
      final mb = resolveMeta(b, metaById, linkedFolders: linkedFolders);

      int cmp;
      switch (effectiveSort) {
        case LocalSortOption.title:
          cmp = a.title.toLowerCase().compareTo(b.title.toLowerCase());
        case LocalSortOption.artist:
          cmp = a.artist.toLowerCase().compareTo(b.artist.toLowerCase());
        case LocalSortOption.album:
          final aa = a.album.isEmpty ? '\uffff' : a.album.toLowerCase();
          final ab = b.album.isEmpty ? '\uffff' : b.album.toLowerCase();
          cmp = aa.compareTo(ab);
          if (cmp == 0 && ma.trackNumber != mb.trackNumber) {
            cmp = ma.trackNumber.compareTo(mb.trackNumber);
          }
        case LocalSortOption.recentlyAdded:
          cmp = ma.modifiedEpochMs.compareTo(mb.modifiedEpochMs);
        case LocalSortOption.fileSize:
          cmp = ma.sizeBytes.compareTo(mb.sizeBytes);
        case LocalSortOption.duration:
          cmp = a.durationSec.compareTo(b.durationSec);
        case LocalSortOption.quality:
          cmp = _qualityRank(a, ma).compareTo(_qualityRank(b, mb));
      }

      if (cmp != 0) {
        return effectiveAsc ? cmp : -cmp;
      }
      return a.title.toLowerCase().compareTo(b.title.toLowerCase());
    });

    return filtered;
  }

  static int _qualityRank(MediaTrack track, LocalTrackMeta meta) {
    if (meta.isHighRes) return 500 + meta.bitDepth * 4 + (meta.sampleRateHz ~/ 1000);
    if (meta.isLossless || track.isLosslessAvailable) return 300;
    return switch (meta.format.toUpperCase()) {
      'OPUS' => 220,
      'M4A' || 'AAC' => 200,
      'OGG' => 180,
      'MP3' => 160,
      _ => 100,
    };
  }

  static List<LocalAlbumGroup> groupByAlbums({
    required List<MediaTrack> tracks,
    required Map<String, LocalTrackMeta> metaById,
    List<String> linkedFolders = const [],
  }) {
    final buckets = <String, List<MediaTrack>>{};
    final displayTitle = <String, String>{};

    for (final track in tracks) {
      final rawAlbum = track.album.trim();
      final title = rawAlbum.isNotEmpty ? rawAlbum : untitledAlbumLabel;
      final key = title.toLowerCase();
      buckets.putIfAbsent(key, () => <MediaTrack>[]).add(track);
      displayTitle.putIfAbsent(key, () => title);
    }

    final groups = <LocalAlbumGroup>[];
    for (final entry in buckets.entries) {
      final items = List<MediaTrack>.from(entry.value)
        ..sort((a, b) {
          final ma = resolveMeta(a, metaById, linkedFolders: linkedFolders);
          final mb = resolveMeta(b, metaById, linkedFolders: linkedFolders);
          if (ma.trackNumber > 0 && mb.trackNumber > 0) {
            final byNum = ma.trackNumber.compareTo(mb.trackNumber);
            if (byNum != 0) return byNum;
          }
          return a.title.toLowerCase().compareTo(b.title.toLowerCase());
        });

      final uniqueArtists = <String>{};
      var totalBytes = 0;
      var totalDuration = 0;
      var losslessCount = 0;
      var year = '';
      MediaTrack? artLead;

      for (final t in items) {
        final m = resolveMeta(t, metaById, linkedFolders: linkedFolders);
        if (t.artist.trim().isNotEmpty) uniqueArtists.add(t.artist.trim());
        totalBytes += m.sizeBytes;
        totalDuration += t.durationSec;
        if (m.isLossless || t.isLosslessAvailable) losslessCount++;
        if (year.isEmpty && m.year.isNotEmpty) year = m.year;
        if (artLead == null && t.localCoverPath.isNotEmpty) artLead = t;
      }

      final artistLabel = uniqueArtists.isEmpty
          ? 'Unknown Artist'
          : (uniqueArtists.length == 1
              ? uniqueArtists.first
              : 'Various Artists');

      groups.add(
        LocalAlbumGroup(
          key: entry.key,
          title: displayTitle[entry.key]!,
          artist: artistLabel,
          tracks: List<MediaTrack>.unmodifiable(items),
          leadTrack: artLead ?? items.first,
          totalBytes: totalBytes,
          totalDurationSec: totalDuration,
          losslessCount: losslessCount,
          year: year,
        ),
      );
    }

    groups.sort((a, b) {
      // Keep "Singles & Loose Tracks" at the bottom when named albums exist
      final aLoose = a.title == untitledAlbumLabel;
      final bLoose = b.title == untitledAlbumLabel;
      if (aLoose != bLoose) return aLoose ? 1 : -1;
      return a.title.toLowerCase().compareTo(b.title.toLowerCase());
    });
    return groups;
  }

  static List<LocalArtistGroup> groupByArtists({
    required List<MediaTrack> tracks,
    required Map<String, LocalTrackMeta> metaById,
    List<String> linkedFolders = const [],
  }) {
    final buckets = <String, List<MediaTrack>>{};
    final displayName = <String, String>{};

    for (final track in tracks) {
      final raw = track.artist.trim();
      final name = raw.isNotEmpty ? raw : 'Unknown Artist';
      final key = name.toLowerCase();
      buckets.putIfAbsent(key, () => <MediaTrack>[]).add(track);
      displayName.putIfAbsent(key, () => name);
    }

    final groups = <LocalArtistGroup>[];
    for (final entry in buckets.entries) {
      final items = List<MediaTrack>.from(entry.value)
        ..sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));
      final albums = <String>{};
      var totalBytes = 0;
      var totalDuration = 0;
      var losslessCount = 0;
      MediaTrack? artLead;

      for (final t in items) {
        final m = resolveMeta(t, metaById, linkedFolders: linkedFolders);
        if (t.album.trim().isNotEmpty) {
          albums.add(t.album.trim().toLowerCase());
        }
        totalBytes += m.sizeBytes;
        totalDuration += t.durationSec;
        if (m.isLossless || t.isLosslessAvailable) losslessCount++;
        if (artLead == null && t.localCoverPath.isNotEmpty) artLead = t;
      }

      groups.add(
        LocalArtistGroup(
          key: entry.key,
          name: displayName[entry.key]!,
          tracks: List<MediaTrack>.unmodifiable(items),
          albumCount: albums.length,
          leadTrack: artLead ?? items.first,
          totalBytes: totalBytes,
          totalDurationSec: totalDuration,
          losslessCount: losslessCount,
        ),
      );
    }

    groups.sort((a, b) {
      final byCount = b.tracks.length.compareTo(a.tracks.length);
      if (byCount != 0) return byCount;
      return a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });
    return groups;
  }

  static List<LocalFolderGroup> groupByFolders({
    required List<MediaTrack> tracks,
    required Map<String, LocalTrackMeta> metaById,
    List<String> linkedFolders = const [],
  }) {
    final buckets = <String, List<MediaTrack>>{};
    final canonicalPath = <String, String>{};

    for (final track in tracks) {
      final meta = resolveMeta(track, metaById, linkedFolders: linkedFolders);
      final folderPath =
          meta.parentFolder.isNotEmpty ? meta.parentFolder : 'Device';
      final key = _normalizePathKey(folderPath);
      buckets.putIfAbsent(key, () => <MediaTrack>[]).add(track);
      canonicalPath.putIfAbsent(key, () => folderPath);
    }

    final groups = <LocalFolderGroup>[];
    for (final entry in buckets.entries) {
      final path = canonicalPath[entry.key]!;
      final items = List<MediaTrack>.from(entry.value)
        ..sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));
      final formatSet = <String>{};
      var totalBytes = 0;
      var totalDuration = 0;
      var losslessCount = 0;
      MediaTrack? artLead;

      for (final t in items) {
        final m = resolveMeta(t, metaById, linkedFolders: linkedFolders);
        if (m.format.isNotEmpty) formatSet.add(m.format);
        totalBytes += m.sizeBytes;
        totalDuration += t.durationSec;
        if (m.isLossless || t.isLosslessAvailable) losslessCount++;
        if (artLead == null && t.localCoverPath.isNotEmpty) artLead = t;
      }

      groups.add(
        LocalFolderGroup(
          path: path,
          displayName: folderDisplayName(path),
          relativeLabel: _relativeFolderBreadcrumb(path, linkedFolders),
          tracks: List<MediaTrack>.unmodifiable(items),
          leadTrack: artLead ?? items.first,
          totalBytes: totalBytes,
          totalDurationSec: totalDuration,
          losslessCount: losslessCount,
          formats: formatSet.toList(growable: false)..sort(),
        ),
      );
    }

    groups.sort(
      (a, b) => a.relativeLabel.toLowerCase().compareTo(
            b.relativeLabel.toLowerCase(),
          ),
    );
    return groups;
  }

  static String _relativeFolderBreadcrumb(
    String folderPath,
    List<String> linkedFolders,
  ) {
    final normFolder = _normalizePathSlashes(folderPath);
    for (final root in linkedFolders) {
      final normRoot = _normalizePathSlashes(root);
      if (normRoot.isEmpty) continue;
      if (normFolder.toLowerCase() == normRoot.toLowerCase()) {
        return folderDisplayName(root);
      }
      final prefix = '$normRoot/';
      if (normFolder.toLowerCase().startsWith(prefix.toLowerCase())) {
        final rel = normFolder.substring(prefix.length);
        return '${folderDisplayName(root)} / ${rel.replaceAll('/', ' / ')}';
      }
    }
    return normFolder;
  }
}

String _normalizePathSlashes(String raw) {
  var s = raw.trim().replaceAll('\\', '/');
  while (s.length > 1 && s.endsWith('/')) {
    s = s.substring(0, s.length - 1);
  }
  return s;
}

String _normalizePathKey(String raw) => _normalizePathSlashes(raw).toLowerCase();

bool _isPathInsideRoot(String filePath, String normalizedRootKey) {
  if (filePath.isEmpty || normalizedRootKey.isEmpty) return false;
  final normFile = _normalizePathKey(filePath);
  return normFile == normalizedRootKey ||
      normFile.startsWith('$normalizedRootKey/');
}

String _matchRootFolder(String filePath, List<String> linkedFolders) {
  String best = '';
  for (final root in linkedFolders) {
    final normRoot = _normalizePathKey(root);
    if (_isPathInsideRoot(filePath, normRoot) && root.length > best.length) {
      best = root;
    }
  }
  return best;
}
