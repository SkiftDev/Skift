import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:skift_app/core/audio/skift_audio_controller.dart';
import 'package:skift_app/core/config/app_config.dart';
import 'package:skift_app/core/models/media_track.dart';
import 'package:skift_app/core/network/direct_soundcloud_client.dart';
import 'package:skift_app/core/network/direct_ytmusic_client.dart';
import 'package:skift_app/core/providers/skift_providers.dart';
import 'package:skift_app/core/theme/cover_color_extractor.dart';
import 'package:skift_app/core/theme/skift_theme.dart';
import 'package:skift_app/core/video/skift_video_controller.dart';
import 'package:skift_app/features/deck/deck_screen.dart';
import 'package:skift_app/features/player/now_playing_sheet.dart';
import 'package:skift_app/features/player/widgets/video_stage.dart';
import 'package:skift_app/features/visualizer/ncs_visualizer_screen.dart';
import 'package:skift_app/features/visualizer/ncs_visualizer_state.dart';
import 'package:skift_app/features/visualizer/widgets/ncs_visualizer_settings_sheet.dart';
import 'package:skift_app/features/visualizer/widgets/now_playing_ncs_stage.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  group('NcsVisualizerSettings (layout, background, logo, and WebGL2 SDK)', () {
    test('persists enabled state, visualizer position, background mode, logo position, and all 9 genres',
        () async {
      expect(NcsGenrePalette.values.length, equals(9));
      final ctrl = NcsVisualizerSettingsController();
      expect(ctrl.state.enabled, isFalse);
      expect(ctrl.state.visualizerPosition, equals(NcsStageAlignment.right));
      expect(ctrl.state.backgroundMode, equals(NcsBackgroundMode.albumCover));
      expect(ctrl.state.logoMode, equals(NcsLogoMode.ncsNew));
      expect(ctrl.state.logoPosition, equals(NcsStageAlignment.left));

      ctrl.setVisualizerPosition(NcsStageAlignment.center);
      expect(ctrl.state.enabled, isTrue);
      expect(ctrl.state.visualizerPosition, equals(NcsStageAlignment.center));

      ctrl.setBackgroundMode(NcsBackgroundMode.nebula);
      ctrl.setLogoMode(NcsLogoMode.ncsNew);
      ctrl.setLogoPosition(NcsStageAlignment.right);
      ctrl.setLogoScale(1.25);
      ctrl.setGenre(NcsGenrePalette.colors);
      ctrl.setFps(120);

      await Future<void>.delayed(const Duration(milliseconds: 20));
      final hydrated = NcsVisualizerSettingsController();
      await Future<void>.delayed(const Duration(milliseconds: 20));

      expect(hydrated.state.enabled, isTrue);
      expect(hydrated.state.visualizerPosition, equals(NcsStageAlignment.center));
      expect(hydrated.state.backgroundMode, equals(NcsBackgroundMode.nebula));
      expect(hydrated.state.logoMode, equals(NcsLogoMode.ncsNew));
      expect(hydrated.state.logoPosition, equals(NcsStageAlignment.right));
      expect(hydrated.state.logoScale, closeTo(1.25, 1e-4));
      expect(hydrated.state.genre, equals(NcsGenrePalette.colors));
      expect(hydrated.state.fps, equals(120));
    });
  });

  group('NowPlaying 16:9 Landscape Visualizer & Settings Sheet', () {
    const sampleTrack = MediaTrack(
      id: 'ncs_test_track',
      title: 'Sweet Scar',
      artist: 'Weird Genius',
      provider: TrackProvider.local,
      localFilePath: '/music/sweet_scar.flac',
      durationSec: 210,
    );

    testWidgets(
        'NowPlayingNcsStage fills full width (16:9), uses SVG FPS icon, and hides overlay while playing until touched',
        (tester) async {
      late _PlayingStubAudioController playingCtrl;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            audioControllerProvider.overrideWith(
              (ref) {
                playingCtrl = _PlayingStubAudioController(
                  readConfig: () => const SkiftAppConfig(apiBaseUrl: ''),
                  readFx: () => ref.read(audioFxProvider),
                  ytMusicClient: DirectYtMusicClient(),
                  soundCloudClient: DirectSoundCloudClient(),
                );
                return playingCtrl;
              },
            ),
          ],
          child: MaterialApp(
            theme: SkiftTheme.dark(),
            home: Scaffold(
              body: Center(
                child: NowPlayingNcsStage(
                  track: sampleTrack,
                  maxWidth: 400,
                  maxHeight: 356,
                  onOpenSettings: () {},
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 40));
      playingCtrl.forcePlaying(true);
      await tester.pump(const Duration(milliseconds: 40));

      final stageFinder =
          find.byKey(const Key('now_playing_ncs_landscape_stage'));
      expect(stageFinder, findsOneWidget);
      expect(find.byType(PlatformViewLink), findsOneWidget);

      // Exact full width matching YT Music video (400 x 225)
      final size = tester.getSize(stageFinder);
      expect(size.width, closeTo(400.0, 0.5));
      expect(size.height, closeTo(400.0 * 9.0 / 16.0, 0.5));

      // FPS SVG icon present (instead of bullet dot)
      expect(find.byKey(const Key('now_playing_ncs_fps_svg_icon')), findsOneWidget);
      expect(find.byType(SvgPicture), findsOneWidget);

      // Hidden while playing (opacity 0.0)
      AnimatedOpacity overlayOpacity() => tester.widget<AnimatedOpacity>(
            find.byKey(const Key('now_playing_ncs_overlay_opacity')),
          );
      expect(overlayOpacity().opacity, equals(0.0));

      // Touching the stage reveals the FPS & fullscreen overlay
      await tester.tap(stageFinder);
      await tester.pump(const Duration(milliseconds: 50));
      expect(overlayOpacity().opacity, equals(1.0));

      // Auto-hides cleanly after timeout
      await tester.pump(const Duration(milliseconds: 3000));
      expect(overlayOpacity().opacity, equals(0.0));
    });

    testWidgets(
        'NcsVisualizerSettingsSheet controls visualizer position, background, logo upload, and logo position',
        (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: SkiftTheme.dark(),
            home: Scaffold(
              body: NcsVisualizerSettingsSheet(
                atmosphere: CoverAtmosphere.defaultObsidian,
                accent: const Color(0xFFDDB7F9),
                onClose: () {},
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 40));

      expect(
        find.byKey(const Key('now_playing_visualizer_settings_sheet')),
        findsOneWidget,
      );
      expect(find.byKey(const Key('ncs_settings_enable_switch')), findsOneWidget);
      expect(find.byKey(const Key('ncs_pos_left')), findsOneWidget);
      expect(find.byKey(const Key('ncs_pos_center')), findsOneWidget);
      expect(find.byKey(const Key('ncs_pos_right')), findsOneWidget);
      expect(find.byKey(const Key('ncs_bg_black')), findsOneWidget);
      expect(find.byKey(const Key('ncs_bg_albumCover')), findsOneWidget);
      expect(find.byKey(const Key('ncs_bg_nebula')), findsOneWidget);
      expect(find.byKey(const Key('ncs_upload_bg_button')), findsOneWidget);

      // Scroll down to verify logo upload & logo position controls
      await tester.drag(find.byType(ListView).first, const Offset(0, -260));
      await tester.pump(const Duration(milliseconds: 40));

      expect(find.byKey(const Key('ncs_logo_skift')), findsNothing);
      expect(find.byKey(const Key('ncs_logo_ncsNew')), findsOneWidget);
      expect(find.byKey(const Key('ncs_logo_ncsOld')), findsOneWidget);
      expect(find.byKey(const Key('ncs_upload_logo_button')), findsOneWidget);
      expect(find.byKey(const Key('ncs_logo_pos_left')), findsOneWidget);
      expect(find.byKey(const Key('ncs_logo_pos_center')), findsOneWidget);
      expect(find.byKey(const Key('ncs_logo_pos_right')), findsOneWidget);
    });

    testWidgets('Sound Lab (DeckScreen) no longer renders any NCS visualizer card',
        (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: SkiftTheme.dark(),
            home: const Scaffold(body: DeckScreen()),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 50));

      expect(find.byKey(const Key('lab_ncs_stage_card')), findsNothing);
    });

    testWidgets(
        'YtSongVideoTogglePill renders icon-only YT Music switcher and NowPlayingVideoStage fills full width with taller cinema height',
        (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: SkiftTheme.dark(),
            home: Scaffold(
              body: Column(
                children: [
                  YtSongVideoTogglePill(
                    mode: PlayerMediaMode.video,
                    isDark: true,
                    accent: const Color(0xFFDDB7F9),
                    videoAvailable: true,
                    compact: true,
                    onSelectSong: () {},
                    onSelectVideo: () {},
                  ),
                  NowPlayingVideoStage(
                    track: sampleTrack,
                    maxWidth: 400,
                    maxHeight: 420,
                    accent: const Color(0xFFDDB7F9),
                    isDark: true,
                    isPlaying: false,
                    isAudioBuffering: false,
                    duration: const Duration(minutes: 3),
                    positionListenable: ValueNotifier<Duration>(Duration.zero),
                    onTogglePlayPause: () {},
                    onSkipNext: () {},
                    onSkipPrevious: () {},
                    onSeek: (_) async {},
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 40));

      // Icon-only switcher: headphones + video icons, no text labels
      expect(find.byIcon(Icons.headphones_rounded), findsOneWidget);
      expect(find.byIcon(Icons.smart_display_rounded), findsOneWidget);
      expect(find.text('Song'), findsNothing);
      expect(find.text('Video'), findsNothing);

      // Full-width edge-to-edge stage sized tightly to 16:9 with zero black background bars
      final videoFinder = find.byKey(const Key('now_playing_video_stage'));
      expect(videoFinder, findsOneWidget);
      final size = tester.getSize(videoFinder);
      expect(size.width, closeTo(400.0, 0.5));
      expect(size.height, closeTo(400.0 * 9.0 / 16.0, 0.5));
    });

    testWidgets(
      'NcsVisualizerScreen renders 16:9 landscape stage with tap-only center Play/Pause and Exit Fullscreen button',
      (tester) async {
        tester.view.physicalSize = const Size(844, 390);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        late _PlayingStubAudioController playingCtrl;
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              audioControllerProvider.overrideWith(
                (ref) {
                  playingCtrl = _PlayingStubAudioController(
                    readConfig: () => const SkiftAppConfig(apiBaseUrl: ''),
                    readFx: () => ref.read(audioFxProvider),
                    ytMusicClient: DirectYtMusicClient(),
                    soundCloudClient: DirectSoundCloudClient(),
                  );
                  return playingCtrl;
                },
              ),
            ],
            child: MaterialApp(
              theme: SkiftTheme.dark(),
              home: const NcsVisualizerScreen(),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 40));
        playingCtrl.forcePlaying(true);
        await tester.pump(const Duration(milliseconds: 40));

        // 16:9 landscape stage, no dock/sliders controls
        expect(find.byKey(const Key('ncs_fullscreen_aspect_stage')), findsOneWidget);
        expect(find.byKey(const Key('ncs_visualizer_controls_dock')), findsNothing);
        expect(
          find.byKey(const Key('ncs_visualizer_fullscreen_prev')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('ncs_visualizer_fullscreen_play_pause')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('ncs_visualizer_fullscreen_next')),
          findsOneWidget,
        );

        AnimatedOpacity exitOpacity() => tester.widget<AnimatedOpacity>(
              find.byKey(const Key('ncs_fullscreen_exit_opacity')),
            );
        AnimatedOpacity playPauseOpacity() => tester.widget<AnimatedOpacity>(
              find.byKey(const Key('ncs_fullscreen_play_pause_opacity')),
            );

        // Both hidden by default
        expect(exitOpacity().opacity, 0.0);
        expect(playPauseOpacity().opacity, 0.0);

        // Tap screen -> reveals center Pause/Resume + Exit Fullscreen button
        await tester.tap(find.byKey(const Key('ncs_fullscreen_tap_surface')));
        await tester.pump(const Duration(milliseconds: 220));
        expect(exitOpacity().opacity, 1.0);
        expect(playPauseOpacity().opacity, 1.0);

        // Auto-hides cleanly after timeout while playing
        await tester.pump(const Duration(milliseconds: 2900));
        await tester.pump(const Duration(milliseconds: 220));
        expect(exitOpacity().opacity, 0.0);
        expect(playPauseOpacity().opacity, 0.0);
      },
    );

    testWidgets(
      'Classic player auto-opens fullscreen NCS Visualizer in landscape only when NCS Visualizer is enabled',
      (tester) async {
        tester.view.physicalSize = const Size(844, 390);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final container = ProviderContainer(
          overrides: [
            audioControllerProvider.overrideWith(
              (ref) => _PlayingStubAudioController(
                readConfig: () => const SkiftAppConfig(apiBaseUrl: ''),
                readFx: () => ref.read(audioFxProvider),
                ytMusicClient: DirectYtMusicClient(),
                soundCloudClient: DirectSoundCloudClient(),
              )..state = const PlaybackState(
                  currentTrack: sampleTrack,
                  queue: [sampleTrack],
                  queueIndex: 0,
                  isPlaying: true,
                  duration: Duration(seconds: 210),
                ),
            ),
          ],
        );
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: SkiftTheme.dark(),
              home: const NowPlayingSheet(),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 120));

        // NCS Visualizer OFF -> normal Classic landscape, no fullscreen NCS route
        expect(find.byKey(const Key('now_playing_fullscreen_root')), findsOneWidget);
        expect(find.byKey(const Key('ncs_visualizer_screen')), findsNothing);

        // Enable Classic NCS Visualizer setting & turn visualizer ON -> auto-opens fullscreen NCS
        await container
            .read(appSettingsProvider.notifier)
            .setClassicShowNcsVisualizer(true);
        container.read(ncsVisualizerSettingsProvider.notifier).setEnabled(true);
        await tester.pump();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.byKey(const Key('ncs_visualizer_screen')), findsOneWidget);

        // Rotate back to portrait -> auto-exits fullscreen NCS cleanly
        tester.view.physicalSize = const Size(390, 844);
        await tester.pump();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.byKey(const Key('ncs_visualizer_screen')), findsNothing);
      },
    );
  });
}

class _PlayingStubAudioController extends SkiftAudioController {
  _PlayingStubAudioController({
    required super.readConfig,
    required super.readFx,
    required super.ytMusicClient,
    required super.soundCloudClient,
  }) {
    state = const PlaybackState(isPlaying: true);
  }

  void forcePlaying(bool playing) {
    state = state.copyWith(isPlaying: playing);
  }
}
