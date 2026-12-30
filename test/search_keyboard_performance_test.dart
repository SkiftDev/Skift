import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:skift_app/core/audio/skift_audio_controller.dart';
import 'package:skift_app/core/config/app_config.dart';
import 'package:skift_app/core/models/audio_fx_state.dart';
import 'package:skift_app/core/models/media_track.dart';
import 'package:skift_app/core/models/ytm_search_models.dart';
import 'package:skift_app/core/network/direct_soundcloud_client.dart';
import 'package:skift_app/core/network/direct_ytmusic_client.dart';
import 'package:skift_app/core/providers/skift_providers.dart';
import 'package:skift_app/core/theme/skift_theme.dart';
import 'package:skift_app/features/search/ytm_search_screen.dart';
import 'package:skift_app/shared/widgets/track_artwork.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _StubSuggestYtClient extends DirectYtMusicClient {
  _StubSuggestYtClient(this.suggestions);

  final YtmInstantSuggestions suggestions;

  @override
  Future<YtmInstantSuggestions> fetchSearchSuggestions(String input) async {
    return suggestions;
  }
}

class _StubAudioController extends SkiftAudioController {
  _StubAudioController(PlaybackState initial)
      : super(
          readConfig: () => const SkiftAppConfig(apiBaseUrl: ''),
          readFx: () => AudioFxState(),
          ytMusicClient: DirectYtMusicClient(),
          soundCloudClient: DirectSoundCloudClient(),
        ) {
    state = initial;
  }
}

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  testWidgets(
    'Deferred focus reliably focuses after push animation, after rapid pop/re-open, and on instant/skipped transitions',
    (tester) async {
      late BuildContext hostContext;

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: SkiftTheme.dark(),
            home: Builder(
              builder: (ctx) {
                hostContext = ctx;
                return const Scaffold(body: Center(child: Text('Host')));
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 1. Standard animated open: does not steal focus mid-transition, focuses on completion
      unawaited(YtmSearchScreen.open(hostContext));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 16));
      final inputFinder = find.byKey(const Key('ytm_search_input'));
      expect(inputFinder, findsOneWidget);
      final fn = tester.widget<TextField>(inputFinder).focusNode!;
      expect(fn.hasFocus, isFalse);
      await tester.pump(const Duration(milliseconds: 50));
      expect(fn.hasFocus, isFalse);

      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(inputFinder).focusNode!.hasFocus, isTrue);

      // 2. Rapid pop & re-open mid-transition
      Navigator.of(hostContext).pop();
      await tester.pump(const Duration(milliseconds: 40));
      unawaited(YtmSearchScreen.open(hostContext));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 40));
      // Pop again mid-transition before focus fires
      Navigator.of(hostContext).pop();
      await tester.pump(const Duration(milliseconds: 40));
      // Re-open and let transition finish
      unawaited(YtmSearchScreen.open(hostContext));
      await tester.pumpAndSettle();

      expect(inputFinder, findsOneWidget);
      expect(tester.widget<TextField>(inputFinder).focusNode!.hasFocus, isTrue);
      expect(tester.takeException(), isNull);

      // 3. Instant / skipped transition (disableAnimations = true)
      Navigator.of(hostContext).pop();
      await tester.pumpAndSettle();

      await tester.pumpWidget(
        ProviderScope(
          child: MediaQuery(
            data: const MediaQueryData(disableAnimations: true),
            child: MaterialApp(
              theme: SkiftTheme.dark(),
              home: Builder(
                builder: (ctx) {
                  hostContext = ctx;
                  return const Scaffold(body: Center(child: Text('Host')));
                },
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      unawaited(YtmSearchScreen.open(hostContext));
      await tester.pump();
      await tester.pump();
      expect(inputFinder, findsOneWidget);
      expect(tester.widget<TextField>(inputFinder).focusNode!.hasFocus, isTrue);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'KeyboardBottomSpacer dynamically updates with keyboard open/predictive-bar/close while mini-player stays pinned and zero BackdropFilters render',
    (tester) async {
      tester.view.physicalSize = const Size(1179, 2556);
      tester.view.devicePixelRatio = 3.0;
      tester.view.viewInsets = FakeViewPadding.zero;
      addTearDown(tester.view.reset);

      const activeTrack = MediaTrack(
        id: 'playing_1',
        title: 'Starboy',
        artist: 'The Weeknd',
        provider: TrackProvider.ytmusic,
        durationSec: 230,
      );

      final container = ProviderContainer(
        overrides: [
          audioControllerProvider.overrideWith(
            (ref) => _StubAudioController(
              const PlaybackState(
                currentTrack: activeTrack,
                queue: [activeTrack],
                queueIndex: 0,
                isPlaying: true,
                duration: Duration(seconds: 230),
              ),
            ),
          ),
        ],
      );
      addTearDown(container.dispose);

      // Disable genre showcase so the short idle list mounts the spacer immediately
      await container
          .read(appSettingsProvider.notifier)
          .setSearchGenreShowcaseEnabled(false);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: SkiftTheme.dark(),
            home: const YtmSearchScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Zero live BackdropFilters on Search screen (even with active mini-player)
      expect(find.byType(BackdropFilter), findsNothing);

      final spacerFinder = find.byKey(const Key('ytm_keyboard_bottom_spacer'));
      final miniFinder = find.byKey(const Key('ytm_search_mini_player'));
      expect(spacerFinder, findsOneWidget);
      expect(miniFinder, findsOneWidget);

      final miniBottomInitial = tester.getRect(miniFinder).bottom;
      expect(tester.getSize(spacerFinder).height, closeTo(40.0, 0.5));

      // Keyboard opens (300 logical px = 900 physical px at DPR 3)
      tester.view.viewInsets = const FakeViewPadding(bottom: 900);
      await tester.pump();
      expect(tester.getSize(spacerFinder).height, closeTo(340.0, 0.5));
      expect(tester.getRect(miniFinder).bottom, closeTo(miniBottomInitial, 0.5));

      // Predictive text bar increases keyboard height (+48 logical px = +144 physical px)
      tester.view.viewInsets = const FakeViewPadding(bottom: 1044);
      await tester.pump();
      expect(tester.getSize(spacerFinder).height, closeTo(388.0, 0.5));
      expect(tester.getRect(miniFinder).bottom, closeTo(miniBottomInitial, 0.5));

      // Keyboard closes
      tester.view.viewInsets = FakeViewPadding.zero;
      await tester.pump();
      expect(tester.getSize(spacerFinder).height, closeTo(40.0, 0.5));
      expect(tester.getRect(miniFinder).bottom, closeTo(miniBottomInitial, 0.5));

      // Re-enable genre showcase and confirm still zero BackdropFilters
      await container
          .read(appSettingsProvider.notifier)
          .setSearchGenreShowcaseEnabled(true);
      await tester.pumpAndSettle();
      expect(find.byType(BackdropFilter), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Instant suggestions render without blocking on background artwork prewarm and dispose cleanly mid-prewarm',
    (tester) async {
      final prewarmGate = Completer<void>();
      var prewarmCalled = false;
      TrackArtwork.prewarmOverrideForTest = (urls, displaySize, targetPx) {
        prewarmCalled = true;
        return prewarmGate.future;
      };
      addTearDown(() {
        TrackArtwork.prewarmOverrideForTest = null;
      });

      const song = MediaTrack(
        id: 'yt_sug_1',
        videoId: 'sug123',
        title: 'Blinding Lights',
        artist: 'The Weeknd',
        artworkUrl: 'https://i.ytimg.com/vi/sug123/hqdefault.jpg',
        provider: TrackProvider.ytmusic,
        durationSec: 200,
      );

      final stubClient = _StubSuggestYtClient(
        const YtmInstantSuggestions(
          query: 'weeknd',
          keywords: ['weeknd blinding lights', 'weeknd starboy'],
          topSongs: [song],
          topArtists: [],
          topAlbums: [],
        ),
      );

      late BuildContext hostContext;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            directYtMusicClientProvider.overrideWithValue(stubClient),
          ],
          child: MaterialApp(
            theme: SkiftTheme.dark(),
            home: Builder(
              builder: (ctx) {
                hostContext = ctx;
                return const Scaffold(body: Center(child: Text('Host')));
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      unawaited(YtmSearchScreen.open(hostContext));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('ytm_search_input')),
        'weeknd',
      );
      await tester.pump(const Duration(milliseconds: 200));
      await tester.pump();

      // Suggestions appear immediately even though prewarmGate is NOT completed!
      expect(find.textContaining('blinding lights'), findsWidgets);
      expect(find.text('Blinding Lights'), findsOneWidget);
      expect(prewarmCalled, isTrue);

      // Pop and dispose YtmSearchScreen while background prewarm is still pending
      Navigator.of(hostContext).pop();
      await tester.pumpAndSettle();

      // Now complete background prewarm after dispose -> must throw zero errors
      prewarmGate.complete();
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );
}
