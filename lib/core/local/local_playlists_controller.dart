import 'dart:convert';
import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/media_track.dart';
import '../providers/skift_providers.dart';
import 'playlist_file_codec.dart';

const String _kLocalPlaylistsKey = 'skift_local_playlists_v1';

/// On-device playlist imported from `.m3u`/`.m3u8`/`.pls` or created locally.
class LocalPlaylist {
  const LocalPlaylist({
    required this.id,
    required this.name,
    required this.tracks,
    required this.format,
    required this.importedAtMs,
    this.sourceFilePath = '',
    this.isPinned = false,
  });

  final String id;
  final String name;
  final List<MediaTrack> tracks;
  final LocalPlaylistFileFormat format;
  final int importedAtMs;
  final String sourceFilePath;
  final bool isPinned;

  LocalPlaylist copyWith({
    String? id,
    String? name,
    List<MediaTrack>? tracks,
    LocalPlaylistFileFormat? format,
    int? importedAtMs,
    String? sourceFilePath,
    bool? isPinned,
  }) =>
      LocalPlaylist(
        id: id ?? this.id,
        name: name ?? this.name,
        tracks: tracks ?? this.tracks,
        format: format ?? this.format,
        importedAtMs: importedAtMs ?? this.importedAtMs,
        sourceFilePath: sourceFilePath ?? this.sourceFilePath,
        isPinned: isPinned ?? this.isPinned,
      );

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'name': name,
        'format': format.name,
        'importedAtMs': importedAtMs,
        'sourceFilePath': sourceFilePath,
        'isPinned': isPinned,
        'tracks': tracks.map((t) => t.toJson()).toList(),
      };

  static LocalPlaylist? tryFromJson(Map<String, dynamic> json) {
    final id = json['id']?.toString().trim() ?? '';
    final name = json['name']?.toString().trim() ?? '';
    if (id.isEmpty || name.isEmpty) return null;
    final rawFormat = json['format']?.toString() ?? 'm3u8';
    final format = LocalPlaylistFileFormat.values.firstWhere(
      (f) => f.name == rawFormat,
      orElse: () => LocalPlaylistFileFormat.m3u8,
    );
    final rawTracks = json['tracks'];
    final tracks = <MediaTrack>[];
    if (rawTracks is List) {
      for (final item in rawTracks) {
        if (item is Map<String, dynamic>) {
          final parsed = MediaTrack.tryFromJson(item);
          if (parsed != null) tracks.add(parsed);
        } else if (item is Map) {
          final parsed = MediaTrack.tryFromJson(
            item.map((k, v) => MapEntry(k.toString(), v)),
          );
          if (parsed != null) tracks.add(parsed);
        }
      }
    }
    return LocalPlaylist(
      id: id,
      name: name,
      tracks: tracks,
      format: format,
      importedAtMs: (json['importedAtMs'] is num)
          ? (json['importedAtMs'] as num).round()
          : 0,
      sourceFilePath: json['sourceFilePath']?.toString() ?? '',
      isPinned: json['isPinned'] == true,
    );
  }
}

class LocalPlaylistsController extends StateNotifier<List<LocalPlaylist>> {
  LocalPlaylistsController(this._ref, {bool autoLoad = true})
      : super(const <LocalPlaylist>[]) {
    _initialLoad = autoLoad ? reloadFromStorage() : Future<void>.value();
  }

  final Ref _ref;
  late final Future<void> _initialLoad;

  List<LocalPlaylist> _sorted(List<LocalPlaylist> items) {
    final out = List<LocalPlaylist>.from(items);
    out.sort((a, b) {
      if (a.isPinned != b.isPinned) return a.isPinned ? -1 : 1;
      return b.importedAtMs.compareTo(a.importedAtMs);
    });
    return out;
  }

  Future<void> reloadFromStorage() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_kLocalPlaylistsKey);
      if (!mounted) return;
      if (raw == null || raw.trim().isEmpty) {
        state = const <LocalPlaylist>[];
        return;
      }
      final decoded = jsonDecode(raw);
      if (decoded is! List) return;
      final loaded = <LocalPlaylist>[];
      for (final item in decoded) {
        if (item is Map<String, dynamic>) {
          final p = LocalPlaylist.tryFromJson(item);
          if (p != null) loaded.add(p);
        } else if (item is Map) {
          final p = LocalPlaylist.tryFromJson(
            item.map((k, v) => MapEntry(k.toString(), v)),
          );
          if (p != null) loaded.add(p);
        }
      }
      if (mounted) state = _sorted(loaded);
    } catch (_) {}
  }

  Future<LocalPlaylist> createPlaylist(
    String name, {
    List<MediaTrack> initialTracks = const <MediaTrack>[],
    bool requirePersistence = false,
  }) async {
    await _initialLoad;
    final cleanName = name.trim().isEmpty ? 'New Playlist' : name.trim();
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final playlist = LocalPlaylist(
      id: 'custom_pl_$nowMs',
      name: cleanName,
      tracks: List<MediaTrack>.unmodifiable(initialTracks),
      format: LocalPlaylistFileFormat.m3u8,
      importedAtMs: nowMs,
    );
    final next = _sorted(<LocalPlaylist>[playlist, ...state]);
    state = next;
    final saved = await _persist(next);
    if (!saved && requirePersistence) {
      if (mounted) state = state.where((p) => p.id != playlist.id).toList();
      throw const FileSystemException('Could not save playlist');
    }
    return playlist;
  }

  /// Saves a remote (e.g. YouTube Music) playlist as one of the user's own
  /// local playlists, deduplicating tracks by ID while preserving track order.
  Future<LocalPlaylist> saveRemotePlaylist(
    String name,
    List<MediaTrack> tracks, {
    bool requirePersistence = false,
  }) async {
    final seen = <String>{};
    final uniqueTracks = <MediaTrack>[
      for (final track in tracks)
        if (seen.add(track.id)) track,
    ];
    return createPlaylist(
      name,
      initialTracks: uniqueTracks,
      requirePersistence: requirePersistence,
    );
  }

  Future<void> renamePlaylist(String id, String newName) async {
    final clean = newName.trim();
    if (clean.isEmpty) return;
    final next = _sorted(
      state.map((p) => p.id == id ? p.copyWith(name: clean) : p).toList(),
    );
    state = next;
    await _persist(next);
  }

  Future<void> togglePinPlaylist(String id) async {
    final next = _sorted(
      state
          .map((p) => p.id == id ? p.copyWith(isPinned: !p.isPinned) : p)
          .toList(),
    );
    state = next;
    await _persist(next);
  }

  Future<int> addTracksToPlaylist(String id, List<MediaTrack> tracks) async {
    if (tracks.isEmpty) return 0;
    var added = 0;
    final next = state.map((p) {
      if (p.id != id) return p;
      final existingIds = p.tracks.map((t) => t.id).toSet();
      final additions = <MediaTrack>[];
      for (final t in tracks) {
        if (existingIds.add(t.id)) {
          additions.add(t);
        }
      }
      added = additions.length;
      if (added == 0) return p;
      return p.copyWith(tracks: <MediaTrack>[...p.tracks, ...additions]);
    }).toList();
    if (added > 0) {
      state = _sorted(next);
      await _persist(state);
    }
    return added;
  }

  Future<void> removeTrackFromPlaylist(String id, String trackId) async {
    final next = state.map((p) {
      if (p.id != id) return p;
      return p.copyWith(
        tracks: p.tracks.where((t) => t.id != trackId).toList(),
      );
    }).toList();
    state = _sorted(next);
    await _persist(state);
  }

  Future<void> reorderTracks(String id, int oldIndex, int newIndex) async {
    final next = state.map((p) {
      if (p.id != id) return p;
      final list = List<MediaTrack>.from(p.tracks);
      if (oldIndex < 0 || oldIndex >= list.length) return p;
      final target = newIndex.clamp(0, list.length - 1);
      final moved = list.removeAt(oldIndex);
      list.insert(target, moved);
      return p.copyWith(tracks: list);
    }).toList();
    state = _sorted(next);
    await _persist(state);
  }

  Future<bool> _persist(List<LocalPlaylist> next) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (next.isEmpty) {
        return await prefs.remove(_kLocalPlaylistsKey);
      } else {
        return await prefs.setString(
          _kLocalPlaylistsKey,
          jsonEncode(next.map((p) => p.toJson()).toList()),
        );
      }
    } catch (_) {
      return false;
    }
  }

  /// Opens a native file picker for `.m3u`, `.m3u8`, or `.pls` and imports it.
  Future<LocalPlaylist?> pickAndImportPlaylistFile() async {
    if (kIsWeb) return null;
    const typeGroup = XTypeGroup(
      label: 'Playlists',
      extensions: <String>['m3u', 'm3u8', 'pls'],
    );
    final file = await openFile(acceptedTypeGroups: const [typeGroup]);
    if (file == null || file.path.isEmpty) return null;
    return importFromFile(file.path);
  }

  /// Parses and imports a `.m3u`/`.m3u8`/`.pls` file from [filePath].
  Future<LocalPlaylist?> importFromFile(String filePath) async {
    final doc = await PlaylistFileCodec.parseFile(filePath);
    if (doc == null || doc.entries.isEmpty) return null;
    final knownLocal = _ref.read(localLibraryProvider).tracks;
    final tracks = PlaylistFileCodec.resolveEntriesToTracks(
      doc.entries,
      knownLocalTracks: knownLocal,
    );
    if (tracks.isEmpty) return null;

    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final playlist = LocalPlaylist(
      id: 'local_pl_${filePath.toLowerCase().hashCode.toRadixString(16)}_$nowMs',
      name: doc.name,
      tracks: tracks,
      format: doc.format,
      importedAtMs: nowMs,
      sourceFilePath: filePath,
    );

    final next = <LocalPlaylist>[
      playlist,
      ...state.where((p) => p.sourceFilePath.toLowerCase() != filePath.toLowerCase()),
    ];
    state = next;
    await _persist(next);
    return playlist;
  }

  /// Exports [tracks] to a user-selected `.m3u8` or `.pls` file.
  Future<String?> exportTracksToFile({
    required String playlistName,
    required List<MediaTrack> tracks,
    required LocalPlaylistFileFormat format,
  }) async {
    if (kIsWeb || tracks.isEmpty) return null;
    final safeName = playlistName
        .trim()
        .replaceAll(RegExp(r'[^a-zA-Z0-9_\- ]+'), '_')
        .replaceAll(RegExp(r'\s+'), '_');
    final suggestedName =
        '${safeName.isEmpty ? 'skift_playlist' : safeName}.${format.extension}';
    final saveLocation = await getSaveLocation(suggestedName: suggestedName);
    if (saveLocation == null || saveLocation.path.isEmpty) return null;

    final encoded = format == LocalPlaylistFileFormat.pls
        ? PlaylistFileCodec.encodePls(tracks)
        : PlaylistFileCodec.encodeM3u8(tracks, playlistName: playlistName);
    await File(saveLocation.path).writeAsString(encoded, flush: true);
    return saveLocation.path;
  }

  Future<void> removePlaylist(String id) async {
    final next = state.where((p) => p.id != id).toList();
    state = next;
    await _persist(next);
  }
}

final localPlaylistsProvider =
    StateNotifierProvider<LocalPlaylistsController, List<LocalPlaylist>>((ref) {
  return LocalPlaylistsController(ref);
});
