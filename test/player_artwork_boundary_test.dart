import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skift_app/features/player/widgets/player_artwork_boundary.dart';

void main() {
  testWidgets('nested artwork stays current across repaints and resizes',
      (tester) async {
    final key = GlobalKey();
    final color = ValueNotifier(const Color(0xffff0000));
    addTearDown(color.dispose);

    Future<void> show(double side) => tester.pumpWidget(
          MediaQuery(
            data: const MediaQueryData(devicePixelRatio: 2),
            child: Center(
              child: RepaintBoundary(
                key: key,
                child: SizedBox.square(
                  dimension: side,
                  child: PlayerArtworkBoundary(
                    child: ImageFiltered(
                      imageFilter: ui.ImageFilter.blur(
                        sigmaX: 4,
                        sigmaY: 4,
                        tileMode: TileMode.clamp,
                      ),
                      child: RepaintBoundary(
                        child: ValueListenableBuilder<Color>(
                          valueListenable: color,
                          builder: (_, value, __) => ColoredBox(color: value),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );

    Future<void> check(int width, List<int> expected) async {
      final layer =
          key.currentContext!.findRenderObject() as RenderRepaintBoundary;
      await tester.runAsync(() async {
        final image = await layer.toImage(pixelRatio: 2);
        final data = (await image.toByteData())!;
        expect(image.width, width);
        final mid = (width ~/ 2 * width + width ~/ 2) * 4;
        expect(data.buffer.asUint8List(mid, 4), orderedEquals(expected));
        image.dispose();
      });
    }

    await show(64);
    await check(128, [255, 0, 0, 255]);
    await tester.pump(const Duration(milliseconds: 16));
    await check(128, [255, 0, 0, 255]);
    color.value = const Color(0xff00ff00);
    await tester.pump();
    await check(128, [0, 255, 0, 255]);
    await show(96);
    await check(192, [0, 255, 0, 255]);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
