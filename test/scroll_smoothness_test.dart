import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:skift_app/app.dart';
import 'package:skift_app/core/models/home_feed.dart';
import 'package:skift_app/core/models/media_track.dart';
import 'package:skift_app/core/providers/skift_providers.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

PulseFeedData _scrollFeed() {
  final tracks = List<MediaTrack>.generate(
    18,
    (i) => MediaTrack(
      id: 'ytm_smooth_$i',
      videoId: 'vid100000${i.toString().padLeft(2, '0')}',
      title: 'Smooth Track $i',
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
        tracks: tracks.take(6).toList(),
      ),
      MusicShelf(
        title: 'Trending cuts',
        subtitle: 'YOUTUBE MUSIC',
        tracks: tracks.skip(6).take(6).toList(),
      ),
      MusicShelf(
        title: 'Studio sessions',
        subtitle: 'YOUTUBE MUSIC',
        tracks: tracks.skip(12).toList(),
      ),
    ],
    soundCloudTrending: tracks.take(6).toList(),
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
    'Scrolling from the top of Home on Speed Dial moves smoothly downward without backfire, has zero StretchingOverscrollIndicator, and isolates tab controllers',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(393, 852);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final container = ProviderContainer(
        overrides: [
          onboardingCompletedProvider.overrideWith(
            (ref) => OnboardingNotifier(initialValue: true),
          ),
          pulseFeedProvider.overrideWith((ref) async => _scrollFeed()),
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

      // Zero StretchingOverscrollIndicator (prevents RefreshIndicator top-edge recoil)
      expect(find.byType(StretchingOverscrollIndicator), findsNothing);
      // Zero nested GridView inside Speed Dial (prevents PrimaryScrollController conflict)
      expect(find.byType(GridView), findsNothing);

      final scrollViewFinder = find.byType(CustomScrollView).first;
      final scrollableState = tester.state<ScrollableState>(
        find
            .descendant(
              of: scrollViewFinder,
              matching: find.byType(Scrollable),
            )
            .first,
      );
      expect(scrollableState.position.pixels, 0.0);

      // Start a fling directly on the Speed Dial area near the top of Home
      final speedDialPoint = tester.getCenter(find.byType(PageView).first);
      await tester.flingFrom(speedDialPoint, const Offset(0, -280), 950);

      // Sample offset across ballistic frames -> must increase monotonically (zero backfire!)
      var prevOffset = scrollableState.position.pixels;
      expect(prevOffset, greaterThan(0.0));
      for (var i = 0; i < 12; i++) {
        await tester.pump(const Duration(milliseconds: 50));
        final curr = scrollableState.position.pixels;
        expect(
          curr,
          greaterThanOrEqualTo(prevOffset - 0.01),
          reason: 'Scroll backfired from $prevOffset down to $curr on frame $i',
        );
        prevOffset = curr;
      }

      await tester.pumpAndSettle();
      final settledHomeOffset = scrollableState.position.pixels;
      expect(settledHomeOffset, greaterThan(260.0));

      // Switch across Library, Radio, Lab tabs and return to Home -> zero
      // PrimaryScrollController conflicts and Home keeps its exact scroll offset
      for (final tab in [1, 2, 3, 0]) {
        container.read(activeTabProvider.notifier).state = tab;
        await tester.pump(const Duration(milliseconds: 120));
      }
      await tester.pumpAndSettle();

      expect(scrollableState.position.pixels, closeTo(settledHomeOffset, 0.5));
      expect(tester.takeException(), isNull);
    },
  );
}
