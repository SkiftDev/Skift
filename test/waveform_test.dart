import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:skift_app/core/audio/skift_audio_controller.dart';
import 'package:skift_app/core/audio/waveform.dart';
import 'package:skift_app/core/config/app_config.dart';
import 'package:skift_app/core/models/audio_fx_state.dart';
import 'package:skift_app/core/models/media_track.dart';
import 'package:skift_app/core/network/direct_soundcloud_client.dart';
import 'package:skift_app/core/network/direct_ytmusic_client.dart';
import 'package:skift_app/core/providers/skift_providers.dart';
import 'package:skift_app/core/stats/listening_journal.dart';
import 'package:skift_app/core/theme/skift_theme.dart';
import 'package:skift_app/features/player/widgets/waveform_page.dart';
import 'package:skift_app/features/player/widgets/waveform_scrubber.dart';
import 'package:skift_app/features/player/widgets/waveform_state.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

const song = MediaTrack(
  id: 'file',
  title: 'Cirrus',
  artist: 'Test',
  provider: TrackProvider.local,
  localFilePath: '/album.wav',
  cueStartMs: 20000,
  cueEndMs: 140000,
);

class TestDeck extends SkiftAudioController {
  TestDeck()
      : super(
          readConfig: SkiftAppConfig.initial,
          readFx: AudioFxState.new,
          ytMusicClient: DirectYtMusicClient(),
          soundCloudClient: DirectSoundCloudClient(),
          autoHydrateLastPlayed: false,
        ) {
    state =
        const PlaybackState(currentTrack: song, duration: Duration(minutes: 2));
  }
  final jumps = <int>[];
  @override
  Future<void> seek(Duration target) async => jumps.add(target.inMilliseconds);
  void next() => state = state.copyWith(
        currentTrack: const MediaTrack(
          id: 'next',
          title: 'Second',
          artist: 'Test',
          provider: TrackProvider.local,
          localFilePath: '/second.wav',
        ),
      );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() => SharedPreferences.setMockInitialValues({}));
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  tearDown(
    () => messenger.setMockMethodCallHandler(WaveformScan.channel, null),
  );

  test('zoom preserves the focused instant and stays within the recording', () {
    const full = WaveformViewport();
    final view = full.focus(4, .6, anchor: .3);
    expect(view.at(.3), closeTo(.6, 1e-8));
    expect(view.relative(.6), closeTo(.3, 1e-8));
    expect(view.focus(22, 1).end, 1);
    expect(view.focus(.5, 0).zoom, 1);
    expect(view.focus(3, 0).start, 0);
  });

  test('reduction preserves silence, isolated transients and band balance', () {
    final wave = WaveformData(
      Uint8List.fromList([
        0,
        0,
        0,
        0,
        255,
        120,
        230,
        0,
        50,
        30,
        0,
        230,
        255,
        0,
        0,
        0,
      ]),
    );
    expect(wave.column(0, .25).level, 0);
    expect(wave.column(.25, .5).bass, greaterThan(.8));
    expect(wave.column(.5, .75).treble, greaterThan(.8));
    expect(wave.column(.75, 1).level, greaterThan(0));
  });

  test(
      'persistent cache follows revisions and CUE bounds, private scans bypass disk',
      () async {
    final root = await Directory.systemTemp.createTemp('waveform_test_');
    addTearDown(() => root.delete(recursive: true));
    final file = await File('${root.path}/test.wav').writeAsBytes([1, 2, 3]);
    var scans = 0;
    messenger.setMockMethodCallHandler(WaveformScan.channel, (call) async {
      scans++;
      return Uint8List((call.arguments['bins'] as int) * 4);
    });
    Future<WaveformData?> load(int start, {bool persist = true}) =>
        WaveformScan(directory: () async => root).load(
          (path: file.path, startMs: start, lengthMs: 4000),
          persist: persist,
        );
    expect((await load(0))?.count, 100);
    await load(0);
    expect(scans, 1);
    await load(1000);
    expect(scans, 2);
    await file.writeAsBytes([1, 2, 3, 4]);
    await load(0);
    expect(scans, 3);
    await load(0, persist: false);
    expect(scans, 4);
    await load(2000, persist: false);
    await load(2000);
    expect(scans, 6);
  });

  test('unavailable, malformed and oversized audio falls back safely',
      () async {
    var calls = 0;
    messenger.setMockMethodCallHandler(WaveformScan.channel, (call) async {
      calls++;
      if (calls == 1) throw PlatformException(code: 'unsupported');
      return Uint8List(3);
    });
    Future<WaveformData?> scan(int duration) => WaveformScan().load(
          (path: '/audio', startMs: 0, lengthMs: duration),
          persist: false,
        );
    expect(await scan(0), isNull);
    expect(await scan(7200001), isNull);
    expect(calls, 0);
    expect(await scan(500), isNull);
    expect(await scan(500), isNull);
    expect(calls, 2);
  });

  test('a cancelled scan cannot publish a late result', () async {
    final pending = Completer<Uint8List>();
    final calls = <String>[];
    messenger.setMockMethodCallHandler(WaveformScan.channel, (call) async {
      calls.add(call.method);
      if (call.method == 'cancel') return null;
      return pending.future;
    });
    final scan = WaveformScan();
    final result =
        scan.load((path: '/audio', startMs: 0, lengthMs: 4000), persist: false);
    scan.cancel();
    pending.complete(Uint8List(400));
    expect(await result, isNull);
    expect(calls, ['analyze', 'cancel']);
  });

  test('named cues survive reload, stay isolated, and clear on sign-out',
      () async {
    final store = PersonalLibraryController('one');
    addTearDown(store.dispose);
    await store.setCue('song', 450, 'Intro');
    await store.toggleMark('song', 'line');
    await store.clearJournal();
    for (final owner in ['one', 'two']) {
      final account = PersonalLibraryController(owner);
      addTearDown(account.dispose);
      await account.ready;
      expect(account.state.cues['song']?[450], owner == 'one' ? 'Intro' : null);
    }
    final prefs = await SharedPreferences.getInstance();
    await PersonalLibraryController.clearAll(prefs);
    expect(
      prefs
          .getKeys()
          .where((key) => key.startsWith(PersonalLibraryController.prefix)),
      isEmpty,
    );
  });

  testWidgets(
      'pinching never seeks and the zoomed timeline maps taps and drags',
      (tester) async {
    var view = const WaveformViewport();
    final seeks = <double>[];
    await tester.pumpWidget(
      MaterialApp(
        theme: SkiftTheme.dark(),
        home: Scaffold(
          body: Center(
            child: StatefulBuilder(
              builder: (context, set) => WaveformScrubber(
                duration: const Duration(minutes: 2),
                progress: .5,
                onSeekFraction: seeks.add,
                viewport: view,
                onViewChanged: (v) => set(() => view = v),
              ),
            ),
          ),
        ),
      ),
    );
    final rect = tester.getRect(find.byType(WaveformScrubber));
    final a = await tester.startGesture(
      rect.center - const Offset(50, 0),
      pointer: 1,
    );
    final b = await tester.startGesture(
      rect.center + const Offset(50, 0),
      pointer: 2,
    );
    for (var i = 0; i < 6; i++) {
      await a.moveBy(const Offset(-15, 0));
      await b.moveBy(const Offset(15, 0));
      await tester.pump();
    }
    await b.up();
    await a.up();
    await tester.pumpAndSettle();
    expect(view.zoom, greaterThan(1));
    expect(seeks, isEmpty);
    await tester.tapAt(rect.centerLeft + Offset(rect.width * .2, 0));
    await tester.pump();
    expect(seeks.single, closeTo(view.at(.2), .001));
    await tester.dragFrom(rect.center, Offset(rect.width * .25, 0));
    await tester.pumpAndSettle();
    expect(seeks.last, closeTo(view.at(.75), .001));
  });

  testWidgets('cue editor seeks, deletes and resets on a track change',
      (tester) async {
    tester.view.physicalSize = const Size(360, 780);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final player = TestDeck();
    final store = PersonalLibraryController('test');
    await store.ready;
    final c = ProviderContainer(
      overrides: [
        audioControllerProvider.overrideWith((_) => player),
        personalLibraryProvider.overrideWith((_) => store),
        waveformProvider.overrideWith(
          (_) async => WaveformData(
            Uint8List.fromList(
              [
                for (var i = 0; i < 120; i++) ...[234, 100, i, 120 - i],
              ],
            ),
          ),
        ),
      ],
    );
    addTearDown(c.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: c,
        child:
            MaterialApp(theme: SkiftTheme.dark(), home: const WaveformPage()),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      c.read(waveformSourceProvider),
      (path: '/album.wav', startMs: 20000, lengthMs: 120000),
    );
    await tester.tap(find.byKey(const Key('waveform_add_cue')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField), 'Verse');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Verse'));
    await tester.pumpAndSettle();
    expect(player.jumps.last, 0);
    await tester.tap(find.byTooltip('Edit cue'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField), 'New verse');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('New verse'), findsOneWidget);
    await tester.tap(find.byTooltip('Edit cue'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    expect(find.text('New verse'), findsNothing);
    await tester.tap(find.byTooltip('Zoom in'));
    await tester.pumpAndSettle();
    expect(find.text('2×'), findsOneWidget);
    player.next();
    await tester.pumpAndSettle();
    expect(find.text('1×'), findsOneWidget);
    expect(find.text('Second'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
}
