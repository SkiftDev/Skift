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
import 'package:skift_app/core/config/app_config.dart';
import 'package:skift_app/core/models/audio_fx_state.dart';
import 'package:skift_app/core/models/music_style.dart';
import 'package:skift_app/core/network/direct_soundcloud_client.dart';
import 'package:skift_app/core/network/direct_ytmusic_client.dart';
import 'package:skift_app/core/providers/skift_providers.dart';
import 'package:skift_app/features/player/listening_screen.dart';
import 'package:skift_app/core/theme/skift_theme.dart';
import 'package:skift_app/shared/widgets/track_artwork.dart';

class _Player extends SkiftAudioController {
  _Player(MediaTrack song)
      : super(
          readConfig: SkiftAppConfig.initial,
          readFx: AudioFxState.new,
          ytMusicClient: DirectYtMusicClient(),
          soundCloudClient: DirectSoundCloudClient(),
        ) {
    state = PlaybackState(
      currentTrack: song,
      duration: const Duration(seconds: 249),
      isPlaying: false,
    );
  }
  @override
  final ValueNotifier<Duration> positionListenable =
      ValueNotifier(const Duration(seconds: 97));
  @override
  void dispose() {
    positionListenable.dispose();
    super.dispose();
  }
}

void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await (FontLoader('Urbanist')
          ..addFont(rootBundle.load('assets/fonts/urbanist/Urbanist.ttf')))
        .load();
    await (FontLoader('packages/cupertino_icons/CupertinoIcons')
          ..addFont(
            rootBundle
                .load('packages/cupertino_icons/assets/CupertinoIcons.ttf'),
          ))
        .load();
  });
  for (final size in [
    const Size(402, 874),
    const Size(874, 402),
    const Size(320, 480),
    const Size(640, 320),
  ]) {
    testWidgets('AppleX Listening Screen at $size', (tester) async {
      SharedPreferences.setMockInitialValues({});
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final track = MediaTrack(
        id: 'local',
        title: 'Midnight Bloom',
        artist: 'Luna Gray',
        album: 'Night Drive',
        provider: TrackProvider.local,
        localCoverPath:
            File('assets/illustrations/mood_late_night.webp').absolute.path,
      );
      final boundary = GlobalKey();
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.runAsync(() async {
        for (final height in [192, 384, 720]) {
          await precacheImage(
            ResizeImage(
              FileImage(File(track.localCoverPath)),
              height: height,
            ),
            tester.element(find.byType(SizedBox).first),
          );
        }
      });

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            audioControllerProvider.overrideWith((ref) => _Player(track)),
          ],
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: SkiftTheme.dark(uiStyle: AppUiStyle.appleX),
            home: RepaintBoundary(
              key: boundary,
              child: const ListeningScreen(),
            ),
          ),
        ),
      );
      await tester.pump();
      final container = ProviderScope.containerOf(
        tester.element(find.byType(ListeningScreen)),
      );
      Future<void> capture(String label) async {
        expect(tester.takeException(), isNull);
        if (const bool.fromEnvironment('PREVIEW')) {
          await tester.runAsync(() async {
            final render = boundary.currentContext!.findRenderObject()!
                as RenderRepaintBoundary;
            final image = await render.toImage(pixelRatio: 2);
            final data = await image.toByteData(format: ui.ImageByteFormat.png);
            await File('build/listening-${size.width.toInt()}-$label.png')
                .writeAsBytes(data!.buffer.asUint8List());
            image.dispose();
          });
        }
      }

      await capture('open');
      expect(find.byTooltip('Play'), findsOneWidget);
      await tester.tap(find.byTooltip('Lock controls'));
      await tester.pump();
      await capture('locked');
      expect(find.byTooltip('Play'), findsNothing);
      await tester.tap(find.text('Hold to unlock'));
      await tester.pump();
      expect(find.byTooltip('Next'), findsNothing);
      await tester.longPress(find.text('Hold to unlock'));
      await tester.pump();
      expect(find.byTooltip('Next'), findsOneWidget);
      final settings = container.read(musicStyleProvider.notifier);
      await settings.save(
        const MusicStyle(backdrop: ListeningBackdrop.sleeve, clock: false),
      );
      await tester.pump();
      await capture('sleeve');
      await settings.save(
        const MusicStyle(
          lockDetails: LockDetails.hidden,
          backdrop: ListeningBackdrop.sleeve,
          lyrics: true,
        ),
      );
      await tester.pump();
      expect(find.byType(TrackArtwork), findsNothing);
      expect(find.text(track.title), findsNothing);
      expect(find.text('Private playback'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }
}
