import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:skift_app/app.dart';
import 'package:skift_app/core/providers/skift_providers.dart';

import 'fixtures/sample_loaded_feed.dart';

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets(
    'First-time user completes the animated intro and chooses Classic',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1179, 2556);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            pulseFeedProvider.overrideWith((ref) async => sampleLoadedFeed()),
          ],
          child: const SkiftApp(),
        ),
      );
      await tester.pump(const Duration(milliseconds: 250));

      // Slide 1
      expect(find.byKey(const Key('intro_skift_logo')), findsOneWidget);
      expect(find.text('Skip'), findsOneWidget);
      expect(find.bySemanticsLabel('Hear your music.'), findsOneWidget);
      expect(find.byKey(const Key('intro_artwork_0')), findsOneWidget);

      // Slide 2
      await tester.tap(find.byKey(const Key('intro_next_button')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 620));
      expect(find.bySemanticsLabel('Find new favorites.'), findsOneWidget);
      expect(find.byKey(const Key('intro_artwork_1')), findsOneWidget);

      // Slide 3
      await tester.tap(find.byKey(const Key('intro_next_button')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 620));
      expect(find.text('sound.'), findsOneWidget);
      expect(find.byKey(const Key('intro_artwork_2')), findsOneWidget);

      // Slide 4
      await tester.tap(find.byKey(const Key('intro_next_button')));
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('Pick your style.'), findsOneWidget);
      expect(find.byKey(const Key('mobile_shell')), findsNothing);
      await tester.tap(find.text('Classic'));
      await tester.pumpAndSettle();

      // Enter MobileShell
      final intro = tester.element(find.byKey(const Key('intro_screen')));
      await tester.tap(find.byKey(const Key('intro_next_button')));
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(
          tester.element(find.byKey(const Key('intro_screen'))), same(intro));
      expect(find.text('Classic'), findsOneWidget);
      expect(find.byKey(const Key('mobile_shell')), findsOneWidget);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('intro_screen')), findsNothing);

      expect(find.byKey(const Key('home_skift_logo')), findsOneWidget);
      expect(find.byKey(const Key('home_speed_dial_grid')), findsOneWidget);
      expect(find.text('Liked music'), findsOneWidget);
      // No preloaded demo mini-player before user selects a track
      expect(find.byKey(const Key('mini_player_bar')), findsNothing);
    },
  );

  testWidgets('Skip goes to the required UI choice before Home',
      (tester) async {
    tester.view.physicalSize = const Size(1179, 2556);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          pulseFeedProvider.overrideWith((ref) async => sampleLoadedFeed()),
        ],
        child: const SkiftApp(),
      ),
    );
    await tester.pump(const Duration(milliseconds: 250));
    await tester.tap(find.text('Skip'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('mobile_shell')), findsNothing);
    expect(find.text('Skip'), findsNothing);
    await tester.tap(find.text('Classic'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Start listening'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('intro_screen')), findsNothing);
    expect(find.byKey(const Key('home_skift_logo')), findsOneWidget);
  });
}
