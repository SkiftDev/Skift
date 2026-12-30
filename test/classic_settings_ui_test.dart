import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skift_app/core/theme/skift_theme.dart';
import 'package:skift_app/features/profile/profile_menu_sheet.dart';
import 'package:skift_app/shared/widgets/classic_settings_icons.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('Settings shortcut opens search ready to type', (tester) async {
    tester.view.physicalSize = const Size(360, 780);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: SkiftTheme.dark(),
          home: const ProfileMenuSheet(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('profile_search_settings')));
    await tester.pumpAndSettle();
    final input = find.byKey(const Key('app_settings_search_input'));
    final field = tester.widget<TextField>(input);
    expect(field.focusNode!.hasFocus, isTrue);
    await tester.enterText(input, 'total duration');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('app_settings_search_clear_btn')));
    await tester.pumpAndSettle();
    expect(field.controller!.text, isEmpty);
    expect(field.focusNode!.hasFocus, isTrue);
    await tester.tap(find.byKey(const Key('app_settings_search_cancel_btn')));
    await tester.pumpAndSettle();
    expect(field.focusNode!.hasFocus, isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'Classic UI Settings & sub-pages use monoline reference icons, high-contrast light mode ink, and zero sub-texts without overflow',
    (tester) async {
      tester.view.physicalSize = const Size(360, 780);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      Future<void> verifyMode({
        required ThemeData theme,
        required Color expectedIconColor,
      }) async {
        await tester.pumpWidget(
          ProviderScope(
            key: ValueKey<Brightness>(theme.brightness),
            child: MaterialApp(
              theme: theme,
              home: const ProfileMenuSheet(),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        // Scroll to Preferences group and verify monoline icons + zero sub-texts.
        final menuList = find.descendant(
          of: find.byKey(const Key('profile_menu_sheet')),
          matching: find.byType(ListView),
        );
        final appearanceItem =
            find.byKey(const Key('profile_appearance_item'));
        await tester.dragUntilVisible(
          appearanceItem,
          menuList,
          const Offset(0, -140),
        );
        await tester.pumpAndSettle();

        final appearanceSvg = tester.widget<SvgPicture>(
          find
              .descendant(
                of: appearanceItem,
                matching: find.byType(SvgPicture),
              )
              .first,
        );
        expect(
          (appearanceSvg.bytesLoader as SvgStringLoader).provideSvg(null),
          ClassicSettingsIcons.paintbrush,
        );
        expect(
          appearanceSvg.colorFilter,
          ColorFilter.mode(expectedIconColor, BlendMode.srcIn),
        );
        expect(find.text('Play tactile sound on icon clicks'), findsNothing);
        expect(find.text('Playful spring animations active'), findsNothing);
        expect(
          find.text('Play device music only & disable online search'),
          findsNothing,
        );

        // Open App Settings -> verify sub-section rows & sub-feature toggles.
        final appSettingsItem =
            find.byKey(const Key('profile_app_settings_item'));
        await tester.dragUntilVisible(
          appSettingsItem,
          menuList,
          const Offset(0, -140),
        );
        await tester.pumpAndSettle();
        await tester.tap(appSettingsItem);
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('app_settings_sheet')), findsOneWidget);
        expect(tester.takeException(), isNull);

        final settingsList = find.descendant(
          of: find.byKey(const Key('app_settings_sheet')),
          matching: find.byType(ListView),
        );
        final playbackBtn =
            find.byKey(const Key('settings_section_playback_btn'));
        await tester.dragUntilVisible(
          playbackBtn,
          settingsList,
          const Offset(0, -160),
        );
        await tester.pumpAndSettle();

        final playbackSvg = tester.widget<SvgPicture>(
          find
              .descendant(
                of: playbackBtn,
                matching: find.byType(SvgPicture),
              )
              .first,
        );
        expect(
          (playbackSvg.bytesLoader as SvgStringLoader).provideSvg(null),
          ClassicSettingsIcons.playCircle,
        );
        expect(
          playbackSvg.colorFilter,
          ColorFilter.mode(expectedIconColor, BlendMode.srcIn),
        );

        // Open Playback & Transitions sub-page -> leaf toggles stay iconless.
        await tester.tap(playbackBtn);
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('settings_page_playback')), findsOneWidget);
        final carDapToggle =
            find.byKey(const Key('settings_sheet_car_dap_mode_toggle'));
        expect(
          find.descendant(of: carDapToggle, matching: find.byType(SvgPicture)),
          findsNothing,
        );
        expect(tester.takeException(), isNull);

        await tester.tap(find.byIcon(Icons.arrow_back_rounded));
        await tester.pumpAndSettle();

        // Open Miscellaneous sub-page -> leaf toggles stay iconless and show subtitles.
        final miscBtn = find.byKey(const Key('settings_section_misc_btn'));
        await tester.dragUntilVisible(
          miscBtn,
          settingsList,
          const Offset(0, -160),
        );
        await tester.pumpAndSettle();
        await tester.tap(miscBtn);
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('settings_page_misc')), findsOneWidget);
        final keepAwake =
            find.byKey(const Key('settings_misc_keep_screen_on_toggle'));
        expect(
          find.descendant(of: keepAwake, matching: find.byType(SvgPicture)),
          findsNothing,
        );
        expect(
          find.text(
            'Prevent display from dimming while Now Playing is open',
          ),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      }

      // 1. Dark Mode verification
      await verifyMode(
        theme: SkiftTheme.dark(),
        expectedIconColor: const Color(0xFFEAEAEF),
      );

      // 2. Light Mode verification (high-contrast charcoal icons, crisp white cards)
      await verifyMode(
        theme: SkiftTheme.light(),
        expectedIconColor: const Color(0xFF141418),
      );
    },
  );
}
