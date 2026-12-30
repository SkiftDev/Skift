import 'dart:math' as math;

import 'package:skift_app/features/player/widgets/horizon_ambient.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:skift_app/core/audio/skift_audio_controller.dart';
import 'package:skift_app/core/config/app_config.dart';
import 'package:skift_app/core/models/audio_fx_state.dart';
import 'package:skift_app/core/models/lyrics_document.dart';
import 'package:skift_app/core/models/media_track.dart';
import 'package:skift_app/core/models/player_appearance.dart';
import 'package:skift_app/core/network/direct_soundcloud_client.dart';
import 'package:skift_app/core/network/direct_ytmusic_client.dart';
import 'package:skift_app/core/network/resolved_audio_stream.dart';
import 'package:skift_app/core/providers/skift_providers.dart';
import 'package:skift_app/core/theme/cover_color_extractor.dart';
import 'package:skift_app/core/theme/skift_theme.dart';
import 'package:skift_app/features/player/now_playing_sheet.dart';
import 'package:skift_app/features/player/player_visibility.dart';
import 'package:skift_app/features/player/widgets/kinetic_word_lyrics.dart';
import 'package:skift_app/features/player/widgets/horizon_nightcore_lyrics.dart';
import 'package:skift_app/features/player/widgets/horizon_noir_player_view.dart';
import 'package:skift_app/features/player/widgets/player_appearance_selector.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeHorizonAudioController extends SkiftAudioController {
  _FakeHorizonAudioController({
    required super.readConfig,
    required super.readFx,
    required super.ytMusicClient,
    required super.soundCloudClient,
    PlaybackState? initialState,
  }) {
    if (initialState != null) {
      state = initialState;
      _posNotifier.value = initialState.position;
    }
  }

  final ValueNotifier<Duration> _posNotifier = ValueNotifier<Duration>(
    Duration.zero,
  );
  int togglePlayPauseCalls = 0;
  int skipNextCalls = 0;
  int skipPreviousCalls = 0;
  int toggleShuffleCalls = 0;
  int cycleRepeatCalls = 0;
  final List<Duration> seekCalls = <Duration>[];

  @override
  ValueListenable<Duration> get positionListenable => _posNotifier;

  void setTestPosition(Duration pos) {
    state = state.copyWith(position: pos);
    _posNotifier.value = pos;
  }

  @override
  Future<void> seek(Duration position) async {
    seekCalls.add(position);
    state = state.copyWith(position: position);
    _posNotifier.value = position;
  }

  // The platform player emits its initial idle state after construction.
  void startTestPlayback() => state = state.copyWith(isPlaying: true);

  @override
  Future<void> togglePlayPause() async {
    togglePlayPauseCalls++;
    state = state.copyWith(isPlaying: !state.isPlaying);
  }

  @override
  Future<void> skipNext() async {
    skipNextCalls++;
  }

  @override
  Future<void> skipPrevious() async {
    skipPreviousCalls++;
  }

  @override
  void toggleShuffle() {
    toggleShuffleCalls++;
    state = state.copyWith(isShuffled: !state.isShuffled);
  }

  @override
  void cycleRepeatMode() {
    cycleRepeatCalls++;
    final next = switch (state.repeatMode) {
      PlaybackRepeatMode.off => PlaybackRepeatMode.all,
      PlaybackRepeatMode.all => PlaybackRepeatMode.one,
      PlaybackRepeatMode.one => PlaybackRepeatMode.off,
    };
    state = state.copyWith(repeatMode: next);
  }

  @override
  Future<void> applySoundLabFx(AudioFxState fx) async {}

  @override
  void dispose() {
    _posNotifier.dispose();
    super.dispose();
  }
}

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  const sampleTrack = MediaTrack(
    id: 'horizon_track_01',
    title: 'Over the Horizon',
    artist: 'Skift Ensemble',
    album: 'Black Cliff Sessions',
    provider: TrackProvider.local,
    localFilePath: '/music/over_the_horizon.flac',
    durationSec: 285,
  );

  const nextTrack = MediaTrack(
    id: 'horizon_track_02',
    title: 'Midnight Tide',
    artist: 'Skift Ensemble',
    album: 'Black Cliff Sessions',
    provider: TrackProvider.local,
    localFilePath: '/music/midnight_tide.flac',
    durationSec: 214,
  );

  const hiResStream = ResolvedAudioStream(
    id: 'local_flac:horizon',
    url: '/music/over_the_horizon.flac',
    mimeType: 'audio/flac',
    codec: 'FLAC',
    source: 'local_flac',
    providerId: 'local',
    bitrateKbps: 2116,
    sampleRateHz: 96000,
    bitDepth: 24,
    channels: 2,
    isLossless: true,
    isHiRes: true,
  );

  const syncedLyrics = LyricsDocument(
    found: true,
    source: 'test_lrc',
    plainLyrics:
        'The waves beat on the rocks\nIt is coming from afar\nBlack cliff',
    syncedLines: [
      LyricLine(
        timestamp: Duration(seconds: 20),
        text: 'The waves beat on the rocks',
      ),
      LyricLine(
        timestamp: Duration(seconds: 40),
        text: 'It is coming from afar, black cliff',
      ),
    ],
  );

  test(
    'MusicPlayerAppearance.horizonNoir round-trips and persists via AppSettingsController',
    () async {
      expect(
        MusicPlayerAppearance.fromId('horizon_noir'),
        MusicPlayerAppearance.horizonNoir,
      );

      final ctrl = AppSettingsNotifier();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      // Classic defaults to Adaptive Player Theme OFF; Horizon defaults to ON.
      expect(ctrl.state.playerAdaptiveColor, isFalse);
      expect(ctrl.state.effectivePlayerAdaptiveColor, isFalse);
      expect(ctrl.state.horizonAdaptiveColor, isTrue);

      await ctrl.setPlayerAppearance(MusicPlayerAppearance.horizonNoir);
      expect(ctrl.state.playerAppearance, MusicPlayerAppearance.horizonNoir);
      expect(ctrl.state.effectivePlayerAdaptiveColor, isTrue);
      // Switching to Horizon does not flip Classic/other themes ON.
      expect(ctrl.state.playerAdaptiveColor, isFalse);

      final hydrated = AppSettingsNotifier();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(
        hydrated.state.playerAppearance,
        MusicPlayerAppearance.horizonNoir,
      );
      expect(hydrated.state.effectivePlayerAdaptiveColor, isTrue);

      // User can still explicitly turn Adaptive Player Theme OFF on Horizon
      // and have that preference persist across restarts.
      await hydrated.setPlayerAdaptiveColor(false);
      expect(hydrated.state.horizonAdaptiveColor, isFalse);
      expect(hydrated.state.effectivePlayerAdaptiveColor, isFalse);

      final hydratedOff = AppSettingsNotifier();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(hydratedOff.state.horizonAdaptiveColor, isFalse);
      expect(hydratedOff.state.effectivePlayerAdaptiveColor, isFalse);
    },
  );

  testWidgets(
    'MusicPlayerAppearanceSelector renders Horizon option cleanly on 360px and exposes Flash Lyrics toggle',
    (tester) async {
      tester.view.physicalSize = const Size(360, 660);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      MusicPlayerAppearance? selected;

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: SkiftTheme.dark(),
            home: Scaffold(
              body: Padding(
                padding: const EdgeInsets.all(16),
                child: MusicPlayerAppearanceSelector(
                  onSelected: (value) => selected = value,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 120));

      final horizonTile =
          find.byKey(const Key('player_appearance_option_horizon_noir'));
      expect(horizonTile, findsOneWidget);

      await tester.tap(horizonTile);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 220));

      expect(selected, MusicPlayerAppearance.horizonNoir);
      expect(
        find.byKey(const Key('player_appearance_selected_border_horizon_noir')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('horizon_flashing_lyrics_toggle')),
        findsOneWidget,
      );
      // Selecting Horizon shows Adaptive Player Theme enabled by default
      expect(
        find.text('Adapts glow & backdrop to track cover color'),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('horizon_flash_lyrics_style_selector')),
        findsOneWidget,
      );
      await tester.tap(
        find.byKey(const Key('horizon_flash_style_nightcore_kinetic')),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 180));
      expect(find.text('Bold two-tier motion'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'HorizonNoirPlayerView renders flash lyrics, 8 right-rail controls, BIT-PERFECT dock toggle, and cream pill',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      SharedPreferences.setMockInitialValues(<String, Object>{
        'skift_player_appearance_v1': 'horizon_noir',
      });
      final settingsCtrl = await tester.runAsync(() async {
        final ctrl = AppSettingsNotifier();
        await Future<void>.delayed(const Duration(milliseconds: 25));
        return ctrl;
      });
      expect(settingsCtrl, isNotNull);

      late _FakeHorizonAudioController fakeAudio;
      late ProviderContainer container;

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appSettingsProvider.overrideWith((ref) => settingsCtrl!),
            audioControllerProvider.overrideWith((ref) {
              fakeAudio = _FakeHorizonAudioController(
                readConfig: () => const SkiftAppConfig(apiBaseUrl: ''),
                readFx: () => ref.read(audioFxProvider),
                ytMusicClient: DirectYtMusicClient(),
                soundCloudClient: DirectSoundCloudClient(),
                initialState: const PlaybackState(
                  currentTrack: sampleTrack,
                  queue: [sampleTrack, nextTrack],
                  queueIndex: 0,
                  isPlaying: true,
                  position: Duration(seconds: 24),
                  duration: Duration(seconds: 285),
                  activeStream: hiResStream,
                ),
              );
              return fakeAudio;
            }),
            activeTrackLyricsProvider(sampleTrack).overrideWith(
              (ref) async => syncedLyrics,
            ),
          ],
          child: Builder(
            builder: (context) {
              container = ProviderScope.containerOf(context);
              return MaterialApp(
                theme: SkiftTheme.dark(),
                home: const NowPlayingSheet(),
              );
            },
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 220));

      expect(find.byKey(const Key('horizon_noir_player_root')), findsOneWidget);
      expect(
          find.byKey(const Key('horizon_flash_lyrics_stage')), findsOneWidget,);
      expect(
          find.byKey(const Key('horizon_music_controls_rail')), findsOneWidget,);
      expect(find.byKey(const Key('horizon_feature_dock')), findsOneWidget);
      expect(find.byKey(const Key('horizon_visualizer_button')), findsNothing);
      expect(find.byKey(const Key('horizon_bottom_pill')), findsOneWidget);

      // Verify live synced flash lyric displays active line, updates on seek,
      // and keeps the HORIZON stamp fixed inside the white paper background
      final stampTopBefore =
          tester.getTopLeft(find.byKey(const Key('horizon_vertical_stamp'))).dy;
      expect(stampTopBefore, inInclusiveRange(844 * 0.28, 844 * 0.35));

      final lyricRich = tester.widget<RichText>(
        find.byKey(const Key('horizon_flash_lyric_active_text')),
      );
      expect(lyricRich.text.toPlainText(),
          contains('The waves beat on the rocks'),);

      fakeAudio.setTestPosition(const Duration(seconds: 44));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 240));
      final updatedLyricRich = tester.widget<RichText>(
        find.byKey(const Key('horizon_flash_lyric_active_text')),
      );
      expect(
        updatedLyricRich.text.toPlainText(),
        contains('It is coming from afar, black cliff'),
      );
      final stampTopAfter =
          tester.getTopLeft(find.byKey(const Key('horizon_vertical_stamp'))).dy;
      expect(stampTopAfter, moreOrLessEquals(stampTopBefore, epsilon: 0.01));

      // Verify all 8 right-rail sidebar buttons share the exact same left alignment
      const railKeys = <Key>[
        Key('now_playing_play_pause'),
        Key('now_playing_next_button'),
        Key('now_playing_prev_button'),
        Key('now_playing_shuffle_button'),
        Key('now_playing_repeat_button'),
        Key('now_playing_heart_button'),
        Key('now_playing_queue_button'),
        Key('now_playing_lyrics_button'),
      ];
      final expectedLeftDx = tester.getTopLeft(find.byKey(railKeys.first)).dx;
      expect(expectedLeftDx, greaterThan(390 * 0.76));
      for (final key in railKeys) {
        expect(
          tester.getTopLeft(find.byKey(key)).dx,
          moreOrLessEquals(expectedLeftDx, epsilon: 0.01),
        );
      }

      // Verify right-rail music controls are wired
      await tester.tap(find.byKey(const Key('now_playing_play_pause')));
      await tester.pump();
      expect(fakeAudio.togglePlayPauseCalls, 1);

      await tester.tap(find.byKey(const Key('now_playing_next_button')));
      await tester.pump();
      expect(fakeAudio.skipNextCalls, 1);

      await tester.tap(find.byKey(const Key('now_playing_prev_button')));
      await tester.pump();
      expect(fakeAudio.skipPreviousCalls, 1);

      await tester.tap(find.byKey(const Key('now_playing_shuffle_button')));
      await tester.pump();
      expect(fakeAudio.toggleShuffleCalls, 1);

      await tester.tap(find.byKey(const Key('now_playing_repeat_button')));
      await tester.pump();
      expect(fakeAudio.cycleRepeatCalls, 1);

      // Verify Apple Lossless logo, FLAC kbps readout, and looping playing animation
      expect(find.byKey(const Key('horizon_lossless_logo')), findsOneWidget);
      expect(find.textContaining('2116 KBPS'), findsOneWidget);
      expect(find.byKey(const Key('horizon_playing_loop_anim')), findsOneWidget);

      // Verify BIT-PERFECT and SIGNAL buttons are removed from the dock
      // (Bit-Perfect is automatic; Signal Path lives in the MORE menu)
      expect(find.byKey(const Key('horizon_bit_perfect_button')), findsNothing);
      expect(find.byKey(const Key('horizon_signal_path_button')), findsNothing);
      expect(container.read(audioEngineProvider).bitPerfectEnabled, isTrue);
      expect(find.text('Bit-Perfect'), findsOneWidget);
      expect(
        find.byKey(const Key('horizon_bit_perfect_status_icon')),
        findsOneWidget,
      );

      // Verify wavy scrubber and redesigned Up Next queue dock card
      expect(find.byKey(const Key('horizon_wavy_scrubber')), findsOneWidget);
      expect(find.textContaining('UP NEXT'), findsOneWidget);
      expect(find.textContaining('Midnight Tide'), findsOneWidget);
      await tester.tap(find.byKey(const Key('horizon_pill_action_button')));
      await tester.pump();
      expect(fakeAudio.skipNextCalls, 2);

      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'HorizonNoirPlayerView renders without overflow on compact portrait (360x640) and landscape (844x390)',
    (tester) async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        'skift_player_appearance_v1': 'horizon_noir',
      });
      final settingsCtrl = await tester.runAsync(() async {
        final ctrl = AppSettingsNotifier();
        await Future<void>.delayed(const Duration(milliseconds: 25));
        return ctrl;
      });
      expect(settingsCtrl, isNotNull);

      for (final viewport in const [Size(360, 640), Size(844, 390)]) {
        tester.view.physicalSize = viewport;
        tester.view.devicePixelRatio = 1.0;

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              appSettingsProvider.overrideWith((ref) => settingsCtrl!),
              audioControllerProvider.overrideWith((ref) {
                return _FakeHorizonAudioController(
                  readConfig: () => const SkiftAppConfig(apiBaseUrl: ''),
                  readFx: () => ref.read(audioFxProvider),
                  ytMusicClient: DirectYtMusicClient(),
                  soundCloudClient: DirectSoundCloudClient(),
                  initialState: const PlaybackState(
                    currentTrack: sampleTrack,
                    queue: [sampleTrack, nextTrack],
                    queueIndex: 0,
                    isPlaying: false,
                    position: Duration(seconds: 25),
                    duration: Duration(seconds: 285),
                    activeStream: hiResStream,
                  ),
                );
              }),
              activeTrackLyricsProvider(sampleTrack).overrideWith(
                (ref) async => syncedLyrics,
              ),
            ],
            child: MaterialApp(
              theme: SkiftTheme.dark(),
              home: const NowPlayingSheet(),
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 220));

        expect(
            find.byKey(const Key('horizon_noir_player_root')), findsOneWidget,);
        expect(tester.takeException(), isNull);
      }

      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
    },
  );

  testWidgets(
    'HorizonNoirPlayerView animates word-synced kinetic flash lyrics cleanly across frames',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      const wordSyncedDoc = LyricsDocument(
        found: true,
        source: 'test_word_lrc',
        plainLyrics: 'Firestarter burning bright tonight',
        syncedLines: [
          LyricLine(
            timestamp: Duration(seconds: 10),
            endTime: Duration(seconds: 14),
            text: 'Firestarter burning bright tonight',
            words: [
              LyricWord(
                start: Duration(milliseconds: 10000),
                end: Duration(milliseconds: 10500),
                text: 'Fire',
              ),
              LyricWord(
                start: Duration(milliseconds: 10500),
                end: Duration(milliseconds: 11200),
                text: 'starter ',
              ),
              LyricWord(
                start: Duration(milliseconds: 11200),
                end: Duration(milliseconds: 12000),
                text: 'burning ',
              ),
              LyricWord(
                start: Duration(milliseconds: 12000),
                end: Duration(milliseconds: 12800),
                text: 'bright ',
              ),
              LyricWord(
                start: Duration(milliseconds: 12800),
                end: Duration(milliseconds: 13800),
                text: 'tonight',
              ),
            ],
          ),
        ],
      );

      SharedPreferences.setMockInitialValues(<String, Object>{
        'skift_player_appearance_v1': 'horizon_noir',
      });
      final settingsCtrl = await tester.runAsync(() async {
        final ctrl = AppSettingsNotifier();
        await Future<void>.delayed(const Duration(milliseconds: 25));
        return ctrl;
      });
      expect(settingsCtrl, isNotNull);

      late _FakeHorizonAudioController fakeAudio;

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appSettingsProvider.overrideWith((ref) => settingsCtrl!),
            audioControllerProvider.overrideWith((ref) {
              fakeAudio = _FakeHorizonAudioController(
                readConfig: () => const SkiftAppConfig(apiBaseUrl: ''),
                readFx: () => ref.read(audioFxProvider),
                ytMusicClient: DirectYtMusicClient(),
                soundCloudClient: DirectSoundCloudClient(),
                initialState: const PlaybackState(
                  currentTrack: sampleTrack,
                  queue: [sampleTrack, nextTrack],
                  queueIndex: 0,
                  isPlaying: true,
                  position: Duration(milliseconds: 10750),
                  duration: Duration(seconds: 285),
                  activeStream: hiResStream,
                ),
              );
              return fakeAudio;
            }),
            activeTrackLyricsProvider(sampleTrack).overrideWith(
              (ref) async => wordSyncedDoc,
            ),
          ],
          child: MaterialApp(
            navigatorObservers: [PlayerRouteObserver()],
            theme: SkiftTheme.dark(),
            home: const NowPlayingSheet(),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 180));

      expect(
        find.byKey(const Key('horizon_flash_lyric_word_sync')),
        findsOneWidget,
      );
      // Syllable tokens "Fire" + "starter " must cluster into intact "Firestarter"
      final paragraph = tester.widget<KineticWordSyncParagraph>(
        find.byKey(const Key('horizon_flash_lyric_word_sync')),
      );
      expect(
        paragraph.clusters.map((cluster) => cluster.text),
        ['Firestarter', 'burning', 'bright', 'tonight'],
      );
      expect(find.textContaining('WORD SYNC'), findsOneWidget);

      // Advance playback mid-word to exercise the painted highlight and spring lift
      fakeAudio.setTestPosition(const Duration(milliseconds: 11600));
      await tester.pump(const Duration(milliseconds: 60));
      await tester.pump(const Duration(milliseconds: 120));
      expect(tester.takeException(), isNull);

      fakeAudio.startTestPlayback();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      final lyrics = find.byKey(const Key('horizon_flash_lyric_word_sync'));
      // Horizon leads the audio by 30 ms for word highlighting.
      double lyricTime() =>
          tester.widget<KineticWordSyncParagraph>(lyrics).effectiveMs - 30;
      await tester.pump(const Duration(milliseconds: 700));
      fakeAudio.setTestPosition(const Duration(milliseconds: 12400));
      await tester.pump();
      final settled = tester.widget<KineticWordSyncParagraph>(lyrics);
      final beforeSweep = lyricTime();
      for (var i = 0; i < 8; i++) {
        await tester.pump(const Duration(milliseconds: 16));
        expect(tester.widget<KineticWordSyncParagraph>(lyrics), same(settled));
      }
      expect(lyricTime(), greaterThan(beforeSweep));
      final light = find.byKey(const Key('horizon_ambient_light'));
      final lightPaint = find.descendant(
        of: light, matching: find.byType(CustomPaint),
      );
      final wave = (tester.widget<CustomPaint>(lightPaint).painter!
              as HorizonBokehSheenPainter)
          .waveAnimation!;
      final art = find.byKey(const Key('horizon_static_artwork'));
      expect(tester.widget(art), isA<RepaintBoundary>());
      expect(tester.widget(light), isA<RepaintBoundary>());
      final before = wave.value;
      await tester.pump(const Duration(milliseconds: 100));
      expect(wave.value, isNot(before));
      final navigator = Navigator.of(tester.element(lyrics));
      navigator.push<void>(
        PageRouteBuilder<void>(
          opaque: false,
          pageBuilder: (_, __, ___) => const SizedBox.expand(),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      final frozen = lyricTime();
      final hiddenPhase = wave.value;
      fakeAudio.setTestPosition(const Duration(milliseconds: 13200));
      await tester.pump(const Duration(seconds: 5));
      expect(lyricTime(), frozen);
      expect(wave.value, hiddenPhase);

      navigator.pop();
      await tester.pump();
      expect(lyricTime(), 13200);
      await tester.pump(const Duration(milliseconds: 16));
      expect(lyricTime(), inInclusiveRange(13200, 13216));
      await tester.pump(const Duration(milliseconds: 16));
      expect(lyricTime(), inInclusiveRange(13216, 13232));
      await tester.pump(const Duration(milliseconds: 400));
      expect(wave.value, isNot(hiddenPhase));
      await tester.tap(find.byKey(const Key('now_playing_queue_button')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      final behindQueue = lyricTime();
      final queuePhase = wave.value;
      fakeAudio.setTestPosition(const Duration(milliseconds: 10400));
      await tester.pump(const Duration(seconds: 2));
      expect(lyricTime(), behindQueue);
      expect(wave.value, queuePhase);
      await tester.binding.handlePopRoute();
      await tester.pump();
      expect(lyricTime(), 10400);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'HorizonNoirPlayerView adapts main paper background to cover color when Adaptive Player Theme is enabled',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final fakeAudio = _FakeHorizonAudioController(
        readConfig: () => const SkiftAppConfig(apiBaseUrl: ''),
        readFx: () => AudioFxState(),
        ytMusicClient: DirectYtMusicClient(),
        soundCloudClient: DirectSoundCloudClient(),
        initialState: const PlaybackState(
          currentTrack: sampleTrack,
          queue: [sampleTrack, nextTrack],
          queueIndex: 0,
          isPlaying: false,
          position: Duration(seconds: 24),
          duration: Duration(seconds: 285),
          activeStream: hiResStream,
        ),
      );

      final sunsetAtmosphere = CoverAtmosphere.fromSeedColor(
        const Color(0xFFD94A7A),
      );

      SharedPreferences.setMockInitialValues(<String, Object>{
        'skift_horizon_cover_transition_style_v1': 'normal_fade',
      });
      final container = ProviderContainer(
        overrides: [
          audioControllerProvider.overrideWith((ref) => fakeAudio),
          activeTrackLyricsProvider(sampleTrack).overrideWith(
            (ref) async => syncedLyrics,
          ),
        ],
      );
      addTearDown(container.dispose);
      container.read(appSettingsProvider);
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 25)),
      );
      await tester.runAsync(
        () => container
            .read(appSettingsProvider.notifier)
            .setHorizonCoverTransitionStyle(
              HorizonCoverTransitionStyle.normalFade,
            ),
      );

      Widget buildView({required bool adaptiveEnabled}) {
        return UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            // Even under Minimal theme, Adaptive Player Theme must tint paper
            theme: SkiftTheme.dark(minimal: true),
            home: Scaffold(
              body: HorizonNoirPlayerView(
                track: sampleTrack,
                playback: fakeAudio.state,
                controller: fakeAudio,
                fx: AudioFxState(),
                atmosphere: sunsetAtmosphere,
                adaptiveColorEnabled: adaptiveEnabled,
                isFav: false,
                isVideoStageActive: false,
                showDoubleTapHeart: false,
                onDismiss: () {},
                onToggleFavorite: ({bool showBurst = false}) {},
                onOpenAppearancePicker: () {},
                onOpenMore: () {},
                onOpenLyrics: () {},
                onOpenFx: () {},
                onOpenQueue: () {},
              ),
            ),
          ),
        );
      }

      // 1. Adaptive OFF -> default warm ivory paper (#F6EFEA)
      await tester.pumpWidget(buildView(adaptiveEnabled: false));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 420));
      final defaultPaper = tester
          .widget<ColoredBox>(find.byKey(const Key('horizon_paper_canvas')))
          .color;
      expect(defaultPaper, const Color(0xFFF6EFEA));

      // 2. Adaptive ON -> distinctly tinted to the cover's rose/crimson hue
      await tester.pumpWidget(buildView(adaptiveEnabled: true));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 420));
      final adaptedPaper = tester
          .widget<ColoredBox>(find.byKey(const Key('horizon_paper_canvas')))
          .color;
      expect(adaptedPaper, isNot(const Color(0xFFF6EFEA)));
      final adaptedHsl = HSLColor.fromColor(adaptedPaper);
      expect(adaptedHsl.saturation, greaterThanOrEqualTo(0.30));
      expect(tester.takeException(), isNull);
    },
  );

  group('Horizon Kinetic Pop (Nightcore) Flash Lyrics style', () {
    test('splitNightcoreKineticPhrase mirrors two-tier Nightcore typography patterns', () {
      final s1 = splitNightcoreKineticPhrase("feels like I'm floating");
      expect(s1.leadText, "feels like I'm");
      expect(s1.heroText, 'FLOATING');

      final s2 = splitNightcoreKineticPhrase('leaves my body glowing');
      expect(s2.leadText, 'leaves my body');
      expect(s2.heroText, 'GLOWING');

      final s3 = splitNightcoreKineticPhrase('they say');
      expect(s3.leadText, 'they');
      expect(s3.heroText, 'SAY');

      final s4 = splitNightcoreKineticPhrase('be afraid');
      expect(s4.hasLead, isFalse);
      expect(s4.heroText, 'BE AFRAID');

      final s5 = splitNightcoreKineticPhrase('futuristic lover');
      expect(s5.leadText, 'futuristic');
      expect(s5.heroText, 'LOVER');

      final s6 = splitNightcoreKineticPhrase('different DNA');
      expect(s6.leadText, 'different');
      expect(s6.heroText, 'DNA');

      final s7 = splitNightcoreKineticPhrase("they don't understand you");
      expect(s7.leadText, "they don't");
      expect(s7.heroText, 'UNDERSTAND YOU');

      final s8 = splitNightcoreKineticPhrase('magnetizing');
      expect(s8.hasLead, isFalse);
      expect(s8.heroText, 'MAGNETIZING');
    });

    test('evalNightcoreImpactSpring peaks cleanly with subtle overshoot and settles to 1.0', () {
      expect(evalNightcoreImpactSpring(0.0), 0.0);
      expect(evalNightcoreImpactSpring(1.0), 1.0);
      var maxVal = 0.0;
      for (var i = 1; i < 40; i++) {
        final v = evalNightcoreImpactSpring(i / 40.0);
        expect(v, inInclusiveRange(0.0, 1.08));
        if (v > maxVal) maxVal = v;
      }
      expect(maxVal, greaterThan(1.01));
    });

    test('buildNightcoreWordTimings synthesizes ordered beat timings for standard LRC and word-synced lines', () {
      const lrcLine = LyricLine(
        timestamp: Duration(seconds: 10),
        text: "feels like I'm floating",
      );
      final timings = buildNightcoreWordTimings(
        line: lrcLine,
        nextLineStartMs: 13200,
      );
      expect(timings.length, 4);
      expect(timings[0].isHero, isFalse);
      expect(timings[3].isHero, isTrue);
      expect(timings[3].text, 'floating');
      for (var i = 1; i < timings.length; i++) {
        expect(timings[i].startMs, greaterThan(timings[i - 1].startMs));
      }
    });

    test('HorizonFlashLyricsStyle persists via AppSettingsNotifier', () async {
      final ctrl = AppSettingsNotifier();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(
        ctrl.state.horizonFlashLyricsStyle,
        HorizonFlashLyricsStyle.editorial,
      );

      await ctrl.setHorizonFlashLyricsStyle(
        HorizonFlashLyricsStyle.nightcoreKinetic,
      );
      expect(
        ctrl.state.horizonFlashLyricsStyle,
        HorizonFlashLyricsStyle.nightcoreKinetic,
      );

      final hydrated = AppSettingsNotifier();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(
        hydrated.state.horizonFlashLyricsStyle,
        HorizonFlashLyricsStyle.nightcoreKinetic,
      );
    });

    testWidgets(
      'HorizonNoirPlayerView renders Kinetic Pop Nightcore lyrics smoothly across frames & transitions on portrait, compact & landscape',
      (tester) async {
        final fakeAudio = _FakeHorizonAudioController(
          readConfig: () => const SkiftAppConfig(apiBaseUrl: ''),
          readFx: () => AudioFxState(),
          ytMusicClient: DirectYtMusicClient(),
          soundCloudClient: DirectSoundCloudClient(),
          initialState: const PlaybackState(
            currentTrack: sampleTrack,
            queue: [sampleTrack, nextTrack],
            queueIndex: 0,
            isPlaying: true,
            position: Duration(seconds: 21),
            duration: Duration(seconds: 285),
            activeStream: hiResStream,
          ),
        );

        final container = ProviderContainer(
          overrides: [
            audioControllerProvider.overrideWith((ref) => fakeAudio),
            activeTrackLyricsProvider(sampleTrack).overrideWith(
              (ref) async => const LyricsDocument(
                found: true,
                source: 'test_lrc',
                plainLyrics: "feels like I'm floating\nthey don't understand you",
                syncedLines: [
                  LyricLine(
                    timestamp: Duration(seconds: 20),
                    text: "feels like I'm floating",
                  ),
                  LyricLine(
                    timestamp: Duration(seconds: 24),
                    text: "they don't understand you",
                  ),
                ],
              ),
            ),
          ],
        );
        addTearDown(container.dispose);
        // Ensure initial async hydration finishes before applying Kinetic Pop style
        container.read(appSettingsProvider);
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 25)),
        );
        await tester.runAsync(
          () => container
              .read(appSettingsProvider.notifier)
              .setHorizonFlashLyricsStyle(
                HorizonFlashLyricsStyle.nightcoreKinetic,
              ),
        );

        for (final size in const [
          Size(390, 844),
          Size(360, 640),
          Size(844, 390),
        ]) {
          fakeAudio.setTestPosition(const Duration(seconds: 21));
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1.0;

          await tester.pumpWidget(
            UncontrolledProviderScope(
              container: container,
              child: MaterialApp(
                theme: SkiftTheme.dark(),
                home: Scaffold(
                  body: HorizonNoirPlayerView(
                    track: sampleTrack,
                    playback: fakeAudio.state,
                    controller: fakeAudio,
                    fx: AudioFxState(),
                    atmosphere: CoverAtmosphere.fromSeedColor(
                      const Color(0xFF1BD97A),
                    ),
                    adaptiveColorEnabled: true,
                    isFav: false,
                    isVideoStageActive: false,
                    showDoubleTapHeart: false,
                    onDismiss: () {},
                    onToggleFavorite: ({bool showBurst = false}) {},
                    onOpenAppearancePicker: () {},
                    onOpenMore: () {},
                    onOpenLyrics: () {},
                    onOpenFx: () {},
                    onOpenQueue: () {},
                  ),
                ),
              ),
            ),
          );
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 90));
          expect(
            find.byKey(const Key('horizon_flash_lyric_nightcore_kinetic')),
            findsOneWidget,
          );
          expect(find.text('FLOATING'), findsWidgets);
          // Next lyric line preview is hidden in Kinetic Pop mode
          expect(find.text("they don't understand you"), findsNothing);

          // Advance smoothly into second lyric line so outgoing ghost dissolves cleanly
          fakeAudio.setTestPosition(const Duration(seconds: 25));
          await tester.pump(const Duration(milliseconds: 80));
          await tester.pump(const Duration(milliseconds: 160));
          expect(find.text('UNDERSTAND'), findsWidgets);
          expect(tester.takeException(), isNull);
        }

        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      },
    );
  });

  group('HorizonNoirPlayerView responsive landscape structure', () {
    testWidgets(
      'renders structured landscape layout without overflow across compact phone, standard phone, tablet, and desktop sizes',
      (tester) async {
        SharedPreferences.setMockInitialValues(<String, Object>{
          'skift_player_appearance_v1': 'horizon_noir',
        });
        final settingsCtrl = await tester.runAsync(() async {
          final ctrl = AppSettingsNotifier();
          await Future<void>.delayed(const Duration(milliseconds: 25));
          return ctrl;
        });
        expect(settingsCtrl, isNotNull);

        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        for (final viewport in const [
          Size(640, 360),
          Size(844, 390),
          Size(915, 412),
          Size(1024, 768),
          Size(1280, 800),
        ]) {
          tester.view.physicalSize = viewport;
          tester.view.devicePixelRatio = 1.0;

          await tester.pumpWidget(
            ProviderScope(
              overrides: [
                appSettingsProvider.overrideWith((ref) => settingsCtrl!),
                audioControllerProvider.overrideWith((ref) {
                  return _FakeHorizonAudioController(
                    readConfig: () => const SkiftAppConfig(apiBaseUrl: ''),
                    readFx: () => ref.read(audioFxProvider),
                    ytMusicClient: DirectYtMusicClient(),
                    soundCloudClient: DirectSoundCloudClient(),
                    initialState: const PlaybackState(
                      currentTrack: sampleTrack,
                      queue: [sampleTrack, nextTrack],
                      queueIndex: 0,
                      isPlaying: true,
                      position: Duration(seconds: 24),
                      duration: Duration(seconds: 285),
                      activeStream: hiResStream,
                    ),
                  );
                }),
                activeTrackLyricsProvider(sampleTrack).overrideWith(
                  (ref) async => syncedLyrics,
                ),
              ],
              child: MaterialApp(
                theme: SkiftTheme.dark(),
                home: const NowPlayingSheet(),
              ),
            ),
          );
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 220));

          expect(
            find.byKey(const Key('horizon_landscape_layout')),
            findsOneWidget,
          );
          expect(
            find.byKey(const Key('horizon_paper_canvas')),
            findsOneWidget,
          );
          expect(
            find.byKey(const Key('horizon_artwork_horizon_stage')),
            findsOneWidget,
          );
          expect(
            find.byKey(const Key('horizon_flash_lyrics_stage')),
            findsOneWidget,
          );
          expect(
            find.byKey(const Key('horizon_music_controls_rail')),
            findsOneWidget,
          );
          expect(
            find.byKey(const Key('horizon_editorial_status')),
            findsOneWidget,
          );
          expect(
            find.byKey(const Key('horizon_feature_dock')),
            findsOneWidget,
          );
          expect(
            find.byKey(const Key('horizon_bottom_pill')),
            findsOneWidget,
          );

          // Standard phone landscape uses side-by-side artwork inside ivory wing
          if (viewport == const Size(844, 390)) {
            final artLeft = tester
                .getTopLeft(
                  find.byKey(const Key('horizon_artwork_horizon_stage')),
                )
                .dx;
            final lyricsLeft = tester
                .getTopLeft(find.byKey(const Key('horizon_flash_lyrics_stage')))
                .dx;
            expect(artLeft, greaterThan(lyricsLeft));
          }

          // Wide desktop landscape constrains right console width <= 520px
          if (viewport == const Size(1280, 800)) {
            final consoleWidth = tester
                .getSize(find.byKey(const Key('horizon_music_controls_rail')))
                .width;
            expect(consoleWidth, lessThanOrEqualTo(520.0));
          }

          expect(tester.takeException(), isNull);
        }
      },
    );

    testWidgets(
      'landscape transport, utility pills, and double-tap artwork actions are wired',
      (tester) async {
        tester.view.physicalSize = const Size(844, 390);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        late _FakeHorizonAudioController fakeAudio;
        var favoriteCalls = 0;
        var queueCalls = 0;
        var lyricsCalls = 0;

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              audioControllerProvider.overrideWith((ref) {
                fakeAudio = _FakeHorizonAudioController(
                  readConfig: () => const SkiftAppConfig(apiBaseUrl: ''),
                  readFx: () => ref.read(audioFxProvider),
                  ytMusicClient: DirectYtMusicClient(),
                  soundCloudClient: DirectSoundCloudClient(),
                  initialState: const PlaybackState(
                    currentTrack: sampleTrack,
                    queue: [sampleTrack, nextTrack],
                    queueIndex: 0,
                    isPlaying: true,
                    position: Duration(seconds: 24),
                    duration: Duration(seconds: 285),
                    activeStream: hiResStream,
                  ),
                );
                return fakeAudio;
              }),
              activeTrackLyricsProvider(sampleTrack).overrideWith(
                (ref) async => syncedLyrics,
              ),
            ],
            child: MaterialApp(
              theme: SkiftTheme.dark(),
              home: Scaffold(
                body: Consumer(
                  builder: (context, ref, _) {
                    final playback = ref.watch(audioControllerProvider);
                    return HorizonNoirPlayerView(
                      track: sampleTrack,
                      playback: playback,
                      controller: fakeAudio,
                      fx: AudioFxState(),
                      atmosphere: CoverAtmosphere.fromSeedColor(
                        const Color(0xFF1BD97A),
                      ),
                      adaptiveColorEnabled: true,
                      isFav: false,
                      isVideoStageActive: false,
                      showDoubleTapHeart: false,
                      onDismiss: () {},
                      onToggleFavorite: ({bool showBurst = false}) {
                        favoriteCalls++;
                      },
                      onOpenAppearancePicker: () {},
                      onOpenMore: () {},
                      onOpenLyrics: () => lyricsCalls++,
                      onOpenFx: () {},
                      onOpenQueue: () => queueCalls++,
                    );
                  },
                ),
              ),
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 180));

        await tester.tap(find.byKey(const Key('now_playing_play_pause')));
        await tester.pump();
        expect(fakeAudio.togglePlayPauseCalls, 1);

        await tester.tap(find.byKey(const Key('now_playing_prev_button')));
        await tester.pump();
        expect(fakeAudio.skipPreviousCalls, 1);

        await tester.tap(find.byKey(const Key('now_playing_next_button')));
        await tester.pump();
        expect(fakeAudio.skipNextCalls, 1);

        await tester.tap(find.byKey(const Key('now_playing_shuffle_button')));
        await tester.pump();
        expect(fakeAudio.toggleShuffleCalls, 1);

        await tester.tap(find.byKey(const Key('now_playing_repeat_button')));
        await tester.pump();
        expect(fakeAudio.cycleRepeatCalls, 1);

        await tester.tap(find.byKey(const Key('now_playing_heart_button')));
        await tester.pump();
        expect(favoriteCalls, 1);

        await tester.tap(find.byKey(const Key('now_playing_queue_button')));
        await tester.pump();
        expect(queueCalls, 1);

        await tester.tap(find.byKey(const Key('now_playing_lyrics_button')));
        await tester.pump();
        expect(lyricsCalls, 1);

        expect(tester.takeException(), isNull);
      },
    );

    test(
      'HorizonCoverTransitionStyle defaults to liquidGlass and persists via AppSettingsNotifier',
      () async {
        expect(
          HorizonCoverTransitionStyle.fromId('normal_fade'),
          HorizonCoverTransitionStyle.normalFade,
        );
        expect(
          HorizonCoverTransitionStyle.fromId('unknown_value'),
          HorizonCoverTransitionStyle.liquidGlass,
        );

        final ctrl = AppSettingsNotifier();
        await Future<void>.delayed(const Duration(milliseconds: 20));
        expect(
          ctrl.state.horizonCoverTransitionStyle,
          HorizonCoverTransitionStyle.liquidGlass,
        );

        await ctrl.setHorizonCoverTransitionStyle(
          HorizonCoverTransitionStyle.normalFade,
        );
        expect(
          ctrl.state.horizonCoverTransitionStyle,
          HorizonCoverTransitionStyle.normalFade,
        );

        final hydrated = AppSettingsNotifier();
        await Future<void>.delayed(const Duration(milliseconds: 20));
        expect(
          hydrated.state.horizonCoverTransitionStyle,
          HorizonCoverTransitionStyle.normalFade,
        );
      },
    );

    testWidgets(
      'Horizon appearance selector switches cover transition between Liquid Glass and Normal Fade',
      (tester) async {
        tester.view.physicalSize = const Size(430, 932);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final container = ProviderContainer();
        addTearDown(container.dispose);
        await container
            .read(appSettingsProvider.notifier)
            .setPlayerAppearance(MusicPlayerAppearance.horizonNoir);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: SkiftTheme.dark(),
              home: const Scaffold(
                body: SingleChildScrollView(
                  child: MusicPlayerAppearanceSelector(),
                ),
              ),
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 120));

        expect(
          find.byKey(const Key('horizon_cover_transition_selector')),
          findsOneWidget,
        );
        expect(
          container.read(appSettingsProvider).horizonCoverTransitionStyle,
          HorizonCoverTransitionStyle.liquidGlass,
        );

        await tester.tap(
          find.byKey(const Key('horizon_cover_transition_normal_fade')),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));

        expect(
          container.read(appSettingsProvider).horizonCoverTransitionStyle,
          HorizonCoverTransitionStyle.normalFade,
        );

        await tester.tap(
          find.byKey(const Key('horizon_cover_transition_liquid_glass')),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));

        expect(
          container.read(appSettingsProvider).horizonCoverTransitionStyle,
          HorizonCoverTransitionStyle.liquidGlass,
        );
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'Horizon player defaults to liquid glass transition for background and cover and toggles to normal fade in portrait and landscape',
      (tester) async {
        for (final size in const <Size>[Size(390, 844), Size(844, 390)]) {
          SharedPreferences.setMockInitialValues(<String, Object>{});
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1.0;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);

          late _FakeHorizonAudioController fakeAudio;
          final activeTrack = ValueNotifier<MediaTrack>(sampleTrack);
          addTearDown(activeTrack.dispose);

          final container = ProviderContainer(
            overrides: [
              audioControllerProvider.overrideWith((ref) {
                fakeAudio = _FakeHorizonAudioController(
                  readConfig: () => const SkiftAppConfig(apiBaseUrl: ''),
                  readFx: () => ref.read(audioFxProvider),
                  ytMusicClient: DirectYtMusicClient(),
                  soundCloudClient: DirectSoundCloudClient(),
                  initialState: const PlaybackState(
                    currentTrack: sampleTrack,
                    queue: [sampleTrack, nextTrack],
                    queueIndex: 0,
                    isPlaying: true,
                    position: Duration(seconds: 24),
                    duration: Duration(seconds: 285),
                    activeStream: hiResStream,
                  ),
                );
                return fakeAudio;
              }),
              activeTrackLyricsProvider(sampleTrack).overrideWith(
                (ref) async => syncedLyrics,
              ),
              activeTrackLyricsProvider(nextTrack).overrideWith(
                (ref) async => syncedLyrics,
              ),
            ],
          );
          addTearDown(container.dispose);

          await tester.pumpWidget(
            UncontrolledProviderScope(
              container: container,
              child: MaterialApp(
                theme: SkiftTheme.dark(),
                home: Scaffold(
                  body: ValueListenableBuilder<MediaTrack>(
                    valueListenable: activeTrack,
                    builder: (context, track, _) {
                      return Consumer(
                        builder: (context, ref, _) {
                          final playback = ref.watch(audioControllerProvider);
                          return HorizonNoirPlayerView(
                            track: track,
                            playback: playback,
                            controller: fakeAudio,
                            fx: AudioFxState(),
                            atmosphere: CoverAtmosphere.fromSeedColor(
                              track.id == sampleTrack.id
                                  ? const Color(0xFF1BD97A)
                                  : const Color(0xFF5C7CFF),
                            ),
                            adaptiveColorEnabled: true,
                            isFav: false,
                            isVideoStageActive: false,
                            showDoubleTapHeart: false,
                            onDismiss: () {},
                            onToggleFavorite: ({bool showBurst = false}) {},
                            onOpenAppearancePicker: () {},
                            onOpenMore: () {},
                            onOpenLyrics: () {},
                            onOpenFx: () {},
                            onOpenQueue: () {},
                          );
                        },
                      );
                    },
                  ),
                ),
              ),
            ),
          );
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 850));

          // Defaults to Liquid Glass mode with cover-adapted dark glass color
          expect(
            container.read(appSettingsProvider).horizonCoverTransitionStyle,
            HorizonCoverTransitionStyle.liquidGlass,
          );
          final greenGlassColor = tester
              .widget<ColoredBox>(find.byKey(const Key('horizon_paper_canvas')))
              .color;
          expect(greenGlassColor, isNot(const Color(0xFFF6EFEA)));
          expect(greenGlassColor.computeLuminance(), lessThan(0.35));
          expect(
            find.byKey(const Key('horizon_liquid_glass_background')),
            findsOneWidget,
          );
          expect(
            find.byKey(const Key('horizon_liquid_glass_cover_layer')),
            findsOneWidget,
          );
          expect(
            find.byKey(const Key('horizon_normal_fade_cover_layer')),
            findsNothing,
          );

          // Trigger a track change to exercise the smooth liquid-glass crossfade
          activeTrack.value = nextTrack;
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 300));
          await tester.pump(const Duration(milliseconds: 650));

          final blueGlassColor = tester
              .widget<ColoredBox>(find.byKey(const Key('horizon_paper_canvas')))
              .color;
          expect(blueGlassColor, isNot(greenGlassColor));
          expect(blueGlassColor.b, greaterThan(blueGlassColor.g));

          // Tap the Horizon top-bar quick toggle to switch to Normal Fade
          await tester.tap(
            find.byKey(const Key('horizon_cover_transition_toggle')),
          );
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 500));

          expect(
            container.read(appSettingsProvider).horizonCoverTransitionStyle,
            HorizonCoverTransitionStyle.normalFade,
          );
          expect(
            find.byKey(const Key('horizon_normal_fade_cover_layer')),
            findsOneWidget,
          );
          expect(
            find.byKey(const Key('horizon_liquid_glass_background')),
            findsNothing,
          );
          expect(
            find.byKey(const Key('horizon_liquid_glass_cover_layer')),
            findsNothing,
          );
          expect(tester.takeException(), isNull);
        }
      },
    );

    testWidgets(
      'Horizon mini vinyl disc spins smoothly while playing, coasts down on pause, and resumes rotation after play',
      (tester) async {
        tester.view.physicalSize = const Size(1170, 2532);
        tester.view.devicePixelRatio = 3.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        await tester.runAsync(() async {
          SharedPreferences.setMockInitialValues(<String, Object>{});
        });

        late _FakeHorizonAudioController fakeAudio;
        final container = ProviderContainer(
          overrides: [
            audioControllerProvider.overrideWith((ref) {
              fakeAudio = _FakeHorizonAudioController(
                readConfig: () => const SkiftAppConfig(apiBaseUrl: ''),
                readFx: () => ref.read(audioFxProvider),
                ytMusicClient: DirectYtMusicClient(),
                soundCloudClient: DirectSoundCloudClient(),
                initialState: const PlaybackState(
                  currentTrack: sampleTrack,
                  queue: [sampleTrack],
                  queueIndex: 0,
                  isPlaying: true,
                  position: Duration(seconds: 24),
                  duration: Duration(seconds: 285),
                  activeStream: hiResStream,
                ),
              );
              return fakeAudio;
            }),
            activeTrackLyricsProvider(sampleTrack).overrideWith(
              (ref) async => syncedLyrics,
            ),
          ],
        );
        addTearDown(container.dispose);

        double readDiscAngle() {
          final transform = tester.widget<Transform>(
            find.byKey(const Key('horizon_vinyl_spin_transform')),
          );
          return math.atan2(
            transform.transform.storage[1],
            transform.transform.storage[0],
          );
        }

        Future<void> pumpFrames(int count) async {
          for (var i = 0; i < count; i++) {
            await tester.pump(const Duration(milliseconds: 16));
          }
        }

        container.read(audioControllerProvider);
        final isPlaying = ValueNotifier<bool>(true);
        addTearDown(isPlaying.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: SkiftTheme.dark(),
              home: Scaffold(
                body: ValueListenableBuilder<bool>(
                  valueListenable: isPlaying,
                  builder: (context, playing, _) {
                    return HorizonNoirPlayerView(
                      track: sampleTrack,
                      playback: PlaybackState(
                        currentTrack: sampleTrack,
                        queue: const [sampleTrack],
                        queueIndex: 0,
                        isPlaying: playing,
                        position: const Duration(seconds: 24),
                        duration: const Duration(seconds: 285),
                        activeStream: hiResStream,
                      ),
                      controller: fakeAudio,
                      fx: AudioFxState(),
                      atmosphere: CoverAtmosphere.fromSeedColor(
                        const Color(0xFF1BD97A),
                      ),
                      adaptiveColorEnabled: true,
                      isFav: false,
                      isVideoStageActive: false,
                      showDoubleTapHeart: false,
                      onDismiss: () {},
                      onToggleFavorite: ({bool showBurst = false}) {},
                      onOpenAppearancePicker: () {},
                      onOpenMore: () {},
                      onOpenLyrics: () {},
                      onOpenFx: () {},
                      onOpenQueue: () {},
                    );
                  },
                ),
              ),
            ),
          ),
        );

        await tester.pump();
        final angleStart = readDiscAngle();
        await pumpFrames(30); // ~480ms at 60Hz
        final anglePlaying = readDiscAngle();
        expect(anglePlaying, greaterThan(angleStart + 0.1));

        final rim = find.byWidgetPredicate(
          (w) => w is CustomPaint && w.painter is HorizonSCurveRimPainter,
        );
        final wave = (tester.widget<CustomPaint>(rim).painter!
                as HorizonSCurveRimPainter)
            .waveAnimation!;
        final pausedPhase = wave.value;
        expect(pausedPhase, greaterThan(0));
        // Pause -> disc coasts smoothly to a stop
        isPlaying.value = false;
        await tester.pump();
        await pumpFrames(10);
        final angleCoasting = readDiscAngle();
        expect(angleCoasting, greaterThan(anglePlaying));

        await pumpFrames(70); // settle past coast-down
        final angleSettled1 = readDiscAngle();
        await pumpFrames(10);
        final angleSettled2 = readDiscAngle();
        expect(angleSettled2, closeTo(angleSettled1, 0.0001));
        expect(wave.value, pausedPhase);
        tester.binding.debugAssertNoTransientCallbacks('Horizon paused');
        // Resume -> disc spins again immediately without getting stuck
        isPlaying.value = true;
        await tester.pump();
        await pumpFrames(30);
        final angleResumed = readDiscAngle();
        expect((angleResumed - angleSettled2).abs(), greaterThan(0.1));
        expect(wave.value, greaterThan(pausedPhase));
        expect(tester.takeException(), isNull);
      },
    );
  });
}
