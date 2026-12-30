import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skift_app/core/models/media_track.dart';
import 'package:skift_app/core/theme/cover_color_extractor.dart';
import 'package:skift_app/features/player/widgets/glued_cover_blur_backdrop.dart';
import 'package:skift_app/features/player/widgets/video_stage.dart';
import 'package:skift_app/shared/widgets/track_artwork.dart';

void main() {
  testWidgets('Bright letterboxed frames leave no line above the Mixify title',
      (tester) async {
    // The picture can end inside the texture even after the 16:9 crop.
    // Exercise the reported 94% edge and a wider bar at a fractional DPR.
    const key = Key('bright-video');
    const background = Color(0xFF302516);
    const width = 120;
    const stageHeight = 1627;
    const dpr = 2.5;
    tester.view.devicePixelRatio = dpr;
    tester.view.physicalSize = const Size(width * 1.0, 1650);
    addTearDown(tester.view.reset);
    for (final pictureFraction in [0.884, 0.82, 0.96, 1.0]) {
      await tester.pumpWidget(
        RepaintBoundary(
          key: key,
          child: ColoredBox(
            color: background,
            child: Align(
              alignment: Alignment.topCenter,
              child: SizedBox(
                height: stageHeight / dpr,
                width: double.infinity,
                child: MixifyVideoFade(
                  child: ColoredBox(
                    color: const Color(0xFF000000),
                    child: FractionallySizedBox(
                      heightFactor: pictureFraction,
                      child: const ColoredBox(color: Color(0xFFFFFFFF)),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      final frame = tester.renderObject<RenderRepaintBoundary>(find.byKey(key));
      final pixels = await tester.runAsync(() async {
        final image = await frame.toImage(pixelRatio: dpr);
        try {
          return await image.toByteData();
        } finally {
          image.dispose();
        }
      });
      int red(int y) => pixels!.getUint8((y * width + width ~/ 2) * 4);
      expect(red(1000), 255);
      for (var y = 1001; y < stageHeight + 10; y++) {
        expect(
          (red(y) - red(y - 1)).abs(),
          lessThanOrEqualTo(2),
          reason: 'Picture fraction $pictureFraction, row $y',
        );
      }
      for (var y = (stageHeight * 0.91).ceil(); y <= stageHeight; y++) {
        expect(red(y), 0x30);
      }
    }
  });

  testWidgets(
      'Mixify samples live frames behind controls at bounded resolution',
      (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    const key = Key('live');
    final frameColor = ValueNotifier(const Color(0xFFFF0000));
    addTearDown(frameColor.dispose);
    await tester.pumpWidget(
      MediaQuery.fromView(
        view: tester.view,
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: RepaintBoundary(
            key: key,
            child: Stack(
              fit: StackFit.expand,
              children: [
                MixifyVideoBackdrop(
                  child: ValueListenableBuilder<Color>(
                    valueListenable: frameColor,
                    builder: (context, color, child) =>
                        ColoredBox(color: color),
                  ),
                ),
                const Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  height: 544,
                  child: MixifyVideoFade(
                    child: ColoredBox(color: Color(0xFFFFFFFF)),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    final small = tester.getSize(find.byType(ImageFiltered));
    expect(small.longestSide * 3, closeTo(320, 0.01));
    final frame = tester.renderObject<RenderRepaintBoundary>(find.byKey(key));
    for (final channel in [0, 2]) {
      if (channel == 2) {
        frameColor.value = const Color(0xFF0000FF);
        await tester.pump();
      }
      final data = await tester.runAsync(() async {
        final image = await frame.toImage();
        try {
          return await image.toByteData();
        } finally {
          image.dispose();
        }
      });
      for (final y in [543, 544, 700, 790]) {
        final offset = (y * 360 + 180) * 4;
        expect(
          data!.getUint8(offset + channel),
          greaterThan(55),
          reason: 'y=$y',
        );
        expect(data.getUint8(offset + 2 - channel), lessThan(3));
      }
      for (var y = 262; y < 700; y++) {
        final offset = (y * 360 + 180) * 4 + 1;
        expect(
          (data!.getUint8(offset) - data.getUint8(offset - 1440)).abs(),
          lessThanOrEqualTo(5),
        );
      }
    }
  });

  testWidgets('Video and page body share one continuous blurred cover',
      (tester) async {
    const key = Key('composite');
    const height = 800.0;
    const width = 360.0;
    const videoHeight = height * 0.68;
    tester.view.physicalSize = const Size(width, height);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      const Directionality(
        textDirection: TextDirection.ltr,
        child: RepaintBoundary(
          key: key,
          child: Stack(
            fit: StackFit.expand,
            children: [
              GluedCoverBlurBackdrop(
                track: MediaTrack(
                  id: 'test',
                  title: 'Title',
                  artist: 'Artist',
                  provider: TrackProvider.local,
                ),
                screenW: width,
                screenH: height,
                heroH: height,
                atmosphere: CoverAtmosphere.defaultObsidian,
                fullBlur: true,
              ),
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                height: videoHeight,
                child: MixifyVideoFade(
                  child: ColoredBox(color: Color(0xFFFFFFFF)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    expect(find.byType(TrackArtwork), findsOneWidget);
    final frame = tester.renderObject<RenderRepaintBoundary>(find.byKey(key));
    final pixels = await tester.runAsync(() async {
      final image = await frame.toImage();
      try {
        return await image.toByteData();
      } finally {
        image.dispose();
      }
    });
    // Scan the blended RGB output through the fade and across the stage edge.
    for (final x in [20, 180, 340]) {
      for (var y = (videoHeight * 0.48).floor(); y < videoHeight + 30; y++) {
        for (var channel = 0; channel < 3; channel++) {
          final offset = (y * width.toInt() + x) * 4 + channel;
          final delta = pixels!.getUint8(offset) -
              pixels.getUint8(offset - width.toInt() * 4);
          expect(delta.abs(), lessThanOrEqualTo(5), reason: 'x=$x y=$y');
        }
      }
    }
  });

  testWidgets('Mixify stays opaque through 68% and fades smoothly to zero',
      (tester) async {
    const key = Key('video');
    for (final height in [500, 180, 1393]) {
      tester.view.physicalSize = Size(320, height.toDouble());
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        Center(
          child: RepaintBoundary(
            key: key,
            child: SizedBox(
              width: 320,
              height: height.toDouble(),
              child: const MixifyVideoFade(
                child: ColoredBox(color: Color(0xFFFFFFFF)),
              ),
            ),
          ),
        ),
      );
      final frame = tester.renderObject<RenderRepaintBoundary>(find.byKey(key));
      final pixels = await tester.runAsync(() async {
        final image = await frame.toImage();
        try {
          return await image.toByteData();
        } finally {
          image.dispose();
        }
      });
      int alpha(int y) => pixels!.getUint8((y * 320 + 160) * 4 + 3);
      for (var y = 0; y < height * 0.68; y++) {
        expect(alpha(y), 255, reason: 'y=$y of $height');
      }
      expect(alpha((height * 0.79).floor()), closeTo(128, 10));
      final maxDelta = (1.5 * 255 / (height * 0.22)).ceil() + 1;
      for (var y = (height * 0.68).floor(); y < height; y++) {
        expect(
          alpha(y - 1) - alpha(y),
          inInclusiveRange(0, maxDelta),
          reason: 'y=$y of $height',
        );
      }
      for (var y = (height * 0.90).ceil(); y < height; y++) {
        expect(alpha(y), 0, reason: 'Title area at y=$y of $height');
      }
    }
  });
}
