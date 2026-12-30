import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/media_track.dart';
import 'cue_sheet_parser.dart';
import 'local_library_models.dart';
import 'local_track_parser.dart';
import 'private_cover_vault.dart';

const String _kLinkedFoldersKey = 'skift_local_music_folders_v1';
const String _kCachedLocalTracksKey = 'skift_local_music_tracks_v1';
const String _kCachedLocalMetaKey = 'skift_local_music_meta_v1';
const String _kMetadataOverridesKey = 'skift_local_meta_overrides_v1';
const String _kHiddenLocalFilesKey = 'skift_local_hidden_files_v1';
const String _kLastScanEpochKey = 'skift_local_last_scan_v1';

class LocalLibraryState {
  const LocalLibraryState({
    this.folderPaths = const [],
    this.tracks = const [],
    this.trackMetaById = const {},
    this.hiddenFilePaths = const {},
    this.lastScanEpochMs = 0,
    this.isScanning = false,
    this.isSyncingCovers = false,
    this.coversResolved = 0,
    this.coversTotal = 0,
    this.pendingCoverTrackIds = const {},
    this.errorMessage,
    this.permissionDenied = false,
    this.initialized = false,
  });

  final List<String> folderPaths;
  final List<MediaTrack> tracks;
  final Map<String, LocalTrackMeta> trackMetaById;
  final Set<String> hiddenFilePaths;
  final int lastScanEpochMs;
  final bool isScanning;
  final bool isSyncingCovers;
  final int coversResolved;
  final int coversTotal;
  final Set<String> pendingCoverTrackIds;
  final String? errorMessage;
  final bool permissionDenied;
  final bool initialized;

  int get tracksWithCoverCount =>
      tracks.where((t) => t.localCoverPath.isNotEmpty).length;

  LocalTrackMeta metaFor(MediaTrack track) =>
      LocalLibraryOrganizer.resolveMeta(
        track,
        trackMetaById,
        linkedFolders: folderPaths,
      );

  LocalLibraryState copyWith({
    List<String>? folderPaths,
    List<MediaTrack>? tracks,
    Map<String, LocalTrackMeta>? trackMetaById,
    Set<String>? hiddenFilePaths,
    int? lastScanEpochMs,
    bool? isScanning,
    bool? isSyncingCovers,
    int? coversResolved,
    int? coversTotal,
    Set<String>? pendingCoverTrackIds,
    String? errorMessage,
    bool clearError = false,
    bool? permissionDenied,
    bool? initialized,
  }) {
    return LocalLibraryState(
      folderPaths: folderPaths ?? this.folderPaths,
      tracks: tracks ?? this.tracks,
      trackMetaById: trackMetaById ?? this.trackMetaById,
      hiddenFilePaths: hiddenFilePaths ?? this.hiddenFilePaths,
      lastScanEpochMs: lastScanEpochMs ?? this.lastScanEpochMs,
      isScanning: isScanning ?? this.isScanning,
      isSyncingCovers: isSyncingCovers ?? this.isSyncingCovers,
      coversResolved: coversResolved ?? this.coversResolved,
      coversTotal: coversTotal ?? this.coversTotal,
      pendingCoverTrackIds: pendingCoverTrackIds ?? this.pendingCoverTrackIds,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      permissionDenied: permissionDenied ?? this.permissionDenied,
      initialized: initialized ?? this.initialized,
    );
  }
}

/// Manages the user's on-device Local Music Library (folder linking, recursive
/// audio scanning, ID3/filename metadata parsing, and background private cover
/// art auto-downloading).
class LocalLibraryController extends StateNotifier<LocalLibraryState> {
  LocalLibraryController({
    required PrivateCoverVault coverVault,
    void Function(String trackId, String localCoverPath)? onTrackCoverResolved,
    this.readAutoCacheCovers,
  })  : _coverVault = coverVault,
        _onTrackCoverResolved = onTrackCoverResolved,
        super(const LocalLibraryState()) {
    unawaited(_hydrateFromStorage());
  }

  static const int _maxScanDepth = 8;
  static const int _maxTracksPerScan = 5000;
  static const int _coverDownloadConcurrency = 4;
  static const int _headerPeekBytes = 128 * 1024;

  final PrivateCoverVault _coverVault;
  final void Function(String trackId, String localCoverPath)?
      _onTrackCoverResolved;
  final bool Function()? readAutoCacheCovers;

  bool get _autoCacheEnabled => readAutoCacheCovers?.call() ?? true;

  int _coverSyncSeq = 0;
  Map<String, LocalTrackMetadataOverride> _metadataOverrides = const {};

  Future<void> _hydrateFromStorage() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final savedFolders = prefs.getStringList(_kLinkedFoldersKey) ?? const [];
      final rawTracksJson = prefs.getString(_kCachedLocalTracksKey);
      final rawMetaJson = prefs.getString(_kCachedLocalMetaKey);
      final rawOverridesJson = prefs.getString(_kMetadataOverridesKey);
      final savedHidden =
          (prefs.getStringList(_kHiddenLocalFilesKey) ?? const <String>[])
              .map((p) => p.toLowerCase())
              .toSet();
      final savedScanMs = prefs.getInt(_kLastScanEpochKey) ?? 0;

      final overrides = <String, LocalTrackMetadataOverride>{};
      if (rawOverridesJson != null && rawOverridesJson.isNotEmpty) {
        final decoded = jsonDecode(rawOverridesJson);
        if (decoded is Map<String, dynamic>) {
          for (final entry in decoded.entries) {
            if (entry.value is Map<String, dynamic>) {
              overrides[entry.key] = LocalTrackMetadataOverride.fromJson(
                entry.value as Map<String, dynamic>,
              );
            }
          }
        }
      }
      _metadataOverrides = overrides;

      final cachedMeta = <String, LocalTrackMeta>{};
      if (rawMetaJson != null && rawMetaJson.isNotEmpty) {
        final decoded = jsonDecode(rawMetaJson);
        if (decoded is Map<String, dynamic>) {
          for (final entry in decoded.entries) {
            if (entry.value is Map<String, dynamic>) {
              cachedMeta[entry.key] = LocalTrackMeta.fromJson(
                entry.value as Map<String, dynamic>,
              );
            }
          }
        }
      }

      final cachedTracks = <MediaTrack>[];
      if (rawTracksJson != null && rawTracksJson.isNotEmpty) {
        final decoded = jsonDecode(rawTracksJson);
        if (decoded is List) {
          for (final item in decoded) {
            if (item is Map<String, dynamic>) {
              var t = MediaTrack.fromLocalJson(item);
              if (t.localFilePath.isEmpty) continue;
              if (savedHidden.contains(t.localFilePath.toLowerCase())) {
                continue;
              }
              final ov = overrides[t.id];
              if (ov != null) {
                t = t.copyWith(
                  title: ov.title.isNotEmpty ? ov.title : t.title,
                  artist: ov.artist.isNotEmpty ? ov.artist : t.artist,
                  album: ov.album,
                );
              }
              cachedTracks.add(t);
            }
          }
        }
      }

      if (!mounted) return;
      state = state.copyWith(
        folderPaths: savedFolders,
        tracks: cachedTracks,
        trackMetaById: cachedMeta,
        hiddenFilePaths: savedHidden,
        lastScanEpochMs: savedScanMs,
        initialized: true,
      );

      // Re-verify linked folders & resolve any missing private covers quietly.
      if (savedFolders.isNotEmpty && !kIsWeb) {
        if (cachedTracks.isEmpty) {
          unawaited(rescanAllFolders());
        } else if (_autoCacheEnabled) {
          unawaited(syncMissingCovers());
        }
      }
    } catch (_) {
      if (!mounted) return;
      state = state.copyWith(initialized: true);
    }
  }

  Future<void> _persistState() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_kLinkedFoldersKey, state.folderPaths);
      final encoded = jsonEncode(
        state.tracks.map((t) => t.toLocalJson()).toList(growable: false),
      );
      await prefs.setString(_kCachedLocalTracksKey, encoded);
      final encodedMeta = jsonEncode(
        state.trackMetaById.map((k, v) => MapEntry(k, v.toJson())),
      );
      await prefs.setString(_kCachedLocalMetaKey, encodedMeta);
      final encodedOverrides = jsonEncode(
        _metadataOverrides.map((k, v) => MapEntry(k, v.toJson())),
      );
      await prefs.setString(_kMetadataOverridesKey, encodedOverrides);
      await prefs.setStringList(
        _kHiddenLocalFilesKey,
        state.hiddenFilePaths.toList(growable: false),
      );
      await prefs.setInt(_kLastScanEpochKey, state.lastScanEpochMs);
    } catch (_) {}
  }

  /// Requests Android media/storage permission before scanning local folders.
  Future<bool> ensureAudioPermission() async {
    if (kIsWeb) return false;
    if (!Platform.isAndroid) return true;

    try {
      // Android 13+ (API 33+): Permission.audio (READ_MEDIA_AUDIO)
      var audioStatus = await Permission.audio.status;
      if (audioStatus.isGranted) {
        state = state.copyWith(permissionDenied: false);
        return true;
      }

      // Android <=12: Permission.storage (READ_EXTERNAL_STORAGE)
      var storageStatus = await Permission.storage.status;
      if (storageStatus.isGranted) {
        state = state.copyWith(permissionDenied: false);
        return true;
      }

      audioStatus = await Permission.audio.request();
      if (audioStatus.isGranted) {
        state = state.copyWith(permissionDenied: false);
        return true;
      }

      storageStatus = await Permission.storage.request();
      if (storageStatus.isGranted) {
        state = state.copyWith(permissionDenied: false);
        return true;
      }

      state = state.copyWith(
        permissionDenied: true,
        errorMessage:
            'Audio storage permission is needed to read your local music folder.',
      );
      return false;
    } catch (_) {
      // Fall through cleanly if permission_handler is unavailable in tests.
      return true;
    }
  }

  static const MethodChannel _androidFolderChannel =
      MethodChannel('com.skift.app/local_folder');

  /// Opens the native system folder picker so the user can locate their local
  /// music folder (native `ACTION_OPEN_DOCUMENT_TREE` on Android, `file_selector`
  /// on iOS/Desktop).
  Future<void> pickAndAddFolder() async {
    if (kIsWeb) {
      state = state.copyWith(
        errorMessage:
            'Local folder scanning is available on Android, iOS, and Desktop builds.',
      );
      return;
    }

    final granted = await ensureAudioPermission();
    if (!granted) return;

    try {
      String? picked;
      if (Platform.isAndroid) {
        picked = await _androidFolderChannel.invokeMethod<String>(
          'pickDirectory',
        );
      } else {
        picked = await getDirectoryPath(
          confirmButtonText: 'Select music folder',
        );
      }
      if (picked == null || picked.trim().isEmpty) return;
      await addFolderPath(picked.trim());
    } catch (e) {
      if (!mounted) return;
      state = state.copyWith(
        errorMessage: 'Could not open folder picker: $e',
      );
    }
  }

  Future<void> addFolderPath(String rawPath) async {
    if (kIsWeb) return;
    final normalized = rawPath.trim();
    if (normalized.isEmpty) return;

    final granted = await ensureAudioPermission();
    if (!granted) return;

    final dir = Directory(normalized);
    if (!await dir.exists()) {
      if (!mounted) return;
      state = state.copyWith(
        errorMessage: 'Folder not found: $normalized',
      );
      return;
    }

    final existing = [...state.folderPaths];
    if (!existing.contains(normalized)) {
      existing.add(normalized);
    }
    state = state.copyWith(
      folderPaths: existing,
      clearError: true,
      permissionDenied: false,
    );
    await _persistState();
    await rescanAllFolders();
  }

  Future<void> removeFolder(String path) async {
    final nextFolders = state.folderPaths.where((p) => p != path).toList();
    state = state.copyWith(folderPaths: nextFolders, clearError: true);
    if (nextFolders.isEmpty) {
      state = state.copyWith(
        tracks: const [],
        trackMetaById: const {},
        isSyncingCovers: false,
        pendingCoverTrackIds: const {},
        coversResolved: 0,
        coversTotal: 0,
      );
      await _persistState();
      return;
    }
    await _persistState();
    await rescanAllFolders();
  }

  /// Recursively scans every linked music folder, parses ID3/FLAC/WAV/filename
  /// metadata, records file stats, attaches existing privately cached covers
  /// immediately, and triggers background auto-download for any missing covers.
  Future<void> rescanAllFolders() async {
    if (kIsWeb || state.folderPaths.isEmpty) return;
    final granted = await ensureAudioPermission();
    if (!granted) return;

    state = state.copyWith(isScanning: true, clearError: true);

    try {
      final discovered = <({String path, String rootFolder})>[];
      final discoveredCues = <({String path, String rootFolder})>[];
      final seenPaths = <String>{};
      final seenCuePaths = <String>{};
      final hidden = state.hiddenFilePaths;

      Future<void> walk(Directory dir, String rootFolder, int depth) async {
        if (depth > _maxScanDepth ||
            discovered.length >= _maxTracksPerScan) {
          return;
        }
        try {
          await for (final entity in dir.list(followLinks: false)) {
            if (discovered.length >= _maxTracksPerScan) break;
            final name = entity.uri.pathSegments.isNotEmpty
                ? entity.uri.pathSegments
                    .lastWhere((s) => s.isNotEmpty, orElse: () => '')
                : '';
            if (name.startsWith('.')) continue;

            if (entity is Directory) {
              await walk(entity, rootFolder, depth + 1);
            } else if (entity is File &&
                entity.path.toLowerCase().endsWith('.cue')) {
              final lower = entity.path.toLowerCase();
              if (!hidden.contains(lower) && seenCuePaths.add(lower)) {
                discoveredCues.add((path: entity.path, rootFolder: rootFolder));
              }
            } else if (entity is File && isSupportedAudioPath(entity.path)) {
              final canonical = entity.path;
              final lower = canonical.toLowerCase();
              if (hidden.contains(lower)) continue;
              if (seenPaths.add(lower)) {
                discovered.add((path: canonical, rootFolder: rootFolder));
              }
            }
          }
        } catch (_) {
          // Skip unreadable subdirectories cleanly.
        }
      }

      for (final folder in state.folderPaths) {
        final dir = Directory(folder);
        if (await dir.exists()) {
          await walk(dir, folder, 0);
        }
      }

      // Split single-file Hi-Res album rips via discovered .cue sheets first
      // so referenced master files aren't duplicated as monolithic tracks.
      final tracks = <MediaTrack>[];
      final metaMap = <String, LocalTrackMeta>{};
      final cueSplitSourcePathsLower = <String>{};
      for (final cueItem in discoveredCues) {
        final expanded = await _expandCueSheet(
          cueItem.path,
          rootFolder: cueItem.rootFolder,
        );
        if (expanded.tracks.isEmpty) continue;
        cueSplitSourcePathsLower.addAll(expanded.referencedPathsLower);
        tracks.addAll(expanded.tracks);
        metaMap.addAll(expanded.metaById);
      }

      // Build MediaTrack + LocalTrackMeta entries with embedded + filename tags
      for (final item in discovered) {
        if (cueSplitSourcePathsLower.contains(item.path.toLowerCase())) {
          continue;
        }
        final built = await _buildLocalTrack(
          item.path,
          rootFolder: item.rootFolder,
        );
        tracks.add(built.track);
        metaMap[built.track.id] = built.meta;
      }

      tracks.sort(
        (a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()),
      );

      if (!mounted) return;
      state = state.copyWith(
        tracks: tracks,
        trackMetaById: metaMap,
        lastScanEpochMs: DateTime.now().millisecondsSinceEpoch,
        isScanning: false,
        clearError: true,
      );
      await _persistState();

      // Auto-download missing covers privately in the background when enabled.
      if (_autoCacheEnabled) {
        unawaited(syncMissingCovers());
      }
    } catch (e) {
      if (!mounted) return;
      state = state.copyWith(
        isScanning: false,
        errorMessage: 'Folder scan failed: $e',
      );
    }
  }

  /// Fast single-folder rescan that refreshes only tracks inside [folderPath]
  /// while keeping tracks from other linked folders intact.
  Future<void> rescanSingleFolder(String folderPath) async {
    if (kIsWeb || folderPath.trim().isEmpty) return;
    if (!state.folderPaths.contains(folderPath)) {
      await rescanAllFolders();
      return;
    }
    final granted = await ensureAudioPermission();
    if (!granted) return;

    state = state.copyWith(isScanning: true, clearError: true);
    try {
      final normTarget = folderPath.replaceAll('\\', '/').toLowerCase();
      final retainedTracks = <MediaTrack>[];
      final retainedMeta = <String, LocalTrackMeta>{};
      final existingPaths = <String>{};

      for (final track in state.tracks) {
        final meta = state.metaFor(track);
        final normRoot = meta.rootFolder.replaceAll('\\', '/').toLowerCase();
        final normPath = track.localFilePath.replaceAll('\\', '/').toLowerCase();
        final inTarget = normRoot == normTarget ||
            normPath == normTarget ||
            normPath.startsWith('$normTarget/');
        if (!inTarget) {
          retainedTracks.add(track);
          retainedMeta[track.id] = meta;
          existingPaths.add(track.localFilePath.toLowerCase());
        }
      }

      final discovered = <String>[];
      final discoveredCues = <String>[];
      final seenCuePaths = <String>{};
      final hidden = state.hiddenFilePaths;

      Future<void> walk(Directory dir, int depth) async {
        if (depth > _maxScanDepth ||
            retainedTracks.length + discovered.length >= _maxTracksPerScan) {
          return;
        }
        try {
          await for (final entity in dir.list(followLinks: false)) {
            if (retainedTracks.length + discovered.length >= _maxTracksPerScan) {
              break;
            }
            final name = entity.uri.pathSegments.isNotEmpty
                ? entity.uri.pathSegments
                    .lastWhere((s) => s.isNotEmpty, orElse: () => '')
                : '';
            if (name.startsWith('.')) continue;
            if (entity is Directory) {
              await walk(entity, depth + 1);
            } else if (entity is File &&
                entity.path.toLowerCase().endsWith('.cue')) {
              final lower = entity.path.toLowerCase();
              if (!hidden.contains(lower) && seenCuePaths.add(lower)) {
                discoveredCues.add(entity.path);
              }
            } else if (entity is File && isSupportedAudioPath(entity.path)) {
              final lower = entity.path.toLowerCase();
              if (hidden.contains(lower)) continue;
              if (existingPaths.add(lower)) {
                discovered.add(entity.path);
              }
            }
          }
        } catch (_) {}
      }

      final dir = Directory(folderPath);
      if (await dir.exists()) {
        await walk(dir, 0);
      }

      final cueSplitSourcePathsLower = <String>{};
      for (final cuePath in discoveredCues) {
        final expanded = await _expandCueSheet(
          cuePath,
          rootFolder: folderPath,
        );
        if (expanded.tracks.isEmpty) continue;
        cueSplitSourcePathsLower.addAll(expanded.referencedPathsLower);
        retainedTracks.addAll(expanded.tracks);
        retainedMeta.addAll(expanded.metaById);
      }

      for (final p in discovered) {
        if (cueSplitSourcePathsLower.contains(p.toLowerCase())) continue;
        final built = await _buildLocalTrack(p, rootFolder: folderPath);
        retainedTracks.add(built.track);
        retainedMeta[built.track.id] = built.meta;
      }

      retainedTracks.sort(
        (a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()),
      );

      if (!mounted) return;
      state = state.copyWith(
        tracks: retainedTracks,
        trackMetaById: retainedMeta,
        lastScanEpochMs: DateTime.now().millisecondsSinceEpoch,
        isScanning: false,
        clearError: true,
      );
      await _persistState();

      if (_autoCacheEnabled) {
        unawaited(syncMissingCovers());
      }
    } catch (e) {
      if (!mounted) return;
      state = state.copyWith(
        isScanning: false,
        errorMessage: 'Folder scan failed: $e',
      );
    }
  }

  Future<
      ({
        List<MediaTrack> tracks,
        Map<String, LocalTrackMeta> metaById,
        Set<String> referencedPathsLower,
      })> _expandCueSheet(
    String cuePath, {
    required String rootFolder,
  }) async {
    final doc = await CueSheetParser.parseFile(cuePath);
    if (doc == null || doc.tracks.isEmpty) {
      return (
        tracks: const <MediaTrack>[],
        metaById: const <String, LocalTrackMeta>{},
        referencedPathsLower: const <String>{},
      );
    }

    // Cache backing file metadata once per referenced audio file so a 12-track
    // FLAC+CUE rip only reads the FLAC header once.
    final backingCache = <String, ({MediaTrack track, LocalTrackMeta meta})>{};
    final tracks = <MediaTrack>[];
    final metaById = <String, LocalTrackMeta>{};

    for (final entry in doc.tracks) {
      final pathKey = entry.resolvedAudioPath.toLowerCase();
      final backing = backingCache[pathKey] ??= await _buildLocalTrack(
        entry.resolvedAudioPath,
        rootFolder: rootFolder,
      );

      final rawCueTrack = entry.toMediaTrack(
        localCoverPath: backing.track.localCoverPath,
        fallbackFileDurationSec: backing.track.durationSec,
      );
      final override = _metadataOverrides[rawCueTrack.id];
      final finalTrack = override != null
          ? rawCueTrack.copyWith(
              title: override.title.isNotEmpty ? override.title : rawCueTrack.title,
              artist:
                  override.artist.isNotEmpty ? override.artist : rawCueTrack.artist,
              album: override.album,
            )
          : rawCueTrack;

      tracks.add(finalTrack);
      metaById[finalTrack.id] = LocalTrackMeta(
        trackId: finalTrack.id,
        filePath: entry.resolvedAudioPath,
        parentFolder: parentDirectoryPath(entry.resolvedAudioPath),
        rootFolder: rootFolder,
        format: backing.meta.format,
        sizeBytes: backing.meta.sizeBytes,
        modifiedEpochMs: backing.meta.modifiedEpochMs,
        sampleRateHz: backing.meta.sampleRateHz,
        bitDepth: backing.meta.bitDepth,
        channels: backing.meta.channels,
        year: override?.year.isNotEmpty == true
            ? override!.year
            : (entry.year.isNotEmpty ? entry.year : backing.meta.year),
        genre: override?.genre.isNotEmpty == true
            ? override!.genre
            : (entry.genre.isNotEmpty ? entry.genre : backing.meta.genre),
        trackNumber: entry.trackNumber,
        hasCustomMetadata: override != null,
        coverSource: backing.meta.coverSource,
      );
    }

    return (
      tracks: tracks,
      metaById: metaById,
      referencedPathsLower: doc.referencedAudioPathsLower,
    );
  }

  Future<({MediaTrack track, LocalTrackMeta meta})> _buildLocalTrack(
    String filePath, {
    required String rootFolder,
  }) async {
    final parsedFile = parseLocalFilename(filePath);
    var title = parsedFile.title;
    var artist = parsedFile.artist;
    var album = parsedFile.album;
    var genre = '';
    var year = '';
    var trackNumber = 0;
    var durationSec = 0;
    var sampleRateHz = 0;
    var bitDepth = 0;
    var channels = 0;
    var sizeBytes = 0;
    var modifiedEpochMs = 0;

    // Fast bounded header peek (128 KB) for ID3v2, FLAC STREAMINFO/Vorbis, and WAV tags
    try {
      final f = File(filePath);
      final stat = await f.stat();
      sizeBytes = stat.size;
      modifiedEpochMs = stat.modified.millisecondsSinceEpoch;
      if (sizeBytes >= 32) {
        final raf = await f.open();
        try {
          final readLen =
              sizeBytes < _headerPeekBytes ? sizeBytes : _headerPeekBytes;
          final bytes = await raf.read(readLen);
          final embedded = extractEmbeddedAudioMetadata(bytes);
          if (embedded.title.isNotEmpty) title = embedded.title;
          if (embedded.artist.isNotEmpty) artist = embedded.artist;
          if (embedded.album.isNotEmpty) album = embedded.album;
          if (embedded.genre.isNotEmpty) genre = embedded.genre;
          if (embedded.year.isNotEmpty) year = embedded.year;
          if (embedded.trackNumber > 0) trackNumber = embedded.trackNumber;
          if (embedded.durationSec > 0) durationSec = embedded.durationSec;
          if (embedded.sampleRateHz > 0) sampleRateHz = embedded.sampleRateHz;
          if (embedded.bitDepth > 0) bitDepth = embedded.bitDepth;
          if (embedded.channels > 0) channels = embedded.channels;
        } finally {
          await raf.close();
        }
      }
    } catch (_) {}

    final id = 'local_${stableVaultHash(filePath.toLowerCase())}';
    final override = _metadataOverrides[id];
    var hasCustomMetadata = false;
    if (override != null) {
      hasCustomMetadata = true;
      if (override.title.isNotEmpty) title = override.title;
      if (override.artist.isNotEmpty) artist = override.artist;
      album = override.album;
      genre = override.genre;
      year = override.year;
    }

    final baseTrack = MediaTrack(
      id: id,
      title: title,
      artist: artist,
      album: album,
      durationSec: durationSec,
      provider: TrackProvider.local,
      localFilePath: filePath,
      isLosslessAvailable: isLosslessAudioPath(filePath),
      accentSeed: id.hashCode,
    );

    final cachedCover = await _coverVault.getCachedPrivateCoverPath(baseTrack);
    final coverSource = cachedCover != null && cachedCover.isNotEmpty
        ? await _coverVault.getCachedCoverSource(baseTrack)
        : '';

    final finalTrack = (cachedCover != null && cachedCover.isNotEmpty)
        ? baseTrack.copyWith(localCoverPath: cachedCover)
        : baseTrack;

    final meta = LocalTrackMeta(
      trackId: id,
      filePath: filePath,
      parentFolder: parentDirectoryPath(filePath),
      rootFolder: rootFolder,
      format: localAudioFormatLabel(filePath),
      sizeBytes: sizeBytes,
      modifiedEpochMs: modifiedEpochMs,
      sampleRateHz: sampleRateHz,
      bitDepth: bitDepth,
      channels: channels,
      year: year,
      genre: genre,
      trackNumber: trackNumber,
      hasCustomMetadata: hasCustomMetadata,
      coverSource: coverSource,
    );

    return (track: finalTrack, meta: meta);
  }

  /// Updates app-level metadata tags for a local track and persists the
  /// override so future folder rescans keep the user's edits.
  Future<void> updateTrackMetadata(
    String trackId, {
    required String title,
    required String artist,
    String album = '',
    String genre = '',
    String year = '',
  }) async {
    final cleanTitle = title.trim();
    final cleanArtist = artist.trim();
    if (cleanTitle.isEmpty) return;
    final cleanAlbum = album.trim();
    final cleanGenre = genre.trim();
    final cleanYear = year.trim();

    final override = LocalTrackMetadataOverride(
      title: cleanTitle,
      artist: cleanArtist.isEmpty ? 'Unknown Artist' : cleanArtist,
      album: cleanAlbum,
      genre: cleanGenre,
      year: cleanYear,
    );
    _metadataOverrides = {
      ..._metadataOverrides,
      trackId: override,
    };

    final nextTracks = state.tracks
        .map(
          (t) => t.id == trackId
              ? t.copyWith(
                  title: override.title,
                  artist: override.artist,
                  album: override.album,
                )
              : t,
        )
        .toList(growable: false);

    final nextMeta = Map<String, LocalTrackMeta>.from(state.trackMetaById);
    final matched = nextTracks.where((t) => t.id == trackId).firstOrNull;
    if (matched != null) {
      final base = state.metaFor(matched);
      nextMeta[trackId] = base.copyWith(
        genre: override.genre,
        year: override.year,
        hasCustomMetadata: true,
      );
    }

    state = state.copyWith(tracks: nextTracks, trackMetaById: nextMeta);
    await _persistState();
  }

  /// Clears user metadata edits for [trackId] and restores tags from the file.
  Future<void> resetTrackMetadata(String trackId) async {
    if (!_metadataOverrides.containsKey(trackId)) return;
    final nextOverrides = Map<String, LocalTrackMetadataOverride>.from(
      _metadataOverrides,
    )..remove(trackId);
    _metadataOverrides = nextOverrides;

    final existing = state.tracks.where((t) => t.id == trackId).firstOrNull;
    if (existing == null) {
      await _persistState();
      return;
    }
    final oldMeta = state.metaFor(existing);
    final rebuilt = await _buildLocalTrack(
      existing.localFilePath,
      rootFolder: oldMeta.rootFolder,
    );

    final nextTracks = state.tracks
        .map((t) => t.id == trackId ? rebuilt.track : t)
        .toList(growable: false);
    final nextMeta = Map<String, LocalTrackMeta>.from(state.trackMetaById)
      ..[trackId] = rebuilt.meta;

    if (!mounted) return;
    state = state.copyWith(tracks: nextTracks, trackMetaById: nextMeta);
    await _persistState();
  }

  /// Opens the native image picker so the user can assign a custom local cover
  /// artwork image to [trackId], stored safely inside the Private Cover Vault.
  Future<bool> pickCustomCoverForTrack(String trackId) async {
    if (kIsWeb) return false;
    try {
      const group = XTypeGroup(
        label: 'Images',
        extensions: <String>['jpg', 'jpeg', 'png', 'webp'],
      );
      final file = await openFile(acceptedTypeGroups: const [group]);
      if (file == null || file.path.trim().isEmpty) return false;
      return await setCustomCoverFromPath(trackId, file.path.trim());
    } catch (_) {
      return false;
    }
  }

  /// Saves an image at [imagePath] as the private custom cover for [trackId].
  Future<bool> setCustomCoverFromPath(String trackId, String imagePath) async {
    final track = state.tracks.where((t) => t.id == trackId).firstOrNull;
    if (track == null) return false;
    final result = await _coverVault.saveCustomCoverFromFile(track, imagePath);
    if (result == null || result.localPath.isEmpty || !mounted) return false;

    final nextTracks = state.tracks
        .map(
          (t) => t.id == trackId
              ? t.copyWith(localCoverPath: result.localPath)
              : t,
        )
        .toList(growable: false);
    final nextMeta = Map<String, LocalTrackMeta>.from(state.trackMetaById);
    nextMeta[trackId] = state.metaFor(track).copyWith(coverSource: 'custom');

    state = state.copyWith(tracks: nextTracks, trackMetaById: nextMeta);
    _onTrackCoverResolved?.call(trackId, result.localPath);
    await _persistState();
    return true;
  }

  /// Force re-fetches cover artwork for a single local track.
  Future<bool> refetchTrackCover(String trackId) async {
    if (kIsWeb) return false;
    final track = state.tracks.where((t) => t.id == trackId).firstOrNull;
    if (track == null) return false;

    final pending = {...state.pendingCoverTrackIds, trackId};
    state = state.copyWith(pendingCoverTrackIds: pending);

    CoverVaultResult? result;
    try {
      result = await _coverVault.resolveAndCacheCover(
        track,
        forceRefresh: true,
      );
    } catch (_) {
      result = null;
    }

    if (!mounted) return false;
    final nextPending = {...state.pendingCoverTrackIds}..remove(trackId);
    var nextTracks = state.tracks;
    final nextMeta = Map<String, LocalTrackMeta>.from(state.trackMetaById);

    if (result != null && result.localPath.isNotEmpty) {
      nextTracks = state.tracks
          .map(
            (t) => t.id == trackId
                ? t.copyWith(localCoverPath: result!.localPath)
                : t,
          )
          .toList(growable: false);
      nextMeta[trackId] =
          state.metaFor(track).copyWith(coverSource: result.source);
      _onTrackCoverResolved?.call(trackId, result.localPath);
    }

    state = state.copyWith(
      tracks: nextTracks,
      trackMetaById: nextMeta,
      pendingCoverTrackIds: nextPending,
    );
    await _persistState();
    return result != null && result.localPath.isNotEmpty;
  }

  /// Clears all cached private cover images and detaches local cover paths.
  Future<void> clearAllPrivateCovers() async {
    if (kIsWeb) return;
    _coverSyncSeq++;
    await _coverVault.clearPrivateCovers();
    if (!mounted) return;
    final clearedTracks = state.tracks
        .map((t) => t.copyWith(localCoverPath: ''))
        .toList(growable: false);
    final clearedMeta = state.trackMetaById.map(
      (k, v) => MapEntry(k, v.copyWith(coverSource: '')),
    );
    state = state.copyWith(
      tracks: clearedTracks,
      trackMetaById: clearedMeta,
      isSyncingCovers: false,
      coversResolved: 0,
      coversTotal: 0,
      pendingCoverTrackIds: const {},
    );
    await _persistState();
  }

  /// Non-destructively hides a local file from the Skift library without
  /// touching the file on device storage.
  Future<void> hideTrackFromLibrary(MediaTrack track) async {
    final lower = track.localFilePath.toLowerCase();
    final nextHidden = {...state.hiddenFilePaths};
    if (lower.isNotEmpty) {
      nextHidden.add(lower);
    }
    final nextTracks =
        state.tracks.where((t) => t.id != track.id).toList(growable: false);
    final nextMeta = Map<String, LocalTrackMeta>.from(state.trackMetaById)
      ..remove(track.id);
    state = state.copyWith(
      tracks: nextTracks,
      trackMetaById: nextMeta,
      hiddenFilePaths: nextHidden,
    );
    await _persistState();
  }

  /// Restores a single hidden local file path and rescans linked folders.
  Future<void> unhideTrackPath(String filePath) async {
    final lower = filePath.toLowerCase();
    if (!state.hiddenFilePaths.contains(lower)) return;
    final nextHidden = {...state.hiddenFilePaths}..remove(lower);
    state = state.copyWith(hiddenFilePaths: nextHidden);
    await _persistState();
    if (state.folderPaths.isNotEmpty && !kIsWeb) {
      await rescanAllFolders();
    }
  }

  /// Restores all hidden local files and rescans linked folders.
  Future<void> restoreAllHiddenTracks() async {
    if (state.hiddenFilePaths.isEmpty) return;
    state = state.copyWith(hiddenFilePaths: const {});
    await _persistState();
    if (state.folderPaths.isNotEmpty && !kIsWeb) {
      await rescanAllFolders();
    }
  }

  /// Permanently deletes a local audio file from device storage and removes it
  /// from the library cache. Always gate behind explicit user confirmation.
  Future<({bool deleted, String message})> deleteTrackFileFromDevice(
    MediaTrack track,
  ) async {
    if (kIsWeb || track.localFilePath.isEmpty) {
      return (deleted: false, message: 'No local file path to delete.');
    }
    try {
      final file = File(track.localFilePath);
      if (await file.exists()) {
        await file.delete();
      }
      final nextTracks =
          state.tracks.where((t) => t.id != track.id).toList(growable: false);
      final nextMeta = Map<String, LocalTrackMeta>.from(state.trackMetaById)
        ..remove(track.id);
      if (_metadataOverrides.containsKey(track.id)) {
        _metadataOverrides = Map<String, LocalTrackMetadataOverride>.from(
          _metadataOverrides,
        )..remove(track.id);
      }
      if (!mounted) {
        return (deleted: true, message: 'Deleted ${track.title}');
      }
      state = state.copyWith(tracks: nextTracks, trackMetaById: nextMeta);
      await _persistState();
      return (deleted: true, message: 'Deleted "${track.title}" from device');
    } catch (e) {
      return (deleted: false, message: 'Could not delete file: $e');
    }
  }

  /// Auto-downloads & saves covers privately for all local tracks missing
  /// artwork, using bounded concurrency (4 workers) and updating UI live.
  Future<void> syncMissingCovers({bool forceRefresh = false}) async {
    if (kIsWeb || state.tracks.isEmpty) return;

    final targets = forceRefresh
        ? [...state.tracks]
        : state.tracks.where((t) => t.localCoverPath.isEmpty).toList();
    if (targets.isEmpty) return;

    await _runCoverSyncBatch(targets, forceRefresh: forceRefresh);
  }

  /// Batch-fetches covers for an explicit set of local track IDs (e.g. from
  /// multi-select batch mode).
  Future<void> syncCoversForTrackIds(
    Iterable<String> trackIds, {
    bool forceRefresh = false,
  }) async {
    if (kIsWeb || state.tracks.isEmpty) return;
    final idSet = trackIds.toSet();
    final targets = state.tracks
        .where(
          (t) =>
              idSet.contains(t.id) &&
              (forceRefresh || t.localCoverPath.isEmpty),
        )
        .toList(growable: false);
    if (targets.isEmpty) return;
    await _runCoverSyncBatch(targets, forceRefresh: forceRefresh);
  }

  Future<void> _runCoverSyncBatch(
    List<MediaTrack> targets, {
    required bool forceRefresh,
  }) async {
    final seq = ++_coverSyncSeq;
    final pendingIds = targets.map((t) => t.id).toSet();

    state = state.copyWith(
      isSyncingCovers: true,
      coversResolved: 0,
      coversTotal: targets.length,
      pendingCoverTrackIds: pendingIds,
    );

    var cursor = 0;
    var processed = 0;

    Future<void> worker() async {
      while (mounted && seq == _coverSyncSeq) {
        final idx = cursor++;
        if (idx >= targets.length) break;

        final track = targets[idx];
        CoverVaultResult? result;
        try {
          result = await _coverVault.resolveAndCacheCover(
            track,
            forceRefresh: forceRefresh,
          );
        } catch (_) {
          result = null;
        }

        if (!mounted || seq != _coverSyncSeq) return;
        processed++;

        final nextPending = {...state.pendingCoverTrackIds}..remove(track.id);
        var nextTracks = state.tracks;
        var nextMeta = state.trackMetaById;

        if (result != null && result.localPath.isNotEmpty) {
          nextTracks = state.tracks
              .map(
                (t) => t.id == track.id
                    ? t.copyWith(localCoverPath: result!.localPath)
                    : t,
              )
              .toList(growable: false);
          nextMeta = Map<String, LocalTrackMeta>.from(state.trackMetaById)
            ..[track.id] =
                state.metaFor(track).copyWith(coverSource: result.source);
          _onTrackCoverResolved?.call(track.id, result.localPath);
        }

        state = state.copyWith(
          tracks: nextTracks,
          trackMetaById: nextMeta,
          coversResolved: processed,
          pendingCoverTrackIds: nextPending,
        );
      }
    }

    final workerCount = targets.length < _coverDownloadConcurrency
        ? targets.length
        : _coverDownloadConcurrency;
    await Future.wait(List.generate(workerCount, (_) => worker()));

    if (!mounted || seq != _coverSyncSeq) return;
    state = state.copyWith(
      isSyncingCovers: false,
      pendingCoverTrackIds: const {},
    );
    await _persistState();
  }
}
