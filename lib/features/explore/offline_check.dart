import 'dart:io';

import 'package:flutter/services.dart';

import '../../core/models/media_track.dart';
import '../search/song_catalog.dart';

/// Tests storage access, not whether the codec can decode the whole recording.
Future<bool> canOpenOfflineFile(String path) async {
  if (path.isEmpty) return false;
  try {
    if (path.startsWith('content://')) {
      const folders = MethodChannel('com.skift.app/local_folder');
      return await folders
              .invokeMethod<bool>('downloadExists', {'uri': path}) ==
          true;
    }
    final file = File(path);
    if (!await file.exists()) return false;
    final handle = await file.open();
    try {
      return await handle.length() > 0;
    } finally {
      await handle.close();
    }
  } on Exception {
    return false;
  }
}

class OfflineEntry {
  const OfflineEntry(
    this.original,
    this.options, {
    this.direct,
    this.strong = false,
  });

  final MediaTrack original;
  final MediaTrack? direct;
  final List<MediaTrack> options;
  final bool strong;
}

String _filename(MediaTrack track) =>
    track.localFilePath.split(RegExp(r'[/\\]')).last.toLowerCase();

/// Keep playlist positions (including repeated songs) independent. Only the
/// original file or a download with a matching ID can be chosen automatically.
Future<List<OfflineEntry>> checkOfflinePlaylist(
  List<MediaTrack> tracks,
  SongIndex library, {
  Future<bool> Function(String) probe = canOpenOfflineFile,
  bool Function()? cancelled,
}) async {
  final ids = <String, MediaTrack>{};
  final videos = <String, MediaTrack>{};
  final names = <(String, String), List<SongHit>>{};
  final files = <String, List<SongHit>>{};
  for (final hit in library.entries) {
    final t = hit.track;
    if (!t.isLocal || t.isLive) continue;
    if (hit.source == SongSource.downloads) {
      if (t.id.isNotEmpty) ids.putIfAbsent(t.id, () => t);
      final video = t.videoId ?? '';
      if (video.isNotEmpty) videos.putIfAbsent(video, () => t);
    }
    if (hit.title.isNotEmpty &&
        hit.artist.isNotEmpty &&
        hit.artist != 'unknown artist') {
      (names[(hit.title, hit.artist)] ??= []).add(hit);
    }
    if (!t.isCueTrack) (files[_filename(t)] ??= []).add(hit);
  }

  final checked = <String, Future<bool>>{};
  Future<bool> available(MediaTrack t) =>
      checked.putIfAbsent(t.localFilePath, () => probe(t.localFilePath));

  Future<OfflineEntry> check(MediaTrack original) async {
    const none = <MediaTrack>[];
    if (original.isLive || original.provider == TrackProvider.radio) {
      return OfflineEntry(original, none);
    }
    if (original.isLocal && await available(original)) {
      return OfflineEntry(original, none, direct: original);
    }
    if (!original.isCueTrack) {
      for (final t in [ids[original.id], videos[original.videoId]]) {
        if (t != null && await available(t)) {
          return OfflineEntry(original, none, direct: t);
        }
      }
    }
    final query = SongHit(original, SongSource.all);
    final options = <MediaTrack>[];
    final seen = <(String, int?, int?)>{};
    var strong = false;
    for (final hit in [
      ...?names[(query.title, query.artist)],
      if (original.isLocal) ...?files[_filename(original)],
    ]) {
      if (cancelled?.call() == true) break;
      final t = hit.track;
      if (!seen.add((t.localFilePath, t.cueStartMs, t.cueEndMs))) continue;
      final sameName = hit.title == query.title && hit.artist == query.artist;
      final timed = t.durationSec > 0 && original.durationSec > 0;
      if (timed && (t.durationSec - original.durationSec).abs() > 3) continue;
      if (!sameName &&
          (query.artist != 'unknown artist' && query.artist.isNotEmpty)) {
        continue;
      }
      if (!await available(t)) continue;
      options.add(t);
      strong = timed &&
          query.sameRecording(hit) &&
          (original.album.isEmpty ||
              t.album.isEmpty ||
              searchText(original.album) == searchText(t.album));
    }
    return OfflineEntry(
      original,
      options,
      strong: options.length == 1 && strong,
    );
  }

  final result = <OfflineEntry>[];
  // Bound concurrent file handles and Android document-provider calls.
  for (var i = 0; i < tracks.length; i += 8) {
    if (cancelled?.call() == true) break;
    result.addAll(await Future.wait(tracks.skip(i).take(8).map(check)));
  }
  return result;
}
