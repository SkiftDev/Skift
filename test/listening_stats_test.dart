import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:skift_app/core/local/local_library_models.dart';
import 'package:skift_app/core/models/app_ui_style.dart';
import 'package:skift_app/core/models/media_track.dart';
import 'package:skift_app/core/providers/skift_providers.dart';
import 'package:skift_app/core/stats/listening_stats_service.dart';
import 'package:skift_app/core/taste/user_taste_profiler.dart';
import 'package:skift_app/core/theme/skift_theme.dart';
import 'package:skift_app/shared/widgets/rolling_number_text.dart';
import 'package:skift_app/features/explore/explore_screen.dart';
import 'package:skift_app/features/explore/widgets/device_library_sheets.dart';
import 'package:skift_app/features/explore/widgets/hi_res_library_tools_sheet.dart';
import 'package:skift_app/features/explore/widgets/minx_library_view.dart';
import 'package:skift_app/features/explore/widgets/library_artwork.dart';
import 'package:skift_app/features/explore/widgets/playlist_detail_page.dart';
import 'package:skift_app/features/profile/profile_menu_sheet.dart';
import 'package:skift_app/features/profile/widgets/minx_settings_view.dart';
import 'package:skift_app/features/stats/listening_artist_portrait.dart';
import 'package:skift_app/features/stats/listening_stats_sheet.dart';
import 'package:skift_app/shared/widgets/skift_floating_more_modal.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

MediaTrack _track({
  required String id,
  required String title,
  required String artist,
  TrackProvider provider = TrackProvider.ytmusic,
  int durationSec = 210,
}) {
  return MediaTrack(
    id: id,
    title: title,
    artist: artist,
    provider: provider,
    durationSec: durationSec,
  );
}

void main() {
  test('current summary follows the range and immutable listening state', () {
    const state = ListeningStatsState();
    const updated = ListeningStatsState(lifetimePlays: 2);
    final week = state.currentSummary(ListeningStatsRange.week7d);
    expect(state.currentSummary(ListeningStatsRange.week7d), same(week));
    expect(
      state.currentSummary(ListeningStatsRange.allTime),
      isNot(same(week)),
    );
    expect(
      updated.currentSummary(ListeningStatsRange.week7d),
      isNot(same(week)),
    );
  });
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  testWidgets(
      'AppleX stats inspect activity and switch ranges on a small phone',
      (tester) async {
    tester.view.physicalSize = const Size(360, 780);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final notifier = ListeningStatsNotifier(autoHydrate: false);
    await notifier.hydrate();
    final container = ProviderContainer(
      overrides: [
        listeningArtistPortraitProvider.overrideWith(
          (ref, request) async =>
              const AssetImage('assets/avatars/avatar_01_boogie_bot.webp'),
        ),
        listeningStatsProvider.overrideWith((ref) => notifier),
      ],
    );
    addTearDown(container.dispose);
    Future<void> render(ThemeData theme) async {
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(theme: theme, home: const ListeningStatsPage()),
        ),
      );
      await tester.pumpAndSettle();
    }

    await render(SkiftTheme.light(uiStyle: AppUiStyle.appleX));
    expect(find.textContaining('Play a song'), findsOneWidget);
    final song = _track(id: 'song', title: 'Test', artist: 'Artist');
    await notifier.recordPlayStart(song);
    await notifier.recordListeningSeconds(song, 45);
    await render(SkiftTheme.dark(uiStyle: AppUiStyle.appleX));
    expect(find.byTooltip('Listening Journal'), findsOneWidget);
    expect(
      find.byKey(const Key('listening_stats_featured_artist')),
      findsOneWidget,
    );
    expect(find.byType(ListeningArtistPortrait), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(ListeningArtistPortrait),
        matching: find.byType(ImageFiltered),
      ),
      findsNWidgets(3),
    );
    await tester.tap(find.byKey(const Key('stats_bar_6')));
    await tester.pumpAndSettle();
    expect(find.textContaining('45s · 1 play'), findsOneWidget);
    await tester.tap(find.byKey(const Key('stats_toggle_metric')));
    await tester.pumpAndSettle();
    expect(find.text('Time'), findsNothing);
    await tester.tap(find.byKey(const Key('detail_stats_range_month30d')));
    await tester.pumpAndSettle();
    expect(find.text('5-day totals'), findsOneWidget);
    expect(find.text('Tap a bar for details'), findsOneWidget);
    await tester.tap(find.byKey(const Key('stats_bar_5')));
    await tester.pumpAndSettle();
    expect(find.textContaining('45s · 1 play'), findsOneWidget);
    await tester.tap(find.byKey(const Key('detail_stats_range_allTime')));
    await tester.pumpAndSettle();
    expect(find.text('Last 7 days'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  group('ListeningStatsFormatter', () {
    test('formats durations cleanly across seconds, minutes, and hours', () {
      expect(ListeningStatsFormatter.formatDuration(0), '0m');
      expect(ListeningStatsFormatter.formatDuration(-5), '0m');
      expect(ListeningStatsFormatter.formatDuration(45), '45s');
      expect(ListeningStatsFormatter.formatDuration(60), '1m');
      expect(ListeningStatsFormatter.formatDuration(125), '2m');
      expect(ListeningStatsFormatter.formatDuration(3600), '1h');
      expect(ListeningStatsFormatter.formatDuration(4980), '1h 23m');
      expect(ListeningStatsFormatter.formatDuration(360000), '100h');
      expect(ListeningStatsFormatter.formatHour(0), '12 AM');
      expect(ListeningStatsFormatter.formatHour(9), '9 AM');
      expect(ListeningStatsFormatter.formatHour(12), '12 PM');
      expect(ListeningStatsFormatter.formatHour(23), '11 PM');
    });
  });

  group('ListeningStatsNotifier & summary logic', () {
    test(
      'tracks plays, listening time, streaks, top artists/tracks, and 7D vs ALL windows',
      () async {
        final notifier = ListeningStatsNotifier(autoHydrate: false);
        addTearDown(notifier.dispose);

        final today = DateTime(2026, 6, 10, 22, 30);
        final yesterday = DateTime(2026, 6, 9, 22, 15);
        final twoDaysAgo = DateTime(2026, 6, 8, 10, 0);
        final fortyDaysAgo = DateTime(2026, 5, 1, 14, 0);

        final kygo = _track(
          id: 'yt_1',
          title: 'Firestone',
          artist: 'Kygo feat. Conrad Sewell',
        );
        final daft = _track(
          id: 'sc_1',
          title: 'Midnight Drift',
          artist: 'Kordhell',
          provider: TrackProvider.soundcloud,
        );
        final oldTrack = _track(
          id: 'loc_1',
          title: 'Old Classic',
          artist: 'Adele',
          provider: TrackProvider.local,
        );

        await notifier.recordPlayStart(oldTrack, now: fortyDaysAgo);
        await notifier.recordListeningSeconds(
          oldTrack,
          60,
          now: fortyDaysAgo,
          forcePersist: true,
        );

        await notifier.recordPlayStart(daft, now: twoDaysAgo);
        await notifier.recordListeningSeconds(daft, 45, now: twoDaysAgo);

        await notifier.recordPlayStart(kygo, now: yesterday);
        await notifier.recordListeningSeconds(kygo, 60, now: yesterday);
        await notifier.recordListeningSeconds(kygo, 60, now: yesterday);

        await notifier.recordPlayStart(kygo, now: today);
        await notifier.recordListeningSeconds(
          kygo,
          60,
          now: today,
          forcePersist: true,
        );

        final summary7d = notifier.state.summarize(
          ListeningStatsRange.week7d,
          now: today,
        );
        expect(summary7d.totalPlays, 3);
        expect(summary7d.totalListenedSec, 225);
        expect(summary7d.currentStreakDays, 3);
        expect(summary7d.longestStreakDays, 3);
        expect(summary7d.activeDays, 3);
        expect(summary7d.topArtist?.name, 'Kygo');
        expect(summary7d.topTracks.first.trackId, 'yt_1');
        expect(summary7d.topTracks.first.plays, 2);
        expect(summary7d.peakHour, 22);
        expect(summary7d.peakWindowLabel, 'LATE NIGHT');
        expect(summary7d.topGenre, 'EDM');
        expect(summary7d.last7Days.length, 7);
        expect(summary7d.last7Days.last.isToday, isTrue);

        final summaryAll = notifier.state.summarize(
          ListeningStatsRange.allTime,
          now: today,
        );
        expect(summaryAll.totalPlays, 4);
        expect(summaryAll.totalListenedSec, 285);
        expect(summaryAll.uniqueTracks, 3);
        expect(summaryAll.providerBreakdown.length, 3);

        // Verify persistence round-trip into a fresh notifier
        final restored = ListeningStatsNotifier(autoHydrate: false);
        addTearDown(restored.dispose);
        await restored.hydrate();
        expect(restored.state.lifetimePlays, 4);
        expect(restored.state.lifetimeListenedSec, 285);
        expect(restored.state.artistTotals.containsKey('kygo'), isTrue);

        // Verify clearAllStats resets everything and stays empty on re-hydrate
        await restored.clearAllStats();
        expect(restored.state.lifetimePlays, 0);
        expect(restored.state.lifetimeListenedSec, 0);

        final afterReset = ListeningStatsNotifier(autoHydrate: false);
        addTearDown(afterReset.dispose);
        await afterReset.hydrate();
        expect(afterReset.state.lifetimePlays, 0);
      },
    );

    test('seeds one-time stats from legacy skift_listening_history_v1',
        () async {
      final legacy = <ListeningHistoryEntry>[
        ListeningHistoryEntry(
          trackId: 'legacy_1',
          title: 'Faded',
          artist: 'Alan Walker',
          playedAtMs: DateTime(2026, 6, 10, 21, 0).millisecondsSinceEpoch,
          durationSec: 212,
          provider: TrackProvider.ytmusic,
        ),
      ];
      SharedPreferences.setMockInitialValues(<String, Object>{
        'skift_listening_history_v1': UserTasteProfiler.encodeEntries(legacy),
      });

      final notifier = ListeningStatsNotifier(autoHydrate: false);
      addTearDown(notifier.dispose);
      await notifier.hydrate();

      expect(notifier.state.hydrated, isTrue);
      expect(notifier.state.lifetimePlays, 1);
      expect(notifier.state.lifetimeListenedSec, 212);
      expect(notifier.state.artistTotals['alan walker']?.plays, 1);

      // Confirm persisted to new storage key
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(kListeningStatsStorageKey);
      expect(saved, isNotNull);
      final decoded = jsonDecode(saved!) as Map<String, dynamic>;
      expect(decoded['lifetimePlays'], 1);
    });
  });

  group('Listening Stats UI integration', () {
    testWidgets(
      'ProfileMenuSheet hosts Listening Stats and opens standalone ListeningStatsPage (removed from ExploreScreen Library)',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(393, 840);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final notifier = ListeningStatsNotifier(autoHydrate: false);
        final now = DateTime.now();
        final kygo = _track(
          id: 'yt_ui_1',
          title: 'Higher Love',
          artist: 'Kygo',
        );
        await notifier.recordPlayStart(kygo, now: now);
        await notifier.recordListeningSeconds(
          kygo,
          60,
          now: now,
          forcePersist: true,
        );
        await notifier.recordListeningSeconds(
          kygo,
          60,
          now: now,
          forcePersist: true,
        );

        final container = ProviderContainer(
          overrides: [
            listeningStatsProvider.overrideWith((ref) => notifier),
            listeningArtistPortraitProvider.overrideWith((ref, artist) async {
              expect(artist.name, 'Kygo');
              return const AssetImage(
                'assets/avatars/avatar_01_boogie_bot.webp',
              );
            }),
          ],
        );
        addTearDown(container.dispose);

        // 1. Verify Library (ExploreScreen) no longer embeds Listening Stats
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: SkiftTheme.dark(),
              home: const Scaffold(body: ExploreScreen()),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const Key('library_listening_stats_sheet')),
          findsNothing,
        );
        expect(find.byKey(const Key('classic_library_header')), findsOneWidget);
        expect(
          find.byKey(const Key('classic_library_search_btn')),
          findsOneWidget,
        );

        // 2. Open ProfileMenuSheet -> Listening Stats lives under Your Listening
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: SkiftTheme.dark(),
              home: const ProfileMenuSheet(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final statsRow = find.byKey(const Key('profile_listening_stats_item'));
        expect(statsRow, findsOneWidget);
        await tester.tap(statsRow);
        await tester.pumpAndSettle();

        final detailSection =
            find.byKey(const Key('listening_stats_standalone_section'));
        expect(detailSection, findsOneWidget);
        expect(find.byType(BottomSheet), findsNothing);
        expect(find.text('Listening Stats'), findsOneWidget);
        expect(find.text('Your Listening Pulse'), findsNothing);
        final duration = find.byKey(const Key('listening_stats_duration'));
        final portrait =
            find.byKey(const Key('listening_stats_artist_portrait'));
        expect(tester.widget<RollingNumberText>(duration).text, '2m');
        final credit = find.byKey(const Key('listening_stats_featured_artist'));
        expect(tester.widget<Text>(credit).data, 'Kygo');
        expect(find.text('1 active day · 2m avg'), findsOneWidget);
        expect(find.byKey(const Key('listening_stats_kitten')), findsNothing);
        expect(portrait, findsOneWidget);
        expect(
          tester.getRect(duration).right,
          lessThan(tester.getRect(portrait).center.dx),
        );
        final streakText = tester.widget<RollingNumberText>(
          find.byKey(const Key('listening_stats_header_streak')),
        );
        expect(streakText.style.fontFamily, 'Urbanist');
        // Zero circular dot bullet indicators in the Listening Stats standalone section
        expect(
          find.descendant(
            of: detailSection,
            matching: find.byWidgetPredicate((w) {
              if (w is Container &&
                  w.decoration is BoxDecoration &&
                  (w.decoration! as BoxDecoration).shape == BoxShape.circle &&
                  (w.constraints?.maxWidth ?? 99) <= 12) {
                return true;
              }
              return false;
            }),
          ),
          findsNothing,
        );
        expect(
          find.descendant(
            of: detailSection,
            matching: find.byType(SvgPicture),
          ),
          findsAtLeastNWidgets(5),
        );

        // Switch timeframe via sliding segmented control
        await tester.tap(find.byKey(const Key('detail_stats_range_allTime')));
        await tester.pumpAndSettle();
        expect(
          container.read(listeningStatsRangeProvider),
          ListeningStatsRange.allTime,
        );

        // Scroll inside standalone section to verify interactive rhythm, Top Artists, Most Played Tracks, and Reset
        final detailScrollable = find.descendant(
          of: detailSection,
          matching: find.byType(Scrollable),
        );
        await tester.scrollUntilVisible(
          find.byKey(const Key('stats_day_bucket_6')),
          200,
          scrollable: detailScrollable,
        );
        await tester.ensureVisible(find.byKey(const Key('stats_day_bucket_6')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('stats_day_bucket_6')));
        await tester.pumpAndSettle();

        await tester.scrollUntilVisible(
          find.text('Top Artists'),
          200,
          scrollable: detailScrollable,
        );
        await tester.pumpAndSettle();
        expect(find.text('Top Artists'), findsOneWidget);

        await tester.scrollUntilVisible(
          find.text('Most Played Tracks'),
          200,
          scrollable: detailScrollable,
        );
        await tester.pumpAndSettle();
        expect(find.text('Most Played Tracks'), findsOneWidget);
        expect(find.text('Higher Love'), findsAtLeastNWidgets(1));

        // Scroll to Reset button and confirm reset clears stats cleanly
        final resetBtn = find.byKey(const Key('listening_stats_reset_button'));
        await tester.scrollUntilVisible(
          resetBtn,
          240,
          scrollable: detailScrollable,
        );
        await tester.pumpAndSettle();
        await tester.tap(resetBtn);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Reset'));
        await tester.pumpAndSettle();
        expect(container.read(listeningStatsProvider).lifetimePlays, 0);

        // Back button returns cleanly to ProfileMenuSheet
        await tester.tap(find.byKey(const Key('listening_stats_back_button')));
        await tester.pumpAndSettle();
        expect(detailSection, findsNothing);
        expect(find.byKey(const Key('profile_menu_sheet')), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'MinxLibraryView removes Listening Stats & exposes cross-library search/quick-play while MinxSettingsView opens ListeningStatsPage',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(393, 840);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final notifier = ListeningStatsNotifier(autoHydrate: false);
        final now = DateTime.now();
        final track = _track(
          id: 'yt_minx_1',
          title: 'Starboy',
          artist: 'The Weeknd',
        );
        await notifier.recordPlayStart(track, now: now);
        for (var i = 0; i < 3; i++) {
          await notifier.recordListeningSeconds(
            track,
            60,
            now: now,
            forcePersist: true,
          );
        }

        final container = ProviderContainer(
          overrides: [
            listeningStatsProvider.overrideWith((ref) => notifier),
          ],
        );
        addTearDown(container.dispose);

        // 1. MinxLibraryView has no stats button, and exposes cross-library search + quick actions
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: SkiftTheme.dark(),
              home: Scaffold(
                body: MinxLibraryView(
                  activeTab: LibraryTab.liked,
                  likedSongs: [track],
                  downloadedTracks: const [],
                  deviceFiles: const [],
                  savedYtm: const [],
                  savedSoundCloud: const [],
                  savedRadio: const [],
                  playlists: [
                    MinxLibraryPlaylistItem(
                      id: 'pl_liked',
                      title: 'Liked Songs',
                      subtitle: '1 saved track',
                      icon: Icons.favorite_rounded,
                      accent: SkiftPalette.electricViolet,
                      tracks: [track],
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
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('minx_library_header')), findsOneWidget);
        expect(find.byKey(const Key('minx_library_stats_btn')), findsNothing);
        expect(find.byKey(const Key('minx_lib_hub_search')), findsOneWidget);
        expect(find.byKey(const Key('minx_lib_hub_play_btn')), findsOneWidget);
        expect(
          find.byKey(const Key('minx_lib_hub_shuffle_btn')),
          findsOneWidget,
        );
        expect(find.text('Quick Playlists'), findsNothing);

        // 2. MinxSettingsView hosts Listening Stats under Your Listening
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: SkiftTheme.dark(),
              home: MinxSettingsView(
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
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(
          find.byKey(const Key('minx_settings_listening_stats_row')),
        );
        await tester.pumpAndSettle();

        expect(find.byType(BottomSheet), findsNothing);
        expect(
          find.byKey(const Key('listening_stats_standalone_section')),
          findsOneWidget,
        );
        expect(find.text('Listening Stats'), findsOneWidget);
        expect(find.text('3m'), findsOneWidget);

        await tester.tap(find.byKey(const Key('listening_stats_back_button')));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const Key('listening_stats_standalone_section')),
          findsNothing,
        );
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'ListeningStatsPage renders cleanly in empty state and light theme without overflow on 360px screen',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(360, 740);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final notifier = ListeningStatsNotifier(autoHydrate: false);
        await notifier.hydrate();
        final container = ProviderContainer(
          overrides: [
            listeningStatsProvider.overrideWith((ref) => notifier),
          ],
        );
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: SkiftTheme.light(),
              home: const ListeningStatsPage(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.byKey(const Key('listening_stats_standalone_section')),
          findsOneWidget,
        );
        expect(find.text('Listening Stats'), findsOneWidget);
        expect(find.text('Your Listening Pulse'), findsNothing);
        expect(find.text('0m'), findsOneWidget);
        expect(find.byKey(const Key('listening_stats_kitten')), findsOneWidget);
        expect(
          find.text('Play a song to start tracking your listening time.'),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('Each Library category shares its card and returns to its row',
        (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: SkiftTheme.dark(),
            home: const Scaffold(body: ExploreScreen()),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final movingCard = find.byKey(const Key('library_moving_card'));
      for (final tab in LibraryTab.values) {
        final source = find.byKey(Key('library_tab_${tab.name}'));
        await tester.ensureVisible(source);
        await tester.pumpAndSettle();
        final start = tester.getCenter(source);
        await tester.tap(source);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));
        expect(movingCard, findsOneWidget, reason: tab.name);
        final label = find.descendant(
          of: movingCard,
          matching: find.byType(LibraryLabel),
        );
        if (tab == LibraryTab.playlists) {
          // The playlist header uses a plain title without a glyph.
          expect(label, findsNothing);
        } else {
          expect(tester.widget<LibraryLabel>(label).glyph, tab.glyph);
        }
        expect(
          find.descendant(of: movingCard, matching: find.text(tab.title)),
          findsOneWidget,
        );
        expect(tester.getSize(movingCard).aspectRatio, greaterThan(2));
        await tester.pumpAndSettle();
        expect(movingCard, findsNothing);
        await tester.tap(find.byKey(const Key('classic_lib_section_back_btn')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));
        expect(movingCard, findsOneWidget, reason: tab.name);
        await tester.pumpAndSettle();
        expect(tester.getCenter(source), start);
      }
    });

    testWidgets(
      'Classic Library mirrors MinX-M3E hub-and-section drill-down, cross-library search, sort cycle, and Moods & Genres Settings toggle',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(412, 915);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final t1 = _track(
          id: 'yt_c1',
          title: 'Zebra Synth',
          artist: 'Beta Wave',
          durationSec: 185,
        );
        final t2 = _track(
          id: 'yt_c2',
          title: 'Afterglow',
          artist: 'Alpha Echo',
          durationSec: 215,
        );

        final container = ProviderContainer(
          overrides: [
            libraryTabProvider.overrideWith((_) => LibraryTab.liked),
            favoriteTrackIdsProvider.overrideWith((_) => {t1.id, t2.id}),
            listeningTasteProvider.overrideWith(
              (ref) => ListeningTasteNotifier(ref)
                ..state = ListeningTasteState(
                  likedTracks: [
                    ListeningHistoryEntry.fromTrack(t1),
                    ListeningHistoryEntry.fromTrack(t2),
                  ],
                ),
            ),
          ],
        );
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: SkiftTheme.dark(),
              home: const Scaffold(body: ExploreScreen()),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // 1. Root Hub mirrors MinX-M3E: Header, Hub Search, Play Recent / Shuffle All, Collections, Streaming Sources
        expect(find.byKey(const Key('classic_library_header')), findsOneWidget);
        expect(find.byKey(const Key('classic_lib_hub_search')), findsOneWidget);
        expect(
          find.byKey(const Key('classic_lib_hub_play_btn')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('classic_lib_hub_shuffle_btn')),
          findsOneWidget,
        );
        expect(find.byKey(const Key('library_tab_liked')), findsOneWidget);
        expect(find.byKey(const Key('library_tab_ytmusic')), findsOneWidget);
        expect(find.byKey(const Key('library_tab_soundcloud')), findsOneWidget);

        // Moods & Genres is visible by default on Hub, and hidden when Settings toggle is off
        await tester.scrollUntilVisible(
          find.byKey(const Key('library_moods_heading')),
          240,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('library_moods_heading')), findsOneWidget);
        expect(
          find.byKey(const Key('library_moods_bento_grid')),
          findsOneWidget,
        );

        await container
            .read(appSettingsProvider.notifier)
            .setLibraryShowMoodsGenres(false);
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('library_moods_heading')), findsNothing);
        expect(
          find.byKey(const Key('library_moods_bento_grid')),
          findsNothing,
        );

        final prefs = await SharedPreferences.getInstance();
        expect(prefs.getBool('skift_library_show_moods_genres_v1'), isFalse);

        // 2. Drill into Liked Songs standalone section
        await tester.ensureVisible(find.byKey(const Key('library_tab_liked')));
        await tester.pumpAndSettle();
        final likedRow = find.byKey(const Key('library_tab_liked'));
        final rowPosition = tester.getTopLeft(likedRow);
        final movingCard = find.byKey(const Key('library_moving_card'));
        await tester.tap(find.byKey(const Key('library_tab_liked')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 80));
        expect(movingCard, findsOneWidget);
        final earlyPosition = tester.getCenter(movingCard);
        await tester.pump(const Duration(milliseconds: 100));
        expect(tester.getCenter(movingCard), isNot(earlyPosition));
        await tester.pumpAndSettle();
        expect(movingCard, findsNothing);

        expect(
          find.byKey(const Key('classic_library_collection_hero')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('library_section_play_all_btn')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('library_section_shuffle_btn')),
          findsOneWidget,
        );
        expect(find.byKey(const Key('library_sort_cycle_btn')), findsOneWidget);
        expect(find.text('Recent'), findsOneWidget);

        // Cycle sort order Recent -> A–Z
        await tester.tap(find.byKey(const Key('library_sort_cycle_btn')));
        await tester.pumpAndSettle();
        expect(find.text('A–Z'), findsOneWidget);

        // Filter inside standalone section
        await tester.enterText(
          find.byKey(const Key('classic_lib_search_input')),
          'Afterglow',
        );
        await tester.pumpAndSettle();
        expect(find.text('Afterglow'), findsWidgets);
        expect(find.text('Zebra Synth'), findsNothing);

        // Navigate back to Root Hub
        await tester.tap(find.byKey(const Key('classic_lib_section_back_btn')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 175));
        expect(movingCard, findsOneWidget);
        await tester.pumpAndSettle();
        expect(tester.getTopLeft(likedRow), rowPosition);
        expect(find.byKey(const Key('classic_library_header')), findsOneWidget);
        final search = find.byKey(const Key('classic_library_search_btn'));
        await tester.tap(search);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));
        final slide = tester.widget<FractionalTranslation>(
          find.byKey(const Key('library_page_entry')),
        );
        expect(slide.translation.dx, inExclusiveRange(0, 0.16));
        await tester.pumpAndSettle();
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'Library 3-dot modals (track, local track, playlist) open as floating Liquid Glass SkiftFloatingMoreModal',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(412, 915);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final t1 = _track(
          id: 'yt_glass_1',
          title: 'Glass Horizon',
          artist: 'Skift Studio',
          durationSec: 204,
        );
        const localTrack = MediaTrack(
          id: 'local_glass_1',
          title: 'Master Tape.flac',
          artist: 'Studio Local',
          provider: TrackProvider.local,
          localFilePath: '/music/Master Tape.flac',
          durationSec: 240,
          isLosslessAvailable: true,
        );

        final container = ProviderContainer(
          overrides: [
            libraryTabProvider.overrideWith((_) => LibraryTab.liked),
            favoriteTrackIdsProvider.overrideWith((_) => {t1.id}),
            listeningTasteProvider.overrideWith(
              (ref) => ListeningTasteNotifier(ref)
                ..state = ListeningTasteState(
                  likedTracks: [ListeningHistoryEntry.fromTrack(t1)],
                ),
            ),
          ],
        );
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: SkiftTheme.dark(),
              home: const Scaffold(body: ExploreScreen()),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // 1. Track 3-dot modal inside Liked Songs
        await tester.tap(find.byKey(const Key('library_tab_liked')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(Key('library_track_more_${t1.id}')));
        await tester.pumpAndSettle();

        expect(find.byType(BottomSheet), findsNothing);
        expect(find.byType(SkiftFloatingMoreModal), findsOneWidget);
        expect(
          find.byKey(Key('library_track_more_modal_${t1.id}')),
          findsOneWidget,
        );
        await tester.tapAt(const Offset(10, 10));
        await tester.pumpAndSettle();
        expect(find.byType(SkiftFloatingMoreModal), findsNothing);

        // 2. LocalTrackActionSheet & showPlaylistActionMenu also render as floating Liquid Glass
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: SkiftTheme.dark(),
              home: Consumer(
                builder: (ctx, ref, _) => Scaffold(
                  body: Column(
                    children: [
                      TextButton(
                        key: const Key('open_local_more_btn'),
                        onPressed: () => LocalTrackActionSheet.show(
                          ctx,
                          track: localTrack,
                          queue: const [localTrack],
                        ),
                        child: const Text('Local'),
                      ),
                      TextButton(
                        key: const Key('open_playlist_more_btn'),
                        onPressed: () => showPlaylistActionMenu(
                          ctx,
                          ref: ref,
                          playlistId: 'pl_glass',
                          title: 'Late Night Vinyl',
                          tracks: [t1],
                          isCustom: true,
                        ),
                        child: const Text('Playlist'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const Key('open_local_more_btn')));
        await tester.pumpAndSettle();
        expect(find.byType(BottomSheet), findsNothing);
        expect(find.byType(SkiftFloatingMoreModal), findsOneWidget);
        expect(
          find.byKey(Key('local_track_action_sheet_${localTrack.id}')),
          findsOneWidget,
        );
        await tester.tapAt(const Offset(10, 10));
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const Key('open_playlist_more_btn')));
        await tester.pumpAndSettle();
        expect(find.byType(BottomSheet), findsNothing);
        expect(find.byType(SkiftFloatingMoreModal), findsOneWidget);
        expect(
          find.byKey(const Key('playlist_frosted_action_menu')),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'Library feature modals (File Inspector, Edit Track Info, Audio Crate, Hi-Res & Local Backup) use Audio Output Liquid Glass modal shell with Done bar',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(412, 915);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        const localTrack = MediaTrack(
          id: 'local_spec_1',
          title: 'Analogue Echo.flac',
          artist: 'Skift Vault',
          provider: TrackProvider.local,
          localFilePath: '/music/Analogue Echo.flac',
          durationSec: 230,
          isLosslessAvailable: true,
        );
        const meta = LocalTrackMeta(
          trackId: 'local_spec_1',
          filePath: '/music/Analogue Echo.flac',
          parentFolder: '/music',
          format: 'FLAC',
          sizeBytes: 34200000,
          sampleRateHz: 96000,
          bitDepth: 24,
          channels: 2,
        );

        final container = ProviderContainer();
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: SkiftTheme.dark(),
              home: Scaffold(
                body: Builder(
                  builder: (ctx) => Column(
                    children: [
                      TextButton(
                        key: const Key('btn_inspector'),
                        onPressed: () => LocalFileDetailsSheet.show(
                          ctx,
                          track: localTrack,
                          meta: meta,
                        ),
                        child: const Text('Inspector'),
                      ),
                      TextButton(
                        key: const Key('btn_edit_tags'),
                        onPressed: () => LocalTrackTagEditorSheet.show(
                          ctx,
                          track: localTrack,
                          meta: meta,
                        ),
                        child: const Text('Edit'),
                      ),
                      TextButton(
                        key: const Key('btn_crate'),
                        onPressed: () => LocalVaultManagerSheet.show(
                          ctx,
                          onEnterCustomPath: () {},
                        ),
                        child: const Text('Crate'),
                      ),
                      TextButton(
                        key: const Key('btn_hires'),
                        onPressed: () => HiResLibraryToolsSheet.show(ctx),
                        child: const Text('HiRes'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        for (final (btnKey, modalKey) in const [
          (Key('btn_inspector'), Key('local_file_details_sheet')),
          (Key('btn_edit_tags'), Key('local_tag_editor_sheet')),
          (Key('btn_crate'), Key('local_vault_manager_sheet')),
          (Key('btn_hires'), Key('hi_res_library_tools_sheet')),
        ]) {
          await tester.tap(find.byKey(btnKey));
          await tester.pumpAndSettle();

          expect(
            tester.takeException(),
            isNull,
            reason: 'Layout exception when opening $modalKey',
          );
          expect(find.byType(BottomSheet), findsNothing);
          expect(find.byType(SkiftGlassFeatureModal), findsOneWidget);
          expect(find.byKey(modalKey), findsOneWidget);
          expect(
            find.byKey(const Key('glass_feature_modal_done_btn')),
            findsOneWidget,
          );

          await tester.tap(
            find.byKey(const Key('glass_feature_modal_done_btn')),
          );
          await tester.pumpAndSettle();
          expect(find.byType(SkiftGlassFeatureModal), findsNothing);
        }
        expect(tester.takeException(), isNull);
      },
    );

    test(
      'excludes live radio tracks from recording, legacy seeding, and hydrated stats',
      () async {
        final notifier = ListeningStatsNotifier(autoHydrate: false);
        addTearDown(notifier.dispose);

        final now = DateTime(2026, 6, 10, 15, 0);
        final song = _track(
          id: 'yt_keep',
          title: 'Stay',
          artist: 'The Kid LAROI',
        );
        const radio = MediaTrack(
          id: 'radio_wish1075',
          title: 'Wish 107.5 Manila',
          artist: 'Manila, Philippines · MP3 128k',
          provider: TrackProvider.radio,
          isLive: true,
        );

        await notifier.recordPlayStart(song, now: now);
        await notifier.recordListeningSeconds(song, 60, now: now);
        await notifier.recordListeningSeconds(song, 60, now: now);
        await notifier.recordPlayStart(radio, now: now);
        await notifier.recordListeningSeconds(
          radio,
          300,
          now: now,
          forcePersist: true,
        );

        final allSummary = notifier.state.summarize(
          ListeningStatsRange.allTime,
          now: now,
        );
        expect(allSummary.totalPlays, 1);
        expect(allSummary.totalListenedSec, 120);
        expect(
          allSummary.providerBreakdown
              .any((p) => p.provider == TrackProvider.radio),
          isFalse,
        );
        expect(
          allSummary.topTracks.any((t) => t.provider == TrackProvider.radio),
          isFalse,
        );

        // Verify previously persisted radio data is scrubbed on hydrate()
        final dayKey = ListeningStatsFormatter.dateKey(now);
        final legacyWithRadio = <String, dynamic>{
          'v': 1,
          'lifetimePlays': 2,
          'lifetimeListenedSec': 420,
          'dailyListenedSec': <String, int>{dayKey: 420},
          'dailyPlays': <String, int>{dayKey: 2},
          'hourlyPlays': List<int>.generate(24, (h) => h == 15 ? 2 : 0),
          'artistTotals': <String, dynamic>{
            'the kid laroi': ArtistListeningStat(
              name: 'The Kid LAROI',
              plays: 1,
              listenedSec: 120,
              lastPlayedMs: now.millisecondsSinceEpoch,
            ).toJson(),
            'manila, philippines · mp3 128k': ArtistListeningStat(
              name: 'Manila, Philippines · MP3 128k',
              plays: 1,
              listenedSec: 300,
              lastPlayedMs: now.millisecondsSinceEpoch,
            ).toJson(),
          },
          'trackTotals': <String, dynamic>{
            'yt_keep': TrackListeningStat(
              trackId: 'yt_keep',
              title: 'Stay',
              artist: 'The Kid LAROI',
              provider: TrackProvider.ytmusic,
              plays: 1,
              listenedSec: 120,
              lastPlayedMs: now.millisecondsSinceEpoch,
            ).toJson(),
            'radio_wish1075': TrackListeningStat(
              trackId: 'radio_wish1075',
              title: 'Wish 107.5 Manila',
              artist: 'Manila, Philippines · MP3 128k',
              provider: TrackProvider.radio,
              plays: 1,
              listenedSec: 300,
              lastPlayedMs: now.millisecondsSinceEpoch,
              isLive: true,
            ).toJson(),
          },
          'providerListenedSec': <String, int>{'ytmusic': 120, 'radio': 300},
          'providerPlays': <String, int>{'ytmusic': 1, 'radio': 1},
          'genrePlays': <String, int>{},
          'genreListenedSec': <String, int>{},
          'events': <Map<String, dynamic>>[
            ListeningPlayEvent(
              trackId: 'radio_wish1075',
              title: 'Wish 107.5 Manila',
              artist: 'Manila, Philippines · MP3 128k',
              playedAtMs: now.millisecondsSinceEpoch,
              provider: TrackProvider.radio,
              listenedSec: 300,
              isLive: true,
            ).toJson(),
            ListeningPlayEvent(
              trackId: 'yt_keep',
              title: 'Stay',
              artist: 'The Kid LAROI',
              playedAtMs: now.millisecondsSinceEpoch,
              provider: TrackProvider.ytmusic,
              listenedSec: 120,
            ).toJson(),
          ],
        };
        SharedPreferences.setMockInitialValues(<String, Object>{
          kListeningStatsStorageKey: jsonEncode(legacyWithRadio),
        });

        final scrubbed = ListeningStatsNotifier(autoHydrate: false);
        addTearDown(scrubbed.dispose);
        await scrubbed.hydrate();

        expect(scrubbed.state.lifetimePlays, 1);
        expect(scrubbed.state.lifetimeListenedSec, 120);
        expect(scrubbed.state.dailyPlays[dayKey], 1);
        expect(scrubbed.state.dailyListenedSec[dayKey], 120);
        expect(scrubbed.state.hourlyPlays[15], 1);
        expect(scrubbed.state.providerPlays.containsKey('radio'), isFalse);
        expect(
          scrubbed.state.providerListenedSec.containsKey('radio'),
          isFalse,
        );
        expect(
          scrubbed.state.trackTotals.containsKey('radio_wish1075'),
          isFalse,
        );
        expect(
          scrubbed.state.artistTotals
              .containsKey('manila, philippines · mp3 128k'),
          isFalse,
        );
        expect(scrubbed.state.events.length, 1);
        expect(scrubbed.state.events.first.trackId, 'yt_keep');
      },
    );
  });
}
