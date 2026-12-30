import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:skift_app/app.dart';
import 'package:skift_app/core/audio/skift_audio_controller.dart';
import 'package:skift_app/core/config/app_config.dart';
import 'package:skift_app/core/local/local_library_controller.dart';
import 'package:skift_app/core/local/private_cover_vault.dart';
import 'package:skift_app/core/models/audio_fx_state.dart';
import 'package:skift_app/core/models/home_feed.dart';
import 'package:skift_app/core/models/lyrics_document.dart';
import 'package:skift_app/core/models/media_track.dart';
import 'package:skift_app/core/models/radio_station.dart';
import 'package:skift_app/core/models/ytm_search_models.dart';
import 'package:skift_app/core/network/direct_radio_client.dart';
import 'package:skift_app/core/network/direct_soundcloud_client.dart';
import 'package:skift_app/core/network/direct_ytmusic_client.dart';
import 'package:skift_app/core/providers/skift_providers.dart';
import 'package:skift_app/core/theme/cover_color_extractor.dart';
import 'package:skift_app/core/theme/skift_theme.dart';
import 'package:skift_app/features/explore/explore_screen.dart';
import 'package:skift_app/features/explore/widgets/library_icon.dart';
import 'package:skift_app/features/player/now_playing_sheet.dart';
import 'package:skift_app/features/player/widgets/fx_console_sheet.dart';
import 'package:skift_app/features/player/widgets/lyrics_stage.dart';
import 'package:skift_app/shared/widgets/jigg_icon.dart';
import 'package:skift_app/shared/widgets/tyfs_widgets.dart';
import 'package:material_ui/material_ui.dart';

import 'fixtures/sample_loaded_feed.dart';

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  testWidgets(
    'PulseScreen shows shimmer skeleton while loading and clean offline view when offline',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1179, 2556);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final completer = Completer<PulseFeedData>();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            onboardingCompletedProvider.overrideWith(
              (ref) => OnboardingNotifier(initialValue: true),
            ),
            pulseFeedProvider.overrideWith((ref) => completer.future),
          ],
          child: const SkiftApp(),
        ),
      );
      await tester.pump(const Duration(milliseconds: 120));

      // Skeleton loader visible before music content arrives (no demo songs)
      expect(find.byKey(const Key('pulse_home_skeleton')), findsOneWidget);
      expect(find.text('Midnight Telemetry'), findsNothing);

      // Resolve as offline -> shows offline view with Local Library shortcut
      completer.complete(const PulseFeedData.offline());
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('skift_offline_view')), findsOneWidget);
      expect(find.text('You\'re offline'), findsOneWidget);
      expect(find.byKey(const Key('offline_open_local_button')), findsOneWidget);

      // Tap Local Library shortcut -> switches straight to Library -> Device section
      await tester.tap(find.byKey(const Key('offline_open_local_button')));
      await tester.pumpAndSettle();
      expect(find.text('Device Files'), findsOneWidget);
      expect(
        find.byKey(const Key('local_locate_folder_button')),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'MobileShell switches all 4 tabs (Home, Library, Radio, Lab), Device Library, and replays Intro',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1179, 2556);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            onboardingCompletedProvider.overrideWith(
              (ref) => OnboardingNotifier(initialValue: true),
            ),
            pulseFeedProvider.overrideWith((ref) async => sampleLoadedFeed()),
            radioStationsProvider.overrideWith(
              (ref) async => throw const SkiftOfflineException(),
            ),
          ],
          child: const SkiftApp(),
        ),
      );
      await tester.pumpAndSettle();

      // Home tab (Speed Dial)
      expect(find.byKey(const Key('home_speed_dial_grid')), findsOneWidget);

      // Library tab (index 1 — replaces Search in bottom nav)
      expect(find.text('Search'), findsNothing);
      await tester.tap(find.byKey(const Key('nav_tab_1')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('library_fullscreen_root')), findsOneWidget);
      expect(find.text('Library'), findsWidgets);
      expect(find.text('UNIFIED CATALOG'), findsNothing);
      expect(find.text('New releases'), findsNothing);
      expect(find.text('Charts'), findsNothing);
      expect(find.bySemanticsLabel('Jump to Live Radio'), findsNothing);
      expect(
        find.descendant(
          of: find.byKey(const Key('library_fullscreen_root')),
          matching: find.byType(TextField),
        ),
        findsNothing,
      );
      expect(find.byKey(const Key('library_tab_liked')), findsOneWidget);
      final librarySymbols = find.descendant(
        of: find.byType(LibraryIcon),
        matching: find.byType(SvgPicture),
      );
      expect(librarySymbols, findsWidgets);
      for (final svg in tester.widgetList<SvgPicture>(librarySymbols)) {
        expect(svg.colorFilter, const ColorFilter.mode(Colors.white, BlendMode.srcIn));
      }
      expect(
        tester.getSize(find.byKey(const Key('library_tab_liked'))).height,
        greaterThanOrEqualTo(48),
      );
      expect(find.byKey(const Key('library_tab_ytmusic')), findsOneWidget);
      expect(find.byKey(const Key('library_tab_soundcloud')), findsOneWidget);
      expect(find.byKey(const Key('library_tab_device')), findsOneWidget);
      expect(find.byKey(const Key('library_moods_heading')), findsOneWidget);
      expect(find.text('Moods & Genres'), findsOneWidget);

      // Library -> Device section holds full local library controls
      await tester.ensureVisible(find.byKey(const Key('library_tab_device')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('library_tab_device')));
      await tester.pumpAndSettle();
      expect(find.text('Device Files'), findsWidgets);
      expect(
        find.byKey(const Key('local_locate_folder_button')),
        findsOneWidget,
      );

      // Live Radio Tuner tab (index 2) -> shows offline card cleanly
      await tester.tap(find.byKey(const Key('nav_tab_2')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('radio_screen_title')), findsOneWidget);
      expect(
        tester.widget<Text>(find.byKey(const Key('radio_screen_title'))).data,
        'Radio',
      );
      expect(find.text('Live Radio offline'), findsOneWidget);

      // Sound Lab tab (index 3) -> clean title without microtext, no backend link or hooks, full Studio FX rack
      await tester.tap(find.byKey(const Key('nav_tab_3')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('nav_tab_4')), findsNothing);
      expect(find.text('Sound Lab'), findsOneWidget);
      expect(find.text('SOUND LAB & SETTINGS'), findsNothing);
      expect(find.text('Offline Preview / Demo Mode'), findsNothing);
      expect(find.text('SKIFT WEB BACKEND LINK'), findsNothing);
      expect(find.text('NEXT BACKEND / NATIVE HOOKS'), findsNothing);
      expect(find.byKey(const Key('lab_vst_knob_deck')), findsOneWidget);
      // Unrelated onboarding "Intro" button must not appear inside Sound Lab
      expect(find.byKey(const Key('deck_replay_intro_button')), findsNothing);
      expect(find.text('Intro'), findsNothing);
    },
  );

  testWidgets(
    'Home removes top music card, notification bell, and header theme toggle; renders 10 SVG effects and functional LB profile menu with Settings theme switcher',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1179, 2556);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final container = ProviderContainer(
        overrides: [
          onboardingCompletedProvider.overrideWith(
            (ref) => OnboardingNotifier(initialValue: true),
          ),
          pulseFeedProvider.overrideWith((ref) async => sampleLoadedFeed()),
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

      // Header has no notification bell or theme switcher
      expect(find.bySemanticsLabel('Live radio updates'), findsNothing);
      expect(find.bySemanticsLabel('Switch theme'), findsNothing);
      expect(find.byKey(const Key('home_profile_avatar_button')), findsOneWidget);

      // Quick Pick compact music card above Speed Dial and SKIFT LISTENER text/avatar are removed
      expect(find.text('Artist 0 · 3:00'), findsNothing);
      expect(find.text('SKIFT LISTENER ♡'), findsNothing);
      expect(find.text('LB'), findsNothing);
      expect(
        find.descendant(
          of: find.byKey(const Key('home_profile_avatar_button')),
          matching: find.byType(SvgPicture),
        ),
        findsOneWidget,
      );
      expect(find.byKey(const Key('home_speed_dial_grid')), findsOneWidget);

      // Sound Effects tab rail (tabs only — no SOUND EFFECTS label or Tune pill) pinned above RefreshIndicator
      expect(VibeMacro.values.length, 10);
      expect(
        VibeMacro.values.map((m) => m.label).toList(),
        const [
          'Normal',
          'Slowed + Reverb',
          'Slowed + Reverb V2',
          'Nightcore',
          'Nightcore V2',
          '8D Audio',
          '8D + Slowed Reverb',
          '8D Nightcore',
          'Underwater',
          'Party Bathroom',
        ],
      );
      // Home replaces sound effects rail with rectangular Suggested Genres tabs
      expect(find.byKey(const Key('home_effects_tab_menu')), findsNothing);
      expect(find.byKey(const Key('home_genres_tab_menu')), findsOneWidget);
      expect(find.byKey(const Key('home_genres_tab_rail')), findsOneWidget);
      expect(find.byKey(const Key('genre_tab_all')), findsOneWidget);
      expect(find.byKey(const Key('genre_tab_pop')), findsOneWidget);
      expect(find.byType(SvgPicture), findsWidgets);

      // RefreshIndicator begins cleanly below the pinned Suggested Genres tabs
      final genreRect = tester.getRect(
        find.byKey(const Key('home_genres_tab_menu')),
      );
      final refreshRect = tester.getRect(
        find.byKey(const Key('home_feed_refresh_indicator')),
      );
      expect(refreshRect.top, greaterThanOrEqualTo(genreRect.bottom));

      // Tap Pop genre tab -> updates homeSelectedGenreProvider, then clear back to All
      await tester.tap(find.byKey(const Key('genre_tab_pop')));
      await tester.pumpAndSettle();
      expect(container.read(homeSelectedGenreProvider), 'pop');
      await tester.tap(find.byKey(const Key('genre_tab_all')));
      await tester.pumpAndSettle();
      expect(container.read(homeSelectedGenreProvider), isNull);

      // Tap guest profile avatar -> opens full-screen Account & Menu
      await tester.tap(find.byKey(const Key('home_profile_avatar_button')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('profile_menu_sheet')), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const Key('profile_menu_sheet')),
          matching: find.byType(TyfsAvatarBadge),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.descendant(
            of: find.byKey(const Key('profile_menu_sheet')),
            matching: find.byType(TyfsAvatarBadge),
          ),
          matching: find.byType(SvgPicture),
        ),
        findsOneWidget,
      );
      expect(
        tester.getSize(find.byKey(const Key('profile_menu_sheet'))).height,
        852.0,
      );
      expect(find.byKey(const Key('profile_sign_in_button')), findsOneWidget);
      expect(find.byKey(const Key('profile_app_settings_item')), findsOneWidget);
      expect(find.byKey(const Key('profile_appearance_item')), findsOneWidget);

      // Tap Sign in -> opens real reference-styled Sign In / Sign Up screen
      await tester.tap(find.byKey(const Key('profile_sign_in_button')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(
        find.byKey(const Key('auth_screen')),
        findsOneWidget,
      );
      expect(find.byKey(const Key('auth_provider_google')), findsOneWidget);
      expect(find.byKey(const Key('auth_provider_facebook')), findsOneWidget);
      expect(find.byKey(const Key('auth_provider_spotify')), findsOneWidget);
      await tester.tap(find.byKey(const Key('auth_close_button')));
      await tester.pumpAndSettle();

      // Open App Settings -> switch theme to Gallery Paper Light inside Settings
      await tester.tap(find.byKey(const Key('profile_app_settings_item')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 380));
      expect(find.byKey(const Key('app_settings_sheet')), findsOneWidget);
      expect(find.byKey(const Key('settings_theme_switcher')), findsOneWidget);

      await tester.tap(find.byKey(const Key('theme_option_light')));
      await tester.pump(const Duration(milliseconds: 240));
      expect(container.read(themeModeProvider), ThemeMode.light);
    },
  );

  testWidgets(
    'Full-screen NowPlayingSheet has compact heart-only like, shuffle/repeat controls, and smooth glass Lyrics/FX/Queue/Sleep modals',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1179, 2556);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final tracks = sampleLoadedFeed().ytmShelves.first.tracks.take(3).toList();
      final fakeAudio = _FakeAudioController(
        PlaybackState(
          currentTrack: tracks.first,
          queue: tracks,
          queueIndex: 0,
          isPlaying: true,
          position: const Duration(seconds: 32),
          duration: const Duration(seconds: 180),
          activeStreamSource: 'DIRECT YTM',
        ),
      );

      const syncedDoc = LyricsDocument(
        found: true,
        source: 'lrclib',
        syncedLines: [
          LyricLine(timestamp: Duration(seconds: 10), text: 'First velvet verse'),
          LyricLine(timestamp: Duration(seconds: 30), text: 'Active glowing chorus line'),
          LyricLine(timestamp: Duration(seconds: 55), text: 'Next rising melody'),
        ],
        plainLyrics: '',
      );

      final container = ProviderContainer(
        overrides: [
          audioControllerProvider.overrideWith((ref) => fakeAudio),
          activeTrackLyricsProvider(tracks.first)
              .overrideWith((ref) async => syncedDoc),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: SkiftTheme.light(),
            darkTheme: SkiftTheme.dark(),
            themeMode: ThemeMode.dark,
            home: const NowPlayingSheet(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await fakeAudio.seek(const Duration(seconds: 32));
      await tester.pumpAndSettle();

      // 1. True edge-to-edge full-screen dimensions + adaptive backdrop + controls lifted well above bottom LYRICS handle
      expect(
        find.byKey(const Key('now_playing_adaptive_backdrop')),
        findsOneWidget,
      );
      final rootSize = tester.getSize(
        find.byKey(const Key('now_playing_fullscreen_root')),
      );
      expect(rootSize, const Size(393, 852));
      final playRect = tester.getRect(
        find.byKey(const Key('now_playing_play_pause')),
      );
      final lyricsHandleRect = tester.getRect(
        find.byKey(const Key('now_playing_lyrics_handle')),
      );
      expect(lyricsHandleRect.top - playRect.bottom, greaterThanOrEqualTo(60));

      // 2. Icon-only top buttons (Artwork, Sound FX, More) + compact heart-only like + negative remaining time
      expect(find.byKey(const Key('now_playing_artwork_pill')), findsOneWidget);
      expect(find.text('Artwork'), findsNothing);
      expect(find.byKey(const Key('now_playing_vibe_pill')), findsOneWidget);
      expect(find.text('Original'), findsNothing);
      expect(find.byKey(const Key('now_playing_more_button')), findsOneWidget);
      expect(find.byKey(const Key('now_playing_lyrics_handle')), findsOneWidget);
      expect(find.text('LYRICS'), findsOneWidget);
      expect(find.text('0:32'), findsOneWidget);
      expect(find.text('-2:28'), findsOneWidget);
      expect(find.byKey(const Key('now_playing_heart_button')), findsOneWidget);
      expect(find.text('Like'), findsNothing);
      expect(find.text('Liked'), findsNothing);

      await tester.tap(find.byKey(const Key('now_playing_heart_button')));
      await tester.pumpAndSettle();
      expect(container.read(favoriteTrackIdsProvider), contains(tracks.first.id));

      // 3. Redesigned transport deck: Shuffle + Repeat cycle + Play/Pause
      await tester.tap(find.byKey(const Key('now_playing_shuffle_button')));
      await tester.pumpAndSettle();
      expect(container.read(audioControllerProvider).isShuffled, isTrue);

      await tester.tap(find.byKey(const Key('now_playing_repeat_button')));
      await tester.pumpAndSettle();
      expect(
        container.read(audioControllerProvider).repeatMode,
        PlaybackRepeatMode.all,
      );

      await tester.tap(find.byKey(const Key('now_playing_repeat_button')));
      await tester.pumpAndSettle();
      expect(
        container.read(audioControllerProvider).repeatMode,
        PlaybackRepeatMode.one,
      );

      final wasPlaying = container.read(audioControllerProvider).isPlaying;
      await tester.tap(find.byKey(const Key('now_playing_play_pause')));
      await tester.pumpAndSettle();
      expect(container.read(audioControllerProvider).isPlaying, !wasPlaying);

      // 4. Luxury Lyrics Modal opens, renders synced lines, and seeks on tap
      await tester.tap(find.byKey(const Key('now_playing_lyrics_button')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('now_playing_lyrics_modal')), findsOneWidget);
      expect(find.text('Active glowing chorus line'), findsOneWidget);

      await tester.tap(find.text('Next rising melody'));
      await tester.pumpAndSettle();
      expect(fakeAudio.lastSeekTarget, const Duration(seconds: 55));

      await tester.tap(find.byKey(const Key('now_playing_modal_close_button')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('now_playing_lyrics_modal')), findsNothing);

      // 5. Sound Studio FX Modal opens & closes cleanly
      await tester.tap(find.byKey(const Key('now_playing_fx_button')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('now_playing_fx_modal')), findsOneWidget);
      await tester.tap(find.byKey(const Key('now_playing_modal_close_button')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('now_playing_fx_modal')), findsNothing);

      // 6. Up Next Queue Modal opens & closes cleanly
      await tester.tap(find.byKey(const Key('now_playing_queue_button')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('now_playing_queue_modal')), findsOneWidget);
      await tester.tap(find.byKey(const Key('now_playing_modal_close_button')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('now_playing_queue_modal')), findsNothing);

      // 6b. Related feature is removed from Classic player (FX follows Queue directly)
      expect(find.byKey(const Key('now_playing_related_button')), findsNothing);
      expect(find.byKey(const Key('now_playing_related_modal')), findsNothing);
      final queueRect = tester.getRect(
        find.byKey(const Key('now_playing_queue_button')),
      );
      final fxRect = tester.getRect(
        find.byKey(const Key('now_playing_fx_button')),
      );
      expect(fxRect.left, greaterThan(queueRect.right));

      // 7. Sleep Timer Modal opens & activates timer cleanly
      await tester.tap(find.byKey(const Key('now_playing_sleep_button')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('now_playing_sleep_modal')), findsOneWidget);
      await tester.tap(find.text('15m'));
      await tester.pumpAndSettle();
      expect(container.read(sleepTimerProvider).isActive, isTrue);
      container.read(sleepTimerProvider.notifier).cancel();

      // 8. Compact phone viewport (360x640) renders full-screen with zero overflow
      tester.view.physicalSize = const Size(1080, 1920);
      tester.view.devicePixelRatio = 3.0;
      await tester.pumpAndSettle();
      expect(
        tester.getSize(find.byKey(const Key('now_playing_fullscreen_root'))),
        const Size(360, 640),
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Long music titles auto-scroll smoothly via MarqueeText inside NowPlayingSheet',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1179, 2556);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      const longTrack = MediaTrack(
        id: 'ytm_long_title',
        videoId: 'longvid1234',
        title:
            'Dancing With Your Ghost (Extended Midnight Acoustic Studio Session Deluxe Edition)',
        artist: 'Sasha Alex Sloan feat. Special Orchestral Ensemble',
        provider: TrackProvider.ytmusic,
        durationSec: 215,
      );

      final fakeAudio = _FakeAudioController(
        const PlaybackState(
          currentTrack: longTrack,
          queue: [longTrack],
          queueIndex: 0,
          isPlaying: true,
          duration: Duration(seconds: 215),
        ),
      );

      final container = ProviderContainer(
        overrides: [
          audioControllerProvider.overrideWith((ref) => fakeAudio),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: SkiftTheme.light(),
            darkTheme: SkiftTheme.dark(),
            themeMode: ThemeMode.dark,
            home: const NowPlayingSheet(),
          ),
        ),
      );
      await tester.pump();

      final titleScrollFinder = find.descendant(
        of: find.byKey(const Key('now_playing_track_title')),
        matching: find.byType(SingleChildScrollView),
      );
      expect(titleScrollFinder, findsOneWidget);

      final scrollView = tester.widget<SingleChildScrollView>(titleScrollFinder);
      expect(scrollView.controller!.offset, 0.0);

      // Advance past startPause (1800ms) + part of forward scroll animation
      await tester.pump(const Duration(milliseconds: 2400));
      await tester.pump(const Duration(milliseconds: 500));
      expect(scrollView.controller!.offset, greaterThan(0.0));
    },
  );

  test(
    'CoverAtmosphere.fromRgbaBytes extracts calibrated cover hue and preserves dark readability',
    () {
      // Simulate a purple twilight album cover (e.g. R=122, G=88, B=176)
      final purplePixels = Uint8List(16 * 4);
      for (var i = 0; i < 16; i++) {
        purplePixels[i * 4] = 122;
        purplePixels[i * 4 + 1] = 88;
        purplePixels[i * 4 + 2] = 176;
        purplePixels[i * 4 + 3] = 255;
      }
      final purpleAtmo = CoverAtmosphere.fromRgbaBytes(purplePixels);
      final purpleHsl = HSLColor.fromColor(purpleAtmo.darkTop);
      expect(purpleAtmo.isDefault, isFalse);
      expect(purpleHsl.hue, inInclusiveRange(240.0, 290.0));
      expect(purpleHsl.lightness, lessThanOrEqualTo(0.25));

      // Simulate a deep crimson cover (R=200, G=36, B=48)
      final crimsonPixels = Uint8List(16 * 4);
      for (var i = 0; i < 16; i++) {
        crimsonPixels[i * 4] = 200;
        crimsonPixels[i * 4 + 1] = 36;
        crimsonPixels[i * 4 + 2] = 48;
        crimsonPixels[i * 4 + 3] = 255;
      }
      final crimsonAtmo = CoverAtmosphere.fromRgbaBytes(crimsonPixels);
      final crimsonHsl = HSLColor.fromColor(crimsonAtmo.darkTop);
      expect(crimsonAtmo.isDefault, isFalse);
      expect(crimsonHsl.hue > 330.0 || crimsonHsl.hue < 25.0, isTrue);

      // Empty bytes cleanly fall back to default warm obsidian
      final emptyAtmo = CoverAtmosphere.fromRgbaBytes(Uint8List(0));
      expect(emptyAtmo.isDefault, isTrue);
    },
  );

  testWidgets(
    'Playing local track never shows looping spinner and cover download uses animated SVG',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1179, 2556);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      const localTrack = MediaTrack(
        id: 'local_1',
        title: 'Offline FLAC Master',
        artist: 'Local Artist',
        provider: TrackProvider.local,
        localFilePath: 'C:/Music/offline.flac',
        durationSec: 204,
        isLosslessAvailable: true,
      );

      final fakeAudio = _FakeAudioController(
        const PlaybackState(
          currentTrack: localTrack,
          queue: [localTrack],
          queueIndex: 0,
          isPlaying: true,
          isBuffering: true,
          duration: Duration(seconds: 204),
        ),
      );

      final fakeLib = _FakeLocalLibraryController(
        const LocalLibraryState(
          folderPaths: ['C:/Music'],
          tracks: [localTrack],
          isSyncingCovers: true,
          coversResolved: 1,
          coversTotal: 4,
          initialized: true,
        ),
      );

      final container = ProviderContainer(
        overrides: [
          audioControllerProvider.overrideWith((ref) => fakeAudio),
          localLibraryProvider.overrideWith((ref) => fakeLib),
        ],
      );
      addTearDown(container.dispose);

      // 1. NowPlayingSheet shows Pause (no CircularProgressIndicator) while local track is playing
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: SkiftTheme.light(),
            darkTheme: SkiftTheme.dark(),
            themeMode: ThemeMode.dark,
            home: const NowPlayingSheet(),
          ),
        ),
      );
      await tester.pump();
      // Force playing + buffering state after just_audio initial stream tick
      fakeAudio.setRawState(
        fakeAudio.state.copyWith(isPlaying: true, isBuffering: true),
      );
      await tester.pump();
      expect(
        find.descendant(
          of: find.byKey(const Key('now_playing_play_pause')),
          matching: find.byType(CircularProgressIndicator),
        ),
        findsNothing,
      );

      // 2. Library -> Device section cover sync bar renders animated SVG instead of static bullet dot
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: SkiftTheme.light(),
            darkTheme: SkiftTheme.dark(),
            themeMode: ThemeMode.dark,
            home: const Scaffold(body: ExploreScreen()),
          ),
        ),
      );
      // The library listens for tab changes after the hub has mounted.
      container.read(libraryTabProvider.notifier).state = LibraryTab.device;
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.byKey(const Key('local_cover_sync_svg')), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const Key('local_cover_sync_svg')),
          matching: find.byType(RotationTransition),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('local_cover_sync_svg')),
          matching: find.byType(SvgPicture),
        ),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'Speed Dial places the random music player tile on the 3rd (last) slide',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1179, 2556);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final tracks25 = List.generate(
        25,
        (i) => MediaTrack(
          id: 'ytm_sd_$i',
          videoId: 'sdvid0000$i',
          title: 'Dial Track $i',
          artist: 'Artist $i',
          provider: TrackProvider.ytmusic,
          durationSec: 185,
          accentSeed: i + 1,
        ),
      );
      final feed = PulseFeedData(
        ytmShelves: [
          MusicShelf(
            title: 'Quick picks',
            subtitle: 'YOUTUBE MUSIC',
            tracks: tracks25,
          ),
        ],
        soundCloudTrending: const [],
        serverVaultTracks: const [],
        isFromLiveServer: true,
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            onboardingCompletedProvider.overrideWith(
              (ref) => OnboardingNotifier(initialValue: true),
            ),
            pulseFeedProvider.overrideWith((ref) async => feed),
          ],
          child: const SkiftApp(),
        ),
      );
      await tester.pumpAndSettle();

      // Slide 1 (page 0): Liked music is present, random mix tile is NOT here
      expect(find.text('Liked music'), findsOneWidget);
      expect(find.byKey(const Key('speed_dial_mix_tile')), findsNothing);

      // Swipe to Slide 2 (page 1): still NOT here
      final pager = find.byType(PageView);
      await tester.drag(pager, const Offset(-320, 0));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('speed_dial_mix_tile')), findsNothing);

      // Swipe to Slide 3 (page 2, last slide): random music player tile IS here
      await tester.drag(pager, const Offset(-320, 0));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('speed_dial_mix_tile')), findsOneWidget);
    },
  );

  testWidgets(
    'LyricsStage supports word-sync, Plain/Synced toggle, Romanization, Offset dock, Alternate cuts, and tap-to-seek',
    (WidgetTester tester) async {
      const sampleTrack = MediaTrack(
        id: 'ytm_lyric_test',
        videoId: 'dQw4w9WgXcQ',
        title: '사랑해',
        artist: 'Test Artist',
        provider: TrackProvider.ytmusic,
        durationSec: 180,
      );

      const sampleDoc = LyricsDocument(
        found: true,
        source: 'lyricsplus',
        syncedLines: [
          LyricLine(
            timestamp: Duration(seconds: 5),
            text: '사랑해 너를',
            words: [
              LyricWord(
                start: Duration(seconds: 5),
                end: Duration(seconds: 6),
                text: '사랑해 ',
              ),
              LyricWord(
                start: Duration(seconds: 6),
                end: Duration(seconds: 7),
                text: '너를',
              ),
            ],
          ),
          LyricLine(
            timestamp: Duration(seconds: 12),
            text: 'Always stay with me',
          ),
        ],
        plainLyrics: '사랑해 너를\nAlways stay with me',
        attribution: 'Source: Musixmatch',
        alternates: [
          LyricsAlternate(
            provider: 'lrclib',
            durationSec: 180,
            syncedLines: [
              LyricLine(
                timestamp: Duration(seconds: 6),
                text: 'Alternate cut line',
              ),
            ],
          ),
        ],
      );

      Duration? lastSeek;

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            activeTrackLyricsProvider(sampleTrack)
                .overrideWith((ref) async => sampleDoc),
          ],
          child: MaterialApp(
            theme: SkiftTheme.dark(),
            home: Scaffold(
              body: Padding(
                padding: const EdgeInsets.all(16),
                child: LyricsStage(
                  track: sampleTrack,
                  position: const Duration(seconds: 5, milliseconds: 500),
                  onSeek: (d) => lastSeek = d,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('lyrics_stage_loaded')), findsOneWidget);
      expect(find.text('WORD-SYNC'), findsOneWidget);
      expect(find.textContaining('BETTERLYRICS'), findsNothing);
      expect(find.textContaining('LYRICSPLUS'), findsNothing);
      expect(find.textContaining('LRCLIB'), findsNothing);
      expect(find.byKey(const Key('lyrics_romanize_toggle')), findsOneWidget);
      expect(find.byKey(const Key('lyrics_alt_switcher')), findsOneWidget);

      // Enable offline Hangul romanization
      await tester.tap(find.byKey(const Key('lyrics_romanize_toggle')));
      await tester.pumpAndSettle();
      expect(find.text('saranghae neoreul'), findsOneWidget);

      // Open Sync Offset dock, nudge +0.5s, and tap line -> seeks to 12.5s
      await tester.tap(find.byKey(const Key('lyrics_offset_toggle')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('lyrics_offset_dock')), findsOneWidget);
      await tester.tap(find.text('+0.5s'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Always stay with me'));
      await tester.pumpAndSettle();
      expect(lastSeek, const Duration(seconds: 12, milliseconds: 500));

      // Switch to Alternate cut (source label stays hidden)
      await tester.tap(find.byKey(const Key('lyrics_alt_switcher')));
      await tester.pumpAndSettle();
      expect(find.text('Alternate cut line'), findsOneWidget);
      expect(find.text('SYNCED'), findsOneWidget);
      expect(find.textContaining('LRCLIB'), findsNothing);

      // Toggle to Plain text mode (provider attribution footer stays hidden)
      await tester.tap(find.byKey(const Key('lyrics_mode_toggle')));
      await tester.pumpAndSettle();
      expect(find.text('Always stay with me'), findsOneWidget);
      expect(find.text('PLAIN LYRICS'), findsOneWidget);
      expect(find.textContaining('Musixmatch'), findsNothing);
    },
  );

  testWidgets(
    'LyricsStage tracks high-frequency positionListenable smoothly without parent rebuilds',
    (WidgetTester tester) async {
      const sampleTrack = MediaTrack(
        id: 'ytm_smooth_scroll_test',
        videoId: 'dQw4w9WgXcQ',
        title: 'Smooth Lines',
        artist: 'Test Artist',
        provider: TrackProvider.ytmusic,
        durationSec: 200,
      );

      final lines = List<LyricLine>.generate(
        30,
        (i) => LyricLine(
          timestamp: Duration(seconds: (i + 1) * 4),
          text: 'Lyric verse line number ${i + 1}',
        ),
      );
      final sampleDoc = LyricsDocument(
        found: true,
        source: 'lrclib',
        syncedLines: lines,
        plainLyrics: lines.map((l) => l.text).join('\n'),
      );

      final posNotifier = ValueNotifier<Duration>(const Duration(seconds: 4));
      addTearDown(posNotifier.dispose);
      var parentBuilds = 0;

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            activeTrackLyricsProvider(sampleTrack)
                .overrideWith((ref) async => sampleDoc),
          ],
          child: MaterialApp(
            theme: SkiftTheme.dark(),
            home: Scaffold(
              body: Builder(
                builder: (context) {
                  parentBuilds++;
                  return Padding(
                    padding: const EdgeInsets.all(16),
                    child: LyricsStage(
                      track: sampleTrack,
                      position: posNotifier.value,
                      positionListenable: posNotifier,
                      onSeek: (_) {},
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final buildsAfterLoad = parentBuilds;

      // Simulate 40 rapid position ticks across multiple lyric lines
      for (var ms = 4200; ms <= 40000; ms += 900) {
        posNotifier.value = Duration(milliseconds: ms);
        await tester.pump(const Duration(milliseconds: 16));
      }
      await tester.pumpAndSettle();

      // Parent never rebuilt once during 40 position ticks
      expect(parentBuilds, buildsAfterLoad);
      expect(find.text('Lyric verse line number 10'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Home search button launches standalone YT Music Search with instant typing results and categorized full search (Songs default, Artists, Albums)',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1179, 2556);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final fakeYtm = _FakeYtMusicSearchClient();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            onboardingCompletedProvider.overrideWith(
              (ref) => OnboardingNotifier(initialValue: true),
            ),
            pulseFeedProvider.overrideWith((ref) async => sampleLoadedFeed()),
            directYtMusicClientProvider.overrideWithValue(fakeYtm),
          ],
          child: const SkiftApp(),
        ),
      );
      await tester.pumpAndSettle();

      // 1. Tap Home search button -> opens standalone search screen
      expect(find.byKey(const Key('home_search_button')), findsOneWidget);
      await tester.tap(find.byKey(const Key('home_search_button')));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('ytm_standalone_search_screen')),
        findsOneWidget,
      );

      await tester.ensureVisible(find.byKey(const Key('search_source_youtube')));
      await tester.tap(find.byKey(const Key('search_source_youtube')));
      await tester.pumpAndSettle();

      // 2. Typing shows instant suggestions: famous keywords + closest artist + closest song
      await tester.enterText(
        find.byKey(const Key('ytm_search_input')),
        'weeknd',
      );
      await tester.pump(const Duration(milliseconds: 260));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('ytm_instant_suggestions_list')),
        findsOneWidget,
      );
      expect(find.textContaining('blinding lights'), findsWidgets);
      expect(find.text('The Weeknd'), findsWidgets);
      expect(find.text('Blinding Lights'), findsWidgets);

      // 3. Hitting Enter triggers full categorized search with Songs as default
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('ytm_search_category_bar')), findsOneWidget);
      expect(find.byKey(const Key('ytm_cat_songs')), findsOneWidget);
      expect(find.byKey(const Key('ytm_cat_artists')), findsOneWidget);
      expect(find.byKey(const Key('ytm_cat_albums')), findsOneWidget);
      expect(find.byKey(const Key('ytm_results_songs')), findsOneWidget);
      expect(find.text('Save Your Tears'), findsOneWidget);

      // 4. Switch to Artists category
      await tester.tap(find.byKey(const Key('ytm_cat_artists')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('ytm_results_artists')), findsOneWidget);
      expect(find.text('Artist · 115M monthly audience'), findsOneWidget);

      // 5. Switch to Albums category
      await tester.tap(find.byKey(const Key('ytm_cat_albums')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('ytm_results_albums')), findsOneWidget);
      expect(find.text('After Hours'), findsOneWidget);
    },
  );

  testWidgets(
    'Playing a new track inserts it into Speed Dial live without reloading Home or showing skeleton',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1179, 2556);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      var feedFetchCount = 0;

      final container = ProviderContainer(
        overrides: [
          onboardingCompletedProvider.overrideWith(
            (ref) => OnboardingNotifier(initialValue: true),
          ),
          pulseFeedProvider.overrideWith((ref) async {
            feedFetchCount++;
            return sampleLoadedFeed();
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

      expect(feedFetchCount, 1);
      expect(find.byKey(const Key('pulse_home_skeleton')), findsNothing);
      expect(find.byKey(const Key('home_speed_dial_grid')), findsOneWidget);

      // Simulate onTrackStarted recording a newly played track
      const newlyPlayed = MediaTrack(
        id: 'ytm_brand_new_hit',
        videoId: 'NEWVID00001',
        title: 'Starboy Live Cut',
        artist: 'The Weeknd',
        provider: TrackProvider.ytmusic,
        durationSec: 230,
      );
      unawaited(
        container.read(listeningTasteProvider.notifier).recordPlay(newlyPlayed),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      // Home feed must NOT reload or flash skeleton — and the new track is
      // immediately visible in Speed Dial & Listen again.
      expect(feedFetchCount, 1);
      expect(find.byKey(const Key('pulse_home_skeleton')), findsNothing);
      expect(find.text('Starboy Live Cut'), findsWidgets);
    },
  );

  testWidgets(
    'Account & Menu is full-screen with JiggIcons that animate and play click sounds respecting Sounds and Reduce Motions toggles',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1179, 2556);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      var soundPlayCount = 0;
      JiggFeedback.onSoundPlayedForTest = () => soundPlayCount++;
      addTearDown(() => JiggFeedback.onSoundPlayedForTest = null);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            onboardingCompletedProvider.overrideWith(
              (ref) => OnboardingNotifier(initialValue: true),
            ),
            pulseFeedProvider.overrideWith((ref) async => sampleLoadedFeed()),
          ],
          child: const SkiftApp(),
        ),
      );
      await tester.pumpAndSettle();

      // Open Account & Menu from top-right LB avatar
      await tester.tap(find.byKey(const Key('home_profile_avatar_button')));
      await tester.pumpAndSettle();

      final menuFinder = find.byKey(const Key('profile_menu_sheet'));
      expect(menuFinder, findsOneWidget);

      // 1. Account & Menu fills the entire logical viewport (393x852)
      final menuSize = tester.getSize(menuFinder);
      expect(menuSize.width, closeTo(393.0, 0.5));
      expect(menuSize.height, closeTo(852.0, 0.5));

      // 2. Custom JiggIcon SVGs are rendered across the menu
      expect(
        find.descendant(of: menuFinder, matching: find.byType(JiggIcon)),
        findsAtLeastNWidgets(7),
      );

      // 3. Sounds default OFF -> tapping tile emits zero sounds while still animating JiggIcon
      final qualityTile = find.byKey(const Key('profile_stat_quality_tile'));
      final qualityIcon = find.descendant(
        of: qualityTile,
        matching: find.byType(JiggIcon),
      );
      expect(qualityIcon, findsOneWidget);

      soundPlayCount = 0;
      await tester.tap(qualityTile);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 120));
      expect(soundPlayCount, 0);
      expect(
        find.descendant(of: qualityIcon, matching: find.byType(Transform)),
        findsAtLeastNWidgets(1),
      );
      await tester.pumpAndSettle();

      // 4. Turn Sounds ON -> tapping tile emits sound, then turn Sounds back OFF
      final menuList = find.descendant(
        of: menuFinder,
        matching: find.byType(ListView),
      );
      final soundsToggle = find.byKey(const Key('setting_sounds_toggle'));
      await tester.dragUntilVisible(
        soundsToggle,
        menuList,
        const Offset(0, -150),
      );
      await tester.pumpAndSettle();
      expect(find.text('Icon click sounds muted'), findsNothing);
      await tester.tap(soundsToggle);
      await tester.pumpAndSettle();

      await tester.dragUntilVisible(
        qualityTile,
        menuList,
        const Offset(0, 200),
      );
      await tester.pumpAndSettle();
      soundPlayCount = 0;
      await tester.tap(qualityTile);
      await tester.pumpAndSettle();
      expect(soundPlayCount, 1);

      await tester.dragUntilVisible(
        soundsToggle,
        menuList,
        const Offset(0, -150),
      );
      await tester.pumpAndSettle();
      await tester.tap(soundsToggle);
      await tester.pumpAndSettle();
      expect(find.text('Icon click sounds muted'), findsNothing);

      // 5. Turn Reduce Motions ON -> tapping tile triggers no JiggIcon transform animation
      final reduceMotionToggle =
          find.byKey(const Key('setting_reduce_motion_toggle'));
      await tester.dragUntilVisible(
        reduceMotionToggle,
        menuList,
        const Offset(0, -150),
      );
      await tester.pumpAndSettle();
      await tester.tap(reduceMotionToggle);
      await tester.pumpAndSettle();
      expect(find.text('Icon click animations turned off'), findsNothing);

      await tester.dragUntilVisible(
        qualityTile,
        menuList,
        const Offset(0, 200),
      );
      await tester.pumpAndSettle();
      await tester.tap(qualityTile);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 120));
      expect(
        find.descendant(of: qualityIcon, matching: find.byType(Transform)),
        findsNothing,
      );
      await tester.pumpAndSettle();

      // 6. Sub-pages (App Settings) also open full-screen
      final appSettingsRow = find.byKey(const Key('profile_app_settings_item'));
      await tester.dragUntilVisible(
        appSettingsRow,
        menuList,
        const Offset(0, -120),
      );
      await tester.pumpAndSettle();
      await tester.tap(appSettingsRow);
      await tester.pumpAndSettle();
      final appSettingsSize =
          tester.getSize(find.byKey(const Key('app_settings_sheet')));
      expect(appSettingsSize.width, closeTo(393.0, 0.5));
      expect(appSettingsSize.height, closeTo(852.0, 0.5));
    },
  );

  testWidgets(
    'Header search icon has no background, Radio nav uses custom SVG, and Sound Lab exposes all Studio FX modules with bypass and reset',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1179, 2556);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final container = ProviderContainer(
        overrides: [
          onboardingCompletedProvider.overrideWith(
            (ref) => OnboardingNotifier(initialValue: true),
          ),
          pulseFeedProvider.overrideWith((ref) async => sampleLoadedFeed()),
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

      // 1. Header search icon has no DecoratedBox/Container background
      final searchBtn = find.byKey(const Key('home_search_button'));
      expect(searchBtn, findsOneWidget);
      expect(
        find.descendant(of: searchBtn, matching: find.byType(DecoratedBox)),
        findsNothing,
      );

      // 2. Radio bottom-nav tab renders custom SVG radio icon
      final radioTab = find.byKey(const Key('nav_tab_2'));
      expect(
        find.descendant(of: radioTab, matching: find.byType(SvgPicture)),
        findsOneWidget,
      );

      // 3. Open Sound Lab -> verify clean title, removed backend sections, and full Studio FX rack
      await tester.tap(find.byKey(const Key('nav_tab_3')));
      await tester.pumpAndSettle();

      expect(find.text('Sound Lab'), findsOneWidget);
      expect(find.text('SOUND LAB & SETTINGS'), findsNothing);
      expect(find.text('SKIFT WEB BACKEND LINK'), findsNothing);
      expect(find.text('NEXT BACKEND / NATIVE HOOKS'), findsNothing);
      expect(find.byKey(const Key('lab_vst_knob_deck')), findsOneWidget);
      expect(find.byKey(const Key('sound_lab_tool_eq')), findsOneWidget);
      expect(find.byKey(const Key('sound_lab_tool_tempo')), findsOneWidget);

      // 4. Open Tempo & Tape dedicated main section -> verify isolated section & back button
      await tester.tap(find.byKey(const Key('sound_lab_tool_tempo')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('fx_module_tempo')), findsOneWidget);
      await tester.tap(find.byKey(const Key('sound_lab_section_back_button')));
      await tester.pumpAndSettle();

      // 5. Open Convolution Reverb dedicated main section
      final reverbEntry = find.byKey(const Key('sound_lab_tool_reverb'));
      await tester.dragUntilVisible(
        reverbEntry,
        find.byKey(const Key('sound_lab_root')),
        const Offset(0, -220),
      );
      await tester.pumpAndSettle();
      await tester.tap(reverbEntry);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('fx_module_reverb')), findsOneWidget);
      await tester.tap(find.byKey(const Key('sound_lab_section_back_button')));
      await tester.pumpAndSettle();

      // 6. Toggle Master Bypass ON -> state reflects masterBypass == true, Reset restores defaults
      final bypassBtn = find.byKey(const Key('lab_master_bypass_button'));
      await tester.dragUntilVisible(
        bypassBtn,
        find.byKey(const Key('sound_lab_root')),
        const Offset(0, 260),
      );
      await tester.pumpAndSettle();
      await tester.tap(bypassBtn);
      await tester.pumpAndSettle();
      expect(container.read(audioFxProvider).masterBypass, isTrue);

      container.read(audioFxProvider.notifier).setBassGainDb(6.0);
      container.read(audioFxProvider.notifier).setReverbWet(0.5);
      final resetBtn = find.byKey(const Key('lab_reset_all_fx_button'));
      await tester.dragUntilVisible(
        resetBtn,
        find.byKey(const Key('sound_lab_root')),
        const Offset(0, -320),
      );
      await tester.pumpAndSettle();
      await tester.tap(resetBtn);
      await tester.pumpAndSettle();
      expect(container.read(audioFxProvider).masterBypass, isFalse);
      expect(container.read(audioFxProvider).bassGainDb, 0.0);
      expect(container.read(audioFxProvider).reverbWet, 0.0);
    },
  );

  testWidgets(
    'Live Radio implements radio.php with direct stations, Hexbin Map, Saved/Recent/Countries/Custom tabs, Add URL modal, and Sleep Timer',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1179, 2556);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final fakeRadio = _FakeDirectRadioClient();
      final fakeAudio = _FakeAudioController(const PlaybackState());
      final container = ProviderContainer(
        overrides: [
          onboardingCompletedProvider.overrideWith(
            (ref) => OnboardingNotifier(initialValue: true),
          ),
          pulseFeedProvider.overrideWith((ref) async => sampleLoadedFeed()),
          directRadioClientProvider.overrideWithValue(fakeRadio),
          audioControllerProvider.overrideWith((ref) => fakeAudio),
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

      // Open Live Radio tab (index 2)
      await tester.tap(find.byKey(const Key('nav_tab_2')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      // 1. Clean Radio header, search input, 6 tab SVG icons, hero deck, and Hexbin Map render
      expect(find.byKey(const Key('radio_screen_title')), findsOneWidget);
      expect(
        tester.widget<Text>(find.byKey(const Key('radio_screen_title'))).data,
        'Radio',
      );
      expect(find.byKey(const Key('radio_search_input')), findsOneWidget);
      for (final tabName in const ['discover', 'map', 'saved', 'recent']) {
        expect(find.byKey(Key('radio_view_icon_$tabName')), findsOneWidget);
      }
      await tester.drag(
        find.byKey(const Key('radio_view_saved')),
        const Offset(-220, 0),
      );
      await tester.pump();
      await tester.drag(
        find.byKey(const Key('radio_view_recent')),
        const Offset(-220, 0),
      );
      await tester.pump();
      for (final tabName in const ['countries', 'custom']) {
        expect(find.byKey(Key('radio_view_icon_$tabName')), findsOneWidget);
      }
      await tester.drag(
        find.byKey(const Key('radio_view_countries')),
        const Offset(360, 0),
      );
      await tester.pump();
      expect(find.byKey(const Key('broadcast_map_svg_icon')), findsOneWidget);
      expect(find.byKey(const Key('radio_hero_stage')), findsOneWidget);
      expect(find.byKey(const Key('radio_hexmap_section')), findsOneWidget);
      expect(find.byKey(const Key('radio_cat_top')), findsOneWidget);
      expect(find.byKey(const Key('radio_cat_trending')), findsOneWidget);

      // 2. Scroll down to live station list -> Magic 89.9 Manila appears
      await tester.dragUntilVisible(
        find.text('Magic 89.9 Manila'),
        find.byKey(const Key('live_radio_root')),
        const Offset(0, -220),
      );
      await tester.pump();
      expect(find.text('Magic 89.9 Manila'), findsOneWidget);

      // 3. Switch to Map View -> full-height Hexbin Broadcast Map with lenses
      await tester.dragUntilVisible(
        find.byKey(const Key('radio_view_map')),
        find.byKey(const Key('live_radio_root')),
        const Offset(0, 260),
      );
      await tester.pump();
      await tester.tap(find.byKey(const Key('radio_view_map')));
      await tester.pump();
      expect(find.byKey(const Key('radio_hex_random_btn')), findsOneWidget);
      expect(find.text('RF Reach'), findsOneWidget);
      expect(find.text('Stealth'), findsOneWidget);

      // 4. Radio Sleep Timer chip (15m) activates sleepTimerProvider
      await tester.tap(find.text('15m'));
      await tester.pump();
      expect(container.read(sleepTimerProvider).isActive, isTrue);
      container.read(sleepTimerProvider.notifier).cancel();

      // 5. Add Custom Stream URL via + URL modal -> lands in Custom tab
      final addUrlBtn = find.byKey(const Key('radio_add_custom_button'));
      await tester.dragUntilVisible(
        addUrlBtn,
        find.byKey(const Key('live_radio_root')),
        const Offset(0, 260),
      );
      await tester.pump();
      await tester.tap(addUrlBtn);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.byKey(const Key('radio_custom_modal')), findsOneWidget);

      await tester.enterText(
        find.byKey(const Key('radio_custom_name_input')),
        'Midnight Lo-Fi FM',
      );
      await tester.enterText(
        find.byKey(const Key('radio_custom_url_input')),
        'https://stream.example.com/lofi.mp3',
      );
      await tester.enterText(
        find.byKey(const Key('radio_custom_country_input')),
        'Philippines',
      );
      await tester.tap(find.byKey(const Key('radio_custom_save_button')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));

      expect(find.text('Midnight Lo-Fi FM'), findsWidgets);
      expect(container.read(radioVaultProvider).custom.length, 1);
    },
  );

  testWidgets(
    'Sound Lab flagship DAW console supports A/B compare, 1U rack fold, signal chain navigation, XY filter pad, and zero overflow across mobile & wide layouts',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 2340); // 360 x 780 narrow phone
      tester.view.devicePixelRatio = 3.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final container = ProviderContainer(
        overrides: [
          onboardingCompletedProvider.overrideWith(
            (ref) => OnboardingNotifier(initialValue: true),
          ),
          pulseFeedProvider.overrideWith((ref) async => sampleLoadedFeed()),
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

      await tester.tap(find.byKey(const Key('nav_tab_3')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('lab_ab_compare_button')), findsOneWidget);
      expect(find.byKey(const Key('lab_fold_all_button')), findsNothing);
      expect(find.byKey(const Key('sound_lab_tool_eq')), findsOneWidget);
      expect(find.byKey(const Key('sound_lab_tool_tempo')), findsOneWidget);

      // 1. A/B Mastering Snapshot Compare isolates Slot A vs Slot B
      container.read(audioFxProvider.notifier).setBassGainDb(7.5);
      container.read(audioFxProvider.notifier).setReverbWet(0.45);
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('lab_ab_compare_button')));
      await tester.pumpAndSettle();
      expect(container.read(audioFxProvider).isSlotB, isTrue);
      expect(container.read(audioFxProvider).bassGainDb, 0.0);
      expect(container.read(audioFxProvider).reverbWet, 0.0);

      // Flip back to Slot A -> prior mix is restored intact
      await tester.tap(find.byKey(const Key('lab_ab_compare_button')));
      await tester.pumpAndSettle();
      expect(container.read(audioFxProvider).isSlotB, isFalse);
      expect(container.read(audioFxProvider).bassGainDb, 7.5);
      expect(container.read(audioFxProvider).reverbWet, 0.45);

      // 2. Each tool opens its own dedicated main section (not joined fold/unfold)
      await tester.tap(find.byKey(const Key('sound_lab_tool_tempo')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('sound_lab_section_tempo')), findsOneWidget);
      expect(find.byKey(const Key('fx_slider_speed')), findsOneWidget);
      expect(find.byKey(const Key('fx_module_eq')), findsNothing);

      // Return to Hub via circular back button
      await tester.tap(find.byKey(const Key('sound_lab_section_back_button')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('sound_lab_root')), findsOneWidget);

      // 3. Open Equalizer dedicated section -> test Faders + Curve XY Filter + Limiter
      await tester.tap(find.byKey(const Key('sound_lab_tool_eq')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('fx_minimal_eq_faders')), findsOneWidget);
      expect(find.byKey(const Key('eq_auto_preamp_toggle')), findsOneWidget);
      expect(find.byKey(const Key('eq_limiter_toggle')), findsOneWidget);

      await tester.tap(find.text('Curve'));
      await tester.pumpAndSettle();
      final xyPad = find.byKey(const Key('fx_filter_xy_pad'));
      await tester.dragUntilVisible(
        xyPad,
        find.byKey(const Key('sound_lab_section_eq')),
        const Offset(0, -240),
      );
      await tester.pumpAndSettle();
      await tester.tap(xyPad);
      await tester.pumpAndSettle();
      expect(
        container.read(audioFxProvider).filterType,
        SweepFilterType.lowpass,
      );

      // 4. Wide tablet / desktop viewport renders cleanly
      tester.view.physicalSize = const Size(1800, 1600); // 900 x 800 @ 2x
      tester.view.devicePixelRatio = 2.0;
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('fx_module_eq')), findsOneWidget);
      expect(tester.takeException(), isNull);

      // 5. Compact Now Playing FxConsolePanel renders cleanly on 360x640 phone
      tester.view.physicalSize = const Size(1080, 1920);
      tester.view.devicePixelRatio = 3.0;
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: SkiftTheme.light(),
            darkTheme: SkiftTheme.dark(),
            themeMode: ThemeMode.dark,
            home: const Scaffold(
              body: Padding(
                padding: EdgeInsets.all(20),
                child: FxConsolePanel(),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('STUDIO PATCH MACROS'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}

class _FakeDirectRadioClient extends DirectRadioClient {
  @override
  Future<List<RadioStation>> fetchStations({
    String category = 'top',
    String country = 'PH',
    String searchQuery = '',
    int limit = 48,
  }) async {
    return [
      RadioStation(
        uuid: 'ph-magic-899',
        name: 'Magic 89.9 Manila',
        streamUrl: 'https://stream.example.com/magic899.mp3',
        country: 'The Philippines',
        countryCode: 'PH',
        city: 'Manila',
        lat: 14.5995,
        lng: 120.9842,
        codec: 'AAC+',
        bitrate: 64,
        tags: ['pop', 'top 40'],
      ),
      RadioStation(
        uuid: 'ph-easy-rock',
        name: '96.3 Easy Rock - DWRK',
        streamUrl: 'https://stream.example.com/easyrock.mp3',
        country: 'The Philippines',
        countryCode: 'PH',
        city: 'Manila',
        lat: 14.5547,
        lng: 121.0244,
        codec: 'MP3',
        bitrate: 128,
        tags: ['soft rock', 'opm'],
      ),
      RadioStation(
        uuid: 'ph-dyhp-cebu',
        name: 'DYHP 612 RMN Cebu',
        streamUrl: 'https://stream.example.com/dyhpcebu.mp3',
        country: 'The Philippines',
        countryCode: 'PH',
        city: 'Cebu',
        lat: 10.3157,
        lng: 123.8854,
        codec: 'MP3',
        bitrate: 64,
        tags: ['news', 'visayan'],
      ),
    ];
  }

  @override
  Future<List<RadioCountryEntry>> fetchCountries({int limit = 60}) async {
    return RadioCountryEntry.curated;
  }

  @override
  Future<String> resolvePlayableUrl(String rawUrl) async => rawUrl;

  @override
  Future<void> registerClick(String uuid) async {}
}

class _FakeYtMusicSearchClient extends DirectYtMusicClient {
  @override
  Future<YtmSearchPage<MediaTrack>> searchPage(
    String query, {
    String filter = 'songs',
    String? continuationToken,
    int limit = 30,
  }) async => YtmSearchPage(items: await search(query, filter: filter, limit: limit));

  @override
  Future<YtmSearchPage<YtmArtistResult>> searchArtistsPage(
    String query, {String? continuationToken, int limit = 25}
  ) async => YtmSearchPage(items: await searchArtists(query, limit: limit));

  @override
  Future<YtmSearchPage<YtmAlbumResult>> searchAlbumsPage(
    String query, {String? continuationToken, int limit = 25}
  ) async => YtmSearchPage(items: await searchAlbums(query, limit: limit));

  @override
  Future<YtmInstantSuggestions> fetchSearchSuggestions(String input) async {
    return YtmInstantSuggestions(
      query: input,
      keywords: const ['the weeknd', 'the weeknd blinding lights'],
      topArtists: const [
        YtmArtistResult(
          browseId: 'UC0WP5P-ufpRfjbNrmOWwLBQ',
          name: 'The Weeknd',
          subtitle: 'Artist · 115M monthly audience',
        ),
      ],
      topSongs: const [
        MediaTrack(
          id: 'ytm_4NRXx6U8ABQ',
          videoId: '4NRXx6U8ABQ',
          title: 'Blinding Lights',
          artist: 'The Weeknd',
          album: 'After Hours',
          provider: TrackProvider.ytmusic,
          durationSec: 200,
        ),
      ],
    );
  }

  @override
  Future<List<MediaTrack>> search(
    String query, {
    String filter = 'songs',
    int limit = 20,
  }) async {
    return const [
      MediaTrack(
        id: 'ytm_4NRXx6U8ABQ',
        videoId: '4NRXx6U8ABQ',
        title: 'Blinding Lights',
        artist: 'The Weeknd',
        album: 'After Hours',
        provider: TrackProvider.ytmusic,
        durationSec: 200,
      ),
      MediaTrack(
        id: 'ytm_XXYlFuWEuKI',
        videoId: 'XXYlFuWEuKI',
        title: 'Save Your Tears',
        artist: 'The Weeknd',
        album: 'After Hours',
        provider: TrackProvider.ytmusic,
        durationSec: 215,
      ),
    ];
  }

  @override
  Future<List<YtmArtistResult>> searchArtists(
    String query, {
    int limit = 20,
  }) async {
    return const [
      YtmArtistResult(
        browseId: 'UC0WP5P-ufpRfjbNrmOWwLBQ',
        name: 'The Weeknd',
        subtitle: 'Artist · 115M monthly audience',
      ),
    ];
  }

  @override
  Future<List<YtmAlbumResult>> searchAlbums(
    String query, {
    int limit = 20,
  }) async {
    return const [
      YtmAlbumResult(
        browseId: 'MPREb_afterhours',
        title: 'After Hours',
        artist: 'The Weeknd',
        year: '2020',
      ),
    ];
  }

  @override
  Future<List<YtmPlaylistResult>> searchPlaylists(
    String query, {
    int limit = 20,
  }) async {
    return const [
      YtmPlaylistResult(
        browseId: 'VLPL_weeknd_hits',
        title: 'The Weeknd Essentials',
        author: 'YouTube Music',
        trackCountText: '50 songs',
      ),
    ];
  }
}

class _FakeAudioController extends SkiftAudioController {
  _FakeAudioController(PlaybackState initial)
      : super(
          readConfig: SkiftAppConfig.initial,
          readFx: AudioFxState.new,
          ytMusicClient: DirectYtMusicClient(),
          soundCloudClient: DirectSoundCloudClient(),
        ) {
    state = initial;
  }

  Duration? lastSeekTarget;

  void setRawState(PlaybackState next) {
    state = next;
  }

  @override
  Future<void> togglePlayPause() async {
    state = state.copyWith(isPlaying: !state.isPlaying);
  }

  @override
  Future<void> seek(Duration target) async {
    lastSeekTarget = target;
    state = state.copyWith(position: target);
  }
}

class _FakeLocalLibraryController extends LocalLibraryController {
  _FakeLocalLibraryController(LocalLibraryState initial)
      : super(
          coverVault: PrivateCoverVault(
            ytMusicClient: DirectYtMusicClient(),
          ),
        ) {
    state = initial;
  }
}
