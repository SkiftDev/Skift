import 'package:flutter_test/flutter_test.dart';
import 'package:lottie/lottie.dart';
import 'package:material_ui/material_ui.dart';
import 'package:skift_app/features/pulse/widgets/orca_shuffle.dart';

void main() {
  final mark = find.byType(OrcaWordmark);
  final flight = find.byKey(const Key('home_orca_dive'));
  Future<void> doubleTap(WidgetTester tester) async {
    await tester.tap(mark);
    await tester.pump(const Duration(milliseconds: 70));
    await tester.tap(mark);
    await tester.pump();
  }

  Widget home(
    List<String> plays, {
    bool reduced = false,
    bool hidden = false,
    bool two = false,
  }) {
    Widget card(String id) => SizedBox.square(
          key: ValueKey(id),
          dimension: 100,
          child: const ColoredBox(color: Colors.blue),
        ).orcaSong(id, () => plays.add(id));
    return MaterialApp(
      home: OrcaHome(
        reduceMotion: reduced,
        child: Column(
          children: [
            const OrcaWordmark(child: SizedBox(width: 70, height: 24)),
            const SizedBox(height: 90),
            Row(children: [if (!hidden) card('a'), if (two) card('b')]),
            Offstage(child: card('hidden')),
          ],
        ),
      ),
    );
  }

  testWidgets('Orca cancels if the landing card disappears', (tester) async {
    final plays = <String>[];
    await tester.runAsync(() => AssetLottie(orcaDiveAsset).load());
    await tester.pumpWidget(home(plays));
    await doubleTap(tester);
    await tester.pump(const Duration(milliseconds: 300));
    expect(flight, findsOneWidget);
    await tester.pumpWidget(home(plays, hidden: true));
    await tester.pumpAndSettle();
    expect(plays, isEmpty);
    expect(flight, findsNothing);
  });

  testWidgets(
    'Orca plays once at contact and ignores hidden cards and repeat taps',
    (tester) async {
      final plays = <String>[];
      await tester.runAsync(() => AssetLottie(orcaDiveAsset).load());
      await tester.pumpWidget(home(plays));
      await doubleTap(tester);
      expect(flight, findsOneWidget);
      await tester.pump(const Duration(milliseconds: 300));
      await doubleTap(tester);
      await tester.pump(const Duration(milliseconds: 520));
      expect(plays, isEmpty);
      await tester.pump(const Duration(milliseconds: 20));
      expect(plays, ['a']);
      final card = find.byKey(const ValueKey('a'));
      final splash = find.byKey(const Key('home_orca_splash'));
      expect(splash, findsOneWidget);
      await tester.pump(const Duration(milliseconds: 55));
      expect(tester.getCenter(card).dy, greaterThan(168));
      expect(tester.getRect(card).height, lessThan(92));
      await tester.pump(const Duration(milliseconds: 145));
      expect(tester.getRect(card).height, greaterThan(100));
      await tester.pumpAndSettle();
      expect(tester.getRect(card).height, 100);
      expect(splash, findsNothing);
      expect(flight, findsNothing);
      expect(plays, ['a']);
    },
  );

  testWidgets(
    'Wordmark releases the dot and settles before the cover reacts',
    (tester) async {
      final plays = <String>[];
      await tester.runAsync(() => AssetLottie(orcaDiveAsset).load());
      await tester.pumpWidget(home(plays));
      final letters =
          find.descendant(of: mark, matching: find.byType(SizedBox));
      final resting = tester.getRect(letters);
      await doubleTap(tester);
      await tester.pump(const Duration(milliseconds: 75));
      expect(tester.getRect(letters).height, lessThan(resting.height));
      await tester.pump(const Duration(milliseconds: 380));
      expect(tester.getRect(letters), resting);
      expect(flight, findsOneWidget);
      expect(plays, isEmpty);
      await tester.pump(const Duration(milliseconds: 445));
      expect(plays, ['a']);
      await tester.pumpAndSettle();
      expect(tester.getRect(letters), resting);
    },
  );

  testWidgets(
    'A visible title cannot make a covered thumbnail eligible for playback',
    (tester) async {
      final plays = <String>[];
      await tester.runAsync(() => AssetLottie(orcaDiveAsset).load());
      Widget feed({required bool blocked}) => MaterialApp(
            home: OrcaHome(
              reduceMotion: false,
              child: Stack(
                children: [
                  const OrcaWordmark(child: SizedBox(width: 70, height: 24)),
                  Positioned(
                    top: 160,
                    left: 20,
                    child: Row(
                      children: [
                        const SizedBox.square(
                          dimension: 48,
                          child: ColoredBox(color: Colors.blue),
                        ).orcaSong('song', () => plays.add('song')),
                        const Text('Visible title'),
                      ],
                    ),
                  ),
                  if (blocked)
                    const Positioned(
                      top: 160,
                      left: 20,
                      width: 48,
                      height: 48,
                      child: ColoredBox(color: Colors.black),
                    ),
                ],
              ),
            ),
          );
      await tester.pumpWidget(feed(blocked: true));
      await doubleTap(tester);
      expect(flight, findsNothing);
      await tester.pumpWidget(feed(blocked: false));
      await doubleTap(tester);
      await tester.pump(const Duration(milliseconds: 550));
      expect(flight, findsOneWidget);
      await tester.pumpWidget(feed(blocked: true));
      await tester.pumpAndSettle();
      expect(plays, isEmpty);
      expect(flight, findsNothing);
    },
  );

  testWidgets(
    'Orca skips the flight for reduced motion and avoids consecutive repeats',
    (tester) async {
      final plays = <String>[];
      await tester.pumpWidget(home(plays, reduced: true, two: true));
      await tester.tap(mark);
      await tester.pump(const Duration(milliseconds: 500));
      expect(plays, isEmpty);
      await doubleTap(tester);
      expect(flight, findsNothing);
      expect(plays, hasLength(1));
      await doubleTap(tester);
      expect(plays, unorderedEquals(['a', 'b']));
      await tester.pump(const Duration(milliseconds: 100));
    },
  );
}
