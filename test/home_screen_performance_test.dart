import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:lottie/lottie.dart';
import 'package:skift_app/core/downloads/music_download_controller.dart';
import 'package:skift_app/core/models/app_ui_style.dart';
import 'package:skift_app/core/models/audio_fx_state.dart';
import 'package:skift_app/core/models/home_feed.dart';
import 'package:skift_app/core/models/media_track.dart';
import 'package:skift_app/core/network/direct_lossless_providers_client.dart';
import 'package:skift_app/core/network/direct_ytmusic_client.dart';
import 'package:skift_app/core/providers/skift_providers.dart';
import 'package:skift_app/core/theme/skift_theme.dart';
import 'package:skift_app/features/pulse/pulse_screen.dart';
import 'package:skift_app/features/pulse/widgets/orca_shuffle.dart';
import 'package:skift_app/features/pulse/widgets/surprise_me_motion_button.dart';
import 'package:skift_app/features/pulse/widgets/ytm_home_shelves.dart';
import 'package:skift_app/shared/widgets/tyfs_widgets.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _TestDownloadController extends MusicDownloadController {
  _TestDownloadController()
      : super(
          ytMusicClient: DirectYtMusicClient(),
          losslessClient: DirectLosslessProvidersClient(),
          readQuality: () => StreamQuality.auto,
        );

  void emitState(MusicDownloadState next) {
    state = next;
  }
}

PulseFeedData _buildHomeFeed() {
  final tracks = List<MediaTrack>.generate(
    18,
    (i) => MediaTrack(
      id: 'ytm_perf_$i',
      videoId: 'vidperf${i.toString().padLeft(4, '0')}',
      title: 'Home Track $i',
      artist: 'Artist $i',
      provider: TrackProvider.ytmusic,
      durationSec: 200 + i * 5,
    ),
  );
  return PulseFeedData(
    ytmShelves: [
      MusicShelf(
        title: 'Quick picks',
        subtitle: 'YOUTUBE MUSIC',
        tracks: tracks.take(8).toList(),
      ),
      MusicShelf(
        title: 'Trending cuts',
        subtitle: 'YOUTUBE MUSIC',
        tracks: tracks.skip(8).take(6).toList(),
      ),
      MusicShelf(
        title: 'Late night studio',
        subtitle: 'YOUTUBE MUSIC',
        tracks: tracks.skip(12).toList(),
      ),
    ],
    soundCloudTrending: tracks.take(5).toList(),
    serverVaultTracks: tracks.take(4).toList(),
    isFromLiveServer: true,
  );
}

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  for (final style in [AppUiStyle.classic, AppUiStyle.minxM3e]) {
    testWidgets('Orca launches from the ${style.label} wordmark after cards settle',
        (tester) async {
      tester.view.physicalSize = const Size(393, 852);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.runAsync(() => AssetLottie(orcaDiveAsset).load());
      final container = ProviderContainer(overrides: [
        pulseFeedProvider.overrideWith((ref) async => _buildHomeFeed()),
      ]);
      addTearDown(container.dispose);
      await container.read(appSettingsProvider.notifier).setUiStyle(style);
      await tester.pumpWidget(UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: SkiftTheme.dark(),
          home: const Scaffold(body: PulseScreen()),
        ),
      ));
      await tester.pumpAndSettle();
      final mark = find.byKey(Key(style.isMinxM3e
          ? 'minx_home_skift_logo'
          : 'home_skift_logo'));
      await tester.tap(mark);
      await tester.pump(const Duration(milliseconds: 75));
      await tester.tap(mark);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 240));
      expect(find.byKey(const Key('home_orca_dive')), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }

  testWidgets(
    'Speed Dial page swipe updates only the page indicator without rebuilding outer feed shelves',
    (tester) async {
      tester.view.physicalSize = const Size(393, 852);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final container = ProviderContainer(
        overrides: [
          pulseFeedProvider.overrideWith((ref) async => _buildHomeFeed()),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: SkiftTheme.dark(),
            home: const Scaffold(body: PulseScreen()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final shelfFinder = find.byType(YtmHomeShelfSection);
      expect(shelfFinder, findsWidgets);
      final shelfWidgetBefore = tester.widget<YtmHomeShelfSection>(
        shelfFinder.first,
      );

      // Swipe Speed Dial PageView from page 0 -> page 1
      expect(find.text('Speed dial'), findsNothing);
      expect(find.text('Mix'), findsNothing);
      final pageViewFinder = find.byKey(const Key('home_speed_dial_grid'));
      await tester.drag(pageViewFinder, const Offset(-320, 0));
      await tester.pumpAndSettle();

      // Outer shelf widget instance was NOT rebuilt by swiping Speed Dial!
      final shelfWidgetAfter = tester.widget<YtmHomeShelfSection>(
        shelfFinder.first,
      );
      expect(identical(shelfWidgetBefore, shelfWidgetAfter), isTrue);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Online mode isolates musicDownloadProvider rebuilds, while offline mode switches cleanly with downloaded tracks',
    (tester) async {
      tester.view.physicalSize = const Size(393, 852);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final dlCtrl = _TestDownloadController();
      final container = ProviderContainer(
        overrides: [
          pulseFeedProvider.overrideWith((ref) async => _buildHomeFeed()),
          musicDownloadProvider.overrideWith((ref) => dlCtrl),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: SkiftTheme.dark(),
            home: const Scaffold(body: PulseScreen()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final shelfFinder = find.byType(YtmHomeShelfSection).first;
      final shelfBeforeDownload = tester.widget<YtmHomeShelfSection>(shelfFinder);

      // Emit a download update while online -> Home screen must NOT rebuild
      dlCtrl.emitState(
        const MusicDownloadState(
          downloads: {
            'dl_offline_1': DownloadedTrackRecord(
              trackId: 'dl_offline_1',
              title: 'Offline Master',
              artist: 'Local Star',
              filePath: '/downloads/offline_master.flac',
              sizeBytes: 1024 * 1024,
              downloadedAtEpochMs: 1700000000000,
            ),
          },
          initialized: true,
        ),
      );
      await tester.pump();
      expect(
        identical(
          shelfBeforeDownload,
          tester.widget<YtmHomeShelfSection>(shelfFinder),
        ),
        isTrue,
      );

      // Switch to Offline Mode -> downloaded track appears cleanly
      await container.read(appSettingsProvider.notifier).setOfflineMode(true);
      await tester.pumpAndSettle();
      expect(find.text('Offline Master'), findsWidgets);

      // Switch back online -> cleanly restores online feed without stale offline references
      await container.read(appSettingsProvider.notifier).setOfflineMode(false);
      await tester.pumpAndSettle();
      expect(find.text('Offline Master'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Audio telemetry bento sheet reveals reliably on slow incremental scrolls (< 24px steps) and disposes cleanly',
    (tester) async {
      tester.view.physicalSize = const Size(393, 760);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final container = ProviderContainer(
        overrides: [
          pulseFeedProvider.overrideWith((ref) async => _buildHomeFeed()),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: SkiftTheme.dark(),
            home: const Scaffold(body: PulseScreen()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final scrollView = find.byType(CustomScrollView).first;
      final telemetrySheet = find.byKey(const Key('home_audio_telemetry_sheet'));

      // Bring telemetry near bottom edge first
      for (var i = 0; i < 8; i++) {
        await tester.drag(scrollView, const Offset(0, -180));
        await tester.pump(const Duration(milliseconds: 30));
        if (telemetrySheet.evaluate().isNotEmpty &&
            tester.getTopLeft(telemetrySheet).dy < 620) {
          break;
        }
      }

      // Now inch into view with tiny < 24px steps so throttling is exercised,
      // then let scrolling settle so the scroll-end evaluation triggers reveal.
      // Keep one pointer down so small moves accumulate past touch slop.
      final gesture = await tester.startGesture(tester.getCenter(scrollView));
      for (var i = 0; i < 24; i++) {
        await gesture.moveBy(const Offset(0, -18));
        await tester.pump(const Duration(milliseconds: 16));
        if (telemetrySheet.evaluate().isNotEmpty &&
            tester.getTopLeft(telemetrySheet).dy < 440) {
          break;
        }
      }
      // Stop before lifting to avoid a fling and allow the 160ms reveal delay.
      await tester.pump(const Duration(milliseconds: 200));
      await gesture.up();
      await tester.pumpAndSettle();
      await tester.pump(const Duration(milliseconds: 200));
      await tester.pumpAndSettle();

      expect(telemetrySheet, findsOneWidget);
      expect(tester.getTopLeft(telemetrySheet).dy, lessThan(440));
      expect(
        tester
            .widget<TyfsSpectrumBannerCard>(find.byType(TyfsSpectrumBannerCard))
            .revealProgress,
        1.0,
      );

      // Unmount cleanly without timer or listener leaks
      await tester.pumpWidget(const MaterialApp(home: SizedBox.shrink()));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'SurpriseMeMotionButton pauses ambient tickers during active vertical scroll, resumes on scroll end, works outside Scrollable, and disposes cleanly',
    (tester) async {
      // 1. Inside a vertical Scrollable
      final scrollCtrl = ScrollController();
      addTearDown(scrollCtrl.dispose);

      await tester.pumpWidget(
        MaterialApp(
          theme: SkiftTheme.dark(),
          home: Scaffold(
            body: ListView(
              controller: scrollCtrl,
              children: [
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: SurpriseMeMotionButton(
                    key: const Key('surprise_btn_in_scroll'),
                    allowTickersInTests: true,
                    borderRadius: BorderRadius.circular(20),
                    onTap: () {},
                  ),
                ),
                const SizedBox(height: 1600),
              ],
            ),
          ),
        ),
      );
      await tester.pump();

      final dynamic btnState = tester.state(
        find.byKey(const Key('surprise_btn_in_scroll')),
      );
      // Resting -> ambient/compass tickers are running
      expect(btnState.isAmbientAnimating, isTrue);

      // Active vertical drag -> isScrollingNotifier flips true -> tickers pause
      final gesture = await tester.startGesture(const Offset(200, 400));
      await gesture.moveBy(const Offset(0, -80));
      await tester.pump(const Duration(milliseconds: 16));
      expect(scrollCtrl.position.isScrollingNotifier.value, isTrue);
      expect(btnState.isAmbientAnimating, isFalse);

      // End drag and let scroll activity settle -> tickers resume
      await gesture.up();
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(const Duration(milliseconds: 400));
      expect(scrollCtrl.position.isScrollingNotifier.value, isFalse);
      expect(btnState.isAmbientAnimating, isTrue);

      // 2. Outside any Scrollable -> still animates normally and disposes cleanly
      await tester.pumpWidget(
        MaterialApp(
          theme: SkiftTheme.dark(),
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 240,
                child: SurpriseMeMotionButton(
                  key: const Key('surprise_btn_standalone'),
                  allowTickersInTests: true,
                  borderRadius: BorderRadius.circular(20),
                  onTap: () {},
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      final dynamic standaloneState = tester.state(
        find.byKey(const Key('surprise_btn_standalone')),
      );
      expect(standaloneState.isAmbientAnimating, isTrue);

      // Unmount completely -> zero ticker leaks
      await tester.pumpWidget(const MaterialApp(home: SizedBox.shrink()));
      await tester.pump();
      expect(tester.takeException(), isNull);
    },
  );
}
