import 'dart:convert';
import 'dart:io';

import '../models/media_track.dart';
import 'local_track_parser.dart';

/// Supported local playlist interchange formats.
enum LocalPlaylistFileFormat {
  m3u8,
  pls;

  String get extension => this == LocalPlaylistFileFormat.m3u8 ? 'm3u8' : 'pls';
  String get label => this == LocalPlaylistFileFormat.m3u8 ? 'M3U8' : 'PLS';
}

/// One parsed playlist entry before or after matching against the on-device library.
class ParsedPlaylistEntry {
  const ParsedPlaylistEntry({
    required this.location,
    this.title = '',
    this.artist = '',
    this.durationSec = 0,
  });

  final String location;
  final String title;
  final String artist;
  final int durationSec;

  bool get isRemoteUrl =>
      location.startsWith('http://') || location.startsWith('https://');
}

/// Result of parsing a `.m3u`, `.m3u8`, or `.pls` file.
class ParsedPlaylistDocument {
  const ParsedPlaylistDocument({
    required this.name,
    required this.format,
    required this.entries,
  });

  final String name;
  final LocalPlaylistFileFormat format;
  final List<ParsedPlaylistEntry> entries;
}

/// Pure-Dart `.m3u`/`.m3u8` and `.pls` playlist parser and serializer.
class PlaylistFileCodec {
  PlaylistFileCodec._();

  /// Detects format from file extension or content header and parses entries.
  static ParsedPlaylistDocument parse(
    String content, {
    String? filePath,
    String? fallbackName,
  }) {
    final cleaned = content.startsWith('\uFEFF') ? content.substring(1) : content;
    final lowerPath = (filePath ?? '').toLowerCase();
    final isPls = lowerPath.endsWith('.pls') ||
        cleaned.trimLeft().toLowerCase().startsWith('[playlist]');
    final baseDir = _parentDirectory(filePath);
    final derivedName = _derivePlaylistName(filePath, fallbackName);

    if (isPls) {
      return ParsedPlaylistDocument(
        name: derivedName,
        format: LocalPlaylistFileFormat.pls,
        entries: _parsePls(cleaned, baseDir: baseDir),
      );
    }
    return ParsedPlaylistDocument(
      name: derivedName,
      format: LocalPlaylistFileFormat.m3u8,
      entries: _parseM3u(cleaned, baseDir: baseDir),
    );
  }

  /// Reads a `.m3u`, `.m3u8`, or `.pls` file from disk and parses it.
  static Future<ParsedPlaylistDocument?> parseFile(String filePath) async {
    try {
      final file = File(filePath);
      if (!await file.exists()) return null;
      final bytes = await file.readAsBytes();
      String content;
      try {
        content = utf8.decode(bytes);
      } catch (_) {
        content = latin1.decode(bytes);
      }
      return parse(content, filePath: filePath);
    } catch (_) {
      return null;
    }
  }

  /// Converts parsed playlist entries into [MediaTrack] items, preferring
  /// already-indexed tracks from [knownLocalTracks] by normalized file path.
  static List<MediaTrack> resolveEntriesToTracks(
    List<ParsedPlaylistEntry> entries, {
    List<MediaTrack> knownLocalTracks = const [],
  }) {
    final byPath = <String, MediaTrack>{};
    for (final t in knownLocalTracks) {
      if (t.localFilePath.isNotEmpty) {
        byPath[_normalizePathKey(t.localFilePath)] = t;
      }
    }

    final result = <MediaTrack>[];
    final seenIds = <String>{};

    for (final entry in entries) {
      if (entry.location.isEmpty) continue;
      if (entry.isRemoteUrl) {
        final id = 'pls_url_${entry.location.hashCode.toRadixString(16)}';
        if (!seenIds.add(id)) continue;
        result.add(
          MediaTrack(
            id: id,
            title: entry.title.isNotEmpty ? entry.title : 'Stream Track',
            artist: entry.artist.isNotEmpty ? entry.artist : 'Imported Stream',
            provider: TrackProvider.radio,
            durationSec: entry.durationSec,
            directStreamUrl: entry.location,
            isLive: entry.durationSec <= 0,
            accentSeed: id.hashCode,
          ),
        );
        continue;
      }

      final key = _normalizePathKey(entry.location);
      final existing = byPath[key];
      if (existing != null) {
        if (seenIds.add(existing.id)) {
          result.add(existing);
        }
        continue;
      }

      final fileName = entry.location.split(RegExp(r'[/\\]')).last;
      final fallbackTitle = fileName.contains('.')
          ? fileName.substring(0, fileName.lastIndexOf('.'))
          : fileName;
      final id = 'local_${key.hashCode.toRadixString(16)}';
      if (!seenIds.add(id)) continue;
      result.add(
        MediaTrack(
          id: id,
          title: entry.title.isNotEmpty ? entry.title : fallbackTitle,
          artist: entry.artist.isNotEmpty ? entry.artist : 'Unknown Artist',
          provider: TrackProvider.local,
          durationSec: entry.durationSec,
          localFilePath: entry.location,
          isLosslessAvailable: isLosslessAudioPath(entry.location),
          accentSeed: id.hashCode,
        ),
      );
    }

    return result;
  }

  /// Serializes [tracks] to UTF-8 `#EXTM3U` (`.m3u8`).
  static String encodeM3u8(
    List<MediaTrack> tracks, {
    String? playlistName,
  }) {
    final buf = StringBuffer()..writeln('#EXTM3U');
    if (playlistName != null && playlistName.trim().isNotEmpty) {
      buf.writeln('#PLAYLIST:${playlistName.trim()}');
    }
    for (final track in tracks) {
      final location = _exportLocationFor(track);
      if (location.isEmpty) continue;
      final dur = track.durationSec > 0 ? track.durationSec : -1;
      final display = track.artist.trim().isNotEmpty
          ? '${track.artist.trim()} - ${track.title.trim()}'
          : track.title.trim();
      buf.writeln('#EXTINF:$dur,$display');
      buf.writeln(location);
    }
    return buf.toString();
  }

  /// Serializes [tracks] to INI-style `.pls`.
  static String encodePls(List<MediaTrack> tracks) {
    final exportable = <(MediaTrack, String)>[];
    for (final t in tracks) {
      final loc = _exportLocationFor(t);
      if (loc.isNotEmpty) exportable.add((t, loc));
    }
    final buf = StringBuffer()..writeln('[playlist]');
    for (var i = 0; i < exportable.length; i++) {
      final n = i + 1;
      final (track, loc) = exportable[i];
      final display = track.artist.trim().isNotEmpty
          ? '${track.artist.trim()} - ${track.title.trim()}'
          : track.title.trim();
      final dur = track.durationSec > 0 ? track.durationSec : -1;
      buf.writeln('File$n=$loc');
      buf.writeln('Title$n=$display');
      buf.writeln('Length$n=$dur');
    }
    buf.writeln('NumberOfEntries=${exportable.length}');
    buf.writeln('Version=2');
    return buf.toString();
  }

  static String _exportLocationFor(MediaTrack track) {
    if (track.localFilePath.isNotEmpty) return track.localFilePath;
    if (track.directStreamUrl.isNotEmpty) return track.directStreamUrl;
    if (track.relativeStreamPath.isNotEmpty) return track.relativeStreamPath;
    return '';
  }

  static List<ParsedPlaylistEntry> _parseM3u(
    String content, {
    String baseDir = '',
  }) {
    final lines = content.split(RegExp(r'\r?\n'));
    final entries = <ParsedPlaylistEntry>[];
    var pendingTitle = '';
    var pendingArtist = '';
    var pendingDuration = 0;

    for (final rawLine in lines) {
      final line = rawLine.trim();
      if (line.isEmpty) continue;
      if (line.startsWith('#')) {
        if (line.toUpperCase().startsWith('#EXTINF:')) {
          final body = line.substring(8);
          final commaIdx = body.indexOf(',');
          if (commaIdx >= 0) {
            final durRaw = body.substring(0, commaIdx).trim();
            final parsedDur = double.tryParse(durRaw.split(' ').first);
            pendingDuration =
                parsedDur != null && parsedDur > 0 ? parsedDur.round() : 0;
            final label = body.substring(commaIdx + 1).trim();
            final split = _splitArtistTitle(label);
            pendingArtist = split.$1;
            pendingTitle = split.$2;
          }
        }
        continue;
      }

      final resolved = _resolveEntryLocation(line, baseDir: baseDir);
      entries.add(
        ParsedPlaylistEntry(
          location: resolved,
          title: pendingTitle,
          artist: pendingArtist,
          durationSec: pendingDuration,
        ),
      );
      pendingTitle = '';
      pendingArtist = '';
      pendingDuration = 0;
    }

    return entries;
  }

  static List<ParsedPlaylistEntry> _parsePls(
    String content, {
    String baseDir = '',
  }) {
    final lines = content.split(RegExp(r'\r?\n'));
    final files = <int, String>{};
    final titles = <int, String>{};
    final lengths = <int, int>{};

    final keyRegex = RegExp(r'^(file|title|length)(\d+)\s*=\s*(.*)$', caseSensitive: false);
    for (final rawLine in lines) {
      final line = rawLine.trim();
      if (line.isEmpty || line.startsWith(';') || line.startsWith('#') || line.startsWith('[')) {
        continue;
      }
      final match = keyRegex.firstMatch(line);
      if (match == null) continue;
      final kind = match.group(1)!.toLowerCase();
      final idx = int.tryParse(match.group(2)!);
      final value = match.group(3)!.trim();
      if (idx == null || value.isEmpty) continue;

      if (kind == 'file') {
        files[idx] = _resolveEntryLocation(value, baseDir: baseDir);
      } else if (kind == 'title') {
        titles[idx] = value;
      } else if (kind == 'length') {
        final len = int.tryParse(value);
        if (len != null && len > 0) lengths[idx] = len;
      }
    }

    final sortedIndices = files.keys.toList()..sort();
    return sortedIndices.map((idx) {
      final rawTitle = titles[idx] ?? '';
      final split = _splitArtistTitle(rawTitle);
      return ParsedPlaylistEntry(
        location: files[idx]!,
        artist: split.$1,
        title: split.$2,
        durationSec: lengths[idx] ?? 0,
      );
    }).toList();
  }

  static (String, String) _splitArtistTitle(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return ('', '');
    final sepIdx = trimmed.indexOf(' - ');
    if (sepIdx > 0 && sepIdx + 3 < trimmed.length) {
      return (
        trimmed.substring(0, sepIdx).trim(),
        trimmed.substring(sepIdx + 3).trim(),
      );
    }
    return ('', trimmed);
  }

  static String _resolveEntryLocation(String raw, {String baseDir = ''}) {
    var value = raw.trim();
    if (value.startsWith('http://') || value.startsWith('https://')) {
      return value;
    }
    if (value.toLowerCase().startsWith('file://')) {
      try {
        value = Uri.parse(value).toFilePath();
      } catch (_) {
        value = value.substring(7);
      }
    }
    if (value.startsWith('/') || RegExp(r'^[a-zA-Z]:[\\/]').hasMatch(value)) {
      return value;
    }
    if (baseDir.isEmpty) return value;
    final sep = baseDir.contains('\\') ? '\\' : '/';
    final cleanBase = baseDir.endsWith('/') || baseDir.endsWith('\\')
        ? baseDir.substring(0, baseDir.length - 1)
        : baseDir;
    return '$cleanBase$sep$value';
  }

  static String _parentDirectory(String? filePath) {
    if (filePath == null || filePath.isEmpty) return '';
    final idx = filePath.lastIndexOf(RegExp(r'[/\\]'));
    return idx > 0 ? filePath.substring(0, idx) : '';
  }

  static String _derivePlaylistName(String? filePath, String? fallbackName) {
    if (fallbackName != null && fallbackName.trim().isNotEmpty) {
      return fallbackName.trim();
    }
    if (filePath != null && filePath.isNotEmpty) {
      final name = filePath.split(RegExp(r'[/\\]')).last;
      final dot = name.lastIndexOf('.');
      final stem = dot > 0 ? name.substring(0, dot) : name;
      if (stem.trim().isNotEmpty) return stem.trim();
    }
    return 'Imported Playlist';
  }

  static String _normalizePathKey(String path) =>
      path.trim().replaceAll('\\', '/').toLowerCase();
}
