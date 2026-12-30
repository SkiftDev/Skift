import 'dart:io';

import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skift_app/shared/widgets/inline_svg_icons.dart';
import 'package:skift_app/shared/widgets/tyfs_icons.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('tyfs_play.svg and tyfs_pause.svg assets stay 1:1 with kInlineSvgIcons', () {
    for (final assetPath in const [kTyfsPlayIconAsset, kTyfsPauseIconAsset]) {
      final inline = kInlineSvgIcons[assetPath];
      expect(inline, isNotNull, reason: 'Missing inline SVG for $assetPath');
      expect(inline, contains('<svg'));
      expect(inline, contains('viewBox="0 0 24 24"'));

      final file = File(assetPath);
      expect(
        file.existsSync(),
        isTrue,
        reason: 'Expected canonical SVG asset at $assetPath',
      );
      expect(file.readAsStringSync().trim(), equals(inline!.trim()));
    }
  });

  testWidgets('TyfsIcon renders SVG for play and pause across all app sizes', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Row(
            children: [
              TyfsIcon(TyfsIconGlyph.play, size: 11, color: Colors.black),
              TyfsIcon(TyfsIconGlyph.play, size: 13.5, color: Colors.white),
              TyfsIcon(TyfsIconGlyph.play, size: 16, color: Colors.black),
              TyfsIcon(TyfsIconGlyph.play, size: 18, color: Colors.black),
              TyfsIcon(TyfsIconGlyph.pause, size: 18, color: Colors.black),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(SvgPicture), findsNWidgets(5));
    expect(
      find.byWidgetPredicate((w) => w is TyfsIcon && w.glyph == TyfsIconGlyph.play),
      findsNWidgets(4),
    );
    expect(
      find.byWidgetPredicate((w) => w is TyfsIcon && w.glyph == TyfsIconGlyph.pause),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });
}
