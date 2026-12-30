import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoIcons;
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart' show FontLoader, rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:skift_app/core/auth/auth_models.dart';
import 'package:skift_app/core/auth/auth_storage.dart';
import 'package:skift_app/core/auth/skift_auth_service.dart';
import 'package:skift_app/core/models/app_ui_style.dart';
import 'package:skift_app/core/models/home_feed.dart';
import 'package:skift_app/core/models/music_style.dart';
import 'package:skift_app/core/models/navigation_bar_style.dart';
import 'package:skift_app/core/models/player_appearance.dart';
import 'package:skift_app/core/providers/skift_providers.dart';
import 'package:skift_app/core/theme/skift_theme.dart';
import 'package:skift_app/core/theme/ui_dpi_scale_scope.dart';
import 'package:skift_app/features/profile/profile_menu_sheet.dart';
import 'package:skift_app/shared/widgets/apple_x_settings.dart';
import 'package:skift_app/shared/widgets/inline_svg_icons.dart';
import 'package:skift_app/shared/widgets/skift_luxury_switch.dart';

void main() {
  setUpAll(() async {
    // Measure captions with Skift's default font instead of the test font.
    final font = FontLoader('Urbanist')
      ..addFont(rootBundle.load('assets/fonts/urbanist/Urbanist.ttf'));
    await font.load();
  });

  setUp(() {
    GoogleFonts.config.allowRuntimeFetching = false;
    SharedPreferences.setMockInitialValues(
      {'skift_app_ui_style_v1': 'apple_x'},
    );
  });

  Future<ProviderContainer> open(
    WidgetTester tester, {
    bool light = false,
    double width = 393,
    List<Override> overrides = const [],
  }) async {
    tester.view.physicalSize = Size(width, 852);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final container = ProviderContainer(overrides: overrides);
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: light
              ? SkiftTheme.light(uiStyle: AppUiStyle.appleX)
              : SkiftTheme.dark(uiStyle: AppUiStyle.appleX),
          home: const ProfileMenuSheet(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return container;
  }

  Future<void> reveal(WidgetTester tester, Finder target) async {
    await tester.scrollUntilVisible(
      target,
      280,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
  }

  test('AppleX keeps fixed defaults without overwriting saved styles',
      () async {
    SharedPreferences.setMockInitialValues({
      'skift_app_ui_style_v1': 'apple_x',
      'skift_app_color_scheme_v1': AppColorScheme.orchidLilac.id,
      'skift_minimal_color_scheme_v1': false,
      'skift_app_icon_family_v1': AppIconFamily.groove.id,
      'skift_navigation_bar_style_v1': NavigationBarStyle.classic.id,
      'skift_app_screen_size_v1': AppScreenSize.compact75.id,
      'skift_player_appearance_v1': MusicPlayerAppearance.vinylDeck.id,
    });
    final prefs = await SharedPreferences.getInstance();
    final saved = {for (final key in prefs.getKeys()) key: prefs.get(key)};
    final scope = ProviderContainer();
    addTearDown(scope.dispose);
    final controller = scope.read(appSettingsProvider.notifier);
    await controller.reloadFromStorage();
    final fixed = scope.read(appSettingsProvider);
    expect(fixed.colorScheme, AppColorScheme.sunsetPeach);
    expect(fixed.minimalColorScheme, isTrue);
    expect(fixed.navigationBarStyle, NavigationBarStyle.floatingPill);
    expect(fixed.iconFamily, AppIconFamily.aether);
    expect(fixed.screenSize, AppScreenSize.normal100);
    expect(fixed.playerAppearance, MusicPlayerAppearance.classic);
    expect(fixed.classicPlayerStyle, ClassicPlayerStyle.mixify);
    await controller.setColorScheme(AppColorScheme.emeraldGreen);
    await controller.setMinimalColorScheme(false);
    await controller.setMinimalToggleColor(MinimalFeatureColor.emberOrange);
    await controller.setNavigationBarStyle(NavigationBarStyle.classic);
    await controller.setIconFamily(AppIconFamily.studio);
    await controller.setScreenSize(AppScreenSize.compact75);
    expect(scope.read(appSettingsProvider).uiStyle, AppUiStyle.appleX);
    expect({for (final key in prefs.getKeys()) key: prefs.get(key)}, saved);
    await controller.setClassicPlayerStyle(ClassicPlayerStyle.defaultStyle);
    await controller.setPlayerAppearance(MusicPlayerAppearance.horizonNoir);
    await controller.setAppleXFontSize(AppleXFontSize.large);
    await controller.setFontFamily(AppFontFamily.bricolageGrotesque);
    await controller.reloadFromStorage();
    final customized = scope.read(appSettingsProvider);
    expect(customized.appleXFontSize, AppleXFontSize.large);
    expect(customized.screenSize, AppScreenSize.normal100);
    expect(customized.playerAppearance, MusicPlayerAppearance.horizonNoir);
    expect(customized.classicPlayerStyle, ClassicPlayerStyle.defaultStyle);
    expect(
      scope.read(appSettingsProvider).fontFamily,
      AppFontFamily.bricolageGrotesque,
    );
    await controller.setUiStyle(AppUiStyle.classic);
    final restored = scope.read(appSettingsProvider);
    expect(restored.colorScheme, AppColorScheme.orchidLilac);
    expect(restored.minimalColorScheme, isFalse);
    expect(restored.navigationBarStyle, NavigationBarStyle.classic);
    expect(restored.iconFamily, AppIconFamily.groove);
    expect(restored.screenSize, AppScreenSize.compact75);
    expect(restored.playerAppearance, MusicPlayerAppearance.vinylDeck);
    await controller.setUiStyle(AppUiStyle.appleX);
    expect(
      scope.read(appSettingsProvider).playerAppearance,
      MusicPlayerAppearance.horizonNoir,
    );
    await controller.setFontFamily(AppFontFamily.plusJakartaSans);
    await controller.setUiStyle(AppUiStyle.classic);
    expect(scope.read(appSettingsProvider).iconFamily, AppIconFamily.groove);
    expect(
      scope.read(appSettingsProvider).playerAppearance,
      MusicPlayerAppearance.vinylDeck,
    );
  });

  Future<void> checkLocked(WidgetTester tester, List<String> keys) async {
    for (final key in keys) {
      final row = find.byKey(Key(key));
      await reveal(tester, row);
      expect(
        find.descendant(
          of: row,
          matching: find.byIcon(CupertinoIcons.lock_fill),
        ),
        findsOneWidget,
      );
      final tile = tester.widget<AppleXSettingsRow>(
        find.descendant(of: row, matching: find.byType(AppleXSettingsRow)),
      );
      expect(tile.onTap, isNull);
    }
  }

  testWidgets('AppleX distinguishes the palette icon and allows font changes',
      (tester) async {
    final scope = await open(tester);
    final appearance = find.byKey(const Key('profile_appearance_item'));
    await reveal(tester, appearance);
    expect(
      find.descendant(
        of: appearance,
        matching: find.byIcon(CupertinoIcons.paintbrush_fill),
      ),
      findsOneWidget,
    );
    await tester.tap(appearance);
    await tester.pumpAndSettle();
    final palette = find.byKey(const Key('appearance_btn_palette'));
    expect(
      find.descendant(
        of: palette,
        matching: find.byIcon(CupertinoIcons.color_filter),
      ),
      findsOneWidget,
    );
    await checkLocked(
      tester,
      [
        'appearance_btn_nav',
        'appearance_btn_palette',
        'appearance_btn_icons',
      ],
    );
    await tester.tap(palette);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('appearance_sheet')), findsOneWidget);
    await tester.tap(find.byKey(const Key('appearance_btn_font')));
    await tester.pumpAndSettle();
    final choice = find.byKey(const Key('font_option_plus_jakarta_sans'));
    await reveal(tester, choice);
    await tester.tap(choice);
    await tester.pumpAndSettle();
    expect(
      scope.read(appSettingsProvider).fontFamily,
      AppFontFamily.plusJakartaSans,
    );
  });

  testWidgets('AppleX allows text sizing, player layouts and personalization',
      (tester) async {
    final scope = await open(tester);
    final appearance = find.byKey(const Key('profile_appearance_item'));
    await reveal(tester, appearance);
    await tester.tap(appearance);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('appearance_btn_screen_size')), findsNothing);
    await tester.tap(find.byKey(const Key('appearance_btn_font_size')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('font_size_option_110')));
    await tester.pumpAndSettle();
    expect(
      scope.read(appSettingsProvider).appleXFontSize,
      AppleXFontSize.large,
    );
    await tester.pageBack();
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('appearance_btn_player')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    const vinyl = MusicPlayerAppearance.vinylDeck;
    final option = find.byKey(Key('player_appearance_option_${vinyl.id}'));
    await tester.ensureVisible(option);
    await tester.tap(option);
    await tester.pump();
    expect(scope.read(appSettingsProvider).playerAppearance, vinyl);
    await tester.pageBack();
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('appearance_btn_player_tweaks')));
    await tester.pumpAndSettle();
    expect(find.text('Covers'), findsOneWidget);
    final clean = find.text('Clean up video titles');
    await tester.ensureVisible(clean);
    await tester.tap(clean);
    await tester.pumpAndSettle();
    expect(scope.read(musicStyleProvider).cleanTitles, isTrue);
  });

  testWidgets('App Settings search only exposes permitted AppleX options',
      (tester) async {
    await open(tester, light: true);
    final hub = find.byKey(const Key('profile_app_settings_item'));
    await reveal(tester, hub);
    await tester.tap(hub);
    await tester.pumpAndSettle();
    await checkLocked(
      tester,
      [
        'settings_section_navigation_menu_btn',
        'settings_section_color_scheme_btn',
        'settings_section_ui_icons_btn',
      ],
    );
    final field = find.byKey(const Key('app_settings_search_input'));
    for (final (query, id) in [
      ('navigation menu', 'section_navigation_menu'),
      ('palette', 'feature_color_palette'),
      ('minimal color', 'feature_minimal_color'),
      ('glass surface', 'feature_nav_styles'),
      ('ui icons', 'section_ui_icons'),
      ('groove', 'feature_icon_families'),
      ('screen size', 'section_screen_size'),
    ]) {
      await tester.enterText(field, query);
      await tester.pumpAndSettle();
      expect(find.byKey(Key('settings_search_result_$id')), findsNothing);
    }
    for (final (query, id) in [
      ('font size', 'section_font_size'),
      ('personalization', 'music_tweaks'),
      ('music player appearance', 'section_player_appearance'),
    ]) {
      await tester.enterText(field, query);
      await tester.pumpAndSettle();
      expect(find.byKey(Key('settings_search_result_$id')), findsOneWidget);
    }
    await tester.enterText(field, 'App Font');
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const Key('settings_search_result_section_app_font')),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('settings_font_selector')), findsOneWidget);
  });

  testWidgets('Signed-in AppleX settings keep account actions and navigation',
      (tester) async {
    final auth = SkiftAuthService(storage: InMemoryAuthStorage());
    final now = DateTime.utc(2026, 1, 1);
    final session = AuthSession(
      user: SkiftUser(
        id: 'apple-settings-user',
        displayName: 'Alex Rivers',
        email: 'alex@example.com',
        provider: AuthProviderType.email,
        syncMode: AccountSyncMode.cloudSynced,
        isVerified: true,
        createdAt: now,
        lastLoginAt: now,
      ),
      accessToken: 'test-session',
      signedInAt: now,
    );
    await open(
      tester,
      overrides: [
        authServiceProvider.overrideWithValue(auth),
        authProvider.overrideWith(
          (ref) => AuthController(
            auth,
            initialSession: session,
            autoHydrate: false,
          ),
        ),
      ],
    );
    for (final action in ['qr', 'cloud_sync', 'security']) {
      final quick = find.byKey(Key('profile_quick_${action}_button'));
      expect(
        find.descendant(of: quick, matching: find.byType(AppleXSettingsIcon)),
        findsOneWidget,
      );
    }
    await tester.tap(find.byKey(const Key('profile_account_settings_button')));
    await tester.pumpAndSettle();
    expect(find.byType(AppleXSettingsHeader), findsOneWidget);
    final email = find.byKey(const Key('account_change_email_row'));
    await reveal(tester, email);
    expect(
      find.descendant(
        of: email,
        matching: find.byIcon(CupertinoIcons.envelope_fill),
      ),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const Key('account_settings_close_button')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('profile_menu_sheet')), findsOneWidget);
  });

  testWidgets('AppleX uses deck artwork and untinted source logos',
      (tester) async {
    await open(tester);
    final deck = tester.widget<Image>(
      find.descendant(
        of: find.byKey(const Key('open_boombox_mode')),
        matching: find.byType(Image),
      ),
    );
    expect(deck.color, isNull);
    expect(
      ((deck.image as ResizeImage).imageProvider as AssetImage).assetName,
      'assets/boombox/deck.webp',
    );
    for (final (source, asset) in [
      ('ytMusic', 'assets/icons/yt_music.svg'),
      ('soundCloud', 'assets/icons/soundcloud.svg'),
    ]) {
      final logo = tester.widget<SvgPicture>(
        find.descendant(
          of: find.byKey(Key('sound_source_option_$source')),
          matching: find.byType(SvgPicture),
        ),
      );
      expect(logo.colorFilter, isNull);
      expect(
        (logo.bytesLoader as SvgStringLoader).provideSvg(null),
        kInlineSvgIcons[asset],
      );
    }
    final stats =
        tester.widget<Icon>(find.byIcon(CupertinoIcons.chart_bar_fill));
    expect(stats.color, tester.element(find.byIcon(stats.icon!)).tokens.ink);
  });

  testWidgets(
      'AppleX settings offer source selection and original Skift switches',
      (tester) async {
    final container = await open(tester);
    expect(find.byType(AppleXSettingsHeader), findsOneWidget);
    expect(find.byKey(const Key('classic_settings_header')), findsNothing);
    expect(
      find.descendant(
        of: find.byKey(const Key('apple_x_profile_avatar_pencil_badge')),
        matching: find.byIcon(CupertinoIcons.pencil),
      ),
      findsOneWidget,
    );
    expect(find.byIcon(CupertinoIcons.chart_bar_fill), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(AppleXSettingsIcon),
        matching: find.byType(DecoratedBox),
      ),
      findsNothing,
    );
    final source = find.byKey(const Key('sound_source_option_soundCloud'));
    await reveal(tester, source);
    await tester.tap(source);
    await tester.pumpAndSettle();
    expect(
      container.read(appSettingsProvider).preferredSoundSource,
      PreferredSoundSource.soundCloud,
    );
    expect(
      find.descendant(
        of: source,
        matching: find.byIcon(CupertinoIcons.check_mark),
      ),
      findsOneWidget,
    );
    final row = find.byKey(const Key('setting_reduce_motion_toggle'));
    await reveal(tester, row);
    final toggle =
        find.descendant(of: row, matching: find.byType(SkiftLuxurySwitch));
    expect(toggle, findsOneWidget);
    expect(
      find.descendant(of: row, matching: find.byType(AppleXSettingsIcon)),
      findsOneWidget,
    );
    final before = container.read(appSettingsProvider).reduceMotion;
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(container.read(appSettingsProvider).reduceMotion, !before);
    await tester.tap(find.text('Reduce Motions'));
    await tester.pumpAndSettle();
    expect(container.read(appSettingsProvider).reduceMotion, before);
  });

  testWidgets(
      'Settings search keeps AppleX icons while leaf sub-settings stay iconless',
      (tester) async {
    final container = await open(tester, light: true, width: 340);
    await tester.tap(find.byKey(const Key('profile_search_settings')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('app_settings_search_input')),
      'haptic',
    );
    await tester.pumpAndSettle();
    final result =
        find.byKey(const Key('settings_search_result_feature_haptics'));
    expect(
      find.descendant(
        of: result,
        matching: find.byIcon(CupertinoIcons.hand_raised_fill),
      ),
      findsOneWidget,
    );
    await tester.tap(result);
    await tester.pumpAndSettle();
    final row = find.byKey(const Key('settings_haptics_toggle'));
    expect(
      find.descendant(
        of: row,
        matching: find.byType(AppleXSettingsIcon),
      ),
      findsNothing,
    );
    final before = container.read(appSettingsProvider).hapticsEnabled;
    await tester.tap(
      find.descendant(of: row, matching: find.byType(SkiftLuxurySwitch)),
    );
    await tester.pumpAndSettle();
    expect(container.read(appSettingsProvider).hapticsEnabled, !before);
    await tester.tap(find.byTooltip('Close sounds and motion'));
    await tester.pumpAndSettle();
    expect(result, findsOneWidget);

    await tester.tap(find.byKey(const Key('app_settings_search_clear_btn')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('app_settings_search_cancel_btn')));
    await tester.pumpAndSettle();
    final miscBtn = find.byKey(const Key('settings_section_misc_btn'));
    await tester.dragUntilVisible(
      miscBtn,
      find.descendant(
        of: find.byKey(const Key('app_settings_sheet')),
        matching: find.byType(ListView),
      ),
      const Offset(0, -180),
    );
    await tester.pumpAndSettle();
    expect(
      find.descendant(of: miscBtn, matching: find.byType(AppleXSettingsIcon)),
      findsOneWidget,
    );
    await tester.tap(miscBtn);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('settings_page_misc')), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const Key('settings_page_misc')),
        matching: find.byType(AppleXSettingsIcon),
      ),
      findsNothing,
    );
  });

  testWidgets('Offline Mode fits on one line in both states', (tester) async {
    final container = await open(tester, width: 320);
    final offline = find.byKey(const Key('setting_offline_mode_toggle'));
    await reveal(tester, offline);
    for (final enabled in [false, true]) {
      await container
          .read(appSettingsProvider.notifier)
          .setOfflineMode(enabled);
      await tester.pumpAndSettle();
      final caption = find.descendant(
        of: offline,
        matching: find.text(
          enabled ? 'Online search is off' : 'Play local music only',
        ),
      );
      expect(tester.widget<Text>(caption).maxLines, 1);
      expect(
        tester.renderObject<RenderParagraph>(caption).didExceedMaxLines,
        isFalse,
      );
    }
  });

  testWidgets(
    'Large text keeps the AppleX settings switches and icons reachable',
    (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 1.8;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await open(tester, width: 320);
      final video = find.byKey(const Key('setting_video_mode_toggle'));
      await reveal(tester, video);
      final subtitle = tester
          .widget<AppleXSettingsRow>(
            find.descendant(
              of: video,
              matching: find.byType(AppleXSettingsRow),
            ),
          )
          .subtitle!;
      final description = tester.widget<Text>(find.text(subtitle));
      expect(description.maxLines, 1);
      expect(description.overflow, TextOverflow.ellipsis);
      await tester.longPress(find.text(subtitle));
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text(subtitle, findRichText: true), findsNWidgets(2));
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();
      expect(
        find
            .descendant(
              of: video,
              matching: find.byType(SkiftLuxurySwitch),
            )
            .hitTestable(),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: video,
          matching: find.byIcon(CupertinoIcons.video_camera_solid),
        ),
        findsOneWidget,
      );
      await reveal(tester, find.byKey(const Key('profile_about_item')));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Appearance and the nested style page keep AppleX navigation',
      (tester) async {
    await open(tester);
    final appearance = find.byKey(const Key('profile_appearance_item'));
    await reveal(tester, appearance);
    await tester.tap(appearance);
    await tester.pumpAndSettle();
    final style = find.byKey(const Key('appearance_btn_ui_style'));
    expect(
      find.descendant(of: style, matching: find.byType(AppleXSettingsIcon)),
      findsOneWidget,
    );
    await tester.tap(style);
    await tester.pumpAndSettle();
    expect(find.byType(AppleXSettingsHeader), findsOneWidget);
    expect(find.text('AppleX'), findsWidgets);
  });

  testWidgets(
      'AppleX Integrations & Widget social rows use monochrome brand SVG icons',
      (tester) async {
    await open(tester);
    final hub = find.byKey(const Key('profile_app_settings_item'));
    await reveal(tester, hub);
    await tester.tap(hub);
    await tester.pumpAndSettle();

    final settingsList = find.descendant(
      of: find.byKey(const Key('app_settings_sheet')),
      matching: find.byType(ListView),
    );

    for (final (rowKey, asset) in [
      ('settings_lastfm_row', kIntegrationLastFmIconAsset),
      ('settings_listenbrainz_row', kIntegrationListenBrainzIconAsset),
      ('settings_discord_rpc_row', kIntegrationDiscordIconAsset),
    ]) {
      final row = find.byKey(Key(rowKey));
      await tester.dragUntilVisible(row, settingsList, const Offset(0, -180));
      await tester.pumpAndSettle();
      final svg = tester.widget<SvgPicture>(
        find.descendant(of: row, matching: find.byType(SvgPicture)),
      );
      expect(
        (svg.bytesLoader as SvgStringLoader).provideSvg(null),
        kInlineSvgIcons[asset],
      );
      expect(
        svg.colorFilter,
        ColorFilter.mode(tester.element(row).tokens.ink, BlendMode.srcIn),
      );
    }
  });
}
