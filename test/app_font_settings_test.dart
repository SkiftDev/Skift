import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:skift_app/app.dart';
import 'package:skift_app/core/cloud/skift_cloud_sync_service.dart';
import 'package:skift_app/core/config/app_config.dart';
import 'package:skift_app/core/models/home_feed.dart';
import 'package:skift_app/core/models/music_style.dart';
import 'package:skift_app/core/theme/ui_dpi_scale_scope.dart';
import 'package:skift_app/core/providers/skift_providers.dart';
import 'package:skift_app/core/theme/skift_theme.dart';
import 'package:skift_app/features/profile/profile_menu_sheet.dart';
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
    'AppFontFamily defaults to Urbanist, parses stored ids, and AppSettingsNotifier persists selections',
    () async {
      expect(
        AppFontFamily.fromId('plus_jakarta_sans'),
        AppFontFamily.plusJakartaSans,
      );
      expect(
        AppFontFamily.fromId('bricolage_grotesque'),
        AppFontFamily.bricolageGrotesque,
      );
      expect(
        AppFontFamily.fromId('urbanist'),
        AppFontFamily.urbanist,
      );
      expect(
        AppFontFamily.fromId('unknown_font'),
        AppFontFamily.urbanist,
      );
      expect(AppFontFamily.fromId('lufga'), AppFontFamily.urbanist);
      expect(AppFontFamily.fromId(null), AppFontFamily.urbanist);

      final ctrl = AppSettingsNotifier();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(ctrl.state.fontFamily, AppFontFamily.urbanist);

      await ctrl.setFontFamily(AppFontFamily.plusJakartaSans);
      expect(ctrl.state.fontFamily, AppFontFamily.plusJakartaSans);

      await ctrl.setFontFamily(AppFontFamily.bricolageGrotesque);
      expect(ctrl.state.fontFamily, AppFontFamily.bricolageGrotesque);

      final hydrated = AppSettingsNotifier();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(hydrated.state.fontFamily, AppFontFamily.bricolageGrotesque);

      final syncService = SkiftCloudSyncService(
        config: SkiftAppConfig.initial(),
      );
      final snapshot = await syncService.readLocalSnapshot();
      final syncedSettings =
          snapshot.preferences['app_settings'] as Map<String, dynamic>?;
      expect(syncedSettings?['fontFamily'], 'bricolage_grotesque');

      ctrl.dispose();
      hydrated.dispose();
    },
  );

  testWidgets('AppleX changes text size live while protecting main tab styling',
      (tester) async {
    SharedPreferences.setMockInitialValues({
      'skift_app_ui_style_v1': 'apple_x',
      'skift_reduce_motion_v1': true,
    });
    tester.view.physicalSize = const Size(1080, 2240);
    tester.view.devicePixelRatio = 3;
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
      UncontrolledProviderScope(container: container, child: const SkiftApp()),
    );
    await tester.pumpAndSettle();

    final shell = find.byKey(const Key('mobile_shell'));
    final original = MediaQuery.of(tester.element(shell));
    await container.read(musicStyleProvider.notifier).save(
          const MusicStyle(titles: LetterCase.upper, monochrome: true),
        );
    await container
        .read(appSettingsProvider.notifier)
        .setAppleXFontSize(AppleXFontSize.extraLarge);
    await tester.pumpAndSettle();

    final tabs = tester.element(shell);
    final scaled = MediaQuery.of(tabs);
    expect(scaled.size, original.size);
    expect(scaled.textScaler.scale(20), closeTo(24, 0.001));
    expect(tabs.musicTitle('Test song'), 'Test song');
    expect(tabs.musicStyle.monochrome, isFalse);
    final routes = tester.element(find.byType(Navigator).first);
    expect(routes.musicTitle('Test song'), 'TEST SONG');
    expect(routes.musicStyle.monochrome, isTrue);
  });

  testWidgets(
    'SkiftApp defaults to Urbanist and updates light and dark TextTheme font families live when switching fonts',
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

      var app = tester.widget<MaterialApp>(find.byType(MaterialApp));
      expect(
        app.darkTheme!.extension<SkiftThemeTokens>()!.fontFamily,
        AppFontFamily.urbanist,
      );
      expect(
        app.theme!.extension<SkiftThemeTokens>()!.fontFamily,
        AppFontFamily.urbanist,
      );
      expect(
        app.darkTheme!.textTheme.bodyMedium?.fontFamily,
        'Urbanist',
      );
      expect(
        app.darkTheme!.textTheme.headlineMedium?.fontFamily,
        'Urbanist',
      );
      expect(
        app.theme!.textTheme.bodyMedium?.fontFamily,
        'Urbanist',
      );

      await container
          .read(appSettingsProvider.notifier)
          .setFontFamily(AppFontFamily.plusJakartaSans);
      await tester.pump(const Duration(milliseconds: 120));

      app = tester.widget<MaterialApp>(find.byType(MaterialApp));
      expect(
        app.darkTheme!.extension<SkiftThemeTokens>()!.fontFamily,
        AppFontFamily.plusJakartaSans,
      );
      expect(
        app.theme!.extension<SkiftThemeTokens>()!.fontFamily,
        AppFontFamily.plusJakartaSans,
      );
      expect(
        app.darkTheme!.textTheme.bodyMedium?.fontFamily,
        contains('PlusJakartaSans'),
      );
      expect(
        app.darkTheme!.textTheme.headlineMedium?.fontFamily,
        contains('PlusJakartaSans'),
      );
      expect(
        app.theme!.textTheme.bodyMedium?.fontFamily,
        contains('PlusJakartaSans'),
      );

      await container
          .read(appSettingsProvider.notifier)
          .setFontFamily(AppFontFamily.urbanist);
      await tester.pumpAndSettle();

      final urbanistApp = tester.widget<MaterialApp>(find.byType(MaterialApp));
      expect(
        urbanistApp.darkTheme!.extension<SkiftThemeTokens>()!.fontFamily,
        AppFontFamily.urbanist,
      );
      expect(
        urbanistApp.theme!.extension<SkiftThemeTokens>()!.fontFamily,
        AppFontFamily.urbanist,
      );
      expect(urbanistApp.darkTheme!.textTheme.bodyMedium?.fontFamily, 'Urbanist');
      expect(urbanistApp.theme!.textTheme.bodyMedium?.fontFamily, 'Urbanist');
      expect(urbanistApp.darkTheme!.textTheme.headlineMedium?.fontFamily, 'Urbanist');
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'App Settings and Appearance both expose AppFontSelector and switch between Bricolage Grotesque and Plus Jakarta Sans',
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

      // 1. Open App Settings and select Plus Jakarta Sans
      final settingsRow = find.byKey(const Key('profile_app_settings_item'));
      await tester.scrollUntilVisible(
        settingsRow,
        180,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(settingsRow);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 380));

      final settingsList = find.descendant(
        of: find.byKey(const Key('app_settings_sheet')),
        matching: find.byType(ListView),
      );
      final appFontBtn = find.byKey(const Key('settings_section_app_font_btn'));
      await tester.dragUntilVisible(
        appFontBtn,
        settingsList,
        const Offset(0, -160),
      );
      await tester.pumpAndSettle();
      await tester.tap(appFontBtn);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('settings_page_app_font')), findsOneWidget);

      final bricolageOption = find.byKey(
        const Key('font_option_bricolage_grotesque'),
      );
      final jakartaOption = find.byKey(
        const Key('font_option_plus_jakarta_sans'),
      );
      final urbanistOption = find.byKey(
        const Key('font_option_urbanist'),
      );

      await tester.ensureVisible(urbanistOption);
      await tester.pump(const Duration(milliseconds: 250));

      expect(urbanistOption, findsOneWidget);
      expect(bricolageOption, findsOneWidget);
      expect(find.text('Urbanist'), findsOneWidget);
      expect(find.text('Bricolage Grotesque'), findsOneWidget);
      expect(
        container.read(appSettingsProvider).fontFamily,
        AppFontFamily.urbanist,
      );

      await tester.tap(bricolageOption);
      await tester.pump(const Duration(milliseconds: 250));
      expect(
        container.read(appSettingsProvider).fontFamily,
        AppFontFamily.bricolageGrotesque,
      );

      final fontPageList = find.descendant(
        of: find.byKey(const Key('settings_page_app_font')),
        matching: find.byType(ListView),
      );
      await tester.dragUntilVisible(
        jakartaOption,
        fontPageList,
        const Offset(0, -120),
      );
      await tester.pump(const Duration(milliseconds: 250));
      expect(jakartaOption, findsOneWidget);
      expect(find.text('Plus Jakarta Sans'), findsOneWidget);

      await tester.tap(jakartaOption);
      await tester.pump(const Duration(milliseconds: 250));
      expect(
        container.read(appSettingsProvider).fontFamily,
        AppFontFamily.plusJakartaSans,
      );

      // Close App Font -> Close App Settings
      await tester.tap(find.bySemanticsLabel('Close app font'));
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('Close app settings'));
      await tester.pumpAndSettle();

      // 2. Open Appearance and switch back to Urbanist
      final appearanceRow = find.byKey(const Key('profile_appearance_item'));
      await tester.ensureVisible(appearanceRow);
      await tester.pumpAndSettle();
      await tester.tap(appearanceRow);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 380));

      final appearanceList = find.descendant(
        of: find.byKey(const Key('appearance_sheet')),
        matching: find.byType(ListView),
      );
      final section = find.byKey(const Key('appearance_btn_font'));
      await tester.dragUntilVisible(
        section,
        appearanceList,
        const Offset(0, -160),
      );
      await tester.pumpAndSettle();
      await tester.tap(section);
      await tester.pumpAndSettle();

      expect(urbanistOption, findsOneWidget);
      expect(bricolageOption, findsOneWidget);

      await tester.tap(urbanistOption);
      await tester.pump(const Duration(milliseconds: 250));
      expect(
        container.read(appSettingsProvider).fontFamily,
        AppFontFamily.urbanist,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Classic UI also supports 90/100/110/120% Font Size live',
      (tester) async {
    SharedPreferences.setMockInitialValues({
      'skift_app_ui_style_v1': 'classic',
      'skift_reduce_motion_v1': true,
    });
    tester.view.physicalSize = const Size(1080, 2240);
    tester.view.devicePixelRatio = 3;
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
      UncontrolledProviderScope(container: container, child: const SkiftApp()),
    );
    await tester.pumpAndSettle();

    final shell = find.byKey(const Key('mobile_shell'));
    await container
        .read(appSettingsProvider.notifier)
        .setAppleXFontSize(AppleXFontSize.large);
    await tester.pumpAndSettle();

    expect(
      container.read(appSettingsProvider).appleXFontSize,
      AppleXFontSize.large,
    );
    expect(
      MediaQuery.of(tester.element(shell)).textScaler.scale(20),
      closeTo(22, 0.001),
    );
  });
}
