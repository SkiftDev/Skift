import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:skift_app/app.dart';
import 'package:skift_app/core/models/home_feed.dart';
import 'package:skift_app/core/models/media_track.dart';
import 'package:skift_app/core/models/ytm_search_models.dart';
import 'package:skift_app/core/network/direct_soundcloud_client.dart';
import 'package:skift_app/core/network/direct_ytmusic_client.dart';
import 'package:skift_app/core/providers/skift_providers.dart';
import 'package:skift_app/core/taste/user_taste_profiler.dart';
import 'package:skift_app/features/search/ytm_search_screen.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _SpyYtMusicClient extends DirectYtMusicClient {
  int homeCalls = 0;
  int suggestCalls = 0;
  int searchCalls = 0;

  @override
  Future<List<MusicShelf>> fetchHomeShelves({
    UserTasteProfile? profile,
    bool forceRefresh = false,
  }) async {
    homeCalls++;
    return const [
      MusicShelf(
        title: 'Quick picks',
        subtitle: 'YOUTUBE MUSIC',
        tracks: [
          MediaTrack(
            id: 'ytm_spy_1',
            videoId: 'vidspy00001',
            title: 'YT Only Track',
            artist: 'YT Artist',
            provider: TrackProvider.ytmusic,
            durationSec: 210,
          ),
        ],
      ),
    ];
  }

  @override
  Future<YtmInstantSuggestions> fetchSearchSuggestions(String input) async {
    suggestCalls++;
    return YtmInstantSuggestions(
      query: input,
      keywords: const ['yt suggestion'],
      topSongs: const [],
      topArtists: const [],
      topAlbums: const [],
    );
  }

  @override
  Future<YtmSearchPage<MediaTrack>> searchPage(
    String query, {
    String filter = 'songs',
    String? continuationToken,
    int limit = 30,
  }) async => YtmSearchPage(items: await search(query, filter: filter, limit: limit));

  @override
  Future<List<MediaTrack>> search(
    String query, {
    String filter = 'songs',
    int limit = 20,
  }) async {
    searchCalls++;
    return const [
      MediaTrack(
        id: 'ytm_search_1',
        videoId: 'vidspy00002',
        title: 'YT Search Match',
        artist: 'YT Artist',
        provider: TrackProvider.ytmusic,
        durationSec: 200,
      ),
    ];
  }
}

class _SpySoundCloudClient extends DirectSoundCloudClient {
  int discoverCalls = 0;
  int searchCalls = 0;

  @override
  Future<List<MediaTrack>> fetchDiscoverTracks({
    String kind = 'trending',
    String genre = 'all-music',
    int limit = 16,
  }) async {
    discoverCalls++;
    return const [
      MediaTrack(
        id: 'sc_spy_1',
        title: 'SC Only Cut',
        artist: 'SC Creator',
        provider: TrackProvider.soundcloud,
        durationSec: 185,
      ),
    ];
  }

  @override
  Future<List<MediaTrack>> searchTracks(
    String query, {
    int limit = 20,
    int offset = 0,
  }) async {
    searchCalls++;
    return [
      MediaTrack(
        id: 'sc_search_$query',
        title: 'SC Match for $query',
        artist: 'Underground DJ',
        provider: TrackProvider.soundcloud,
        durationSec: 175,
      ),
    ];
  }
}

PulseFeedData _feedForSource(PreferredSoundSource source) {
  if (source == PreferredSoundSource.soundCloud) {
    final scTracks = List<MediaTrack>.generate(
      10,
      (i) => MediaTrack(
        id: 'sc_track_$i',
        title: 'Underground Flip $i',
        artist: 'Creator $i',
        provider: TrackProvider.soundcloud,
        durationSec: 178 + i * 9,
      ),
    );
    return PulseFeedData(
      ytmShelves: const [],
      soundCloudTrending: scTracks,
      soundCloudShelves: [
        MusicShelf(
          title: 'Top 50 Charts',
          subtitle: 'SOUNDCLOUD CHARTS',
          tracks: scTracks.take(6).toList(),
        ),
        MusicShelf(
          title: 'EDM & Festival Anthems',
          subtitle: 'SOUNDCLOUD EDM PLAYLIST',
          tracks: scTracks.take(5).toList(),
        ),
        MusicShelf(
          title: 'Electronic & Future Bass',
          subtitle: 'SOUNDCLOUD ELECTRONIC',
          tracks: scTracks.skip(2).take(5).toList(),
        ),
        MusicShelf(
          title: 'House & Club Sessions',
          subtitle: 'SOUNDCLOUD HOUSE',
          tracks: scTracks.skip(4).toList(),
        ),
      ],
      serverVaultTracks: const [],
      isFromLiveServer: true,
      source: PreferredSoundSource.soundCloud,
    );
  }

  final ytmTracks = List<MediaTrack>.generate(
    10,
    (i) => MediaTrack(
      id: 'ytm_track_$i',
      videoId: 'vid200000${i.toString().padLeft(2, '0')}',
      title: 'Pop Anthem $i',
      artist: 'Artist $i',
      provider: TrackProvider.ytmusic,
      durationSec: 205 + i * 6,
    ),
  );
  return PulseFeedData(
    ytmShelves: [
      MusicShelf(
        title: 'Quick picks',
        subtitle: 'YOUTUBE MUSIC',
        tracks: ytmTracks,
      ),
    ],
    soundCloudTrending: const [],
    serverVaultTracks: const [],
    isFromLiveServer: true,
    source: PreferredSoundSource.ytMusic,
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
    'Account & Menu Sound Source switches Home between YT Music Speed Dial and SoundCloud Waveform/Charts UI with rectangular Suggested Genres tabs',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(393, 852);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final container = ProviderContainer(
        overrides: [
          onboardingCompletedProvider.overrideWith(
            (ref) => OnboardingNotifier(initialValue: true),
          ),
          pulseFeedProvider.overrideWith((ref) async {
            final src = ref.watch(
              appSettingsProvider.select((s) => s.preferredSoundSource),
            );
            return _feedForSource(src);
          }),
          homeGenreTracksProvider.overrideWith((ref) async {
            final src = ref.watch(
              appSettingsProvider.select((s) => s.preferredSoundSource),
            );
            return _feedForSource(src).soundCloudTrending.isNotEmpty
                ? _feedForSource(src).soundCloudTrending.take(4).toList()
                : _feedForSource(src).ytmShelves.first.tracks.take(4).toList();
          }),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const SkiftApp(),
        ),
      );
      await tester.pumpAndSettle();

      // 1. Default YT Music Home: Suggested Genres rectangular bar (no EffectsTabBar) + Speed dial
      expect(find.byKey(const Key('home_effects_tab_menu')), findsNothing);
      expect(find.byKey(const Key('home_genres_tab_menu')), findsOneWidget);
      expect(find.byKey(const Key('genre_tab_all')), findsOneWidget);
      expect(find.byKey(const Key('genre_tab_pop')), findsOneWidget);
      expect(find.byKey(const Key('home_speed_dial_grid')), findsOneWidget);
      expect(find.byKey(const Key('home_soundcloud_feed')), findsNothing);
      expect(find.byKey(const Key('home_active_source_badge')), findsNothing);

      // Tap a rectangular genre tab on YT Music Home -> shows filtered genre header
      await tester.tap(find.byKey(const Key('genre_tab_pop')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('home_genre_results_header')), findsOneWidget);
      expect(find.text('YOUTUBE MUSIC GENRE'), findsOneWidget);
      await tester.tap(find.byKey(const Key('home_genre_clear_button')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('home_speed_dial_grid')), findsOneWidget);

      // 2. Open Account & Menu -> SOUND SOURCE main section -> select SoundCloud
      await tester.tap(find.byKey(const Key('home_profile_avatar_button')));
      await tester.pumpAndSettle();
      expect(find.text('SOUND SOURCE'), findsOneWidget);
      expect(
        find.byKey(const Key('profile_sound_source_section')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('sound_source_option_ytMusic')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('sound_source_option_soundCloud')),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const Key('sound_source_option_soundCloud')));
      await tester.pumpAndSettle();
      expect(
        container.read(appSettingsProvider).preferredSoundSource,
        PreferredSoundSource.soundCloud,
      );

      // Close Account & Menu -> Home now renders SoundCloud-native UI!
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('home_active_source_badge')), findsNothing);
      expect(find.text('SC'), findsNothing);
      expect(find.text('SOUNDCLOUD DISCOVER'), findsNothing);
      expect(find.text('SOUNDCLOUD CHARTS'), findsNothing);
      expect(find.text('CURATED BY SOUNDCLOUD GENRE'), findsNothing);
      expect(find.text('FRESH UPLOADS & REMIXES'), findsNothing);
      expect(find.text('SOUNDCLOUD EDM PLAYLIST'), findsNothing);
      expect(find.byKey(const Key('home_soundcloud_feed')), findsOneWidget);
      expect(find.byKey(const Key('sc_home_spotlight_card')), findsOneWidget);
      expect(find.byKey(const Key('sc_home_charts_shelf')), findsOneWidget);
      expect(find.byKey(const Key('sc_home_genre_playlists')), findsOneWidget);
      expect(find.text('Genre playlists'), findsOneWidget);
      expect(find.text('EDM & Festival Anthems'), findsWidgets);
      expect(find.byKey(const Key('home_speed_dial_grid')), findsNothing);
      expect(find.text('Trending stream'), findsOneWidget);
      expect(find.text('Top 50 Charts'), findsOneWidget);

      // SoundCloud genre rail exposes EDM first + SoundCloud-tailored genres
      expect(find.byKey(const Key('genre_tab_edm')), findsOneWidget);
      expect(find.byKey(const Key('genre_tab_electronic')), findsOneWidget);
      await tester.tap(find.byKey(const Key('genre_tab_edm')));
      await tester.pumpAndSettle();
      expect(find.text('SOUNDCLOUD GENRE'), findsNothing);

      // Switch back to YT Music -> clears active genre & restores Speed dial
      await tester.tap(find.byKey(const Key('home_profile_avatar_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('sound_source_option_ytMusic')));
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      expect(
        container.read(appSettingsProvider).preferredSoundSource,
        PreferredSoundSource.ytMusic,
      );
      expect(container.read(homeSelectedGenreProvider), isNull);
      expect(find.byKey(const Key('home_speed_dial_grid')), findsOneWidget);
      expect(find.byKey(const Key('home_soundcloud_feed')), findsNothing);
      expect(find.text('SoundCloud cuts'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Home follows the preferred source and an explicit SoundCloud search excludes YT Music',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(393, 852);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final spyYtm = _SpyYtMusicClient();
      final spySc = _SpySoundCloudClient();

      final container = ProviderContainer(
        overrides: [
          directYtMusicClientProvider.overrideWithValue(spyYtm),
          directSoundCloudClientProvider.overrideWithValue(spySc),
        ],
      );
      addTearDown(container.dispose);

      // 1. In YT Music mode, pulseFeedProvider calls ONLY YT Music (zero SoundCloud calls)
      final ytmFeed = await container.read(pulseFeedProvider.future);
      expect(ytmFeed.source, PreferredSoundSource.ytMusic);
      expect(ytmFeed.soundCloudTrending, isEmpty);
      expect(ytmFeed.soundCloudShelves, isEmpty);
      expect(spyYtm.homeCalls, 1);
      expect(spySc.discoverCalls, 0);

      // 2. Switch to SoundCloud mode -> pulseFeedProvider calls ONLY SoundCloud (zero new YT calls)
      await container
          .read(appSettingsProvider.notifier)
          .setPreferredSoundSource(PreferredSoundSource.soundCloud);
      final scFeed = await container.read(pulseFeedProvider.future);
      expect(scFeed.source, PreferredSoundSource.soundCloud);
      expect(scFeed.ytmShelves, isEmpty);
      expect(scFeed.soundCloudTrending, isNotEmpty);
      expect(scFeed.soundCloudShelves.length, greaterThanOrEqualTo(10));
      expect(
        scFeed.soundCloudShelves.map((s) => s.title),
        containsAll(<String>[
          'Top 50 Charts',
          'EDM & Festival Anthems',
          'Electronic & Future Bass',
          'House & Club Sessions',
          'Trap & Phonk Cuts',
          'Drum & Bass / Liquid',
        ]),
      );
      expect(spyYtm.homeCalls, 1);
      expect(spySc.discoverCalls, greaterThanOrEqualTo(10));

      // 3. Limit this search to SoundCloud.
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(home: YtmSearchScreen()),
        ),
      );
      await tester.pumpAndSettle();

      final scFilter = find.byKey(const Key('search_source_soundCloud'));
      await tester.ensureVisible(scFilter);
      await tester.pumpAndSettle();
      await tester.tap(scFilter);
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('ytm_search_input')),
        'phonk',
      );
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pumpAndSettle();

      // Instant suggestions used SoundCloud only
      expect(spyYtm.suggestCalls, 0);
      expect(spySc.searchCalls, greaterThanOrEqualTo(1));
      expect(find.text('SC Match for phonk'), findsWidgets);

      // Submit search -> results are SoundCloud-only, zero YT Music search calls, no YT category bar
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pumpAndSettle();

      expect(spyYtm.searchCalls, 0);
      expect(find.text('SC Match for phonk'), findsOneWidget);
      expect(find.byKey(const Key('ytm_cat_videos')), findsNothing);
      expect(find.byKey(const Key('ytm_cat_albums')), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'YT Music Home catalogs defensively exclude SoundCloud tracks from Speed Dial, Listen Again, and YT Music shelves',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(393, 852);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      const ytmTrack = MediaTrack(
        id: 'ytm_clean_1',
        videoId: 'vidclean001',
        title: 'Clean YT Song',
        artist: 'YT Singer',
        provider: TrackProvider.ytmusic,
        durationSec: 205,
      );
      const scLeakDial = MediaTrack(
        id: 'sc_leak_1',
        title: 'SC Leak In Shelf',
        artist: 'Leak DJ',
        provider: TrackProvider.soundcloud,
        durationSec: 180,
      );
      const scLeakListenAgain = MediaTrack(
        id: 'sc_leak_2',
        title: 'SC Leak In Listen Again',
        artist: 'Leak DJ 2',
        provider: TrackProvider.soundcloud,
        durationSec: 190,
      );
      const scLeakTrending = MediaTrack(
        id: 'sc_leak_3',
        title: 'SC Leak In Trending',
        artist: 'Leak DJ 3',
        provider: TrackProvider.soundcloud,
        durationSec: 175,
      );

      final container = ProviderContainer(
        overrides: [
          onboardingCompletedProvider.overrideWith(
            (ref) => OnboardingNotifier(initialValue: true),
          ),
          pulseFeedProvider.overrideWith((ref) async {
            return const PulseFeedData(
              ytmShelves: [
                MusicShelf(
                  title: 'Quick picks',
                  subtitle: 'YOUTUBE MUSIC',
                  tracks: [ytmTrack, scLeakDial],
                ),
                MusicShelf(
                  title: 'Pure SC Leak Shelf',
                  subtitle: 'SHOULD BE HIDDEN',
                  tracks: [scLeakDial],
                ),
              ],
              soundCloudTrending: [scLeakTrending],
              soundCloudShelves: [
                MusicShelf(
                  title: 'EDM & Festival Anthems',
                  subtitle: 'SOUNDCLOUD EDM PLAYLIST',
                  tracks: [scLeakTrending],
                ),
              ],
              listenAgainTracks: [scLeakListenAgain, ytmTrack],
              serverVaultTracks: [scLeakDial],
              isFromLiveServer: true,
              source: PreferredSoundSource.ytMusic,
            );
          }),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const SkiftApp(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('home_speed_dial_grid')), findsOneWidget);
      expect(find.text('Clean YT Song'), findsWidgets);
      expect(find.text('SC Leak In Shelf'), findsNothing);
      expect(find.text('SC Leak In Listen Again'), findsNothing);
      expect(find.text('SC Leak In Trending'), findsNothing);
      expect(find.text('Pure SC Leak Shelf'), findsNothing);
      expect(find.text('EDM & Festival Anthems'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
}
