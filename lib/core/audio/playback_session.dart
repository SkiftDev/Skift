import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/media_track.dart';

enum PlaybackRepeatMode { off, all, one }

/// A paused, device-local listening context. No resolved stream URLs, player
/// handles or login credentials are required to load the source again.
class PlaybackSession {
  const PlaybackSession({
    required this.queue,
    required this.index,
    required this.position,
    required this.original,
    required this.shuffled,
    required this.repeat,
    required this.sound,
    this.streamVersion = false,
    this.fixedQueueId = '',
  });

  final List<MediaTrack> queue;
  final int index;
  final Duration position;
  final List<MediaTrack> original;
  final bool shuffled;
  final PlaybackRepeatMode repeat;
  final Map<String, dynamic> sound;
  final bool streamVersion;
  final String fixedQueueId;

  MediaTrack get current => queue[index];

  static bool isMusic(MediaTrack track) =>
      !track.isLive &&
      track.provider != TrackProvider.radio &&
      track.id.isNotEmpty;

  static Duration validPosition(int milliseconds, MediaTrack track) {
    if (milliseconds < 0 ||
        (track.durationSec > 0 && milliseconds >= track.durationSec * 1000)) {
      return Duration.zero;
    }
    return Duration(milliseconds: milliseconds);
  }

  // Store the unshuffled queue as a permutation. Keep additions and duplicate
  // occurrences without serializing a second copy of every track.
  List<int> _originalOrder() {
    final offsets = <String, List<int>>{};
    for (int i = queue.length - 1; i >= 0; i--) {
      (offsets[queue[i].id] ??= []).add(i);
    }
    final order = <int>[];
    for (final track in [...original, ...queue]) {
      final slots = offsets[track.id];
      if (slots != null && slots.isNotEmpty) order.add(slots.removeLast());
    }
    return order;
  }

  String encode() => jsonEncode({
        'queue': [
          for (final track in queue)
            track.toJson()
              ..removeWhere(
                (key, value) =>
                    value == null ||
                    value == '' ||
                    (key == 'directStreamUrl' &&
                        track.provider != TrackProvider.server),
              ),
        ],
        'index': index,
        if (shuffled) 'order': _originalOrder(),
        'repeat': repeat.name,
        'sound': sound,
        'streamVersion': streamVersion,
        if (fixedQueueId.isNotEmpty) 'fixedQueueId': fixedQueueId,
        'position': position.inMilliseconds,
      });

  static PlaybackSession? decode(String raw, {int? progressMs}) {
    try {
      final data = jsonDecode(raw) as Map<String, dynamic>;
      final entries = data['queue'] as List<dynamic>;
      final index = data['index'] as int;
      if (index < 0 || index >= entries.length) return null;
      final byIndex = <int, MediaTrack>{};
      for (var i = 0; i < entries.length; i++) {
        final item = entries[i];
        if (item is! Map<String, dynamic>) continue;
        final track = MediaTrack.tryFromJson(item);
        if (track != null && isMusic(track)) byIndex[i] = track;
      }
      if (byIndex.isEmpty) return null;
      final currentIndex = byIndex.keys.firstWhere(
        (i) => i >= index,
        orElse: () => byIndex.keys.last,
      );
      final order = data['order'];
      final indices = <int>{
        if (order is List) ...order.whereType<int>(),
        ...byIndex.keys,
      };
      final selected = byIndex[currentIndex]!;
      return PlaybackSession(
        queue: byIndex.values.toList(growable: false),
        index: byIndex.keys.takeWhile((i) => i < currentIndex).length,
        position: currentIndex != index
            ? Duration.zero
            : validPosition(progressMs ?? data['position'] as int, selected),
        original: [
          for (final i in indices)
            if (byIndex.containsKey(i)) byIndex[i]!,
        ],
        shuffled: order is List,
        repeat: PlaybackRepeatMode.values.firstWhere(
          (mode) => mode.name == data['repeat'],
          orElse: () => PlaybackRepeatMode.off,
        ),
        sound: data['sound'] as Map<String, dynamic>? ?? const {},
        streamVersion: currentIndex == index && data['streamVersion'] == true,
        fixedQueueId: data['fixedQueueId'] as String? ?? '',
      );
    } catch (_) {
      return null;
    }
  }

  /// Validate local files only on restore, never on position ticks.
  Future<PlaybackSession?> available() async {
    final missing = <String>{};
    final paths = queue
        .where((t) => t.provider == TrackProvider.local)
        .map((t) => t.localFilePath)
        .toSet()
        .toList();
    for (var i = 0; i < paths.length; i += 32) {
      await Future.wait(
        paths.skip(i).take(32).map((path) async {
          if (path.isEmpty || kIsWeb ||
              (!path.startsWith('content://') && !await File(path).exists())) {
            missing.add(path);
          }
        }),
      );
    }
    if (missing.isEmpty) return this;
    bool keep(MediaTrack t) =>
        t.provider != TrackProvider.local || !missing.contains(t.localFilePath);
    final remaining = queue.where(keep).toList();
    if (remaining.isEmpty) return null;
    final next =
        queue.take(index).where(keep).length.clamp(0, remaining.length - 1);
    return PlaybackSession(
      queue: remaining,
      index: next,
      position: keep(current) ? position : Duration.zero,
      original: original.where(keep).toList(),
      shuffled: shuffled,
      repeat: repeat,
      sound: sound,
      streamVersion: keep(current) && streamVersion,
      fixedQueueId: fixedQueueId,
    );
  }
}

class SessionStore {
  SessionStore(this._prefs, String owner)
      : _prefix = '$prefix${Uri.encodeComponent(owner)}.';
  static const prefix = 'skift_playback_sessions_v1.';
  static const automatic = 'auto';
  final SharedPreferences _prefs;
  final String _prefix;
  static int _generation = 0;
  final int _createdAt = _generation;
  static Future<void>? _pending;

  /// Serialize checkpoints with account cleanup so an older asynchronous
  /// save cannot recreate data after sign-out.
  Future<void> commit(Future<void> Function() operation) {
    final previous = _pending;
    final result = Future<void>.microtask(() async {
      if (previous != null) await previous;
      if (_createdAt == _generation) await operation();
    });
    final tail = result.catchError((Object _) {});
    _pending = tail;
    tail.then((_) {
      if (identical(_pending, tail)) _pending = null;
    });
    return result;
  }

  static Future<void> clearAll(SharedPreferences prefs) async {
    _generation++;
    await _pending;
    for (final key in prefs.getKeys().where((key) => key.startsWith(prefix))) {
      await prefs.remove(key);
    }
  }

  String get active => _prefs.getString('${_prefix}active') ?? automatic;

  Map<String, String> get names => {
        if (_prefs.containsKey('${_prefix}queue.$automatic'))
          automatic: 'Last queue',
        for (final key in _prefs.getKeys())
          if (key.startsWith('${_prefix}name.'))
            key.substring('${_prefix}name.'.length): _prefs.getString(key)!,
      };

  PlaybackSession? read(String id) {
    final raw = _prefs.getString('${_prefix}queue.$id');
    if (raw == null) return null;
    final progress = _prefs.getString('${_prefix}progress.$id')?.split(':');
    return PlaybackSession.decode(
      raw,
      progressMs: progress != null &&
              progress.length == 2 &&
              progress.first == _prefs.getString('${_prefix}revision.$id')
          ? int.tryParse(progress.last)
          : null,
    );
  }

  // A small cursor is sufficient between queue or sound changes.
  Future<void> write(
    String id,
    PlaybackSession value, {
    required bool full,
  }) async {
    final key = '${_prefix}revision.$id';
    String? revision = _prefs.getString(key);
    if (full || revision == null) {
      revision = DateTime.now().microsecondsSinceEpoch.toString();
      await _check(_prefs.setString(key, revision));
      await _check(_prefs.setString('${_prefix}queue.$id', value.encode()));
    }
    await _check(
      _prefs.setString(
        '${_prefix}progress.$id',
        '$revision:${value.position.inMilliseconds}',
      ),
    );
  }

  Future<void> select(String id) =>
      _check(_prefs.setString('${_prefix}active', id));

  Future<void> rename(String id, String name) =>
      _check(_prefs.setString('${_prefix}name.$id', name));

  Future<void> remove(String id) async {
    for (final part in ['name', 'progress', 'revision', 'queue']) {
      await _check(_prefs.remove('$_prefix$part.$id'));
    }
  }

  Future<void> _check(Future<bool> write) async {
    if (!await write) throw StateError('Could not store playback session.');
  }
}
