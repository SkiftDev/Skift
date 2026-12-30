import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skift_app/features/explore/widgets/library_icon.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('Library symbols stay monochrome and legible in both themes',
      (tester) async {
    final key = GlobalKey();
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Center(
          child: RepaintBoundary(
            key: key,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final dark in [false, true])
                  Theme(
                    data: dark ? ThemeData.dark() : ThemeData.light(),
                    child: ColoredBox(
                      color: dark ? Colors.black : Colors.white,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          for (final glyph in LibraryGlyph.values)
                            LibraryIcon(glyph, size: 64),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final boundary =
        key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    await tester.runAsync(() async {
      final image = await boundary.toImage();
      final data =
          (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
      for (final glyph in LibraryGlyph.values) {
        for (final dark in [false, true]) {
          var ink = 0;
          for (var y = 0; y < 64; y++) {
            for (var x = 0; x < 64; x++) {
              final i =
                  ((y + (dark ? 64 : 0)) * image.width + glyph.index * 64 + x) *
                      4;
              final value = data.getUint8(i);
              if (value != data.getUint8(i + 1) ||
                  value != data.getUint8(i + 2)) {
                fail('Unexpected color in $glyph');
              }
              if (dark ? value > 128 : value < 128) ink++;
            }
          }
          expect(ink, inInclusiveRange(150, 1600), reason: glyph.name);
        }
      }
      image.dispose();
    });
  });
}
