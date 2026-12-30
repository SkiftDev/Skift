import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lottie/lottie.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:skift_app/app.dart';
import 'package:skift_app/core/launcher_icon.dart';
import 'package:skift_app/core/services/window_focus_service.dart';
import 'package:skift_app/core/models/home_feed.dart';
import 'package:skift_app/core/providers/skift_providers.dart';
import 'package:skift_app/features/splash/skift_splash_screen.dart';

Future<int> _countVisiblePixels(
  LottieComposition composition,
  double progress,
) async {
  const width = 320;
  const height = 128;
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  final drawable = LottieDrawable(composition)..setProgress(progress);
  drawable.draw(canvas, const Rect.fromLTWH(0, 0, 320, 128));
  final picture = recorder.endRecording();
  final image = await picture.toImage(width, height);
  final bytes = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
  image.dispose();
  picture.dispose();
  if (bytes == null) return 0;
  var count = 0;
  for (var i = 3; i < bytes.lengthInBytes; i += 4) {
    if (bytes.getUint8(i) > 20) count++;
  }
  return count;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('Cold start uses the active icon, including an older queued change',
      () async {
    SharedPreferences.setMockInitialValues({});
    const channel = MethodChannel('com.skift.app/launcher');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    var current = 'original';
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'current') return current;
      if (call.method == 'apply') current = call.arguments as String;
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    await LauncherIcons.stage(LauncherIcon.snow);
    final glide = (await preloadLauncherSplash())!;
    expect(current, 'snow');
    expect(await LauncherIcons.pending(), isNull);
    expect(glide.duration.inMilliseconds, closeTo(2500, 1));
    expect(glide.frameRate, 60);
    expect(await _countVisiblePixels(glide, .4), greaterThan(0));
    expect(await _countVisiblePixels(glide, 1), greaterThan(0));
    for (final icon in LauncherIcon.values) {
      await LauncherIcons.apply(icon);
      expect((await preloadLauncherSplash())!.duration, glide.duration);
      expect(LauncherIcons.active.value, icon);
    }
    await LauncherIcons.apply(LauncherIcon.original);
  });

  testWidgets('High refresh remains active when Library overlaps splash',
      (tester) async {
    const channel = MethodChannel('com.skift.app/window_focus');
    final messenger = tester.binding.defaultBinaryMessenger;
    final requests = <bool>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      requests.add(call.arguments as bool);
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    await AppWindowFocus.setSplashMotionActive(true);
    await AppWindowFocus.setLibraryMotionActive(true);
    await AppWindowFocus.setSplashMotionActive(false);
    expect(requests, isNotEmpty);
    expect(requests, everyElement(isTrue));
    await AppWindowFocus.setLibraryMotionActive(false);
    expect(requests.last, isFalse);
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));

  test('beta access gate defaults to disabled for fast startup', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    expect(container.read(appAccessGateEnabledProvider), isFalse);
  });

  testWidgets('Reduced motion skips playback and travel, then enables taps',
      (tester) async {
    final composition = await AssetLottie(kSkiftSplashAnimationAsset).load();
    var completed = 0;
    var taps = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: SkiftSplashScreen(
          reduceMotion: true,
          preloadedComposition: composition,
          onCompleted: () => completed++,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => taps++,
            child: const Center(child: SplashHomeLogo(logoKey: Key('logo'))),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
    expect(
        tester
            .widget<SplashArtwork>(find.byType(SplashArtwork))
            .controller
            .value,
        1);
    expect(find.byKey(const Key('splash_flying_wordmark')), findsNothing);
    await tester.tapAt(const Offset(20, 20));
    expect(taps, 0);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump();
    expect(completed, 1);
    expect(find.byType(SplashArtwork), findsNothing);
    await tester.tapAt(const Offset(20, 20));
    expect(taps, 1);
  });

  testWidgets('A hidden Home tab uses the short fade without flying to it',
      (tester) async {
    final composition = await AssetLottie(kSkiftSplashAnimationAsset).load();
    var completed = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: SkiftSplashScreen(
          preloadedComposition: composition,
          onCompleted: () => completed++,
          child: const IndexedStack(
            index: 1,
            children: [
              TickerMode(
                enabled: false,
                child: SplashHomeLogo(logoKey: Key('hidden_logo')),
              ),
              Text('Library'),
            ],
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(composition.duration + const Duration(milliseconds: 10));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump();
    expect(completed, 1);
    expect(find.byType(SplashArtwork), findsNothing);
    expect(find.text('Library'), findsOneWidget);
  });

  testWidgets('Home follows confirmed icon changes without a restart',
      (tester) async {
    const channel = MethodChannel('com.skift.app/launcher');
    var current = 'original';
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'apply') current = call.arguments as String;
      return current;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    const key = Key('home_logo');
    await tester.pumpWidget(
      const MaterialApp(
        home: Center(child: SplashHomeLogo(logoKey: key)),
      ),
    );
    for (final icon in [
      ...LauncherIcon.values.skip(1),
      LauncherIcon.original,
    ]) {
      await LauncherIcons.apply(icon);
      await tester.pump();
      final logo = tester.widget<SvgPicture>(find.byKey(key));
      final asset = (logo.bytesLoader as SvgAssetLoader).assetName;
      expect(asset, 'assets/brand/skift_header_black.svg');
      expect(await rootBundle.loadString(asset), contains('Skift'));
    }
  });

  for (final minx in [false, true]) {
    testWidgets(
        'Cold start lands on ${minx ? "scaled Minx" : "Classic"} Home and preserves the shell',
        (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues({
        if (minx) ...{
          'skift_app_ui_style_v1': 'minx_m3e',
          'skift_app_screen_size_v1': '125',
        },
      });
      tester.view.physicalSize = const Size(393, 852);
      tester.view.devicePixelRatio = 1.0;
      tester.view.padding = const FakeViewPadding(top: 32, bottom: 18);
      addTearDown(tester.view.reset);

      const channel = MethodChannel('com.skift.app/launcher');
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(
        channel,
        (call) async => minx ? 'matcha' : 'original',
      );
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      final composition = (await preloadLauncherSplash())!;
      var reveals = 0;

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            onboardingCompletedProvider.overrideWith(
              (_) => OnboardingNotifier(initialValue: true),
            ),
            pulseFeedProvider.overrideWith(
              (_) async => const PulseFeedData.offline(),
            ),
          ],
          child: SkiftApp(
            showColdStartSplash: true,
            onSplashCompleted: () => reveals++,
            preloadedSplashComposition: composition,
          ),
        ),
      );
      await tester.pump();

      // Frame 1 shows only the cold-start splash starting at 0.0 (MobileShell not
      // mounted yet so it cannot stall the Lottie playback) and no beta check.
      expect(find.byKey(const Key('skift_cold_start_splash')), findsOneWidget);
      expect(find.byKey(const ValueKey<String>('mobile_shell')), findsNothing);
      expect(find.text('Verifying beta access...'), findsNothing);
      final lottieAtStart =
          tester.widget<SplashArtwork>(find.byType(SplashArtwork));
      expect(lottieAtStart.controller.value, 0.0);
      final canvas = find.descendant(
          of: find.byType(SplashArtwork), matching: find.byType(CustomPaint));
      final painter = tester.widget<CustomPaint>(canvas).painter;
      expect(painter, isNotNull);

      // Mid-animation (~1s at 1.25x speed): controller is halfway through, still playing.
      await tester.pump(const Duration(milliseconds: 1000));
      expect(find.byKey(const Key('skift_cold_start_splash')), findsOneWidget);
      expect(lottieAtStart.controller.value, closeTo(0.5, 0.08));

      // Home mounts under the opaque final hold, ready for a measured landing.
      await tester.pump(const Duration(milliseconds: 820));
      expect(tester.widget<CustomPaint>(canvas).painter, same(painter));
      expect(reveals, 0);
      final shell = find.byKey(const Key('mobile_shell'));
      final shellState = tester.state(shell);
      final logo = find.byType(SplashHomeLogo);
      final header = tester.getRect(logo);
      expect(header.width, closeTo(24 * 2160 / 740 * (minx ? 1.12 : 1), 0.01));
      expect(
        find.byKey(Key(minx ? 'minx_home_skift_logo' : 'home_skift_logo')),
        findsOneWidget,
      );
      final flying = find.byKey(const Key('splash_flying_wordmark'));
      const expectedAsset = 'assets/brand/skift_header_white.svg';
      String svgAsset(Finder finder) =>
          (tester.widget<SvgPicture>(finder).bytesLoader as SvgAssetLoader)
              .assetName;
      expect(svgAsset(flying), expectedAsset);
      final start = tester.getRect(flying);
      expect(start.center.dx, closeTo(393 / 2, 0.1));
      expect(start.width, greaterThan(header.width));
      expect(
        tester
            .widget<Opacity>(
              find
                  .descendant(
                    of: logo,
                    matching: find.byType(Opacity),
                  )
                  .first,
            )
            .opacity,
        0,
      );
      await tester.pump(const Duration(milliseconds: 220));
      await tester.pump();
      final frame = tester.widget<SnapshotWidget>(
        find
            .descendant(
              of: find.byType(SplashHomeFrame),
              matching: find.byType(SnapshotWidget),
            )
            .first,
      );
      expect(frame.controller.allowSnapshotting, isTrue);
      await tester.pump(const Duration(milliseconds: 350));
      final mid = tester.getRect(flying);
      expect(mid.width, inExclusiveRange(header.width, start.width));
      expect(
        mid.center.dy,
        inExclusiveRange(header.center.dy, start.center.dy),
      );
      expect(
        mid.center.dx,
        inExclusiveRange(header.center.dx, start.center.dx),
      );
      expect(
        (start.center.dy - mid.center.dy) /
            (start.center.dy - header.center.dy),
        greaterThan(
          (start.center.dx - mid.center.dx) /
              (start.center.dx - header.center.dx),
        ),
      );
      await tester.pump(const Duration(milliseconds: 350));
      expect(tester.getRect(flying), rectMoreOrLessEquals(header));
      await tester.pump(const Duration(milliseconds: 170));
      await tester.pump();

      expect(find.byKey(const Key('skift_cold_start_splash')), findsNothing);
      expect(
        find.byKey(const ValueKey<String>('mobile_shell')),
        findsOneWidget,
      );
      expect(reveals, 1);
      expect(frame.controller.allowSnapshotting, isFalse);
      expect(tester.state(shell), same(shellState));
      expect(tester.getRect(logo), header);
      expect(
        svgAsset(
          find.descendant(of: logo, matching: find.byType(SvgPicture)),
        ),
        expectedAsset,
      );

      // Background & resume must NOT replay cold-start splash.
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.byKey(const Key('skift_cold_start_splash')), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }
}
