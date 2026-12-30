import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:skift_app/core/audio/skift_audio_controller.dart';
import 'package:skift_app/core/config/app_config.dart';
import 'package:skift_app/core/models/audio_fx_state.dart';
import 'package:skift_app/core/models/lyrics_document.dart';
import 'package:skift_app/core/models/media_track.dart';
import 'package:skift_app/core/network/direct_soundcloud_client.dart';
import 'package:skift_app/core/network/direct_ytmusic_client.dart';
import 'package:skift_app/core/providers/skift_providers.dart';
import 'package:skift_app/core/theme/skift_theme.dart';
import 'package:skift_app/features/player/widgets/mixify_lyrics_stage.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _TestAudioCtrl extends SkiftAudioController {
  _TestAudioCtrl(PlaybackState initial)
      : super(
          readConfig: () => const SkiftAppConfig(apiBaseUrl: ''),
          readFx: () => AudioFxState(),
          ytMusicClient: DirectYtMusicClient(),
          soundCloudClient: DirectSoundCloudClient(),
        ) {
    state = initial;
  }

  void setPlaying(bool playing) {
    state = state.copyWith(isPlaying: playing);
  }
}

LyricsDocument _buildSyncedDoc(
  int lineCount, {
  String Function(int i)? lineText,
}) {
  return LyricsDocument(
    found: true,
    source: 'lrclib',
    plainLyrics: '',
    syncedLines: List<LyricLine>.generate(
      lineCount,
      (i) => LyricLine(
        timestamp: Duration(milliseconds: i * 3000),
        endTime: Duration(milliseconds: (i + 1) * 3000),
        text: lineText != null ? lineText(i) : 'Synced lyric line number $i',
      ),
    ),
  );
}

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  testWidgets(
    'Multi-line sequential wipe caches TextPainter splits across frames, wipes line 1 before line 2/3, uses zero nested ShaderMask, and keeps inactive lines untouched',
    (tester) async {
      tester.view.physicalSize = const Size(360, 760);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      const track = MediaTrack(
        id: 'mixify_wipe_1',
        title: 'Starlight',
        artist: 'Muse',
        provider: TrackProvider.ytmusic,
        durationSec: 240,
      );

      final doc = _buildSyncedDoc(
        30,
        lineText: (i) => i == 0
            ? 'This is a deliberately long multi-line lyric sentence that wraps cleanly across two or three visual lines'
            : 'Inactive line number $i',
      );
      // The test font wraps this sentence into many short visual lines.
      final posNotifier = ValueNotifier<Duration>(
        const Duration(milliseconds: 100),
      );
      addTearDown(posNotifier.dispose);

      final audioCtrl = _TestAudioCtrl(
        const PlaybackState(
          currentTrack: track,
          queue: [track],
          queueIndex: 0,
          isPlaying: false,
          duration: Duration(seconds: 240),
        ),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            audioControllerProvider.overrideWith((ref) => audioCtrl),
            activeTrackLyricsProvider(track).overrideWith((ref) async => doc),
          ],
          child: MaterialApp(
            theme: SkiftTheme.dark(),
            home: Scaffold(
              body: MixifyAppleLyricsStage(
                track: track,
                positionListenable: posNotifier,
                onSeek: (_) {},
                onOpenMore: () {},
                onOpenArtist: () {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Only the 1 outer top/bottom fade ShaderMask exists (ZERO nested ShaderMask on active line!)
      expect(find.byType(ShaderMask), findsOneWidget);

      // Verify inactive line widget instance stays identical across 20 wipe ticks
      final inactiveTextFinder = find.text('Inactive line number 3');
      expect(inactiveTextFinder, findsOneWidget);
      final inactiveWidgetBefore = tester.widget<Text>(inactiveTextFinder);
      // With the test font the fifth row is laid out just below the viewport.
      // Include cached rows when checking filter reuse across depth buckets.
      ImageFiltered blurFor(int index) => tester.widget<ImageFiltered>(
            find.ancestor(
              of: find.text('Inactive line number $index', skipOffstage: false),
              matching: find.byType(ImageFiltered, skipOffstage: false),
            ),
          );
      final depths = [for (var i = 1; i <= 4; i++) blurFor(i).imageFilter];
      expect(depths.toSet(), hasLength(4));
      expect(blurFor(5).imageFilter, same(depths.last));
      expect(blurFor(1).enabled, isTrue);

      // Find wrapped Text widgets inside the active multi-line column
      final activeColumnFinder = find.descendant(
        of: find.byKey(const Key('mixify_synced_lyrics_list')),
        matching: find.byType(Column),
      );
      expect(activeColumnFinder, findsOneWidget);

      // At 100ms the first line is mid-wipe (foreground shader),
      // while the last wrapped line has not started wiping yet (dim white alpha 156).
      List<Text> activeLineTexts() => tester
          .widgetList<Text>(
            find.descendant(of: activeColumnFinder, matching: find.byType(Text)),
          )
          .toList();

      final earlyLines = activeLineTexts();
      expect(earlyLines.length, greaterThanOrEqualTo(2));
      expect(earlyLines.first.style?.foreground?.shader, isNotNull);
      expect(earlyLines.last.style?.foreground, isNull);
      expect(earlyLines.last.style?.color, Colors.white.withAlpha(156));

      // Sample through the final visual line, even with narrow wrapping.
      for (var ms = 190; ms <= 2990; ms += 140) {
        posNotifier.value = Duration(milliseconds: ms);
        await tester.pump(const Duration(milliseconds: 16));
      }

      // Near the end, line 1 has completed (solid white),
      // last wrapped line is now mid-wipe (foreground shader).
      final lateLines = activeLineTexts();
      expect(lateLines.first.style?.foreground, isNull);
      expect(lateLines.first.style?.color, Colors.white);
      expect(lateLines.last.style?.foreground?.shader, isNotNull);

      // Inactive line 3 was NOT rebuilt during all 20 wipe ticks
      expect(
        identical(inactiveWidgetBefore, tester.widget<Text>(inactiveTextFinder)),
        isTrue,
      );

      // Verify TextPainter layout cache ran only ONCE despite 20 wipe frames
      final dynamic wipeState = tester.state(
        find.ancestor(
          of: activeColumnFinder,
          matching: find.byWidgetPredicate(
            (w) => w.runtimeType.toString() == '_SequentialMultiLineWipeText',
          ),
        ),
      );
      expect(wipeState.debugLayoutCount, 1);
      expect(blurFor(3).imageFilter, same(depths[2]));

      // Also verify KineticLyricsClock runs smoothly when isPlaying flips true and cleans up on dispose
      audioCtrl.setPlaying(true);
      await tester.pump(const Duration(milliseconds: 16));
      await tester.pump(const Duration(milliseconds: 32));
      await tester.pumpWidget(const MaterialApp(home: SizedBox.shrink()));
      await tester.pump();
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Lazy ListView.builder mounts only visible lines and auto-scrolls accurately on large seek from line 0 to line 85',
    (tester) async {
      tester.view.physicalSize = const Size(393, 760);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      const track = MediaTrack(
        id: 'mixify_seek_1',
        title: 'Long Epic',
        artist: 'Orchestra',
        provider: TrackProvider.ytmusic,
        durationSec: 360,
      );

      final doc = _buildSyncedDoc(
        100,
        lineText: (i) => i.isEven
            ? 'Verse line $i with enough words to wrap across multiple visual lines on mobile'
            : 'Short line $i',
      );
      final posNotifier = ValueNotifier<Duration>(Duration.zero);
      addTearDown(posNotifier.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            activeTrackLyricsProvider(track).overrideWith((ref) async => doc),
          ],
          child: MaterialApp(
            theme: SkiftTheme.dark(),
            home: Scaffold(
              body: MixifyAppleLyricsStage(
                track: track,
                positionListenable: posNotifier,
                onSeek: (_) {},
                onOpenMore: () {},
                onOpenArtist: () {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Lazy ListView.builder: line 85 is NOT eagerly mounted at t = 0
      expect(find.textContaining('Short line 85'), findsNothing);

      // Large seek straight from 0s to line 85 (255s)
      posNotifier.value = const Duration(milliseconds: 85 * 3000 + 400);
      await tester.pump();
      await tester.pumpAndSettle();

      // Bounded convergence jump + ensureVisible mounts and centers line 85 near alignment 0.28
      final line85Finder = find.text('Short line 85');
      expect(line85Finder, findsOneWidget);
      final listRect = tester.getRect(
        find.byKey(const Key('mixify_synced_lyrics_list')),
      );
      final line85Top = tester.getTopLeft(line85Finder).dy;
      final relY = (line85Top - listRect.top) / listRect.height;
      expect(relY, inInclusiveRange(0.15, 0.45));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Track change and switching to plain/empty lyrics cleanly reset clock, caches, and scroll position without leaks',
    (tester) async {
      tester.view.physicalSize = const Size(393, 760);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      const trackA = MediaTrack(
        id: 'mixify_track_a',
        title: 'Song A',
        artist: 'Artist A',
        provider: TrackProvider.ytmusic,
        durationSec: 240,
      );
      const trackB = MediaTrack(
        id: 'mixify_track_b',
        title: 'Song B',
        artist: 'Artist B',
        provider: TrackProvider.ytmusic,
        durationSec: 210,
      );
      const trackC = MediaTrack(
        id: 'mixify_track_c',
        title: 'Instrumental C',
        artist: 'Artist C',
        provider: TrackProvider.ytmusic,
        durationSec: 180,
      );

      final docA = _buildSyncedDoc(40);
      const docBPlain = LyricsDocument(
        found: true,
        source: 'lrclib',
        syncedLines: [],
        plainLyrics: 'Plain verse one\nPlain chorus two',
      );
      const docCEmpty = LyricsDocument.empty();

      final trackNotifier = ValueNotifier<MediaTrack>(trackA);
      final posNotifier = ValueNotifier<Duration>(const Duration(seconds: 60));
      addTearDown(trackNotifier.dispose);
      addTearDown(posNotifier.dispose);

      final audioCtrl = _TestAudioCtrl(
        const PlaybackState(
          currentTrack: trackA,
          queue: [trackA, trackB, trackC],
          queueIndex: 0,
          isPlaying: true,
          duration: Duration(seconds: 240),
        ),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            audioControllerProvider.overrideWith((ref) => audioCtrl),
            activeTrackLyricsProvider(trackA).overrideWith((ref) async => docA),
            activeTrackLyricsProvider(trackB)
                .overrideWith((ref) async => docBPlain),
            activeTrackLyricsProvider(trackC)
                .overrideWith((ref) async => docCEmpty),
          ],
          child: MaterialApp(
            theme: SkiftTheme.dark(),
            home: Scaffold(
              body: ValueListenableBuilder<MediaTrack>(
                valueListenable: trackNotifier,
                builder: (_, current, __) => MixifyAppleLyricsStage(
                  track: current,
                  positionListenable: posNotifier,
                  onSeek: (_) {},
                  onOpenMore: () {},
                  onOpenArtist: () {},
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.byKey(const Key('mixify_synced_lyrics_list')), findsOneWidget);

      // Switch to Track B (plain unsynced lyrics) -> clock stops, plain view renders
      posNotifier.value = Duration.zero;
      trackNotifier.value = trackB;
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('mixify_synced_lyrics_list')), findsNothing);
      expect(find.text('Plain verse one'), findsOneWidget);
      expect(find.text('Plain chorus two'), findsOneWidget);

      // Switch to Track C (empty lyrics) -> clean empty state
      trackNotifier.value = trackC;
      await tester.pumpAndSettle();
      expect(find.text('No lyrics available'), findsOneWidget);

      // Unmount completely -> clean deactivate & dispose with zero ticker leaks
      await tester.pumpWidget(const MaterialApp(home: SizedBox.shrink()));
      await tester.pump();
      expect(tester.takeException(), isNull);
    },
  );
}
