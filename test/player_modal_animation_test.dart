import 'package:flutter/scheduler.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:skift_app/core/theme/skift_theme.dart';
import 'package:skift_app/features/player/widgets/appearance_border_geometry.dart';
import 'package:skift_app/features/player/widgets/player_appearance_selector.dart';
import 'package:skift_app/features/player/widgets/signal_path_flow.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _CountingVsync implements TickerProvider {
  int calls = 0;
  late final Ticker ticker;

  @override
  Ticker createTicker(TickerCallback onTick) {
    ticker = Ticker((elapsed) {
      calls++;
      onTick(elapsed);
    });
    return ticker;
  }
}

void main() {
  testWidgets('Signal Path has no ticker callbacks during the entire rest',
      (tester) async {
    final vsync = _CountingVsync();
    final flow = SignalPathFlow(vsync);
    addTearDown(flow.dispose);
    final source = flow.border(source: true);
    final endpoint = flow.border(source: false);
    flow.setEnabled(true);
    await tester.pump();
    expect(source.value, 0);
    await tester.pump(const Duration(milliseconds: 2199));
    expect(endpoint.value, closeTo(2199 / 4000, 1e-8));
    await tester.pump(const Duration(milliseconds: 1));
    expect(signalTransferProgress(endpoint.value), isNull);
    expect(vsync.ticker.isActive, isFalse);
    final calls = vsync.calls;
    for (var i = 0; i < 17; i++) {
      flow.setEnabled(true); // Sheet rebuilds during the resting window.
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.pump(const Duration(milliseconds: 99));
    expect(vsync.calls, calls);
    expect(vsync.ticker.isActive, isFalse);
    await tester.pump(const Duration(milliseconds: 1));
    expect(vsync.calls, calls + 1);
    expect(source.value, 0);
    expect(vsync.ticker.isActive, isTrue);
  });

  testWidgets('late frames and late wakes keep the same four-second epoch',
      (tester) async {
    final vsync = _CountingVsync();
    final flow = SignalPathFlow(vsync);
    addTearDown(flow.dispose);
    flow.setEnabled(true);
    await tester.pump();
    for (var i = 0; i < 6; i++) {
      // The frame clearing the pulse arrives 37 ms late.
      await tester.pump(const Duration(milliseconds: 2237));
      expect(vsync.ticker.isActive, isFalse);
      await tester.pump(const Duration(milliseconds: 1786));
      expect(flow.border(source: true).value, closeTo(23 / 4000, 1e-8));
      await tester.pump(const Duration(milliseconds: 2177));
      expect(vsync.ticker.isActive, isFalse);
      await tester.pump(const Duration(milliseconds: 1800));
      expect(flow.border(source: true).value, 0);
    }
  });

  testWidgets('nodes only rebuild on hits and sleep can be cancelled',
      (tester) async {
    final vsync = _CountingVsync();
    final flow = SignalPathFlow(vsync);
    final hits = List.filled(4, 0);
    for (var i = 0; i < 4; i++) {
      flow.hit(i).addListener(() => hits[i]++);
    }
    flow.setEnabled(true);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 638));
    expect(flow.hit(0).value, closeTo(1, 1e-8));
    expect(hits, [1, 0, 0, 0]);
    await tester.pump(const Duration(milliseconds: 308));
    expect(flow.hit(1).value, closeTo(1, 1e-8));
    expect(hits, [2, 1, 0, 0]);
    await tester.pump(const Duration(milliseconds: 1254));
    expect(vsync.ticker.isActive, isFalse);
    flow.setEnabled(false);
    final calls = vsync.calls;
    await tester.pump(const Duration(seconds: 4));
    expect(vsync.calls, calls);
    flow.setEnabled(true);
    await tester.pump();
    expect(flow.border(source: true).value, 0);
    await tester.pump(const Duration(milliseconds: 2200));
    expect(vsync.ticker.isActive, isFalse);
    flow.dispose();
    await tester.pump(const Duration(seconds: 2));
    expect(tester.takeException(), isNull);
  });

  test('wave samples are reused until viewport, size or style changes', () {
    final geometry = AppearanceBorderGeometry();
    AppearanceBorderShape shape({
      Size viewport = const Size(360, 800),
      Size size = const Size(64, 120),
      double radius = 16,
      double amplitude = 0.825,
      double stroke = 1.8,
      double wavelength = 28,
      bool glow = true,
    }) =>
        (
          size: size,
          viewport: viewport,
          radius: radius,
          amplitude: amplitude,
          strokeWidth: stroke,
          wavelength: wavelength,
          glow: glow,
        );

    var expectedBuilds = 0;
    for (final spec in [
      shape(),
      shape(viewport: const Size(800, 360)),
      shape(),
      shape(size: const Size(91, 120)),
      shape(size: const Size(91, 153)),
      shape(),
      shape(radius: 20),
      shape(),
      shape(amplitude: 1.25),
      shape(),
      shape(stroke: 2.5),
      shape(),
      shape(wavelength: 20),
      shape(),
      shape(glow: false),
    ]) {
      expectedBuilds++;
      for (var i = 0; i < 60; i++) {
        final path = geometry.pathFor(spec, i / 60);
        final pad = (spec.strokeWidth +
                (spec.glow ? AppearanceBorderGeometry.glowExtraWidth : 0)) /
            2;
        _checkBounds(path, pad, spec.size);
      }
      expect(geometry.sampleBuilds, expectedBuilds);
    }
    // Resize back to the original card. The wave must still move and match
    // a fresh sample of the same shape, including the closed seam.
    Offset firstPoint(AppearanceBorderGeometry cache, double phase) {
      final path = cache.pathFor(shape(), phase);
      final metric = path.computeMetrics().single;
      expect(metric.isClosed, isTrue);
      return metric.getTangentForOffset(0)!.position;
    }

    final start = firstPoint(geometry, 0);
    expect(firstPoint(geometry, 0.25), isNot(start));
    expect(firstPoint(geometry, 1), start);
    geometry.pathFor(shape(size: const Size(105, 94)), 0.25);
    expect(
      firstPoint(geometry, 0.25),
      firstPoint(AppearanceBorderGeometry(), 0.25),
    );
    final tiny = shape(size: const Size(1, 1));
    expect(geometry.pathFor(tiny, 0).getBounds().isEmpty, isTrue);
    _checkBounds(geometry.pathFor(shape(), 0), 2.4, shape().size);
  });

  testWidgets('selected border fits after card-only and viewport resizes',
      (tester) async {
    GoogleFonts.config.allowRuntimeFetching = false;
    SharedPreferences.setMockInitialValues({});
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final width = ValueNotifier(600.0);
    addTearDown(width.dispose);
    tester.view.physicalSize = const Size(850, 780);
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: SkiftTheme.dark(),
          home: Scaffold(
            body: SingleChildScrollView(
              child: Center(
                child: ValueListenableBuilder(
                  valueListenable: width,
                  builder: (context, w, _) => SizedBox(
                    width: w,
                    child: const MusicPlayerAppearanceSelector(),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    final border = find
        .descendant(
          of: find
              .byKey(const Key('player_appearance_selected_border_classic')),
          matching: find.byWidgetPredicate(
            (w) => w is CustomPaint && w.foregroundPainter != null,
          ),
        )
        .first;

    Future<Size> checkCard() async {
      await tester.pump(const Duration(milliseconds: 60));
      final size = tester.getSize(border);
      final canvas = TestRecordingCanvas();
      tester.widget<CustomPaint>(border).foregroundPainter!.paint(canvas, size);
      final strokes = canvas.invocations
          .map((entry) => entry.invocation)
          .where((call) => call.memberName == #drawPath);
      expect(strokes, hasLength(2));
      for (final stroke in strokes) {
        final path = stroke.positionalArguments.first as Path;
        final paint = stroke.positionalArguments.last as Paint;
        _checkBounds(path, paint.strokeWidth / 2, size);
      }
      expect(tester.takeException(), isNull);
      return size;
    }

    final first = await checkCard();
    width.value = 790;
    final wider = await checkCard();
    expect(wider.width, greaterThan(first.width));
    tester.view.physicalSize = const Size(360, 800);
    final narrow = await checkCard();
    expect(narrow.width, lessThan(first.width));
    tester.view.physicalSize = const Size(850, 780);
    expect(await checkCard(), wider);
  });
}

void _checkBounds(Path path, double pad, Size size) {
  final bounds = path.getBounds().inflate(pad);
  const epsilon = 0.001;
  expect(bounds.left, inInclusiveRange(-epsilon, 5));
  expect(bounds.top, inInclusiveRange(-epsilon, 5));
  expect(bounds.right, inInclusiveRange(size.width - 5, size.width + epsilon));
  expect(
    bounds.bottom,
    inInclusiveRange(size.height - 5, size.height + epsilon),
  );
}
