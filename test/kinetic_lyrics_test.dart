import 'dart:collection';

import 'package:flutter_test/flutter_test.dart';
import 'package:skift_app/core/models/lyrics_document.dart';
import 'package:skift_app/features/player/widgets/kinetic_lyrics_clock.dart';
import 'package:skift_app/features/player/widgets/kinetic_word_lyrics.dart';
import 'package:material_ui/material_ui.dart';

class _Timeline extends ListBase<LyricLine> {
  int reads = 0;

  @override
  int get length => 100000;
  @override
  set length(int length) => throw UnsupportedError('fixed');
  @override
  void operator []=(int index, LyricLine value) =>
      throw UnsupportedError('fixed');

  @override
  LyricLine operator [](int index) {
    reads++;
    return LyricLine(timestamp: Duration(seconds: index), text: 'line $index');
  }
}

void main() {
  testWidgets('adjacent playback is constant time and seeks use binary lookup',
      (tester) async {
    final lines = _Timeline();
    final source = ValueNotifier(const Duration(seconds: 85000));
    final clock = KineticLyricsClock(tester)
      ..bind(source, visible: true)
      ..configure(lines, offsetMs: 0);
    expect(clock.lineIndex.value, 85000);
    expect(lines.reads, lessThan(25));
    var changes = 0;
    clock.lineIndex.addListener(() => changes++);
    lines.reads = 0;
    for (var i = 1; i <= 50; i++) {
      source.value = Duration(seconds: 85000, milliseconds: i * 16);
    }
    expect(changes, 0);
    expect(lines.reads, lessThanOrEqualTo(100));
    lines.reads = 0;
    source.value = const Duration(seconds: 85001);
    expect(lines.reads, lessThanOrEqualTo(3));
    expect(clock.lineIndex.value, 85001);
    for (final index in [5, 99999, 0, 64321, 10]) {
      lines.reads = 0;
      source.value = Duration(seconds: index);
      expect(clock.lineIndex.value, index);
      expect(lines.reads, lessThan(25));
    }
    expect(changes, 6);
    clock.configure(
      const [
        LyricLine(timestamp: Duration(seconds: 10), text: 'one'),
        LyricLine(timestamp: Duration(seconds: 10), text: 'two'),
      ],
      offsetMs: 0,
    );
    expect(clock.lineIndex.value, 1);
    clock.configure(lines, offsetMs: -11000);
    expect(clock.lineIndex.value, -1);
    clock.dispose();
    source.dispose();
  });

  const line = LyricLine(
    timestamp: Duration.zero,
    text: 'One two three',
    words: [
      LyricWord(start: Duration.zero, end: Duration(seconds: 1), text: 'One '),
      LyricWord(
        start: Duration(seconds: 1),
        end: Duration(seconds: 2),
        text: 'two ',
      ),
      LyricWord(
        start: Duration(seconds: 2),
        end: Duration(seconds: 3),
        text: 'three',
      ),
    ],
  );
  for (final single in [true, false]) {
    testWidgets('paint ticks reuse paragraph and glyphs, singleLine=$single',
        (tester) async {
      final time = ValueNotifier(120.0);
      final clusters = buildKineticWordClusters(line, fallbackLineEndMs: 3000);
      Future<void> mount(double width, double font) => tester.pumpWidget(
            MaterialApp(
              home: Center(
                child: SizedBox(
                  width: width,
                  child: KineticWordSyncParagraph(
                    clusters: clusters,
                    clock: time,
                    textStyle: TextStyle(fontSize: font),
                    ink: Colors.white,
                    reduceMotion: false,
                    compact: false,
                    singleLine: single,
                  ),
                ),
              ),
            ),
          );
      await mount(210, 14);
      final paintFinder = find.descendant(
        of: find.byType(KineticWordSyncParagraph),
        matching: find.byType(CustomPaint),
      );
      CustomPainter painter() =>
          tester.widget<CustomPaint>(paintFinder).painter!;
      List<Invocation> record() {
        final canvas = TestRecordingCanvas();
        painter().paint(canvas, tester.getSize(paintFinder));
        return canvas.invocations.map((e) => e.invocation).toList();
      }

      Object glyph(List<Invocation> calls) => calls
          .firstWhere((c) => c.memberName == #drawParagraph)
          .positionalArguments
          .first as Object;
      final initial = painter();
      final first = record();
      expect(find.bySemanticsLabel('One two three'), findsOneWidget);
      for (var i = 1; i <= 36; i++) {
        time.value = 120 + 16.0 * i;
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(painter(), same(initial));
      final next = record();
      expect(glyph(next), same(glyph(first)));
      List<dynamic> translation(List<Invocation> calls) => calls
          .firstWhere((c) => c.memberName == #translate)
          .positionalArguments;
      expect(translation(next), isNot(translation(first)));
      await mount(210, 14);
      expect(glyph(record()), same(glyph(first)));
      await mount(130, 14);
      final narrower = glyph(record());
      expect(narrower, isNot(same(glyph(first))));
      await mount(130, 20);
      expect(glyph(record()), isNot(same(narrower)));
      await tester.pumpWidget(const SizedBox.shrink());
      time.value = 1300;
      time.dispose();
      expect(tester.takeException(), isNull);
    });
  }
}
