import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skift_app/features/pulse/widgets/home_refresh_indicator.dart';

void main() {
  for (final offline in [false, true]) {
    testWidgets('Home pull, refresh and dismiss (offline: $offline)',
        (tester) async {
      final pending = Completer<void>();
      var calls = 0;
      await tester.pumpWidget(
        MaterialApp(
          theme: offline ? ThemeData.dark() : ThemeData.light(),
          home: Scaffold(
            body: SizedBox(
              width: 360,
              height: 480,
              child: HomeRefreshIndicator(
                offline: offline,
                reduceMotion: offline,
                onRefresh: () {
                  calls++;
                  return pending.future;
                },
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(
                    parent: ClampingScrollPhysics(),
                  ),
                  children: const [SizedBox(height: 480)],
                ),
              ),
            ),
          ),
        ),
      );
      final start = tester.getCenter(find.byType(ListView));
      final origin = tester.getTopLeft(find.byType(ListView));
      final wheel = find.byKey(const Key('home_refresh_spokes'));
      final short = await tester.startGesture(start);
      await short.moveBy(const Offset(0, 28));
      await short.moveBy(const Offset(0, 20));
      await tester.pump();
      expect(find.bySemanticsLabel('Pull to refresh'), findsOneWidget);
      expect(find.byIcon(Icons.arrow_downward_rounded), findsOneWidget);
      expect(wheel, findsNothing);
      await short.up();
      await tester.pump();
      expect(wheel, findsNothing);
      await tester.pumpAndSettle();
      expect(calls, 0);
      expect(find.bySemanticsLabel('Pull to refresh'), findsNothing);
      final pull = await tester.startGesture(start);
      await pull.moveBy(const Offset(0, 30));
      // The full pull is 25% of 480, so 60 is exactly halfway.
      await pull.moveBy(const Offset(0, 30));
      await tester.pump();
      expect(find.byIcon(Icons.arrow_downward_rounded), findsOneWidget);
      await pull.moveBy(const Offset(0, 1));
      await tester.pump();
      expect(find.byIcon(Icons.arrow_upward_rounded), findsOneWidget);
      expect(wheel, findsNothing);
      await pull.moveBy(const Offset(0, 99));
      await tester.pump();
      expect(find.bySemanticsLabel('Release to refresh'), findsOneWidget);
      expect(find.byIcon(Icons.arrow_upward_rounded), findsOneWidget);
      expect(wheel, findsNothing);
      expect(calls, 0);
      await pull.up();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 280));
      expect(calls, 1);
      expect(tester.getTopLeft(find.byType(ListView)).dy, origin.dy + 54);
      expect(find.byType(Text), findsNothing);
      expect(
        find.bySemanticsLabel(offline ? 'Scanning library' : 'Refreshing'),
        findsOneWidget,
      );
      expect(find.byIcon(Icons.arrow_upward_rounded), findsNothing);
      expect(wheel, findsOneWidget);
      final color = offline ? const Color(0xFFFFE9C8) : Colors.black;
      final strokes = paints;
      for (var i = 0; i < 13; i++) {
        strokes.line(
          p1: const Offset(0, -8.8),
          p2: const Offset(0, -12.16),
          strokeWidth: (Paint()..strokeWidth = .8).strokeWidth,
          color: color,
        );
      }
      expect(wheel, strokes);
      expect(wheel, paintsExactlyCountTimes(#drawLine, 13));
      double angle() {
        late double value;
        expect(
            wheel,
            paints
              ..something((method, args) {
                if (method != #rotate) return false;
                value = args.first as double;
                return true;
              }));
        return value;
      }

      final before = angle();
      await tester.pump(const Duration(milliseconds: 40));
      expect(angle() - before, closeTo(offline ? 0 : .15708, .00001));
      pending.complete();
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(find.byType(ListView)), origin);
      expect(
        find.bySemanticsLabel(offline ? 'Scanning library' : 'Refreshing'),
        findsNothing,
      );
    });
  }
}
