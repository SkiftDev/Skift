import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:just_audio/just_audio.dart';
import 'package:skift_app/core/audio/skift_audio_controller.dart';
import 'package:skift_app/core/audio/playback_session.dart';
import 'package:skift_app/core/auth/skift_auth_service.dart';
import 'package:skift_app/core/cloud/skift_cloud_sync_service.dart';
import 'package:skift_app/core/config/app_config.dart';
import 'package:skift_app/core/models/audio_fx_state.dart';
import 'package:skift_app/core/models/media_track.dart';
import 'package:skift_app/core/network/direct_soundcloud_client.dart';
import 'package:skift_app/core/network/direct_ytmusic_client.dart';
import 'package:skift_app/core/providers/skift_providers.dart';
import 'package:skift_app/core/theme/skift_theme.dart';
import 'package:skift_app/features/player/widgets/playback_sessions_sheet.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

const a = MediaTrack(
  id: 'a',
  title: 'First',
  artist: 'Test',
  provider: TrackProvider.ytmusic,
  videoId: 'a',
  durationSec: 120,
);
const b = MediaTrack(
  id: 'b',
  title: 'Second',
  artist: 'Test',
  provider: TrackProvider.soundcloud,
  scId: 27,
  durationSec: 205,
);
const c = MediaTrack(
  id: 'c',
  title: 'Third',
  artist: 'Test',
  provider: TrackProvider.ytmusic,
  videoId: 'c',
  durationSec: 222,
);
const live = MediaTrack(
  id: 'live',
  title: 'Station',
  artist: '',
  provider: TrackProvider.radio,
  isLive: true,
);

PlaybackSession snapshot({
  List<MediaTrack> queue = const [c, b, a],
  int index = 1,
}) =>
    PlaybackSession(
      queue: queue,
      index: index,
      original: const [a, b, c],
      shuffled: true,
      repeat: PlaybackRepeatMode.all,
      position: const Duration(milliseconds: 45456),
      sound: const {'speed': 1.25, 'macro': 'nightcore'},
    );

class _Player implements AudioPlayer {
  final log = <String>[];
  final positions = StreamController<Duration>.broadcast(sync: true);
  final states = StreamController<PlayerState>.broadcast(sync: true);
  @override
  bool playing = false;
  @override
  ProcessingState processingState = ProcessingState.idle;
  @override
  double get volume => 1;
  @override
  double get speed => 1;
  @override
  double get pitch => 1;
  @override
  int? get androidAudioSessionId => null;
  @override
  Duration get position => Duration.zero;
  @override
  Duration get bufferedPosition => Duration.zero;
  @override
  LoopMode get loopMode => LoopMode.off;
  @override
  Stream<Duration> get positionStream => positions.stream;
  @override
  Stream<Duration?> get durationStream => const Stream.empty();
  @override
  Stream<PlayerState> get playerStateStream => states.stream;
  @override
  Stream<PlaybackEvent> get playbackEventStream => const Stream.empty();
  @override
  Stream<double> get speedStream => const Stream.empty();
  @override
  Stream<int?> get androidAudioSessionIdStream => const Stream.empty();

  @override
  Future<Duration?> setAudioSource(
    AudioSource source, {
    String? presetTrackId,
    bool preload = true,
    int? initialIndex,
    Duration? initialPosition,
  }) async {
    processingState = ProcessingState.ready;
    log.add('load');
    return const Duration(minutes: 3);
  }

  @override
  Future<void> stop() async {
    playing = false;
    processingState = ProcessingState.idle;
  }

  @override
  Future<void> setLoopMode(LoopMode mode) async {}
  @override
  Future<void> setVolume(double volume) async {}
  @override
  Future<void> seek(Duration? position, {int? index}) async {
    log.add('seek ${position?.inMilliseconds}');
  }

  @override
  Future<void> play() async {
    playing = true;
    log.add('play');
  }

  @override
  Future<void> dispose() async {
    await positions.close();
    await states.close();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Controller extends SkiftAudioController {
  _Controller(_Player player, Map<String, dynamic> sound)
      : super(
          readConfig: SkiftAppConfig.initial,
          readFx: AudioFxState.new,
          ytMusicClient: DirectYtMusicClient(),
          soundCloudClient: DirectSoundCloudClient(),
          readGaplessPlayback: () => false,
          readAutoShuffleQueue: () => true,
          autoHydrateLastPlayed: false,
          audioPlayer: player,
          captureSessionSound: () => Map.of(sound),
          restoreSessionSound: (saved) => sound.addAll(saved),
        );

  void seed({MediaTrack track = a}) {
    state = PlaybackState(
      currentTrack: track,
      queue: [track, b, c],
      queueIndex: 0,
      position: const Duration(seconds: 17),
      duration: const Duration(minutes: 2),
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late SessionStore store;
  late _Controller controller;
  late _Player player;
  late Map<String, dynamic> sound;
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    store = SessionStore(await SharedPreferences.getInstance(), 'alice');
    sound = {'speed': 1.0};
    player = _Player();
    controller = _Controller(player, sound);
    addTearDown(() {
      if (controller.mounted) controller.dispose();
    });
  });

  test('restores paused, preserves shuffled order and undoes shuffle',
      () async {
    await store.write('auto', snapshot(), full: true);
    await controller.sessions.attach('alice');
    expect(player.log, isEmpty);
    expect(controller.state.isPlaying, isFalse);
    expect(controller.state.currentTrack?.id, 'b');
    expect(controller.state.queue.map((t) => t.id), ['c', 'b', 'a']);
    expect(controller.state.repeatMode, PlaybackRepeatMode.all);
    expect(controller.positionListenable.value.inMilliseconds, 45456);
    expect(sound['speed'], 1.25);
    controller.toggleShuffle();
    expect(controller.state.queue.map((t) => t.id), ['a', 'b', 'c']);
    await controller.seek(const Duration(seconds: 60));
    await controller.sessions.flush();
    expect(store.read('auto')!.position.inSeconds, 60);
    expect(store.read('auto')!.shuffled, isFalse);
  });

  test('progress saves every 10 seconds and on pause', () async {
    await controller.sessions.attach('alice');
    controller.seed();
    await controller.sessions.flush();
    final prefs = await SharedPreferences.getInstance();
    final key =
        prefs.getKeys().singleWhere((k) => k.endsWith('.revision.auto'));
    final revision = prefs.getString(key);
    player.states.add(PlayerState(true, ProcessingState.ready));
    player.positions.add(const Duration(seconds: 26));
    await store.commit(() async {});
    expect(store.read('auto')!.position.inSeconds, 17);
    player.positions.add(const Duration(seconds: 27));
    await store.commit(() async {});
    expect(store.read('auto')!.position.inSeconds, 27);
    player.positions.add(const Duration(seconds: 29));
    player.states.add(PlayerState(false, ProcessingState.ready));
    await store.commit(() async {});
    expect(store.read('auto')!.position.inSeconds, 29);
    expect(prefs.getString(key), revision);
  });

  test('fixed queues preserve order across skips and release on a new queue',
      () async {
    final dir = await Directory.systemTemp.createTemp('skift-tape-');
    addTearDown(() => dir.delete(recursive: true));
    final file = await File('${dir.path}/test.mp3').create();
    final tracks = [
      for (final name in ['one', 'two', 'three'])
        MediaTrack(
          id: name,
          title: name,
          artist: 'Test',
          provider: TrackProvider.local,
          localFilePath: file.path,
          durationSec: 180,
        ),
    ];
    await controller.sessions.attach('alice');
    controller.setRepeatMode(PlaybackRepeatMode.all);
    await controller.playFixedQueue('mixtape', tracks);
    expect(controller.state.queue.map((t) => t.id), ['one', 'two', 'three']);
    expect(controller.state.isShuffled, isFalse);
    expect(controller.state.repeatMode, PlaybackRepeatMode.off);
    await controller.skipNext();
    expect(controller.state.currentTrack?.id, 'two');
    expect(controller.state.canAutoplayRelated, isFalse);
    await controller.sessions.flush();
    expect(store.read('auto')!.fixedQueueId, 'mixtape');
    await controller.playTrack(tracks.last, queue: [tracks.last]);
    expect(controller.state.fixedQueueId, isEmpty);
    expect(controller.state.canAutoplayRelated, isTrue);
  });

  test('resuming a local session seeks before the first play command',
      () async {
    final dir = await Directory.systemTemp.createTemp('skift-session-');
    addTearDown(() => dir.delete(recursive: true));
    final file = await File('${dir.path}/test.mp3').create();
    final local = MediaTrack(
      id: 'local',
      title: 'Local',
      artist: 'Test',
      provider: TrackProvider.local,
      localFilePath: file.path,
      durationSec: 180,
    );
    await store.write('auto', snapshot(queue: [local], index: 0), full: true);
    await controller.sessions.attach('alice');
    await controller.play();
    expect(
      player.log,
      ['load', 'seek 45456', 'play'],
      reason: controller.state.errorMessage,
    );
  });

  test(
      'named slots keep their own queue, sound and playhead, and isolate accounts',
      () async {
    await controller.sessions.attach('alice');
    controller.seed();
    await controller.sessions.saveAs('Commute');
    final commute = controller.sessions.active;
    controller.reorderQueue(2, 1);
    sound['speed'] = 1.5;
    await controller.sessions.saveAs('Desk');
    final desk = controller.sessions.active;
    expect(commute, isNot(desk));
    await expectLater(
      controller.sessions.rename(desk, ' commute '),
      throwsArgumentError,
    );
    controller.reorderQueue(2, 1);
    sound['speed'] = 1.1;
    await controller.sessions.switchTo(commute);
    expect(sound['speed'], 1.5);
    expect(controller.state.queue.map((t) => t.id), ['a', 'c', 'b']);
    await controller.seek(const Duration(seconds: 42));
    await controller.sessions.switchTo(desk);
    expect(sound['speed'], 1.1);
    expect(controller.state.queue.map((t) => t.id), ['a', 'b', 'c']);
    expect(controller.positionListenable.value.inSeconds, 17);
    expect(store.read(commute)!.position.inSeconds, 42);
    await controller.sessions.rename(desk, 'Office');
    expect(controller.sessions.names[desk], 'Office');
    await controller.sessions.delete(commute);
    expect(store.read(commute), isNull);
    await controller.sessions.attach('bob');
    expect(controller.sessions.names, isEmpty);
    expect(controller.state.currentTrack, isNull);
    expect(player.playing, isFalse);
  });

  test('sign-out cleanup invalidates pending saves and removes stored slots',
      () async {
    await controller.sessions.attach('alice');
    controller.seed();
    await controller.sessions.saveAs('Private');
    final sync = SkiftCloudSyncService(config: SkiftAppConfig.initial());
    await Future.wait(
      [controller.sessions.flush(), sync.clearAllLocalUserData()],
    );
    await controller.sessions.flush();
    final prefs = await SharedPreferences.getInstance();
    expect(
      prefs.getKeys().where((k) => k.startsWith(SessionStore.prefix)),
      isEmpty,
    );
  });

  test('radio and missing files are skipped, damaged data has a safe fallback',
      () async {
    const missing = MediaTrack(
      id: 'gone',
      title: 'Gone',
      artist: 'Test',
      provider: TrackProvider.local,
      localFilePath: '/skift/nonexistent/missing-track',
    );
    final original = snapshot(queue: [live, missing, c, a]);
    final restored =
        await PlaybackSession.decode(original.encode())!.available();
    expect(restored!.current.id, 'c');
    expect(restored.position, Duration.zero);
    expect(restored.original.map((t) => t.id), ['a', 'c']);
    expect(PlaybackSession.decode('broken'), isNull);
    expect(
      PlaybackSession.decode(snapshot(queue: [live], index: 0).encode()),
      isNull,
    );
    await controller.sessions.attach('alice');
    controller.seed();
    await controller.sessions.flush();
    controller.seed(track: live);
    await controller.sessions.flush();
    expect(store.read('auto')!.current.id, 'a');
    await controller.sessions.switchTo(SessionStore.automatic);
    expect(controller.state.currentTrack?.id, 'a');
    expect(controller.positionListenable.value.inSeconds, 17);
  });

  test('stop and restart preserve the active named session', () async {
    await controller.sessions.attach('alice');
    controller.seed();
    await controller.sessions.saveAs('Workout');
    final id = controller.sessions.active;
    await controller.stop();
    await controller.sessions.flush();
    expect(controller.positionListenable.value.inSeconds, 17);
    controller.dispose();
    final next = _Controller(_Player(), {});
    addTearDown(next.dispose);
    await next.sessions.attach('alice');
    expect(next.sessions.active, id);
    expect(next.state.currentTrack?.id, 'a');
    expect(next.positionListenable.value.inSeconds, 17);
    expect(next.state.isPlaying, isFalse);
  });

  test('the app provider restores the correct queue and studio on startup',
      () async {
    final local = SessionStore(await SharedPreferences.getInstance(), '');
    await local.write('auto', snapshot(), full: true);
    await store.write('auto', snapshot(index: 2), full: true);
    final container = ProviderContainer(
      overrides: [
        authProvider.overrideWith(
          (ref) =>
              AuthController(ref.read(authServiceProvider), autoHydrate: false),
        ),
      ],
    );
    addTearDown(container.dispose);
    final audio = container.read(audioControllerProvider.notifier);
    await audio.sessions.ready;
    final current = container.read(audioControllerProvider);
    expect(current.currentTrack?.id, 'b');
    expect(current.position.inMilliseconds, 45456);
    expect(current.isPlaying, isFalse);
    expect(container.read(audioFxProvider).speed, 1.25);
    expect(container.read(audioFxProvider).activeMacro, VibeMacro.nightcore);
  });

  test('restores studio speed, macro and custom EQ together', () async {
    final container = ProviderContainer(
      overrides: [audioControllerProvider.overrideWith((ref) => controller)],
    );
    addTearDown(container.dispose);
    final studio = container.read(audioFxProvider.notifier);
    await studio.presetsReady;
    studio.selectMacro(VibeMacro.nightcore);
    studio.setSpeed(1.34);
    studio.setEqBand(3, 4);
    final saved = studio.captureSessionSound();
    studio.setSpeed(0.8);
    studio.setEqBand(3, 0);
    studio.restoreSessionSound(saved);
    final actual = container.read(audioFxProvider);
    expect(actual.speed, 1.34);
    expect(actual.activeMacro, VibeMacro.nightcore);
    expect(actual.eqBands[3], 4);
  });

  testWidgets('save and load from the sessions sheet', (tester) async {
    // Artwork placeholders animate continuously, even while the sheet is idle.
    Future<void> animateSheet() async {
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump();
    }

    await controller.sessions.attach('alice');
    controller.seed();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [audioControllerProvider.overrideWith((ref) => controller)],
        child: MaterialApp(
          theme: SkiftTheme.dark(),
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => PlaybackSessionsSheet.show(context),
                child: const Text('Open sessions'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open sessions'));
    await animateSheet();
    await tester.tap(find.byKey(const Key('save_playback_session')));
    await animateSheet();
    await tester.enterText(find.byKey(const Key('session_name')), 'Study');
    await tester.tap(find.byKey(const Key('confirm_session_name')));
    await animateSheet();
    expect(find.text('Study'), findsOneWidget);
    expect(find.textContaining('0:17'), findsWidgets);
    await tester.tap(find.text('Last queue'));
    await animateSheet();
    expect(controller.sessions.active, SessionStore.automatic);
    expect(controller.state.isPlaying, isFalse);
  });
}
