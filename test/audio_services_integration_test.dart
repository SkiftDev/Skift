import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:skift_app/core/audio/audio_engine_telemetry.dart';
import 'package:skift_app/core/audio/audio_pipeline_report.dart';
import 'package:skift_app/core/audio/skift_audio_controller.dart';
import 'package:skift_app/core/audio/skift_sound_lab_dsp.dart';
import 'package:skift_app/core/config/app_config.dart';
import 'package:skift_app/core/models/audio_fx_state.dart';
import 'package:skift_app/core/network/direct_soundcloud_client.dart';
import 'package:skift_app/core/network/direct_ytmusic_client.dart';
import 'package:skift_app/core/network/resolved_audio_stream.dart';
import 'package:skift_app/core/providers/skift_providers.dart';
import 'package:skift_app/core/theme/skift_theme.dart';
import 'package:skift_app/features/player/widgets/fx_console_sheet.dart';
import 'package:skift_app/features/player/widgets/quality_picker_sheet.dart';
import 'package:skift_app/features/player/widgets/signal_path_sheet.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _RecordingDsp extends SkiftSoundLabDsp {
  final List<Map<String, dynamic>> payloads = [];

  @override
  Future<bool> updateParams(
    AudioFxState fx, {
    required bool isLiveTrack,
    double? volumeBoost,
    double masterVolumeDb = 0.0,
    bool softwareMasterVolume = true,
    bool initial = false,
    bool? dspBorderGain,
    bool? dvcEnabled,
    double? noDvcHeadroomDb,
    bool? scaledLimiterThreshold,
    bool constantPower = false,
  }) async {
    payloads.add(
      SkiftSoundLabDsp.serializeParams(
        fx,
        isLiveTrack: isLiveTrack,
        volumeBoost: volumeBoost,
        masterVolumeDb: masterVolumeDb,
        softwareMasterVolume: softwareMasterVolume,
        initial: initial,
        dspBorderGain: dspBorderGain,
        dvcEnabled: dvcEnabled,
        noDvcHeadroomDb: noDvcHeadroomDb,
        scaledLimiterThreshold: scaledLimiterThreshold,
        constantPower: constantPower,
      ),
    );
    return true;
  }
}

class _SilentAudioController extends SkiftAudioController {
  _SilentAudioController({
    required super.readConfig,
    required super.readFx,
    required super.ytMusicClient,
    required super.soundCloudClient,
    required super.soundLabDsp,
  });

  @override
  Future<void> onQualityPresetChanged(StreamQuality quality) async {}
}

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  group('Audio Services state, DSP bridge, persistence & pipeline', () {
    test('catalog includes all 7 core reference services plus 6 extended engines', () {
      expect(SpatialAudioService.coreReferenceServices.map((e) => e.id), [
        'off',
        'dolby_atmos',
        'dolby_resonance',
        'dirac_live',
        'dts_x',
        'meridian',
        'thx',
      ]);
      expect(SpatialAudioService.extendedServices.map((e) => e.id), [
        'sony_360ra',
        'apple_spatial',
        'auro_3d',
        'imax_enhanced',
        'waves_nx',
        'bbe_sonic',
      ]);
      for (final svc in SpatialAudioService.values) {
        expect(SpatialAudioService.fromId(svc.id), svc);
      }
      expect(SpatialAudioService.fromId('unknown_engine'), SpatialAudioService.off);
    });

    test('notifier syncs spatial service to DSP, persists, and preserves across macros', () async {
      final dsp = _RecordingDsp();
      final container = ProviderContainer(
        overrides: [
          audioControllerProvider.overrideWith(
            (ref) => _SilentAudioController(
              readConfig: () => const SkiftAppConfig(apiBaseUrl: ''),
              readFx: () => ref.read(audioFxProvider),
              ytMusicClient: DirectYtMusicClient(),
              soundCloudClient: DirectSoundCloudClient(),
              soundLabDsp: dsp,
            ),
          ),
        ],
      );
      addTearDown(container.dispose);

      container.read(audioControllerProvider.notifier);
      dsp.payloads.clear();

      final fxCtrl = container.read(audioFxProvider.notifier);
      fxCtrl.setSpatialAudioService(SpatialAudioService.dtsX);
      expect(container.read(audioFxProvider).spatialAudioService, SpatialAudioService.dtsX);
      expect(container.read(audioFxProvider).isSpatialActive, isTrue);
      expect(dsp.payloads.last['spatialAudioService'], 'dts_x');

      // Switching VibeMacro preserves independent Spatial Audio Service
      fxCtrl.selectMacro(VibeMacro.nightcore);
      expect(container.read(audioFxProvider).spatialAudioService, SpatialAudioService.dtsX);

      // Wait briefly for SharedPreferences writes then reload into fresh container
      await Future<void>.delayed(const Duration(milliseconds: 50));
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('skift_spatial_audio_service_v1'), 'dts_x');

      // Reset spatial module cleanly resets active service
      fxCtrl.resetSpatialModule();
      expect(container.read(audioFxProvider).spatialAudioService, SpatialAudioService.off);

      // Re-enable and verify resetAllFx() persists cleared values to SharedPreferences
      fxCtrl.setSpatialAudioService(SpatialAudioService.dolbyAtmos);
      await Future<void>.delayed(const Duration(milliseconds: 30));
      fxCtrl.resetAllFx();
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(prefs.getString('skift_spatial_audio_service_v1'), 'off');
    });

    test('AudioPipelineReport accurately surfaces active Spatial Audio Service & Master Bypass', () {
      final report = AudioPipelineReport.evaluate(
        telemetry: const AudioEngineTelemetry(),
        fx: AudioFxState(
          spatialAudioService: SpatialAudioService.dolbyResonance,
        ),
        playerVolume: 1.0,
      );
      final spatialRow = report.dspEntries.firstWhere(
        (e) => e.label == 'Stereo / Spatial',
      );
      expect(spatialRow.value, 'Dolby Resonance');
      expect(report.activeFxTags, contains('RESONANCE'));

      // Master bypass must report 'Bypassed' instead of active Spatial service
      final bypassedReport = AudioPipelineReport.evaluate(
        telemetry: const AudioEngineTelemetry(),
        fx: AudioFxState(
          masterBypass: true,
          spatialAudioService: SpatialAudioService.dolbyAtmos,
        ),
        playerVolume: 1.0,
      );
      final bypassedRow = bypassedReport.dspEntries.firstWhere(
        (e) => e.label == 'Stereo / Spatial',
      );
      expect(bypassedRow.value, 'Bypassed');

      // Hardware bitstream capability parsing (E-AC-3 JOC / AC-4 / DTS / Native C++ engine)
      final caps = AudioServiceCapabilities.fromMap(<Object?, Object?>{
        'eac3JocSupported': true,
        'ac4Supported': true,
        'dtsBitstreamSupported': true,
        'nativeSpatialEngineLoaded': true,
      });
      expect(caps.hasHardwareAtmosBitstream, isTrue);
      expect(caps.hasNativeAtmosOrSpatializer, isTrue);
      expect(caps.dtsBitstreamSupported, isTrue);
      expect(caps.nativeSpatialEngineLoaded, isTrue);
    });

    test('AudioPipelineReport computes 0-100 fidelity score across audio pipeline stages', () {
      const hiResFlacTelemetry = AudioEngineTelemetry(
        outputMode: AudioOutputMode.usbDirect,
        bitPerfectMode: BitPerfectDriverMode.usbDirect,
        driverLabel: 'libusb UAC',
        deviceName: 'Chord Mojo 2',
        codecName: 'FLAC',
        sourceSampleRate: 192000,
        sourceBitDepth: 24,
        sourceChannels: 2,
        outputSampleRate: 192000,
        outputBitDepth: 24,
        isBitPerfectActive: true,
        isDirectActive: true,
        bitPerfectEnabled: true,
        isExact: true,
        isVerified: true,
      );

      final reference = AudioPipelineReport.evaluate(
        telemetry: hiResFlacTelemetry,
        fx: AudioFxState(),
        playerVolume: 1.0,
      );
      expect(reference.fidelityScore, 100);
      expect(reference.fidelityTier, 'VERIFIED 1:1');
      expect(reference.fidelityBreakdown.sourceScore, 35);
      expect(reference.fidelityBreakdown.resamplerScore, 25);
      expect(reference.fidelityBreakdown.dspScore, 20);
      expect(reference.fidelityBreakdown.transportScore, 20);

      final resampledWithEq = AudioPipelineReport.evaluate(
        telemetry: const AudioEngineTelemetry(
          codecName: 'FLAC',
          sourceSampleRate: 44100,
          sourceBitDepth: 16,
          outputSampleRate: 48000,
          systemMixerRateHz: 48000,
          routeKind: 'PHONE',
        ),
        fx: AudioFxState(eqBands: const [3.0, 0, 0, 0, 0, 0, 0, 0, 0, 0]),
        playerVolume: 1.0,
      );
      expect(resampledWithEq.fidelityScore, lessThan(reference.fidelityScore));
      expect(resampledWithEq.fidelityBreakdown.resamplerScore, 17);
      expect(resampledWithEq.fidelityBreakdown.dspScore, 12);

      final lossyBt = AudioPipelineReport.evaluate(
        telemetry: const AudioEngineTelemetry(
          codecName: 'AAC-LC',
          sourceSampleRate: 44100,
          sourceBitDepth: 16,
          bitrateKbps: 128,
          outputSampleRate: 48000,
          systemMixerRateHz: 48000,
          routeKind: 'BLUETOOTH',
          bluetoothCodec: 'SBC',
          underrunCount: 2,
        ),
        fx: AudioFxState(),
        playerVolume: 1.0,
      );
      expect(lossyBt.fidelityScore, lessThan(resampledWithEq.fidelityScore));
      expect(lossyBt.fidelityBreakdown.stabilityPenalty, 0);

      final bt24To16 = AudioPipelineReport.evaluate(
        telemetry: const AudioEngineTelemetry(
          codecName: 'FLAC',
          decoderName: 'c2.android.aac.decoder',
          sourceSampleRate: 48000,
          sourceBitDepth: 24,
          outputSampleRate: 48000,
          outputBitDepth: 16,
          systemMixerRateHz: 48000,
          outputExactKnown: true,
          outputExact: false,
          bitPerfectEnabled: true,
          routeKind: 'BLUETOOTH',
          bluetoothProfile: 'A2DP',
        ),
        fx: AudioFxState(spatialAudioService: SpatialAudioService.dolbyAtmos),
        playerVolume: 1.0,
        activeStream: const ResolvedAudioStream(
          url: 'https://example.com/track.flac',
          mimeType: 'audio/flac',
          codec: 'flac',
          source: 'flac_tidal',
          sampleRateHz: 48000,
          bitDepth: 24,
          isLossless: true,
        ),
      );
      expect(bt24To16.bitExactVerdict, 'No — spatial audio');
      // The rate stays at 48 kHz. Precision and Bluetooth are separate deductions.
      expect(bt24To16.fidelityBreakdown.resamplerScore, 25);
      expect(bt24To16.fidelityBreakdown.sourceScore, 23);
      expect(bt24To16.fidelityDeductions.map((d) => d.label), contains('Bluetooth re-encodes PCM'));
      expect(bt24To16.fidelityScore, 68);
      expect(
        bt24To16.sourceEntries.firstWhere((e) => e.label == 'Source').value,
        'Tidal Lossless',
      );
      expect(
        bt24To16.decoderEntries.firstWhere((e) => e.label == 'Decoder').value,
        'Media3 AudioDecoder',
      );
      final resamplerQuality =
          bt24To16.resamplerEntries.firstWhere((e) => e.label == 'Quality');
      expect(resamplerQuality.value, 'Rate Passthrough (24→16-bit)');
      expect(resamplerQuality.highlight, PipelineHighlight.warning);

      final arcodSource = AudioPipelineReport.evaluate(
        telemetry: const AudioEngineTelemetry(codecName: 'FLAC'),
        fx: AudioFxState(),
        playerVolume: 1.0,
        activeStream: const ResolvedAudioStream(
          url: 'https://example.com/qobuz.flac',
          mimeType: 'audio/flac',
          codec: 'flac',
          source: 'flac_arcod',
          sampleRateHz: 44100,
          bitDepth: 16,
          isLossless: true,
        ),
      );
      expect(
        arcodSource.sourceEntries.firstWhere((e) => e.label == 'Source').value,
        'Qobuz Lossless',
      );
    });
  });

  group('Audio Services UI integration', () {
    testWidgets('QualityPickerSheet renders all Spatial Audio Services', (tester) async {
      final dsp = _RecordingDsp();
      final container = ProviderContainer(
        overrides: [
          audioServiceCapabilitiesProvider.overrideWith(
            (ref) async => const AudioServiceCapabilities(
              spatializerSupported: true,
              spatializerEnabled: true,
              spatializerAvailable: true,
              deviceDolbyAtmosDetected: true,
              hardwareVendorLabel: 'Dolby Atmos',
            ),
          ),
          audioControllerProvider.overrideWith(
            (ref) => _SilentAudioController(
              readConfig: () => const SkiftAppConfig(apiBaseUrl: ''),
              readFx: () => ref.read(audioFxProvider),
              ytMusicClient: DirectYtMusicClient(),
              soundCloudClient: DirectSoundCloudClient(),
              soundLabDsp: dsp,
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
            home: const Scaffold(body: QualityPickerSheet()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Scroll to Spatial audio section and select dts:X, then an extended engine (Auro-3D)
      final listFinder = find.byType(Scrollable).first;
      final dtsCard = find.byKey(const Key('spatial_service_card_dts_x'));
      await tester.scrollUntilVisible(
        dtsCard,
        350,
        scrollable: listFinder,
      );
      await tester.ensureVisible(dtsCard);
      await tester.pumpAndSettle();
      expect(find.text('Spatial audio'), findsOneWidget);
      await tester.tap(dtsCard);
      await tester.pumpAndSettle();
      expect(
        container.read(audioFxProvider).spatialAudioService,
        SpatialAudioService.dtsX,
      );

      final moreToggle = find.byKey(const Key('spatial_more_services_toggle'));
      await tester.scrollUntilVisible(
        moreToggle,
        350,
        scrollable: listFinder,
      );
      await tester.ensureVisible(moreToggle);
      await tester.pumpAndSettle();
      await tester.tap(moreToggle);
      await tester.pumpAndSettle();

      final auroCard = find.byKey(const Key('spatial_service_card_auro_3d'));
      await tester.scrollUntilVisible(
        auroCard,
        350,
        scrollable: listFinder,
      );
      await tester.ensureVisible(auroCard);
      await tester.pumpAndSettle();
      await tester.tap(auroCard);
      await tester.pumpAndSettle();
      expect(
        container.read(audioFxProvider).spatialAudioService,
        SpatialAudioService.auro3d,
      );
    });

    testWidgets('FxConsolePanel renders Spatial Audio Services card and quick chips', (tester) async {
      final dsp = _RecordingDsp();
      final container = ProviderContainer(
        overrides: [
          audioControllerProvider.overrideWith(
            (ref) => _SilentAudioController(
              readConfig: () => const SkiftAppConfig(apiBaseUrl: ''),
              readFx: () => ref.read(audioFxProvider),
              ytMusicClient: DirectYtMusicClient(),
              soundCloudClient: DirectSoundCloudClient(),
              soundLabDsp: dsp,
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
            home: const Scaffold(body: FxConsolePanel()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final listFinder = find.byType(Scrollable).first;
      final servicesCard = find.byKey(const Key('fx_console_audio_services_card'));
      await tester.scrollUntilVisible(
        servicesCard,
        300,
        scrollable: listFinder,
      );
      await tester.ensureVisible(servicesCard);
      await tester.pumpAndSettle();
      expect(servicesCard, findsOneWidget);
      final thxChip = find.byKey(const Key('compact_spatial_service_thx'));
      final stripScrollable = find.descendant(
        of: servicesCard,
        matching: find.byType(Scrollable),
      );
      await tester.scrollUntilVisible(
        thxChip,
        180,
        scrollable: stripScrollable.first,
      );
      await tester.ensureVisible(thxChip);
      await tester.pumpAndSettle();
      await tester.tap(thxChip);
      await tester.pumpAndSettle();
      expect(
        container.read(audioFxProvider).spatialAudioService,
        SpatialAudioService.thx,
      );
    });

    testWidgets('SignalPathSheet displays Fidelity Score in PIPELINE TELEMETRY without circle dots', (tester) async {
      final dsp = _RecordingDsp();
      final container = ProviderContainer(
        overrides: [
          audioControllerProvider.overrideWith(
            (ref) => _SilentAudioController(
              readConfig: () => const SkiftAppConfig(apiBaseUrl: ''),
              readFx: () => ref.read(audioFxProvider),
              ytMusicClient: DirectYtMusicClient(),
              soundCloudClient: DirectSoundCloudClient(),
              soundLabDsp: dsp,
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
            home: const Scaffold(body: SignalPathSheet()),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      expect(find.byKey(const Key('signal_path_step_icon_01')), findsOneWidget);
      expect(find.byKey(const Key('signal_path_step_icon_02')), findsOneWidget);
      expect(find.byKey(const Key('signal_path_step_icon_03')), findsOneWidget);
      expect(find.byKey(const Key('signal_path_step_icon_04')), findsOneWidget);

      final listFinder = find.descendant(
        of: find.byKey(const Key('signal_path_modal_sheet')),
        matching: find.byType(Scrollable),
      );
      final fidelityCard = find.byKey(const Key('signal_path_fidelity_score'));
      await tester.scrollUntilVisible(
        fidelityCard,
        300,
        scrollable: listFinder,
      );
      await tester.ensureVisible(fidelityCard);
      await tester.pump();

      expect(fidelityCard, findsOneWidget);
      expect(find.text('FIDELITY SCORE'), findsOneWidget);
      expect(find.text('PIPELINE TELEMETRY'), findsOneWidget);
      expect(find.byKey(const Key('signal_path_fidelity_number')), findsOneWidget);
      expect(find.byKey(const Key('signal_path_fidelity_grade')), findsOneWidget);
      expect(find.byKey(const Key('signal_path_fidelity_output_pill')), findsOneWidget);
      expect(find.byKey(const Key('signal_path_done_button')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    test(
      'AudioPipelineReport & SignalPathFidelityColors assign distinct colors across bit-perfect and device outputs',
      () {
        final usbDirect = AudioPipelineReport.evaluate(
          telemetry: const AudioEngineTelemetry(
            outputMode: AudioOutputMode.usbDirect,
            bitPerfectMode: BitPerfectDriverMode.usbDirect,
            codecName: 'FLAC',
            sourceSampleRate: 192000,
            sourceBitDepth: 24,
            outputSampleRate: 192000,
            outputBitDepth: 24,
            isBitPerfectActive: true,
            isDirectActive: true,
            bitPerfectEnabled: true,
            isExact: true,
            isVerified: true,
          ),
          fx: AudioFxState(),
          playerVolume: 1.0,
        );
        final aaudioExcl = AudioPipelineReport.evaluate(
          telemetry: const AudioEngineTelemetry(
            outputMode: AudioOutputMode.aaudioExclusive,
            bitPerfectMode: BitPerfectDriverMode.dapExclusive,
            codecName: 'FLAC',
            sourceSampleRate: 96000,
            sourceBitDepth: 24,
            outputSampleRate: 96000,
            outputBitDepth: 24,
            isBitPerfectActive: true,
            isDirectActive: true,
            bitPerfectEnabled: true,
            isExact: true,
            isVerified: true,
          ),
          fx: AudioFxState(),
          playerVolume: 1.0,
        );
        final androidMixer = AudioPipelineReport.evaluate(
          telemetry: const AudioEngineTelemetry(
            outputMode: AudioOutputMode.androidMixer,
            bitPerfectMode: BitPerfectDriverMode.usbAndroid,
            codecName: 'FLAC',
            sourceSampleRate: 96000,
            sourceBitDepth: 24,
            outputSampleRate: 96000,
            outputBitDepth: 24,
            isBitPerfectActive: true,
            isDirectActive: true,
            bitPerfectEnabled: true,
            isExact: true,
            isVerified: false,
          ),
          fx: AudioFxState(),
          playerVolume: 1.0,
        );
        final dacLimited = AudioPipelineReport.evaluate(
          telemetry: const AudioEngineTelemetry(
            outputMode: AudioOutputMode.usbDirect,
            bitPerfectMode: BitPerfectDriverMode.usbDirect,
            codecName: 'FLAC',
            sourceSampleRate: 192000,
            sourceBitDepth: 24,
            outputSampleRate: 96000,
            outputBitDepth: 24,
            isBitPerfectActive: false,
            isDirectActive: true,
            bitPerfectEnabled: true,
            isDacLimited: true,
            isExact: true,
            isVerified: true,
          ),
          fx: AudioFxState(),
          playerVolume: 1.0,
        );
        final btLdac = AudioPipelineReport.evaluate(
          telemetry: const AudioEngineTelemetry(
            codecName: 'FLAC',
            sourceSampleRate: 96000,
            sourceBitDepth: 24,
            outputSampleRate: 96000,
            outputBitDepth: 24,
            systemMixerRateHz: 96000,
            routeKind: 'BLUETOOTH',
            bluetoothCodec: 'LDAC',
          ),
          fx: AudioFxState(),
          playerVolume: 1.0,
        );
        final wiredHiRes = AudioPipelineReport.evaluate(
          telemetry: const AudioEngineTelemetry(
            outputExactKnown: true,
            outputExact: true,
            codecName: 'FLAC',
            sourceSampleRate: 96000,
            sourceBitDepth: 24,
            outputSampleRate: 96000,
            outputBitDepth: 24,
            systemMixerRateHz: 96000,
            routeKind: 'WIRED',
            directPlaybackSupported: true,
          ),
          fx: AudioFxState(),
          playerVolume: 1.0,
        );

        expect(usbDirect.fidelityProfile, AudioFidelityProfile.usbDirectVerified);
        expect(usbDirect.fidelityOutputLabel, 'Direct USB');
        expect(aaudioExcl.fidelityProfile, AudioFidelityProfile.aaudioExclusive);
        expect(aaudioExcl.fidelityOutputLabel, 'AAudio Exclusive');
        expect(
          androidMixer.fidelityProfile,
          AudioFidelityProfile.androidBitPerfectMixer,
        );
        expect(androidMixer.fidelityOutputLabel, 'Android 14+ USB');
        expect(dacLimited.fidelityProfile, AudioFidelityProfile.dacLimited);
        expect(btLdac.fidelityProfile, AudioFidelityProfile.bluetoothCodec);
        expect(btLdac.fidelityOutputLabel, 'Bluetooth');
        expect(wiredHiRes.fidelityProfile, AudioFidelityProfile.wiredHiRes);

        final darkColors = <Color>{
          SignalPathFidelityColors.forProfile(
            usbDirect.fidelityProfile,
            isDark: true,
          ).primary,
          SignalPathFidelityColors.forProfile(
            aaudioExcl.fidelityProfile,
            isDark: true,
          ).primary,
          SignalPathFidelityColors.forProfile(
            androidMixer.fidelityProfile,
            isDark: true,
          ).primary,
          SignalPathFidelityColors.forProfile(
            dacLimited.fidelityProfile,
            isDark: true,
          ).primary,
          SignalPathFidelityColors.forProfile(
            btLdac.fidelityProfile,
            isDark: true,
          ).primary,
          SignalPathFidelityColors.forProfile(
            wiredHiRes.fidelityProfile,
            isDark: true,
          ).primary,
        };
        expect(darkColors.length, 6);

        // Safe in-app Direct USB software volume keeps Direct USB active without 100% fixed ear-blast
        const directUsbSwVol = AudioEngineTelemetry(
          outputMode: AudioOutputMode.usbDirect,
          bitPerfectMode: BitPerfectDriverMode.usbDirect,
          deviceName: 'UGREEN CM720 USB Audio',
          codecName: 'FLAC',
          sourceSampleRate: 44100,
          sourceBitDepth: 16,
          outputSampleRate: 44100,
          outputBitDepth: 24,
          isBitPerfectActive: false,
          isDirectActive: true,
          bitPerfectEnabled: true,
          isExact: false,
          isVerified: true,
          isSoftwareVolume: true,
          appliedGain: 0.25,
          hardwareVolumePercent: 40,
        );
        expect(directUsbSwVol.usesHardwareVolumeFader, isTrue);
        expect(directUsbSwVol.isFaderLockedFixed, isFalse);
        final swReport = AudioPipelineReport.evaluate(
          telemetry: directUsbSwVol,
          fx: AudioFxState(),
          playerVolume: 1.0,
        );
        // Software volume costs four points and isExact=false costs twelve.
        expect(swReport.fidelityScore, 84);
        expect(swReport.fidelityProfile, AudioFidelityProfile.usbDirectActive);
        expect(
          swReport.fidelityDeductions.any(
            (d) => d.label == 'USB software volume' && d.points == 4,
          ),
          isTrue,
        );

        // Verified 16-bit/44.1 kHz Red Book CD FLAC on live USB bus achieves 100/100 Mint Emerald
        final verifiedCdFlac = AudioPipelineReport.evaluate(
          telemetry: const AudioEngineTelemetry(
            outputMode: AudioOutputMode.usbDirect,
            bitPerfectMode: BitPerfectDriverMode.usbDirect,
            deviceName: 'UGREEN CM720 USB Audio',
            codecName: 'FLAC',
            sourceSampleRate: 44100,
            sourceBitDepth: 16,
            outputSampleRate: 44100,
            outputBitDepth: 16,
            isBitPerfectActive: true,
            isDirectActive: true,
            bitPerfectEnabled: true,
            isExact: true,
            isVerified: true,
            uacVersion: 2,
            clockSourceId: 0x1E,
            clockVerified: true,
            feedbackLocked: true,
            feedbackHz: 44100.1,
            payloadVerified: true,
            pacingMode: 'Explicit (locked)',
            activeUrbsInFlight: 4,
          ),
          fx: AudioFxState(),
          playerVolume: 1.0,
        );
        expect(verifiedCdFlac.fidelityScore, 100);
        expect(verifiedCdFlac.fidelityTier, 'VERIFIED 1:1');
        expect(
          verifiedCdFlac.fidelityProfile,
          AudioFidelityProfile.usbDirectVerified,
        );
        expect(
          verifiedCdFlac.outputEntries
              .firstWhere((e) => e.label == 'Bus Proof')
              .value,
          'Verified (4 URBs · 0 lost)',
        );
        expect(verifiedCdFlac.fidelityTip, isNull);
        expect(swReport.fidelityTip, contains('safe in-app USB volume'));
        expect(btLdac.fidelityTip, contains('LDAC'));

        // Live USB verification blockers downgrade Mint -> Electric Cyan honestly
        final syncingClock = AudioPipelineReport.evaluate(
          telemetry: const AudioEngineTelemetry(
            outputMode: AudioOutputMode.usbDirect,
            bitPerfectMode: BitPerfectDriverMode.usbDirect,
            codecName: 'FLAC',
            sourceSampleRate: 44100,
            sourceBitDepth: 16,
            outputSampleRate: 44100,
            outputBitDepth: 16,
            isBitPerfectActive: true,
            isDirectActive: true,
            bitPerfectEnabled: true,
            isExact: true,
            isVerified: false,
            verificationBlocker: 'FEEDBACK_UNLOCKED',
            pacingMode: 'Explicit (syncing)',
          ),
          fx: AudioFxState(),
          playerVolume: 1.0,
        );
        expect(
          syncingClock.fidelityProfile,
          AudioFidelityProfile.usbDirectActive,
        );
        expect(syncingClock.fidelitySummary, 'Direct USB · Syncing clock');

        // Silent intro grace shows Checking Output
        final silentIntro = AudioPipelineReport.evaluate(
          telemetry: const AudioEngineTelemetry(
            outputMode: AudioOutputMode.usbDirect,
            bitPerfectMode: BitPerfectDriverMode.usbDirect,
            codecName: 'FLAC',
            sourceSampleRate: 44100,
            sourceBitDepth: 16,
            outputSampleRate: 44100,
            outputBitDepth: 16,
            isBitPerfectActive: true,
            isDirectActive: true,
            bitPerfectEnabled: true,
            isExact: true,
            isVerified: false,
            verificationBlocker: 'PAYLOAD_UNVERIFIED',
            streamElapsedMs: 400,
          ),
          fx: AudioFxState(),
          playerVolume: 1.0,
        );
        expect(silentIntro.fidelityGrade, 'Checking Output');

        // Lost USB frames deduct 8 points and revoke verified status
        final lostFrames = AudioPipelineReport.evaluate(
          telemetry: const AudioEngineTelemetry(
            outputMode: AudioOutputMode.usbDirect,
            bitPerfectMode: BitPerfectDriverMode.usbDirect,
            codecName: 'FLAC',
            sourceSampleRate: 44100,
            sourceBitDepth: 16,
            outputSampleRate: 44100,
            outputBitDepth: 16,
            isBitPerfectActive: true,
            isDirectActive: true,
            bitPerfectEnabled: true,
            isExact: true,
            isVerified: false,
            lostFrames: 64,
            verificationBlocker: 'LOST_FRAMES',
          ),
          fx: AudioFxState(),
          playerVolume: 1.0,
        );
        expect(lostFrames.fidelityScore, 92);
        expect(
          lostFrames.fidelityDeductions.any(
            (d) => d.label == 'USB frames lost (64)' && d.points == 8,
          ),
          isTrue,
        );
      },
    );

    testWidgets(
      'SignalPathSheet.show opens as a centered floating modal and dismisses via Done',
      (tester) async {
        final dsp = _RecordingDsp();
        final container = ProviderContainer(
          overrides: [
            audioControllerProvider.overrideWith(
              (ref) => _SilentAudioController(
                readConfig: () => const SkiftAppConfig(apiBaseUrl: ''),
                readFx: () => ref.read(audioFxProvider),
                ytMusicClient: DirectYtMusicClient(),
                soundCloudClient: DirectSoundCloudClient(),
                soundLabDsp: dsp,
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
              home: Scaffold(
                body: Builder(
                  builder: (ctx) => Center(
                    child: ElevatedButton(
                      key: const Key('open_signal_path_test_btn'),
                      onPressed: () => SignalPathSheet.show(ctx),
                      child: const Text('Open'),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.byKey(const Key('open_signal_path_test_btn')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));

        final modalFinder = find.byKey(const Key('signal_path_modal_sheet'));
        expect(modalFinder, findsOneWidget);
        expect(find.byType(DraggableScrollableSheet), findsNothing);
        expect(find.byKey(const Key('signal_path_fidelity_score')), findsOneWidget);

        // Verify floating centered geometry (not pinned flush to bottom edge)
        final modalRect = tester.getRect(modalFinder);
        final screenSize = tester.getSize(find.byType(Scaffold));
        expect(modalRect.top, greaterThan(12));
        expect(modalRect.bottom, lessThan(screenSize.height - 12));

        // Only the single hero output route pill uses full capsule BorderRadius(999)
        final capsulePills = find.descendant(
          of: modalFinder,
          matching: find.byWidgetPredicate((w) {
            if (w is Container && w.decoration is BoxDecoration) {
              final radius = (w.decoration! as BoxDecoration).borderRadius;
              return radius == BorderRadius.circular(999);
            }
            return false;
          }),
        );
        expect(capsulePills, findsOneWidget);

        // Transport icon resolution covers Bluetooth, USB, Wired, HDMI, Speaker
        expect(
          SignalTransportKind.resolve(
            telemetry: const AudioEngineTelemetry(
              routeKind: 'BLUETOOTH',
              bluetoothCodec: 'LDAC',
            ),
            profile: AudioFidelityProfile.bluetoothCodec,
          ),
          SignalTransportKind.bluetooth,
        );
        expect(
          SignalTransportKind.resolve(
            telemetry: const AudioEngineTelemetry(
              outputMode: AudioOutputMode.usbDirect,
            ),
            profile: AudioFidelityProfile.usbDirectVerified,
          ),
          SignalTransportKind.usb,
        );
        expect(
          SignalTransportKind.resolve(
            telemetry: const AudioEngineTelemetry(
              outputMode: AudioOutputMode.aaudioExclusive,
            ),
            profile: AudioFidelityProfile.aaudioExclusive,
          ),
          SignalTransportKind.wired,
        );
        expect(
          SignalTransportKind.resolve(
            telemetry: const AudioEngineTelemetry(routeKind: 'HDMI'),
            profile: AudioFidelityProfile.wiredHiRes,
          ),
          SignalTransportKind.hdmi,
        );
        expect(
          SignalTransportKind.resolve(
            telemetry: const AudioEngineTelemetry(routeKind: 'PHONE'),
            profile: AudioFidelityProfile.standardClean,
          ),
          SignalTransportKind.speaker,
        );

        // Zero BoxShape.circle dots anywhere inside the floating modal
        final circleDots = find.descendant(
          of: modalFinder,
          matching: find.byWidgetPredicate((w) {
            if (w is Container && w.decoration is BoxDecoration) {
              return (w.decoration! as BoxDecoration).shape == BoxShape.circle;
            }
            return false;
          }),
        );
        expect(circleDots, findsNothing);

        // Tap bottom Done action bar -> dismisses floating modal
        await tester.tap(find.byKey(const Key('signal_path_done_button')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        expect(modalFinder, findsNothing);
        expect(tester.takeException(), isNull);
      },
    );

    test('calculateSignalNodeActivation peaks sequentially when pulse hits stages 0..3 and rests in delay window', () {
      for (var stage = 0; stage < 4; stage++) {
        final hitT = (0.29 + stage * 0.14) * kSignalTransferActiveFraction;
        expect(
          calculateSignalNodeActivation(
            flowProgress: hitT,
            stageIndex: stage,
            animate: true,
          ),
          closeTo(1.0, 1e-6),
        );
        expect(
          calculateSignalNodeActivation(
            flowProgress: kSignalTransferActiveFraction + 0.1,
            stageIndex: stage,
            animate: true,
          ),
          0.0,
        );
        expect(
          calculateSignalNodeActivation(
            flowProgress: hitT,
            stageIndex: stage,
            animate: false,
          ),
          0.0,
        );
      }
    });
  });
}
