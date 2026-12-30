import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:skift_app/core/models/home_feed.dart';
import 'package:skift_app/core/models/media_track.dart';
import 'package:skift_app/core/providers/skift_providers.dart';
import 'package:skift_app/core/theme/skift_theme.dart';
import 'package:skift_app/features/pulse/pulse_screen.dart';
import 'package:skift_app/shared/widgets/skift_skeleton.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  testWidgets(
    'Tapping Try again in You\'re offline refreshes pulseFeedProvider, shows loading skeleton, and renders online tracks on recovery',
    (tester) async {
      tester.view.physicalSize = const Size(393, 852);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      var fetchCount = 0;
      Completer<PulseFeedData>? secondFetch;

      final container = ProviderContainer(
        overrides: [
          pulseFeedProvider.overrideWith((ref) async {
            final epoch = ref.watch(homeFeedRefreshEpochProvider);
            fetchCount++;
            if (epoch == 0) {
              return const PulseFeedData.offline();
            }
            secondFetch ??= Completer<PulseFeedData>();
            return secondFetch!.future;
          }),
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

      expect(fetchCount, 1);
      expect(find.byKey(const Key('skift_offline_view')), findsOneWidget);
      expect(find.byKey(const Key('offline_retry_button')), findsOneWidget);

      // Tap "Try again" -> immediately enters loading skeleton and triggers live fetch
      await tester.tap(find.byKey(const Key('offline_retry_button')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(container.read(homeFeedRefreshEpochProvider), 1);
      expect(fetchCount, 2);
      expect(find.byType(PulseHomeSkeleton), findsOneWidget);

      // Complete the recovered online feed fetch
      secondFetch!.complete(
        const PulseFeedData(
          ytmShelves: [
            MusicShelf(
              title: 'Quick picks',
              subtitle: 'START RADIO FROM A SONG',
              tracks: [
                MediaTrack(
                  id: 'yt_recovered_1',
                  title: 'Recovered Track',
                  artist: 'Skift Artist',
                  provider: TrackProvider.ytmusic,
                  durationSec: 210,
                ),
              ],
            ),
          ],
          soundCloudTrending: [],
          serverVaultTracks: [],
          isFromLiveServer: true,
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));

      expect(find.byKey(const Key('skift_offline_view')), findsNothing);
      expect(find.text('Recovered Track'), findsWidgets);
      expect(tester.takeException(), isNull);
    },
  );
}
