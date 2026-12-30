import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:skift_app/core/audio/skift_audio_controller.dart';
import 'package:skift_app/core/config/app_config.dart';
import 'package:skift_app/core/models/app_ui_style.dart';
import 'package:skift_app/core/models/audio_fx_state.dart';
import 'package:skift_app/core/models/home_feed.dart';
import 'package:skift_app/core/models/media_track.dart';
import 'package:skift_app/core/models/player_appearance.dart';
import 'package:skift_app/core/models/radio_station.dart';
import 'package:skift_app/core/models/ytm_search_models.dart';
import 'package:skift_app/core/network/direct_soundcloud_client.dart';
import 'package:skift_app/core/network/direct_ytmusic_client.dart';
import 'package:skift_app/core/providers/skift_providers.dart';
import 'package:skift_app/core/spotify/spotify_playlist_models.dart';
import 'package:skift_app/core/theme/skift_theme.dart';
import 'package:skift_app/features/deck/deck_screen.dart';
import 'package:skift_app/features/deck/widgets/apple_x_sound_lab_view.dart';
import 'package:skift_app/features/explore/widgets/apple_x_library_view.dart';
import 'package:skift_app/features/explore/widgets/collection_hero.dart';
import 'package:skift_app/features/explore/widgets/minx_library_view.dart';
import 'package:skift_app/features/explore/widgets/playlist_detail_page.dart';
import 'package:skift_app/features/explore/widgets/spotify_playlists_section.dart';
import 'package:skift_app/features/player/now_playing_sheet.dart';
import 'package:skift_app/features/player/widgets/mini_player_cover_anchor.dart';
import 'package:skift_app/features/pulse/widgets/apple_x_home_view.dart';
import 'package:skift_app/features/search/widgets/apple_x_search_view.dart';
import 'package:skift_app/features/search/ytm_search_screen.dart';
import 'package:skift_app/features/shell/widgets/app_ui_style_selector.dart';
import 'package:skift_app/features/shell/widgets/apple_x_dock.dart';
import 'package:skift_app/features/tuner/widgets/apple_x_radio_view.dart';
import 'package:skift_app/shared/widgets/track_artwork.dart';

class _FakeArtistPhotoClient extends DirectYtMusicClient {
  @override
  Future<YtmArtistResult?> resolveArtistByName(String artistName) async {
    return YtmArtistResult(
      browseId: 'UC_${artistName.hashCode}',
      name: artistName,
      artworkUrl: 'https://lh3.googleusercontent.com/artist_$artistName',
    );
  }
}

void main() {
  test('AppUiStyle parses apple_x and exposes isAppleX on theme tokens', () {
    expect(AppUiStyle.fromId('apple_x'), AppUiStyle.appleX);
    expect(AppUiStyle.appleX.label, 'AppleX');
    expect(AppUiStyle.appleX.isAppleX, isTrue);

    final darkTokens = SkiftTheme.dark(
      uiStyle: AppUiStyle.appleX,
    ).extension<SkiftThemeTokens>()!;
    expect(darkTokens.isAppleX, isTrue);
    expect(darkTokens.isMinxM3e, isFalse);

    final lightTokens = SkiftTheme.light(
      uiStyle: AppUiStyle.appleX,
    ).extension<SkiftThemeTokens>()!;
    expect(lightTokens.isAppleX, isTrue);
  });

  testWidgets('AppUiStyleSelector selects AppleX in settings', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final container = ProviderContainer();
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: SkiftTheme.dark(),
          home: const Scaffold(body: AppUiStyleSelector()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('ui_style_option_apple_x')), findsOneWidget);
    await tester.tap(find.byKey(const Key('ui_style_option_apple_x')));
    await tester.pumpAndSettle();

    final settings = container.read(appSettingsProvider);
    expect(settings.uiStyle, AppUiStyle.appleX);
    expect(settings.playerAppearance, MusicPlayerAppearance.classic);
    expect(settings.classicPlayerStyle, ClassicPlayerStyle.mixify);
  });

  testWidgets(
      'AppleX playlist routes render AppleX hero, numbered tracklist, and floating nav bar',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.reset);

    const tracks = [
      MediaTrack(
        id: 't1',
        title: 'Cards',
        artist: 'Doja Cat',
        provider: TrackProvider.local,
        localFilePath: 'cards.flac',
        durationSec: 210,
      ),
      MediaTrack(
        id: 't2',
        title: 'Jealous Type',
        artist: 'Doja Cat',
        provider: TrackProvider.local,
        localFilePath: 'jealous_type.flac',
        durationSec: 195,
      ),
    ];

    const localPage = PlaylistDetailPage(
      playlistId: 'vie',
      title: 'Vie',
      subtitle: 'Doja Cat',
      tracks: tracks,
      isCustom: true,
      svgAsset: 'assets/icons/lib_playlists.svg',
      accent: Colors.blue,
    );

    const importedPage = SpotifyPlaylistDetailPage(
      playlist: SpotifySyncedPlaylist(
        id: 'vie_synced',
        name: 'Vie',
        description:
            'I believe the weirdest ones survive, Doja Cat sings on Stranger — a line that just as easily applies to the whole record.',
        ownerName: 'Doja Cat',
        tracks: tracks,
      ),
    );

    for (final page in [localPage, importedPage]) {
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: SkiftTheme.dark(uiStyle: AppUiStyle.appleX),
            home: page,
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 400));

      expect(find.byKey(const Key('apple_x_collection_hero')), findsOneWidget);
      expect(find.text('Play'), findsOneWidget);
      expect(
        find.byKey(const Key('apple_x_hero_secondary_action')),
        findsOneWidget,
      );
      expect(find.byType(AppleXTrackRow), findsNWidgets(2));
      expect(
        find.descendant(
          of: find.byType(AppleXTrackRow),
          matching: find.byType(TrackArtwork),
        ),
        findsNWidgets(2),
      );
      expect(find.text('1'), findsOneWidget);
      expect(find.text('2'), findsOneWidget);
      expect(find.text('Cards'), findsOneWidget);
      expect(find.text('Jealous Type'), findsOneWidget);
      expect(find.byKey(const Key('apple_x_bottom_nav_bar')), findsOneWidget);

      await tester.pumpWidget(const SizedBox());
    }
  });

  void expectLightGlassPills(WidgetTester tester) {
    final pills = find.byType(AppleXGlassCapsule);
    expect(pills, findsNWidgets(2));
    for (var i = 0; i < 2; i++) {
      final surface = tester.widget<ClipRRect>(
        find.descendant(
          of: pills.at(i),
          matching: find.byType(ClipRRect),
        ).first,
      );
      final glass = surface.child! as BackdropFilter;
      expect(glass.enabled, isTrue);
      expect(glass.filter, same(kAppleXLiquidGlassFilter));
      final fill = glass.child! as ColoredBox;
      expect(fill.color.a, allOf(greaterThan(0), lessThan(1)));
      expect(fill.color.computeLuminance(), greaterThan(.8));
    }
  }

  testWidgets('AppleXMiniPlayer and AppleXBottomNavBar handle interactions',
      (tester) async {
    var toggled = 0;
    var nextTapped = 0;
    var selectedTab = 0;
    var searched = 0;
    final pos = ValueNotifier<Duration>(const Duration(seconds: 30));
    addTearDown(pos.dispose);

    await tester.pumpWidget(
      MaterialApp(
        theme: SkiftTheme.light(uiStyle: AppUiStyle.appleX),
        home: Scaffold(
          body: Align(
            alignment: Alignment.bottomCenter,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                AppleXMiniPlayer(
                  title: 'Kaanunna Kalyanam',
                  artist: 'Anurag Kulkarni & Sinduri Vishal',
                  artworkUrl: '',
                  localCoverPath: '',
                  seed: 42,
                  isLive: false,
                  isPlaying: true,
                  isBuffering: false,
                  duration: const Duration(minutes: 3),
                  positionListenable: pos,
                  onExpand: () {},
                  onPlayPause: () => toggled++,
                  onNext: () => nextTapped++,
                  onPrevious: () {},
                ),
                AppleXBottomNavBar(
                  currentIndex: 0,
                  reduceMotion: true,
                  onSelectTab: (idx) => selectedTab = idx,
                  onSearch: () => searched++,
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.byKey(const Key('apple_x_mini_player')), findsOneWidget);
    expect(find.byKey(const Key('apple_x_bottom_nav_bar')), findsOneWidget);
    expect(find.text('Kaanunna Kalyanam'), findsOneWidget);
    expectLightGlassPills(tester);
    expect(tester.widget<Text>(find.text('Home')).style?.shadows, isNull);

    await tester.tap(find.byKey(const Key('mini_player_play_pause')));
    await tester.tap(find.byKey(const Key('mini_player_next')));
    await tester.tap(find.byKey(const Key('nav_tab_1')));
    await tester.tap(find.byKey(const Key('apple_x_nav_search')));
    await tester.pump();

    expect(toggled, 1);
    expect(nextTapped, 1);
    expect(selectedTab, 1);
    expect(searched, 1);
  });

  testWidgets(
      'AppleX Search renders light glass search bar, artist strip, Browse Categories, and active Search dock',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          directYtMusicClientProvider.overrideWithValue(
            _FakeArtistPhotoClient(),
          ),
        ],
        child: MaterialApp(
          theme: SkiftTheme.light(uiStyle: AppUiStyle.appleX),
          home: const YtmSearchScreen(autoFocus: false),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.byKey(const Key('apple_x_search_title_header')), findsOneWidget);
    expect(find.byKey(const Key('apple_x_floating_search_bar')), findsOneWidget);
    expect(find.text('Artists, Songs, Lyrics and more'), findsOneWidget);
    expectLightGlassPills(tester);
    expect(find.byKey(const Key('apple_x_artist_quick_strip')), findsOneWidget);
    expect(
      find.byKey(const Key('apple_x_browse_categories_heading')),
      findsOneWidget,
    );
    expect(find.text('DJ Mixes'), findsOneWidget);
    expect(find.text('Pop'), findsOneWidget);
    expect(find.byKey(const Key('apple_x_bottom_nav_bar')), findsOneWidget);

    expect(find.byKey(const Key('apple_x_search_sources')), findsNothing);
  });

  testWidgets(
      'AppleXArtistQuickStrip resolves real artist profile photos via DirectYtMusicClient',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          directYtMusicClientProvider.overrideWithValue(
            _FakeArtistPhotoClient(),
          ),
        ],
        child: MaterialApp(
          theme: SkiftTheme.dark(uiStyle: AppUiStyle.appleX),
          home: Scaffold(
            body: AppleXArtistQuickStrip(
              artists: const ['Doja Cat'],
              tracks: const [],
              onSelectArtist: (_) {},
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    final artwork = tester.widget<TrackArtwork>(find.byType(TrackArtwork));
    expect(
      artwork.imageUrl,
      'https://lh3.googleusercontent.com/artist_Doja Cat',
    );
  });

  testWidgets(
      'AppleX Search hides recent searches and Clear until expand arrow is tapped',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.reset);

    final container = ProviderContainer(
      overrides: [
        directYtMusicClientProvider.overrideWithValue(
          _FakeArtistPhotoClient(),
        ),
      ],
    );
    addTearDown(container.dispose);
    container.read(recentSearchesProvider.notifier).addQuery('Doja Cat');

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: SkiftTheme.dark(uiStyle: AppUiStyle.appleX),
          home: const YtmSearchScreen(autoFocus: false),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.byKey(const Key('apple_x_recent_toggle')), findsOneWidget);
    expect(
      find.byKey(const Key('apple_x_recent_list_expanded')),
      findsNothing,
    );
    expect(
      find.byKey(const Key('apple_x_recent_clear_button')),
      findsNothing,
    );

    await tester.tap(find.byKey(const Key('apple_x_recent_toggle')));
    await tester.pump(const Duration(milliseconds: 300));

    expect(
      find.byKey(const Key('apple_x_recent_list_expanded')),
      findsOneWidget,
    );
    expect(
      find.byKey(const Key('apple_x_recent_clear_button')),
      findsOneWidget,
    );
    expect(find.text('Doja Cat'), findsOneWidget);

    await tester.tap(find.byKey(const Key('apple_x_recent_clear_button')));
    await tester.pump(const Duration(milliseconds: 300));

    expect(container.read(recentSearchesProvider), isEmpty);
    expect(find.byKey(const Key('apple_x_recent_toggle')), findsNothing);
  });

  testWidgets('AppleXLibraryView, AppleXRadioView, and AppleXHomeView render cleanly',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.reset);

    const sampleTrack = MediaTrack(
      id: 'ax1',
      title: 'Blinding Lights',
      artist: 'The Weeknd',
      provider: TrackProvider.local,
      durationSec: 200,
    );

    // 1. AppleXLibraryView
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: SkiftTheme.dark(uiStyle: AppUiStyle.appleX),
          home: Scaffold(
            body: AppleXLibraryView(
              activeTab: LibraryTab.liked,
              combinedTracks: const [sampleTrack],
              likedSongs: const [sampleTrack],
              downloadedTracks: const [],
              deviceFiles: const [],
              savedYtm: const [],
              savedSoundCloud: const [],
              savedRadio: const [],
              playlists: [
                MinxLibraryPlaylistItem(
                  id: 'p1',
                  title: 'Night Drive',
                  subtitle: '1 track',
                  icon: Icons.queue_music_rounded,
                  accent: Colors.blue,
                  tracks: const [sampleTrack],
                  onTap: () {},
                ),
              ],
              currentTrackId: null,
              isPlaying: false,
              onSelectTab: (_) {},
              onPlayTrack: (_, __) {},
              onShuffleTracks: (_) {},
              onOpenTrackOptions: (_, __) {},
              onOpenLocalImport: () {},
              onOpenTools: () {},
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.byKey(const Key('apple_x_library_title')), findsOneWidget);
    expect(find.byKey(const Key('apple_x_lib_row_playlists')), findsOneWidget);
    expect(find.byKey(const Key('apple_x_lib_row_liked')), findsOneWidget);
    expect(find.byKey(const Key('apple_x_library_recently_added')), findsOneWidget);

    // 2. AppleXRadioView
    final searchCtrl = TextEditingController();
    addTearDown(searchCtrl.dispose);
    final station = RadioStation(
      uuid: 'r1',
      name: 'Skift Live FM',
      streamUrl: 'https://example.com/live',
      country: 'Philippines',
      codec: 'AAC',
      bitrate: 128,
      tags: const ['pop', 'hits'],
    );
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: SkiftTheme.dark(uiStyle: AppUiStyle.appleX),
          home: Scaffold(
            body: AppleXRadioView(
              offlineMode: false,
              stationsAsync: AsyncValue.data([station]),
              countries: RadioCountryEntry.curated,
              selectedCountry: 'PH',
              countryName: 'The Philippines',
              selectedCategory: 'all',
              searchController: searchCtrl,
              searchQuery: '',
              vault: RadioVaultState(),
              activeStation: null,
              activeStationKey: null,
              isRadioPlaying: false,
              isBuffering: false,
              sleepTimerActive: false,
              sleepTimerLabel: '',
              selectedTabIndex: 0,
              onSelectTabIndex: (_) {},
              onSearchChanged: (_) {},
              onClearSearch: () {},
              onSelectCategory: (_) {},
              onOpenCountryPicker: () {},
              onTuneStation: (_, __) {},
              onTogglePlayPause: () {},
              onToggleSave: (_) {},
              onRandomStation: () {},
              onAddCustom: () {},
              onOpenSleepTimer: () {},
              onRetryDirectory: () {},
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.byKey(const Key('apple_x_radio_title')), findsOneWidget);
    expect(find.byKey(const Key('apple_x_radio_quick_grid')), findsOneWidget);
    expect(find.byKey(const Key('apple_x_live_radio_heading')), findsOneWidget);
    expect(find.text('Skift Live FM'), findsWidgets);

    // 3. AppleXHomeView
    final homeScroll = ScrollController();
    var profileOpens = 0;
    addTearDown(homeScroll.dispose);
    const shelf = MusicShelf(
      title: 'Pinoy Pop',
      subtitle: 'Skift Picks',
      tracks: [sampleTrack],
    );
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: SkiftTheme.dark(
            uiStyle: AppUiStyle.appleX,
            fontFamily: AppFontFamily.plusJakartaSans,
          ),
          home: Scaffold(
            body: AppleXHomeView(
              offlineMode: false,
              preferredSource: PreferredSoundSource.ytMusic,
              feedAsync: const AsyncValue.data(
                PulseFeedData(
                  ytmShelves: [shelf],
                  soundCloudTrending: [],
                  serverVaultTracks: [],
                  isFromLiveServer: true,
                  listenAgainTracks: [sampleTrack],
                ),
              ),
              extraYtmShelves: const [],
              loadingMoreYtmShelves: false,
              liveRecentTracks: const [sampleTrack],
              loadedTracks: const [sampleTrack],
              likedCount: 5,
              activeTrackId: null,
              isPlaying: false,
              scrollController: homeScroll,
              onRefresh: () async {},
              onPlayTrack: (_, __) {},
              onOpenTrackOptions: (_, __) {},
              onOpenLiked: () {},
              onOpenProfile: () => profileOpens++,
              onRetryOnline: () {},
            ),
          ),
        ),
      ),
    );
    // Let the previous screen's theme transition to the selected font.
    await tester.pump(kThemeAnimationDuration);
    await tester.pump(kThemeAnimationDuration);
    expect(find.byKey(const Key('apple_x_home_title')), findsOneWidget);
    final picks = find.byKey(const Key('apple_x_top_picks_heading'));
    final heading = tester.widget<RichText>(
      find.descendant(of: picks, matching: find.byType(RichText)),
    );
    expect(heading.text.style?.fontFamily, 'PlusJakartaSans');
    expect(find.byKey(const Key('apple_x_discovery_station_card')), findsOneWidget);
    expect(find.text('Listen Again'), findsOneWidget);

    final logo = find.byKey(const Key('home_skift_logo'));
    final profile = find.byKey(const Key('apple_x_home_more_btn'));
    final logoPosition = tester.getTopLeft(logo);
    final profilePosition = tester.getTopLeft(profile);
    final shelfPosition = tester.getTopLeft(find.text('Listen Again'));
    await tester.drag(
      find.byKey(const Key('apple_x_home_scroll')),
      const Offset(0, -160),
    );
    await tester.pump();
    expect(homeScroll.offset, greaterThan(0));
    expect(
      tester.getTopLeft(find.text('Listen Again')).dy,
      lessThan(shelfPosition.dy),
    );
    expect(tester.getTopLeft(logo), logoPosition);
    expect(tester.getTopLeft(profile), profilePosition);
    await tester.tap(profile);
    expect(profileOpens, 1);
  });

  testWidgets('AppleX upgrades Sound Lab with plain white chrome and keeps cream ivory elsewhere',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.reset);

    expect(kAppleXAccent, SkiftPalette.brandCream);

    final container = ProviderContainer();
    addTearDown(container.dispose);
    container.read(appSettingsProvider.notifier).setUiStyle(AppUiStyle.appleX);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: SkiftTheme.dark(uiStyle: AppUiStyle.appleX),
          home: const Scaffold(body: DeckScreen()),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 250));

    expect(find.byType(AppleXSoundLabView), findsOneWidget);
    expect(find.byKey(const Key('apple_x_lab_title')), findsOneWidget);
    expect(find.byKey(const Key('apple_x_lab_hero_card')), findsOneWidget);
    expect(find.byKey(const Key('apple_x_lab_preset_strip')), findsOneWidget);
    expect(find.byKey(const Key('lab_vst_knob_deck')), findsOneWidget);

    // Toggle A/B slot from the upgraded AppleX header pill
    expect(container.read(audioFxProvider).isSlotB, isFalse);
    await tester.tap(find.byKey(const Key('lab_ab_compare_button')));
    await tester.pump();
    expect(container.read(audioFxProvider).isSlotB, isTrue);

    // Scroll to categorized DSP sections and drill down into Equalizer
    await tester.scrollUntilVisible(
      find.byKey(const Key('sound_lab_tool_eq')),
      220,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('EQUALIZATION & CALIBRATION'), findsOneWidget);
    await tester.tap(find.byKey(const Key('sound_lab_tool_eq')));
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.byKey(const Key('sound_lab_section_eq')), findsOneWidget);
    expect(
      find.byKey(const Key('sound_lab_section_back_button')),
      findsOneWidget,
    );
  });

  testWidgets(
      'AppleX mini player drags into docked nav bar, switches tabs, and drags up to undock',
      (tester) async {
    var dockStarts = 0;
    var dockDelta = 0.0;
    var dockEnds = 0;
    var undockStarts = 0;
    var undockDelta = 0.0;
    var undockEnds = 0;
    var selectedTab = 0;
    var searched = 0;
    final pos = ValueNotifier<Duration>(const Duration(seconds: 20));
    addTearDown(pos.dispose);

    // 1. Drag down on AppleXMiniPlayer invokes dock callbacks
    await tester.pumpWidget(
      MaterialApp(
        theme: SkiftTheme.dark(uiStyle: AppUiStyle.appleX),
        home: Scaffold(
          body: Align(
            alignment: Alignment.bottomCenter,
            child: AppleXMiniPlayer(
              title: 'Starboy',
              artist: 'The Weeknd',
              artworkUrl: '',
              localCoverPath: '',
              seed: 7,
              isLive: false,
              isPlaying: true,
              isBuffering: false,
              duration: const Duration(minutes: 3),
              positionListenable: pos,
              onExpand: () {},
              onPlayPause: () {},
              onNext: () {},
              onPrevious: () {},
              onDockDragStart: () => dockStarts++,
              onDockDragUpdate: (dy) => dockDelta += dy,
              onDockDragEnd: (_) => dockEnds++,
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.drag(
      find.byKey(const Key('apple_x_mini_player')),
      const Offset(0, 60),
    );
    await tester.pump();
    expect(dockStarts, 1);
    expect(dockDelta, greaterThan(0));
    expect(dockEnds, 1);

    // 2. Docked AppleXDockedMiniNavBar opens 5-tab quick switcher & undocks on upward drag
    await tester.pumpWidget(
      MaterialApp(
        theme: SkiftTheme.dark(uiStyle: AppUiStyle.appleX),
        home: Scaffold(
          body: Align(
            alignment: Alignment.bottomCenter,
            child: AppleXDockedMiniNavBar(
              dockProgress: 1.0,
              isDragging: false,
              currentIndex: 0,
              searchActive: false,
              reduceMotion: true,
              title: 'Starboy',
              artist: 'The Weeknd',
              artworkUrl: '',
              localCoverPath: '',
              seed: 7,
              isLive: false,
              isPlaying: true,
              isBuffering: false,
              duration: const Duration(minutes: 3),
              positionListenable: pos,
              showProgressBar: true,
              swipeToSkipEnabled: true,
              onSelectTab: (idx) => selectedTab = idx,
              onSearch: () => searched++,
              onExpand: () {},
              onPlayPause: () {},
              onNext: () {},
              onPrevious: () {},
              onUndockDragStart: () => undockStarts++,
              onUndockDragUpdate: (dy) => undockDelta += dy,
              onUndockDragEnd: (_) => undockEnds++,
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.byKey(const Key('apple_x_docked_mini_nav_bar')), findsOneWidget);
    expect(find.byKey(const Key('apple_x_docked_quick_switcher')), findsNothing);

    await tester.tap(find.byKey(const Key('apple_x_docked_right_nav')));
    await tester.pump();
    expect(
      find.byKey(const Key('apple_x_docked_quick_switcher')),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const Key('nav_tab_3')));
    await tester.pump();
    expect(selectedTab, 3);

    await tester.tap(find.byKey(const Key('apple_x_docked_right_nav')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('apple_x_nav_search')));
    await tester.pump();
    expect(searched, 1);

    await tester.drag(
      find.byKey(const Key('apple_x_docked_mini_player')),
      const Offset(0, -60),
    );
    await tester.pump();
    expect(undockStarts, 1);
    expect(undockDelta, lessThan(0));
    expect(undockEnds, 1);
  });

  testWidgets(
      'Shared-element cover flight is disabled when Mixify player is selected',
      (tester) async {
    SharedPreferences.setMockInitialValues({
      'skift_app_ui_style_v1': 'apple_x',
    });
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.reset);

    const track = MediaTrack(
      id: 'mixify-disabled-1',
      title: 'After Hours',
      artist: 'The Weeknd',
      provider: TrackProvider.local,
      localFilePath: 'after_hours.flac',
      durationSec: 240,
    );
    final audio = SkiftAudioController(
      readConfig: () => const SkiftAppConfig(apiBaseUrl: ''),
      readFx: () => AudioFxState(),
      ytMusicClient: DirectYtMusicClient(),
      soundCloudClient: DirectSoundCloudClient(),
    )..state = const PlaybackState(
        currentTrack: track,
        queue: [track],
        queueIndex: 0,
        isPlaying: true,
      );

    final container = ProviderContainer(
      overrides: [audioControllerProvider.overrideWith((ref) => audio)],
    );
    addTearDown(container.dispose);
    await container.read(appSettingsProvider.notifier).reloadFromStorage();
    expect(
      container.read(appSettingsProvider).classicPlayerStyle,
      ClassicPlayerStyle.mixify,
    );

    final pos = ValueNotifier<Duration>(const Duration(seconds: 15));
    addTearDown(pos.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: SkiftTheme.dark(uiStyle: AppUiStyle.appleX),
          home: Scaffold(
            body: Builder(
              builder: (context) => Align(
                alignment: Alignment.bottomCenter,
                child: AppleXMiniPlayer(
                  title: track.title,
                  artist: track.artist,
                  artworkUrl: '',
                  localCoverPath: '',
                  seed: track.accentSeed,
                  isLive: false,
                  isPlaying: true,
                  isBuffering: false,
                  duration: const Duration(minutes: 4),
                  positionListenable: pos,
                  onExpand: () => NowPlayingSheet.show(context),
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

    await tester.tap(find.byKey(const Key('apple_x_mini_player')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));

    expect(MiniPlayerCoverAnchor.flightActive.value, isFalse);
    expect(FullPlayerCoverAnchor.flightActive.value, isFalse);
    expect(find.byKey(const Key('classic_shared_cover_flight')), findsNothing);
    final snapshot = tester.widget<SnapshotWidget>(
      find.ancestor(
        of: find.byType(NowPlayingSheet),
        matching: find.byType(SnapshotWidget),
      ).first,
    );
    expect(snapshot.controller.allowSnapshotting, isTrue);

    // Slow layout and first raster must not consume the visible slide.
    final route = ModalRoute.of(tester.element(find.byType(NowPlayingSheet)))!;
    final first = route.animation!.value;
    expect(first, inExclusiveRange(0, 0.15));
    await tester.pump(const Duration(milliseconds: 160));
    expect(route.animation!.value, inExclusiveRange(first, 0.3));
    await tester.pump(const Duration(milliseconds: 50));
    expect(route.animation!.value, greaterThan(0.19));
    await tester.pump(const Duration(milliseconds: 300));
    expect(snapshot.controller.allowSnapshotting, isFalse);
    final drag = await tester.startGesture(const Offset(168, 175));
    await drag.moveBy(const Offset(0, 36));
    await tester.pump();
    await drag.moveBy(const Offset(0, 32));
    await tester.pump();
    expect(find.byKey(const Key('apple_x_mini_player')), findsOneWidget);
    await drag.cancel();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    await tester.pump();
    expect(find.byType(NowPlayingSheet), findsOneWidget);
    Navigator.of(tester.element(find.byType(NowPlayingSheet))).pop();
    await tester.pump();
    expect(snapshot.controller.allowSnapshotting, isTrue);
    await tester.pump(const Duration(milliseconds: 240));
    await tester.pump();
    expect(find.byKey(const Key('apple_x_mini_player')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'Classic Default player zooms cover directly from mini player to cover card and shrinks back',
      (tester) async {
    SharedPreferences.setMockInitialValues({
      'skift_app_ui_style_v1': 'classic',
    });
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.reset);

    const track = MediaTrack(
      id: 'classic-default-shared-1',
      title: 'Blinding Lights',
      artist: 'The Weeknd',
      provider: TrackProvider.local,
      localFilePath: 'blinding_lights.flac',
      durationSec: 200,
    );
    final audio = SkiftAudioController(
      readConfig: () => const SkiftAppConfig(apiBaseUrl: ''),
      readFx: () => AudioFxState(),
      ytMusicClient: DirectYtMusicClient(),
      soundCloudClient: DirectSoundCloudClient(),
    )..state = const PlaybackState(
        currentTrack: track,
        queue: [track],
        queueIndex: 0,
        isPlaying: true,
      );

    final container = ProviderContainer(
      overrides: [audioControllerProvider.overrideWith((ref) => audio)],
    );
    addTearDown(container.dispose);
    await container.read(appSettingsProvider.notifier).reloadFromStorage();
    expect(
      container.read(appSettingsProvider).classicPlayerStyle,
      ClassicPlayerStyle.defaultStyle,
    );

    final pos = ValueNotifier<Duration>(const Duration(seconds: 10));
    addTearDown(pos.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: SkiftTheme.dark(uiStyle: AppUiStyle.classic),
          home: Scaffold(
            body: Builder(
              builder: (context) => Align(
                alignment: Alignment.bottomCenter,
                child: AppleXMiniPlayer(
                  title: track.title,
                  artist: track.artist,
                  artworkUrl: '',
                  localCoverPath: '',
                  seed: track.accentSeed,
                  isLive: false,
                  isPlaying: true,
                  isBuffering: false,
                  duration: const Duration(minutes: 3),
                  positionListenable: pos,
                  onExpand: () => NowPlayingSheet.show(context),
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

    final sourceRect = MiniPlayerCoverAnchor.capture()!.rect;
    await tester.tap(find.byKey(const Key('apple_x_mini_player')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));

    expect(MiniPlayerCoverAnchor.flightActive.value, isTrue);
    expect(FullPlayerCoverAnchor.flightActive.value, isTrue);
    final flightFinder = find.byKey(const Key('classic_shared_cover_flight'));
    expect(flightFinder, findsOneWidget);
    final midOpenRect = tester.getRect(flightFinder);
    expect(midOpenRect.width, greaterThan(sourceRect.width));
    expect(midOpenRect.top, lessThan(sourceRect.top));

    await tester.pump(const Duration(milliseconds: 350));
    expect(MiniPlayerCoverAnchor.flightActive.value, isFalse);
    expect(FullPlayerCoverAnchor.flightActive.value, isFalse);
    final destRect = FullPlayerCoverAnchor.capture()!.rect;
    expect(destRect.width, closeTo(destRect.height, 1.0));

    Navigator.of(tester.element(find.byType(NowPlayingSheet))).pop();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));

    expect(MiniPlayerCoverAnchor.flightActive.value, isTrue);
    expect(FullPlayerCoverAnchor.flightActive.value, isTrue);
    expect(flightFinder, findsOneWidget);
    final midCloseRect = tester.getRect(flightFinder);
    expect(midCloseRect.width, lessThan(destRect.width));
    expect(midCloseRect.width, greaterThan(sourceRect.width));

    await tester.pump(const Duration(milliseconds: 320));
    expect(MiniPlayerCoverAnchor.flightActive.value, isFalse);
    expect(FullPlayerCoverAnchor.flightActive.value, isFalse);
    expect(tester.takeException(), isNull);
  });
}
