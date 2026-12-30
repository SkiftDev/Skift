import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io';

import 'package:audio_service/audio_service.dart' as audio_svc;
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show Color;
import 'package:just_audio/just_audio.dart' show ProcessingState;
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';

import '../models/artwork_url_resolver.dart';
import '../models/media_track.dart';
import '../models/music_style.dart';
import 'skift_audio_controller.dart' show PlaybackRepeatMode;

/// Callback contract linking remote OS media controls (Android notification
/// shade, lock screen, Bluetooth/headset buttons, iOS Control Center & Lock
/// Screen) back into [SkiftAudioController].
class SkiftMediaCommandDelegate {
  const SkiftMediaCommandDelegate({
    required this.onPlay,
    required this.onPause,
    required this.onStop,
    required this.onSeek,
    required this.onSkipToNext,
    required this.onSkipToPrevious,
    required this.onSkipToQueueItem,
    required this.onSetSpeed,
    this.onLockAction,
    required this.onSetRepeatMode,
    required this.onSetShuffleMode,
    required this.readPosition,
    required this.readDuration,
    required this.isCurrentTrackLive,
    this.readSeekStep,
  });

  final Future<void> Function() onPlay;
  final Future<void> Function() onPause;
  final Future<void> Function() onStop;
  final Future<void> Function(Duration position) onSeek;
  final Future<void> Function() onSkipToNext;
  final Future<void> Function() onSkipToPrevious;
  final Future<void> Function(int index) onSkipToQueueItem;
  final Future<void> Function(double speed) onSetSpeed;
  final Future<void> Function(LockAction)? onLockAction;
  final void Function(PlaybackRepeatMode mode) onSetRepeatMode;
  final void Function(bool enabled) onSetShuffleMode;
  final Duration Function() readPosition;
  final Duration Function() readDuration;
  final bool Function() isCurrentTrackLive;
  final Duration Function()? readSeekStep;
}

/// Native OS media-session bridge powered by `audio_service`.
///
/// Publishes current track metadata, artwork, queue, and playback state to:
/// - Android foreground media notification (notification shade & lock screen,
///   with `VISIBILITY_PUBLIC` and MediaStyle controls)
/// - iOS `MPNowPlayingInfoCenter` & `MPRemoteCommandCenter` (Control Center,
///   Notification Center, and Lock Screen)
/// - Headset / Bluetooth / car media buttons
class SkiftAudioHandler extends audio_svc.BaseAudioHandler
    with audio_svc.QueueHandler, audio_svc.SeekHandler {
  SkiftAudioHandler({
    @visibleForTesting
    Future<String?> Function(List<Uri> candidates)? artworkCacheResolver,
  }) : _artworkCacheResolver = artworkCacheResolver;

  static const String androidChannelId = 'com.skift.app.channel.audio';
  static const String androidChannelName = 'Skift Playback';
  static const String androidChannelDescription =
      'Music and live radio playback controls in the notification shade and lock screen.';
  static const String androidNotificationIcon = 'drawable/ic_stat_skift';
  static const Color androidNotificationColor = Color(0xFF824F9E);
  static const Duration seekStepInterval = Duration(seconds: 15);
  static const int _maxCachedArtworkEntries = 32;

  final Future<String?> Function(List<Uri> candidates)? _artworkCacheResolver;
  SkiftMediaCommandDelegate? _delegate;
  bool _notificationPermissionChecked = false;
  List<String> _lastQueueSignature = const [];
  MusicStyle? _lastQueueStyle;
  final LinkedHashMap<String, String> _cachedArtPaths =
      LinkedHashMap<String, String>();
  int _artResolveGeneration = 0;

  static bool get isSupportedPlatform =>
      !kIsWeb && (Platform.isAndroid || Platform.isIOS || Platform.isMacOS);

  /// Initializes the singleton `audio_service` background media handler once
  /// during app startup (`main.dart`). Returns `null` on unsupported platforms
  /// (Web/Windows/Linux) or if initialization fails so startup never blocks.
  static Future<SkiftAudioHandler?> init() async {
    if (!isSupportedPlatform) return null;
    try {
      return await audio_svc.AudioService.init<SkiftAudioHandler>(
        builder: SkiftAudioHandler.new,
        config: const audio_svc.AudioServiceConfig(
          androidNotificationChannelId: androidChannelId,
          androidNotificationChannelName: androidChannelName,
          androidNotificationChannelDescription: androidChannelDescription,
          androidNotificationIcon: androidNotificationIcon,
          notificationColor: androidNotificationColor,
          androidShowNotificationBadge: false,
          androidNotificationClickStartsActivity: true,
          androidNotificationOngoing: false,
          // Keep foreground service attached across track transitions & pauses so
          // Android 12-15 never throws ForegroundServiceStartNotAllowedException
          // when auto-advancing to the next track while backgrounded/locked.
          androidStopForegroundOnPause: false,
          artDownscaleWidth: 512,
          artDownscaleHeight: 512,
          fastForwardInterval: seekStepInterval,
          rewindInterval: seekStepInterval,
        ),
      );
    } catch (error, stackTrace) {
      debugPrint('SkiftAudioHandler.init failed: $error\n$stackTrace');
      return null;
    }
  }

  void attachDelegate(SkiftMediaCommandDelegate delegate) {
    _delegate = delegate;
  }

  void detachDelegate(SkiftMediaCommandDelegate delegate) {
    if (identical(_delegate, delegate)) {
      _delegate = null;
    }
  }

  /// Requests Android 13+ (`POST_NOTIFICATIONS`) runtime permission once when
  /// playback starts so the system media notification & lock-screen widget are
  /// not suppressed. If permission is newly granted while media is active,
  /// re-publishes metadata and state so the notification appears immediately.
  Future<void> ensureAndroidNotificationPermission() async {
    if (kIsWeb || !Platform.isAndroid) return;
    if (_notificationPermissionChecked) return;
    _notificationPermissionChecked = true;
    try {
      final status = await Permission.notification.status;
      if (status.isGranted) return;
      final requested = await Permission.notification.request();
      if (requested.isGranted) {
        final activeItem = mediaItem.valueOrNull;
        final activeState = playbackState.valueOrNull;
        if (activeItem != null &&
            activeState != null &&
            activeState.processingState !=
                audio_svc.AudioProcessingState.idle) {
          mediaItem.add(activeItem);
          playbackState.add(activeState.copyWith());
        }
      }
    } catch (_) {
      // Non-fatal in tests or on Android versions without runtime permission.
    }
  }

  /// Returns ordered artwork URI candidates (`file://`, `content://`, or
  /// `https://`) from sharpest primary to safest fallback (including YouTube
  /// `videoId` thumbnails when `maxresdefault.jpg` 404s or `artworkUrl` is empty).
  @visibleForTesting
  static List<Uri> resolveArtworkCandidates(
    MediaTrack track, {
    bool Function(String path)? fileExists,
  }) {
    final checkExists =
        fileExists ?? (String path) => !kIsWeb && File(path).existsSync();
    final out = <Uri>[];
    final seen = <String>{};

    void addUri(Uri? uri) {
      if (uri == null) return;
      final key = uri.toString();
      if (key.isEmpty || !seen.add(key)) return;
      out.add(uri);
    }

    final localRaw = track.localCoverPath.trim();
    if (localRaw.isNotEmpty) {
      if (localRaw.startsWith('content://')) {
        addUri(Uri.tryParse(localRaw));
      } else {
        String filePath = localRaw;
        if (localRaw.startsWith('file://')) {
          try {
            filePath = Uri.parse(localRaw).toFilePath();
          } catch (_) {
            filePath = localRaw.replaceFirst('file://', '');
          }
        }
        if (filePath.isNotEmpty && checkExists(filePath)) {
          addUri(Uri.file(filePath));
        }
      }
    }

    final rawUrl = track.artworkUrl.trim();
    if (rawUrl.isNotEmpty &&
        (rawUrl.startsWith('http://') ||
            rawUrl.startsWith('https://') ||
            rawUrl.startsWith('//'))) {
      for (final candidate in ArtworkUrlResolver.candidatesFor(rawUrl)) {
        final parsed = Uri.tryParse(candidate);
        if (parsed != null &&
            (parsed.scheme == 'http' || parsed.scheme == 'https') &&
            parsed.host.isNotEmpty) {
          addUri(parsed);
        }
      }
    }

    final videoId = (track.videoId ?? '').trim();
    if (videoId.length == 11 &&
        RegExp(r'^[A-Za-z0-9_-]{11}$').hasMatch(videoId)) {
      addUri(Uri.parse('https://i.ytimg.com/vi/$videoId/sddefault.jpg'));
      addUri(Uri.parse('https://i.ytimg.com/vi/$videoId/hqdefault.jpg'));
    }

    return out;
  }

  /// Resolves a track's artwork to a `file://`, `content://`, or `https://` URI
  /// suitable for `audio_service`'s native notification & lock-screen loader.
  @visibleForTesting
  static Uri? resolveArtworkUri(
    MediaTrack track, {
    bool Function(String path)? fileExists,
  }) {
    final candidates = resolveArtworkCandidates(track, fileExists: fileExists);
    return candidates.isEmpty ? null : candidates.first;
  }

  /// Converts a Skift [MediaTrack] into an `audio_service` [MediaItem].
  @visibleForTesting
  static audio_svc.MediaItem mediaItemFromTrack(
    MediaTrack track, {
    Duration? overrideDuration,
    MusicStyle style = const MusicStyle(),
    bool Function(String path)? fileExists,
  }) {
    final hidden = style.lockDetails == LockDetails.hidden;
    final cleanTitle = track.title.trim();
    final cleanArtist = track.artist.trim();
    final cleanAlbum = track.album.trim();

    Duration? resolvedDuration;
    if (!track.isLive) {
      if (overrideDuration != null && overrideDuration > Duration.zero) {
        resolvedDuration = overrideDuration;
      } else if (track.durationSec > 0) {
        resolvedDuration = Duration(seconds: track.durationSec);
      }
    }

    return audio_svc.MediaItem(
      id: track.id,
      title: hidden
          ? 'Skift'
          : style.title(cleanTitle.isNotEmpty ? cleanTitle : 'Unknown Track'),
      artist: hidden
          ? 'Private playback'
          : style.artist(
              cleanArtist.isNotEmpty
                  ? cleanArtist
                  : (track.isLive ? 'Live Radio' : 'Unknown Artist'),
            ),
      album: hidden
          ? null
          : cleanAlbum.isNotEmpty
              ? cleanAlbum
              : (track.isLive ? 'Skift Live Radio' : 'Skift'),
      duration: resolvedDuration,
      artUri: style.lockDetails == LockDetails.full
          ? resolveArtworkUri(track, fileExists: fileExists)
          : null,
      playable: true,
      isLive: track.isLive,
      extras: <String, dynamic>{
        'provider': track.provider.name,
        'isLive': track.isLive,
      },
    );
  }

  /// Maps `just_audio` + controller state into an `audio_service`
  /// [PlaybackState] with full notification, lock-screen, and seekbar support.
  static audio_svc.PlaybackState buildPlaybackState({
    required bool hasTrack,
    required bool isPlaying,
    required bool isResolvingStream,
    required bool keepForegroundDuringTransition,
    required ProcessingState playerProcessingState,
    required Duration position,
    required Duration bufferedPosition,
    required double speed,
    required int queueLength,
    required int queueIndex,
    required bool isLive,
    required bool isShuffled,
    required PlaybackRepeatMode repeatMode,
    bool hasRelatedNext = false,
    LockAction firstAction = LockAction.none,
    LockAction secondAction = LockAction.none,
    bool favorite = false,
    String? errorMessage,
  }) {
    if (!hasTrack) {
      return audio_svc.PlaybackState(
        controls: const [],
        systemActions: const {},
        processingState: audio_svc.AudioProcessingState.idle,
        playing: false,
        updatePosition: Duration.zero,
        bufferedPosition: Duration.zero,
        speed: 1.0,
      );
    }

    final bool hasError = errorMessage != null && errorMessage.isNotEmpty;
    final bool effectivePlaying =
        hasError ? false : (isPlaying || keepForegroundDuringTransition);

    final audio_svc.AudioProcessingState mappedProcessing;
    if (hasError && !isPlaying) {
      mappedProcessing = audio_svc.AudioProcessingState.error;
    } else if (isResolvingStream) {
      mappedProcessing = audio_svc.AudioProcessingState.loading;
    } else {
      mappedProcessing = switch (playerProcessingState) {
        ProcessingState.idle => effectivePlaying
            ? audio_svc.AudioProcessingState.loading
            : audio_svc.AudioProcessingState.ready,
        ProcessingState.loading => audio_svc.AudioProcessingState.loading,
        ProcessingState.buffering => audio_svc.AudioProcessingState.buffering,
        ProcessingState.ready => audio_svc.AudioProcessingState.ready,
        ProcessingState.completed => audio_svc.AudioProcessingState.completed,
      };
    }

    final bool hasMultipleTracks = queueLength > 1;
    final bool canSkipNext = hasMultipleTracks || (!isLive && hasRelatedNext);
    final controls = <audio_svc.MediaControl>[
      audio_svc.MediaControl.skipToPrevious,
      effectivePlaying
          ? audio_svc.MediaControl.pause
          : audio_svc.MediaControl.play,
      if (canSkipNext) audio_svc.MediaControl.skipToNext,
      if (!isLive)
        for (final action in {firstAction, secondAction})
          if (action != LockAction.none)
            switch (action) {
              LockAction.rewind => audio_svc.MediaControl.rewind,
              LockAction.forward => audio_svc.MediaControl.fastForward,
              _ => audio_svc.MediaControl.custom(
                  name: 'skift.' + action.name,
                  androidIcon: 'drawable/audio_service_' +
                      switch (action) {
                        LockAction.favorite => favorite ? 'liked' : 'like',
                        LockAction.shuffle =>
                          isShuffled ? 'shuffle_on' : 'shuffle_off',
                        _ => 'repeat_' + repeatMode.name,
                      },
                  label: switch (action) {
                    LockAction.favorite =>
                      favorite ? 'Remove favorite' : 'Add favorite',
                    LockAction.shuffle =>
                      isShuffled ? 'Disable shuffle' : 'Enable shuffle',
                    _ => switch (repeatMode) {
                        PlaybackRepeatMode.off => 'Repeat all',
                        PlaybackRepeatMode.all => 'Repeat one',
                        PlaybackRepeatMode.one => 'Disable repeat'
                      },
                  }),
            },
    ];

    final compactIndices = canSkipNext ? const [0, 1, 2] : const [0, 1];

    final systemActions = <audio_svc.MediaAction>{
      audio_svc.MediaAction.play,
      audio_svc.MediaAction.pause,
      audio_svc.MediaAction.playPause,
      audio_svc.MediaAction.stop,
      audio_svc.MediaAction.skipToPrevious,
      if (canSkipNext) audio_svc.MediaAction.skipToNext,
      if (hasMultipleTracks) audio_svc.MediaAction.skipToQueueItem,
      if (!isLive) audio_svc.MediaAction.seek,
      if (!isLive) audio_svc.MediaAction.seekForward,
      if (!isLive) audio_svc.MediaAction.seekBackward,
      if (!isLive) audio_svc.MediaAction.setSpeed,
    };

    final mappedRepeat = switch (repeatMode) {
      PlaybackRepeatMode.off => audio_svc.AudioServiceRepeatMode.none,
      PlaybackRepeatMode.all => audio_svc.AudioServiceRepeatMode.all,
      PlaybackRepeatMode.one => audio_svc.AudioServiceRepeatMode.one,
    };

    final mappedShuffle = isShuffled
        ? audio_svc.AudioServiceShuffleMode.all
        : audio_svc.AudioServiceShuffleMode.none;

    final safeSpeed = isLive ? 1.0 : speed.clamp(0.5, 2.0);
    final safeQueueIndex =
        queueIndex >= 0 && queueIndex < queueLength ? queueIndex : null;

    return audio_svc.PlaybackState(
      controls: controls,
      systemActions: systemActions,
      androidCompactActionIndices: compactIndices,
      processingState: mappedProcessing,
      playing: effectivePlaying,
      updatePosition: position < Duration.zero ? Duration.zero : position,
      bufferedPosition:
          bufferedPosition < Duration.zero ? Duration.zero : bufferedPosition,
      speed: safeSpeed,
      queueIndex: safeQueueIndex,
      repeatMode: mappedRepeat,
      shuffleMode: mappedShuffle,
      errorMessage: hasError ? errorMessage : null,
    );
  }

  /// Updates the active OS notification / lock-screen metadata item.
  void publishCurrentTrack(
    MediaTrack? track, {
    Duration? overrideDuration,
    MusicStyle style = const MusicStyle(),
  }) {
    if (track == null) {
      _artResolveGeneration++;
      if (mediaItem.valueOrNull != null) {
        mediaItem.add(null);
      }
      return;
    }

    var next = mediaItemFromTrack(
      track,
      overrideDuration: overrideDuration,
      style: style,
    );

    final artKey = _artworkCacheKey(track);
    final cachedPath =
        style.lockDetails == LockDetails.full ? _cachedArtPaths[artKey] : null;
    if (cachedPath != null &&
        next.artUri != null &&
        next.artUri!.scheme != 'file' &&
        next.artUri!.scheme != 'content') {
      final exists = _artworkCacheResolver != null ||
          (!kIsWeb && File(cachedPath).existsSync());
      if (exists) {
        next = next.copyWith(artUri: Uri.file(cachedPath));
      } else {
        _cachedArtPaths.remove(artKey);
      }
    }

    final prev = mediaItem.valueOrNull;
    final unchanged = prev != null &&
        prev.id == next.id &&
        prev.title == next.title &&
        prev.artist == next.artist &&
        prev.album == next.album &&
        prev.duration == next.duration &&
        prev.artUri == next.artUri &&
        prev.isLive == next.isLive;
    if (!unchanged) {
      mediaItem.add(next);
    }

    if (style.lockDetails == LockDetails.full &&
        next.artUri != null &&
        (next.artUri!.scheme == 'http' || next.artUri!.scheme == 'https')) {
      final candidates = resolveArtworkCandidates(track)
          .where((u) => u.scheme == 'http' || u.scheme == 'https')
          .toList(growable: false);
      if (candidates.isNotEmpty) {
        final gen = ++_artResolveGeneration;
        unawaited(
          _cacheAndPublishArtwork(
            generation: gen,
            trackId: track.id,
            artKey: artKey,
            candidates: candidates,
          ),
        );
      }
    } else {
      _artResolveGeneration++;
    }
  }

  static String _artworkCacheKey(MediaTrack track) =>
      '${track.id}|${track.artworkUrl.trim()}|${(track.videoId ?? '').trim()}';

  Future<void> _cacheAndPublishArtwork({
    required int generation,
    required String trackId,
    required String artKey,
    required List<Uri> candidates,
  }) async {
    if (kIsWeb && _artworkCacheResolver == null) return;
    final resolver = _artworkCacheResolver ?? _downloadFirstValidArtwork;
    String? filePath;
    try {
      filePath = await resolver(candidates);
    } catch (_) {
      return;
    }
    if (filePath == null || filePath.isEmpty) return;
    if (generation != _artResolveGeneration) return;

    _rememberCachedArtPath(artKey, filePath);

    final current = mediaItem.valueOrNull;
    if (current == null || current.id != trackId || current.artUri == null) {
      return;
    }
    final fileUri = Uri.file(filePath);
    if (current.artUri == fileUri) return;
    mediaItem.add(current.copyWith(artUri: fileUri));
  }

  void _rememberCachedArtPath(String key, String path) {
    _cachedArtPaths.remove(key);
    _cachedArtPaths[key] = path;
    while (_cachedArtPaths.length > _maxCachedArtworkEntries) {
      _cachedArtPaths.remove(_cachedArtPaths.keys.first);
    }
  }

  static Future<String?> _downloadFirstValidArtwork(
    List<Uri> candidates,
  ) async {
    if (kIsWeb || candidates.isEmpty) return null;
    Directory cacheDir;
    try {
      final tmp = await getTemporaryDirectory();
      cacheDir =
          Directory('${tmp.path}${Platform.pathSeparator}skift_media_art');
      if (!cacheDir.existsSync()) {
        cacheDir.createSync(recursive: true);
      }
    } catch (_) {
      return null;
    }

    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 6)
      ..userAgent =
          'Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Mobile Safari/537.36';
    try {
      for (final uri in candidates) {
        final hash = sha1.convert(utf8.encode(uri.toString())).toString();
        final target =
            File('${cacheDir.path}${Platform.pathSeparator}$hash.img');
        if (target.existsSync() && target.lengthSync() > 128) {
          return target.path;
        }
        try {
          final request =
              await client.getUrl(uri).timeout(const Duration(seconds: 6));
          final response =
              await request.close().timeout(const Duration(seconds: 8));
          if (response.statusCode != HttpStatus.ok) {
            await response.drain<void>();
            continue;
          }
          final contentType =
              (response.headers.contentType?.mimeType ?? '').toLowerCase();
          if (contentType.isNotEmpty &&
              !contentType.startsWith('image/') &&
              contentType != 'application/octet-stream') {
            await response.drain<void>();
            continue;
          }
          final bytes = await consolidateHttpClientResponseBytes(response)
              .timeout(const Duration(seconds: 8));
          if (bytes.length < 128 || !_looksLikeImageBytes(bytes)) {
            continue;
          }
          final tmpFile =
              File('${cacheDir.path}${Platform.pathSeparator}$hash.tmp');
          await tmpFile.writeAsBytes(bytes, flush: true);
          await tmpFile.rename(target.path);
          _pruneArtCacheDir(cacheDir);
          return target.path;
        } catch (_) {
          continue;
        }
      }
    } finally {
      client.close(force: true);
    }
    return null;
  }

  static bool _looksLikeImageBytes(Uint8List bytes) {
    if (bytes.length < 12) return false;
    // JPEG (FF D8 FF)
    if (bytes[0] == 0xFF && bytes[1] == 0xD8 && bytes[2] == 0xFF) return true;
    // PNG (89 50 4E 47)
    if (bytes[0] == 0x89 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x4E &&
        bytes[3] == 0x47) {
      return true;
    }
    // WebP (RIFF....WEBP)
    if (bytes[0] == 0x52 &&
        bytes[1] == 0x49 &&
        bytes[2] == 0x46 &&
        bytes[3] == 0x46 &&
        bytes[8] == 0x57 &&
        bytes[9] == 0x45 &&
        bytes[10] == 0x42 &&
        bytes[11] == 0x50) {
      return true;
    }
    // GIF (GIF8)
    if (bytes[0] == 0x47 &&
        bytes[1] == 0x49 &&
        bytes[2] == 0x46 &&
        bytes[3] == 0x38) {
      return true;
    }
    return false;
  }

  static void _pruneArtCacheDir(Directory dir) {
    try {
      final files = dir
          .listSync()
          .whereType<File>()
          .where((f) => f.path.endsWith('.img'))
          .toList(growable: false);
      if (files.length <= _maxCachedArtworkEntries) return;
      final sorted = files.toList()
        ..sort((a, b) => b.lastModifiedSync().compareTo(a.lastModifiedSync()));
      for (final stale in sorted.skip(_maxCachedArtworkEntries)) {
        try {
          stale.deleteSync();
        } catch (_) {}
      }
    } catch (_) {}
  }

  /// Updates only the duration of the active [mediaItem] once `just_audio`
  /// resolves the real stream duration (required for Android seek bar display).
  void publishDuration(Duration duration) {
    final current = mediaItem.valueOrNull;
    if (current == null || current.isLive == true) return;
    if (duration <= Duration.zero || current.duration == duration) return;
    mediaItem.add(current.copyWith(duration: duration));
  }

  /// Publishes the active queue to the native MediaSession so Bluetooth/car
  /// heads-up displays and Android/iOS queue indices stay accurate.
  void publishQueue(
    List<MediaTrack> tracks, {
    MusicStyle style = const MusicStyle(),
  }) {
    final sig = tracks
        .map((t) => '${t.id}|${t.title}|${t.artist}|${t.effectiveArtwork}')
        .toList(growable: false);
    if (_lastQueueStyle?.mediaSignature == style.mediaSignature &&
        listEquals(sig, _lastQueueSignature)) {
      return;
    }
    _lastQueueStyle = style;
    _lastQueueSignature = sig;
    queue.add(
      tracks
          .map((t) => mediaItemFromTrack(t, style: style))
          .toList(growable: false),
    );
  }

  /// Publishes a playback state snapshot to Android & iOS media sessions.
  void publishPlaybackState(audio_svc.PlaybackState nextState) {
    playbackState.add(nextState);
  }

  // ---- Remote OS control callbacks ----

  @override
  Future<void> play() async {
    await _delegate?.onPlay();
  }

  @override
  Future<void> pause() async {
    await _delegate?.onPause();
  }

  @override
  Future<void> stop() async {
    await _delegate?.onStop();
    playbackState.add(
      buildPlaybackState(
        hasTrack: false,
        isPlaying: false,
        isResolvingStream: false,
        keepForegroundDuringTransition: false,
        playerProcessingState: ProcessingState.idle,
        position: Duration.zero,
        bufferedPosition: Duration.zero,
        speed: 1.0,
        queueLength: 0,
        queueIndex: -1,
        isLive: false,
        isShuffled: false,
        repeatMode: PlaybackRepeatMode.off,
      ),
    );
    await super.stop();
  }

  @override
  Future<void> seek(Duration position) async {
    await _delegate?.onSeek(position);
  }

  @override
  Future<void> skipToNext() async {
    await _delegate?.onSkipToNext();
  }

  @override
  Future<void> skipToPrevious() async {
    await _delegate?.onSkipToPrevious();
  }

  @override
  Future<void> skipToQueueItem(int index) async {
    await _delegate?.onSkipToQueueItem(index);
  }

  @override
  Future<void> fastForward() async {
    final delegate = _delegate;
    if (delegate == null || delegate.isCurrentTrackLive()) return;
    final current = delegate.readPosition();
    final total = delegate.readDuration();
    final step = delegate.readSeekStep?.call() ?? seekStepInterval;
    final target = current + step;
    final clamped = total > Duration.zero && target > total ? total : target;
    await delegate.onSeek(clamped);
  }

  @override
  Future<void> rewind() async {
    final delegate = _delegate;
    if (delegate == null || delegate.isCurrentTrackLive()) return;
    final current = delegate.readPosition();
    final step = delegate.readSeekStep?.call() ?? seekStepInterval;
    final target = current - step;
    await delegate.onSeek(target < Duration.zero ? Duration.zero : target);
  }

  @override
  Future<dynamic> customAction(String name,
      [Map<String, dynamic>? extras]) async {
    final delegate = _delegate;
    if (delegate == null || delegate.isCurrentTrackLive()) return;
    for (final action in const [
      LockAction.favorite,
      LockAction.shuffle,
      LockAction.repeat
    ]) {
      if (name == 'skift.' + action.name) {
        await delegate.onLockAction?.call(action);
        return;
      }
    }
  }

  @override
  Future<void> setSpeed(double speed) async {
    await _delegate?.onSetSpeed(speed);
  }

  @override
  Future<void> setRepeatMode(
    audio_svc.AudioServiceRepeatMode repeatMode,
  ) async {
    final mapped = switch (repeatMode) {
      audio_svc.AudioServiceRepeatMode.none => PlaybackRepeatMode.off,
      audio_svc.AudioServiceRepeatMode.one => PlaybackRepeatMode.one,
      audio_svc.AudioServiceRepeatMode.all ||
      audio_svc.AudioServiceRepeatMode.group =>
        PlaybackRepeatMode.all,
    };
    _delegate?.onSetRepeatMode(mapped);
  }

  @override
  Future<void> setShuffleMode(
    audio_svc.AudioServiceShuffleMode shuffleMode,
  ) async {
    final enabled = shuffleMode != audio_svc.AudioServiceShuffleMode.none;
    _delegate?.onSetShuffleMode(enabled);
  }

  @override
  Future<void> onNotificationDeleted() async {
    await stop();
  }

  @override
  Future<void> onTaskRemoved() async {
    if (!playbackState.value.playing) {
      await stop();
    }
  }
}
