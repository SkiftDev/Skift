import 'dart:async';
import 'dart:convert';

import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoIcons;
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:skift_app/core/audio/skift_audio_controller.dart';
import 'package:skift_app/core/audio/skift_sound_lab_dsp.dart';
import 'package:skift_app/core/config/app_config.dart';
import 'package:skift_app/core/models/audio_fx_state.dart';
import 'package:skift_app/core/models/app_ui_style.dart';
import 'package:skift_app/features/profile/profile_menu_sheet.dart';
import 'package:skift_app/core/models/media_track.dart';
import 'package:skift_app/core/models/lyrics_document.dart';
import 'package:skift_app/core/network/direct_soundcloud_client.dart';
import 'package:skift_app/core/network/direct_ytmusic_client.dart';
import 'package:skift_app/core/providers/skift_providers.dart';
import 'package:skift_app/core/theme/skift_theme.dart';
import 'package:skift_app/core/theme/cover_color_extractor.dart';
import 'package:skift_app/features/boombox/boombox_mode.dart';
import 'package:skift_app/features/boombox/boombox_radio.dart';
import 'package:skift_app/features/explore/widgets/collection_hero.dart';
import 'package:skift_app/shared/widgets/skift_liquid_glass_surface.dart';
import 'package:skift_app/shared/widgets/skift_floating_more_modal.dart';
import 'package:skift_app/features/boombox/boombox_deck.dart';
import 'package:skift_app/features/boombox/boombox_collection.dart';
import 'package:video_player/video_player.dart';
// ignore: depend_on_referenced_packages
import 'package:video_player_platform_interface/video_player_platform_interface.dart';

const _track = MediaTrack(
  id: 'song',
  title: 'Midnight Drive',
  artist: 'Pacific Avenue',
  provider: TrackProvider.local,
  durationSec: 185,
);

class _RadioClient extends DirectYtMusicClient {
  final seeds = <String>[];

  @override
  Future<List<MediaTrack>> fetchRadioTracks(
    String videoId, {
    int limit = 25,
    bool forceRefresh = false,
  }) async {
    seeds.add(videoId);
    if (videoId == 'DxWk6_l2NVg') throw StateError('Unavailable radio');
    return [
      const MediaTrack(
        id: 'ytm_abcdefghijk',
        videoId: 'abcdefghijk',
        title: 'Radio recommendation',
        artist: 'Sample artist',
        provider: TrackProvider.ytmusic,
        durationSec: 123,
      ),
    ];
  }
}

class _Audio extends SkiftAudioController {
  _Audio()
      : super(
          readConfig: () => const SkiftAppConfig(apiBaseUrl: ''),
          readFx: () => AudioFxState(),
          ytMusicClient: DirectYtMusicClient(),
          soundCloudClient: DirectSoundCloudClient(),
        );
  int resumes = 0, pauses = 0, next = 0, previous = 0;
  int? skippedTo;

  @override
  Future<void> skipToQueueItem(int index) async {
    skippedTo = index;
    state = state.copyWith(queueIndex: index, currentTrack: state.queue[index]);
  }

  @override
  Future<void> playFixedQueue(String id, List<MediaTrack> tracks) async {
    state = PlaybackState(
      currentTrack: tracks.first,
      queue: tracks,
      queueIndex: 0,
      isPlaying: true,
      fixedQueueId: id,
    );
  }

  @override
  Future<void> seek(Duration target) async => at(target.inMilliseconds);
  void at(int ms) =>
      state = state.copyWith(position: Duration(milliseconds: ms));
  void changeTrack(MediaTrack track) =>
      state = state.copyWith(currentTrack: track, position: Duration.zero);
  @override
  Future<void> skipNext() async {
    next++;
  }

  @override
  Future<void> skipPrevious() async {
    previous++;
  }

  void start() => state = const PlaybackState(
        currentTrack: _track,
        queue: [_track],
        queueIndex: 0,
        isPlaying: true,
        playerVolume: .5,
      );
  @override
  Future<void> play() async {
    resumes++;
    state = state.copyWith(isPlaying: true);
  }

  @override
  Future<void> pause() async {
    pauses++;
    state = state.copyWith(isPlaying: false);
  }

  @override
  Future<void> applySoundLabFx(AudioFxState fx) async {}
  @override
  Future<void> setPlayerVolume(double volume) async {
    state = state.copyWith(playerVolume: volume);
  }
}

class _Film extends VideoPlayerPlatform {
  int plays = 0;
  final stream = StreamController<VideoEvent>();
  @override
  Future<void> init() async {}
  @override
  Future<int> createWithOptions(VideoCreationOptions options) async {
    expect(options.dataSource.asset, BoomBoxMode.intro);
    stream.add(
      VideoEvent(
        eventType: VideoEventType.initialized,
        duration: const Duration(milliseconds: 16700),
        size: const Size(720, 1600),
      ),
    );
    return 1;
  }

  @override
  Future<void> dispose(int playerId) async {
    await stream.close();
  }

  @override
  Future<void> setMixWithOthers(bool mixWithOthers) async {}
  @override
  Future<void> setAllowBackgroundPlayback(bool allowBackgroundPlayback) async {}
  @override
  Future<void> setLooping(int playerId, bool looping) async {}
  @override
  Future<void> setVolume(int playerId, double volume) async {}
  @override
  Future<void> setPlaybackSpeed(int playerId, double speed) async {}
  @override
  Stream<VideoEvent> videoEventsFor(int playerId) => stream.stream;
  @override
  Future<void> play(int playerId) async {
    plays++;
  }

  @override
  Future<void> pause(int playerId) async {}
  @override
  Future<void> seekTo(int playerId, Duration position) async {}
  @override
  Future<Duration> getPosition(int playerId) async => Duration.zero;
  @override
  Widget buildViewWithOptions(VideoViewOptions options) =>
      const ColoredBox(color: Colors.black);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  GoogleFonts.config.allowRuntimeFetching = false;
  late _Film film;
  late _Audio audio;
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    final old = VideoPlayerPlatform.instance;
    film = _Film();
    VideoPlayerPlatform.instance = film;
    addTearDown(() => VideoPlayerPlatform.instance = old);
  });
  Future<void> setup(
    WidgetTester tester, {
    bool empty = false,
    _RadioClient? radio,
    LyricsDocument Function(MediaTrack)? lyrics,
  }) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    audio = _Audio();
    if (radio != null) {
      for (final song in BoomBoxRadio.seeds) {
        CoverColorExtractor.debugSeedCache(
            song, CoverAtmosphere.defaultObsidian);
      }
    }
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          audioControllerProvider.overrideWith((ref) => audio),
          if (radio != null)
            directYtMusicClientProvider.overrideWithValue(radio),
          if (lyrics != null)
            activeTrackLyricsProvider
                .overrideWith((ref, song) async => lyrics(song)),
        ],
        child: MaterialApp(
          theme: SkiftTheme.dark(),
          home: const Scaffold(body: Center(child: BoomBoxEntry())),
        ),
      ),
    );
    await tester.pump();
    if (!empty) audio.start();
  }

  Future<void> open(WidgetTester tester) async {
    await tester.tap(find.byKey(const Key('open_boombox_mode')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump();
  }

  Future<void> press(WidgetTester tester, Finder target) async {
    await tester.ensureVisible(target.first);
    await tester.pump();
    await tester.tap(target.first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump();
  }

  Future<void> openMore(WidgetTester tester, String label) async {
    await press(tester, find.byKey(const Key('boombox_more')));
    await press(tester, find.text(label));
  }

  testWidgets(
      'More and Bass+ use glass dialogs with live levels and AppleX icons',
      (tester) async {
    SharedPreferences.setMockInitialValues({BoomBoxMode.seenKey: true});
    await setup(tester);
    tester.view.physicalSize = const Size(320, 620);
    await open(tester);
    final glass = find.byType(SkiftGlassFeatureModal);
    await press(tester, find.byKey(const Key('boombox_more')));
    expect(glass, findsOneWidget);
    for (final icon in [
      CupertinoIcons.sparkles,
      CupertinoIcons.recordingtape,
      CupertinoIcons.slider_horizontal_3
    ]) {
      expect(find.descendant(of: glass, matching: find.byIcon(icon)),
          findsOneWidget);
    }
    await press(tester, find.text('Done'));
    expect(glass, findsNothing);
    await press(tester, find.byKey(const Key('boombox_bass_plus')));
    await press(tester, find.byKey(const Key('boombox_bass_plus_levels')));
    expect(glass, findsOneWidget);
    final scope = ProviderScope.containerOf(
      tester.element(find.byType(BoomBoxDeck)),
      listen: false,
    );
    for (final level in BoomBoxBassPlusLevel.values) {
      await press(
          tester, find.byKey(Key('boombox_bass_plus_level_${level.id}')));
      expect(scope.read(audioFxProvider).boomBoxBassPlusLevel, level);
      expect(scope.read(audioFxProvider).boomBoxBassPlus, isTrue);
    }
    await press(tester, find.text('Done'));
    expect(glass, findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'BoomBox uses the full-screen Up Next drawer and keeps the tape queue',
      (tester) async {
    SharedPreferences.setMockInitialValues({BoomBoxMode.seenKey: true});
    await setup(tester);
    await audio.playFixedQueue('tape', [
      _track,
      const MediaTrack(
        id: 'next',
        title: 'Night Cruise',
        artist: 'Test',
        durationSec: 200,
        provider: TrackProvider.local,
      ),
    ]);
    await open(tester);
    await press(tester, find.byKey(const Key('boombox_queue')));
    final drawer = find.byKey(const Key('now_playing_queue_modal'));
    expect(tester.getSize(drawer), const Size(390, 844));
    expect(find.byType(SkiftGlassFeatureModal), findsNothing);
    expect(find.text('UP NEXT'), findsOneWidget);
    expect(find.text('Related'), findsOneWidget);
    expect(find.byKey(const Key('now_playing_queue_drag_handle_1')),
        findsOneWidget);
    await tester.tap(find.text('Night Cruise'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(audio.skippedTo, 1);
    expect(drawer, findsNothing);
    final playback = ProviderScope.containerOf(
      tester.element(find.byType(BoomBoxDeck)),
      listen: false,
    ).read(audioControllerProvider);
    expect(playback.fixedQueueId, 'tape');
    await press(tester, find.byKey(const Key('boombox_queue')));
    await tester.tap(find.byKey(const Key('now_playing_modal_close_button')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(drawer, findsNothing);
    expect(find.byType(BoomBoxDeck), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('radio fallback contains 60 unique songs with playable IDs', () {
    final songs = BoomBoxRadio.mix(const []);
    expect(songs.length, 60);
    expect(songs.map((t) => t.videoId).toSet().length, 60);
    expect(
        songs.every((t) =>
            DirectYtMusicClient.isValidVideoId(t.videoId!) &&
            t.durationSec > 0 &&
            t.provider == TrackProvider.ytmusic),
        isTrue);
  });

  testWidgets('Picks queues actual radio results even if one seed fails',
      (tester) async {
    SharedPreferences.setMockInitialValues({BoomBoxMode.seenKey: true});
    final client = _RadioClient();
    await setup(tester, radio: client);
    await open(tester);
    await openMore(tester, 'BoomBox Picks');
    await tester.pump();
    expect(client.seeds, ['3aZx9TMV6Qk', 'I9CP4Z0c4w8', 'DxWk6_l2NVg']);
    await press(tester, find.text('Radio recommendation'));
    final deck = find.byType(BoomBoxDeck);
    final playback =
        ProviderScope.containerOf(tester.element(deck), listen: false)
            .read(audioControllerProvider);
    expect(playback.currentTrack?.videoId, 'abcdefghijk');
    expect(playback.queue.length, 60);
    expect(playback.queue.map((t) => t.videoId).toSet().length, 60);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'BoomBox Picks filters and plays matching local songs on a small screen',
      (tester) async {
    MediaTrack saved(String id, String title, String artist) => MediaTrack(
          id: id,
          title: title,
          artist: artist,
          localFilePath: '/$id.mp3',
          durationSec: 180,
          provider: TrackProvider.local,
        );
    final tracks = [
      saved('other', 'Thunder', 'Imagine Dragons'),
      saved('rave', 'Rave Call', 'BEAUZ'),
      saved('axel', 'Axel F', 'W&W'),
      saved('thanks', 'Thank You (Not So Bad)', 'W&W'),
    ];
    SharedPreferences.setMockInitialValues({
      BoomBoxMode.seenKey: true,
      'skift_local_music_tracks_v1':
          jsonEncode(tracks.map((t) => t.toLocalJson()).toList()),
    });
    await setup(tester, radio: _RadioClient());
    tester.view.physicalSize = const Size(320, 620);
    await open(tester);
    await openMore(tester, 'BoomBox Picks');
    await tester.pump();
    expect(find.textContaining('60 TRACKS'), findsOneWidget);
    await press(tester, find.byTooltip('Saved (3)'));
    expect(find.byTooltip('All tracks'), findsOneWidget);
    expect(find.text('Rave Call'), findsOneWidget);
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -340));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.byKey(const ValueKey('ytm_DxWk6_l2NVg')));
    await tester.pump();
    final deck = find.byType(BoomBoxDeck);
    final playback =
        ProviderScope.containerOf(tester.element(deck), listen: false)
            .read(audioControllerProvider);
    expect(playback.fixedQueueId, 'boombox-picks');
    expect(playback.queue.map((t) => t.localFilePath),
        ['/thanks.mp3', '/rave.mp3', '/axel.mp3']);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Picks shares playlist controls and follows late artwork updates',
      (tester) async {
    SharedPreferences.setMockInitialValues({BoomBoxMode.seenKey: true});
    await setup(tester, radio: _RadioClient());
    await open(tester);
    await openMore(tester, 'BoomBox Picks');
    await tester.pump();
    expect(find.byType(CollectionFrame), findsOneWidget);
    expect(find.byType(SkiftLiquidGlassSurface), findsWidgets);
    expect(find.byKey(const Key('boombox_picks_play')), findsOneWidget);
    CollectionHero hero() =>
        tester.widget<CollectionHero>(find.byType(CollectionHero));
    expect(hero().cover?.videoId, '3aZx9TMV6Qk');
    audio.changeTrack(_track.copyWith(localCoverPath: 'midnight.jpg'));
    await tester.pump();
    expect(hero().cover?.effectiveArtwork, 'midnight.jpg');
    audio.changeTrack(_track.copyWith(localCoverPath: 'updated.jpg'));
    await tester.pump();
    expect(hero().cover?.effectiveArtwork, 'updated.jpg');
    final scope = ProviderScope.containerOf(
      tester.element(find.byType(CollectionHero)),
      listen: false,
    );
    await tester.tap(find.byKey(const Key('boombox_picks_shuffle')));
    final playback = scope.read(audioControllerProvider);
    expect(playback.queue.map((t) => t.id).toSet().length, 60);
    await tester.pumpWidget(const SizedBox.shrink());
    expect(tester.takeException(), isNull);
  });

  testWidgets('BoomBox reuses the filtered cover when the volume changes',
      (tester) async {
    SharedPreferences.setMockInitialValues({BoomBoxMode.seenKey: true});
    await setup(tester);
    final track = _track.copyWith(
      localCoverPath: 'assets/illustrations/radio_sunset.webp',
    );
    await tester.runAsync(() async {
      final frame = await CoverColorExtractor.loadCoverFrame(track, 512);
      expect(frame, isNotNull);
      frame!.dispose();
      await CoverColorExtractor.resolve(track);
    });
    audio.changeTrack(track);
    await open(tester);
    final glass = find.byKey(const Key('boombox_cover_liquid_glass'));
    final pixels = find.descendant(of: glass, matching: find.byType(RawImage));
    for (var i = 0; i < 40; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 25)));
      await tester.pump(const Duration(milliseconds: 32));
      if (pixels.evaluate().isNotEmpty &&
          tester.widget<RawImage>(pixels).image != null) break;
    }
    final image = tester.widget<RawImage>(pixels).image!;
    expect(image.height, 512);
    await audio.setPlayerVolume(.8);
    await tester.pump(const Duration(milliseconds: 40));
    expect(tester.widget<RawImage>(pixels).image, same(image));
    expect(find.descendant(of: glass, matching: find.byType(BackdropFilter)),
        findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'create a cassette from the current queue and load it after reopening',
      (tester) async {
    SharedPreferences.setMockInitialValues({BoomBoxMode.seenKey: true});
    await setup(tester);
    await open(tester);
    await openMore(tester, 'Tapes');
    await press(tester, find.text('New tape'));
    expect(find.byKey(const Key('boombox_editor_modal')), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Bus ride');
    await tester.pump();
    await press(tester, find.text('Add songs to Side A'));
    expect(find.byKey(const Key('boombox_picker_modal')), findsOneWidget);
    await press(tester, find.text(_track.title));
    await press(tester, find.text('Add (1)'));
    await press(tester, find.text('Save tape'));
    expect(find.byTooltip('Edit tape'), findsOneWidget);
    await press(tester, find.byTooltip('Exit BoomBox Mode'));
    await open(tester);
    await openMore(tester, 'Tapes');
    final tape = find.byType(LongPressDraggable<Mixtape>);
    final slot = find.byKey(const Key('boombox_slot'));
    final drag = await tester.startGesture(tester.getCenter(tape));
    await tester.pump(const Duration(milliseconds: 600));
    await drag.moveTo(tester.getCenter(slot));
    await tester.pump();
    expect(find.text('Release to load tape'), findsOneWidget);
    await drag.up();
    await tester.pump();
    final deck = tester.widget<BoomBoxDeck>(find.byType(BoomBoxDeck));
    expect(deck.tape?.name, 'Bus ride');
    expect(deck.tape?.a.single.id, _track.id);
    expect(tester.takeException(), isNull);
  });

  testWidgets('flip, turn a reel, hold forward and customize a small deck',
      (tester) async {
    SharedPreferences.setMockInitialValues({BoomBoxMode.seenKey: true});
    final collection =
        BoomBoxCollection(await SharedPreferences.getInstance(), '');
    const other = MediaTrack(
      id: 'two',
      title: 'Dawn',
      artist: 'Sun',
      provider: TrackProvider.local,
      durationSec: 150,
    );
    collection.tapes.add(Mixtape(name: 'Commute', a: [_track], b: [other]));
    await collection.save();
    await setup(tester);
    tester.view.physicalSize = const Size(320, 620);
    await open(tester);
    await openMore(tester, 'Tapes');
    await press(tester, find.textContaining('Side A   '));
    final deck = find.byType(BoomBoxDeck);
    expect(tester.widget<BoomBoxDeck>(deck).sideB, isFalse);
    final tape = find.byKey(const Key('boombox_cassette'));
    await tester.tap(tape);
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(tape);
    await tester.pump(const Duration(milliseconds: 400));
    expect(tester.widget<BoomBoxDeck>(deck).sideB, isTrue);
    final center = tester.getCenter(tape) + const Offset(-24, 5);
    final gesture = await tester.startGesture(center + const Offset(0, -20));
    await gesture.moveTo(center + const Offset(22, 0));
    await gesture.moveTo(center + const Offset(0, 20));
    await gesture.up();
    await tester.pump();
    expect(audio.positionListenable.value, greaterThan(Duration.zero));
    final before = audio.positionListenable.value;
    await tester.longPress(find.byKey(const Key('boombox_key_2')));
    await tester.pump(const Duration(milliseconds: 400));
    expect(audio.positionListenable.value, greaterThan(before));
    expect(audio.next, 0);
    await openMore(tester, 'Garage');
    await press(tester, find.text('02'));
    await press(tester, find.text('Rose'));
    await press(tester, find.byTooltip('Mint'));
    await press(tester, find.byKey(const Key('boombox_back_play')));
    expect(tester.widget<BoomBoxDeck>(deck).look.finish, 3);
    expect(tester.widget<BoomBoxDeck>(deck).look.rings, 5);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'first entry pauses audio, plays the intro and reveals the deck once',
      (tester) async {
    await setup(tester);
    await open(tester);
    expect(film.plays, 1);
    expect(audio.pauses, 1);
    expect(find.byType(VideoPlayer), findsOneWidget);
    expect(find.byType(IconButton), findsNothing);
    expect(find.byKey(const Key('boombox_player')), findsNothing);
    film.stream.add(VideoEvent(eventType: VideoEventType.completed));
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 850));
    await tester.pump();
    expect(audio.resumes, 1);
    expect(find.byType(VideoPlayer), findsNothing);
    expect(find.text('Midnight Drive'), findsOneWidget);
    expect(
      (await SharedPreferences.getInstance()).getBool(BoomBoxMode.seenKey),
      true,
    );
    await tester.tap(find.byTooltip('Exit BoomBox Mode'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await open(tester);
    expect(film.plays, 1);
    expect(find.byKey(const Key('boombox_player')), findsOneWidget);
    await tester.drag(
      find.byKey(const Key('boombox_volume')),
      const Offset(0, -30),
    );
    await tester.pump();
    expect(find.text('50%'), findsNothing);
    await tester.tap(find.byTooltip('Deck Pause'));
    await tester.pump();
    expect(audio.pauses, 2);
    await tester.tap(find.byKey(const Key('boombox_queue')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Queue'), findsOneWidget);
    expect(find.byKey(const Key('boombox_queue_modal')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  test(
      'loudness overlays the existing tone controls without editing the preset',
      () {
    final fx = AudioFxState(bassGainDb: 2.0, trebleGainDb: 1);
    final enabled = fx.copyWith(loudnessContour: true);
    final params =
        SkiftSoundLabDsp.serializeParams(enabled, isLiveTrack: false);
    expect(params['bassGainDb'], 5.5);
    expect(params['trebleGainDb'], 2.5);
    expect(enabled.copyWith(loudnessContour: false).bassGainDb, 2);
    expect(enabled.copyWith(masterBypass: true).isToneActive, isFalse);
  });

  test(
      'BoomBox bass dial overlays DSP without mutating global Sound Lab settings',
      () async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final ctrl = container.read(audioFxProvider.notifier);
    await Future<void>.delayed(Duration.zero);

    ctrl.applyEqPreset(EqPreset.rock);
    ctrl.setToneEnabled(false);
    final before = container.read(audioFxProvider);
    expect(before.bassGainDb, 0.0);
    expect(before.toneEnabled, isFalse);

    ctrl.setBoomBoxBassDb(6.5);
    final after = container.read(audioFxProvider);
    expect(after.boomBoxBassDb, closeTo(6.5, 0.01));
    expect(after.bassGainDb, 0.0);
    expect(after.toneEnabled, isFalse);
    expect(after.eqPreset, EqPreset.rock);
    expect(after.isToneActive, isTrue);

    final params = SkiftSoundLabDsp.serializeParams(after, isLiveTrack: false);
    expect(params['toneEnabled'], isTrue);
    expect(params['bassGainDb'], closeTo(6.5, 0.01));
    expect(params['trebleGainDb'], closeTo(0.0, 0.01));

    ctrl.setBoomBoxBassDb(0.0);
    final cleared = SkiftSoundLabDsp.serializeParams(
      container.read(audioFxProvider),
      isLiveTrack: false,
    );
    expect(cleared['toneEnabled'], isFalse);
    expect(cleared['bassGainDb'], closeTo(0.0, 0.01));
  });

  testWidgets('chassis keys, rotary inputs and FX share the player state',
      (tester) async {
    SharedPreferences.setMockInitialValues({BoomBoxMode.seenKey: true});
    await setup(tester);
    await open(tester);
    final scope = ProviderScope.containerOf(
      tester.element(find.byType(BoomBoxDeck)),
      listen: false,
    );
    Finder control(String id) => find.byKey(Key('boombox_$id'));
    Future<void> tap(String id) async {
      await tester.tap(control(id));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 320));
    }

    await tap('key_0');
    await tap('key_2');
    expect((audio.previous, audio.next), (1, 1));
    await tap('key_1');
    expect(find.byTooltip('Deck Play'), findsOneWidget);
    await tester.tap(find.byTooltip('Deck Play'));
    await tester.pump();
    expect(find.byTooltip('Deck Pause'), findsOneWidget);
    await tester.drag(control('chassis_volume'), const Offset(0, -28));
    await tester.pump();
    final value = scope.read(audioControllerProvider).playerVolume;
    expect(value, greaterThan(.5));
    expect(tester.widget<HardwareDial>(control('volume')).fraction, value);
    final center = tester.getCenter(control('volume'));
    final pointer = await tester.startGesture(center + const Offset(0, -28));
    await pointer.moveTo(center + const Offset(16, -22));
    await pointer.moveTo(center + const Offset(25, -12));
    await pointer.up();
    await tester.pump();
    expect(
      tester.widget<HardwareDial>(control('chassis_volume')).fraction,
      greaterThan(value),
    );
    for (int i = 0; i < 4; i++) {
      await tap('switch_$i');
    }
    final fx = scope.read(audioFxProvider);
    expect(fx.loudnessContour, isTrue);
    expect(fx.spatial8d, isTrue);
    expect(fx.overdrive, greaterThan(0));
    expect(fx.eqEnabled, isFalse);
    scope.read(audioFxProvider.notifier).setOverdrive(0);
    await tester.pump();
    expect(
      tester.widget<BoomBoxDeck>(find.byType(BoomBoxDeck)).switches[2].active,
      isFalse,
    );
    await tester.pump(const Duration(seconds: 1));
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'BoomBox lyrics follow seeks, gaps, offsets and restore the chosen meter',
      (tester) async {
    SharedPreferences.setMockInitialValues({BoomBoxMode.seenKey: true});
    int requests = 0;
    await setup(
      tester,
      lyrics: (song) {
        requests++;
        return const LyricsDocument(
          found: true,
          source: 'local',
          offsetMs: 500,
          plainLyrics: '',
          syncedLines: [
            LyricLine(
              timestamp: Duration(seconds: 1),
              endTime: Duration(seconds: 3),
              text: 'The night bus hums',
            ),
            LyricLine(
              timestamp: Duration(seconds: 5),
              text: 'We ride the long way home',
            ),
            LyricLine(
              timestamp: Duration(seconds: 9),
              endTime: Duration(seconds: 14),
              text: 'With pockets full of change\nand a ticket to the city',
            ),
          ],
        );
      },
    );
    await open(tester);
    Finder button(String name) => find.byKey(Key('boombox_$name'));
    Future<void> advance() async {
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 450));
      await tester.pump();
    }

    String current() => tester.widget<Text>(button('lyric_line')).data!;
    await tester.tap(button('meter'));
    await advance();
    expect(requests, 0);
    final deck = find.byType(BoomBoxDeck);
    final before = tester.getRect(deck);
    final speaker = tester.getRect(button('driver_left'));
    final keys = tester.getRect(button('key_1'));
    final meter = tester.getRect(button('meter')).expandToInclude(
          tester.getRect(button('visualizer')),
        );
    void checkGeometry() {
      expect(tester.getRect(deck), before);
      expect(tester.getRect(button('driver_left')), speaker);
      expect(tester.getRect(button('key_1')), keys);
    }

    await tester.tap(button('visualizer'));
    await tester.pump();
    checkGeometry();
    await advance();
    expect(tester.getRect(button('lyrics')), meter);
    checkGeometry();
    expect(button('lyric_note'), findsOneWidget);
    for (final entry in <int, String?>{
      1200: null,
      1900: 'The night bus hums',
      3800: null,
      7100: 'We ride the long way home',
      9800: 'With pockets full of change and a ticket to the city',
      13800: 'With pockets full of change and a ticket to the city',
      14700: null,
      2000: 'The night bus hums',
    }.entries) {
      audio.at(entry.key);
      await advance();
      if (entry.value == null) {
        expect(button('lyric_note'), findsOneWidget);
        expect(button('lyric_line'), findsNothing);
        checkGeometry();
        continue;
      }
      expect(current(), entry.value);
      expect(
        tester.widget<Text>(button('lyric_line')).style?.fontFamily,
        'NDot',
      );
      expect(tester.widget<Text>(button('lyric_line')).maxLines, 1);
      expect(
        find.descendant(of: button('lyrics'), matching: find.byType(Text)),
        findsOneWidget,
      );
      checkGeometry();
    }
    expect(requests, 1);
    final scope = ProviderScope.containerOf(
      tester.element(find.byType(BoomBoxDeck)),
      listen: false,
    );
    final offsets = scope.read(lyricsOffsetMapProvider.notifier);
    await offsets.setOffset(_track.id, 1800);
    await advance();
    expect(button('lyric_note'), findsOneWidget);
    await offsets.setOffset(_track.id, 0);
    await advance();
    expect(current(), 'The night bus hums');
    await tester.tap(button('inspect'));
    await advance();
    await advance();
    expect(button('sequence'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await advance();
    await advance();
    expect(current(), 'The night bus hums');
    await tester.tap(button('lyrics'));
    await advance();
    checkGeometry();
    expect(
      find.bySemanticsLabel('Stereo levels. Change meter'),
      findsOneWidget,
    );
    expect((audio.pauses, audio.resumes), (0, 0));
  });

  testWidgets(
      'plain and missing lyrics are never displayed, even after a swipe',
      (tester) async {
    SharedPreferences.setMockInitialValues({BoomBoxMode.seenKey: true});
    await setup(
      tester,
      lyrics: (song) => song.id == _track.id
          ? const LyricsDocument(
              found: true,
              source: 'local',
              syncedLines: [],
              plainLyrics: 'First row\n\nSecond row\nThird row',
            )
          : const LyricsDocument.empty(),
    );
    await open(tester);
    await tester.tap(find.byKey(const Key('boombox_visualizer')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump();
    final screen = find.byKey(const Key('boombox_lyrics'));
    await tester.drag(screen, const Offset(-120, 0));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.byKey(const Key('boombox_lyric_note')), findsOneWidget);
    expect(find.text('First row'), findsNothing);
    audio.changeTrack(
      const MediaTrack(
        id: 'new',
        title: 'Other',
        artist: 'Artist',
        provider: TrackProvider.local,
        durationSec: 180,
      ),
    );
    await tester.pump();
    await tester.pump();
    expect(find.byKey(const Key('boombox_lyric_note')), findsOneWidget);
    expect(find.text('Second row'), findsNothing);
    await tester.tap(screen);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byKey(const Key('boombox_visualizer')), findsOneWidget);
  });

  testWidgets(
      'compact lyrics skip live lookups and show long lines with motion off',
      (tester) async {
    SharedPreferences.setMockInitialValues({BoomBoxMode.seenKey: true});
    final longLine = List.filled(10, 'long phrase').join(' ');
    await setup(
      tester,
      empty: true,
      lyrics: (song) {
        expect(song.isLive, isFalse);
        return LyricsDocument(
          found: true,
          source: 'local',
          syncedLines: [LyricLine(timestamp: Duration.zero, text: longLine)],
          plainLyrics: 'Ignore this',
        );
      },
    );
    tester.view.physicalSize = const Size(320, 620);
    await open(tester);
    final scope = ProviderScope.containerOf(
      tester.element(find.byType(BoomBoxDeck)),
      listen: false,
    );
    await scope.read(appSettingsProvider.notifier).setReduceMotion(true);
    await tester.pump();
    await tester.tap(find.byKey(const Key('boombox_visualizer')));
    await tester.pump();
    expect(find.text('Choose a track'), findsOneWidget);
    audio.changeTrack(
      const MediaTrack(
        id: 'station',
        title: 'Live',
        artist: 'Radio',
        provider: TrackProvider.local,
        durationSec: 0,
        isLive: true,
      ),
    );
    await tester.pump();
    expect(find.text('Live radio'), findsOneWidget);
    audio.changeTrack(_track);
    await tester.pump();
    await tester.pump();
    expect(find.text(longLine), findsOneWidget);
    await tester.tap(find.byKey(const Key('boombox_lyrics')));
    await tester.pump();
    expect(find.byKey(const Key('boombox_visualizer')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'Desk Mode follows rotation, hides controls and releases charging on exit',
      (tester) async {
    SharedPreferences.setMockInitialValues({BoomBoxMode.seenKey: true});
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    final changes = <bool>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('com.skift.app/window_focus'),
      (call) async {
        if (call.method == 'watchDeskPower') {
          changes.add(call.arguments as bool);
        }
        return true;
      },
    );
    final line = List.filled(10, 'Full width').join(' ');
    await setup(
      tester,
      lyrics: (_) => LyricsDocument(
        found: true,
        source: 'local',
        plainLyrics: 'Not allowed',
        syncedLines: [
          const LyricLine(timestamp: Duration.zero, text: '[Intro]'),
          LyricLine(
            timestamp: const Duration(seconds: 2),
            endTime: const Duration(seconds: 10),
            text: line,
          ),
          const LyricLine(timestamp: Duration(seconds: 12), text: 'Outro'),
        ],
      ),
    );
    await open(tester);
    Finder item(String id) => find.byKey(Key('boombox_$id'));
    final original = tester.getSize(item('driver_left'));
    await openMore(tester, 'Garage');
    await press(tester, item('desk_charging'));
    expect(tester.widget<SwitchListTile>(item('desk_charging')).value, isTrue);
    for (final show in LightShow.values) {
      await press(tester, find.text(show.label));
      expect(
        tester.widget<BoomBoxDeck>(find.byType(BoomBoxDeck)).lightShow,
        show,
      );
    }
    await press(tester, find.text('Neon Nights'));
    await press(tester, find.byKey(const Key('boombox_back_play')));
    expect(changes, isEmpty);
    tester.view.physicalSize = const Size(844, 390);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(item('desk'), findsOneWidget);
    expect(item('clock'), findsOneWidget);
    expect(find.text('NEON NIGHTS'), findsNothing);
    expect(find.text('BASS'), findsNothing);
    final clockBefore = tester.widget<Text>(item('clock')).data!;
    expect(clockBefore.contains('AM') || clockBefore.contains('PM'), isFalse);
    await tester.tap(item('clock'));
    await tester.pump();
    final clock12 = tester.widget<Text>(item('clock')).data!;
    expect(clock12.contains('AM') || clock12.contains('PM'), isTrue);
    await tester.tap(item('clock'));
    await tester.pump();
    final clock24 = tester.widget<Text>(item('clock')).data!;
    expect(clock24.contains('AM') || clock24.contains('PM'), isFalse);
    expect(changes, [true]);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(changes, [true, false, true]);
    expect(
      tester.getRect(item('driver_left')).width,
      greaterThan(original.width * 1.5),
    );
    expect(tester.getSize(item('desk_lyrics')).width, greaterThan(800));
    expect(item('lyric_note'), findsOneWidget);
    audio.at(2400);
    await tester.pump();
    await tester.pump(const Duration(seconds: 5));
    expect(find.text(line), findsOneWidget);
    final start = tester.getTopLeft(item('lyric_line')).dx;
    audio.at(9400);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(tester.getTopLeft(item('lyric_line')).dx, lessThan(start));
    expect(tester.widget<AnimatedOpacity>(item('desk_navigation')).opacity, 0);
    await tester.tap(item('key_1'));
    await tester.pump();
    expect(audio.pauses, 1);
    expect(tester.widget<AnimatedOpacity>(item('desk_navigation')).opacity, 1);
    audio.at(13000);
    await tester.pump();
    expect(item('lyric_note'), findsOneWidget);
    expect(find.text('Outro'), findsNothing);
    tester.view.physicalSize = const Size(390, 844);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(item('desk'), findsNothing);
    expect(changes, [true, false, true, false]);
    expect(tester.takeException(), isNull);
  });

  testWidgets('both removable cells are required to power the BoomBox',
      (tester) async {
    SharedPreferences.setMockInitialValues({BoomBoxMode.seenKey: true});
    await setup(tester);
    await open(tester);
    Finder part(String id) => find.byKey(Key('boombox_$id'));
    final deck = part('turntable');
    final cover = part('battery_cover');
    final left = part('battery_0');
    final right = part('battery_1');
    final off = part('power_off');
    final width = tester.getSize(deck).width;
    final drag =
        await tester.startGesture(tester.getCenter(part('driver_left')));
    await drag.moveBy(Offset(width * 245 / 360, 0));
    await drag.up();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(left, findsNothing);
    await press(tester, cover);
    expect(left, findsOneWidget);
    expect(right, findsOneWidget);
    expect(audio.pauses, 0);
    final rightSlot = tester.getCenter(right);
    await press(tester, left);
    expect(tester.getCenter(right), rightSlot);
    expect(audio.pauses, 1);
    expect(off, findsOneWidget);
    expect(part('queue'), findsNothing);
    await audio.togglePlayPause();
    expect(audio.resumes, 0);
    await press(tester, right);
    expect(find.text('Power off · 0/2 batteries'), findsOneWidget);
    await press(tester, left);
    expect(find.text('Power off · 1/2 batteries'), findsOneWidget);
    await press(tester, cover);
    expect(right, findsNothing);
    await press(tester, deck);
    await tester.pumpAndSettle();
    expect(part('rear'), findsNothing);
    await tester.tapAt(tester.getCenter(part('key_1')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 650));
    expect(audio.resumes, 0);
    expect(part('rear'), findsOneWidget);
    await press(tester, right);
    expect(off, findsNothing);
    expect(audio.resumes, 0);
    await press(tester, cover);
    await press(tester, deck);
    await tester.pumpAndSettle();
    await press(tester, part('key_1'));
    expect(audio.resumes, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('empty slots persist but leaving releases regular playback',
      (tester) async {
    SharedPreferences.setMockInitialValues({BoomBoxMode.seenKey: true});
    await setup(tester);
    await open(tester);
    Finder part(String id) => find.byKey(Key('boombox_$id'));
    final deck = part('turntable');
    final scope =
        ProviderScope.containerOf(tester.element(deck), listen: false);
    await scope.read(appSettingsProvider.notifier).setReduceMotion(true);
    await tester.pump();
    final width = tester.getSize(deck).width;
    await tester.dragFrom(
        tester.getCenter(part('driver_right')), Offset(-width * 245 / 360, 0));
    await tester.pump();
    await press(tester, part('battery_cover'));
    await press(tester, part('battery_1'));
    expect(audio.pauses, 1);
    await press(tester, find.byTooltip('Exit BoomBox Mode'));
    await audio.togglePlayPause();
    expect(audio.resumes, 1);
    await open(tester);
    expect(audio.pauses, 2);
    expect(part('power_off'), findsOneWidget);
    await press(tester, part('battery_1'));
    expect(part('power_off'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('drag around both sides, inspect the back and return to playback',
      (tester) async {
    SharedPreferences.setMockInitialValues({BoomBoxMode.seenKey: true});
    await setup(tester);
    await open(tester);
    Finder part(String id) => find.byKey(Key('boombox_$id'));
    final deck = part('turntable');
    final bounds = tester.getRect(deck);
    final handle = tester.getRect(part('inspect'));
    final playback =
        (audio.pauses, audio.resumes, audio.positionListenable.value);
    for (final direction in [1, -1]) {
      final start = direction == 1 ? part('driver_left') : part('driver_right');
      final gesture = await tester.startGesture(tester.getCenter(start));
      final step = Offset(direction * bounds.width * 122.5 / 360, 0);
      await gesture.moveBy(step);
      await tester.pump();
      expect(part('side'), findsOneWidget);
      expect(part('rear'), findsNothing);
      await gesture.moveBy(step);
      await gesture.up();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(part('rear'), findsOneWidget);
      expect(part('side'), findsNothing);
      expect(part('inspect'), findsNothing);
      expect(tester.getRect(deck), bounds);
      await tester.tap(deck);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pump();
      expect(part('rear'), findsNothing);
      expect(tester.getRect(part('inspect')), handle);
    }
    expect(
      (audio.pauses, audio.resumes, audio.positionListenable.value),
      playback,
    );
    await tester.tap(part('key_1'));
    await tester.pump();
    expect(find.byTooltip('Deck Play'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('turning a compact deck holds an angle with reduced motion',
      (tester) async {
    SharedPreferences.setMockInitialValues({BoomBoxMode.seenKey: true});
    await setup(tester);
    tester.view.physicalSize = const Size(320, 640);
    await open(tester);
    final deck = find.byKey(const Key('boombox_turntable'));
    final scope =
        ProviderScope.containerOf(tester.element(deck), listen: false);
    await scope.read(appSettingsProvider.notifier).setReduceMotion(true);
    await tester.pump();
    final offset = Offset(tester.getSize(deck).width * .18, 0);
    await tester.drag(deck, offset);
    await tester.pump();
    final side = find.byKey(const Key('boombox_side'));
    final angle = tester.getRect(side);
    await tester.pump(const Duration(seconds: 1));
    expect(tester.getRect(side), angle);
    expect(audio.positionListenable.value, Duration.zero);
    await tester.tap(deck);
    await tester.pump();
    expect(side, findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('deck meters cycle, cassette ejects and the hardware reassembles',
      (tester) async {
    SharedPreferences.setMockInitialValues({BoomBoxMode.seenKey: true});
    await setup(tester);
    await open(tester);
    Finder control(String id) => find.byKey(Key('boombox_$id'));
    Future<void> tap(String id) async {
      await tester.tap(control(id));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
    }

    for (final mode in ['Stereo levels', 'VU meters', 'Spectrum']) {
      await tap('meter');
      expect(find.bySemanticsLabel('$mode. Change meter'), findsOneWidget);
    }
    await tap('cassette');
    expect(find.text(_track.title), findsNWidgets(2));
    final original = tester.getRect(control('inspect'));
    final before = (audio.pauses, audio.resumes);
    await tap('inspect');
    expect(control('sequence'), findsOneWidget);
    expect(tester.getSize(control('sequence')), const Size(390, 844));
    await tester.pump(const Duration(milliseconds: 3900));
    for (int i = 0; i < 3; i++) {
      await tester.tap(control('probe_$i'));
      await tester.pump();
    }
    await tester.pump(const Duration(milliseconds: 3200));
    await tester.pump();
    expect(control('sequence'), findsNothing);
    expect((audio.pauses, audio.resumes), before);
    expect(tester.getRect(control('inspect')), original);
    expect(find.text(_track.title), findsNWidgets(2));
    await tap('cassette');
    expect(control('probe_0'), findsNothing);
    expect(find.text(_track.title), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the sequence can be skipped, replayed and closed with back',
      (tester) async {
    SharedPreferences.setMockInitialValues({BoomBoxMode.seenKey: true});
    await setup(tester);
    await open(tester);
    Finder control(String id) => find.byKey(Key('boombox_$id'));
    for (final back in [false, true]) {
      await tester.tap(control('inspect'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 1600));
      expect(control('sequence'), findsOneWidget);
      if (back) {
        await tester.binding.handlePopRoute();
      } else {
        await tester.tap(control('skip'));
      }
      await tester.pump();
      expect(control('sequence'), findsNothing);
      expect(control('inspect'), findsOneWidget);
      expect(find.byTooltip('Deck Pause'), findsOneWidget);
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('compact decks respect reduced motion and DSP locks',
      (tester) async {
    SharedPreferences.setMockInitialValues({BoomBoxMode.seenKey: true});
    await setup(tester);
    tester.view.physicalSize = const Size(320, 640);
    await open(tester);
    final deck = find.byType(BoomBoxDeck);
    final scope =
        ProviderScope.containerOf(tester.element(deck), listen: false);
    await scope.read(appSettingsProvider.notifier).setReduceMotion(true);
    final fx = scope.read(audioFxProvider.notifier);
    fx.setMonoDownmix(true);
    await tester.pump();
    expect(tester.widget<BoomBoxDeck>(deck).switches[1].tap, isNull);
    fx.toggleMasterBypass(true);
    await tester.pump();
    final controls = tester.widget<BoomBoxDeck>(deck);
    expect(controls.switches.every((sw) => sw.tap == null), isTrue);
    expect(controls.setVolume, isNotNull);
    await tester.tap(find.byKey(const Key('boombox_inspect')));
    await tester.pump();
    expect(find.byKey(const Key('boombox_probe_0')), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 3100));
    await tester.pump();
    expect(find.byKey(const Key('boombox_sequence')), findsNothing);
    tester.view.physicalSize = const Size(780, 360);
    await tester.pump();
    await tester.tap(find.byKey(const Key('boombox_inspect')));
    await tester.pump();
    expect(find.byKey(const Key('boombox_probe_1')), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 3100));
    await tester.pump();
    expect(find.byKey(const Key('boombox_sequence')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('phone intro covers the display with one undistorted video',
      (tester) async {
    SharedPreferences.setMockInitialValues({
      'skift_boombox_intro_seen_v1': true,
    });
    await setup(tester, empty: true);
    await open(tester);
    for (final size in const [Size(360, 800), Size(360, 640), Size(390, 844)]) {
      tester.view.physicalSize = size;
      await tester.pump();
      final film = find.byType(VideoPlayer);
      expect(film, findsOneWidget);
      final rect = tester.getRect(film);
      expect(rect.width, closeTo(size.width, .01));
      expect(rect.height, greaterThanOrEqualTo(size.height));
      expect((rect.center - size.center(Offset.zero)).distance, lessThan(.01));
      expect(rect.size.aspectRatio, closeTo(9 / 20, .0001));
      expect(find.byType(ImageFiltered), findsNothing);
    }
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
  });

  testWidgets(
      'back during the intro restores playback and leaves first view pending',
      (tester) async {
    await setup(tester);
    await open(tester);
    await tester.binding.handlePopRoute();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump();
    expect(audio.resumes, 1);
    expect(
      (await SharedPreferences.getInstance()).getBool(BoomBoxMode.seenKey),
      isNull,
    );
    expect(tester.takeException(), isNull);
  });

  for (final style in AppUiStyle.values) {
    testWidgets('main Settings opens BoomBox Mode in ${style.label}',
        (tester) async {
      SharedPreferences.setMockInitialValues({BoomBoxMode.seenKey: true});
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [audioControllerProvider.overrideWith((ref) => _Audio())],
          child: MaterialApp(
            theme: SkiftTheme.dark(),
            home: const ProfileMenuSheet(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final scope = ProviderScope.containerOf(
        tester.element(find.byType(ProfileMenuSheet)),
        listen: false,
      );
      await scope.read(appSettingsProvider.notifier).setUiStyle(style);
      await tester.pumpAndSettle();
      final button = find.byKey(const Key('open_boombox_mode'));
      await tester.ensureVisible(button);
      await tester.pumpAndSettle();
      await open(tester);
      expect(film.plays, 0);
      expect(find.text('Choose a song'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets(
    'spectrum polls only for active playback with motion enabled',
    (tester) async {
      var calls = 0;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('com.skift.app/sound_lab_dsp'),
        (call) async {
          expect(call.method, 'getSpectrumBands');
          expect(call.arguments['drivers'], true);
          expect(call.arguments['stereo'], true);
          calls++;
          return [
            ...List<double>.filled(36, .5),
            .4,
            .2,
            .8,
            .4,
            48000.0,
            .22,
            .4,
            .02,
            0.0,
          ];
        },
      );
      Future<void> draw(bool running, bool reduce) async {
        await tester.pumpWidget(
          MaterialApp(
            home: BoomBoxDeck(
              running: running,
              reduceMotion: reduce,
              volume: .75,
              title: _track.title,
              haptics: false,
              setVolume: null,
              actions: List<DeckAction>.filled(
                3,
                (
                  label: 'Play',
                  color: Colors.amber,
                  icon: Icons.play_arrow,
                  tap: null,
                  busy: false,
                ),
              ),
              switches: List<DeckSwitch>.filled(
                4,
                (
                  label: 'EQ',
                  active: false,
                  tap: null,
                ),
              ),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 20));
        await tester.pump(const Duration(milliseconds: 80));
      }

      await draw(true, false);
      expect(calls, greaterThan(0));
      final active = calls;
      await draw(false, false);
      await draw(true, true);
      expect(calls, active);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgets(
    'heavy kicks move the cabinet without a wave and pause stops motion',
    (tester) async {
      SharedPreferences.setMockInitialValues({BoomBoxMode.seenKey: true});
      var bass = .008;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('com.skift.app/sound_lab_dsp'),
        (call) async {
          if (call.method != 'getSpectrumBands') return null;
          return [
            ...List<double>.filled(36, 0),
            .036,
            .035,
            .07,
            .07,
            48000.0,
            0.0,
            0.0,
            bass,
            bass * 2,
          ];
        },
      );
      await setup(tester);
      await open(tester);
      final deck = find.byType(BoomBoxDeck);
      BassExplosion? effect() => tester.widget<BoomBoxDeck>(deck).explosion;
      expect(effect(), isNull);
      await press(tester, find.byKey(const Key('boombox_explosion')));
      final burst = effect()!;
      for (int i = 0; i < 42; i++) {
        await tester.pump(const Duration(milliseconds: 20));
      }
      expect(burst.isAnimating, isFalse);
      bass = .028;
      await tester.pump(const Duration(milliseconds: 20));
      await tester.pump(const Duration(milliseconds: 48));
      expect(burst.isAnimating, isTrue);
      expect(burst.punch, greaterThan(.6));
      final cabinet = find.byKey(const Key('boombox_recoil'));
      expect(tester.widget<Transform>(cabinet).transform.isIdentity(), isFalse);
      expect(find.byKey(const Key('boombox_pressure_wave')), findsNothing);
      await audio.pause();
      await tester.pump();
      expect(burst.isAnimating, isFalse);
      expect(burst.punch, 0);
      expect(tester.widget<Transform>(cabinet).transform.isIdentity(), isTrue);
      await openMore(tester, 'Garage');
      await press(tester, find.text('Soft'));
      await press(tester, find.byKey(const Key('boombox_explosion_preview')));
      expect(burst.strength, closeTo(.52, .001));
      expect(audio.resumes, 0);
      await tester.pump(const Duration(seconds: 1));
      expect(burst.isAnimating, isFalse);
      await press(tester, find.byTooltip('Exit BoomBox Mode'));
      await open(tester);
      expect(effect(), isNotNull);
      expect(tester.widget<BoomBoxDeck>(deck).softImpact, isTrue);
      final scope =
          ProviderScope.containerOf(tester.element(deck), listen: false);
      await scope.read(appSettingsProvider.notifier).setReduceMotion(true);
      await tester.pump();
      expect(effect(), isNull);
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgets('failed intro leaves the mode usable without marking it seen',
      (tester) async {
    await setup(tester, empty: true);
    await open(tester);
    film.stream.addError(
      PlatformException(code: 'decode', message: 'Decoder unavailable'),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 900));
    expect(find.text('Choose a song'), findsOneWidget);
    expect(
      (await SharedPreferences.getInstance()).getBool(BoomBoxMode.seenKey),
      isNull,
    );
    for (final size in [const Size(320, 568), const Size(844, 390)]) {
      tester.view.physicalSize = size;
      await tester.pump();
      expect(tester.takeException(), isNull);
    }
  });
}
