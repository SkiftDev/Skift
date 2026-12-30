import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:skift_app/core/audio/skift_audio_controller.dart';
import 'package:skift_app/core/audio/skift_audio_handler.dart';
import 'package:skift_app/core/config/app_config.dart';
import 'package:skift_app/core/models/audio_fx_state.dart';
import 'package:skift_app/core/models/media_track.dart';
import 'package:skift_app/core/network/direct_soundcloud_client.dart';
import 'package:skift_app/core/network/direct_ytmusic_client.dart';
import 'package:skift_app/core/providers/skift_providers.dart';
import 'package:skift_app/core/theme/skift_theme.dart';
import 'package:skift_app/features/player/now_playing_sheet.dart';
import 'package:skift_app/features/profile/profile_menu_sheet.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _TestAudioController extends SkiftAudioController {
  _TestAudioController({
    required List<MediaTrack> queue,
    int initialQueueIndex = 0,
    Duration initialPosition = Duration.zero,
    Duration trackDuration = const Duration(seconds: 180),
    super.readSkipPreviousRestartSeconds,
  }) : super(
          readConfig: () => const SkiftAppConfig(apiBaseUrl: ''),
          readFx: AudioFxState.new,
          ytMusicClient: DirectYtMusicClient(),
          soundCloudClient: DirectSoundCloudClient(),
          autoHydrateLastPlayed: false,
        ) {
    _fakePos.value = initialPosition;
    state = PlaybackState(
      currentTrack: queue[initialQueueIndex],
      queue: queue,
      queueIndex: initialQueueIndex,
      isPlaying: true,
      position: initialPosition,
      duration: trackDuration,
    );
  }

  final ValueNotifier<Duration> _fakePos = ValueNotifier<Duration>(Duration.zero);

  @override
  ValueListenable<Duration> get positionListenable => _fakePos;

  @override
  Future<void> seek(Duration target) async {
    final clampedMs = target.inMilliseconds.clamp(
      0,
      state.duration.inMilliseconds > 0 ? state.duration.inMilliseconds : 1,
    );
    final clamped = Duration(milliseconds: clampedMs);
    _fakePos.value = clamped;
    state = state.copyWith(position: clamped);
  }

  @override
  Future<void> playTrack(
    MediaTrack track, {
    List<MediaTrack>? queue,
    bool isManualPlay = true,
  }) async {
    final nextQueue = queue ?? state.queue;
    final idx = nextQueue.indexWhere((t) => t.id == track.id);
    _fakePos.value = Duration.zero;
    state = state.copyWith(
      currentTrack: track,
      queue: nextQueue,
      queueIndex: idx >= 0 ? idx : 0,
      position: Duration.zero,
    );
  }

  @override
  void dispose() {
    _fakePos.dispose();
    super.dispose();
  }
}

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  group('Enhanced App Settings', () {
    test('persists all new settings and resets cleanly to defaults', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final notifier = AppSettingsNotifier();
      await notifier.reloadFromStorage();

      expect(notifier.state.playerShowTotalDuration, isFalse);
      expect(
        notifier.state.playerDoubleTapAction,
        PlayerDoubleTapAction.favorite,
      );
      expect(notifier.state.playerSwipeArtworkToSkip, isTrue);
      expect(notifier.state.miniPlayerSwipeToSkip, isTrue);
      expect(notifier.state.miniPlayerShowProgress, isTrue);
      expect(notifier.state.seekStepSeconds, 15);
      expect(notifier.state.skipPreviousRestartSeconds, 3);
      expect(notifier.state.smoothPlayPauseFade, isFalse);
      expect(notifier.state.sleepTimerFadeOut, isTrue);
      expect(notifier.state.maxVolumePercent, 100);
      expect(notifier.state.lyricsFontScale, 1.0);
      expect(notifier.state.lyricsAlignment, LyricsTextAlignment.left);
      expect(notifier.state.startupTabIndex, 0);

      await notifier.setPlayerShowTotalDuration(true);
      await notifier.setPlayerDoubleTapAction(PlayerDoubleTapAction.seek);
      await notifier.setPlayerSwipeArtworkToSkip(false);
      await notifier.setMiniPlayerSwipeToSkip(false);
      await notifier.setMiniPlayerShowProgress(false);
      await notifier.setSeekStepSeconds(30);
      await notifier.setSkipPreviousRestartSeconds(10);
      await notifier.setSmoothPlayPauseFade(true);
      await notifier.setSleepTimerFadeOut(false);
      await notifier.setMaxVolumePercent(75);
      await notifier.setLyricsFontScale(1.35);
      await notifier.setLyricsAlignment(LyricsTextAlignment.center);
      await notifier.setStartupTabIndex(3);

      // Hydrate a brand-new notifier from persisted storage
      final reloaded = AppSettingsNotifier();
      await reloaded.reloadFromStorage();

      expect(reloaded.state.playerShowTotalDuration, isTrue);
      expect(
        reloaded.state.playerDoubleTapAction,
        PlayerDoubleTapAction.seek,
      );
      expect(reloaded.state.playerSwipeArtworkToSkip, isFalse);
      expect(reloaded.state.miniPlayerSwipeToSkip, isFalse);
      expect(reloaded.state.miniPlayerShowProgress, isFalse);
      expect(reloaded.state.seekStepSeconds, 30);
      expect(reloaded.state.skipPreviousRestartSeconds, 10);
      expect(reloaded.state.smoothPlayPauseFade, isTrue);
      expect(reloaded.state.sleepTimerFadeOut, isFalse);
      expect(reloaded.state.maxVolumePercent, 75);
      expect(reloaded.state.lyricsFontScale, 1.35);
      expect(reloaded.state.lyricsAlignment, LyricsTextAlignment.center);
      expect(reloaded.state.startupTabIndex, 3);

      await reloaded.resetPreferencesToDefaults();
      expect(reloaded.state.playerShowTotalDuration, isFalse);
      expect(
        reloaded.state.playerDoubleTapAction,
        PlayerDoubleTapAction.favorite,
      );
      expect(reloaded.state.seekStepSeconds, 15);
      expect(reloaded.state.maxVolumePercent, 100);
      expect(reloaded.state.lyricsAlignment, LyricsTextAlignment.left);
      expect(reloaded.state.startupTabIndex, 0);
    });

    test('SkiftAudioHandler honors custom seekStepSeconds', () async {
      Duration? lastSeek;
      var step = const Duration(seconds: 30);
      final handler = SkiftAudioHandler();
      handler.attachDelegate(
        SkiftMediaCommandDelegate(
          onPlay: () async {},
          onPause: () async {},
          onStop: () async {},
          onSeek: (pos) async => lastSeek = pos,
          onSkipToNext: () async {},
          onSkipToPrevious: () async {},
          onSkipToQueueItem: (_) async {},
          onSetSpeed: (_) async {},
          onSetRepeatMode: (_) {},
          onSetShuffleMode: (_) {},
          readPosition: () => const Duration(seconds: 40),
          readDuration: () => const Duration(seconds: 180),
          isCurrentTrackLive: () => false,
          readSeekStep: () => step,
        ),
      );

      await handler.fastForward();
      expect(lastSeek, const Duration(seconds: 70));

      step = const Duration(seconds: 5);
      await handler.rewind();
      expect(lastSeek, const Duration(seconds: 35));
    });

    test('skipPrevious honors custom restart threshold', () async {
      const queue = <MediaTrack>[
        MediaTrack(
          id: 't1',
          videoId: 'v1',
          title: 'Track One',
          artist: 'Artist',
          provider: TrackProvider.ytmusic,
          durationSec: 180,
        ),
        MediaTrack(
          id: 't2',
          videoId: 'v2',
          title: 'Track Two',
          artist: 'Artist',
          provider: TrackProvider.ytmusic,
          durationSec: 180,
        ),
      ];

      // Threshold = 0 -> always skip to previous even at 20s
      var threshold = 0;
      final ctrl = _TestAudioController(
        queue: queue,
        initialQueueIndex: 1,
        initialPosition: const Duration(seconds: 20),
        readSkipPreviousRestartSeconds: () => threshold,
      );
      addTearDown(ctrl.dispose);

      await ctrl.skipPrevious();
      expect(ctrl.state.currentTrack?.id, 't1');

      // Threshold = 10s -> at 12s restarts current track instead of skipping
      await ctrl.playTrack(queue[1]);
      await ctrl.seek(const Duration(seconds: 12));
      threshold = 10;
      await ctrl.skipPrevious();
      expect(ctrl.state.currentTrack?.id, 't2');
      expect(ctrl.state.position, Duration.zero);
    });

    testWidgets(
      'NowPlayingSheet switches between time remaining and total duration via setting & direct tap',
      (WidgetTester tester) async {
        SharedPreferences.setMockInitialValues(<String, Object>{});
        tester.view.physicalSize = const Size(393, 852);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        const tracks = <MediaTrack>[
          MediaTrack(
            id: 't1',
            videoId: 'v1',
            title: 'Midnight Signal',
            artist: 'Skift',
            provider: TrackProvider.ytmusic,
            durationSec: 180,
          ),
        ];

        final fakeAudio = _TestAudioController(
          queue: tracks,
          initialPosition: const Duration(seconds: 32),
          trackDuration: const Duration(seconds: 180),
        );

        final container = ProviderContainer(
          overrides: [
            audioControllerProvider.overrideWith((ref) => fakeAudio),
          ],
        );
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: SkiftTheme.light(),
              darkTheme: SkiftTheme.dark(),
              themeMode: ThemeMode.dark,
              home: const NowPlayingSheet(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Default: time remaining (-2:28)
        expect(find.text('0:32'), findsOneWidget);
        expect(find.text('-2:28'), findsOneWidget);
        expect(find.text('3:00'), findsNothing);

        // Tap right timestamp directly to toggle to total duration
        await tester.tap(find.byKey(const Key('now_playing_duration_toggle')));
        await tester.pumpAndSettle();

        expect(
          container.read(appSettingsProvider).playerShowTotalDuration,
          isTrue,
        );
        expect(find.text('3:00'), findsOneWidget);
        expect(find.text('-2:28'), findsNothing);

        // Setting back to false switches back to time remaining
        await container
            .read(appSettingsProvider.notifier)
            .setPlayerShowTotalDuration(false);
        await tester.pumpAndSettle();
        expect(find.text('-2:28'), findsOneWidget);

        // Classic NCS Visualizer button is hidden by default and shows when enabled
        expect(
          find.byKey(const Key('now_playing_ncs_visualizer_button')),
          findsNothing,
        );
        await container
            .read(appSettingsProvider.notifier)
            .setClassicShowNcsVisualizer(true);
        await tester.pumpAndSettle();
        expect(
          find.byKey(const Key('now_playing_ncs_visualizer_button')),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'App Settings exposes Player, Gestures & Lyrics page and indexes new settings in search',
      (WidgetTester tester) async {
        SharedPreferences.setMockInitialValues(<String, Object>{});
        tester.view.physicalSize = const Size(393, 852);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final container = ProviderContainer();
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: SkiftTheme.light(),
              darkTheme: SkiftTheme.dark(),
              themeMode: ThemeMode.dark,
              home: const ProfileMenuSheet(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Classic UI profile sheet shows large "Settings" header matching MinX-M3E
        expect(find.byKey(const Key('classic_settings_header')), findsOneWidget);
        expect(
          find.descendant(
            of: find.byKey(const Key('classic_settings_header')),
            matching: find.text('Settings'),
          ),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('classic_settings_close_btn')),
          findsOneWidget,
        );

        await tester.tap(find.byKey(const Key('profile_app_settings_item')));
        await tester.pumpAndSettle();

        // Open Player, Gestures & Lyrics
        final playerExpBtn = find.byKey(
          const Key('settings_section_player_experience_btn'),
        );
        await tester.ensureVisible(playerExpBtn);
        await tester.pumpAndSettle();
        await tester.tap(playerExpBtn);
        await tester.pumpAndSettle();

        expect(
          find.byKey(const Key('settings_page_player_experience')),
          findsOneWidget,
        );

        // Toggle Show Total Duration
        await tester.tap(
          find.byKey(const Key('settings_player_show_total_duration_toggle')),
        );
        await tester.pumpAndSettle();
        expect(
          container.read(appSettingsProvider).playerShowTotalDuration,
          isTrue,
        );

        // Switch Double-Tap Cover Action to Seek
        final seekOpt = find.byKey(const Key('settings_double_tap_seek'));
        await tester.ensureVisible(seekOpt);
        await tester.pumpAndSettle();
        await tester.tap(seekOpt);
        await tester.pumpAndSettle();
        expect(
          container.read(appSettingsProvider).playerDoubleTapAction,
          PlayerDoubleTapAction.seek,
        );

        // Switch Lyrics Alignment to Center
        final centerAlign = find.byKey(const Key('settings_lyrics_align_center'));
        await tester.ensureVisible(centerAlign);
        await tester.pumpAndSettle();
        await tester.tap(centerAlign);
        await tester.pumpAndSettle();
        expect(
          container.read(appSettingsProvider).lyricsAlignment,
          LyricsTextAlignment.center,
        );

        // Return to App Settings hub & verify live Settings Search finds new settings
        await tester.tap(
          find.bySemanticsLabel('Close player, gestures and lyrics settings'),
        );
        await tester.pumpAndSettle();

        final searchField = find.byKey(const Key('app_settings_search_input'));
        await tester.enterText(searchField, 'total duration');
        await tester.pumpAndSettle();
        expect(find.text('Show Total Duration in Player'), findsOneWidget);

        await tester.enterText(searchField, 'hearing volume limiter');
        await tester.pumpAndSettle();
        expect(find.text('Safe Hearing Volume Limiter'), findsOneWidget);
      },
    );
  });
}
