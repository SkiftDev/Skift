import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:just_audio/just_audio.dart';
import 'package:skift_app/core/audio/automix.dart';
import 'package:skift_app/core/audio/skift_audio_controller.dart';
import 'package:skift_app/core/config/app_config.dart';
import 'package:skift_app/core/models/audio_fx_state.dart';
import 'package:skift_app/core/models/media_track.dart';
import 'package:skift_app/core/network/direct_soundcloud_client.dart';
import 'package:skift_app/core/network/direct_ytmusic_client.dart';
import 'package:shared_preferences/shared_preferences.dart';

// Keep the real just_audio lifecycle, streams and controller. Only the
// native decoder is simulated, with independently observable player gains.
const _prefix = 'com.ryanheise.just_audio';
const _duration = Duration(minutes: 3);
final _messenger =
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

class _Decoder {
  _Decoder(String id) {
    _messenger.setMockStreamHandler(
      EventChannel('$_prefix.events.$id'),
      MockStreamHandler.inline(onListen: (_, sink) => _events = sink),
    );
    _messenger.setMockStreamHandler(
      EventChannel('$_prefix.data.$id'),
      MockStreamHandler.inline(onListen: (_, __) {}),
    );
    _messenger.setMockMethodCallHandler(
      MethodChannel('$_prefix.methods.$id'),
      (call) async {
        switch (call.method) {
          case 'load':
            position(Duration.zero);
            return {'duration': _duration.inMicroseconds};
          case 'play':
            playing = true;
            volumeAtStart = volume;
            if (!started.isCompleted) started.complete();
          case 'setVolume':
            volume = call.arguments['volume'] as double;
          case 'setSpeed':
          case 'setSpeedAndPitch':
            rate = call.arguments['speed'] as double;
          case 'pause':
            playing = false;
        }
        return <String, Object?>{};
      },
    );
  }

  late MockStreamHandlerEventSink _events;
  bool playing = false;
  final started = Completer<void>();
  double volume = 1;
  double rate = 1;
  double? volumeAtStart;

  void position(Duration value) {
    _events.success({
      'processingState': ProcessingState.ready.index,
      'updateTime': DateTime.now().millisecondsSinceEpoch,
      'updatePosition': value.inMicroseconds,
      'bufferedPosition': _duration.inMicroseconds,
      'duration': _duration.inMicroseconds,
      'currentIndex': 0,
    });
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final decoders = <String, _Decoder>{};
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    decoders.clear();
    _messenger.setMockMethodCallHandler(
      const MethodChannel('$_prefix.methods'),
      (call) async {
        if (call.method == 'init') {
          final id = call.arguments['id'] as String;
          decoders[id] = _Decoder(id);
        } else if (call.method == 'disposePlayer') {
          decoders.remove(call.arguments['id']);
        }
        return <String, Object?>{};
      },
    );
  });

  test('a brand new standby player can load in its construction turn',
      () async {
    final standby = AudioPlayer();
    addTearDown(standby.dispose);
    final loaded = await standby
        .setAudioSource(AudioSource.file('standby.mp3'))
        .timeout(const Duration(seconds: 2));
    expect(loaded, _duration);
    expect(decoders.values.single.playing, isFalse);
  });

  test('analyzed decks follow the cue and restore speed on pause', () async {
    final dir = await Directory.systemTemp.createTemp('skift_mix_');
    addTearDown(() => dir.delete(recursive: true));
    final queue = [
      for (final id in ['out', 'in'])
        MediaTrack(
          id: id,
          provider: TrackProvider.local,
          title: id,
          artist: 'Test',
          durationSec: 180,
          localFilePath: (File('${dir.path}/$id.wav')..createSync()).path,
        ),
    ];
    final windows = <WindowRequest>[];
    final ready = Completer<void>();
    final controller = SkiftAudioController(
      readConfig: () => const SkiftAppConfig(apiBaseUrl: ''),
      readFx: () => AudioFxState(),
      ytMusicClient: DirectYtMusicClient(),
      soundCloudClient: DirectSoundCloudClient(),
      autoHydrateLastPlayed: false,
      readOfflineMode: () => true,
      readGaplessPlayback: () => false,
      readCrossfadeSeconds: () => 0,
      readAutomixEnabled: () => true,
      readWindow: (request) async {
        windows.add(request);
        if (!request.outro) ready.complete();
        return MixWindow(periodMs: request.outro ? 500 : 490);
      },
    );
    addTearDown(controller.dispose);
    await controller.playTrack(queue.first, queue: queue);
    await ready.future.timeout(const Duration(seconds: 10));
    await Future<void>.delayed(const Duration(milliseconds: 60));
    expect(windows.map((w) => w.startMs), [164000, 0]);
    final outgoing = decoders.values.first;
    final incoming = decoders.values.last;
    outgoing.position(const Duration(milliseconds: 171750));
    await incoming.started.future.timeout(const Duration(seconds: 5));
    expect(controller.currentTrackId, 'in');
    expect(controller.trackCrossfade?.duration, const Duration(seconds: 8));
    expect(incoming.rate, closeTo(.98, .001));
    expect(incoming.volumeAtStart, 0);
    await controller.pause();
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(incoming.rate, 1);
    expect(incoming.volume, 1);
    expect(controller.trackCrossfade, isNull);
  });

  test('8s with DJ Automix preloads locally and plays both tracks together',
      () async {
    final dir = await Directory.systemTemp.createTemp('skift_fade_');
    addTearDown(() => dir.delete(recursive: true));
    final queue = [
      for (final id in ['first', 'next'])
        MediaTrack(
          id: id,
          provider: TrackProvider.local,
          title: id,
          artist: 'Test',
          durationSec: _duration.inSeconds,
          localFilePath: (File('${dir.path}/$id.mp3')..createSync()).path,
        ),
    ];
    final controller = SkiftAudioController(
      readConfig: () => const SkiftAppConfig(apiBaseUrl: ''),
      readFx: () => AudioFxState(),
      ytMusicClient: DirectYtMusicClient(),
      soundCloudClient: DirectSoundCloudClient(),
      autoHydrateLastPlayed: false,
      readOfflineMode: () => true,
      readGaplessPlayback: () => false,
      readCrossfadeSeconds: () => 8,
      readAutomixEnabled: () => true,
    );
    addTearDown(controller.dispose);
    final ready = Completer<void>();
    controller.addListener((state) {
      if (state.prefetchedNextTrackId == 'next' && !ready.isCompleted) {
        ready.complete();
      }
    });
    await controller.playTrack(queue.first, queue: queue);
    await ready.future.timeout(const Duration(seconds: 7));
    expect(decoders, hasLength(2));
    final outgoing = decoders.values.first;
    final incoming = decoders.values.last;
    expect(outgoing.playing, isTrue);
    expect(incoming.playing, isFalse);
    outgoing.position(_duration - const Duration(milliseconds: 9500));
    await Future<void>.delayed(const Duration(milliseconds: 500));
    expect(controller.currentTrackId, 'next');
    expect(
      controller.trackCrossfade?.duration,
      const Duration(milliseconds: 9500),
    );
    expect(outgoing.playing && incoming.playing, isTrue);
    expect(incoming.volumeAtStart, 0);
    expect(incoming.volume, inExclusiveRange(0, 1));
    expect(outgoing.volume, inExclusiveRange(0, 1));
    expect(
      outgoing.volume * outgoing.volume + incoming.volume * incoming.volume,
      closeTo(1, 0.001),
    );
    await controller.pause();
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(controller.trackCrossfade, isNull);
    expect(decoders.values.single, same(incoming));
    expect(incoming.playing, isFalse);
    expect(incoming.volume, 1);
  });
}
