import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:skift_app/core/models/app_ui_style.dart';
import 'package:skift_app/core/providers/skift_providers.dart';
import 'package:skift_app/core/theme/skift_theme.dart';
import 'package:skift_app/features/onboarding/intro_screen.dart';
import 'package:skift_app/features/onboarding/intro_artwork.dart';

void main() {
  for (final size in [const Size(320, 568), const Size(740, 360)]) {
    testWidgets('Reduced motion, large text and navigation at $size',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      var done = 0;
      await tester.pumpWidget(ProviderScope(
          child: MaterialApp(
        theme: SkiftTheme.dark(),
        home: MediaQuery(
          data: MediaQueryData(
              size: size,
              disableAnimations: true,
              textScaler: const TextScaler.linear(1.6)),
          child: SkiftIntroScreen(onFinished: () => done++),
        ),
      )));
      await tester.pumpAndSettle();
      final painter = tester
          .widget<CustomPaint>(find.byKey(const Key('intro_artwork_0')))
          .painter! as IntroArtwork;
      expect(painter.still, isTrue);
      expect(tester.hasRunningAnimations, isFalse);
      Future<void> tap(String key) async {
        await tester.tap(find.byKey(Key(key)));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }

      await tap('intro_next_button');
      expect(find.bySemanticsLabel('Find new favorites.'), findsOneWidget);
      await tap('intro_back_button');
      expect(find.bySemanticsLabel('Hear your music.'), findsOneWidget);
      await tap('intro_next_button');
      await tap('intro_next_button');
      await tap('intro_next_button');
      expect(find.text('Start listening'), findsOneWidget);
      await tap('intro_next_button');
      expect(done, 0);
      await tester.ensureVisible(find.text('Classic'));
      await tester.pumpAndSettle();
      await tap('intro_ui_style_classic');
      await tap('intro_next_button');
      expect(done, 1);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('skift_app_ui_style_v1'), 'classic');
    });
  }

  for (final style in AppUiStyle.values) {
    testWidgets(
        'Skip requires a choice and saves ${style.label} on confirmation',
        (tester) async {
      SharedPreferences.setMockInitialValues({
        'skift_app_ui_style_v1': style.isAppleX ? 'classic' : 'apple_x',
      });
      final container = ProviderContainer();
      addTearDown(container.dispose);
      await tester.pumpWidget(UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: SkiftTheme.dark(),
          home: const MediaQuery(
            data: MediaQueryData(disableAnimations: true),
            child: SkiftIntroScreen(),
          ),
        ),
      ));
      await tester.pumpAndSettle();
      final original = container.read(appSettingsProvider);
      expect(original.uiStyle, isNot(style));
      await tester.tap(find.text('Skip'));
      await tester.pumpAndSettle();
      expect(find.text('Skip'), findsNothing);
      expect(find.text('Default'), findsOneWidget);
      expect(find.text('Google’s Material 3 Expressive'), findsOneWidget);
      expect(find.text('Inspired by Apple Music'), findsOneWidget);
      final next = find.byKey(const Key('intro_next_button'));
      expect(tester.widget<FilledButton>(next).onPressed, isNull);
      expect(container.read(onboardingCompletedProvider), isFalse);

      await tester.tap(find.text(original.uiStyle.label));
      await tester.pumpAndSettle();
      await tester.tap(find.text(style.label));
      await tester.pumpAndSettle();
      expect(container.read(appSettingsProvider).uiStyle, original.uiStyle);
      expect(container.read(appSettingsProvider).minxM3eVariant,
          original.minxM3eVariant);
      await tester.tap(find.byKey(const Key('intro_back_button')));
      await tester.pumpAndSettle();
      await tester.tap(next);
      await tester.pumpAndSettle();
      expect(container.read(onboardingCompletedProvider), isFalse);
      await tester.tap(next);
      await tester.pumpAndSettle();
      expect(container.read(onboardingCompletedProvider), isTrue);
      expect(await OnboardingNotifier.loadSavedValue(), isTrue);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('skift_app_ui_style_v1'), style.id);
      expect(container.read(appSettingsProvider).uiStyle, style);
      if (style.isMinxM3e) {
        expect(container.read(appSettingsProvider).minxM3eVariant,
            MinxM3eVariant.material3Expressive);
        expect(prefs.getString('skift_minx_m3e_variant_v1'),
            'material3_expressive');
      }
    });
  }
}
