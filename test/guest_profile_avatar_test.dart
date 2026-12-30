import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skift_app/core/theme/skift_theme.dart';
import 'package:skift_app/features/profile/profile_menu_sheet.dart';
import 'package:skift_app/shared/widgets/inline_svg_icons.dart';
import 'package:skift_app/shared/widgets/tyfs_widgets.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('canonical guest profile SVG asset exists and is registered inline', () {
    final assetFile = File(kGuestProfileAvatarAsset);
    expect(assetFile.existsSync(), isTrue);

    final diskSvg = assetFile.readAsStringSync();
    final inlineSvg = kInlineSvgIcons[kGuestProfileAvatarAsset];
    expect(inlineSvg?.trim(), diskSvg.trim());
    expect(diskSvg, contains('Guest Listener Orca'));
    for (final dark in [true, false]) {
      final paper = skiftGuestAvatarPaperSvg(isDark: dark);
      expect(paper, contains('Guest Listener Orca'));
      expect(paper, contains(dark ? '#FFE9C8' : '#FFFFFF'));
    }
    expect(diskSvg, contains('viewBox="0 0 128 128"'));
    expect(inlineSvg, contains('viewBox="0 0 128 128"'));
    // Ensure flutter_svg-incompatible filter tags are never introduced.
    expect(diskSvg, isNot(contains('<filter')));
    expect(inlineSvg, isNot(contains('<filter')));
  });

  testWidgets(
    'TyfsAvatarBadge renders guest SVG avatar by default across themes and sizes',
    (WidgetTester tester) async {
      for (final theme in [SkiftTheme.dark(), SkiftTheme.light()]) {
        await tester.pumpWidget(
          MaterialApp(
            theme: theme,
            home: const Scaffold(
              body: Row(
                children: [
                  TyfsAvatarBadge(key: Key('guest_home_compact'), size: 26.6),
                  TyfsAvatarBadge(key: Key('guest_52'), size: 52),
                  TyfsAvatarBadge(
                    key: Key('monogram_40'),
                    size: 40,
                    initials: 'AB',
                  ),
                ],
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(
          tester.getSize(find.byKey(const Key('guest_home_compact'))),
          const Size(26.6, 26.6),
        );
        expect(
          find.descendant(
            of: find.byKey(const Key('guest_home_compact')),
            matching: find.byType(SvgPicture),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: find.byKey(const Key('guest_52')),
            matching: find.byType(SvgPicture),
          ),
          findsOneWidget,
        );
        final ring = tester.widget<Container>(
          find.descendant(
            of: find.byKey(const Key('guest_home_compact')),
            matching: find.byType(Container),
          ).first,
        );
        final decoration = ring.decoration! as BoxDecoration;
        expect(decoration.color, SkiftPalette.brandCream);
        expect(decoration.gradient, isNull);
        expect(find.text('LB'), findsNothing);
        expect(
          find.descendant(
            of: find.byKey(const Key('monogram_40')),
            matching: find.text('AB'),
          ),
          findsOneWidget,
        );
      }
    },
  );

  testWidgets(
    'TyfsAvatarBadge loads bundled guest_profile_avatar.svg asset directly',
    (WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: SkiftTheme.dark(),
          home: Scaffold(
            body: Center(
              child: SvgPicture.asset(
                kGuestProfileAvatarAsset,
                width: 64,
                height: 64,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.byType(SvgPicture), findsOneWidget);
    },
  );

  testWidgets(
    'ProfileMenuSheet displays Guest Listener with SVG profile avatar',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(393, 852);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: SkiftTheme.dark(),
            home: ProfileMenuSheet(onOpenLiked: () {}),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('Guest Listener'), findsOneWidget);
      expect(find.text('LB'), findsNothing);
      final avatar = find.descendant(
        of: find.byKey(const Key('profile_menu_sheet')),
        matching: find.byType(TyfsAvatarBadge),
      );
      expect(avatar, findsOneWidget);
      expect(
        find.descendant(of: avatar, matching: find.byType(SvgPicture)),
        findsOneWidget,
      );
    },
  );
}
