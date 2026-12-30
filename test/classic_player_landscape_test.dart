import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:skift_app/core/audio/skift_audio_controller.dart';
import 'package:skift_app/core/config/app_config.dart';
import 'package:skift_app/core/models/app_ui_style.dart';
import 'package:skift_app/core/models/audio_fx_state.dart';
import 'package:skift_app/core/models/media_track.dart';
import 'package:skift_app/core/network/direct_soundcloud_client.dart';
import 'package:skift_app/core/network/direct_ytmusic_client.dart';
import 'package:skift_app/core/network/resolved_audio_stream.dart';
import 'package:skift_app/core/providers/skift_providers.dart';
import 'package:skift_app/core/theme/skift_theme.dart';
import 'package:skift_app/features/player/now_playing_sheet.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeClassicAudioController extends SkiftAudioController {
  _FakeClassicAudioController({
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

  @override
  ValueListenable<Duration> get positionListenable => _posNotifier;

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
    SharedPreferences.setMockInitialValues(<String, Object>{
      'skift_player_appearance_v1': 'classic',
      'skift_reduce_motion_v1': true,
    });
  });

  const sampleTrack = MediaTrack(
    id: 'classic_track_01',
    title: 'Afterglow Nocturne (Extended Mix)',
    artist: 'Skift Studio Orchestra',
    album: 'Midnight Pressing',
    provider: TrackProvider.local,
    localFilePath: '/music/afterglow.flac',
    durationSec: 248,
  );

  const hiResStream = ResolvedAudioStream(
    id: 'local_flac:classic',
    url: '/music/afterglow.flac',
    mimeType: 'audio/flac',
    codec: 'FLAC',
    source: 'local_flac',
    providerId: 'local',
    bitrateKbps: 2420,
    sampleRateHz: 96000,
    bitDepth: 24,
    channels: 2,
    isLossless: true,
    isHiRes: true,
  );

  testWidgets('AppleX keeps playback controls and appearance shortcuts',
      (tester) async {
    SharedPreferences.setMockInitialValues({
      'skift_app_ui_style_v1': 'apple_x',
      'skift_reduce_motion_v1': true,
    });
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          audioControllerProvider.overrideWith(
            (ref) => _FakeClassicAudioController(
              readConfig: () => const SkiftAppConfig(apiBaseUrl: ''),
              readFx: () => ref.read(audioFxProvider),
              ytMusicClient: DirectYtMusicClient(),
              soundCloudClient: DirectSoundCloudClient(),
              initialState: const PlaybackState(
                currentTrack: sampleTrack,
                queue: [sampleTrack],
                queueIndex: 0,
                duration: Duration(seconds: 248),
                activeStream: hiResStream,
              ),
            ),
          ),
        ],
        child: MaterialApp(
          theme: SkiftTheme.dark(uiStyle: AppUiStyle.appleX),
          home: const NowPlayingSheet(),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const Key('now_playing_style_pill')), findsOneWidget);
    expect(find.byKey(const Key('classic_player_appearance_button')), findsOneWidget);
    await tester.tap(find.byKey(const Key('now_playing_more_button')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Sound & FX'), findsOneWidget);
    expect(find.byKey(const Key('now_playing_more_appearance')), findsOneWidget);
  });

  testWidgets(
    'Classic player renders responsive landscape split without overflow across phone, tablet, and desktop sizes',
    (tester) async {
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
                return _FakeClassicAudioController(
                  readConfig: () => const SkiftAppConfig(apiBaseUrl: ''),
                  readFx: () => ref.read(audioFxProvider),
                  ytMusicClient: DirectYtMusicClient(),
                  soundCloudClient: DirectSoundCloudClient(),
                  initialState: const PlaybackState(
                    currentTrack: sampleTrack,
                    queue: [sampleTrack],
                    queueIndex: 0,
                    isPlaying: true,
                    position: Duration(seconds: 45),
                    duration: Duration(seconds: 248),
                    activeStream: hiResStream,
                  ),
                );
              }),
            ],
            child: MaterialApp(
              theme: SkiftTheme.dark(),
              home: const NowPlayingSheet(),
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 220));

        expect(find.byKey(const Key('classic_landscape_layout')), findsOneWidget);
        expect(
          find.byKey(const Key('classic_player_appearance_button')),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      }
    },
  );

  testWidgets(
    'Immersive Glass player renders responsive landscape split without overflow across phone, tablet, and desktop sizes',
    (tester) async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        'skift_player_appearance_v1': 'immersive_glass',
        'skift_reduce_motion_v1': true,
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
                return _FakeClassicAudioController(
                  readConfig: () => const SkiftAppConfig(apiBaseUrl: ''),
                  readFx: () => ref.read(audioFxProvider),
                  ytMusicClient: DirectYtMusicClient(),
                  soundCloudClient: DirectSoundCloudClient(),
                  initialState: const PlaybackState(
                    currentTrack: sampleTrack,
                    queue: [sampleTrack],
                    queueIndex: 0,
                    isPlaying: true,
                    position: Duration(seconds: 45),
                    duration: Duration(seconds: 248),
                    activeStream: hiResStream,
                  ),
                );
              }),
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
          find.byKey(const Key('immersive_landscape_layout')),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      }
    },
  );

  testWidgets(
    'Classic Mixify renders responsive landscape split in cover and lyrics modes across phone, tablet, and desktop sizes',
    (tester) async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        'skift_player_appearance_v1': 'classic',
        'skift_classic_player_style_v1': 'mixify',
        'skift_reduce_motion_v1': true,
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
        Size(568, 320),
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
                return _FakeClassicAudioController(
                  readConfig: () => const SkiftAppConfig(apiBaseUrl: ''),
                  readFx: () => ref.read(audioFxProvider),
                  ytMusicClient: DirectYtMusicClient(),
                  soundCloudClient: DirectSoundCloudClient(),
                  initialState: const PlaybackState(
                    currentTrack: sampleTrack,
                    queue: [sampleTrack],
                    queueIndex: 0,
                    isPlaying: true,
                    position: Duration(seconds: 45),
                    duration: Duration(seconds: 248),
                    activeStream: hiResStream,
                  ),
                );
              }),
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
          find.byKey(const Key('classic_mixify_landscape_layout')),
          findsOneWidget,
        );
        expect(find.byKey(const Key('classic_mixify_controls')), findsOneWidget);
        expect(find.byKey(const Key('mixify_volume_slider')), findsOneWidget);
        expect(find.byKey(const Key('mixify_progress_scrubber')), findsOneWidget);
        expect(
          find.byKey(const Key('classic_right_sidebar')),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);

        // Toggle inline Lyrics split mode and verify zero overflow & controls stay visible
        await tester.tap(find.byKey(const Key('now_playing_lyrics_button')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));

        expect(
          find.byKey(const Key('mixify_apple_lyrics_stage')),
          findsOneWidget,
        );
        expect(find.byKey(const Key('classic_mixify_controls')), findsOneWidget);
        expect(find.byKey(const Key('classic_right_sidebar')), findsOneWidget);
        expect(tester.takeException(), isNull);

        // Close lyrics back to cover mode for next viewport iteration
        await tester.tap(find.byKey(const Key('now_playing_lyrics_button')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        expect(tester.takeException(), isNull);
      }
    },
  );

  testWidgets(
    'Aurelia player renders responsive landscape split without overflow across phone, tablet, and desktop sizes',
    (tester) async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        'skift_player_appearance_v1': 'aurelia',
        'skift_reduce_motion_v1': true,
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
        Size(568, 320),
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
                return _FakeClassicAudioController(
                  readConfig: () => const SkiftAppConfig(apiBaseUrl: ''),
                  readFx: () => ref.read(audioFxProvider),
                  ytMusicClient: DirectYtMusicClient(),
                  soundCloudClient: DirectSoundCloudClient(),
                  initialState: const PlaybackState(
                    currentTrack: sampleTrack,
                    queue: [sampleTrack],
                    queueIndex: 0,
                    isPlaying: true,
                    position: Duration(seconds: 45),
                    duration: Duration(seconds: 248),
                    activeStream: hiResStream,
                  ),
                );
              }),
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
          find.byKey(const Key('aurelia_landscape_layout')),
          findsOneWidget,
        );
        expect(find.byKey(const Key('aurelia_lyrics_preview')), findsOneWidget);
        expect(find.byKey(const Key('aurelia_fav_button')), findsOneWidget);
        expect(find.byKey(const Key('aurelia_more_button')), findsOneWidget);
        expect(tester.takeException(), isNull);
      }
    },
  );
}
