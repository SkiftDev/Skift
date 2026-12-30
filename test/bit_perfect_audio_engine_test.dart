import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:skift_app/core/audio/audio_engine_ffi.dart';
import 'package:skift_app/core/audio/skift_audio_controller.dart';
import 'package:skift_app/core/config/app_config.dart';
import 'package:skift_app/core/models/lyrics_document.dart';
import 'package:skift_app/core/models/media_track.dart';
import 'package:skift_app/core/network/direct_soundcloud_client.dart';
import 'package:skift_app/core/network/direct_ytmusic_client.dart';
import 'package:skift_app/core/network/resolved_audio_stream.dart';
import 'package:skift_app/core/providers/skift_providers.dart';
import 'package:skift_app/core/theme/skift_theme.dart';
import 'package:skift_app/features/player/now_playing_sheet.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _StubAudioController extends SkiftAudioController {
  _StubAudioController({
    required super.readConfig,
    required super.readFx,
    required super.ytMusicClient,
    required super.soundCloudClient,
    required PlaybackState initialState,
  }) : super(autoHydrateLastPlayed: false) {
    state = initialState;
  }

  bool bitPerfectNotified = false;

  @override
  Future<void> onBitPerfectModeChanged(bool enabled) async {
    bitPerfectNotified = enabled;
  }
}

class _FakeUsbDirectBridge implements PlatformAudioEngineBridge {
  AudioEngineTelemetry _state = const AudioEngineTelemetry();
  bool _hwVolBypass = false;

  void attachUsbDac({
    required String deviceName,
    bool hardwareVolumeSupported = true,
  }) {
    _state = _state.copyWith(
      outputMode: AudioOutputMode.usbDirect,
      deviceName: deviceName,
      outputSampleRate: _state.sourceSampleRate,
      outputBitDepth: _state.sourceBitDepth,
      isBitPerfectActive: _state.bitPerfectEnabled,
      hardwareVolumeSupported: hardwareVolumeSupported,
      isHardwareVolume: hardwareVolumeSupported && !_hwVolBypass,
      hardwareVolumePercent: _hwVolBypass ? 100 : _state.hardwareVolumePercent,
      activeUrbsInFlight: 80,
      feedbackHz: _state.sourceSampleRate * 1.00003,
      clockSourceId: 0x05,
      activeAltSetting: 2,
      nativeLibraryLoaded: true,
    );
  }

  @override
  bool get isNativeLoaded => false;

  @override
  AudioEngineTelemetry getTelemetry() => _state;

  @override
  void setBitPerfectEnabled(bool enabled) {
    _state = _state.copyWith(
      bitPerfectEnabled: enabled,
      isBitPerfectActive: enabled && _state.isDirectOutput,
    );
  }

  @override
  bool setHardwareVolume(int percent) {
    if (!_state.isHardwareVolume) return false;
    _state = _state.copyWith(hardwareVolumePercent: percent.clamp(0, 100));
    return true;
  }

  @override
  void setHardwareVolumeBypass(bool bypass) {
    _hwVolBypass = bypass;
    if (_state.isDirectOutput) {
      _state = _state.copyWith(
        isHardwareVolume: _state.hardwareVolumeSupported && !bypass,
        hardwareVolumePercent: bypass ? 100 : _state.hardwareVolumePercent,
      );
    }
  }

  @override
  void setSourceMetadata({
    required String codecName,
    required int sampleRate,
    required int bitDepth,
    required int channels,
    required int bitrateKbps,
  }) {
    final isDirect = _state.isDirectOutput;
    _state = _state.copyWith(
      codecName: codecName,
      sourceSampleRate: sampleRate,
      sourceBitDepth: bitDepth,
      sourceChannels: channels,
      bitrateKbps: bitrateKbps,
      outputSampleRate: isDirect ? sampleRate : 48000,
      outputBitDepth: isDirect ? bitDepth : 16,
    );
  }

  @override
  void dispose() {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const sampleTrack = MediaTrack(
    id: 'flac_hi_res_192',
    provider: TrackProvider.ytmusic,
    title: 'Acoustic Reference Master',
    artist: 'Cayin Studio Test',
    album: 'Master Tape 192',
    artworkUrl: '',
    durationSec: 214,
  );

  const flac192Stream = ResolvedAudioStream(
    url: 'https://example.invalid/master.flac',
    mimeType: 'audio/flac',
    codec: 'FLAC',
    source: 'monochrome',
    providerId: 'monochrome',
    container: 'FLAC',
    bitrateKbps: 5400,
    sampleRateHz: 192000,
    bitDepth: 24,
    channels: 2,
    isLossless: true,
    isHiRes: true,
  );

  const aacStream = ResolvedAudioStream(
    url: 'https://example.invalid/stream.m4a',
    mimeType: 'audio/mp4',
    codec: 'AAC-LC',
    source: 'ytmusic',
    providerId: 'ytmusic',
    container: 'M4A',
    bitrateKbps: 130,
    sampleRateHz: 44100,
    bitDepth: 16,
    channels: 2,
    isLossless: false,
    isHiRes: false,
  );

  group('AudioEngineTelemetry pure formatting', () {
    test('formats lossless FLAC 24-bit/192 kHz and lossy AAC-LC specs accurately', () {
      const flacTel = AudioEngineTelemetry(
        codecName: 'FLAC',
        sourceSampleRate: 192000,
        sourceBitDepth: 24,
        sourceChannels: 2,
      );
      expect(
        formatDynamicAudioSpecRow(flacTel, activeStream: flac192Stream),
        'FLAC · 24-bit / 192 kHz · Lossless',
      );

      const aacTel = AudioEngineTelemetry(
        codecName: 'AAC-LC',
        sourceSampleRate: 44100,
        sourceBitDepth: 16,
        sourceChannels: 2,
        bitrateKbps: 130,
      );
      expect(
        formatDynamicAudioSpecRow(aacTel, activeStream: aacStream),
        'AAC-LC · 44.1 kHz · 130 kbps · Stereo',
      );
    });

    test('formats output path pill for USB Direct and Standard Audio', () {
      expect(
        formatOutputPathLabel(const AudioEngineTelemetry()),
        'Standard Audio',
      );
      expect(
        formatOutputPathLabel(
          const AudioEngineTelemetry(
            outputMode: AudioOutputMode.usbDirect,
            deviceName: 'Cayin RU7',
          ),
        ),
        'USB Direct · Cayin RU7',
      );
    });

    test('computes fader lock vs UAC 2.0 hardware volume modes cleanly', () {
      const fixedMode = AudioEngineTelemetry(
        outputMode: AudioOutputMode.usbDirect,
        isBitPerfectActive: true,
        isHardwareVolume: false,
      );
      expect(fixedMode.isFaderLockedFixed, isTrue);
      expect(fixedMode.usesHardwareVolumeFader, isFalse);

      const hwVolMode = AudioEngineTelemetry(
        outputMode: AudioOutputMode.usbDirect,
        isBitPerfectActive: true,
        isHardwareVolume: true,
        hardwareVolumeSupported: true,
        hardwareVolumePercent: 72,
      );
      expect(hwVolMode.isFaderLockedFixed, isFalse);
      expect(hwVolMode.usesHardwareVolumeFader, isTrue);
    });
  });

  testWidgets(
    'Bit-Perfect & USB Direct console drives UAC 2.0 HW volume, Fixed 100% lock, and Signal Path with zero test/demo UI',
    (tester) async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        'skift_player_appearance_v1': 'vinyl_deck',
        'skift_minimal_color_scheme_v1': true,
      });

      final settingsCtrl = AppSettingsNotifier();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 30)),
      );

      final fakeBridge = _FakeUsbDirectBridge();
      final container = ProviderContainer(
        overrides: [
          appSettingsProvider.overrideWith((ref) => settingsCtrl),
          audioEngineProvider.overrideWith((ref) {
            final ctrl = AudioEngineController(bridge: fakeBridge);
            final playback = ref.read(audioControllerProvider);
            ctrl.syncSourceFromPlayback(
              activeStream: playback.activeStream,
              track: playback.currentTrack,
            );
            return ctrl;
          }),
          audioControllerProvider.overrideWith(
            (ref) => _StubAudioController(
              readConfig: () => const SkiftAppConfig(apiBaseUrl: ''),
              readFx: () => ref.read(audioFxProvider),
              ytMusicClient: DirectYtMusicClient(),
              soundCloudClient: DirectSoundCloudClient(),
              initialState: const PlaybackState(
                currentTrack: sampleTrack,
                queue: [sampleTrack],
                queueIndex: 0,
                isPlaying: true,
                position: Duration(seconds: 12),
                duration: Duration(seconds: 214),
                activeStream: flac192Stream,
              ),
            ),
          ),
          activeTrackLyricsProvider(sampleTrack).overrideWith(
            (ref) async => const LyricsDocument.empty(),
          ),
        ],
      );
      addTearDown(container.dispose);

      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: SkiftTheme.dark(minimal: true),
            home: const Scaffold(body: NowPlayingSheet()),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 220));

      // Initial state: FLAC 24-bit/192 kHz spec row, Standard Audio output, zero WAX/A-B/Mock DAC/Bit-Perfect/Signal Path console buttons
      expect(find.text('FLAC · 24-bit / 192 kHz · Lossless'), findsOneWidget);
      expect(find.text('Standard Audio'), findsOneWidget);
      expect(find.byKey(const Key('vinyl_console_bit_perfect_button')), findsNothing);
      expect(find.byKey(const Key('vinyl_console_signal_path_button')), findsNothing);
      expect(find.byKey(const Key('vinyl_console_wax_button')), findsNothing);
      expect(find.byKey(const Key('vinyl_console_ab_loop_button')), findsNothing);
      expect(find.byKey(const Key('vinyl_console_mock_dac_button')), findsNothing);
      expect(find.textContaining('MOCK DAC'), findsNothing);
      expect(find.byKey(const Key('vinyl_bit_perfect_spec_icon')), findsNothing);

      // Engage automatic Bit-Perfect + attach physical USB Direct DAC -> active Bit-Perfect SVG icon + USB Direct strip updates
      container.read(audioEngineProvider.notifier).setBitPerfectEnabled(true);
      fakeBridge.attachUsbDac(deviceName: 'Cayin RU7');
      container.read(audioEngineProvider.notifier).refreshTelemetry();
      await tester.pump();

      expect(find.text('USB Direct · Cayin RU7'), findsOneWidget);
      expect(find.byKey(const Key('vinyl_bit_perfect_spec_icon')), findsOneWidget);
      expect(find.byKey(const Key('vinyl_footer_dac_icon')), findsOneWidget);
      expect(find.byKey(const Key('vinyl_footer_dac_spec_badge')), findsOneWidget);
      expect(find.text('192 kHz · 1:1'), findsOneWidget);

      // UAC 2.0 Feature Unit hardware volume routing via mechanical fader
      final faderRect = tester.getRect(
        find.byKey(const Key('vinyl_console_volume_fader')),
      );
      await tester.tapAt(
        Offset(faderRect.left + faderRect.width * 0.65, faderRect.center.dy),
      );
      await tester.pump();
      expect(
        container.read(audioEngineProvider).hardwareVolumePercent,
        inInclusiveRange(60, 70),
      );

      // Tap mid-screen audio spec row -> opens Signal Path Modal Bottom Sheet
      await tester.tap(find.byKey(const Key('vinyl_stream_telemetry_row')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));

      expect(find.byKey(const Key('signal_path_modal_sheet')), findsOneWidget);
      expect(find.byKey(const Key('signal_path_step_icon_01')), findsOneWidget);
      expect(find.byKey(const Key('signal_path_step_icon_02')), findsOneWidget);
      expect(find.byKey(const Key('signal_path_step_icon_03')), findsOneWidget);
      expect(find.byKey(const Key('signal_path_step_icon_04')), findsOneWidget);
      expect(find.text('BIT-PERFECT 1:1'), findsOneWidget);
      expect(find.text('BYPASSED'), findsOneWidget);
      expect(find.text('USB DIRECT'), findsWidgets);
      expect(find.text('Bypassed (Auto Bit-Perfect)'), findsOneWidget);
      expect(find.byKey(const Key('signal_path_fx_bypass_toggle')), findsOneWidget);
      expect(find.text('Direct USB (libusbdac UAC 1.0–3.0)'), findsOneWidget);
      expect(find.byKey(const Key('signal_path_fidelity_score')), findsOneWidget);
      expect(find.text('FIDELITY SCORE'), findsOneWidget);
      // Zero Mock DAC or SHA-256 demo controls exist
      expect(find.byKey(const Key('signal_path_verify_sha256_button')), findsNothing);
      expect(find.textContaining('SHA-256'), findsNothing);
      expect(find.textContaining('Mock'), findsNothing);

      // Verify every left-side step node (01..04) is positioned on the left and
      // vertically centered against its corresponding stage card
      for (final idx in const ['01', '02', '03', '04']) {
        final stepFinder = find.byKey(Key('signal_path_step_$idx'));
        final cardFinder = find.byKey(Key('signal_path_card_$idx'));
        expect(stepFinder, findsOneWidget);
        expect(cardFinder, findsOneWidget);
        final stepCenter = tester.getCenter(stepFinder);
        final cardRect = tester.getRect(cardFinder);
        expect(stepCenter.dx, lessThan(cardRect.left));
        expect(stepCenter.dy, closeTo(cardRect.center.dy, 0.5));
      }

      // Verify zero circular dot/bullet indicators exist inside the Signal Path sheet
      final circleDots = find.descendant(
        of: find.byKey(const Key('signal_path_modal_sheet')),
        matching: find.byWidgetPredicate((w) {
          if (w is Container && w.decoration is BoxDecoration) {
            return (w.decoration! as BoxDecoration).shape == BoxShape.circle;
          }
          return false;
        }),
      );
      expect(circleDots, findsNothing);

      // Scroll Signal Path sheet to bottom and switch DAC volume stage to Fixed 100%
      final sheetList = find.descendant(
        of: find.byKey(const Key('signal_path_modal_sheet')),
        matching: find.byType(ListView),
      );
      await tester.drag(sheetList, const Offset(0, -320));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      await tester.drag(sheetList, const Offset(0, -320));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));

      // Switch DAC volume stage to Fixed 100% -> confirm safety guard dialog
      await tester.tap(
        find.byKey(const Key('signal_path_hw_volume_mode_toggle')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('fixed_usb_vol_warning_dialog')),
        findsOneWidget,
      );
      await tester.tap(
        find.byKey(const Key('fixed_usb_vol_confirm_enable')),
      );
      await tester.pumpAndSettle();

      // Dismiss modal bottom sheet and verify locked fader on Now Playing
      Navigator.of(
        tester.element(find.byKey(const Key('signal_path_modal_sheet'))),
      ).pop();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));

      expect(
        find.byKey(const Key('vinyl_console_volume_lock_icon')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('vinyl_console_volume_fixed_badge')),
        findsOneWidget,
      );
      expect(find.text('FIXED · 100%'), findsOneWidget);

      // Check the DAC and lock strip separately from album and appearance controls.
      expect(find.byKey(const Key('vinyl_turntable_console_strip')), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const Key('vinyl_turntable_console_strip')),
          matching: find.byType(Icon),
        ),
        findsNothing,
      );

      // Tap bottom output indicator -> opens Signal Path sheet too
      // The protective fixed-volume warning temporarily covers the footer.
      await tester.pump(const Duration(seconds: 8));
      await tester.pump(const Duration(milliseconds: 450));
      await tester.tap(find.byKey(const Key('vinyl_hires_footer_badge')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.byKey(const Key('signal_path_modal_sheet')), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Classic (normal) player exposes Bit-Perfect toggle and Signal Path buttons cleanly without overflow',
    (tester) async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        'skift_player_appearance_v1': 'classic',
        'skift_minimal_color_scheme_v1': true,
      });

      final settingsCtrl = AppSettingsNotifier();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 30)),
      );

      final fakeBridge = _FakeUsbDirectBridge();
      final container = ProviderContainer(
        overrides: [
          appSettingsProvider.overrideWith((ref) => settingsCtrl),
          audioEngineProvider.overrideWith((ref) {
            final ctrl = AudioEngineController(bridge: fakeBridge);
            final playback = ref.read(audioControllerProvider);
            ctrl.syncSourceFromPlayback(
              activeStream: playback.activeStream,
              track: playback.currentTrack,
            );
            return ctrl;
          }),
          audioControllerProvider.overrideWith(
            (ref) => _StubAudioController(
              readConfig: () => const SkiftAppConfig(apiBaseUrl: ''),
              readFx: () => ref.read(audioFxProvider),
              ytMusicClient: DirectYtMusicClient(),
              soundCloudClient: DirectSoundCloudClient(),
              initialState: const PlaybackState(
                currentTrack: sampleTrack,
                queue: [sampleTrack],
                queueIndex: 0,
                isPlaying: true,
                position: Duration(seconds: 12),
                duration: Duration(seconds: 214),
                activeStream: flac192Stream,
              ),
            ),
          ),
          activeTrackLyricsProvider(sampleTrack).overrideWith(
            (ref) async => const LyricsDocument.empty(),
          ),
        ],
      );
      addTearDown(container.dispose);

      tester.view.physicalSize = const Size(360, 780);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: SkiftTheme.dark(minimal: true),
            home: const Scaffold(body: NowPlayingSheet()),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 220));

      expect(find.byKey(const Key('now_playing_fullscreen_root')), findsOneWidget);
      expect(find.byKey(const Key('now_playing_bit_perfect_button')), findsNothing);
      expect(find.byKey(const Key('now_playing_signal_path_button')), findsNothing);
      expect(find.text('BIT-PERFECT'), findsNothing);
      expect(find.text('SIGNAL PATH'), findsNothing);

      // Open MORE menu -> Signal Path is present (no manual Bit-Perfect toggle)
      await tester.tap(find.byKey(const Key('now_playing_more_button')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.byKey(const Key('now_playing_more_bit_perfect')), findsNothing);
      expect(find.byKey(const Key('now_playing_more_signal_path')), findsOneWidget);

      // Tap Signal path in MORE -> opens SignalPathSheet with 1-click FX bypass toggle
      await tester.tap(find.byKey(const Key('now_playing_more_signal_path')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.byKey(const Key('signal_path_modal_sheet')), findsOneWidget);
      expect(find.byKey(const Key('signal_path_fx_bypass_toggle')), findsOneWidget);
      expect(container.read(audioFxProvider).masterBypass, isFalse);
      await tester.ensureVisible(
        find.byKey(const Key('signal_path_fx_bypass_toggle')),
      );
      await tester.pump();
      await tester.tap(find.byKey(const Key('signal_path_fx_bypass_toggle')));
      await tester.pump();
      expect(container.read(audioFxProvider).masterBypass, isTrue);
    },
  );
}
