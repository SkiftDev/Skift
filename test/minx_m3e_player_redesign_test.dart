import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:skift_app/core/audio/skift_audio_controller.dart';
import 'package:skift_app/core/config/app_config.dart';
import 'package:skift_app/core/models/app_ui_style.dart';
import 'package:skift_app/core/models/audio_fx_state.dart';
import 'package:skift_app/core/models/media_track.dart';
import 'package:skift_app/core/models/player_appearance.dart';
import 'package:skift_app/core/network/direct_soundcloud_client.dart';
import 'package:skift_app/core/network/direct_ytmusic_client.dart';
import 'package:skift_app/core/network/resolved_audio_stream.dart';
import 'package:skift_app/core/providers/skift_providers.dart';
import 'package:skift_app/core/theme/skift_theme.dart';
import 'package:skift_app/features/player/now_playing_sheet.dart';
import 'package:skift_app/features/player/widgets/fx_console_sheet.dart';
import 'package:skift_app/features/player/widgets/player_appearance_selector.dart';
import 'package:skift_app/features/player/widgets/quality_picker_sheet.dart';
import 'package:skift_app/features/player/widgets/vinyl_player_svg_icons.dart';
import 'package:skift_app/shared/widgets/minx_m3e_player_kit.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakePlayerAudioController extends SkiftAudioController {
  _FakePlayerAudioController({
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
    TestWidgetsFlutterBinding.ensureInitialized();
    GoogleFonts.config.allowRuntimeFetching = false;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('com.skift.app/audio_output_events'),
      (_) async => null,
    );
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('com.skift.app/audio_output'),
      (_) async => null,
    );
  });

  const sampleTrack = MediaTrack(
    id: 'm3e_track_01',
    title: 'Ishq Mein Nadaan',
    artist: 'Skift Expressive Collective',
    album: 'Studio Sessions',
    provider: TrackProvider.local,
    localFilePath: '/music/ishq.flac',
    durationSec: 262,
  );

  const sampleTrack2 = MediaTrack(
    id: 'm3e_track_02',
    title: 'Velvet Horizon',
    artist: 'Skift Studio',
    provider: TrackProvider.local,
    localFilePath: '/music/velvet.flac',
    durationSec: 215,
  );

  const hiResStream = ResolvedAudioStream(
    id: 'local_flac:m3e',
    url: '/music/ishq.flac',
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

  PlaybackState buildPlayback({bool isPlaying = true}) {
    return const PlaybackState(
      currentTrack: sampleTrack,
      queue: [sampleTrack, sampleTrack2],
      queueIndex: 0,
      isPlaying: true,
      position: Duration(seconds: 24),
      duration: Duration(seconds: 262),
      activeStream: hiResStream,
    ).copyWith(isPlaying: isPlaying);
  }

  Widget buildHarness({
    required Widget child,
    AppSettingsNotifier? settingsCtrl,
    MinxM3eVariant variant = MinxM3eVariant.material3Expressive,
    Brightness brightness = Brightness.dark,
    bool isPlaying = true,
  }) {
    final theme = brightness == Brightness.dark
        ? SkiftTheme.dark(
            uiStyle: AppUiStyle.minxM3e,
            minxM3eVariant: variant,
          )
        : SkiftTheme.light(
            uiStyle: AppUiStyle.minxM3e,
            minxM3eVariant: variant,
          );
    return ProviderScope(
      overrides: [
        if (settingsCtrl != null)
          appSettingsProvider.overrideWith((ref) => settingsCtrl),
        audioControllerProvider.overrideWith(
          (ref) => _FakePlayerAudioController(
            readConfig: () => const SkiftAppConfig(apiBaseUrl: ''),
            readFx: () => ref.read(audioFxProvider),
            ytMusicClient: DirectYtMusicClient(),
            soundCloudClient: DirectSoundCloudClient(),
            initialState: buildPlayback(isPlaying: isPlaying),
          ),
        ),
      ],
      child: MaterialApp(
        theme: theme,
        home: Scaffold(body: child),
      ),
    );
  }

  testWidgets(
    'MinxM3eExpressivePlayButton morphs shape between paused circle and playing squircle',
    (tester) async {
      var playing = false;
      await tester.pumpWidget(
        MaterialApp(
          theme: SkiftTheme.dark(
            uiStyle: AppUiStyle.minxM3e,
            minxM3eVariant: MinxM3eVariant.material3Expressive,
          ),
          home: StatefulBuilder(
            builder: (context, setState) => Scaffold(
              body: Center(
                child: MinxM3eExpressivePlayButton(
                  isPlaying: playing,
                  isBuffering: false,
                  height: 64,
                  onTap: () => setState(() => playing = !playing),
                ),
              ),
            ),
          ),
        ),
      );

      expect(find.byIcon(Icons.play_arrow_rounded), findsOneWidget);
      var container = tester.widget<AnimatedContainer>(
        find.byType(AnimatedContainer),
      );
      expect(
        (container.decoration! as BoxDecoration).borderRadius,
        BorderRadius.circular(32),
      );

      await tester.tap(find.byType(MinxM3eExpressivePlayButton));
      await tester.pumpAndSettle();

      expect(find.byIcon(Icons.pause_rounded), findsOneWidget);
      container = tester.widget<AnimatedContainer>(
        find.byType(AnimatedContainer),
      );
      expect(
        (container.decoration! as BoxDecoration).borderRadius,
        BorderRadius.circular(64 * 0.30),
      );
    },
  );

  testWidgets(
    'VinylPlayerSvgIcon uses native Material 3 Expressive rounded icons in MinX-M3E',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: SkiftTheme.dark(
            uiStyle: AppUiStyle.minxM3e,
            minxM3eVariant: MinxM3eVariant.material3Expressive,
          ),
          home: Scaffold(
            body: Wrap(
              children: [
                for (final g in VinylPlayerGlyph.values)
                  VinylPlayerSvgIcon(g, size: 20, color: Colors.white),
              ],
            ),
          ),
        ),
      );

      expect(find.byType(Icon), findsNWidgets(VinylPlayerGlyph.values.length));
    },
  );

  for (final appearance in MusicPlayerAppearance.values) {
    testWidgets(
      'NowPlayingSheet (${appearance.id}) adapts to MinX-M3E Expressive cleanly without overflow',
      (tester) async {
        SharedPreferences.setMockInitialValues(<String, Object>{
          'skift_app_ui_style_v1': 'minx_m3e',
          'skift_minx_m3e_variant_v1': 'material3_expressive',
          'skift_player_appearance_v1': appearance.id,
          'skift_reduce_motion_v1': true,
        });

        tester.view.physicalSize = const Size(412, 915);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final settingsCtrl = await tester.runAsync(() async {
          final ctrl = AppSettingsNotifier();
          await Future<void>.delayed(const Duration(milliseconds: 30));
          return ctrl;
        });

        await tester.pumpWidget(
          buildHarness(
            settingsCtrl: settingsCtrl,
            child: const NowPlayingSheet(),
          ),
        );
        await tester.pump(const Duration(milliseconds: 250));

        expect(tester.takeException(), isNull);
        expect(find.byType(MinxM3eSpringTap), findsWidgets);
        expect(find.byIcon(Icons.style_rounded), findsWidgets);
        if (appearance != MusicPlayerAppearance.horizonNoir) {
          expect(find.byType(MinxM3eExpressivePlayButton), findsOneWidget);
        }
        if (appearance == MusicPlayerAppearance.cardStack) {
          expect(
            find.byKey(const Key('card_stack_wavy_scrubber')),
            findsOneWidget,
          );
        } else {
          expect(find.byType(MinxM3eWavyScrubber), findsOneWidget);
        }
      },
    );
  }

  testWidgets(
    'MinxM3eWavyScrubber handles tap and drag seeking cleanly',
    (tester) async {
      double? sought;
      double? lastDrag;
      await tester.pumpWidget(
        MaterialApp(
          theme: SkiftTheme.dark(
            uiStyle: AppUiStyle.minxM3e,
            minxM3eVariant: MinxM3eVariant.material3Expressive,
          ),
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 300,
                child: MinxM3eWavyScrubber(
                  progress: 0.4,
                  isPlaying: true,
                  isLive: false,
                  reduceMotion: true,
                  onDragFractionChanged: (f) => lastDrag = f,
                  onSeekFraction: (f) => sought = f,
                ),
              ),
            ),
          ),
        ),
      );

      final rect = tester.getRect(find.byType(MinxM3eWavyScrubber));
      await tester.tapAt(Offset(rect.left + rect.width * 0.75, rect.center.dy));
      await tester.pump();
      expect(sought, closeTo(0.75, 0.03));

      await tester.drag(
        find.byType(MinxM3eWavyScrubber),
        const Offset(60, 0),
      );
      await tester.pump();
      expect(lastDrag, isNull);
      expect(sought, isNotNull);
    },
  );

  testWidgets(
    'Shared player sections (More, Appearance, Lyrics, FX Lab, Queue, Audio Quality) render cleanly in MinX-M3E',
    (tester) async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        'skift_app_ui_style_v1': 'minx_m3e',
        'skift_minx_m3e_variant_v1': 'material3_expressive',
        'skift_player_appearance_v1': 'classic',
        'skift_reduce_motion_v1': true,
      });

      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final settingsCtrl = await tester.runAsync(() async {
        final ctrl = AppSettingsNotifier();
        await Future<void>.delayed(const Duration(milliseconds: 30));
        return ctrl;
      });

      // 1. Classic player + More drawer
      await tester.pumpWidget(
        buildHarness(
          settingsCtrl: settingsCtrl,
          child: const NowPlayingSheet(),
        ),
      );
      await tester.pump(const Duration(milliseconds: 250));

      await tester.tap(find.byKey(const Key('now_playing_more_button')));
      for (var i = 0; i < 18; i++) {
        await tester.pump(const Duration(milliseconds: 16));
        expect(tester.takeException(), isNull);
      }
      expect(find.byKey(const Key('now_playing_more_modal')), findsOneWidget);
      expect(find.text('Appearance'), findsOneWidget);
      expect(find.text('Sound & FX'), findsOneWidget);
      expect(find.text('AUTO'), findsNothing);
      expect(find.text('OPEN'), findsNothing);
      expect(find.text('SWITCH'), findsNothing);
      expect(find.text('INSPECT'), findsNothing);
      expect(find.byKey(const Key('now_playing_more_share')), findsOneWidget);
      expect(
        find.byKey(const Key('now_playing_more_bit_perfect')),
        findsNothing,
      );
      expect(
        find.byKey(const Key('now_playing_more_audio_output')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('now_playing_more_signal_path')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);

      // 2. Appearance drawer
      await tester.ensureVisible(
        find.byKey(const Key('now_playing_more_appearance')),
      );
      await tester.tap(find.byKey(const Key('now_playing_more_appearance')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 320));
      expect(
        find.byKey(const Key('now_playing_appearance_modal')),
        findsOneWidget,
      );
      expect(find.byType(MusicPlayerAppearanceSelector), findsOneWidget);
      expect(tester.takeException(), isNull);

      // 3. FX Console panel standalone
      await tester.pumpWidget(
        buildHarness(
          settingsCtrl: settingsCtrl,
          child: const FxConsolePanel(),
        ),
      );
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.byKey(const Key('fx_console_panel_list')), findsOneWidget);
      expect(tester.takeException(), isNull);

      // 4. Audio Quality picker standalone
      await tester.pumpWidget(
        buildHarness(
          settingsCtrl: settingsCtrl,
          child: const QualityPickerSheet(),
        ),
      );
      await tester.pump(const Duration(milliseconds: 250));
      expect(find.byKey(const Key('quality_picker_sheet')), findsOneWidget);
      expect(tester.takeException(), isNull);

      // 5. Lyrics & Queue tabs inside NowPlayingSheet
      await tester.pumpWidget(
        buildHarness(
          settingsCtrl: settingsCtrl,
          child: const NowPlayingSheet(initialTab: NowPlayingTab.lyrics),
        ),
      );
      await tester.pump(const Duration(milliseconds: 250));
      expect(find.byKey(const Key('now_playing_lyrics_modal')), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
