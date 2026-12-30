import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:skift_app/core/models/app_ui_style.dart';
import 'package:skift_app/core/models/home_feed.dart';
import 'package:skift_app/core/models/media_track.dart';
import 'package:skift_app/core/models/ytm_search_models.dart';
import 'package:skift_app/core/network/direct_soundcloud_client.dart';
import 'package:skift_app/core/network/direct_ytmusic_client.dart';
import 'package:skift_app/core/providers/skift_providers.dart';
import 'package:skift_app/core/theme/skift_theme.dart';
import 'package:skift_app/features/search/song_catalog.dart';
import 'package:skift_app/features/search/song_search.dart';
import 'package:skift_app/features/search/widgets/apple_x_search_view.dart';
import 'package:skift_app/features/search/ytm_search_screen.dart';
import 'package:skift_app/features/shell/mobile_shell.dart';

const _song = MediaTrack(
    id: 'yt',
    title: 'Night Drive',
    artist: 'Luna',
    provider: TrackProvider.ytmusic,
    durationSec: 209);
const _cloudSong = MediaTrack(
    id: 'sc',
    title: 'Night Drive Remix',
    artist: 'Luna',
    provider: TrackProvider.soundcloud,
    durationSec: 201);
const _device = MediaTrack(
    id: 'local',
    title: 'Night Sky',
    artist: 'Luna',
    provider: TrackProvider.local,
    localFilePath: '/music/night.flac');

class _Youtube extends DirectYtMusicClient {
  final pending = Completer<YtmInstantSuggestions>();
  final pendingPage = Completer<YtmSearchPage<MediaTrack>>();
  final requests = <String>[];

  @override
  Future<YtmInstantSuggestions> fetchSearchSuggestions(String input) async {
    requests.add(input);
    if (input == 'wait') return pending.future;
    return YtmInstantSuggestions(
      query: input,
      keywords: [input, '$input remix', 'new $input'],
      topArtists: const [YtmArtistResult(browseId: 'UC1', name: 'Luna')],
      topSongs: const [_song],
      topPlaylists: const [
        YtmPlaylistResult(
            browseId: 'PL1', title: 'After Dark', author: 'Studio FM')
      ],
    );
  }

  @override
  Future<YtmSearchPage<MediaTrack>> searchPage(
    String query, {
    String filter = 'songs',
    String? continuationToken,
    int limit = 30,
  }) async {
    requests.add('submit $query');
    if (query == 'wait') return pendingPage.future;
    return const YtmSearchPage(items: [_song]);
  }
}

class _Cloud extends DirectSoundCloudClient {
  final requests = <String>[];
  @override
  Future<List<MediaTrack>> searchTracks(String query,
      {int limit = 20, int offset = 0}) async {
    requests.add(query);
    return [_cloudSong];
  }
}

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  late _Youtube youtube;
  late _Cloud cloud;
  late ProviderContainer scope;
  final input = find.byKey(const Key('ytm_search_input'));
  final tab = find.byKey(const Key('apple_x_nav_search'));

  Future<void> open(WidgetTester tester,
      {bool shell = false, bool offline = false}) async {
    SharedPreferences.setMockInitialValues(
        {'skift_app_ui_style_v1': 'apple_x'});
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(393, 852);
    addTearDown(tester.view.reset);
    youtube = _Youtube();
    cloud = _Cloud();
    scope = ProviderContainer(overrides: [
      directYtMusicClientProvider.overrideWithValue(youtube),
      directSoundCloudClientProvider.overrideWithValue(cloud),
      songIndexProvider
          .overrideWithValue(SongIndex([SongHit(_device, SongSource.device)])),
      appleXArtistAvatarUrlProvider
          .overrideWith((_, __) async => (url: '', localFilePath: '')),
      pulseFeedProvider
          .overrideWith((_) async => const PulseFeedData.offline()),
    ]);
    addTearDown(scope.dispose);
    final prefs = scope.read(appSettingsProvider.notifier);
    await tester.pump();
    if (offline) await prefs.setOfflineMode(true);
    await tester.pumpWidget(UncontrolledProviderScope(
      container: scope,
      child: MaterialApp(
        theme: SkiftTheme.dark(uiStyle: AppUiStyle.appleX),
        home: shell
            ? const MobileShell()
            : const YtmSearchScreen(autoFocus: false),
      ),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  }

  Future<void> select(WidgetTester tester, String name) async {
    final source = find.byKey(Key('search_source_$name'));
    await tester.ensureVisible(source);
    await tester.pump();
    await tester.tap(source);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump();
  }

  testWidgets('Source tabs only appear for a nonblank search', (tester) async {
    await open(tester);
    final sources = find.byKey(const Key('apple_x_search_sources'));
    expect(sources, findsNothing);
    await tester.tap(input);
    await tester.pump();
    expect(sources, findsNothing);
    await tester.enterText(input, 'night');
    await tester.pump();
    expect(sources, findsOneWidget);
    expect(find.text('All'), findsOneWidget);
    expect(find.text('YT Music'), findsOneWidget);
    expect(find.text('SoundCloud'), findsOneWidget);
    await select(tester, 'downloads');
    await tester.enterText(input, '   ');
    await tester.pump();
    expect(sources, findsNothing);
    await tester.enterText(input, 'night');
    await tester.pump();
    await tester.pump();
    expect(find.byKey(const Key('search_source_downloads')).hitTestable(),
        findsOneWidget);
    await tester.tap(find.byKey(const Key('ytm_search_clear_button')));
    await tester.pump();
    expect(sources, findsNothing);
    expect(tester.widget<TextField>(input).focusNode!.hasFocus, isTrue);
  });

  testWidgets(
      'All combines both services and the device, keeping focus and the query',
      (tester) async {
    await open(tester);
    final field = tester.element(input);
    await tester.enterText(input, 'night');
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump();
    expect(tester.element(input), same(field));
    expect(tester.widget<TextField>(input).focusNode!.hasFocus, isTrue);
    expect(find.text('Night Drive'), findsOneWidget);
    expect(find.text('Night Drive Remix'), findsOneWidget);
    expect(find.text('Night Sky'), findsOneWidget);
    expect(find.text('After Dark'), findsOneWidget);
    await select(tester, 'soundCloud');
    expect(find.text('Night Drive Remix'), findsOneWidget);
    expect(find.text('Night Drive'), findsNothing);
    expect(find.text('Night Sky'), findsNothing);
    expect(youtube.requests, ['night']);
    await select(tester, 'device');
    expect(find.text('Night Sky'), findsOneWidget);
    expect(find.text('Night Drive Remix'), findsNothing);
    expect(tester.widget<TextField>(input).controller!.text, 'night');
    await select(tester, 'youtube');
    await tester.tap(find.byKey(const Key('ytm_search_see_all_button')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(youtube.requests.last, 'submit night');
    expect(find.byKey(const Key('ytm_results_songs')), findsOneWidget);
    await select(tester, 'soundCloud');
    expect(find.text('Night Drive Remix'), findsOneWidget);
    expect(find.text('Night Drive'), findsNothing);
    await tester.tap(find.byKey(const Key('ytm_search_clear_button')));
    await tester.pump();
    expect(tester.widget<TextField>(input).controller!.text, isEmpty);
    expect(find.byKey(const Key('apple_x_search_sources')), findsNothing);
    expect(find.byKey(const Key('apple_x_search_back')), findsOneWidget);
    await tester.tap(find.byKey(const Key('apple_x_search_back')));
    await tester.pump();
    expect(find.byKey(const Key('apple_x_browse_categories_heading')),
        findsOneWidget);
    expect(find.byKey(const Key('apple_x_search_sources')), findsNothing);
  });

  testWidgets(
      'Narrow screens keep the source and final result above the keyboard',
      (tester) async {
    await open(tester);
    tester.view.physicalSize = const Size(320, 600);
    await tester.enterText(input, 'night');
    tester.view.viewInsets = const FakeViewPadding(bottom: 245);
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump();
    expect(find.byKey(const Key('apple_x_bottom_nav_bar')), findsNothing);
    await tester.drag(find.byKey(const Key('ytm_instant_suggestions_list')),
        const Offset(0, -600));
    await tester.pump(const Duration(milliseconds: 300));
    expect(
        tester.getBottomLeft(find.text('Night Drive Remix')).dy, lessThan(355));
    await select(tester, 'downloads');
    expect(find.byKey(const Key('search_source_downloads')).hitTestable(),
        findsOneWidget);
    expect(tester.widget<TextField>(input).controller!.text, 'night');
    await select(tester, 'lyrics');
    expect(find.byKey(const Key('search_source_lyrics')).hitTestable(),
        findsOneWidget);
    expect(cloud.requests, ['night']);
    expect(youtube.requests, ['night']);
  });

  testWidgets('Quick source changes never flash a progress bar',
      (tester) async {
    await open(tester);
    await tester.enterText(input, 'night');
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump();
    for (final source in ['youtube', 'soundCloud', 'all']) {
      final option = find.byKey(Key('search_source_$source'));
      await tester.ensureVisible(option);
      await tester.pump();
      await tester.tap(option);
      await tester.pump();
      expect(find.byType(LinearProgressIndicator), findsNothing);
      await tester.pump(const Duration(milliseconds: 200));
      await tester.pump();
      expect(find.byType(LinearProgressIndicator), findsNothing);
    }
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(LinearProgressIndicator), findsNothing);
    expect(find.text('Night Drive Remix'), findsOneWidget);
    expect(find.text('Night Drive'), findsOneWidget);
  });

  testWidgets('Only a slow empty source shows progress, until the next tab',
      (tester) async {
    await open(tester);
    await tester.enterText(input, 'wait');
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Night Drive Remix'), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsNothing);
    await select(tester, 'youtube');
    expect(find.byType(LinearProgressIndicator), findsNothing);
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
    await tester.tap(find.byKey(const Key('search_source_soundCloud')));
    await tester.pump();
    expect(find.byType(LinearProgressIndicator), findsNothing);
    youtube.pending.complete(const YtmInstantSuggestions.empty());
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump();
    expect(find.text('Night Drive Remix'), findsOneWidget);
  });

  testWidgets('Leaving pending song results cancels their delayed indicator',
      (tester) async {
    await open(tester);
    await tester.enterText(input, 'wait');
    await tester.pump();
    await select(tester, 'soundCloud');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    await select(tester, 'youtube');
    expect(youtube.requests, ['submit wait']);
    expect(find.byType(LinearProgressIndicator), findsNothing);
    await select(tester, 'soundCloud');
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(LinearProgressIndicator), findsNothing);
    expect(find.text('Night Drive Remix'), findsOneWidget);
    youtube.pendingPage.complete(const YtmSearchPage(items: [_song]));
    await tester.pump();
  });

  testWidgets('A late All response cannot replace a different source',
      (tester) async {
    await open(tester);
    await tester.enterText(input, 'wait');
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump();
    expect(find.text('Night Drive Remix'), findsOneWidget);
    await select(tester, 'soundCloud');
    youtube.pending.complete(
        const YtmInstantSuggestions(query: 'wait', topSongs: [_song]));
    await tester.pump();
    expect(find.text('Night Drive'), findsNothing);
    expect(find.text('Night Drive Remix'), findsOneWidget);
  });

  testWidgets(
      'Offline Search exposes only local tabs and never queries streaming services',
      (tester) async {
    await open(tester, offline: true);
    await tester.enterText(input, 'night');
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.byKey(const Key('search_source_youtube')), findsNothing);
    expect(find.byKey(const Key('search_source_soundCloud')), findsNothing);
    expect(find.byKey(const Key('search_source_downloads')), findsOneWidget);
    expect(find.byKey(const Key('search_source_lyrics')), findsOneWidget);
    expect(find.text('Night Sky'), findsOneWidget);
    expect(cloud.requests, isEmpty);
    expect(youtube.requests, isEmpty);
  });

  testWidgets(
      'Search is a persistent AppleX tab with one dock and a two-step back action',
      (tester) async {
    await open(tester, shell: true);
    await tester.tap(tab);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.byKey(const Key('apple_x_search_tab')), findsOneWidget);
    expect(find.byKey(const Key('apple_x_bottom_nav_bar')), findsOneWidget);
    await tester.enterText(input, 'night');
    await tester.pump();
    await select(tester, 'soundCloud');
    await tester.pump(const Duration(milliseconds: 200));
    await tester.tap(find.byKey(const Key('nav_tab_0')));
    await tester.pump();
    expect(input, findsNothing);
    await tester.tap(tab);
    await tester.pump();
    expect(tester.widget<TextField>(input).controller!.text, 'night');
    expect(find.text('Night Drive Remix'), findsOneWidget);
    expect(find.text('Night Drive'), findsNothing);
    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(find.byKey(const Key('apple_x_browse_categories_heading')),
        findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(scope.read(activeTabProvider), 0);
    expect(input, findsNothing);
    await tester.tap(tab);
    await tester.pump();
    await scope
        .read(appSettingsProvider.notifier)
        .setUiStyle(AppUiStyle.classic);
    await tester.pump();
    expect(scope.read(activeTabProvider), 0);
    expect(input, findsNothing);
  });

  testWidgets(
      'BoomBox returnOnPlay search returns on repeated searches, YT/SoundCloud switches, and Back without showing Search browse or dock',
      (tester) async {
    SharedPreferences.setMockInitialValues(
      {'skift_app_ui_style_v1': 'apple_x'},
    );
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(393, 852);
    addTearDown(tester.view.reset);
    youtube = _Youtube();
    cloud = _Cloud();
    scope = ProviderContainer(
      overrides: [
        directYtMusicClientProvider.overrideWithValue(youtube),
        directSoundCloudClientProvider.overrideWithValue(cloud),
        songIndexProvider.overrideWithValue(
          SongIndex([SongHit(_device, SongSource.device)]),
        ),
        appleXArtistAvatarUrlProvider
            .overrideWith((_, __) async => (url: '', localFilePath: '')),
        pulseFeedProvider
            .overrideWith((_) async => const PulseFeedData.offline()),
      ],
    );
    addTearDown(scope.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: scope,
        child: MaterialApp(
          theme: SkiftTheme.dark(uiStyle: AppUiStyle.appleX),
          home: Scaffold(
            body: Center(
              child: Builder(
                builder: (context) => ElevatedButton(
                  key: const Key('boombox_host_search'),
                  onPressed: () =>
                      YtmSearchScreen.open(context, returnOnPlay: true),
                  child: const Text('BoomBox Host'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    Future<void> openFromBoomBox() async {
      await tester.tap(find.byKey(const Key('boombox_host_search')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('ytm_standalone_search_screen')),
          findsOneWidget);
      expect(find.byKey(const Key('apple_x_bottom_nav_bar')), findsNothing);
      expect(find.byKey(const Key('apple_x_browse_categories_heading')),
          findsNothing);
    }

    // 1. First submitted search -> clicking song returns to BoomBox host.
    await openFromBoomBox();
    await tester.enterText(input, 'night');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Night Drive').first);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('boombox_host_search')), findsOneWidget);
    expect(find.byKey(const Key('ytm_standalone_search_screen')), findsNothing);

    // 2. Second search + switch to YT Music -> clicking song returns to BoomBox.
    await openFromBoomBox();
    await tester.enterText(input, 'night');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
    await select(tester, 'youtube');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Night Drive').first);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('boombox_host_search')), findsOneWidget);
    expect(find.byKey(const Key('ytm_standalone_search_screen')), findsNothing);

    // 3. Third search + switch to SoundCloud -> clicking song returns to BoomBox.
    await openFromBoomBox();
    await tester.enterText(input, 'night');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
    await select(tester, 'soundCloud');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Night Drive Remix').first);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('boombox_host_search')), findsOneWidget);
    expect(find.byKey(const Key('ytm_standalone_search_screen')), findsNothing);

    // 4. Back arrow returns directly to BoomBox (never AppleX Browse section).
    await openFromBoomBox();
    await tester.enterText(input, 'night');
    await tester.pump();
    await select(tester, 'youtube');
    await tester.pump();
    await tester.tap(find.byKey(const Key('apple_x_search_back')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('boombox_host_search')), findsOneWidget);
    expect(find.byKey(const Key('ytm_standalone_search_screen')), findsNothing);

    // 5. System Back also returns directly to BoomBox.
    await openFromBoomBox();
    await tester.enterText(input, 'night');
    await tester.pump();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('boombox_host_search')), findsOneWidget);
    expect(find.byKey(const Key('ytm_standalone_search_screen')), findsNothing);
  });
}
