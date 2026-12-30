import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:skift_app/features/pulse/widgets/home_card_burst.dart';

Widget grid({
  bool reduced = false,
  bool systemReduced = false,
  bool visible = true,
  int load = 0,
  int columns = 3,
  int firstTrackIndex = 0,
  VoidCallback? onTap,
}) {
  return MediaQuery(
    data: MediaQueryData(disableAnimations: systemReduced),
    child: Directionality(
      textDirection: TextDirection.ltr,
      child: TickerMode(
        enabled: visible,
        child: Center(
          child: SizedBox.square(
            dimension: 304,
            child: HomeCardBurst(
              load: load,
              reduceMotion: reduced,
              child: HomeCardGrid(
                columns: columns,
                firstTrackIndex: firstTrackIndex,
                gap: 8,
                children: List.generate(
                    columns * 3,
                    (i) => GestureDetector(
                          key: ValueKey(i),
                          onTap: onTap,
                          child: const ColoredBox(color: Colors.blue),
                        )),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

void main() {
  double alpha(WidgetTester tester, int index) {
    final card = find.byKey(ValueKey(index));
    expect(card, findsOneWidget);
    final opacity = find.ancestor(of: card, matching: find.byType(Opacity));
    return opacity.evaluate().isEmpty
        ? 1
        : tester.widget<Opacity>(opacity).opacity;
  }

  testWidgets(
      'Distance stagger, sharp artwork, spring overshoot and final hit targets',
      (tester) async {
    var taps = 0;
    await tester.pumpWidget(grid(onTap: () => taps++));
    await tester.pump();
    expect(alpha(tester, 0), 0);
    await tester.pump(const Duration(milliseconds: 100));
    expect(alpha(tester, 0), inExclusiveRange(0, 1));
    expect(alpha(tester, 1), 0);
    expect(find.byType(CustomPaint), findsNothing);
    expect(find.byType(ImageFiltered), findsNothing);
    expect(find.byType(ColorFiltered), findsNothing);
    final width = tester.getRect(find.byKey(const ValueKey(0))).width;
    expect(width, inExclusiveRange(80, 96));
    await tester.pump(const Duration(milliseconds: 85));
    expect(alpha(tester, 1), greaterThan(0));
    expect(alpha(tester, 3), greaterThan(0));
    expect(alpha(tester, 4), 0);
    await tester.pump(const Duration(milliseconds: 105));
    expect(alpha(tester, 4), greaterThan(0));
    expect(alpha(tester, 8), 0);
    expect(tester.getRect(find.byKey(const ValueKey(0))).width,
        inExclusiveRange(96, 98));
    await tester.pump(const Duration(milliseconds: 160));
    expect(alpha(tester, 8), greaterThan(0));
    await tester.pumpAndSettle();
    expect(alpha(tester, 0), 1);
    expect(find.byType(ImageFiltered), findsNothing);
    expect(tester.getRect(find.byKey(const ValueKey(0))).width, 96);
    await tester.tap(find.byKey(const ValueKey(0)));
    expect(taps, 1);
  });

  testWidgets('Waits behind splash, ignores rebuilds and replays on reload',
      (tester) async {
    await tester.pumpWidget(grid(visible: false));
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpWidget(grid());
    await tester.pump();
    expect(alpha(tester, 0), 0);
    await tester.pumpAndSettle();
    await tester.pumpWidget(grid());
    expect(alpha(tester, 0), 1);
    await tester.pumpWidget(grid(load: 1));
    expect(alpha(tester, 0), 0);
    await tester.pumpAndSettle();
    expect(alpha(tester, 0), 1);
  });

  testWidgets('Both reduced motion settings bypass the burst', (tester) async {
    await tester.pumpWidget(grid(reduced: true));
    expect(alpha(tester, 0), 1);
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(grid(systemReduced: true, load: 1));
    expect(alpha(tester, 0), 1);
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('Two-column grid starts at first track after Liked Songs',
      (tester) async {
    await tester.pumpWidget(grid(columns: 2, firstTrackIndex: 1));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(alpha(tester, 1), greaterThan(0));
    expect(alpha(tester, 3), 0);
    await tester.pump(const Duration(milliseconds: 85));
    expect(alpha(tester, 3), greaterThan(0));
    expect(alpha(tester, 0), 0);
    await tester.pumpAndSettle();
  });
}
