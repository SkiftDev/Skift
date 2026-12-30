import 'dart:async';

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skift_app/features/stats/listening_artist_portrait.dart';

void main() {
  const photo = AssetImage('assets/avatars/avatar_01_boogie_bot.webp');
  const fallback = Key('kitten');
  const boundary = Key('card');
  const mask = Key('listening_stats_artist_portrait');

  Widget card(ProviderContainer container, String name) {
    return UncontrolledProviderScope(
      container: container,
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: Center(
          child: RepaintBoundary(
            key: boundary,
            child: SizedBox(
              width: 220,
              height: 180,
              child: ListeningArtistPortrait(
                request: (name: name, trackArt: ''),
                reduceMotion: true,
                fallback: const SizedBox(key: fallback),
              ),
            ),
          ),
        ),
      ),
    );
  }

  testWidgets('No kitten flash or stale portrait when the leader changes',
      (tester) async {
    final pending = Completer<ImageProvider?>();
    final container = ProviderContainer(
      overrides: [
        listeningArtistPortraitProvider.overrideWith((ref, request) async {
          if (request.name == 'First') return pending.future;
          if (request.name == 'Missing') return null;
          throw StateError('Download failed');
        }),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(card(container, 'First'));
    await tester.pump();
    expect(find.byKey(fallback), findsNothing);
    await tester.pumpWidget(card(container, 'Missing'));
    await tester.pumpAndSettle();
    expect(find.byKey(fallback), findsOneWidget);
    pending.complete(photo);
    await tester.pumpAndSettle();
    expect(find.byKey(mask), findsNothing);
    await tester.pumpWidget(card(container, 'Failed'));
    await tester.pumpAndSettle();
    expect(find.byKey(fallback), findsOneWidget);
  });

  testWidgets('Portrait fades smoothly into the text and footer',
      (tester) async {
    final container = ProviderContainer(
      overrides: [
        listeningArtistPortraitProvider
            .overrideWith((ref, request) async => photo),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(card(container, 'Leader'));
    await tester.pumpAndSettle();
    await tester.runAsync(
      () => precacheImage(
        ResizeImage.resizeIfNeeded(720, null, photo),
        tester.element(find.byKey(boundary)),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(fallback), findsNothing);
    // The full card also has a blurred copy behind the masked foreground.
    expect(find.byType(ImageFiltered), findsOneWidget);
    final frame = tester.renderObject<RenderRepaintBoundary>(find.byKey(mask));
    final width = (frame.size.width * 2).ceil();
    final height = (frame.size.height * 2).ceil();
    final pixels = await tester.runAsync(() async {
      final image = await frame.toImage(pixelRatio: 2);
      try {
        return await image.toByteData();
      } finally {
        image.dispose();
      }
    });
    int alpha(int x, int y) => pixels!.getUint8((y * width + x) * 4 + 3);
    final faceX = width * 2 ~/ 3;
    final faceY = height ~/ 2;
    expect(alpha(0, faceY), 0);
    expect(alpha(faceX, faceY), 255);
    expect(alpha(faceX, height - 1), 0);
    for (var x = 1; x <= faceX; x++) {
      expect(alpha(x, faceY) - alpha(x - 1, faceY), inInclusiveRange(0, 5));
    }
    for (var y = faceY; y < height; y++) {
      expect(alpha(faceX, y - 1) - alpha(faceX, y), inInclusiveRange(0, 5));
    }
  });

  testWidgets(
      'Portrait left and bottom boundaries stay fully transparent at fractional phone pixel offsets',
      (tester) async {
    final container = ProviderContainer(
      overrides: [
        listeningArtistPortraitProvider
            .overrideWith((ref, request) async => photo),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const Directionality(
          textDirection: TextDirection.ltr,
          child: Center(
            child: RepaintBoundary(
              key: boundary,
              child: SizedBox(
                width: 357,
                height: 260,
                child: ListeningArtistPortrait(
                  request: (name: 'Leader', trackArt: ''),
                  reduceMotion: true,
                  fallback: SizedBox(key: fallback),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.runAsync(
      () => precacheImage(
        ResizeImage.resizeIfNeeded(720, null, photo),
        tester.element(find.byKey(boundary)),
      ),
    );
    await tester.pumpAndSettle();

    final frame = tester.renderObject<RenderRepaintBoundary>(find.byKey(mask));
    const ratio = 2.75;
    final width = (frame.size.width * ratio).ceil();
    final height = (frame.size.height * ratio).ceil();
    final pixels = await tester.runAsync(() async {
      final image = await frame.toImage(pixelRatio: ratio);
      try {
        return await image.toByteData();
      } finally {
        image.dispose();
      }
    });
    int alpha(int x, int y) => pixels!.getUint8((y * width + x) * 4 + 3);
    for (var y = 0; y < height; y++) {
      for (var x = 0; x < 6; x++) {
        expect(alpha(x, y), 0, reason: 'Left edge seam at ($x, $y)');
      }
    }
    for (var x = 0; x < width; x++) {
      for (var y = height - 4; y < height; y++) {
        expect(alpha(x, y), 0, reason: 'Bottom edge seam at ($x, $y)');
      }
    }
  });
  testWidgets('AppleX composite fades before the left blur cutoff at 400 dpi',
      (tester) async {
    tester.view.devicePixelRatio = 2.5;
    tester.view.physicalSize = const Size(1080, 2400);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          listeningArtistPortraitProvider
              .overrideWith((ref, request) async => photo),
        ],
        child: const Directionality(
          textDirection: TextDirection.ltr,
          child: Center(
            child: SizedBox(
              width: 396,
              height: 140,
              child: ListeningArtistPortrait(
                request: (name: 'Leader', trackArt: ''),
                reduceMotion: true,
                progressiveBlur: true,
                fallback: SizedBox.shrink(),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.runAsync(
      () => precacheImage(
        ResizeImage.resizeIfNeeded(720, null, photo),
        tester.element(find.byType(ListeningArtistPortrait)),
      ),
    );
    await tester.pumpAndSettle();
    final frame = tester.renderObject<RenderRepaintBoundary>(find.byKey(mask));
    await tester.runAsync(() async {
      final image = await frame.toImage(pixelRatio: 2.5);
      try {
        final data = (await image.toByteData())!;
        int alpha(int x, int y) => data.getUint8((y * image.width + x) * 4 + 3);
        expect(image.width, 990);
        expect(alpha(800, 100), greaterThan(200));
        // The phone capture showed a line at screen x=228 (card x=183).
        for (var y = 0; y < image.height; y++) {
          for (var x = 0; x <= 240; x++) {
            if (alpha(x, y) != 0) fail('Unexpected blur at ($x, $y)');
          }
        }
      } finally {
        image.dispose();
      }
    });
  });
}
