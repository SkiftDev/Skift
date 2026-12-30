import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:skift_app/core/audio/skift_audio_controller.dart';
import 'package:skift_app/core/config/app_config.dart';
import 'package:skift_app/core/models/audio_fx_state.dart';
import 'package:skift_app/core/models/media_track.dart';
import 'package:skift_app/core/models/player_appearance.dart';
import 'package:skift_app/core/network/direct_soundcloud_client.dart';
import 'package:skift_app/core/network/direct_ytmusic_client.dart';
import 'package:skift_app/core/providers/skift_providers.dart';
import 'package:skift_app/core/theme/skift_theme.dart';
import 'package:skift_app/features/player/now_playing_sheet.dart';
import 'package:skift_app/features/player/widgets/glued_cover_blur_backdrop.dart';
import 'package:skift_app/features/player/widgets/mixify_track_fade.dart';
import 'package:material_ui/material_ui.dart' show MaterialApp;
import 'package:shared_preferences/shared_preferences.dart';

class _Audio extends SkiftAudioController {
  _Audio()
      : super(
          readConfig: () => const SkiftAppConfig(apiBaseUrl: ''),
          readFx: () => AudioFxState(),
          ytMusicClient: DirectYtMusicClient(),
          soundCloudClient: DirectSoundCloudClient(),
        ) {
    changeTrack('a');
  }

  @override
  TrackCrossfade? trackCrossfade;

  void changeTrack(String id, [TrackCrossfade? fade]) {
    trackCrossfade = fade;
    final track = MediaTrack(
      id: id,
      title: 'Song $id',
      artist: 'Artist $id',
      provider: TrackProvider.local,
    );
    state = PlaybackState(currentTrack: track, queue: [track], queueIndex: 0);
  }
}

void main() {
  const key = Key('composite');
  const red = Color(0xffff0000);
  const blue = Color(0xff0000ff);
  const duration = Duration(seconds: 4);
  late Duration elapsed;
  late TrackCrossfade fade;
  late int builds;
  late int taps;

  setUp(() {
    MixifyTrackFade.debugResetShaderCache();
    elapsed = Duration.zero;
    builds = taps = 0;
    fade = (trackId: 'b', duration: duration, elapsed: () => elapsed);
  });

  tearDown(() {
    MixifyTrackFade.debugForceFallback = false;
  });

  Widget player(
    String id, {
    bool backdrop = true,
    bool visible = true,
    bool reduced = false,
    bool enabled = true,
    bool overlap = true,
    double dpr = 1,
    double blurStart = 2.0,
    double blurEnd = 3.0,
    Color? inkColor,
  }) {
    return MediaQuery(
      data: MediaQueryData(disableAnimations: reduced, devicePixelRatio: dpr),
      child: TickerMode(
        enabled: visible,
        child: Center(
          child: SizedBox(
            width: 100,
            height: 200,
            child: RepaintBoundary(
              key: key,
              child: MixifyTrackFade(
                trackId: id,
                fade: overlap && id == 'b' ? fade : null,
                backdrop: backdrop,
                enabled: enabled,
                blurStart: blurStart,
                blurEnd: blurEnd,
                inkColor: inkColor,
                child: Builder(
                  builder: (context) {
                    builds++;
                    return GestureDetector(
                      onTap: () => taps++,
                      child: ColoredBox(color: id == 'a' ? red : blue),
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<ui.Image> capture(WidgetTester tester) async {
    final boundary =
        tester.renderObject<RenderRepaintBoundary>(find.byKey(key));
    return (await tester.runAsync(() => boundary.toImage()))!;
  }

  Future<List<int>> sampleRow(WidgetTester tester, {int y = 100}) async {
    final image = await capture(tester);
    final result = await tester.runAsync(() async {
      try {
        final bytes = (await image.toByteData())!;
        return [
          for (final x in [10, 50, 90])
            for (final channel in [0, 2, 3])
              bytes.getUint8((100 * y + x) * 4 + channel),
        ];
      } finally {
        image.dispose();
      }
    });
    return result!;
  }

  testWidgets(
      'GPU ink-morph blooms organically in lockstep with audio crossfade and zero child rebuilds',
      (tester) async {
    final program = await tester.runAsync(MixifyTrackFade.preloadShader);
    expect(program, isNotNull);

    await tester.pumpWidget(player('a'));
    await tester.pumpWidget(player('b'));
    // Still at elapsed = 0 while audio engine finishes preparing.
    await tester.pump(const Duration(milliseconds: 500));
    expect(await sampleRow(tester), [255, 0, 255, 255, 0, 255, 255, 0, 255]);

    final initialBuilds = builds;
    for (var i = 1; i <= 120; i++) {
      elapsed = Duration(microseconds: duration.inMicroseconds * i ~/ 240);
      await tester.pump(const Duration(milliseconds: 16));
    }

    // Halfway through: center bloom is much more dissolved toward incoming blue
    // than outer corners, and soft feathered intermediate pixels exist.
    final image = await capture(tester);
    final bytes = await tester.runAsync(() async {
      try {
        return (await image.toByteData())!;
      } finally {
        image.dispose();
      }
    });
    int redAt(int x, int y) => bytes!.getUint8((y * 100 + x) * 4);
    int blueAt(int x, int y) => bytes!.getUint8((y * 100 + x) * 4 + 2);
    int alphaAt(int x, int y) => bytes!.getUint8((y * 100 + x) * 4 + 3);

    final centerRed = redAt(50, 100);
    final cornersRed =
        (redAt(4, 4) + redAt(95, 4) + redAt(4, 195) + redAt(95, 195)) / 4.0;
    expect(centerRed, lessThan(cornersRed - 40));

    var featheredCount = 0;
    var leftCleared = 0;
    var rightCleared = 0;
    for (var y = 0; y < 200; y++) {
      for (var x = 0; x < 100; x++) {
        final r = redAt(x, y);
        final b = blueAt(x, y);
        expect(r + b, closeTo(255, 2));
        expect(alphaAt(x, y), 255);
        if (r > 15 && r < 240) featheredCount++;
        if (r < 64) {
          if (x < 35) leftCleared++;
          if (x > 65) rightCleared++;
        }
      }
    }
    // Soft feathered ink boundary covers a rich organic band, and dissolves on
    // both sides of center (not a left-to-right horizontal wipe).
    expect(featheredCount, greaterThan(1500));
    expect(leftCleared, greaterThan(0));
    expect(rightCleared, greaterThan(0));

    expect(builds, initialBuilds);
    await tester.tap(find.byKey(key));
    expect(taps, 1);

    elapsed = duration;
    await tester.pump();
    expect(await sampleRow(tester), [0, 255, 255, 0, 255, 255, 0, 255, 255]);
    expect(tester.binding.transientCallbackCount, 0);
  });

  testWidgets(
      'ink dissolve progresses monotonically with zero reverse flicker across DPR',
      (tester) async {
    await tester.runAsync(MixifyTrackFade.preloadShader);
    await tester.pumpWidget(player('a', dpr: 2.5));
    await tester.pumpWidget(player('b', dpr: 2.5));
    final previous = List.filled(100 * 200, 255);

    for (var step = 0; step <= 20; step++) {
      elapsed = Duration(milliseconds: step * 200);
      await tester.pump();
      final image = await capture(tester);
      final pixels = await tester.runAsync(() async {
        try {
          return (await image.toByteData())!;
        } finally {
          image.dispose();
        }
      });
      var cleared = 0;
      for (var i = 0; i < 100 * 200; i++) {
        final r = pixels!.getUint8(i * 4);
        if (r > previous[i] + 2) {
          fail('Outgoing pixel returned at index $i (step $step): $r > ${previous[i]}');
        }
        previous[i] = math.min(previous[i], r);
        if (r == 0) cleared++;
      }
      if (step == 10) {
        expect(cleared, greaterThan(2000));
        expect(cleared, lessThan(18000));
      }
      if (step == 20) {
        expect(cleared, 100 * 200);
      }
    }
  });

  testWidgets(
      'bottom blur band blends smoothly with cover morph without harsh edges',
      (tester) async {
    await tester.runAsync(MixifyTrackFade.preloadShader);
    await tester.pumpWidget(
      player('a', blurStart: 0.42, blurEnd: 0.76),
    );
    await tester.pumpWidget(
      player('b', blurStart: 0.42, blurEnd: 0.76),
    );
    elapsed = const Duration(seconds: 2);
    await tester.pump();

    final image = await capture(tester);
    final bytes = await tester.runAsync(() async {
      try {
        return (await image.toByteData())!;
      } finally {
        image.dispose();
      }
    });
    int redAt(int x, int y) => bytes!.getUint8((y * 100 + x) * 4);

    // Bottom blur row (y = 180 -> uv.y = 0.90) is smoothly blended around 50%
    // with low horizontal spread (no harsh ink edge behind static controls).
    var bottomMin = 255;
    var bottomMax = 0;
    for (var x = 5; x < 95; x++) {
      final r = redAt(x, 180);
      if (r < bottomMin) bottomMin = r;
      if (r > bottomMax) bottomMax = r;
    }
    expect(bottomMin, greaterThan(60));
    expect(bottomMax, lessThan(200));
    expect(bottomMax - bottomMin, lessThan(75));

    // Check vertical continuity in the bottom blur band (uv.y >= 0.60):
    // silky smooth blend behind static controls despite sculpted cover tendrils above.
    var maxBlurZoneStep = 0;
    for (var y = 120; y < 185; y++) {
      final diff = (redAt(50, y) - redAt(50, y - 1)).abs();
      if (diff > maxBlurZoneStep) maxBlurZoneStep = diff;
    }
    expect(maxBlurZoneStep, lessThanOrEqualTo(12));
  });

  testWidgets(
      'manual skips without crossfade run a lush 950ms ink morph on artwork only',
      (tester) async {
    await tester.runAsync(MixifyTrackFade.preloadShader);
    await tester.pumpWidget(player('a', overlap: false));
    await tester.pumpWidget(player('b', overlap: false));
    expect(tester.binding.transientCallbackCount, greaterThan(0));
    // Start of manual morph: outgoing cover still shown cleanly.
    expect(await sampleRow(tester), [255, 0, 255, 255, 0, 255, 255, 0, 255]);

    // Halfway (~475ms): active organic morph in progress.
    await tester.pump(const Duration(milliseconds: 475));
    final mid = await sampleRow(tester);
    expect(mid[3], lessThan(200)); // center has begun blooming to incoming blue
    expect(tester.binding.transientCallbackCount, greaterThan(0));

    // After 950ms: finished cleanly with zero lingering callbacks.
    await tester.pump(const Duration(milliseconds: 500));
    expect(await sampleRow(tester), [0, 255, 255, 0, 255, 255, 0, 255, 255]);
    expect(tester.binding.transientCallbackCount, 0);

    // Non-artwork metadata stays completely static on manual skips.
    await tester.pumpWidget(player('a', backdrop: false, overlap: false));
    await tester.pumpWidget(player('b', backdrop: false, overlap: false));
    expect(tester.binding.transientCallbackCount, 0);
    expect((await sampleRow(tester))[3], 0);
  });

  testWidgets(
      'falls back to smooth cross-dissolve when GPU fragment shader is unavailable',
      (tester) async {
    MixifyTrackFade.debugForceFallback = true;
    await tester.pumpWidget(player('a'));
    await tester.pumpWidget(player('b'));
    elapsed = const Duration(seconds: 2);
    await tester.pump();

    final mid = await sampleRow(tester);
    // Uniform 50% cross-dissolve across all sampled positions.
    for (var i = 0; i < mid.length; i += 3) {
      expect(mid[i], closeTo(128, 3));
      expect(mid[i + 1], closeTo(128, 3));
      expect(mid[i + 2], 255);
    }

    elapsed = duration;
    await tester.pump();
    expect(await sampleRow(tester), [0, 255, 255, 0, 255, 255, 0, 255, 255]);
    expect(tester.binding.transientCallbackCount, 0);
  });

  testWidgets('a late first frame joins the in-progress mix', (tester) async {
    await tester.runAsync(MixifyTrackFade.preloadShader);
    await tester.pumpWidget(player('a'));
    elapsed = const Duration(seconds: 2);
    await tester.pumpWidget(player('b'));
    final mid = await sampleRow(tester);
    expect(mid[3], lessThan(220));
    await tester.pumpWidget(const SizedBox.shrink());
    expect(tester.binding.transientCallbackCount, 0);
  });

  testWidgets('one bounded outgoing texture is released at the end of the fade',
      (tester) async {
    await tester.runAsync(MixifyTrackFade.preloadShader);
    await tester.pumpWidget(player('a', dpr: 12));
    final previous = ui.Image.onCreate;
    addTearDown(() => ui.Image.onCreate = previous);
    final created = <ui.Image>[];
    ui.Image.onCreate = (image) {
      previous?.call(image);
      created.add(image);
    };
    await tester.pumpWidget(player('b', dpr: 12));
    for (var i = 1; i <= 24; i++) {
      elapsed = Duration(milliseconds: i * 100);
      await tester.pump(const Duration(milliseconds: 100));
    }
    final snapshot = created.single;
    expect(snapshot.width, 720);
    expect(snapshot.height, 1440);
    expect(snapshot.debugDisposed, isFalse);
    elapsed = duration;
    await tester.pump();
    expect(snapshot.debugDisposed, isTrue);
  });

  testWidgets('metadata finishes early and never duplicates controls',
      (tester) async {
    await tester.pumpWidget(player('a', backdrop: false));
    await tester.pumpWidget(player('b', backdrop: false));
    elapsed = const Duration(milliseconds: 300);
    await tester.pump();
    expect(find.byType(GestureDetector), findsOneWidget);
    expect(
      tester.widget<Opacity>(find.byType(Opacity)).opacity,
      inExclusiveRange(0, 1),
    );
    elapsed = const Duration(milliseconds: 760);
    await tester.pump();
    expect(find.byType(Opacity), findsNothing);
    expect(tester.binding.transientCallbackCount, 0);
  });

  testWidgets('no stale frame after cancellation, hidden stage or reduceMotion',
      (tester) async {
    await tester.runAsync(MixifyTrackFade.preloadShader);
    for (final next in [
      player('b', overlap: false),
      player('b', visible: false),
      player('b', reduced: true),
      player('b', enabled: false),
    ]) {
      await tester.pumpWidget(player('a'));
      await tester.pumpWidget(player('b'));
      await tester.pumpWidget(next);
      expect(tester.binding.transientCallbackCount, 0);
      expect((await sampleRow(tester))[3], 0);
    }
  });

  testWidgets('no animation on mount or same-track metadata refresh',
      (tester) async {
    await tester.runAsync(MixifyTrackFade.preloadShader);
    await tester.pumpWidget(player('b', overlap: false));
    expect(tester.binding.transientCallbackCount, 0);
    await tester.pumpWidget(player('b', overlap: false));
    expect(tester.binding.transientCallbackCount, 0);
    expect((await sampleRow(tester))[3], 0);
  });

  testWidgets(
      'adaptive inkColor dyes the dissolving liquid frontier cleanly without lingering',
      (tester) async {
    await tester.runAsync(MixifyTrackFade.preloadShader);
    const greenInk = Color(0xFF00CC44);
    await tester.pumpWidget(player('a', inkColor: greenInk));
    await tester.pumpWidget(player('b', inkColor: greenInk));

    // At t = 0: pure outgoing red (zero green bleed before dissolve starts).
    Future<int> maxGreen() async {
      final image = await capture(tester);
      return (await tester.runAsync(() async {
        try {
          final bytes = (await image.toByteData())!;
          var peak = 0;
          for (var i = 0; i < 100 * 200; i++) {
            final g = bytes.getUint8(i * 4 + 1);
            if (g > peak) peak = g;
          }
          return peak;
        } finally {
          image.dispose();
        }
      }))!;
    }

    expect(await maxGreen(), 0);

    // At t = 0.5: active liquid frontier visibly blooms with the incoming ink color.
    elapsed = const Duration(seconds: 2);
    await tester.pump();
    expect(await maxGreen(), greaterThan(60));

    // At t = 1.0: pure incoming blue (zero lingering ink tint).
    elapsed = duration;
    await tester.pump();
    expect(await maxGreen(), 0);
  });

  testWidgets(
      'Classic Mixify morphs artwork on crossfade & manual skip while keeping controls static',
      (tester) async {
    await tester.runAsync(MixifyTrackFade.preloadShader);
    GoogleFonts.config.allowRuntimeFetching = false;
    SharedPreferences.setMockInitialValues({
      'skift_player_appearance_v1': 'classic',
      'skift_classic_player_style_v1': 'mixify',
    });
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final audio = _Audio();
    final settings = AppSettingsNotifier();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appSettingsProvider.overrideWith((ref) => settings),
          audioControllerProvider.overrideWith((ref) => audio),
        ],
        child: MaterialApp(
          theme: SkiftTheme.dark(),
          home: const NowPlayingSheet(),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
    final active = find.descendant(
      of: find.byType(MixifyTrackFade),
      matching: find.byWidgetPredicate(
        (w) => w is CustomPaint && w.foregroundPainter != null && w.willChange,
      ),
    );
    expect(find.byType(MixifyTrackFade), findsNWidgets(2));

    // 1. Audio crossfade: both backdrop and metadata start, metadata finishes early.
    audio.changeTrack('b', fade);
    await tester.pump();
    expect(active, findsNWidgets(2));
    expect(find.byType(GluedCoverBlurBackdrop), findsOneWidget);
    final cover = tester.element(find.byType(GluedCoverBlurBackdrop));
    elapsed = const Duration(seconds: 1);
    await tester.pump(const Duration(milliseconds: 16));
    expect(active, findsOneWidget);
    expect(tester.element(find.byType(GluedCoverBlurBackdrop)), same(cover));
    expect(find.text('Song b'), findsOneWidget);

    // Finish crossfade cleanly.
    elapsed = duration;
    await tester.pump(const Duration(milliseconds: 16));
    expect(active, findsNothing);

    // 2. Manual skip without crossfade: ONLY the artwork backdrop runs 950ms ink morph.
    audio.changeTrack('c');
    await tester.pump();
    expect(active, findsOneWidget);
    expect(tester.element(find.byType(GluedCoverBlurBackdrop)), same(cover));
    await tester.pump(const Duration(milliseconds: 475));
    expect(active, findsOneWidget);
    await tester.pump(const Duration(milliseconds: 500));
    expect(active, findsNothing);

    // 3. Reduce motion immediately cancels active transitions.
    audio.changeTrack('d');
    await tester.pump();
    expect(active, findsOneWidget);
    await settings.setReduceMotion(true);
    await tester.pump();
    expect(active, findsNothing);

    await settings.setClassicPlayerStyle(ClassicPlayerStyle.defaultStyle);
    await tester.pump();
    expect(find.byType(MixifyTrackFade), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
