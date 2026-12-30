import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:skift_app/shared/widgets/minx_m3e_player_kit.dart';
import 'package:skift_app/shared/widgets/skift_floating_more_modal.dart';

void main() {
  for (final player in [true, false]) {
    testWidgets(
        'Glass stays frosted throughout entry and dismissal (player: $player)',
        (tester) async {
      final key = GlobalKey();
      final navigator = GlobalKey<NavigatorState>();
      await tester.pumpWidget(RepaintBoundary(
        key: key,
        child: MaterialApp(
          navigatorKey: navigator,
          home: const Row(children: [
            Expanded(
                child:
                    ColoredBox(color: Colors.black, child: SizedBox.expand())),
            Expanded(
                child:
                    ColoredBox(color: Colors.white, child: SizedBox.expand())),
          ]),
        ),
      ));
      // A sharp vertical edge crosses the center of the empty glass panel.
      // Compare two pixels four logical pixels apart on opposite sides.
      Future<int> contrast() async {
        final boundary =
            key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        final result = await tester.runAsync(() async {
          final image = await boundary.toImage();
          final data =
              await image.toByteData(format: ui.ImageByteFormat.rawRgba);
          final center =
              (image.height ~/ 2 * image.width + image.width ~/ 2) * 4;
          image.dispose();
          return (data!.getUint8(center - 8) - data.getUint8(center + 8)).abs();
        });
        return result!;
      }

      expect(await contrast(), 255);
      final context = navigator.currentState!.overlay!.context;
      const modal = SkiftFloatingMoreModal(children: [SizedBox(height: 180)]);
      if (player) {
        showGeneralDialog<void>(
          context: context,
          transitionDuration: MinxM3ePlayerMotion.glassDuration,
          transitionBuilder: MinxM3ePlayerMotion.glassDialogTransition,
          pageBuilder: (_, __, ___) => const Center(child: modal),
        );
      } else {
        showSkiftFloatingMoreModal<void>(context, builder: (_) => modal);
      }
      await tester.pump();
      final panel = find.byType(SkiftFloatingMoreModal);
      double width() => tester.getRect(panel).width;
      expect(width(), 0);
      var previous = width();
      for (final ms in [16, 48, 80, 176]) {
        await tester.pump(Duration(milliseconds: ms));
        expect(width(), greaterThan(previous));
        if (ms == 16) expect(width(), lessThan(80));
        previous = width();
        expect(await contrast(), lessThan(20));
      }
      expect(width(), closeTo(296, .01));
      navigator.currentState!.pop();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      expect(await contrast(), lessThan(20));
      await tester.pumpAndSettle();
      expect(await contrast(), 255);
    });
  }
}
