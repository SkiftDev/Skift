import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:just_audio/just_audio.dart';
import 'package:skift_app/core/audio/skift_audio_controller.dart';
import 'package:skift_app/core/audio/skift_sound_lab_dsp.dart';
import 'package:skift_app/core/config/app_config.dart';
import 'package:skift_app/core/models/audio_fx_state.dart';
import 'package:skift_app/core/models/media_track.dart';
import 'package:skift_app/core/network/direct_soundcloud_client.dart';
import 'package:skift_app/core/network/direct_ytmusic_client.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Lightweight deterministic fake mimicking real `just_audio` behavior:
/// - Keeps [playing] == `true` when entering [ProcessingState.completed]
/// - Short-circuits `play()` when [playing] is already `true` (just like
///   `just_audio.dart`'s `if (playing) return;` guard)
/// - Records every native command so tests can verify exact call order
///   (e.g. `pause -> seek(0) -> setVolume(1.0) -> setLoopMode -> play`).
class _FakeJustAudioPlayer implements AudioPlayer {
  final StreamController<Duration> _posCtrl =
      StreamController<Duration>.broadcast();
  final StreamController<Duration?> _durCtrl =
      StreamController<Duration?>.broadcast();
  final StreamController<PlayerState> _stateCtrl =
      StreamController<PlayerState>.broadcast();
  final StreamController<PlaybackEvent> _eventCtrl =
      StreamController<PlaybackEvent>.broadcast();
  final StreamController<double> _speedCtrl =
      StreamController<double>.broadcast();
  final StreamController<int?> _sessionCtrl =
      StreamController<int?>.broadcast();

  final List<String> log = <String>[];
  bool _playing = false;
  ProcessingState _processingState = ProcessingState.ready;
  LoopMode _loopMode = LoopMode.off;
  double _volume = 1.0;
  double _speed = 1.0;
  double _pitch = 1.0;
  Duration _position = Duration.zero;
  final Duration _bufferedPosition = Duration.zero;
  bool failSeekAfterCompleted = false;

  void emitState(bool playing, ProcessingState processingState) {
    _playing = playing;
    _processingState = processingState;
    _stateCtrl.add(PlayerState(playing, processingState));
  }

  void setVolumeForTest(double v) => _volume = v;

  @override
  bool get playing => _playing;

  @override
  ProcessingState get processingState => _processingState;

  @override
  LoopMode get loopMode => _loopMode;

  @override
  double get volume => _volume;

  @override
  double get speed => _speed;

  @override
  Duration get position => _position;

  @override
  Duration get bufferedPosition => _bufferedPosition;

  @override
  int? get androidAudioSessionId => null;

  @override
  Stream<Duration> get positionStream => _posCtrl.stream;

  @override
  Stream<Duration?> get durationStream => _durCtrl.stream;

  @override
  Stream<PlayerState> get playerStateStream => _stateCtrl.stream;

  @override
  Stream<PlaybackEvent> get playbackEventStream => _eventCtrl.stream;

  @override
  Stream<double> get speedStream => _speedCtrl.stream;

  @override
  Stream<int?> get androidAudioSessionIdStream => _sessionCtrl.stream;

  @override
  Future<void> setLoopMode(LoopMode mode) async {
    _loopMode = mode;
    log.add('setLoopMode:${mode.name}');
  }

  @override
  Future<void> setVolume(double volume) async {
    _volume = volume;
    log.add('setVolume:${volume.toStringAsFixed(2)}');
  }

  @override
  Future<void> setSpeed(double speed) async {
    _speed = speed;
    if (!_speedCtrl.isClosed) _speedCtrl.add(speed);
  }

  @override
  double get pitch => _pitch;

  @override
  Future<void> setPitch(double pitch) async {
    _pitch = pitch;
  }

  @override
  Future<void> setSpeedAndPitch(double speed, double pitch) async {
    log.add('rate:$speed/$pitch');
    _pitch = pitch;
    await setSpeed(speed);
  }

  @override
  Future<void> pause() async {
    log.add('pause');
    _playing = false;
    if (!_stateCtrl.isClosed) {
      _stateCtrl.add(PlayerState(false, _processingState));
    }
  }

  @override
  Future<void> stop() async {
    log.add('stop');
    _playing = false;
    _processingState = ProcessingState.idle;
    if (!_stateCtrl.isClosed) {
      _stateCtrl.add(PlayerState(false, ProcessingState.idle));
    }
  }

  @override
  Future<void> seek(Duration? position, {int? index}) async {
    final target = position ?? Duration.zero;
    log.add('seek:${target.inMilliseconds}');
    if (failSeekAfterCompleted &&
        _processingState == ProcessingState.completed) {
      return; // Simulates ended remote stream refusing to leave completed
    }
    _position = target;
    if (_processingState == ProcessingState.completed) {
      _processingState = ProcessingState.ready;
    }
    if (!_posCtrl.isClosed) _posCtrl.add(target);
    if (!_stateCtrl.isClosed) {
      _stateCtrl.add(PlayerState(_playing, _processingState));
    }
  }

  @override
  Future<void> play() async {
    if (_playing) {
      log.add('play:NOOP_ALREADY_PLAYING');
      return;
    }
    log.add('play:STARTED');
    _playing = true;
    if (!_stateCtrl.isClosed) {
      _stateCtrl.add(PlayerState(true, _processingState));
    }
  }

  @override
  Future<void> dispose() async {
    await _posCtrl.close();
    await _durCtrl.close();
    await _stateCtrl.close();
    await _eventCtrl.close();
    await _speedCtrl.close();
    await _sessionCtrl.close();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  const trackA = MediaTrack(
    id: 'track_a',
    title: 'Neon Horizon',
    artist: 'Skift',
    provider: TrackProvider.ytmusic,
    videoId: 'vid_a',
    durationSec: 210,
  );
  const trackB = MediaTrack(
    id: 'track_b',
    title: 'Midnight Vinyl',
    artist: 'Skift',
    provider: TrackProvider.ytmusic,
    videoId: 'vid_b',
    durationSec: 195,
  );
  const liveTrack = MediaTrack(
    id: 'radio_1',
    title: 'Skift FM',
    artist: 'Live',
    provider: TrackProvider.radio,
    isLive: true,
  );

  group('SkiftAudioController repeat helpers', () {
    test('resolvePlayerLoopMode uses native LoopMode.one for Repeat One and single-track Repeat All', () {
      expect(
        SkiftAudioController.resolvePlayerLoopMode(
          repeatMode: PlaybackRepeatMode.off,
          currentTrack: trackA,
          queueLength: 1,
        ),
        LoopMode.off,
      );
      expect(
        SkiftAudioController.resolvePlayerLoopMode(
          repeatMode: PlaybackRepeatMode.one,
          currentTrack: trackA,
          queueLength: 5,
        ),
        LoopMode.one,
      );
      expect(
        SkiftAudioController.resolvePlayerLoopMode(
          repeatMode: PlaybackRepeatMode.all,
          currentTrack: trackA,
          queueLength: 1,
        ),
        LoopMode.one,
      );
      expect(
        SkiftAudioController.resolvePlayerLoopMode(
          repeatMode: PlaybackRepeatMode.all,
          currentTrack: trackA,
          queueLength: 3,
        ),
        LoopMode.off,
      );
      expect(
        SkiftAudioController.resolvePlayerLoopMode(
          repeatMode: PlaybackRepeatMode.one,
          currentTrack: liveTrack,
          queueLength: 1,
        ),
        LoopMode.off,
      );
    });

    test('peekUpcomingTrack does not prefetch related tracks when Repeat All is active on a 1-track queue', () {
      final upcoming = SkiftAudioController.peekUpcomingTrack(
        const PlaybackState(
          currentTrack: trackA,
          queue: [trackA],
          queueIndex: 0,
          repeatMode: PlaybackRepeatMode.all,
          autoplayRelated: true,
          relatedTracks: [trackB],
        ),
      );
      expect(upcoming, isNull);
    });
  });

  group('SkiftAudioController repeat playback reliability', () {
    SkiftAudioController createController(_FakeJustAudioPlayer fakePlayer) {
      return SkiftAudioController(
        readConfig: () => const SkiftAppConfig(apiBaseUrl: ''),
        readFx: () => AudioFxState(),
        ytMusicClient: DirectYtMusicClient(),
        soundCloudClient: DirectSoundCloudClient(),
        initialLastPlayedTrack: trackA,
        autoHydrateLastPlayed: false,
        audioPlayer: fakePlayer,
      );
    }

    test('Nightcore switches once per change without interrupting playback', () async {
      final player = _FakeJustAudioPlayer();
      final ctrl = createController(player);
      addTearDown(ctrl.dispose);
      player.emitState(true, ProcessingState.ready);
      await Future<void>.delayed(Duration.zero);
      player.log.clear();

      await ctrl.applySpeedAndPitch(speed: 1.2, pitch: 1.19);
      await ctrl.applySpeedAndPitch(speed: 1.2, pitch: 1.19);
      await ctrl.applySpeedAndPitch(speed: 1, pitch: 1);

      expect(player.log, ['rate:1.2/1.19', 'rate:1.0/1.0']);
      expect(player.playing, isTrue);
    });

    test('setRepeatMode syncs native LoopMode and handles Repeat One across multiple consecutive completions without silent no-op play()', () async {
      final fakePlayer = _FakeJustAudioPlayer();
      final ctrl = createController(fakePlayer);
      addTearDown(ctrl.dispose);

      // Simulate active playback with accidentally ducked/muted volume
      fakePlayer.setVolumeForTest(0.0);
      fakePlayer.emitState(true, ProcessingState.ready);
      await Future<void>.delayed(const Duration(milliseconds: 20));

      ctrl.setRepeatMode(PlaybackRepeatMode.one);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(fakePlayer.loopMode, LoopMode.one);

      // 1st completion (exact just_audio state: playing == true, state == completed)
      fakePlayer.log.clear();
      fakePlayer.emitState(true, ProcessingState.completed);
      await Future<void>.delayed(const Duration(milliseconds: 50));

      expect(fakePlayer.log, contains('pause'));
      expect(fakePlayer.log, contains('seek:0'));
      expect(fakePlayer.log, contains('setVolume:1.00'));
      expect(fakePlayer.log, contains('play:STARTED'));
      expect(fakePlayer.log, isNot(contains('play:NOOP_ALREADY_PLAYING')));
      expect(fakePlayer.playing, isTrue);
      expect(fakePlayer.processingState, ProcessingState.ready);

      // 2nd consecutive completion must ALSO repeat (previously broken by _completedHandledForSeq latch!)
      fakePlayer.log.clear();
      fakePlayer.emitState(true, ProcessingState.completed);
      await Future<void>.delayed(const Duration(milliseconds: 50));

      expect(fakePlayer.log, contains('pause'));
      expect(fakePlayer.log, contains('seek:0'));
      expect(fakePlayer.log, contains('play:STARTED'));
      expect(fakePlayer.log, isNot(contains('play:NOOP_ALREADY_PLAYING')));
      expect(fakePlayer.playing, isTrue);

      // 3rd consecutive completion still repeats cleanly
      fakePlayer.log.clear();
      fakePlayer.emitState(true, ProcessingState.completed);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(fakePlayer.log, contains('play:STARTED'));
      expect(fakePlayer.playing, isTrue);
    });

    test('Repeat All on a single-track queue enables native LoopMode.one and switches to LoopMode.off once another track is queued', () async {
      final fakePlayer = _FakeJustAudioPlayer();
      final ctrl = createController(fakePlayer);
      addTearDown(ctrl.dispose);

      ctrl.setRepeatMode(PlaybackRepeatMode.all);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(fakePlayer.loopMode, LoopMode.one);

      // Adding a second track switches to LoopMode.off so queue advances cleanly
      ctrl.addToQueue(trackB);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(fakePlayer.loopMode, LoopMode.off);

      // Switching back to Repeat One re-enables LoopMode.one even on multi-track queue
      ctrl.setRepeatMode(PlaybackRepeatMode.one);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(fakePlayer.loopMode, LoopMode.one);
    });

    test('pressing play() when player is stuck at ProcessingState.completed restarts audibly instead of no-oping', () async {
      final fakePlayer = _FakeJustAudioPlayer();
      final ctrl = createController(fakePlayer);
      addTearDown(ctrl.dispose);

      fakePlayer.emitState(true, ProcessingState.completed);
      await Future<void>.delayed(const Duration(milliseconds: 40));
      fakePlayer.log.clear();

      // Simulate user hitting Play while player is at completed
      fakePlayer.emitState(true, ProcessingState.completed);
      await ctrl.play();
      await Future<void>.delayed(const Duration(milliseconds: 40));

      expect(fakePlayer.log, contains('pause'));
      expect(fakePlayer.log, contains('seek:0'));
      expect(fakePlayer.log, contains('play:STARTED'));
      expect(fakePlayer.log, isNot(contains('play:NOOP_ALREADY_PLAYING')));
    });

    test('fine-grain setPlayerVolume and toggleMute persist cleanly across track repeats', () async {
      final fakePlayer = _FakeJustAudioPlayer();
      final ctrl = createController(fakePlayer);
      addTearDown(ctrl.dispose);

      await ctrl.setPlayerVolume(0.37);
      expect(ctrl.state.playerVolume, closeTo(0.37, 0.001));
      expect(fakePlayer.volume, closeTo(0.37, 0.001));

      // Repeating must preserve user's 37% gain instead of resetting to 100%
      ctrl.setRepeatMode(PlaybackRepeatMode.one);
      fakePlayer.emitState(true, ProcessingState.ready);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      fakePlayer.emitState(true, ProcessingState.completed);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(fakePlayer.volume, closeTo(0.37, 0.001));

      // Toggle mute -> 0.0, toggle again -> restores 0.37
      await ctrl.toggleMute();
      expect(ctrl.state.playerVolume, 0.0);
      expect(fakePlayer.volume, 0.0);

      await ctrl.toggleMute();
      expect(ctrl.state.playerVolume, closeTo(0.37, 0.001));
      expect(fakePlayer.volume, closeTo(0.37, 0.001));

      // Clamps upper bound at 1.00 (100%)
      await ctrl.setPlayerVolume(1.65);
      expect(ctrl.state.playerVolume, closeTo(1.0, 0.001));
      expect(fakePlayer.volume, closeTo(1.0, 0.001));

      await ctrl.setPlayerVolume(2.6);
      expect(ctrl.state.playerVolume, closeTo(1.0, 0.001));
      expect(fakePlayer.volume, closeTo(1.0, 0.001));

      // Repeat and mute/unmute preserve 80% volume cleanly
      await ctrl.setPlayerVolume(0.80);
      fakePlayer.emitState(true, ProcessingState.ready);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      fakePlayer.emitState(true, ProcessingState.completed);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(ctrl.state.playerVolume, closeTo(0.80, 0.001));
      expect(fakePlayer.volume, closeTo(0.80, 0.001));

      await ctrl.toggleMute();
      expect(ctrl.state.playerVolume, 0.0);
      expect(fakePlayer.volume, 0.0);

      await ctrl.toggleMute();
      expect(ctrl.state.playerVolume, closeTo(0.80, 0.001));
      expect(fakePlayer.volume, closeTo(0.80, 0.001));

      // DSP payload serializer includes volumeBoost only when explicitly provided
      final withBoost = SkiftSoundLabDsp.serializeParams(
        AudioFxState(),
        isLiveTrack: false,
        volumeBoost: 1.8,
      );
      expect(withBoost['volumeBoost'], closeTo(1.8, 0.001));

      final withoutBoost = SkiftSoundLabDsp.serializeParams(
        AudioFxState(),
        isLiveTrack: false,
      );
      expect(withoutBoost.containsKey('volumeBoost'), isFalse);
    });
  });
}
