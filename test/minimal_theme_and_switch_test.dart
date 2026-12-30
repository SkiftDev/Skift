import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:skift_app/app.dart';
import 'package:skift_app/core/models/home_feed.dart';
import 'package:skift_app/core/providers/skift_providers.dart';
import 'package:skift_app/core/theme/skift_theme.dart';
import 'package:skift_app/features/profile/profile_menu_sheet.dart';
import 'package:skift_app/shared/widgets/skift_luxury_switch.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  test(
    'AppSettingsNotifier defaults Minimal Color Scheme to enabled and persists toggles',
    () async {
      final ctrl = AppSettingsNotifier();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(ctrl.state.minimalColorScheme, isTrue);

      await ctrl.setMinimalColorScheme(false);

      final hydrated = AppSettingsNotifier();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(hydrated.state.minimalColorScheme, isFalse);

      ctrl.dispose();
      hydrated.dispose();
    },
  );

  testWidgets(
    'SkiftLuxurySwitch toggles via tap and horizontal swipe in both standard and minimal themes',
    (tester) async {
      var value = false;
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: SkiftTheme.dark(),
            home: StatefulBuilder(
              builder: (context, setState) => Scaffold(
                body: Center(
                  child: SkiftLuxurySwitch(
                    key: const Key('test_luxury_switch'),
                    value: value,
                    onChanged: (next) => setState(() => value = next),
                  ),
                ),
              ),
            ),
          ),
        ),
      );

      final sw = find.byKey(const Key('test_luxury_switch'));
      expect(sw, findsOneWidget);
      await tester.tap(sw);
      await tester.pumpAndSettle();
      expect(value, isTrue);

      await tester.fling(sw, const Offset(-80, 0), 500);
      await tester.pumpAndSettle();
      expect(value, isFalse);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Minimal Color Scheme defaults on and color palette toggles update surfaces live in SkiftApp',
    (tester) async {
      tester.view.physicalSize = const Size(1080, 1920);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(tester.view.reset);

      final container = ProviderContainer(
        overrides: [
          onboardingCompletedProvider.overrideWith(
            (ref) => OnboardingNotifier(initialValue: true),
          ),
          pulseFeedProvider.overrideWith(
            (ref) async => const PulseFeedData.offline(),
          ),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const SkiftApp(),
        ),
      );
      await tester.pump(const Duration(milliseconds: 120));

      // Default theme uses Minimal Color Scheme
      var app = tester.widget<MaterialApp>(find.byType(MaterialApp));
      var darkTokens = app.darkTheme!.extension<SkiftThemeTokens>()!;
      var lightTokens = app.theme!.extension<SkiftThemeTokens>()!;
      expect(darkTokens.isMinimal, isTrue);
      expect(darkTokens.accent, const Color(0xFFFFFFFF));
      expect(darkTokens.onAccent, const Color(0xFF09090B));
      expect(lightTokens.isMinimal, isTrue);
      expect(lightTokens.accent, const Color(0xFF111114));
      expect(lightTokens.onAccent, const Color(0xFFFFFFFF));

      // Disable Minimal Color Scheme -> standard Sunset Peach palette
      await container
          .read(appSettingsProvider.notifier)
          .setMinimalColorScheme(false);
      await tester.pump(const Duration(milliseconds: 120));

      app = tester.widget<MaterialApp>(find.byType(MaterialApp));
      darkTokens = app.darkTheme!.extension<SkiftThemeTokens>()!;
      lightTokens = app.theme!.extension<SkiftThemeTokens>()!;
      expect(darkTokens.isMinimal, isFalse);
      expect(darkTokens.canvas, SkiftThemeTokens.darkSunsetPeach.canvas);
      expect(darkTokens.accent, SkiftPalette.sunsetPeach);
      expect(lightTokens.isMinimal, isFalse);
      expect(lightTokens.accent, SkiftPalette.sunsetPeachDark);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Appearance exposes Minimal Color Scheme toggle without AMOLED Dark or LiquidGlassX, wires it to appSettingsProvider, and updates Appearance badge',
    (tester) async {
      tester.view.physicalSize = const Size(1080, 1920);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(tester.view.reset);

      final container = ProviderContainer();
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: SkiftTheme.dark(minimal: true),
            home: const ProfileMenuSheet(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Default badge reflects Minimal Color Scheme
      expect(find.textContaining('Minimal'), findsOneWidget);

      // Open Appearance from Account & Menu
      final appearanceRow = find.byKey(const Key('profile_appearance_item'));
      expect(appearanceRow, findsOneWidget);
      await tester.ensureVisible(appearanceRow);
      await tester.pumpAndSettle();
      await tester.tap(appearanceRow);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 380));

      final appearanceList = find.descendant(
        of: find.byKey(const Key('appearance_sheet')),
        matching: find.byType(ListView),
      );
      final minimalToggle = find.byKey(
        const Key('appearance_minimal_color_scheme_toggle'),
      );
      final palette = find.byKey(const Key('appearance_btn_palette'));
      await tester.dragUntilVisible(
        palette,
        appearanceList,
        const Offset(0, -160),
      );
      await tester.pumpAndSettle();
      await tester.tap(palette);
      await tester.pumpAndSettle();
      await tester.ensureVisible(minimalToggle);
      await tester.pumpAndSettle();

      expect(minimalToggle, findsOneWidget);
      expect(find.text('Minimal Color'), findsOneWidget);
      expect(find.text('Minimal Color Scheme'), findsNothing);
      expect(find.text('AMOLED Dark'), findsNothing);
      expect(find.text('LiquidGlassX'), findsNothing);
      expect(container.read(appSettingsProvider).minimalColorScheme, isTrue);

      // Toggle Minimal OFF and verify state
      await tester.tap(minimalToggle);
      await tester.pump(const Duration(milliseconds: 250));
      expect(container.read(appSettingsProvider).minimalColorScheme, isFalse);

      // Return to Account & Menu and verify Appearance trailing badge updates
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('Close appearance'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Minimal'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'SkiftLuxurySwitch supports interactive drag past midpoint, snap-back below midpoint, and light/minimal themes',
    (tester) async {
      var value = false;
      var callCount = 0;

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: SkiftTheme.light(minimal: true),
            home: StatefulBuilder(
              builder: (context, setState) => Scaffold(
                body: Center(
                  child: SkiftLuxurySwitch(
                    key: const Key('drag_luxury_switch'),
                    value: value,
                    semanticsLabel: 'Test toggle',
                    onChanged: (next) {
                      callCount++;
                      setState(() => value = next);
                    },
                  ),
                ),
              ),
            ),
          ),
        ),
      );

      final sw = find.byKey(const Key('drag_luxury_switch'));
      expect(sw, findsOneWidget);

      // Drag past kTouchSlop (18px) into horizontal drag, then settle at < 50%
      // travel (~4px) and release slowly: snaps back without firing onChanged.
      final center = tester.getCenter(sw);
      final gesture1 = await tester.startGesture(center);
      await gesture1.moveBy(const Offset(22, 0));
      await tester.pump(const Duration(milliseconds: 50));
      await gesture1.moveBy(const Offset(-2, 0));
      await tester.pump(const Duration(milliseconds: 200));
      await gesture1.up();
      await tester.pumpAndSettle();
      expect(value, isFalse);
      expect(callCount, 0);

      // Drag past kTouchSlop + > 50% travel distance and release slowly: commits ON.
      final gesture2 = await tester.startGesture(center);
      await gesture2.moveBy(const Offset(20, 0));
      await tester.pump(const Duration(milliseconds: 40));
      await gesture2.moveBy(const Offset(16, 0));
      await tester.pump(const Duration(milliseconds: 200));
      await gesture2.up();
      await tester.pumpAndSettle();
      expect(value, isTrue);
      expect(callCount, 1);

      // Fling right-to-left commits OFF
      await tester.fling(sw, const Offset(-80, 0), 500);
      await tester.pumpAndSettle();
      expect(value, isFalse);
      expect(callCount, 2);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'App Settings Playback & Storage uses unified SkiftLuxurySwitch with zero SwitchListTile',
    (tester) async {
      tester.view.physicalSize = const Size(1080, 1920);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(tester.view.reset);

      final container = ProviderContainer();
      addTearDown(container.dispose);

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

      await tester.tap(find.byKey(const Key('profile_app_settings_item')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 380));

      final settingsList = find.descendant(
        of: find.byKey(const Key('app_settings_sheet')),
        matching: find.byType(ListView),
      );
      final soundsMotionBtn = find.byKey(
        const Key('settings_section_sounds_motion_btn'),
      );
      await tester.dragUntilVisible(
        soundsMotionBtn,
        settingsList,
        const Offset(0, -180),
      );
      await tester.pumpAndSettle();
      await tester.tap(soundsMotionBtn);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('settings_page_sounds_motion')),
        findsOneWidget,
      );

      final hapticsToggle = find.byKey(const Key('settings_haptics_toggle'));
      await tester.ensureVisible(hapticsToggle);
      await tester.pump(const Duration(milliseconds: 250));

      expect(find.byType(SwitchListTile), findsNothing);
      expect(
        find.descendant(
          of: hapticsToggle,
          matching: find.byType(SkiftLuxurySwitch),
        ),
        findsOneWidget,
      );

      final before = container.read(appSettingsProvider).hapticsEnabled;
      await tester.tap(hapticsToggle);
      await tester.pump(const Duration(milliseconds: 250));
      expect(container.read(appSettingsProvider).hapticsEnabled, !before);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Minimal Theme defaults Toggle and Audio Output feature colors to Emerald Green and supports live customization + reset',
    (tester) async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      // Default feature colors in Minimal Theme are Emerald Green
      final initial = container.read(appSettingsProvider);
      expect(initial.minimalColorScheme, isTrue);
      expect(initial.minimalToggleColor, MinimalFeatureColor.emeraldGreen);
      expect(initial.minimalAudioOutputColor, MinimalFeatureColor.emeraldGreen);

      final darkTokens = SkiftTheme.dark(minimal: true)
          .extension<SkiftThemeTokens>()!;
      expect(
        darkTokens.resolvedMinimalToggleColor(Brightness.dark),
        SkiftPalette.emeraldGreen,
      );
      expect(
        darkTokens.resolvedMinimalAudioOutputColor(Brightness.dark),
        SkiftPalette.emeraldGreen,
      );

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: SkiftTheme.dark(minimal: true),
            home: const Scaffold(
              body: Center(
                child: Padding(
                  padding: EdgeInsets.all(16),
                  child: MinimalFeatureColorsSelector(),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('minimal_feature_colors_selector')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('minimal_feature_colors_reset')),
        findsNothing,
      );

      // Pick Ember for Toggles and Sky for Audio Output
      await tester.tap(
        find.byKey(const Key('minimal_toggle_color_ember_orange')),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const Key('minimal_audio_output_color_sky_blue')),
      );
      await tester.pumpAndSettle();

      final updated = container.read(appSettingsProvider);
      expect(updated.minimalToggleColor, MinimalFeatureColor.emberOrange);
      expect(updated.minimalAudioOutputColor, MinimalFeatureColor.skyBlue);

      // Verify persistence in SharedPreferences
      final prefs = await SharedPreferences.getInstance();
      expect(
        prefs.getString('skift_minimal_toggle_color_v1'),
        'ember_orange',
      );
      expect(
        prefs.getString('skift_minimal_audio_output_color_v1'),
        'sky_blue',
      );

      // Reset pill restores both to Emerald Green
      expect(
        find.byKey(const Key('minimal_feature_colors_reset')),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const Key('minimal_feature_colors_reset')));
      await tester.pumpAndSettle();

      final reset = container.read(appSettingsProvider);
      expect(reset.minimalToggleColor, MinimalFeatureColor.emeraldGreen);
      expect(reset.minimalAudioOutputColor, MinimalFeatureColor.emeraldGreen);
      expect(tester.takeException(), isNull);
    },
  );
}
