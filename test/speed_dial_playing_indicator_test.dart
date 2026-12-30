import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:skift_app/core/audio/skift_audio_controller.dart';
import 'package:skift_app/core/config/app_config.dart';
import 'package:skift_app/core/models/home_feed.dart';
import 'package:skift_app/core/models/media_track.dart';
import 'package:skift_app/core/network/direct_soundcloud_client.dart';
import 'package:skift_app/core/network/direct_ytmusic_client.dart';
import 'package:skift_app/core/providers/skift_providers.dart';
import 'package:skift_app/core/theme/skift_theme.dart';
import 'package:skift_app/features/pulse/pulse_screen.dart';
import 'package:skift_app/shared/widgets/animated_playing_bars.dart';
import 'package:skift_app/shared/widgets/tyfs_icons.dart';
import 'package:material_ui/material_ui.dart';

class _TestAudioController extends SkiftAudioController {
  _TestAudioController({
    required super.readConfig,
    required super.readFx,
    required super.ytMusicClient,
    required super.soundCloudClient,
    required PlaybackState initialState,
  }) {
    state = initialState;
  }

  void setTestState(PlaybackState next) => state = next;
}

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  testWidgets(
    'Speed Dial shows animated playing bars when playing and play icon when paused',
    (tester) async {
      tester.view.physicalSize = const Size(1179, 2556);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(tester.view.reset);

      final tracks = List.generate(
        9,
        (i) => MediaTrack(
          id: 'ytm_speed_dial_$i',
          videoId: 'dQw4w9WgXc$i',
          title: 'Track $i',
          artist: 'Artist $i',
          provider: TrackProvider.ytmusic,
          durationSec: 185 + i * 5,
          accentSeed: i + 1,
        ),
      );
      final playingTrack = tracks.first;

      final fakeFeed = PulseFeedData(
        ytmShelves: [
          MusicShelf(
            title: 'Quick picks',
            subtitle: 'YOUTUBE MUSIC',
            tracks: tracks,
          ),
        ],
        soundCloudTrending: const [],
        serverVaultTracks: const [],
        isFromLiveServer: true,
      );

      late _TestAudioController audioCtrl;

      final container = ProviderContainer(
        overrides: [
          pulseFeedProvider.overrideWith((ref) async => fakeFeed),
          audioControllerProvider.overrideWith((ref) {
            audioCtrl = _TestAudioController(
              readConfig: () => const SkiftAppConfig(apiBaseUrl: ''),
              readFx: () => ref.read(audioFxProvider),
              ytMusicClient: DirectYtMusicClient(),
              soundCloudClient: DirectSoundCloudClient(),
              initialState: PlaybackState(
                currentTrack: playingTrack,
                queue: tracks,
                queueIndex: 0,
                isPlaying: true,
              ),
            );
            return audioCtrl;
          }),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: SkiftTheme.dark(),
            home: const Scaffold(body: PulseScreen()),
          ),
        ),
      );
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      audioCtrl.setTestState(
        PlaybackState(
          currentTrack: playingTrack,
          queue: tracks,
          queueIndex: 0,
          isPlaying: true,
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));

      expect(
        find.byKey(const Key('speed_dial_playing_indicator')),
        findsOneWidget,
      );
      expect(find.byType(AnimatedPlayingBars), findsOneWidget);
      expect(
        find.byWidgetPredicate(
          (w) => w is TyfsIcon && w.glyph == TyfsIconGlyph.pause,
        ),
        findsNothing,
      );

      // Pause playback -> animated bars disappear and play icon takes its place
      audioCtrl.setTestState(audioCtrl.state.copyWith(isPlaying: false));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      expect(
        find.byKey(const Key('speed_dial_playing_indicator')),
        findsNothing,
      );
      expect(
        find.byWidgetPredicate(
          (w) => w is TyfsIcon && w.glyph == TyfsIconGlyph.play,
        ),
        findsWidgets,
      );
      expect(tester.takeException(), isNull);
    },
  );
}
