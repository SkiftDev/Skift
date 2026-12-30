import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:skift_app/app.dart';
import 'package:skift_app/core/auth/auth_storage.dart';
import 'package:skift_app/core/auth/skift_auth_service.dart';
import 'package:skift_app/core/models/audio_fx_state.dart';
import 'package:skift_app/core/models/home_feed.dart';
import 'package:skift_app/core/models/media_track.dart';
import 'package:skift_app/core/providers/skift_providers.dart';
import 'package:skift_app/core/support/buy_me_a_coffee_service.dart';
import 'package:skift_app/core/support/local_donation_channels.dart';
import 'package:skift_app/core/theme/skift_theme.dart';
import 'package:skift_app/features/profile/profile_menu_sheet.dart';
import 'package:skift_app/shared/widgets/inline_svg_icons.dart';
import 'package:skift_app/shared/widgets/jigg_icon.dart';
import 'package:material_ui/material_ui.dart';

PulseFeedData _stubFeed() {
  return const PulseFeedData(
    ytmShelves: [
      MusicShelf(
        title: 'Quick picks',
        subtitle: 'YOUTUBE MUSIC',
        tracks: [
          MediaTrack(
            id: 'ytm_test_1',
            videoId: 'vid00000001',
            title: 'Test Track One With A Very Long Title To Verify Ellipsis',
            artist: 'Test Artist',
            provider: TrackProvider.ytmusic,
            durationSec: 210,
          ),
        ],
      ),
    ],
    soundCloudTrending: [],
    serverVaultTracks: [],
    isFromLiveServer: true,
  );
}

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  group('Account & Menu full interactive audit', () {
    testWidgets(
      'Effect quick tile opens FX console cleanly when no track is playing, redundant rows are removed, and every menu button uses a unique icon',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(360, 740);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final container = ProviderContainer(
          overrides: [
            onboardingCompletedProvider.overrideWith(
              (ref) => OnboardingNotifier(initialValue: true),
            ),
            pulseFeedProvider.overrideWith((ref) async => _stubFeed()),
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

        // Open Account & Menu
        await tester.tap(find.byKey(const Key('home_profile_avatar_button')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('profile_menu_sheet')), findsOneWidget);

        // Redundant / unused items are removed from Account & Menu
        expect(find.byKey(const Key('profile_audio_fx_item')), findsNothing);
        expect(find.byKey(const Key('profile_autoeq_item')), findsNothing);
        expect(find.byKey(const Key('profile_local_vault_item')), findsNothing);
        expect(find.byKey(const Key('profile_live_radio_item')), findsNothing);
        expect(
          find.byKey(const Key('profile_listening_stats_item')),
          findsNothing,
        );
        expect(
          find.byKey(const Key('setting_minimal_color_scheme_toggle')),
          findsNothing,
        );

        // Verify every JiggIcon visible across Account & Menu has a strictly unique svgAsset
        final menuFinder = find.byKey(const Key('profile_menu_sheet'));
        final menuList = find.descendant(
          of: menuFinder,
          matching: find.byType(ListView),
        );
        final seenAssets = <String>{};
        void collectVisibleIcons() {
          for (final element in find
              .descendant(of: menuFinder, matching: find.byType(JiggIcon))
              .evaluate()) {
            final icon = element.widget as JiggIcon;
            seenAssets.add(icon.svgAsset);
          }
        }

        collectVisibleIcons();
        await tester.drag(menuList, const Offset(0, -450));
        await tester.pumpAndSettle();
        collectVisibleIcons();
        await tester.drag(menuList, const Offset(0, -450));
        await tester.pumpAndSettle();
        collectVisibleIcons();
        await tester.drag(menuList, const Offset(0, 900));
        await tester.pumpAndSettle();
        // 3 quick telemetry tiles + 13 menu rows (including Buy me a coffee & Search Genre Cards) = 16 unique SVG assets,
        // and every single one is registered in kInlineSvgIcons so hot reload renders all of them.
        expect(seenAssets.length, 16);
        expect(seenAssets.contains('assets/icons/jigg_appearance.svg'), isTrue);
        expect(seenAssets.contains('assets/icons/jigg_genre_cards.svg'), isTrue);
        expect(seenAssets.contains(kBuyMeACoffeeIconAsset), isTrue);
        for (final asset in seenAssets) {
          expect(
            kInlineSvgIcons.containsKey(asset),
            isTrue,
            reason: '$asset must be registered in kInlineSvgIcons for instant hot reload rendering',
          );
        }

        // 1. Tap EFFECT quick tile with NO track playing -> opens standalone FX Console (never blank screen!)
        await tester.tap(find.byKey(const Key('profile_stat_effect_tile')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('profile_fx_console_page')), findsOneWidget);
        expect(find.byKey(const Key('fx_console_presets_grid')), findsOneWidget);
        expect(find.byKey(const Key('fx_console_hero_card')), findsNothing);
        expect(tester.takeException(), isNull);

        // Select Underwater preset and return back to Account & Menu
        final underwaterCard =
            find.byKey(const Key('fx_console_preset_underwater'));
        await tester.dragUntilVisible(
          underwaterCard,
          find.byKey(const Key('fx_console_panel_list')),
          const Offset(0, -140),
        );
        await tester.pumpAndSettle();
        await tester.tap(underwaterCard);
        await tester.pumpAndSettle();
        expect(container.read(audioFxProvider).activeMacro, VibeMacro.underwater);

        await tester.tap(find.bySemanticsLabel('Close sound effects console'));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('profile_menu_sheet')), findsOneWidget);
        expect(find.text('Underwater'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'App Settings quality chips do not overflow on 360px, toggles wire through, and Sound Lab / Replay Intro pop the entire menu stack',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(360, 740);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final container = ProviderContainer(
          overrides: [
            onboardingCompletedProvider.overrideWith(
              (ref) => OnboardingNotifier(initialValue: true),
            ),
            pulseFeedProvider.overrideWith((ref) async => _stubFeed()),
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

        // Open Account & Menu -> App Settings
        await tester.tap(find.byKey(const Key('home_profile_avatar_button')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('profile_app_settings_item')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 380));
        expect(find.byKey(const Key('app_settings_sheet')), findsOneWidget);
        expect(tester.takeException(), isNull);

        // Open standalone Audio & Stream Quality section
        final settingsList = find.descendant(
          of: find.byKey(const Key('app_settings_sheet')),
          matching: find.byType(ListView),
        );
        final audioQualityBtn = find.byKey(
          const Key('settings_section_audio_quality_btn'),
        );
        await tester.dragUntilVisible(
          audioQualityBtn,
          settingsList,
          const Offset(0, -160),
        );
        await tester.pumpAndSettle();
        await tester.tap(audioQualityBtn);
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('settings_page_audio_quality')), findsOneWidget);

        final hiResChip = find.byKey(const Key('settings_quality_hires'));
        await tester.ensureVisible(hiResChip);
        await tester.pump(const Duration(milliseconds: 220));
        await tester.tap(hiResChip);
        await tester.pump(const Duration(milliseconds: 220));
        expect(container.read(audioFxProvider).quality, StreamQuality.hires);

        // Verify all 7 quality pills are single-line height (no text wrap onto 2 lines)
        final hiResHeight = tester.getSize(hiResChip).height;
        final lowHeight =
            tester.getSize(find.byKey(const Key('settings_quality_low'))).height;
        expect((hiResHeight - lowHeight).abs(), lessThan(2.0));

        // Activate a custom macro and tap RESET TO NORMAL
        container.read(audioFxProvider.notifier).selectMacro(VibeMacro.nightcore);
        await tester.pump(const Duration(milliseconds: 220));
        expect(find.text('Active effect: Nightcore'), findsOneWidget);
        final resetBtn = find.byKey(const Key('settings_reset_fx_button'));
        await tester.ensureVisible(resetBtn);
        await tester.pump(const Duration(milliseconds: 220));
        await tester.tap(resetBtn);
        await tester.pump(const Duration(milliseconds: 220));
        expect(container.read(audioFxProvider).activeMacro, VibeMacro.original);

        await tester.tap(find.bySemanticsLabel('Close audio quality'));
        await tester.pumpAndSettle();

        // Open standalone Playback & Transitions -> toggle Gapless
        final playbackBtn = find.byKey(
          const Key('settings_section_playback_btn'),
        );
        await tester.dragUntilVisible(
          playbackBtn,
          settingsList,
          const Offset(0, -160),
        );
        await tester.pumpAndSettle();
        await tester.tap(playbackBtn);
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('settings_page_playback')), findsOneWidget);

        final playbackList = find.descendant(
          of: find.byKey(const Key('settings_page_playback')),
          matching: find.byType(ListView),
        );
        final gaplessToggle = find.byKey(const Key('settings_gapless_toggle'));
        await tester.dragUntilVisible(
          gaplessToggle,
          playbackList,
          const Offset(0, -180),
        );
        await tester.pump(const Duration(milliseconds: 220));
        await tester.tap(gaplessToggle);
        await tester.pump(const Duration(milliseconds: 220));
        expect(container.read(appSettingsProvider).gaplessPlayback, isFalse);
        expect(
          container.read(audioControllerProvider.notifier).isGaplessPlaybackEnabled,
          isFalse,
        );

        await tester.tap(find.bySemanticsLabel('Close playback settings'));
        await tester.pumpAndSettle();

        // Open standalone Storage, Offline & Backup -> toggle Data Saver & Auto-Cache Covers
        final storageBtn = find.byKey(
          const Key('settings_section_storage_btn'),
        );
        await tester.dragUntilVisible(
          storageBtn,
          settingsList,
          const Offset(0, -160),
        );
        await tester.pumpAndSettle();
        await tester.tap(storageBtn);
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('settings_page_storage')), findsOneWidget);

        final storageList = find.descendant(
          of: find.byKey(const Key('settings_page_storage')),
          matching: find.byType(ListView),
        );
        final dataSaverToggle =
            find.byKey(const Key('settings_data_saver_toggle'));
        await tester.dragUntilVisible(
          dataSaverToggle,
          storageList,
          const Offset(0, -140),
        );
        await tester.pump(const Duration(milliseconds: 220));
        await tester.tap(dataSaverToggle);
        await tester.pump(const Duration(milliseconds: 220));
        expect(container.read(appSettingsProvider).cellularDataSaver, isTrue);
        expect(
          container
              .read(audioControllerProvider.notifier)
              .isCellularDataSaverEnabled,
          isTrue,
        );

        final autoCacheToggle =
            find.byKey(const Key('settings_auto_cache_covers_toggle'));
        await tester.dragUntilVisible(
          autoCacheToggle,
          storageList,
          const Offset(0, -140),
        );
        await tester.pump(const Duration(milliseconds: 220));
        await tester.tap(autoCacheToggle);
        await tester.pump(const Duration(milliseconds: 220));
        expect(container.read(appSettingsProvider).autoCacheCovers, isFalse);

        await tester.tap(find.bySemanticsLabel('Close storage settings'));
        await tester.pumpAndSettle();

        // Verify Music Player Appearance & Navigation Menu standalone pages open cleanly
        final playerAppearanceBtn = find.byKey(
          const Key('settings_section_player_appearance_btn'),
        );
        await tester.dragUntilVisible(
          playerAppearanceBtn,
          settingsList,
          const Offset(0, 180),
        );
        await tester.ensureVisible(playerAppearanceBtn);
        await tester.pumpAndSettle();
        await tester.tap(playerAppearanceBtn);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        expect(
          find.byKey(const Key('settings_page_player_appearance')),
          findsOneWidget,
        );
        await tester.tap(find.bySemanticsLabel('Close music player appearance'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));

        final navMenuBtn = find.byKey(
          const Key('settings_section_navigation_menu_btn'),
        );
        await tester.ensureVisible(navMenuBtn);
        await tester.tap(navMenuBtn);
        await tester.pumpAndSettle();
        expect(
          find.byKey(const Key('settings_page_navigation_menu')),
          findsOneWidget,
        );
        await tester.tap(find.bySemanticsLabel('Close navigation menu'));
        await tester.pumpAndSettle();

        // SYSTEM & BACKEND and duplicate Replay Intro Tour are removed from App Settings.
        expect(find.text('SYSTEM & BACKEND'), findsNothing);
        expect(find.byKey(const Key('settings_sound_lab_item')), findsNothing);
        expect(
          find.byKey(const Key('settings_replay_intro_item')),
          findsNothing,
        );

        // Close App Settings -> back to Account & Menu -> Replay Intro Tour is
        // hidden in normal viewing and unlocked via Redeem Access Code!
        await tester.tap(find.bySemanticsLabel('Close app settings'));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('app_settings_sheet')), findsNothing);
        expect(find.byKey(const Key('profile_menu_sheet')), findsOneWidget);

        final menuList2 = find.descendant(
          of: find.byKey(const Key('profile_menu_sheet')),
          matching: find.byType(ListView),
        );
        final accessCodeRow =
            find.byKey(const Key('profile_exclusive_code_item'));
        await tester.dragUntilVisible(
          accessCodeRow,
          menuList2,
          const Offset(0, -240),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const Key('profile_replay_intro_item')),
          findsNothing,
        );
        await tester.tap(accessCodeRow);
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('exclusive_code_page')), findsOneWidget);

        // Redeem dev access code -> Replay Intro Tour unlocks and launches cleanly!
        await tester.enterText(
          find.byKey(const Key('exclusive_code_input')),
          'LARRBI-DEV',
        );
        await tester.pump();
        await tester.tap(find.byKey(const Key('exclusive_code_submit_button')));
        await tester.pumpAndSettle();

        final replayIntroRow =
            find.byKey(const Key('profile_replay_intro_item'));
        expect(replayIntroRow, findsOneWidget);
        await tester.tap(replayIntroRow);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));

        expect(find.byKey(const Key('profile_menu_sheet')), findsNothing);
        expect(container.read(onboardingCompletedProvider), isFalse);
        expect(find.byKey(const Key('intro_skift_logo')), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'Sleep Timer, About, redesigned Appearance selector, and Liked Music fallback all work cleanly',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(360, 740);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final container = ProviderContainer();
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: SkiftTheme.light(),
              home: const ProfileMenuSheet(),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        final menuList = find.descendant(
          of: find.byKey(const Key('profile_menu_sheet')),
          matching: find.byType(ListView),
        );

        // 1. Appearance page with redesigned ThemeModeSelector
        final appearanceRow = find.byKey(const Key('profile_appearance_item'));
        await tester.dragUntilVisible(
          appearanceRow,
          menuList,
          const Offset(0, -140),
        );
        await tester.pumpAndSettle();
        await tester.tap(appearanceRow);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 380));
        expect(find.byKey(const Key('appearance_sheet')), findsOneWidget);
        await tester.tap(find.byKey(const Key('appearance_btn_theme')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('settings_theme_switcher')), findsOneWidget);
        expect(find.byKey(const Key('theme_option_dark')), findsOneWidget);
        expect(find.byKey(const Key('theme_option_light')), findsOneWidget);
        expect(find.byKey(const Key('theme_option_system')), findsOneWidget);
        await tester.tap(find.byKey(const Key('theme_option_system')));
        await tester.pump(const Duration(milliseconds: 240));
        expect(container.read(themeModeProvider), ThemeMode.system);
        await tester.pageBack();
        await tester.pumpAndSettle();
        await tester.tap(find.bySemanticsLabel('Close appearance'));
        await tester.pumpAndSettle();

        // 2. Sleep Timer start + cancel (now properly under AUDIO & LIBRARY)
        final sleepRow = find.byKey(const Key('profile_sleep_timer_item'));
        await tester.dragUntilVisible(sleepRow, menuList, const Offset(0, -180));
        await tester.pumpAndSettle();
        await tester.tap(sleepRow);
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('sleep_timer_sheet')), findsOneWidget);

        await tester.tap(find.byKey(const Key('sleep_timer_preset_15')));
        await tester.pumpAndSettle();
        expect(container.read(sleepTimerProvider).isActive, isTrue);

        // Re-open Sleep Timer & turn off
        await tester.tap(sleepRow);
        await tester.pumpAndSettle();
        expect(
          find.byKey(const Key('sleep_timer_turn_off_button')),
          findsOneWidget,
        );
        await tester.tap(find.byKey(const Key('sleep_timer_turn_off_button')));
        await tester.pumpAndSettle();
        expect(container.read(sleepTimerProvider).isActive, isFalse);

        // 3. About Skift page
        final aboutRow = find.byKey(const Key('profile_about_item'));
        await tester.dragUntilVisible(aboutRow, menuList, const Offset(0, -160));
        await tester.pumpAndSettle();
        await tester.tap(aboutRow);
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('about_skift_sheet')), findsOneWidget);
        expect(find.byKey(const Key('about_skift_licenses')), findsOneWidget);
        await tester.ensureVisible(find.byKey(const Key('about_skift_close_button')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('about_skift_close_button')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('about_skift_sheet')), findsNothing);

        // 4. Liked Music fallback when onOpenLiked is null switches to Library -> Liked
        final likedRow = find.byKey(const Key('profile_liked_music_item'));
        await tester.dragUntilVisible(likedRow, menuList, const Offset(0, 180));
        await tester.pumpAndSettle();
        await tester.tap(likedRow);
        await tester.pumpAndSettle();
        expect(container.read(activeTabProvider), 1);
        expect(container.read(libraryTabProvider), LibraryTab.liked);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'Edit Display Name shows inline validation error, saves valid name, and never leaks errors into AuthScreen',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(393, 852);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final storage = InMemoryAuthStorage();
        final service = SkiftAuthService(storage: storage);
        final session = await service.signUpWithEmail(
          fullName: 'Alex Nova',
          email: 'alex@gmail.com',
          password: 'ValidPassword!99',
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              authServiceProvider.overrideWithValue(service),
              authProvider.overrideWith(
                (ref) => AuthController(
                  service,
                  initialSession: session,
                  autoHydrate: false,
                ),
              ),
            ],
            child: MaterialApp(
              theme: SkiftTheme.dark(),
              home: const ProfileMenuSheet(),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Alex Nova'), findsOneWidget);
        expect(find.text('CLOUD'), findsOneWidget);
        expect(find.byKey(const Key('profile_account_cloud_icon')), findsOneWidget);
        expect(find.text('Edit profile'), findsNothing);
        expect(find.text('Sign out'), findsNothing);

        // Open Account Settings page and edit display name
        await tester.tap(find.byKey(const Key('profile_account_settings_button')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('account_settings_page')), findsOneWidget);

        await tester.tap(find.byKey(const Key('account_edit_name_row')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('profile_edit_name_sheet')), findsOneWidget);

        // Enter invalid single-char name -> shows inline error, stays open
        await tester.enterText(
          find.byKey(const Key('profile_edit_name_field')),
          'A',
        );
        await tester.tap(find.byKey(const Key('profile_edit_name_save')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('profile_edit_name_error')), findsOneWidget);
        expect(find.byKey(const Key('profile_edit_name_sheet')), findsOneWidget);

        // Enter valid name -> saves & closes cleanly
        await tester.enterText(
          find.byKey(const Key('profile_edit_name_field')),
          'Nova Echo',
        );
        await tester.tap(find.byKey(const Key('profile_edit_name_save')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('profile_edit_name_sheet')), findsNothing);
        expect(find.text('Nova Echo'), findsWidgets);

        // Sign out from Account Settings and open Sign In -> zero stale error/info banners
        await tester.scrollUntilVisible(
          find.byKey(const Key('account_sign_out_button')),
          300,
          scrollable: find.descendant(
            of: find.byKey(const Key('account_settings_scroll_view')),
            matching: find.byType(Scrollable),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('account_sign_out_button')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('profile_sign_in_button')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
        expect(find.byKey(const Key('auth_error_banner')), findsNothing);
        expect(find.byKey(const Key('auth_info_banner')), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'Buy me a coffee entry renders upgraded full-color SVG badge, opens sheet with bmc-full-logo.svg, updates presets, and invokes launch/copy/share actions',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(360, 740);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        String? launchedUrl;
        String? copiedText;
        String? sharedText;

        final testService = BuyMeACoffeeService(
          baseUrl: 'https://buymeacoffee.com/skift',
          urlLauncher: (url) async {
            launchedUrl = url;
            return true;
          },
          clipboardWriter: (text) async {
            copiedText = text;
          },
          shareInvoker: ({
            required String text,
            required String subject,
            required String title,
          }) async {
            sharedText = text;
            return true;
          },
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              buyMeACoffeeServiceProvider.overrideWithValue(testService),
            ],
            child: MaterialApp(
              theme: SkiftTheme.dark(),
              home: const ProfileMenuSheet(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final menuList = find.descendant(
          of: find.byKey(const Key('profile_menu_sheet')),
          matching: find.byType(ListView),
        );
        final bmcRow = find.byKey(const Key('profile_buy_me_a_coffee_item'));
        await tester.dragUntilVisible(
          bmcRow,
          menuList,
          const Offset(0, -220),
        );
        await tester.pumpAndSettle();
        expect(bmcRow, findsOneWidget);

        // Verify the row's JiggIcon preserves the full-color upgraded SVG badge
        final rowIcon = tester.widget<JiggIcon>(
          find.descendant(of: bmcRow, matching: find.byType(JiggIcon)),
        );
        expect(rowIcon.svgAsset, kBuyMeACoffeeIconAsset);
        expect(rowIcon.preserveColors, isTrue);

        // Open Buy me a coffee page
        await tester.tap(bmcRow);
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('buy_me_a_coffee_sheet')), findsOneWidget);
        expect(find.byKey(const Key('bmc_full_logo_svg')), findsOneWidget);
        expect(find.byKey(const Key('bmc_hero_cup_icon')), findsOneWidget);
        expect(find.byKey(const Key('support_mode_php')), findsNothing);
        expect(find.byKey(const Key('bmc_switch_to_php_cta')), findsNothing);
        expect(find.text('Donate ₱1+ (PH)'), findsNothing);
        expect(find.text('Under \$5? Donate from ₱1 (PH)'), findsNothing);
        expect(
          tester.widget<SvgPicture>(find.byKey(const Key('bmc_full_logo_svg'))),
          isNotNull,
        );
        expect(find.text('3 coffees · ~\$15'), findsOneWidget);

        // Switch preset to 5 Coffees and increment to 6
        await tester.tap(find.byKey(const Key('bmc_preset_5')));
        await tester.pumpAndSettle();
        expect(find.text('5 coffees · ~\$25'), findsOneWidget);

        await tester.tap(find.byKey(const Key('bmc_increment_button')));
        await tester.pumpAndSettle();
        expect(find.text('6 coffees · ~\$30'), findsOneWidget);

        // Switch preset to 1 Coffee
        await tester.tap(find.byKey(const Key('bmc_preset_1')));
        await tester.pumpAndSettle();
        expect(find.text('1 coffee · ~\$5'), findsOneWidget);

        // Tap primary CTA -> launches external browser URL and shows status banner
        final bmcList = find.descendant(
          of: find.byKey(const Key('buy_me_a_coffee_sheet')),
          matching: find.byType(ListView),
        );
        final openBtn = find.byKey(const Key('bmc_open_page_button'));
        await tester.dragUntilVisible(openBtn, bmcList, const Offset(0, -140));
        await tester.pumpAndSettle();
        await tester.tap(openBtn);
        await tester.pumpAndSettle();
        expect(launchedUrl, 'https://buymeacoffee.com/skift');
        expect(find.byKey(const Key('bmc_status_banner')), findsOneWidget);

        // Tap Copy link and Share buttons
        await tester.tap(find.byKey(const Key('bmc_copy_link_button')));
        await tester.pumpAndSettle();
        expect(copiedText, 'https://buymeacoffee.com/skift');

        await tester.tap(find.byKey(const Key('bmc_share_link_button')));
        await tester.pumpAndSettle();
        expect(sharedText, contains('https://buymeacoffee.com/skift'));

        // Close sheet cleanly back to Account & Menu
        await tester.tap(find.byKey(const Key('bmc_close_button')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('buy_me_a_coffee_sheet')), findsNothing);
        expect(find.byKey(const Key('profile_menu_sheet')), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    test(
      'BuyMeACoffeeService validates URLs, clamps coffee counts, and falls back to clipboard when native browser launch is unavailable',
      () async {
        expect(BuyMeACoffeeService.clampCoffeeCount(0), 1);
        expect(BuyMeACoffeeService.clampCoffeeCount(99), 20);
        expect(BuyMeACoffeeService.estimatedUsdTotal(3), 15);
        expect(
          BuyMeACoffeeService.parseValidUrl('javascript:alert(1)'),
          isNull,
        );
        expect(
          BuyMeACoffeeService.parseValidUrl('https://buymeacoffee.com/skift'),
          isNotNull,
        );

        String? fallbackCopied;
        final fallbackService = BuyMeACoffeeService(
          baseUrl: 'https://buymeacoffee.com/skift',
          urlLauncher: (_) async => throw MissingPluginException(),
          clipboardWriter: (text) async => fallbackCopied = text,
        );
        final res = await fallbackService.openSupportPage(cups: 2);
        expect(res.outcome, BuyMeACoffeeOutcome.copiedToClipboard);
        expect(fallbackCopied, 'https://buymeacoffee.com/skift');

        const badService = BuyMeACoffeeService(baseUrl: 'ftp://invalid.host');
        final badRes = await badService.openSupportPage();
        expect(badRes.outcome, BuyMeACoffeeOutcome.invalidUrl);
        expect(badRes.isSuccess, isFalse);
      },
    );

    test(
      'LocalDonationConfig validates ₱1 minimum, formats PHP amounts, and includes all 3 PH channels',
      () {
        expect(LocalDonationConfig.channels.length, 3);
        expect(LocalDonationConfig.validatePhpInput('').isValid, isFalse);
        expect(LocalDonationConfig.validatePhpInput('0').isValid, isFalse);
        expect(LocalDonationConfig.validatePhpInput('0.99').isValid, isFalse);
        expect(LocalDonationConfig.validatePhpInput('1').isValid, isTrue);
        expect(LocalDonationConfig.validatePhpInput('1').amount, 1.0);
        expect(LocalDonationConfig.validatePhpInput('125.50').amount, 125.5);
        expect(
          LocalDonationConfig.validatePhpInput('999999').isValid,
          isFalse,
        );
        expect(LocalDonationConfig.formatPhp(1), '₱1');
        expect(LocalDonationConfig.formatPhp(1250), '₱1,250');
        expect(LocalDonationConfig.formatPhp(12.5), '₱12.50');
        expect(kInlineSvgIcons.containsKey(kGcashLogoAsset), isTrue);
        expect(kInlineSvgIcons.containsKey(kGcashIconAsset), isTrue);
        expect(kInlineSvgIcons.containsKey(kMayaLogoAsset), isTrue);
        expect(kInlineSvgIcons.containsKey(kMayaIconAsset), isTrue);
        expect(kInlineSvgIcons.containsKey(kBankTransferIconAsset), isTrue);
      },
    );
  });
}
