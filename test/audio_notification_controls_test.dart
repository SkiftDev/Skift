import 'package:audio_service/audio_service.dart' as audio_svc;
import 'package:flutter_test/flutter_test.dart';
import 'package:just_audio/just_audio.dart' show ProcessingState;
import 'package:skift_app/core/audio/skift_audio_controller.dart';
import 'package:skift_app/core/audio/skift_audio_handler.dart';
import 'package:skift_app/core/models/media_track.dart';

void main() {
  group('SkiftAudioHandler.resolveArtworkUri', () {
    test('prefers existing local cover file as file:// URI', () {
      const track = MediaTrack(
        id: 'local_1',
        title: 'Local Track',
        artist: 'Artist',
        provider: TrackProvider.local,
        localFilePath: '/music/song.flac',
        localCoverPath: '/data/user/0/com.skift.app/covers/cover.jpg',
        artworkUrl: 'https://example.com/fallback.jpg',
      );

      final uri = SkiftAudioHandler.resolveArtworkUri(
        track,
        fileExists: (path) => path == '/data/user/0/com.skift.app/covers/cover.jpg',
      );

      expect(uri, isNotNull);
      expect(uri!.scheme, 'file');
      expect(uri.path, contains('cover.jpg'));
    });

    test('falls back to upgraded remote artwork URL when local file is absent', () {
      const track = MediaTrack(
        id: 'ytm_1',
        title: 'Blinding Lights',
        artist: 'The Weeknd',
        provider: TrackProvider.ytmusic,
        localCoverPath: '/missing/cover.jpg',
        artworkUrl: 'https://lh3.googleusercontent.com/abc=w60-h60-l90-rj',
      );

      final uri = SkiftAudioHandler.resolveArtworkUri(
        track,
        fileExists: (_) => false,
      );

      expect(
        uri.toString(),
        'https://lh3.googleusercontent.com/abc=w1200-h1200-l95-rj',
      );
    });

    test('returns null when no valid artwork is available', () {
      const track = MediaTrack(
        id: 'empty_1',
        title: 'No Art',
        artist: 'Artist',
        provider: TrackProvider.server,
      );

      expect(
        SkiftAudioHandler.resolveArtworkUri(track, fileExists: (_) => false),
        isNull,
      );
    });

    test('supports content:// local covers and videoId YouTube fallbacks', () {
      const contentTrack = MediaTrack(
        id: 'local_content',
        title: 'MediaStore Song',
        artist: 'Artist',
        provider: TrackProvider.local,
        localCoverPath: 'content://media/external/audio/albumart/42',
      );
      expect(
        SkiftAudioHandler.resolveArtworkUri(
          contentTrack,
          fileExists: (_) => false,
        ).toString(),
        'content://media/external/audio/albumart/42',
      );

      const ytNoUrl = MediaTrack(
        id: 'yt_only_id',
        title: 'AMENO',
        artist: 'Gabry Ponte',
        provider: TrackProvider.ytmusic,
        videoId: 'dQw4w9WgXcQ',
      );
      final candidates = SkiftAudioHandler.resolveArtworkCandidates(
        ytNoUrl,
        fileExists: (_) => false,
      );
      expect(
        candidates.map((u) => u.toString()).toList(),
        [
          'https://i.ytimg.com/vi/dQw4w9WgXcQ/sddefault.jpg',
          'https://i.ytimg.com/vi/dQw4w9WgXcQ/hqdefault.jpg',
        ],
      );
    });

    test('caches resolved remote artwork to file:// URI and preserves it across publishDuration', () async {
      List<Uri>? receivedCandidates;
      final handler = SkiftAudioHandler(
        artworkCacheResolver: (candidates) async {
          receivedCandidates = candidates;
          return '/tmp/cached_ameno.img';
        },
      );
      const track = MediaTrack(
        id: 'yt_ameno',
        title: 'AMENO',
        artist: 'Gabry Ponte',
        provider: TrackProvider.ytmusic,
        videoId: 'dQw4w9WgXcQ',
        artworkUrl: 'https://i.ytimg.com/vi/dQw4w9WgXcQ/hqdefault.jpg',
      );

      handler.publishCurrentTrack(track);
      await Future<void>.delayed(const Duration(milliseconds: 20));

      expect(receivedCandidates, isNotNull);
      expect(
        receivedCandidates!.map((u) => u.toString()),
        containsAllInOrder([
          'https://i.ytimg.com/vi/dQw4w9WgXcQ/maxresdefault.jpg',
          'https://i.ytimg.com/vi/dQw4w9WgXcQ/sddefault.jpg',
          'https://i.ytimg.com/vi/dQw4w9WgXcQ/hqdefault.jpg',
        ]),
      );
      expect(handler.mediaItem.value?.artUri?.scheme, 'file');
      expect(handler.mediaItem.value?.artUri?.path, contains('cached_ameno.img'));

      handler.publishDuration(const Duration(seconds: 170));
      expect(handler.mediaItem.value?.duration, const Duration(seconds: 170));
      expect(handler.mediaItem.value?.artUri?.scheme, 'file');
    });
  });

  group('SkiftAudioHandler.mediaItemFromTrack', () {
    test('maps regular track metadata and prefers resolved duration override', () {
      const track = MediaTrack(
        id: 'sc_42',
        title: 'Midnight Drive',
        artist: 'Kairo',
        album: 'Night Tapes',
        provider: TrackProvider.soundcloud,
        durationSec: 180,
        artworkUrl: 'https://i1.sndcdn.com/artworks-abc-large.jpg',
      );

      final item = SkiftAudioHandler.mediaItemFromTrack(
        track,
        overrideDuration: const Duration(seconds: 184),
        fileExists: (_) => false,
      );

      expect(item.id, 'sc_42');
      expect(item.title, 'Midnight Drive');
      expect(item.artist, 'Kairo');
      expect(item.album, 'Night Tapes');
      expect(item.duration, const Duration(seconds: 184));
      expect(item.isLive, isFalse);
      expect(item.artUri.toString(), 'https://i1.sndcdn.com/artworks-abc-t500x500.jpg');
    });

    test('maps live radio stream with null duration and isLive=true', () {
      const station = MediaTrack(
        id: 'radio_1',
        title: 'Wish 107.5 FM',
        artist: '',
        provider: TrackProvider.radio,
        isLive: true,
      );

      final item = SkiftAudioHandler.mediaItemFromTrack(
        station,
        overrideDuration: const Duration(seconds: 999),
        fileExists: (_) => false,
      );

      expect(item.duration, isNull);
      expect(item.isLive, isTrue);
      expect(item.artist, 'Live Radio');
      expect(item.album, 'Skift Live Radio');
    });
  });

  group('SkiftAudioHandler.buildPlaybackState', () {
    test('builds full transport and seek controls for playing multi-track queue', () {
      final state = SkiftAudioHandler.buildPlaybackState(
        hasTrack: true,
        isPlaying: true,
        isResolvingStream: false,
        keepForegroundDuringTransition: false,
        playerProcessingState: ProcessingState.ready,
        position: const Duration(seconds: 42),
        bufferedPosition: const Duration(seconds: 90),
        speed: 1.25,
        queueLength: 5,
        queueIndex: 2,
        isLive: false,
        isShuffled: true,
        repeatMode: PlaybackRepeatMode.one,
      );

      expect(state.playing, isTrue);
      expect(state.processingState, audio_svc.AudioProcessingState.ready);
      expect(
        state.controls,
        const [
          audio_svc.MediaControl.skipToPrevious,
          audio_svc.MediaControl.pause,
          audio_svc.MediaControl.skipToNext,
        ],
      );
      expect(state.androidCompactActionIndices, const [0, 1, 2]);
      expect(state.systemActions, contains(audio_svc.MediaAction.seek));
      expect(state.systemActions, contains(audio_svc.MediaAction.skipToNext));
      expect(state.systemActions, contains(audio_svc.MediaAction.skipToPrevious));
      expect(state.speed, 1.25);
      expect(state.queueIndex, 2);
      expect(state.repeatMode, audio_svc.AudioServiceRepeatMode.one);
      expect(state.shuffleMode, audio_svc.AudioServiceShuffleMode.all);
    });

    test('keeps ready state with play button when paused so lockscreen controls remain usable', () {
      final state = SkiftAudioHandler.buildPlaybackState(
        hasTrack: true,
        isPlaying: false,
        isResolvingStream: false,
        keepForegroundDuringTransition: false,
        playerProcessingState: ProcessingState.ready,
        position: const Duration(seconds: 30),
        bufferedPosition: const Duration(seconds: 60),
        speed: 1.0,
        queueLength: 1,
        queueIndex: 0,
        isLive: false,
        isShuffled: false,
        repeatMode: PlaybackRepeatMode.off,
      );

      expect(state.playing, isFalse);
      expect(state.processingState, audio_svc.AudioProcessingState.ready);
      expect(
        state.controls,
        const [
          audio_svc.MediaControl.skipToPrevious,
          audio_svc.MediaControl.play,
        ],
      );
      expect(state.androidCompactActionIndices, const [0, 1]);
      expect(state.systemActions, isNot(contains(audio_svc.MediaAction.skipToNext)));
    });

    test('pins playing=true with loading state during active track transitions for lock-screen stability', () {
      final state = SkiftAudioHandler.buildPlaybackState(
        hasTrack: true,
        isPlaying: false,
        isResolvingStream: true,
        keepForegroundDuringTransition: true,
        playerProcessingState: ProcessingState.idle,
        position: Duration.zero,
        bufferedPosition: Duration.zero,
        speed: 1.0,
        queueLength: 3,
        queueIndex: 1,
        isLive: false,
        isShuffled: false,
        repeatMode: PlaybackRepeatMode.all,
      );

      expect(state.playing, isTrue);
      expect(state.processingState, audio_svc.AudioProcessingState.loading);
    });

    test('disables seek and locks speed to 1.0 for live radio', () {
      final state = SkiftAudioHandler.buildPlaybackState(
        hasTrack: true,
        isPlaying: true,
        isResolvingStream: false,
        keepForegroundDuringTransition: false,
        playerProcessingState: ProcessingState.ready,
        position: const Duration(seconds: 10),
        bufferedPosition: const Duration(seconds: 12),
        speed: 1.5,
        queueLength: 4,
        queueIndex: 0,
        isLive: true,
        isShuffled: false,
        repeatMode: PlaybackRepeatMode.off,
      );

      expect(state.speed, 1.0);
      expect(state.systemActions, isNot(contains(audio_svc.MediaAction.seek)));
      expect(state.systemActions, isNot(contains(audio_svc.MediaAction.setSpeed)));
    });

    test('clears playing flag on error even if transition flag was set', () {
      final state = SkiftAudioHandler.buildPlaybackState(
        hasTrack: true,
        isPlaying: false,
        isResolvingStream: false,
        keepForegroundDuringTransition: true,
        playerProcessingState: ProcessingState.idle,
        position: Duration.zero,
        bufferedPosition: Duration.zero,
        speed: 1.0,
        queueLength: 2,
        queueIndex: 0,
        isLive: false,
        isShuffled: false,
        repeatMode: PlaybackRepeatMode.off,
        errorMessage: 'Network unreachable',
      );

      expect(state.playing, isFalse);
      expect(state.processingState, audio_svc.AudioProcessingState.error);
      expect(state.errorMessage, 'Network unreachable');
    });
  });

  group('SkiftAudioHandler command delegation & lifecycle', () {
    test('routes lock-screen and notification commands to delegate', () async {
      final handler = SkiftAudioHandler();
      final log = <String>[];
      Duration currentPos = const Duration(seconds: 40);
      const totalDur = Duration(seconds: 200);

      final delegate = SkiftMediaCommandDelegate(
        onPlay: () async => log.add('play'),
        onPause: () async => log.add('pause'),
        onStop: () async => log.add('stop'),
        onSeek: (pos) async {
          currentPos = pos;
          log.add('seek:${pos.inSeconds}');
        },
        onSkipToNext: () async => log.add('next'),
        onSkipToPrevious: () async => log.add('prev'),
        onSkipToQueueItem: (i) async => log.add('queue:$i'),
        onSetSpeed: (s) async => log.add('speed:$s'),
        onLockAction: (action) async => log.add(action.name),
        onSetRepeatMode: (m) => log.add('repeat:${m.name}'),
        onSetShuffleMode: (e) => log.add('shuffle:$e'),
        readPosition: () => currentPos,
        readDuration: () => totalDur,
        isCurrentTrackLive: () => false,
      );

      handler.attachDelegate(delegate);

      for (final name in ['favorite', 'shuffle', 'repeat', 'invalid']) {
        await handler.customAction('skift.$name');
      }
      expect(log, ['favorite', 'shuffle', 'repeat']);
      log.clear();
      await handler.play();
      await handler.pause();
      await handler.seek(const Duration(seconds: 95));
      await handler.fastForward();
      await handler.rewind();
      await handler.skipToNext();
      await handler.skipToPrevious();
      await handler.skipToQueueItem(3);
      await handler.setSpeed(1.25);
      await handler.setRepeatMode(audio_svc.AudioServiceRepeatMode.one);
      await handler.setShuffleMode(audio_svc.AudioServiceShuffleMode.all);

      expect(log, [
        'play',
        'pause',
        'seek:95',
        'seek:110',
        'seek:95',
        'next',
        'prev',
        'queue:3',
        'speed:1.25',
        'repeat:one',
        'shuffle:true',
      ]);

      // onTaskRemoved keeps playing audio alive, stops paused audio
      handler.publishPlaybackState(
        SkiftAudioHandler.buildPlaybackState(
          hasTrack: true,
          isPlaying: true,
          isResolvingStream: false,
          keepForegroundDuringTransition: false,
          playerProcessingState: ProcessingState.ready,
          position: Duration.zero,
          bufferedPosition: Duration.zero,
          speed: 1.0,
          queueLength: 1,
          queueIndex: 0,
          isLive: false,
          isShuffled: false,
          repeatMode: PlaybackRepeatMode.off,
        ),
      );
      await handler.onTaskRemoved();
      expect(log.where((e) => e == 'stop'), isEmpty);

      handler.publishPlaybackState(
        SkiftAudioHandler.buildPlaybackState(
          hasTrack: true,
          isPlaying: false,
          isResolvingStream: false,
          keepForegroundDuringTransition: false,
          playerProcessingState: ProcessingState.ready,
          position: Duration.zero,
          bufferedPosition: Duration.zero,
          speed: 1.0,
          queueLength: 1,
          queueIndex: 0,
          isLive: false,
          isShuffled: false,
          repeatMode: PlaybackRepeatMode.off,
        ),
      );
      await handler.onTaskRemoved();
      expect(log.last, 'stop');
      expect(
        handler.playbackState.value.processingState,
        audio_svc.AudioProcessingState.idle,
      );

      handler.detachDelegate(delegate);
    });

    test('publishDuration updates non-live mediaItem duration and skips live streams', () {
      final handler = SkiftAudioHandler();
      const track = MediaTrack(
        id: 't1',
        title: 'Track 1',
        artist: 'Artist 1',
        provider: TrackProvider.local,
        localFilePath: '/a.mp3',
      );
      handler.publishCurrentTrack(track);
      expect(handler.mediaItem.value?.duration, isNull);

      handler.publishDuration(const Duration(seconds: 215));
      expect(handler.mediaItem.value?.duration, const Duration(seconds: 215));

      const live = MediaTrack(
        id: 'r1',
        title: 'Live FM',
        artist: 'Radio',
        provider: TrackProvider.radio,
        isLive: true,
      );
      handler.publishCurrentTrack(live);
      handler.publishDuration(const Duration(seconds: 500));
      expect(handler.mediaItem.value?.duration, isNull);
    });
  });
}
