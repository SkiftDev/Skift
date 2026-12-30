import 'package:audio_service/audio_service.dart' as media;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:just_audio/just_audio.dart' show ProcessingState;
import 'package:skift_app/core/audio/skift_audio_controller.dart';
import 'package:skift_app/core/audio/skift_audio_handler.dart';
import 'package:skift_app/core/config/app_config.dart';
import 'package:skift_app/core/launcher_icon.dart';
import 'package:skift_app/core/models/audio_fx_state.dart';
import 'package:skift_app/core/models/lyrics_document.dart';
import 'package:skift_app/core/models/media_track.dart';
import 'package:skift_app/core/models/music_style.dart';
import 'package:skift_app/core/network/direct_soundcloud_client.dart';
import 'package:skift_app/core/network/direct_ytmusic_client.dart';
import 'package:skift_app/core/providers/skift_providers.dart';
import 'package:skift_app/core/theme/skift_theme.dart';
import 'package:skift_app/features/player/listening_screen.dart';
import 'package:skift_app/features/profile/music_tweaks_page.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

const song = MediaTrack(
    id: 'track',
    title: 'My SONG (Official Video)',
    artist: 'Ana Cruz',
    album: 'One',
    durationSec: 90,
    provider: TrackProvider.ytmusic,
    videoId: 'video');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('All 25 name pairs round trip, preserving source metadata', () async {
    final ctrl = MusicStyleController(const MusicStyle());
    addTearDown(ctrl.dispose);
    for (final title in LetterCase.values) {
      for (final artist in LetterCase.values) {
        final style =
            MusicStyle(titles: title, artists: artist, cleanTitles: true);
        expect(await ctrl.save(style), isTrue);
        final restored = await MusicStyleController.load();
        expect(restored.labelSignature, style.labelSignature);
        expect(restored.title(song.title), title.apply('My SONG'));
        expect(restored.artist(song.artist), artist.apply('Ana Cruz'));
      }
    }
    expect(song.title, 'My SONG (Official Video)');
    expect(song.artist, 'Ana Cruz');
    expect(LetterCase.words.apply("ÉTÉ - DON'T STOP"), "Été - Don't Stop");
    expect(LetterCase.sentence.apply('🎧 hELLO WORLD'), '🎧 Hello world');
    expect(const MusicStyle(cleanTitles: true).title('[Lyrics]'), '[Lyrics]');
    expect(MusicStyle.fromJson({'titles': 'futureMode'}).titles,
        LetterCase.original);
  });

  test(
      'System queue and active metadata refresh even when track IDs stay the same',
      () {
    const style = MusicStyle(
        titles: LetterCase.upper, artists: LetterCase.lower, cleanTitles: true);
    final track = song.copyWith(artworkUrl: 'https://example.org/cover.png');
    final handler = SkiftAudioHandler();
    for (final mode in LockDetails.values) {
      final next = style.copyWith(lockDetails: mode);
      handler.publishQueue([track], style: next);
      handler.publishCurrentTrack(track, style: next);
      for (final item in [
        handler.queue.value.single,
        handler.mediaItem.value!
      ]) {
        expect(item.title, mode == LockDetails.hidden ? 'Skift' : 'MY SONG');
        expect(item.artist,
            mode == LockDetails.hidden ? 'Private playback' : 'ana cruz');
        expect(item.album, mode == LockDetails.hidden ? null : 'One');
        expect(item.artUri != null, mode == LockDetails.full);
        expect(item.duration, const Duration(seconds: 90));
      }
    }
  });

  test(
      'Expanded media actions preserve compact controls and exclude live seeks',
      () {
    for (final live in [false, true]) {
      final state = SkiftAudioHandler.buildPlaybackState(
          hasTrack: true,
          isPlaying: true,
          isResolvingStream: false,
          keepForegroundDuringTransition: false,
          playerProcessingState: ProcessingState.ready,
          position: Duration.zero,
          bufferedPosition: Duration.zero,
          speed: 1,
          queueLength: 3,
          queueIndex: 1,
          isLive: live,
          isShuffled: false,
          repeatMode: PlaybackRepeatMode.off,
          firstAction: LockAction.rewind,
          secondAction: LockAction.forward);
      expect(state.controls.contains(media.MediaControl.rewind), !live);
      expect(state.controls.contains(media.MediaControl.fastForward), !live);
      expect(state.androidCompactActionIndices, [0, 1, 2]);
    }
  });

  test(
      'Icons can be cancelled, applied once, restored, or retried after a failure',
      () async {
    const channel = MethodChannel('com.skift.app/launcher');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    var current = 'original';
    var fail = true;
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'current') return current;
      if (fail) throw PlatformException(code: 'ICON');
      current = call.arguments as String;
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    await LauncherIcons.stage(LauncherIcon.amethyst);
    expect(await LauncherIcons.current(), LauncherIcon.original);
    await LauncherIcons.stage(null);
    expect(await LauncherIcons.pending(), isNull);
    await LauncherIcons.stage(LauncherIcon.snow);
    expect(await LauncherIcons.applyPending(), isFalse);
    expect(await LauncherIcons.pending(), LauncherIcon.snow);
    fail = false;
    for (final icon in [
      ...LauncherIcon.values.skip(1),
      LauncherIcon.original
    ]) {
      await LauncherIcons.stage(icon);
      expect(await LauncherIcons.applyPending(), isTrue);
      expect(await LauncherIcons.current(), icon);
      expect(await LauncherIcons.pending(), isNull);
    }
  });

  Future<void> mount(WidgetTester tester, Widget page) async {
    tester.view.physicalSize = const Size(360, 760);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(ProviderScope(overrides: [
      activeTrackLyricsProvider(song).overrideWith((ref) async =>
          const LyricsDocument(
              found: true,
              source: 'test',
              plainLyrics: '',
              offsetMs: -500,
              syncedLines: [
                LyricLine(
                    timestamp: Duration(milliseconds: 400), text: 'Intro'),
                LyricLine(
                    timestamp: Duration(milliseconds: 600), text: 'Test line')
              ])),
      audioControllerProvider.overrideWith((ref) => SkiftAudioController(
            readConfig: SkiftAppConfig.initial,
            readFx: AudioFxState.new,
            ytMusicClient: DirectYtMusicClient(),
            soundCloudClient: DirectSoundCloudClient(),
            initialLastPlayedTrack: song,
            autoHydrateLastPlayed: false,
          )),
    ], child: MaterialApp(theme: SkiftTheme.dark(), home: page)));
    await tester.pump();
  }

  testWidgets(
      'Live preview combines both cases, swaps styles and hides metadata',
      (tester) async {
    await mount(tester, const MusicTweaksPage());
    expect(find.text('Personalization'), findsOneWidget);
    expect(find.byTooltip('Reset personalization'), findsOneWidget);
    for (final id in ['titles_LetterCase.upper', 'artists_LetterCase.lower']) {
      final option = find.byKey(ValueKey(id));
      await tester.ensureVisible(option);
      await tester.pumpAndSettle();
      await tester.tap(option);
      await tester.pumpAndSettle();
    }
    expect(find.text('MY SONG (OFFICIAL VIDEO)'), findsOneWidget);
    expect(find.text('ana cruz'), findsOneWidget);
    await tester.ensureVisible(find.byTooltip('Swap title and artist styles'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Swap title and artist styles'));
    await tester.pumpAndSettle();
    expect(find.text('ANA CRUZ'), findsOneWidget);
    await tester.tap(find.text('Lock screen'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Hide details'));
    await tester.pumpAndSettle();
    expect(find.text('Private playback'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Tabs glide without a tap flash and follow page swipes',
      (tester) async {
    await mount(tester, const MusicTweaksPage());
    final tabs = find.byType(TabBar);
    final bar = tester.widget<TabBar>(tabs);
    final controller = DefaultTabController.of(tester.element(tabs));
    expect(bar.splashFactory, NoSplash.splashFactory);
    expect(
        bar.overlayColor!.resolve({WidgetState.pressed}), Colors.transparent);
    expect(bar.dividerHeight, 0);

    await tester.tap(find.text('Covers'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(controller.animation!.value, inExclusiveRange(0, 3));
    await tester.pumpAndSettle();
    expect(controller.index, 3);
    final drag = await tester.startGesture(
      tester.getCenter(find.byType(TabBarView)),
    );
    await drag.moveBy(const Offset(28, 0));
    await drag.moveBy(const Offset(220, 0));
    await tester.pump();
    expect(controller.animation!.value, inExclusiveRange(2, 3));
    await drag.up();
    await tester.pumpAndSettle();
    expect(controller.index, 2);
    expect(find.text('Lock screen & notifications'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Reduced motion switches tabs immediately', (tester) async {
    await mount(
      tester,
      const MediaQuery(
        data: MediaQueryData(disableAnimations: true, size: Size(360, 760)),
        child: MusicTweaksPage(),
      ),
    );
    final tabs = DefaultTabController.of(tester.element(find.byType(TabBar)));
    await tester.tap(find.text('Covers'));
    await tester.pump();
    expect(tabs.animation!.value, 3);
    expect(find.text('Cover thumbnails'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Cover changes persist and reset restores the defaults',
      (tester) async {
    await mount(tester, const MusicTweaksPage());
    await tester.tap(find.text('Covers'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Circle'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Black and white'));
    await tester.pumpAndSettle();
    final saved = await MusicStyleController.load();
    expect(saved.thumbnails, ThumbnailShape.circle);
    expect(saved.monochrome, isTrue);
    await tester.tap(find.byTooltip('Reset personalization'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Reset'));
    await tester.pumpAndSettle();
    final reset = await MusicStyleController.load();
    expect(reset.thumbnails, ThumbnailShape.original);
    expect(reset.monochrome, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
      'Android confirms, verifies the new icon and closes only after success',
      (tester) async {
    const channel = MethodChannel('com.skift.app/launcher');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    var current = 'matcha';
    var activate = false;
    final calls = <String>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call.method);
      if (call.method == 'current') return current;
      if (call.method == 'apply' && activate)
        current = call.arguments as String;
      if (call.method == 'closeAfterIconChange')
        expect(call.arguments, current);
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    await mount(tester, const MusicTweaksPage());
    await tester.tap(find.text('App icon'));
    await tester.pumpAndSettle();

    for (final icon in LauncherIcon.values) {
      final tile = find.byKey(Key('launcher_${icon.name}'));
      expect(tile, findsOneWidget);
      expect(find.image(AssetImage(icon.asset)), findsOneWidget);
    }
    for (final icon
        in LauncherIcon.values.skip(1).where((i) => i.name != current)) {
      final tile = find.byKey(Key('launcher_${icon.name}'));
      await tester.ensureVisible(tile);
      await tester.pumpAndSettle();
      await tester.tap(tile);
      await tester.pumpAndSettle();
      expect(find.text('Use the ${icon.label} icon?'), findsOneWidget);
      expect(find.text('Apply & close'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(await LauncherIcons.pending(), isNull);
    }
    expect(calls, ['current']);
    Future<void> confirmCoral() async {
      final tile = find.byKey(const Key('launcher_coral'));
      await tester.ensureVisible(tile);
      await tester.pumpAndSettle();
      await tester.tap(tile);
      await tester.pumpAndSettle();
      calls.clear();
      await tester.tap(find.text('Apply & close'));
      await tester.pumpAndSettle();
    }

    await confirmCoral();
    expect(calls, ['apply', 'current']);
    expect(find.textContaining('Could not change the icon'), findsOneWidget);
    expect(current, 'matcha');
    activate = true;
    await confirmCoral();
    expect(calls, ['apply', 'current', 'closeAfterIconChange']);
    expect(current, 'coral');
    expect(await LauncherIcons.pending(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('iOS changes icons without closing the app', (tester) async {
    const channel = MethodChannel('com.skift.app/launcher');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    var current = 'coral';
    final calls = <String>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call.method);
      if (call.method == 'current') return current;
      if (call.method == 'apply') current = call.arguments as String;
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    await mount(tester, const MusicTweaksPage());
    await tester.tap(find.text('App icon'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('launcher_original')));
    await tester.pumpAndSettle();
    expect(find.text('Apply & close'), findsNothing);
    await tester.tap(find.text('Apply'));
    await tester.pumpAndSettle();
    expect(current, 'original');
    expect(calls, ['current', 'apply', 'current']);
    await tester.pumpWidget(const SizedBox());
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

  test('Migrate seek settings and persist custom actions', () async {
    final legacy = MusicStyle.fromJson({'seekButtons': true});
    expect((legacy.firstAction, legacy.secondAction),
        (LockAction.rewind, LockAction.forward));
    final ctrl = MusicStyleController(legacy);
    addTearDown(ctrl.dispose);
    await ctrl.save(legacy.copyWith(
        firstAction: LockAction.favorite,
        secondAction: LockAction.shuffle,
        glass: false,
        motion: true,
        lyrics: true));
    final next = await MusicStyleController.load();
    expect((
      next.firstAction,
      next.secondAction,
      next.glass,
      next.motion,
      next.lyrics
    ), (
      LockAction.favorite,
      LockAction.shuffle,
      false,
      true,
      true
    ));
  });
  test('Extra media actions skip live playback', () {
    for (final live in [true, false]) {
      final state = SkiftAudioHandler.buildPlaybackState(
          hasTrack: true,
          isPlaying: true,
          isResolvingStream: false,
          keepForegroundDuringTransition: false,
          playerProcessingState: ProcessingState.ready,
          position: Duration.zero,
          bufferedPosition: Duration.zero,
          speed: 1,
          queueLength: 2,
          queueIndex: 0,
          isLive: live,
          isShuffled: true,
          repeatMode: PlaybackRepeatMode.one,
          firstAction: LockAction.favorite,
          secondAction: LockAction.repeat,
          favorite: true);
      expect(state.controls.skip(3).map((e) => e.customAction?.name),
          live ? <String>[] : ['skift.favorite', 'skift.repeat']);
      if (!live)
        expect(state.controls.last.androidIcon,
            'drawable/audio_service_repeat_one');
    }
  });
  testWidgets('Listening controls follow selected actions on narrow phones',
      (tester) async {
    await mount(tester, const ListeningScreen());
    tester.view.physicalSize = const Size(320, 720);
    final container =
        ProviderScope.containerOf(tester.element(find.byType(ListeningScreen)));
    await container.read(musicStyleProvider.notifier).save(const MusicStyle(
        firstAction: LockAction.shuffle, secondAction: LockAction.repeat));
    await tester.pump();
    await tester.tap(find.byTooltip('Enable shuffle'));
    await tester.pump();
    expect(find.byTooltip('Disable shuffle'), findsOneWidget);
    await tester.tap(find.byTooltip('Repeat is off'));
    await tester.pump();
    expect(find.byTooltip('Repeat is all'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets('Listening lyrics respect timing and private playback',
      (tester) async {
    await mount(tester, const ListeningScreen());
    final container =
        ProviderScope.containerOf(tester.element(find.byType(ListeningScreen)));
    final preferences = container.read(musicStyleProvider.notifier);
    await preferences.save(const MusicStyle(lyrics: true));
    await tester.pumpAndSettle();
    expect(find.text('Intro'), findsOneWidget);
    expect(find.text('Test line'), findsNothing);
    await preferences
        .save(const MusicStyle(lyrics: true, lockDetails: LockDetails.hidden));
    await tester.pump();
    expect(find.text('Private playback'), findsOneWidget);
    expect(find.text('Intro'), findsNothing);
    expect(find.text('Test line'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets('Touch lock removes playback targets until a long press',
      (tester) async {
    await mount(tester, const ListeningScreen());
    await tester.tap(find.byTooltip('Lock controls'));
    await tester.pump();
    expect(find.byTooltip('Next'), findsNothing);
    await tester.tap(find.text('Hold to unlock'));
    await tester.pump();
    expect(find.byTooltip('Next'), findsNothing);
    await tester.longPress(find.text('Hold to unlock'));
    await tester.pump();
    expect(find.byTooltip('Next'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
}
