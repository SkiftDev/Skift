import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:skift_app/core/models/media_track.dart';
import 'package:skift_app/core/models/radio_station.dart';
import 'package:skift_app/core/network/direct_radio_client.dart';
import 'package:skift_app/core/providers/skift_providers.dart';
import 'package:skift_app/core/theme/skift_theme.dart';
import 'package:skift_app/features/player/now_playing_sheet.dart';
import 'package:skift_app/features/shell/mobile_shell.dart';
import 'package:skift_app/features/tuner/tuner_screen.dart';
import 'package:skift_app/shared/widgets/skift_offline_view.dart';
import 'package:skift_app/shared/widgets/skift_skeleton.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _ToggleableRadioClient extends DirectRadioClient {
  bool isOnline = false;
  Completer<List<RadioStation>>? pendingCompleter;
  int fetchCalls = 0;

  @override
  Future<List<RadioStation>> fetchStations({
    String category = 'top',
    String country = 'PH',
    String searchQuery = '',
    int limit = 48,
  }) async {
    fetchCalls += 1;
    final completer = pendingCompleter;
    if (completer != null) {
      return completer.future;
    }
    if (!isOnline) {
      throw Exception('Device is offline');
    }
    return [
      RadioStation(
        uuid: 'st-retry-ok',
        name: 'Wish 107.5 Manila',
        streamUrl: 'https://stream.example.com/wish1075.mp3',
        homepage: '',
        favicon: '',
        country: 'Philippines',
        countryCode: 'PH',
        state: 'Metro Manila',
        language: 'English',
        tags: const ['pop'],
        codec: 'MP3',
        bitrate: 128,
        votes: 500,
        clicks: 2500,
      ),
    ];
  }

  @override
  Future<List<RadioCountryEntry>> fetchCountries({int limit = 60}) async {
    if (!isOnline) {
      throw Exception('Device is offline');
    }
    return RadioCountryEntry.curated;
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
    'Radio offline Try again shows loading/retrying feedback and reloads stations when connection returns',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1179, 2556);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(tester.view.reset);

      final client = _ToggleableRadioClient()..isOnline = false;

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            directRadioClientProvider.overrideWithValue(client),
          ],
          child: MaterialApp(
            theme: SkiftTheme.dark(),
            home: const Scaffold(body: TunerScreen()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Initially offline: SkiftOfflineView + Try again button are visible
      expect(find.byType(SkiftOfflineView), findsOneWidget);
      expect(find.text('Live Radio offline'), findsOneWidget);
      final retryBtn = find.byKey(const Key('offline_retry_button'));
      expect(retryBtn, findsOneWidget);
      expect(find.text('Try again'), findsOneWidget);
      expect(client.fetchCalls, 1);

      // Simulate network returning with an in-flight fetch to verify visual reload state
      client.isOnline = true;
      final delayedStations = Completer<List<RadioStation>>();
      client.pendingCompleter = delayedStations;

      await tester.scrollUntilVisible(
        retryBtn,
        200,
        scrollable: find
            .descendant(
              of: find.byKey(const Key('live_radio_root')),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tester.ensureVisible(retryBtn);
      await tester.pumpAndSettle();
      await tester.tap(retryBtn);
      await tester.pump();
      await tester.pump();

      expect(client.fetchCalls, 2);
      // Must actively enter loading skeleton instead of staying stuck on error
      expect(find.byType(TrackListSkeleton), findsOneWidget);

      // Complete retry request -> live stations render cleanly
      delayedStations.complete(
        await (_ToggleableRadioClient()..isOnline = true).fetchStations(),
      );
      client.pendingCompleter = null;
      await tester.pumpAndSettle();

      expect(find.byType(SkiftOfflineView), findsNothing);
      expect(find.text('Wish 107.5 Manila'), findsWidgets);
    },
  );

  testWidgets(
    'Radio preserves vivid broadcast colors even in Minimal color scheme',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1179, 2556);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(tester.view.reset);

      final client = _ToggleableRadioClient()..isOnline = true;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            directRadioClientProvider.overrideWithValue(client),
          ],
          child: MaterialApp(
            theme: SkiftTheme.dark(minimal: true),
            home: const Scaffold(body: TunerScreen()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final playBtn = tester.widget<Container>(
        find
            .descendant(
              of: find.byKey(const Key('radio_hero_play_button')),
              matching: find.byType(Container),
            )
            .first,
      );
      final decor = playBtn.decoration! as BoxDecoration;
      expect(decor.color, const Color(0xFFFF9A5C));
    },
  );

  testWidgets(
    'Live Radio uses mini player only and blocks opening full NowPlayingSheet',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1179, 2556);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(tester.view.reset);

      final container = ProviderContainer();
      addTearDown(container.dispose);

      const radioTrack = MediaTrack(
        id: 'radio_wish1075',
        title: 'Wish 107.5 Manila',
        artist: 'Metro Manila · MP3 128k',
        provider: TrackProvider.radio,
        isLive: true,
      );
      container.read(audioControllerProvider.notifier).state =
          container.read(audioControllerProvider).copyWith(
                currentTrack: radioTrack,
                isPlaying: true,
              );

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: SkiftTheme.dark(),
            home: Builder(
              builder: (context) => Scaffold(
                body: Center(
                  child: YtMusicGlassMiniPlayer(
                    title: radioTrack.title,
                    artist: radioTrack.artist,
                    artworkUrl: '',
                    localCoverPath: '',
                    seed: 1,
                    isLive: true,
                    isPlaying: true,
                    isBuffering: false,
                    duration: Duration.zero,
                    positionListenable: container
                        .read(audioControllerProvider.notifier)
                        .positionListenable,
                    onExpand: () => NowPlayingSheet.show(context),
                    onOpenConnectDevice: () {},
                    onPlayPause: () {},
                    onNext: () {},
                    onPrevious: () {},
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      final miniBar = find.byKey(const Key('mini_player_bar'));
      expect(miniBar, findsOneWidget);

      // Tapping or swiping up on Radio mini player must NOT open NowPlayingSheet
      await tester.tap(miniBar);
      await tester.pumpAndSettle();
      expect(find.byType(NowPlayingSheet), findsNothing);

      await tester.fling(miniBar, const Offset(0, -350), 900);
      await tester.pumpAndSettle();
      expect(find.byType(NowPlayingSheet), findsNothing);

      // Direct NowPlayingSheet.show call while Radio is active is also blocked
      final ctx = tester.element(miniBar);
      await NowPlayingSheet.show(ctx);
      await tester.pumpAndSettle();
      expect(find.byType(NowPlayingSheet), findsNothing);
    },
  );

  test(
    'DirectRadioClient.extractStreamUrlFromPlaylist extracts real stream URLs from XSPF, PLS, and M3U',
    () {
      const xspf = '''
<?xml version="1.0" encoding="UTF-8"?>
<playlist version="1" xmlns="http://xspf.org/ns/0/">
  <trackList>
    <track>
      <location>https://icecast.example.com/live.mp3</location>
    </track>
  </trackList>
</playlist>
''';
      expect(
        DirectRadioClient.extractStreamUrlFromPlaylist(
          xspf,
          pathLower: '/stream.xspf',
        ),
        'https://icecast.example.com/live.mp3',
      );

      const pls = '''
[playlist]
Title1=Listen at https://homepage.example.com
File1=https://stream.example.com:8000/radio.aac
Length1=-1
''';
      expect(
        DirectRadioClient.extractStreamUrlFromPlaylist(
          pls,
          pathLower: '/listen.pls',
        ),
        'https://stream.example.com:8000/radio.aac',
      );

      const m3u = '''
#EXTM3U
#EXTINF:-1,Station https://homepage.example.com
https://live.example.com/channel1.mp3
''';
      expect(
        DirectRadioClient.extractStreamUrlFromPlaylist(
          m3u,
          pathLower: '/channel.m3u',
        ),
        'https://live.example.com/channel1.mp3',
      );
    },
  );
}
