import 'dart:io';

import '../models/media_track.dart';
import 'local_track_parser.dart';

/// One virtual track entry parsed from a `.cue` sheet referencing a time slice
/// `[start, end)` inside a single-file album rip (e.g. FLAC/WAV).
class CueTrackEntry {
  const CueTrackEntry({
    required this.trackNumber,
    required this.title,
    required this.performer,
    required this.albumTitle,
    required this.albumPerformer,
    required this.audioFileName,
    required this.resolvedAudioPath,
    required this.start,
    this.end,
    this.year = '',
    this.genre = '',
    this.cueFilePath = '',
  });

  final int trackNumber;
  final String title;
  final String performer;
  final String albumTitle;
  final String albumPerformer;
  final String audioFileName;
  final String resolvedAudioPath;
  final Duration start;
  final Duration? end;
  final String year;
  final String genre;
  final String cueFilePath;

  int get startMs => start.inMilliseconds;
  int? get endMs => end?.inMilliseconds;

  int get durationSec {
    if (end == null) return 0;
    final diff = end!.inMilliseconds - start.inMilliseconds;
    return diff > 0 ? (diff / 1000).round() : 0;
  }

  MediaTrack toMediaTrack({
    String localCoverPath = '',
    int? fallbackFileDurationSec,
  }) {
    final effectiveDurationSec = durationSec > 0
        ? durationSec
        : (fallbackFileDurationSec != null && fallbackFileDurationSec > 0
            ? (fallbackFileDurationSec - start.inSeconds).clamp(0, 86400)
            : 0);
    final effectiveArtist = performer.isNotEmpty
        ? performer
        : (albumPerformer.isNotEmpty ? albumPerformer : 'Unknown Artist');
    final idSeed = '$resolvedAudioPath#cue_${trackNumber}_$startMs';
    return MediaTrack(
      id: 'local_cue_${idSeed.hashCode.toRadixString(16)}_$trackNumber',
      title: title.isNotEmpty ? title : 'Track ${trackNumber.toString().padLeft(2, '0')}',
      artist: effectiveArtist,
      album: albumTitle,
      provider: TrackProvider.local,
      durationSec: effectiveDurationSec,
      localFilePath: resolvedAudioPath,
      localCoverPath: localCoverPath,
      isLosslessAvailable: isLosslessAudioPath(resolvedAudioPath),
      accentSeed: idSeed.hashCode,
      cueStartMs: startMs,
      cueEndMs: endMs,
      cueTrackNumber: trackNumber,
      cueSheetPath: cueFilePath,
    );
  }
}

/// Parsed `.cue` sheet document containing album-level metadata and ordered
/// virtual tracks.
class CueSheetDocument {
  const CueSheetDocument({
    required this.albumTitle,
    required this.albumPerformer,
    required this.tracks,
    this.year = '',
    this.genre = '',
    this.cueFilePath = '',
  });

  final String albumTitle;
  final String albumPerformer;
  final List<CueTrackEntry> tracks;
  final String year;
  final String genre;
  final String cueFilePath;

  /// Canonical lowercase paths of all audio files referenced by this `.cue`
  /// sheet, used by [LocalLibraryController] to suppress duplicate whole-album
  /// entries once split into virtual tracks.
  Set<String> get referencedAudioPathsLower =>
      tracks.map((t) => t.resolvedAudioPath.toLowerCase()).toSet();
}

/// Pure-Dart `.cue` sheet parser written from scratch for Hi-Res single-file
/// album rips (FLAC, WAV, APE, MP3, etc.).
class CueSheetParser {
  CueSheetParser._();

  static const int _cdFramesPerSecond = 75;

  /// Parses `MM:SS:FF` (75 CD frames/sec) into an exact [Duration].
  /// Returns `null` if [raw] is not a valid cue timestamp.
  static Duration? parseTimestamp(String raw) {
    final trimmed = raw.trim();
    final parts = trimmed.split(':');
    if (parts.length != 3) return null;
    final minutes = int.tryParse(parts[0]);
    final seconds = int.tryParse(parts[1]);
    final frames = int.tryParse(parts[2]);
    if (minutes == null || seconds == null || frames == null) return null;
    if (minutes < 0 || seconds < 0 || seconds >= 60 || frames < 0 || frames >= _cdFramesPerSecond) {
      return null;
    }
    final ms = (minutes * 60 + seconds) * 1000 + ((frames * 1000) / _cdFramesPerSecond).round();
    return Duration(milliseconds: ms);
  }

  /// Parses `.cue` text content and resolves referenced audio file paths
  /// relative to [baseDirectory] (when provided).
  static CueSheetDocument parse(
    String content, {
    String baseDirectory = '',
    String cueFilePath = '',
  }) {
    final normalized = content.startsWith('\uFEFF') ? content.substring(1) : content;
    final lines = normalized.split(RegExp(r'\r?\n'));

    var albumTitle = '';
    var albumPerformer = '';
    var year = '';
    var genre = '';
    var currentFile = '';
    var currentFileResolved = '';

    final rawTracks = <_MutableCueTrack>[];
    _MutableCueTrack? activeTrack;

    for (final rawLine in lines) {
      final line = rawLine.trim();
      if (line.isEmpty) continue;

      final upper = line.toUpperCase();

      if (upper.startsWith('REM ')) {
        final remBody = line.substring(4).trim();
        final remUpper = remBody.toUpperCase();
        if (remUpper.startsWith('DATE ')) {
          final parsed = _extractValue(remBody.substring(5));
          if (parsed.isNotEmpty) year = parsed;
        } else if (remUpper.startsWith('GENRE ')) {
          final parsed = _extractValue(remBody.substring(6));
          if (parsed.isNotEmpty) genre = parsed;
        }
        continue;
      }

      if (upper.startsWith('FILE ')) {
        final fileName = _extractFileDirectiveTarget(line.substring(5));
        if (fileName.isNotEmpty) {
          currentFile = fileName;
          currentFileResolved = _resolveAudioPath(baseDirectory, fileName);
        }
        continue;
      }

      if (upper.startsWith('TRACK ')) {
        final tokens = line.split(RegExp(r'\s+'));
        if (tokens.length >= 3 && tokens[2].toUpperCase() == 'AUDIO') {
          final trackNum = int.tryParse(tokens[1]) ?? (rawTracks.length + 1);
          activeTrack = _MutableCueTrack(
            trackNumber: trackNum,
            audioFileName: currentFile,
            resolvedAudioPath: currentFileResolved,
          );
          rawTracks.add(activeTrack);
        } else {
          // Non-audio track (e.g. MODE1/2352 data track) — ignore its fields.
          activeTrack = null;
        }
        continue;
      }

      if (upper.startsWith('TITLE ')) {
        final value = _extractValue(line.substring(6));
        if (activeTrack == null) {
          if (value.isNotEmpty) albumTitle = value;
        } else if (value.isNotEmpty) {
          activeTrack.title = value;
        }
        continue;
      }

      if (upper.startsWith('PERFORMER ')) {
        final value = _extractValue(line.substring(10));
        if (activeTrack == null) {
          if (value.isNotEmpty) albumPerformer = value;
        } else if (value.isNotEmpty) {
          activeTrack.performer = value;
        }
        continue;
      }

      if (upper.startsWith('INDEX ') && activeTrack != null) {
        final tokens = line.split(RegExp(r'\s+'));
        if (tokens.length >= 3) {
          final indexCode = int.tryParse(tokens[1]);
          final ts = parseTimestamp(tokens[2]);
          if (indexCode != null && ts != null) {
            if (indexCode == 0) {
              activeTrack.index00 = ts;
            } else if (indexCode == 1) {
              activeTrack.index01 = ts;
            }
          }
        }
      }
    }

    final validTracks = rawTracks
        .where((t) => t.resolvedAudioPath.isNotEmpty && t.index01 != null)
        .toList();

    final entries = <CueTrackEntry>[];
    for (var i = 0; i < validTracks.length; i++) {
      final current = validTracks[i];
      Duration? end;
      if (i + 1 < validTracks.length) {
        final next = validTracks[i + 1];
        if (next.resolvedAudioPath.toLowerCase() ==
            current.resolvedAudioPath.toLowerCase()) {
          // Prefer next track's INDEX 00 (pregap) if it falls after current start,
          // otherwise use next track's INDEX 01.
          final candidate = (next.index00 != null && next.index00! > current.index01!)
              ? next.index00!
              : next.index01!;
          if (candidate > current.index01!) {
            end = candidate;
          }
        }
      }
      entries.add(
        CueTrackEntry(
          trackNumber: current.trackNumber,
          title: current.title,
          performer: current.performer,
          albumTitle: albumTitle,
          albumPerformer: albumPerformer,
          audioFileName: current.audioFileName,
          resolvedAudioPath: current.resolvedAudioPath,
          start: current.index01!,
          end: end,
          year: year,
          genre: genre,
          cueFilePath: cueFilePath,
        ),
      );
    }

    return CueSheetDocument(
      albumTitle: albumTitle,
      albumPerformer: albumPerformer,
      tracks: entries,
      year: year,
      genre: genre,
      cueFilePath: cueFilePath,
    );
  }

  /// Reads a `.cue` file from disk (UTF-8 with Latin-1 fallback) and parses it.
  static Future<CueSheetDocument?> parseFile(String cuePath) async {
    try {
      final file = File(cuePath);
      if (!await file.exists()) return null;
      final bytes = await file.readAsBytes();
      String content;
      try {
        content = String.fromCharCodes(bytes);
        // Prefer strict UTF-8 decode when valid.
        content = const SystemEncoding().decode(bytes);
      } catch (_) {
        content = String.fromCharCodes(bytes);
      }
      final parentDir = file.parent.path;
      final doc = parse(
        content,
        baseDirectory: parentDir,
        cueFilePath: cuePath,
      );
      if (doc.tracks.isEmpty) return null;

      // Filter to tracks whose backing audio file actually exists on disk,
      // trying same-stem FLAC/WAV fallback if the cue sheet referenced `.wav`
      // for a `.flac` rip (common in EAC/XLD rips).
      final resolvedEntries = <CueTrackEntry>[];
      for (final entry in doc.tracks) {
        final actualPath = await _locateExistingAudioFile(
          entry.resolvedAudioPath,
          parentDir,
        );
        if (actualPath == null) continue;
        resolvedEntries.add(
          CueTrackEntry(
            trackNumber: entry.trackNumber,
            title: entry.title,
            performer: entry.performer,
            albumTitle: entry.albumTitle,
            albumPerformer: entry.albumPerformer,
            audioFileName: entry.audioFileName,
            resolvedAudioPath: actualPath,
            start: entry.start,
            end: entry.end,
            year: entry.year,
            genre: entry.genre,
            cueFilePath: cuePath,
          ),
        );
      }
      if (resolvedEntries.isEmpty) return null;
      return CueSheetDocument(
        albumTitle: doc.albumTitle,
        albumPerformer: doc.albumPerformer,
        tracks: resolvedEntries,
        year: doc.year,
        genre: doc.genre,
        cueFilePath: cuePath,
      );
    } catch (_) {
      return null;
    }
  }

  static Future<String?> _locateExistingAudioFile(
    String candidatePath,
    String parentDir,
  ) async {
    if (await File(candidatePath).exists()) return candidatePath;
    // Common EAC quirk: .cue references `Album.wav` while the file was encoded to `Album.flac`.
    final dot = candidatePath.lastIndexOf('.');
    if (dot > 0) {
      final stem = candidatePath.substring(0, dot);
      for (final ext in const ['flac', 'wav', 'm4a', 'mp3', 'opus', 'ogg']) {
        final alt = '$stem.$ext';
        if (await File(alt).exists()) return alt;
      }
    }
    // Fallback: case-insensitive filename match inside parent directory.
    try {
      final targetName = candidatePath.split(RegExp(r'[/\\]')).last.toLowerCase();
      final dir = Directory(parentDir);
      if (await dir.exists()) {
        await for (final entity in dir.list(followLinks: false)) {
          if (entity is File) {
            final name = entity.path.split(RegExp(r'[/\\]')).last.toLowerCase();
            if (name == targetName) return entity.path;
          }
        }
      }
    } catch (_) {}
    return null;
  }

  static String _extractValue(String raw) {
    final trimmed = raw.trim();
    if (trimmed.length >= 2 &&
        ((trimmed.startsWith('"') && trimmed.endsWith('"')) ||
            (trimmed.startsWith("'") && trimmed.endsWith("'")))) {
      return trimmed.substring(1, trimmed.length - 1).trim();
    }
    return trimmed;
  }

  static String _extractFileDirectiveTarget(String raw) {
    final trimmed = raw.trim();
    if (trimmed.startsWith('"')) {
      final endQuote = trimmed.indexOf('"', 1);
      if (endQuote > 1) {
        return trimmed.substring(1, endQuote).trim();
      }
    }
    final firstSpace = trimmed.indexOf(' ');
    return firstSpace > 0 ? trimmed.substring(0, firstSpace).trim() : trimmed;
  }

  static String _resolveAudioPath(String baseDir, String fileName) {
    if (fileName.isEmpty) return '';
    // Already absolute (Windows drive letter or POSIX root).
    if (fileName.startsWith('/') ||
        RegExp(r'^[a-zA-Z]:[\\/]').hasMatch(fileName)) {
      return fileName;
    }
    if (baseDir.isEmpty) return fileName;
    final sep = baseDir.contains('\\') ? '\\' : '/';
    final cleanBase = baseDir.endsWith('/') || baseDir.endsWith('\\')
        ? baseDir.substring(0, baseDir.length - 1)
        : baseDir;
    return '$cleanBase$sep$fileName';
  }
}

class _MutableCueTrack {
  _MutableCueTrack({
    required this.trackNumber,
    required this.audioFileName,
    required this.resolvedAudioPath,
  });

  final int trackNumber;
  final String audioFileName;
  final String resolvedAudioPath;
  String title = '';
  String performer = '';
  Duration? index00;
  Duration? index01;
}
