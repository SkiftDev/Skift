import 'package:flutter_test/flutter_test.dart';
import 'package:skift_app/core/providers/skift_providers.dart';
import 'package:skift_app/features/explore/widgets/library_motion.dart';
import 'package:skift_app/features/explore/widgets/library_track_sliver.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  const tick = Duration(microseconds: 8333);
  final movingCard = find.byKey(const Key('library_moving_card'));

  testWidgets(
      '120 Hz samples move the card without rebuilding or laying it out',
      (tester) async {
    var layouts = 0;
    var builds = 0;
    final header = Builder(
      builder: (_) {
        builds++;
        return LayoutBuilder(
          builder: (_, constraints) {
            layouts++;
            return const SizedBox(width: 360, height: 140);
          },
        );
      },
    );
    Widget stage(bool open, {bool reduced = false}) => Directionality(
          textDirection: TextDirection.ltr,
          child: LibraryStage(
            section: open ? LibraryTab.soundcloud : null,
            reduceMotion: reduced,
            hub: const Align(
              alignment: Alignment.bottomRight,
              child: LibrarySource(
                section: LibraryTab.soundcloud,
                child: SizedBox(width: 160, height: 60),
              ),
            ),
            detail: open
                ? Align(
                    alignment: Alignment.topCenter,
                    child: LibraryLanding(child: header),
                  )
                : null,
          ),
        );

    await tester.pumpWidget(stage(false));
    for (final open in [true, false]) {
      await tester.pumpWidget(stage(open));
      await tester.pump(tick);
      final startBuilds = builds;
      final startLayouts = layouts;
      var y = tester.getTopLeft(movingCard).dy;
      final steps = open ? 48 : 42;
      for (var i = 2; i < steps; i++) {
        await tester.pump(tick);
        final next = tester.getTopLeft(movingCard).dy;
        expect(next, open ? lessThan(y) : greaterThan(y));
        expect((next - y).abs(), lessThan(21));
        y = next;
      }
      expect(builds, startBuilds);
      expect(layouts, startLayouts);
      await tester.pumpAndSettle();
      expect(movingCard, findsNothing);
    }

    await tester.pumpWidget(stage(true));
    await tester.pump(const Duration(milliseconds: 125));
    final before = tester.getTopLeft(movingCard);
    await tester.pumpWidget(stage(false));
    expect(tester.getTopLeft(movingCard), before);
    await tester.pumpAndSettle();
    await tester.pumpWidget(stage(true, reduced: true));
    expect(movingCard, findsNothing);
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('shared element keeps its shape and skips a scrolled header',
      (tester) async {
    final scroll = ScrollController();
    addTearDown(scroll.dispose);
    Widget stage(bool open) => Directionality(
          textDirection: TextDirection.ltr,
          child: LibraryStage(
            section: open ? LibraryTab.device : null,
            reduceMotion: false,
            hub: const Center(
              child: LibrarySource(
                section: LibraryTab.device,
                child: SizedBox.square(dimension: 36),
              ),
            ),
            detail: open
                ? Padding(
                    padding: const EdgeInsets.only(top: 64),
                    child: ListView(
                      controller: scroll,
                      children: const [
                        Center(
                          child: LibraryLanding(
                            child: SizedBox.square(dimension: 132),
                          ),
                        ),
                        SizedBox(height: 1000),
                      ],
                    ),
                  )
                : null,
          ),
        );

    await tester.pumpWidget(stage(false));
    await tester.pumpWidget(stage(true));
    await tester.pump(const Duration(milliseconds: 200));
    final box = tester.renderObject<RenderBox>(movingCard);
    final bounds = MatrixUtils.transformRect(
      box.getTransformTo(null),
      Offset.zero & box.size,
    );
    expect(bounds.width, closeTo(84, .01));
    expect(bounds.height, closeTo(bounds.width, .01));
    await tester.pumpAndSettle();
    scroll.jumpTo(32);
    await tester.pumpAndSettle();
    await tester.pumpWidget(stage(false));
    await tester.pump(const Duration(milliseconds: 100));
    expect(movingCard, findsNothing);
    await tester.pumpAndSettle();
    expect(find.byType(LibrarySource), findsOneWidget);
  });

  testWidgets('large Library sections only build nearby tracks',
      (tester) async {
    var rows = 0;
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: CustomScrollView(
          slivers: [
            LibraryTrackSliver(
              decoration: const BoxDecoration(color: Colors.black),
              itemCount: 10000,
              itemBuilder: (_, index) {
                rows++;
                return SizedBox(key: ValueKey(index), height: 70);
              },
            ),
          ],
        ),
      ),
    );
    expect(rows, inInclusiveRange(1, 20));
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -600));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey(13)), findsOneWidget);
    expect(rows, lessThan(50));
  });
}
