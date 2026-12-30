import 'dart:io';
import 'dart:ui' as ui;
import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:skift_app/core/audio/skift_audio_controller.dart';
import 'package:skift_app/core/models/app_ui_style.dart';
import 'package:skift_app/core/models/media_track.dart';
import 'package:skift_app/core/network/resolved_audio_stream.dart';
import 'package:skift_app/core/theme/skift_theme.dart';
import 'package:skift_app/features/player/widgets/car_dap_player_view.dart';

class _Audio extends Fake implements SkiftAudioController {
  @override
  final ValueNotifier<Duration> positionListenable =
      ValueNotifier(const Duration(seconds: 98));
}

void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await (FontLoader('Urbanist')
          ..addFont(rootBundle.load('assets/fonts/urbanist/Urbanist.ttf')))
        .load();
    await (FontLoader('packages/cupertino_icons/CupertinoIcons')
          ..addFont(rootBundle
              .load('packages/cupertino_icons/assets/CupertinoIcons.ttf')))
        .load();
  });
  for (final size in [
    const Size(402, 874),
    const Size(874, 402),
    const Size(320, 480),
    const Size(640, 320)
  ]) {
    testWidgets('AppleX Car/DAP controls at $size', (tester) async {
      SharedPreferences.setMockInitialValues({});
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final audio = _Audio();
      addTearDown(audio.positionListenable.dispose);
      final track = MediaTrack(
          id: 'local',
          title: 'After Hours',
          artist: 'Mira Vale',
          album: 'Night Drive',
          provider: TrackProvider.local,
          localCoverPath:
              File('assets/illustrations/mood_city_pop.webp').absolute.path);
      final boundary = GlobalKey();
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.runAsync(() async {
        for (final height in [192, 384, 720]) {
          await precacheImage(
              ResizeImage(FileImage(File(track.localCoverPath)),
                  height: height),
              tester.element(find.byType(SizedBox).first));
        }
      });
      var taps = 0;
      await tester.pumpWidget(ProviderScope(
          child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: SkiftTheme.dark(uiStyle: AppUiStyle.appleX),
              home: RepaintBoundary(
                  key: boundary,
                  child: CarDapPlayerView(
                      track: track,
                      playback: PlaybackState(
                          currentTrack: track,
                          isPlaying: true,
                          duration: const Duration(seconds: 263),
                          activeStream: const ResolvedAudioStream(
                              id: 'sample',
                              url: '',
                              mimeType: 'audio/flac',
                              codec: 'FLAC',
                              source: 'local_flac',
                              sampleRateHz: 96000,
                              bitDepth: 24,
                              isLossless: true,
                              isHiRes: true)),
                      controller: audio,
                      isFav: true,
                      onToggleFavorite: () => taps++,
                      onDismiss: () => taps++,
                      onExitCarDapMode: () => taps++,
                      onQueue: () => taps++,
                      onLyrics: () => taps++)))));
      await tester.runAsync(() async {
        await Future<void>.value();
      });
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(tester.takeException(), isNull);
      if (const bool.fromEnvironment('PREVIEW')) {
        await tester.runAsync(() async {
          final render = boundary.currentContext!.findRenderObject()!
              as RenderRepaintBoundary;
          final image = await render.toImage(pixelRatio: 2);
          final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
          await File('build/car-${size.width.toInt()}.png')
              .writeAsBytes(bytes!.buffer.asUint8List());
          image.dispose();
        });
      }
      for (final label in [
        'Minimize',
        'Exit Car / DAP',
        'Remove favorite',
        'Lyrics',
        'Up Next'
      ]) {
        await tester.tap(find.byTooltip(label));
      }
      expect(taps, 5);
    });
  }
}
