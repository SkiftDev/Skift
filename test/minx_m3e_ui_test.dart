import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:skift_app/core/models/app_ui_style.dart';
import 'package:skift_app/core/models/audio_fx_state.dart';
import 'package:skift_app/core/models/home_feed.dart';
import 'package:skift_app/core/models/media_track.dart';
import 'package:skift_app/core/models/radio_station.dart';
import 'package:skift_app/core/providers/skift_providers.dart';
import 'package:skift_app/core/theme/skift_theme.dart';
import 'package:skift_app/features/deck/widgets/minx_sound_lab_view.dart';
import 'package:skift_app/features/explore/widgets/library_icon.dart';
import 'package:skift_app/features/explore/widgets/minx_library_view.dart';
import 'package:skift_app/features/profile/widgets/minx_settings_view.dart';
import 'package:skift_app/features/pulse/widgets/minx_home_view.dart';
import 'package:skift_app/features/shell/widgets/app_ui_style_selector.dart';
import 'package:skift_app/features/tuner/widgets/minx_radio_view.dart';
import 'package:skift_app/shared/widgets/minx_m3e_kit.dart';
import 'package:skift_app/shared/widgets/minx_track_menu_sheet.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  const sampleTrack = MediaTrack(
    id: 't1',
    title: 'Night Drive',
    artist: 'Skift Artist',
    provider: TrackProvider.ytmusic,
    isLosslessAvailable: true,
    accentSeed: 7,
  );

  final sampleStation = RadioStation(
    uuid: 'st1',
    name: 'Skift FM',
    streamUrl: 'https://example.com/live',
    country: 'Japan',
    countryCode: 'JP',
    codec: 'FLAC',
    bitrate: 320,
  );

  Widget wrap(Widget child, {ThemeData? theme}) {
    return ProviderScope(
      child: MaterialApp(
        theme: theme ?? SkiftTheme.dark(minimal: true),
        home: Scaffold(body: child),
      ),
    );
  }

  test('AppUiStyle and MinxM3eVariant parse ids and default safely', () {
    expect(AppUiStyle.fromId('classic'), AppUiStyle.classic);
    expect(AppUiStyle.fromId('minx_m3e'), AppUiStyle.minxM3e);
    expect(AppUiStyle.fromId('unknown'), AppUiStyle.classic);
    expect(AppUiStyle.fromId(null), AppUiStyle.classic);

    expect(
      MinxM3eVariant.fromId('minimal_x'),
      MinxM3eVariant.minimalX,
    );
    expect(
      MinxM3eVariant.fromId('material3_expressive'),
      MinxM3eVariant.material3Expressive,
    );
    expect(
      MinxM3eVariant.fromId('unknown'),
      MinxM3eVariant.minimalX,
    );
    expect(MinxM3eVariant.fromId(null), MinxM3eVariant.minimalX);

    final minimalDark = SkiftTheme.dark(
      uiStyle: AppUiStyle.minxM3e,
      minxM3eVariant: MinxM3eVariant.minimalX,
    ).extension<SkiftThemeTokens>()!;
    expect(minimalDark.isMinxM3e, isTrue);
    expect(minimalDark.isMaterial3Expressive, isFalse);

    final expressiveDark = SkiftTheme.dark(
      uiStyle: AppUiStyle.minxM3e,
      minxM3eVariant: MinxM3eVariant.material3Expressive,
    ).extension<SkiftThemeTokens>()!;
    expect(expressiveDark.isMinxM3e, isTrue);
    expect(expressiveDark.isMaterial3Expressive, isTrue);
    expect(expressiveDark.accent, const Color(0xFFBFA8EC));

    final expressiveLight = SkiftTheme.light(
      uiStyle: AppUiStyle.minxM3e,
      minxM3eVariant: MinxM3eVariant.material3Expressive,
    ).extension<SkiftThemeTokens>()!;
    expect(expressiveLight.isMaterial3Expressive, isTrue);
    expect(expressiveLight.accent, const Color(0xFF726296));

    expect(MinxM3eColorScheme.fromId('sage'), MinxM3eColorScheme.sage);
    expect(MinxM3eColorScheme.fromId('ocean'), MinxM3eColorScheme.ocean);
    expect(MinxM3eColorScheme.fromId('rose'), MinxM3eColorScheme.rose);
    expect(MinxM3eColorScheme.fromId('unknown'), MinxM3eColorScheme.iris);

    final sageDark = SkiftTheme.dark(
      uiStyle: AppUiStyle.minxM3e,
      minxM3eVariant: MinxM3eVariant.material3Expressive,
      minxM3eColorScheme: MinxM3eColorScheme.sage,
    ).extension<SkiftThemeTokens>()!;
    expect(sageDark.accent, Color(MinxM3eColorScheme.sage.darkAccent));
    expect(sageDark.canvas, Color(MinxM3eColorScheme.sage.darkCanvas));
  });

  testWidgets(
      'AppUiStyleSelector toggles uiStyle and reveals MinimalX vs Material 3 Expressive when MinX-M3E is active',
      (tester) async {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: SkiftTheme.dark(minimal: true),
          home: const Scaffold(body: AppUiStyleSelector()),
        ),
      ),
    );
    await tester.pump();

    expect(container.read(appSettingsProvider).uiStyle, AppUiStyle.classic);
    expect(
      find.byKey(const Key('minx_m3e_variant_selector')),
      findsNothing,
    );

    await tester.tap(find.byKey(const Key('ui_style_option_minx_m3e')));
    await tester.pumpAndSettle();

    expect(
      container.read(appSettingsProvider).uiStyle,
      AppUiStyle.minxM3e,
    );
    expect(
      container.read(appSettingsProvider).minxM3eVariant,
      MinxM3eVariant.minimalX,
    );
    expect(
      find.byKey(const Key('minx_m3e_variant_selector')),
      findsOneWidget,
    );
    expect(
      find.byKey(const Key('minx_minimal_x_expressive_icons_toggle')),
      findsOneWidget,
    );
    expect(
      container.read(appSettingsProvider).minxMinimalXExpressiveIcons,
      isFalse,
    );
    await tester.tap(
      find.byKey(const Key('minx_minimal_x_expressive_icons_toggle')),
    );
    await tester.pumpAndSettle();
    expect(
      container.read(appSettingsProvider).minxMinimalXExpressiveIcons,
      isTrue,
    );
    expect(
      find.byKey(const Key('minx_m3e_expressive_palette_selector')),
      findsNothing,
    );

    await tester.tap(
      find.byKey(const Key('minx_variant_option_material3_expressive')),
    );
    await tester.pumpAndSettle();
    expect(
      container.read(appSettingsProvider).minxM3eVariant,
      MinxM3eVariant.material3Expressive,
    );
    expect(
      find.byKey(const Key('minx_m3e_expressive_palette_selector')),
      findsOneWidget,
    );

    for (final scheme in MinxM3eColorScheme.values) {
      await tester.tap(find.byKey(Key('minx_expressive_scheme_${scheme.id}')));
      await tester.pumpAndSettle();
      expect(container.read(appSettingsProvider).minxM3eColorScheme, scheme);
    }

    await tester.tap(find.byKey(const Key('minx_variant_option_minimal_x')));
    await tester.pumpAndSettle();
    expect(
      container.read(appSettingsProvider).minxM3eVariant,
      MinxM3eVariant.minimalX,
    );
    expect(
      find.byKey(const Key('minx_m3e_expressive_palette_selector')),
      findsNothing,
    );

    await tester.tap(find.byKey(const Key('ui_style_option_classic')));
    await tester.pumpAndSettle();

    expect(container.read(appSettingsProvider).uiStyle, AppUiStyle.classic);
    expect(
      find.byKey(const Key('minx_m3e_variant_selector')),
      findsNothing,
    );
  });

  testWidgets('All 5 MinX-M3E section views render cleanly',
      (tester) async {
    final scrollCtrl = ScrollController();
    final searchCtrl = TextEditingController();
    addTearDown(scrollCtrl.dispose);
    addTearDown(searchCtrl.dispose);

    const feed = PulseFeedData(
      source: PreferredSoundSource.ytMusic,
      isFromLiveServer: false,
      personalized: false,
      tasteSummary: '',
      ytmShelves: [
        MusicShelf(
          title: 'Quick Picks',
          subtitle: 'Top tracks',
          tracks: [sampleTrack],
        ),
      ],
      soundCloudTrending: [],
      soundCloudShelves: [],
      serverVaultTracks: [],
      listenAgainTracks: [],
    );

    // 1. Home
    await tester.pumpWidget(
      wrap(
        MinxHomeView(
          offlineMode: false,
          preferredSource: PreferredSoundSource.ytMusic,
          feedAsync: const AsyncValue.data(feed),
          extraYtmShelves: const [],
          loadingMoreYtmShelves: false,
          liveRecentTracks: const [sampleTrack],
          loadedTracks: const [sampleTrack],
          favorites: const {'t1'},
          activeTrackId: 't1',
          isPlaying: false,
          scrollController: scrollCtrl,
          onRefresh: () async {},
          onPlayTrack: (_, __) {},
          onOpenTrackOptions: (_, __) {},
          onOpenLiked: () {},
          onOpenProfile: () {},
          onRetryOnline: () {},
        ),
      ),
    );
    await tester.pump();
    expect(find.byKey(const Key('minx_home_header')), findsOneWidget);
    expect(find.byKey(const Key('minx_home_skift_logo')), findsOneWidget);
    expect(find.text('Home'), findsNothing);
    expect(find.text('YOUTUBE MUSIC'), findsNothing);
    expect(find.text('YT MUSIC'), findsNothing);
    expect(find.text('Quick Access'), findsOneWidget);

    // 2. Library
    await tester.pumpWidget(
      wrap(
        MinxLibraryView(
          activeTab: LibraryTab.liked,
          likedSongs: const [sampleTrack],
          downloadedTracks: const [],
          deviceFiles: const [],
          savedYtm: const [],
          savedSoundCloud: const [],
          savedRadio: const [],
          playlists: [
            MinxLibraryPlaylistItem(
              id: 'pl1',
              title: 'Favorites',
              subtitle: '1 track',
              icon: Icons.favorite_rounded,
              accent: const Color(0xFFFF453A),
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
    );
    await tester.pump();
    expect(find.byKey(const Key('minx_library_header')), findsOneWidget);
    expect(find.text('Library'), findsOneWidget);

    // 3. Radio
    await tester.pumpWidget(
      wrap(
        MinxRadioView(
          offlineMode: false,
          stationsAsync: AsyncValue.data([sampleStation]),
          countries: RadioCountryEntry.curated,
          selectedCountry: 'JP',
          countryName: 'Japan',
          selectedCategory: 'top',
          searchController: searchCtrl,
          searchQuery: '',
          vault: RadioVaultState(saved: [sampleStation]),
          activeStation: sampleStation,
          activeStationKey: sampleStation.stableKey,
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
    );
    await tester.pump();
    expect(find.byKey(const Key('minx_radio_header')), findsOneWidget);
    expect(find.text('Radio'), findsOneWidget);

    // 4. Sound Lab
    await tester.pumpWidget(
      wrap(
        MinxSoundLabView(
          fx: AudioFxState(),
          modules: [
            MRSoundLabModuleItem(
              id: 'eq',
              title: 'Equalizer',
              subtitle: '10-band EQ',
              statusLabel: 'Flat',
              icon: Icons.equalizer_rounded,
              accent: const Color(0xFF30D158),
              isActive: true,
              onTap: () {},
            ),
          ],
          hPad: 18,
          physics: const BouncingScrollPhysics(),
          onToggleBypass: () {},
          onOpenEqualizer: () {},
          onOpenEqPresets: () {},
          onResetAll: () {},
          onCycleQuality: () {},
          onApplyPreset: (_) {},
        ),
        theme: SkiftTheme.light(minimal: true),
      ),
    );
    await tester.pump();
    expect(find.byKey(const Key('minx_sound_lab_header')), findsOneWidget);
    expect(find.text('Sound Lab'), findsOneWidget);

    // 5. Settings
    await tester.pumpWidget(
      wrap(
        MinxSettingsView(
          onOpenAuth: (_) {},
          onOpenAppearance: () {},
          onOpenAppSettings: () {},
          onOpenRegionFilter: () {},
          onOpenSleepTimer: () {},
          onOpenAbout: () {},
          onOpenEffectsConsole: () {},
          onOpenLiked: () {},
          onOpenCrate: () {},
          onOpenBuyMeACoffee: () {},
        ),
      ),
    );
    await tester.pump();
    expect(find.byKey(const Key('minx_settings_header')), findsOneWidget);
    expect(find.text('Settings'), findsOneWidget);
  });

  testWidgets(
      'Material 3 Expressive transforms buttons, pills, segmented controls, icons, and sliders',
      (tester) async {
    final expressiveTheme = SkiftTheme.light(
      uiStyle: AppUiStyle.minxM3e,
      minxM3eVariant: MinxM3eVariant.material3Expressive,
    );
    expect(expressiveTheme.sliderTheme.trackHeight, 7);
    expect(
      expressiveTheme.filledButtonTheme.style?.shape?.resolve(<WidgetState>{}),
      isA<StadiumBorder>(),
    );

    await tester.pumpWidget(
      wrap(
        Column(
          children: [
            MinxSectionHeader(
              title: 'Quick Picks',
              actionLabel: 'See all',
              onAction: () {},
            ),
            MinxGlassIconButton(
              icon: Icons.edit_rounded,
              active: true,
              onTap: () {},
            ),
            MinxGlassPill(
              label: 'Selected',
              selected: true,
              onTap: () {},
            ),
            MinxCapsuleTabs<int>(
              items: const [
                (value: 0, label: 'Going', icon: null),
                (value: 1, label: 'Maybe', icon: null),
              ],
              selected: 0,
              onSelected: (_) {},
            ),
            const MinxIconTile(icon: Icons.favorite_rounded),
          ],
        ),
        theme: expressiveTheme,
      ),
    );
    await tester.pump();

    // Expressive section header action adds forward arrow icon
    expect(find.byIcon(Icons.arrow_forward_rounded), findsOneWidget);
    // Expressive selected pill & segmented tab automatically render checkmarks
    expect(find.byIcon(Icons.check_rounded), findsNWidgets(2));
    // Expressive icon button uses rounded squircle shape rather than CircleBorder
    final iconButtonMaterial = tester.widget<Material>(
      find
          .descendant(
            of: find.byType(MinxGlassIconButton),
            matching: find.byType(Material),
          )
          .first,
    );
    expect(iconButtonMaterial.shape, isA<RoundedRectangleBorder>());
  });

  testWidgets(
      'MinxLibraryView opens standalone Downloads section, filters inline, navigates back, and honors reduceMotion',
      (tester) async {
    // Keep the streaming icons and the Downloads row in the same viewport.
    tester.view.physicalSize = const Size(412, 960);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    const dlTrack1 = MediaTrack(
      id: 'dl1',
      title: 'Midnight Echo',
      artist: 'Aether',
      provider: TrackProvider.ytmusic,
      localFilePath: '/music/midnight_echo.flac',
      isLosslessAvailable: true,
      accentSeed: 11,
    );
    const dlTrack2 = MediaTrack(
      id: 'dl2',
      title: 'Solar Drift',
      artist: 'Vega',
      provider: TrackProvider.ytmusic,
      localFilePath: '/music/solar_drift.m4a',
      accentSeed: 17,
    );

    final container = ProviderContainer();
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: SkiftTheme.dark(
            uiStyle: AppUiStyle.minxM3e,
            minxM3eVariant: MinxM3eVariant.material3Expressive,
          ),
          home: Scaffold(
            body: MinxLibraryView(
              activeTab: LibraryTab.liked,
              likedSongs: const [sampleTrack],
              downloadedTracks: const [dlTrack1, dlTrack2],
              deviceFiles: const [],
              savedYtm: const [],
              savedSoundCloud: const [],
              savedRadio: const [],
              playlists: const [],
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
    await tester.pumpAndSettle();

    // Root Library hub visible, standalone Downloads section not yet open
    expect(find.byKey(const Key('minx_library_header')), findsOneWidget);
    expect(find.byKey(const Key('minx_library_section_downloads')), findsNothing);

    // Tap Downloads row -> opens standalone Downloads section
    final downloads = find.byKey(const Key('minx_lib_cat_downloads'));
    LibraryGlyph glyphIn(Finder row) => tester.widget<LibraryIcon>(
      find.descendant(of: row, matching: find.byType(LibraryIcon)),
    ).glyph;
    expect(glyphIn(downloads), LibraryGlyph.downloads);
    expect(glyphIn(find.byKey(const Key('minx_lib_source_ytm'))), LibraryGlyph.ytmusic);
    expect(glyphIn(find.byKey(const Key('minx_lib_source_sc'))), LibraryGlyph.soundcloud);
    await tester.tap(downloads);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(glyphIn(find.byKey(const Key('library_moving_card'))), LibraryGlyph.downloads);
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('minx_library_section_downloads')), findsOneWidget);
    expect(find.byKey(const Key('minx_library_header')), findsNothing);
    expect(find.text('Midnight Echo'), findsOneWidget);
    expect(find.text('Solar Drift'), findsOneWidget);

    // Inline filter inside Downloads section
    await tester.enterText(
      find.byKey(const Key('minx_lib_section_search_input')),
      'Solar',
    );
    await tester.pumpAndSettle();
    expect(find.text('Midnight Echo'), findsNothing);
    expect(find.text('Solar Drift'), findsOneWidget);

    // Enable Reduce Motion and navigate back to Library hub cleanly
    await container.read(appSettingsProvider.notifier).setReduceMotion(true);
    await tester.pump();

    await tester.tap(find.byKey(const Key('minx_lib_section_back_btn')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('minx_library_header')), findsOneWidget);
    expect(find.byKey(const Key('minx_library_section_downloads')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'MinxTrackMenuSheet renders aligned quick buttons, grouped rows, and crisp light-mode Lossless badge',
      (tester) async {
    const losslessTrack = MediaTrack(
      id: 'loss1',
      title: 'Velvet Horizon',
      artist: 'Skift Studio',
      provider: TrackProvider.ytmusic,
      localFilePath: '/music/velvet_horizon.flac',
      isLosslessAvailable: true,
      accentSeed: 23,
    );

    await tester.pumpWidget(
      wrap(
        const MinxTrackMenuSheet(
          track: losslessTrack,
          queue: [losslessTrack],
        ),
        theme: SkiftTheme.light(
          uiStyle: AppUiStyle.minxM3e,
          minxM3eVariant: MinxM3eVariant.material3Expressive,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('minx_track_menu_sheet')), findsOneWidget);
    expect(find.byKey(const Key('minx_track_menu_play_btn')), findsOneWidget);
    expect(find.byKey(const Key('minx_track_menu_like_btn')), findsOneWidget);
    expect(find.byKey(const Key('minx_track_menu_up_next')), findsOneWidget);
    expect(find.byKey(const Key('track_option_share')), findsOneWidget);
    expect(find.text('Lossless'), findsOneWidget);

    final playRect =
        tester.getRect(find.byKey(const Key('minx_track_menu_play_btn')));
    final likeRect =
        tester.getRect(find.byKey(const Key('minx_track_menu_like_btn')));
    expect(playRect.height, closeTo(likeRect.height, 0.5));
    expect(playRect.top, closeTo(likeRect.top, 0.5));
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'MinxHomeView renders Instant Discovery Strip, clean rows, lazy shelves, rich Artists, and scheme-harmonious section pills',
      (tester) async {
    final scrollCtrl = ScrollController();
    addTearDown(scrollCtrl.dispose);

    const homeTracks = <MediaTrack>[
      MediaTrack(
        id: 'h1',
        title: 'Midnight Velvet',
        artist: 'Kiasmos',
        album: 'Afterglow',
        provider: TrackProvider.ytmusic,
        localFilePath: '/music/midnight_velvet.flac',
        isLosslessAvailable: true,
        accentSeed: 10,
      ),
      MediaTrack(
        id: 'h2',
        title: 'Solaris Drift',
        artist: 'Rival Consoles',
        provider: TrackProvider.ytmusic,
        accentSeed: 20,
      ),
      MediaTrack(
        id: 'h3',
        title: 'Tokyo Rain',
        artist: 'Nujabes',
        provider: TrackProvider.ytmusic,
        accentSeed: 30,
      ),
      MediaTrack(
        id: 'h4',
        title: 'Glass Horizon',
        artist: 'Four Tet',
        provider: TrackProvider.ytmusic,
        accentSeed: 40,
      ),
      MediaTrack(
        id: 'h5',
        title: 'Neon Reverie',
        artist: 'Bicep',
        provider: TrackProvider.ytmusic,
        accentSeed: 50,
      ),
      MediaTrack(
        id: 'h6',
        title: 'Velvet Skyline',
        artist: 'Fred again..',
        provider: TrackProvider.ytmusic,
        accentSeed: 60,
      ),
    ];

    const artistItem = YtmHomeCardItem(
      id: 'artist_1',
      title: 'Bonobo',
      subtitle: '2.4M monthly listeners',
      artworkUrl: '',
      kind: YtmHomeItemKind.artist,
      browseId: 'UC_BONOBO',
    );

    final feed = PulseFeedData(
      source: PreferredSoundSource.ytMusic,
      isFromLiveServer: true,
      ytmHomeChips: const [
        YtmHomeChip(label: 'Energize', params: 'p_energize'),
        YtmHomeChip(label: 'Focus', params: 'p_focus'),
      ],
      ytmShelves: [
        const MusicShelf(
          title: 'Quick picks',
          subtitle: 'Start radio from a song',
          tracks: homeTracks,
          layout: YtmShelfLayout.quickPicksColumns,
        ),
        MusicShelf(
          title: 'New releases',
          subtitle: 'Fresh picks',
          tracks: homeTracks.reversed.toList(),
        ),
        const MusicShelf(
          title: 'Artists you might like',
          subtitle: 'Curated roster',
          tracks: [],
          items: [artistItem],
        ),
      ],
      soundCloudTrending: const [],
      serverVaultTracks: const [],
    );

    MediaTrack? playedTrack;
    List<MediaTrack>? shuffledPool;
    YtmHomeCardItem? openedCollection;

    await tester.pumpWidget(
      wrap(
        MinxHomeView(
          offlineMode: false,
          preferredSource: PreferredSoundSource.ytMusic,
          feedAsync: AsyncValue.data(feed),
          extraYtmShelves: const [],
          loadingMoreYtmShelves: false,
          liveRecentTracks: [homeTracks[0]],
          loadedTracks: homeTracks,
          favorites: const {},
          activeTrackId: null,
          isPlaying: false,
          scrollController: scrollCtrl,
          onRefresh: () async {},
          onPlayTrack: (t, _) => playedTrack = t,
          onOpenTrackOptions: (_, __) {},
          onOpenLiked: () {},
          onOpenProfile: () {},
          onRetryOnline: () {},
          onShuffleTracks: (pool) => shuffledPool = pool,
          onOpenCollection: (item) => openedCollection = item,
        ),
        theme: SkiftTheme.light(
          uiStyle: AppUiStyle.minxM3e,
          minxM3eVariant: MinxM3eVariant.material3Expressive,
          minxM3eColorScheme: MinxM3eColorScheme.sage,
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Instant Discovery Strip replaces redundant Jump Back In hero
    expect(find.byKey(const Key('minx_home_action_deck')), findsOneWidget);
    expect(find.byKey(const Key('minx_home_shuffle_mix_btn')), findsOneWidget);
    expect(find.byKey(const Key('minx_home_surprise_btn')), findsOneWidget);
    expect(find.text('JUMP BACK IN'), findsNothing);
    expect(find.text('Your favorites'), findsOneWidget);

    // Zero scroll-lag traps (no ImageFiltered blur or ShaderMask saveLayer)
    expect(find.byType(ImageFiltered), findsNothing);
    expect(find.byType(ShaderMask), findsNothing);

    // Generic "Stream" clutter is suppressed while real "Lossless" badge stays
    expect(find.text('Stream'), findsNothing);
    expect(find.text('Lossless'), findsWidgets);

    // Tap Shuffle Mix & Surprise Me (Surprise Me prefers unplayed tracks)
    await tester.tap(find.byKey(const Key('minx_home_shuffle_mix_btn')));
    await tester.pump();
    expect(shuffledPool, isNotNull);
    expect(shuffledPool!.length, homeTracks.length);

    await tester.tap(find.byKey(const Key('minx_home_surprise_btn')));
    await tester.pump();
    expect(playedTrack, isNotNull);
    expect(playedTrack!.id, isNot('h1'));

    // Scroll down to lazily built Quick picks & verify Expressive Sage pill arrow
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -450));
    await tester.pumpAndSettle();
    final sageArrow = tester.widget<Icon>(
      find.byIcon(Icons.arrow_forward_rounded).first,
    );
    expect(sageArrow.color, Color(MinxM3eColorScheme.sage.lightAccent));

    // Scroll further to Artists shelf and verify collection tap callback
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -750));
    await tester.pumpAndSettle();
    expect(find.text('Artists you might like'), findsOneWidget);
    await tester.tap(find.text('Bonobo'));
    await tester.pump();
    expect(openedCollection?.id, 'artist_1');
    expect(tester.takeException(), isNull);
  });
}
