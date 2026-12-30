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
import 'package:skift_app/core/theme/skift_theme.dart';
import 'package:skift_app/features/player/now_playing_sheet.dart';
import 'package:skift_app/features/player/widgets/player_appearance_selector.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeLumaAudioController extends SkiftAudioController {
  _FakeLumaAudioController({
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
  int toggleMuteCalls = 0;
  final List<int> skipToQueueCalls = <int>[];
  final List<Duration> seekCalls = <Duration>[];
  final List<double> volumeCalls = <double>[];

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
  Future<void> skipToQueueItem(int index) async {
    skipToQueueCalls.add(index);
    if (index >= 0 && index < state.queue.length) {
      state = state.copyWith(
        currentTrack: state.queue[index],
        queueIndex: index,
      );
    }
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
  Future<void> setPlayerVolume(double volume) async {
    final clamped = volume.clamp(0.0, 2.0);
    volumeCalls.add(clamped);
    state = state.copyWith(playerVolume: clamped);
  }

  @override
  Future<void> toggleMute() async {
    toggleMuteCalls++;
    final next = state.playerVolume > 0.01 ? 0.0 : 1.0;
    state = state.copyWith(playerVolume: next);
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

  const track1 = MediaTrack(
    id: 'luma_track_01',
    title: 'Midnight Glass',
    artist: 'Sora & The Field',
    album: 'Nocturne Sessions',
    provider: TrackProvider.local,
    localFilePath: '/music/midnight_glass.flac',
    durationSec: 226,
  );

  const track2 = MediaTrack(
    id: 'luma_track_02',
    title: 'Moss & Telemetry',
    artist: 'Kaelen Vey',
    album: 'Deep Focus Vol. II',
    provider: TrackProvider.local,
    localFilePath: '/music/moss_telemetry.flac',
    durationSec: 254,
  );

  const track3 = MediaTrack(
    id: 'luma_track_03',
    title: 'Stillwater Resonance',
    artist: 'Nora Lin',
    album: 'Luma Acoustics',
    provider: TrackProvider.local,
    localFilePath: '/music/stillwater.flac',
    durationSec: 198,
  );

  const hiResStream = ResolvedAudioStream(
    id: 'local_flac:luma',
    url: '/music/midnight_glass.flac',
    mimeType: 'audio/flac',
    codec: 'FLAC',
    source: 'local_flac',
    providerId: 'local',
    bitrateKbps: 2840,
    sampleRateHz: 96000,
    bitDepth: 24,
    channels: 2,
    isLossless: true,
    isHiRes: true,
  );

  const syncedLyrics = LyricsDocument(
    found: true,
    source: 'test_lrc',
    plainLyrics: 'Soft light bends across the quiet floor\nHold the needle',
    syncedLines: [
      LyricLine(
        timestamp: Duration(seconds: 15),
        text: 'Soft light bends across the quiet floor',
      ),
      LyricLine(
        timestamp: Duration(seconds: 40),
        text: 'Hold the needle where the warm waves pour',
      ),
    ],
  );

  test(
    'MusicPlayerAppearance.lumaAura, LumaAuraShape & LumaAuraPolarity persist via AppSettingsNotifier',
    () async {
      expect(
        MusicPlayerAppearance.fromId('luma_aura'),
        MusicPlayerAppearance.lumaAura,
      );
      expect(LumaAuraShape.fromId('wave'), LumaAuraShape.wave);
      expect(LumaAuraShape.fromId('unknown'), LumaAuraShape.lotus);
      expect(
        LumaAuraPolarity.fromId('daylight_split'),
        LumaAuraPolarity.daylightSplit,
      );

      final resolved = LumaAuraShape.auto.resolveForSeed('luma_track_01');
      expect(resolved, isNot(LumaAuraShape.auto));

      final ctrl = AppSettingsNotifier();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      await ctrl.setPlayerAppearance(MusicPlayerAppearance.lumaAura);
      await ctrl.setLumaAuraShape(LumaAuraShape.prism);
      await ctrl.setLumaAuraPolarity(LumaAuraPolarity.daylightSplit);

      expect(ctrl.state.playerAppearance, MusicPlayerAppearance.lumaAura);
      expect(ctrl.state.lumaAuraShape, LumaAuraShape.prism);
      expect(ctrl.state.lumaAuraPolarity, LumaAuraPolarity.daylightSplit);

      final hydrated = AppSettingsNotifier();
      await Future<void>.delayed(const Duration(milliseconds: 40));
      expect(hydrated.state.playerAppearance, MusicPlayerAppearance.lumaAura);
      expect(hydrated.state.lumaAuraShape, LumaAuraShape.prism);
      expect(hydrated.state.lumaAuraPolarity, LumaAuraPolarity.daylightSplit);
    },
  );

  testWidgets(
    'MusicPlayerAppearanceSelector renders Luma Aura cleanly on 360px and exposes Vinyl + Luma toggles',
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

      final lumaTile =
          find.byKey(const Key('player_appearance_option_luma_aura'));
      expect(lumaTile, findsOneWidget);

      await tester.tap(lumaTile);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 220));

      expect(selected, MusicPlayerAppearance.lumaAura);
      expect(
        find.byKey(const Key('player_appearance_selected_border_luma_aura')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('vinyl_deck_speed_selector')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('vinyl_deck_full_cover_toggle')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('luma_aura_shape_selector')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('luma_aura_polarity_toggle')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('luma_vinyl_only_toggle')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'LumaAuraPlayerView renders full Portrait UI with Vinyl parity, flash lyrics, scrubber, volume & polarity toggle',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      SharedPreferences.setMockInitialValues(<String, Object>{
        'skift_player_appearance_v1': 'luma_aura',
        'skift_reduce_motion_v1': true,
      });
      final settingsCtrl = await tester.runAsync(() async {
        final ctrl = AppSettingsNotifier();
        await Future<void>.delayed(const Duration(milliseconds: 25));
        return ctrl;
      });
      expect(settingsCtrl, isNotNull);

      final fakeAudio = _FakeLumaAudioController(
        readConfig: () => const SkiftAppConfig(apiBaseUrl: ''),
        readFx: () => AudioFxState(),
        ytMusicClient: DirectYtMusicClient(),
        soundCloudClient: DirectSoundCloudClient(),
        initialState: const PlaybackState(
          currentTrack: track1,
          queue: [track1, track2, track3],
          queueIndex: 0,
          isPlaying: true,
          position: Duration(seconds: 22),
          duration: Duration(seconds: 226),
          activeStream: hiResStream,
          playerVolume: 1.0,
        ),
      );

      final container = ProviderContainer(
        overrides: [
          appSettingsProvider.overrideWith((ref) => settingsCtrl!),
          audioControllerProvider.overrideWith((ref) => fakeAudio),
          activeTrackLyricsProvider(track1).overrideWith(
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
            home: const Scaffold(
              body: NowPlayingSheet(),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 220));

      expect(find.byKey(const Key('luma_aura_player_root')), findsOneWidget);
      expect(find.byKey(const Key('luma_aura_platter_stage')), findsOneWidget);
      expect(find.byKey(const Key('luma_deck_disc_touch_area')), findsOneWidget);
      expect(find.byKey(const Key('luma_dot_scrubber')), findsOneWidget);
      expect(find.byKey(const Key('luma_scrubber_lens_pill')), findsOneWidget);
      expect(
        find.byKey(const Key('luma_turntable_console_strip')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('luma_sidebar_favorite_button')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('luma_sidebar_spin_toggle')),
        findsOneWidget,
      );
      expect(find.byKey(const Key('luma_sidebar_controls')), findsNothing);
      expect(find.byKey(const Key('luma_bottom_dock')), findsOneWidget);

      // Synced flash lyric line updates smoothly with SVG lyrics icon (no star)
      // and FLAC lossless badge renders Apple Lossless SVG logo
      expect(find.byKey(const Key('luma_apple_lossless_logo')), findsOneWidget);
      expect(find.byKey(const Key('luma_lyrics_svg_icon')), findsOneWidget);

      final firstLyric = tester.widget<RichText>(
        find.byKey(const Key('luma_flash_lyric_active_text')),
      );
      expect(
        firstLyric.text.toPlainText(),
        contains('Soft light bends across the quiet floor'),
      );
      expect(firstLyric.text.toPlainText(), isNot(contains('✦')));

      fakeAudio.setTestPosition(const Duration(seconds: 44));
      await tester.pump(const Duration(milliseconds: 80));
      final secondLyric = tester.widget<RichText>(
        find.byKey(const Key('luma_flash_lyric_active_text')),
      );
      expect(
        secondLyric.text.toPlainText(),
        contains('Hold the needle where the warm waves pour'),
      );
      await tester.pump(const Duration(milliseconds: 260));

      // Transport controls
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

      // Vinyl parity: RPM cycle + Aura shape cycle + Spin toggle + Bit-Perfect toggle
      expect(
        container.read(appSettingsProvider).vinylDeckSpeed,
        VinylDeckSpeed.drift,
      );
      await tester.tap(find.byKey(const Key('luma_stage_rpm_pill')));
      await tester.pump();
      expect(
        container.read(appSettingsProvider).vinylDeckSpeed,
        VinylDeckSpeed.slow,
      );

      expect(
        container.read(appSettingsProvider).lumaAuraShape,
        LumaAuraShape.lotus,
      );
      await tester.tap(find.byKey(const Key('luma_stage_shape_pill')));
      await tester.pump();
      expect(
        container.read(appSettingsProvider).lumaAuraShape,
        LumaAuraShape.wave,
      );

      await tester.tap(find.byKey(const Key('luma_sidebar_spin_toggle')));
      await tester.pump();
      expect(container.read(appSettingsProvider).vinylDeckSpinEnabled, isFalse);

      expect(
        find.byKey(const Key('luma_console_bit_perfect_button')),
        findsNothing,
      );
      expect(
        find.byKey(const Key('luma_console_signal_path_button')),
        findsNothing,
      );
      expect(container.read(audioEngineProvider).bitPerfectEnabled, isTrue);

      // Polarity switch: Obsidian -> Chroma Split
      await tester.tap(find.byKey(const Key('luma_polarity_toggle_button')));
      await tester.pump(const Duration(milliseconds: 120));
      expect(
        container.read(appSettingsProvider).lumaAuraPolarity,
        LumaAuraPolarity.daylightSplit,
      );

      // Vinyl-Only Stage toggle hides platter backdrop card while keeping vinyl disc
      expect(
        find.byKey(const Key('luma_platter_backdrop_card')),
        findsOneWidget,
      );
      await container.read(appSettingsProvider.notifier).setLumaVinylOnly(true);
      await tester.pump(const Duration(milliseconds: 120));
      expect(find.byKey(const Key('luma_platter_backdrop_card')), findsNothing);
      expect(find.byKey(const Key('luma_deck_disc_touch_area')), findsOneWidget);

      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'LumaAuraPlayerView renders Slide 5 Landscape Split with Staggered Queue Rail & short landscape cleanly',
    (tester) async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        'skift_player_appearance_v1': 'luma_aura',
        'skift_reduce_motion_v1': true,
      });
      final settingsCtrl = await tester.runAsync(() async {
        final ctrl = AppSettingsNotifier();
        await Future<void>.delayed(const Duration(milliseconds: 25));
        return ctrl;
      });
      expect(settingsCtrl, isNotNull);

      final fakeAudio = _FakeLumaAudioController(
        readConfig: () => const SkiftAppConfig(apiBaseUrl: ''),
        readFx: () => AudioFxState(),
        ytMusicClient: DirectYtMusicClient(),
        soundCloudClient: DirectSoundCloudClient(),
        initialState: const PlaybackState(
          currentTrack: track1,
          queue: [track1, track2, track3],
          queueIndex: 0,
          isPlaying: true,
          position: Duration(seconds: 30),
          duration: Duration(seconds: 226),
          activeStream: hiResStream,
          playerVolume: 1.0,
        ),
      );

      final container = ProviderContainer(
        overrides: [
          appSettingsProvider.overrideWith((ref) => settingsCtrl!),
          audioControllerProvider.overrideWith((ref) => fakeAudio),
          activeTrackLyricsProvider(track1).overrideWith(
            (ref) async => syncedLyrics,
          ),
        ],
      );
      addTearDown(container.dispose);

      // 1. Wide Landscape / Tablet (Slide 5 3-zone layout with Queue Rail)
      tester.view.physicalSize = const Size(960, 540);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: SkiftTheme.dark(),
            home: const Scaffold(
              body: NowPlayingSheet(),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 220));

      expect(find.byKey(const Key('luma_aura_split_layout')), findsOneWidget);
      expect(
        find.byKey(const Key('luma_signal_telemetry_bento')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('luma_queue_timeline_rail')),
        findsOneWidget,
      );

      // Tap upcoming queue tile 02 -> skipToQueueItem(1)
      await tester.tap(find.byKey(const Key('luma_queue_rail_item_1')));
      await tester.pump();
      expect(fakeAudio.skipToQueueCalls, contains(1));
      expect(tester.takeException(), isNull);

      // 2. Compact, Short Phone, Tablet, and Desktop Landscape zero-overflow checks
      for (final size in const <Size>[
        Size(640, 360),
        Size(844, 390),
        Size(915, 412),
        Size(1024, 768),
        Size(1280, 800),
        Size(360, 640),
      ]) {
        tester.view.physicalSize = size;
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 120));
        expect(find.byKey(const Key('luma_aura_player_root')), findsOneWidget);
        expect(tester.takeException(), isNull);
      }
    },
  );
}
