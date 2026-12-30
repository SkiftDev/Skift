import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:skift_app/core/models/home_feed.dart';
import 'package:skift_app/core/models/media_track.dart';
import 'package:skift_app/core/providers/skift_providers.dart';
import 'package:skift_app/core/theme/skift_theme.dart';
import 'package:skift_app/features/pulse/pulse_screen.dart';
import 'package:skift_app/shared/widgets/tyfs_widgets.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

PulseFeedData _richScrollFeed() {
  final tracks = List<MediaTrack>.generate(
    12,
    (i) => MediaTrack(
      id: 'ytm_scroll_$i',
      videoId: 'vid000000${i.toString().padLeft(2, '0')}',
      title: 'Signal Track $i',
      artist: 'Artist $i',
      provider: TrackProvider.ytmusic,
      durationSec: 195 + i * 7,
    ),
  );
  return PulseFeedData(
    ytmShelves: [
      MusicShelf(
        title: 'Quick picks',
        subtitle: 'YOUTUBE MUSIC',
        tracks: tracks.take(6).toList(),
      ),
      MusicShelf(
        title: 'Trending cuts',
        subtitle: 'YOUTUBE MUSIC',
        tracks: tracks.skip(6).toList(),
      ),
      MusicShelf(
        title: 'Late night studio',
        subtitle: 'YOUTUBE MUSIC',
        tracks: tracks.take(6).toList(),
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

  testWidgets(
    'Home Audio telemetry animates once on scroll-in (non-looping) and replays once when scrolled out and back in',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(393, 760);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final container = ProviderContainer(
        overrides: [
          pulseFeedProvider.overrideWith((ref) async => _richScrollFeed()),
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

      // Scroll down incrementally until Audio telemetry clears the bottom dock
      // well into the unobstructed viewport (top < 440 on 760px viewport).
      var scrolledIntoView = false;
      for (var step = 0; step < 14; step++) {
        await tester.drag(scrollView, const Offset(0, -240));
        await tester.pump(const Duration(milliseconds: 50));
        if (telemetrySheet.evaluate().isNotEmpty) {
          final top = tester.getTopLeft(telemetrySheet).dy;
          if (top < 440) {
            scrolledIntoView = true;
            break;
          }
        }
      }
      expect(scrolledIntoView, isTrue);

      // Right after entering view (before the 160ms delay elapses),
      // elements are still poised at 0.0.
      await tester.pump(const Duration(milliseconds: 80));
      expect(
        tester
            .widget<TyfsSpectrumBannerCard>(find.byType(TyfsSpectrumBannerCard))
            .revealProgress,
        0.0,
      );

      // Advance past the 160ms onset delay so the animation starts, then step
      // into the middle of the 1450ms reveal and verify smooth mid-progress.
      await tester.pump(const Duration(milliseconds: 120));
      await tester.pump(const Duration(milliseconds: 700));
      final midSpectrum =
          tester.widget<TyfsSpectrumBannerCard>(find.byType(TyfsSpectrumBannerCard));
      final midDonut =
          tester.widget<TyfsDonutMetric>(find.byType(TyfsDonutMetric));
      expect(midSpectrum.revealProgress, greaterThan(0.0));
      expect(midSpectrum.revealProgress, lessThan(1.0));
      expect(midDonut.revealProgress, greaterThan(0.0));
      expect(midDonut.revealProgress, lessThan(1.0));

      // pumpAndSettle completes cleanly -> proves animation does NOT loop
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<TyfsSpectrumBannerCard>(find.byType(TyfsSpectrumBannerCard))
            .revealProgress,
        1.0,
      );
      expect(
        tester.widget<TyfsDonutMetric>(find.byType(TyfsDonutMetric)).revealProgress,
        1.0,
      );
      expect(find.text('Audio telemetry'), findsOneWidget);
      expect(find.text('YOUR SONIC STORY'), findsNothing);

      // Small scroll nudge while still visible must NOT restart the animation
      await tester.drag(scrollView, const Offset(0, -24));
      await tester.pump(const Duration(milliseconds: 220));
      expect(
        tester
            .widget<TyfsSpectrumBannerCard>(find.byType(TyfsSpectrumBannerCard))
            .revealProgress,
        1.0,
      );

      // Scroll completely back to the top so Audio telemetry leaves the viewport
      for (var step = 0; step < 10; step++) {
        await tester.drag(scrollView, const Offset(0, 420));
        await tester.pump(const Duration(milliseconds: 40));
      }
      await tester.pumpAndSettle();

      // Scroll back down into Audio telemetry -> replays once cleanly after delay
      var reentered = false;
      for (var step = 0; step < 14; step++) {
        await tester.drag(scrollView, const Offset(0, -240));
        await tester.pump(const Duration(milliseconds: 50));
        if (telemetrySheet.evaluate().isNotEmpty) {
          final top = tester.getTopLeft(telemetrySheet).dy;
          if (top < 440) {
            reentered = true;
            break;
          }
        }
      }
      expect(reentered, isTrue);

      await tester.pump(const Duration(milliseconds: 200));
      await tester.pump(const Duration(milliseconds: 700));
      final replaySpectrum =
          tester.widget<TyfsSpectrumBannerCard>(find.byType(TyfsSpectrumBannerCard));
      expect(replaySpectrum.revealProgress, greaterThan(0.0));
      expect(replaySpectrum.revealProgress, lessThan(1.0));

      await tester.pumpAndSettle();
      expect(
        tester
            .widget<TyfsSpectrumBannerCard>(find.byType(TyfsSpectrumBannerCard))
            .revealProgress,
        1.0,
      );
      expect(tester.takeException(), isNull);
    },
  );
}
