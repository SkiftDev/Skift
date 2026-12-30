import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:skift_app/core/audio/audio_output_service.dart';
import 'package:skift_app/core/audio/skift_sound_lab_dsp.dart';
import 'package:skift_app/core/audio/skift_eq_codec.dart';
import 'package:skift_app/core/audio/system_equalizer_service.dart';
import 'package:skift_app/core/models/audio_fx_state.dart';
import 'package:skift_app/core/providers/skift_providers.dart';
import 'package:skift_app/core/theme/skift_theme.dart';
import 'package:skift_app/features/deck/deck_screen.dart';
import 'package:skift_app/features/deck/widgets/skift_eq_widgets.dart';
import 'package:skift_app/features/deck/widgets/studio_fx_controls.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  setUp(() {
    SharedPreferences.setMockInitialValues(const <String, Object>{});
  });

  group('Skift Sound Lab Codec & Biquad Math', () {
    test('round-trips Parametric Skift EQ JSON including L/R split, preamp & tone', () {
      final fx = AudioFxState(
        eqMode: EqMode.parametric,
        autoPreamp: false,
        preampDb: -4.2,
        bassGainDb: 3.5,
        trebleGainDb: 2.0,
        parametricBands: const [
          ParametricEqBand(
            id: 'b1',
            type: ParametricFilterType.lowShelf,
            freqHz: 95,
            gainDb: 4.5,
            q: 0.71,
            channel: EqChannel.stereo,
          ),
          ParametricEqBand(
            id: 'b2',
            type: ParametricFilterType.peaking,
            freqHz: 2400,
            gainDb: -3.0,
            q: 2.5,
            channel: EqChannel.left,
          ),
          ParametricEqBand(
            id: 'b3',
            type: ParametricFilterType.highShelf,
            freqHz: 10000,
            gainDb: 2.5,
            q: 0.8,
            channel: EqChannel.right,
          ),
        ],
      );

      final exported =
          SkiftEqCodec.exportPresetJson(fx, presetName: 'Harman IEM');
      final parsed = SkiftEqCodec.parseAny(exported);
      expect(parsed, hasLength(1));
      final p = parsed.first;
      expect(p.name, 'Harman IEM');
      expect(p.eqMode, EqMode.parametric);
      expect(p.preampDb, closeTo(-4.2, 0.05));
      expect(p.bassGainDb, closeTo(3.5, 0.05));
      expect(p.trebleGainDb, closeTo(2.0, 0.05));
      expect(p.parametricBands, hasLength(3));
      expect(p.parametricBands[0].type, ParametricFilterType.lowShelf);
      expect(p.parametricBands[1].channel, EqChannel.left);
      expect(p.parametricBands[2].channel, EqChannel.right);
    });

    test('parses and exports EqualizerAPO ParametricEQ.txt with L/R channel hints', () {
      const sampleApo = '''
# Studio Reference
Preamp: -5.4 dB
Filter 1: ON LSC Fc 105 Hz Gain 5.5 dB Q 0.71
Filter 2: ON PK Fc 3200 Hz Gain -2.8 dB Q 2.40 # Channel=L
Filter 3: ON HSC Fc 10000 Hz Gain 2.0 dB Q 0.70 # Channel=R
''';
      final parsed = SkiftEqCodec.parseAny(sampleApo);
      expect(parsed, hasLength(1));
      final p = parsed.first;
      expect(p.name, 'Studio Reference');
      expect(p.preampDb, closeTo(-5.4, 0.01));
      expect(p.parametricBands, hasLength(3));
      expect(p.parametricBands[0].type, ParametricFilterType.lowShelf);
      expect(p.parametricBands[1].channel, EqChannel.left);
      expect(p.parametricBands[2].channel, EqChannel.right);

      final reExported = SkiftEqCodec.exportEqualizerApoTxt(
        AudioFxState(
          eqMode: EqMode.parametric,
          autoPreamp: false,
          preampDb: p.preampDb,
          parametricBands: p.parametricBands,
        ),
        presetName: p.name,
      );
      expect(reExported, contains('Preamp: -5.4 dB'));
      expect(reExported, contains('LSC Fc 105 Hz'));
      expect(reExported, contains('# Channel=L'));
      expect(reExported, contains('# Channel=R'));
    });

    test('EqResponseMath computes exact Skift EQ equ5 response and Auto-Preamp headroom', () {
      final fx = AudioFxState(
        eqMode: EqMode.parametric,
        autoPreamp: true,
        lab: const SoundLabOptions(dspBorderGain: false),
        parametricBands: const [
          ParametricEqBand(
            id: 'p1',
            type: ParametricFilterType.peaking,
            freqHz: 1000.0,
            gainDb: 6.0,
            q: 1.5,
          ),
        ],
      );
      final at1k = EqResponseMath.evaluateResponseCurve(
        fx,
        freqsHz: const [1000.0, 16000.0],
      );
      expect(at1k[0], closeTo(6.0, 0.2));
      expect(at1k[1].abs(), lessThan(0.5));

      final autoPreamp = EqResponseMath.computeAutoPreampDb(fx);
      expect(autoPreamp, closeTo(-6.0, 0.3));

      final projected31 = EqResponseMath.projectTo31BandGains(fx);
      expect(projected31, hasLength(31));
      // Index 17 in Skift EQ 31-band (15.87401..20000 Hz) is 907 Hz, straddling 1000 Hz with index 18 (1151 Hz)
      expect(projected31[17], closeTo(5.49, 0.3));
      expect(projected31[18], closeTo(4.95, 0.4));
    });

    test('Skift EQ equ5 parallel Stage 1/2, cascaded Stage 3, Q interpolation, and dsp_border_gain taper', () {
      // 1. Graphic Q interpolation matches exact Skift EQ 1.084095..3.33 across 5..32 bands
      expect(GraphicEqLayouts.qForCount(5), closeTo(1.084095, 1e-5));
      expect(GraphicEqLayouts.qForCount(32), closeTo(3.33, 1e-4));
      expect(GraphicEqLayouts.qForCount(10), closeTo(1.084095 + (3.33 - 1.084095) * (5 / 27), 1e-5));

      // 2. dsp_border_gain tapers Bass (22.5 -> 15.0 dB above -8 dB) and Treble/EQ (15.0 -> 12.5 dB above -3 dB)
      // Explicit No-DVC state with noDvcHeadroomDb=-6.0 dB -> vol_mb = -600 mB at 0 dB master
      final fxNoDvc = AudioFxState(lab: const SoundLabOptions(dvcEnabled: false));
      expect(EqResponseMath.bassMaxDb(fxNoDvc, masterVolumeDb: 0.0), closeTo(19.5, 1e-4));
      expect(EqResponseMath.bandMaxDb(fxNoDvc, masterVolumeDb: 0.0), closeTo(15.0, 1e-4));
      expect(EqResponseMath.bassMaxDb(fxNoDvc, masterVolumeDb: -2.0), closeTo(22.5, 1e-4));
      // Default Skift EQ state has dvcEnabled=true (noDvcHeadroom bypassed -> vol_mb = 0 mB at 0 dB master):
      final fxDvc = AudioFxState();
      expect(fxDvc.lab.dvcEnabled, isTrue);
      expect(EqResponseMath.bassMaxDb(fxDvc, masterVolumeDb: -8.0), closeTo(22.5, 1e-4));
      expect(EqResponseMath.bassMaxDb(fxDvc, masterVolumeDb: 0.0), closeTo(15.0, 1e-4));
      expect(EqResponseMath.bandMaxDb(fxDvc, masterVolumeDb: -3.0), closeTo(15.0, 1e-4));
      expect(EqResponseMath.bandMaxDb(fxDvc, masterVolumeDb: 0.0), closeTo(12.5, 1e-4));
      expect(
        EqResponseMath.bassMaxDb(
          AudioFxState(lab: const SoundLabOptions(dspBorderGain: false)),
          masterVolumeDb: 0.0,
        ),
        closeTo(22.5, 1e-4),
      );

      // 3. Stage 1 parallel LP Bass (90 Hz, Q 0.8): 15 dB knob (100% -> bassNorm=1.0) yields full 22.5 dB bassMaxDb
      final bassFullFx = AudioFxState(
        bassGainDb: 15.0,
        lab: const SoundLabOptions(dspBorderGain: false),
      );
      final bassCurve = EqResponseMath.evaluateResponseCurve(
        bassFullFx,
        freqsHz: const [20.0, 10000.0],
        includeTone: true,
      );
      expect(bassCurve[0], closeTo(22.5, 0.5));
      expect(bassCurve[1].abs(), lessThan(0.5));

      // 4. Stage 3 RBJ peaking reciprocal boost/cut cancellation and Shelf Q resonance
      final boost1k = EqResponseMath.filterMagnitudeDb(
        type: ParametricFilterType.peaking,
        centerFreqHz: 1000.0,
        gainDb: 6.0,
        q: 1.5,
        evalFreqHz: 1000.0,
        sampleRate: 48000.0,
      );
      final cut1k = EqResponseMath.filterMagnitudeDb(
        type: ParametricFilterType.peaking,
        centerFreqHz: 1000.0,
        gainDb: -6.0,
        q: 1.5,
        evalFreqHz: 1000.0,
        sampleRate: 48000.0,
      );
      expect(boost1k, closeTo(6.0, 0.05));
      expect(boost1k + cut1k, closeTo(0.0, 0.001));

      final shelfFlat = EqResponseMath.filterMagnitudeDb(
        type: ParametricFilterType.lowShelf,
        centerFreqHz: 100.0,
        gainDb: 6.0,
        q: 0.7071,
        evalFreqHz: 70.0,
      );
      final shelfResonant = EqResponseMath.filterMagnitudeDb(
        type: ParametricFilterType.lowShelf,
        centerFreqHz: 100.0,
        gainDb: 6.0,
        q: 2.0,
        evalFreqHz: 70.0,
      );
      expect(shelfResonant, greaterThan(shelfFlat + 2.0));

      // 5. BP_APO (type 6) hits exact gainDb at center frequency
      final bpApoPeak = EqResponseMath.filterMagnitudeDb(
        type: ParametricFilterType.bandPassApo,
        centerFreqHz: 1000.0,
        gainDb: 6.0,
        q: 2.0,
        evalFreqHz: 1000.0,
        sampleRate: 48000.0,
      );
      expect(bpApoPeak, closeTo(6.0, 0.05));

      // 6. Stage 2 parallel BP Graphic EQ: single +6 dB band hits +6.0 dB at center
      final singleBandFx = AudioFxState(
        eqMode: EqMode.graphic,
        graphicBandCount: 10,
        eqBands: const [0, 0, 0, 0, 0, 6.0, 0, 0, 0, 0],
        lab: const SoundLabOptions(dspBorderGain: false),
      );
      final curve10 = EqResponseMath.evaluateResponseCurve(
        singleBandFx,
        freqsHz: [GraphicEqLayouts.freqs10[5]],
        sampleRate: 48000.0,
      );
      expect(curve10[0], closeTo(6.0, 0.1));

      // 7. Peak-aware Auto-Preamp catches narrow Q=12 peaks AND stacked User EQ + AutoEQ without double-attenuating
      final narrowFx = AudioFxState(
        eqMode: EqMode.parametric,
        autoPreamp: true,
        lab: const SoundLabOptions(dspBorderGain: false),
        parametricBands: const [
          ParametricEqBand(
            id: 'narrow',
            type: ParametricFilterType.peaking,
            freqHz: 2731.0,
            gainDb: 9.0,
            q: 12.0,
          ),
        ],
      );
      expect(EqResponseMath.computeAutoPreampDb(narrowFx), closeTo(-9.0, 0.2));

      final stackedAutoFx = AudioFxState(
        eqMode: EqMode.parametric,
        autoPreamp: true,
        lab: const SoundLabOptions(dspBorderGain: false),
        parametricBands: const [
          ParametricEqBand(
            id: 'u1',
            type: ParametricFilterType.peaking,
            freqHz: 1000.0,
            gainDb: 5.0,
            q: 2.0,
          ),
        ],
        selectedAutoEq: const AutoEqEntry(
          model: 'Test IEM',
          source: 'Test',
          path: 'test/test_iem',
          preamp: -4.0,
          bands: [0, 0, 0, 0, 0, 4, 0, 0, 0, 0],
          filters: [
            AutoEqParametricFilter(type: 'PK', freq: 1000.0, gain: 4.0, q: 2.0),
          ],
        ),
      );
      // Combined peak = +9.0 dB, AutoEQ already applies -4.0 dB -> Auto-Preamp adds exact -5.0 dB!
      expect(EqResponseMath.computeAutoPreampDb(stackedAutoFx), closeTo(-5.0, 0.25));

      // Peak-aware high-res projection preserves narrow Q=12 peaks directly
      final highRes = EqResponseMath.projectToHighResCurves(narrowFx, pointCount: 96);
      expect(highRes.freqsHz.any((f) => (f - 2731.0).abs() < 5.0), isTrue);
      expect(highRes.gainsL.reduce((a, b) => a > b ? a : b), greaterThan(8.5));

      // 5. Skift EQ JSON round-trip preserves bassFreqHz/bassQ/trebleFreqHz/trebleQ
      final toneFx = AudioFxState(
        eqMode: EqMode.parametric,
        bassGainDb: 4.5,
        bassFreqHz: 115.0,
        bassQ: 1.35,
        trebleGainDb: 3.0,
        trebleFreqHz: 8500.0,
        trebleQ: 1.15,
        parametricBands: const [
          ParametricEqBand(id: 'p', freqHz: 1000, gainDb: 2.0, q: 1.4),
        ],
      );
      final json = SkiftEqCodec.exportPresetJson(toneFx, presetName: 'ToneCheck');
      final reparsed = SkiftEqCodec.parseAny(json).first;
      expect(reparsed.bassFreqHz, closeTo(115.0, 1.0));
      expect(reparsed.bassQ, closeTo(1.35, 0.05));
      expect(reparsed.trebleFreqHz, closeTo(8500.0, 1.0));
      expect(reparsed.trebleQ, closeTo(1.15, 0.05));
    });

    test('StudioRotaryKnob formats Skift EQ percentages for bipolar and unipolar knobs', () {
      // Bipolar Bass/Treble (-12..+12 dB)
      expect(
        StudioRotaryKnob.formatPercent(
          value: 0.0,
          min: -12.0,
          max: 12.0,
          defaultValue: 0.0,
          bipolar: true,
        ),
        '0%',
      );
      expect(
        StudioRotaryKnob.formatPercent(
          value: 6.0,
          min: -12.0,
          max: 12.0,
          defaultValue: 0.0,
          bipolar: true,
        ),
        '+50%',
      );
      expect(
        StudioRotaryKnob.formatPercent(
          value: -3.0,
          min: -12.0,
          max: 12.0,
          defaultValue: 0.0,
          bipolar: true,
        ),
        '-25%',
      );
      // Unipolar knob (e.g. Bass Freq 50..200 Hz -> 125 Hz = 50%)
      expect(
        StudioRotaryKnob.formatPercent(
          value: 125.0,
          min: 50.0,
          max: 200.0,
          defaultValue: 95.0,
          bipolar: false,
        ),
        '50%',
      );
    });
  });

  group('AudioFxNotifier Skift EQ Features & Per-Device Auto-Assign', () {
    test('Skift EQ equ5 serializer preserves tone, headroom, border gain and limiter mode', () {
      final payload = SkiftSoundLabDsp.serializeParams(
        AudioFxState(
          bassGainDb: 12,
          bassFreqHz: 20,
          trebleGainDb: 15,
          trebleFreqHz: 15000,
          preampDb: 6,
          limiterThresholdDb: 0,
        ),
        isLiveTrack: false,
        dspBorderGain: true,
        dvcEnabled: false,
        noDvcHeadroomDb: -4.5,
        masterVolumeDb: -3.0,
        scaledLimiterThreshold: true,
        constantPower: true,
      );
      expect(payload['bassGainDb'], 12);
      expect(payload['bassNorm'], closeTo(12 / 15.0, 1e-6));
      expect(payload['bassFreqHz'], 20);
      expect(payload['trebleGainDb'], 15);
      expect(payload['trebleNorm'], closeTo(1.0, 1e-6));
      expect(payload['trebleFreqHz'], 15000);
      expect(payload['preampDb'], 6);
      expect(payload['limiterThresholdDb'], 0);
      expect(payload['dspBorderGain'], isTrue);
      expect(payload['smoothGains'], isTrue);
      expect(payload['dvcEnabled'], isFalse);
      expect(payload['noDvcHeadroomDb'], -4.5);
      expect(payload['masterVolumeDb'], -3.0);
      expect(payload['scaledLimiterThreshold'], isTrue);
      expect(payload['panLaw'], 'constantPower');
    });

    test('defaults match Skift EQ equ5 (autoPreamp OFF, Peak Limiter 0.0 dBFS, Bass Q 0.8, Treble Q 0.6)', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final initial = container.read(audioFxProvider);
      expect(initial.autoPreamp, isFalse);
      expect(initial.limiterEnabled, isTrue);
      expect(initial.limiterThresholdDb, closeTo(0.0, 0.01));
      expect(initial.bassFreqHz, 90);
      expect(initial.bassQ, closeTo(0.8, 0.01));
      expect(initial.trebleFreqHz, 10000);
      expect(initial.trebleQ, closeTo(0.6, 0.01));
      expect(initial.lab.dspBorderGain, isTrue);
      expect(initial.lab.noDvcHeadroomDb, closeTo(-6.0, 0.01));
      expect(initial.isEqActive, isFalse);

      container.read(audioFxProvider.notifier).applyEqPreset(EqPreset.bass);
      final bassState = container.read(audioFxProvider);
      expect(bassState.effectivePreampDb, closeTo(0.0, 0.01));
      expect(bassState.limiterEnabled, isTrue);
      expect(bassState.isEqActive, isTrue);
    });

    test('supports 5/10/15/31-band Graphic EQ, Parametric EQ, Preamp, Limiter & Serialization', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final ctrl = container.read(audioFxProvider.notifier);
      ctrl.applyEqPreset(EqPreset.bassExtreme);
      expect(container.read(audioFxProvider).eqBands[0], closeTo(9.0, 0.01));

      // Switch to 31-band graphic EQ -> smoothly resamples curve
      ctrl.setGraphicBandCount(31);
      var s = container.read(audioFxProvider);
      expect(s.graphicBandCount, 31);
      expect(s.activeGraphicGains, hasLength(31));
      expect(s.activeGraphicGains[2], greaterThan(7.0)); // 31.5 Hz

      // Convert Graphic to Parametric & add L/R split band
      ctrl.convertGraphicToParametric();
      ctrl.addParametricBand(
        type: ParametricFilterType.peaking,
        freqHz: 4200,
        gainDb: -3.5,
        q: 3.0,
        channel: EqChannel.left,
      );
      ctrl.setLimiterEnabled(true);
      ctrl.setLimiterThresholdDb(-1.5);
      ctrl.setPreampDb(-3.0);
      ctrl.setBassQ(1.2);
      ctrl.setMonoDownmix(true);
      ctrl.setSwapChannels(true);

      s = container.read(audioFxProvider);
      expect(s.eqMode, EqMode.parametric);
      expect(s.hasChannelSplitEq, isTrue);
      expect(s.limiterEnabled, isTrue);
      expect(s.limiterThresholdDb, closeTo(-1.5, 0.01));
      expect(s.effectivePreampDb, closeTo(-3.0, 0.01));

      final payload = SkiftSoundLabDsp.serializeParams(s, isLiveTrack: false);
      expect(payload['eqMode'], 'parametric');
      expect(payload['preampDb'], closeTo(-3.0, 0.01));
      expect(payload['limiterEnabled'], isTrue);
      expect(payload['limiterThresholdDb'], closeTo(-1.5, 0.01));
      expect(payload['bassQ'], closeTo(1.2, 0.01));
      expect(payload['monoDownmix'], isTrue);
      expect(payload['swapChannels'], isTrue);
      expect((payload['parametricBands'] as List).isNotEmpty, isTrue);
    });

    test('per-device auto-assign saves and automatically restores device-specific EQ', () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final ctrl = container.read(audioFxProvider.notifier);
      const sonyBt = AudioOutputDevice(
        id: 10,
        name: 'Sony WH-1000XM5',
        kind: AudioOutputDeviceKind.bluetooth,
        address: 'AA:BB:CC:11:22:33',
        isActive: true,
        isExternal: true,
      );
      const speaker = AudioOutputDevice(
        id: 0,
        name: 'This phone',
        kind: AudioOutputDeviceKind.speaker,
        isActive: true,
      );

      // Assign Bass Extreme + Limiter to Sony Bluetooth headphones
      ctrl.applyEqPreset(EqPreset.bassExtreme);
      ctrl.setLimiterEnabled(true);
      await ctrl.assignCurrentEqToDevice(sonyBt, presetName: 'Sony Bass');

      // Assign Flat (no limiter) to Phone Speaker
      ctrl.applyEqPreset(EqPreset.flat);
      ctrl.setLimiterEnabled(false);
      await ctrl.assignCurrentEqToDevice(speaker, presetName: 'Speaker Flat');

      expect(container.read(audioFxProvider).deviceAssignments.length, 2);

      // Simulate switching back to Sony Bluetooth -> auto-restores Bass Extreme + Limiter
      final matched = ctrl.applyDeviceAssignmentIfMatched(sonyBt);
      expect(matched, isTrue);
      final restored = container.read(audioFxProvider);
      expect(restored.limiterEnabled, isTrue);
      expect(restored.eqBands[0], closeTo(9.0, 0.01));
    });
  });

  group('Skift EQ EQ & System-Wide EQ Sound Lab UI', () {
    testWidgets('opens Equalizer, switches 31B & Parametric PEQ, and opens System-Wide EQ', (tester) async {
      tester.view.physicalSize = const Size(1170, 2532);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(tester.view.reset);

      final container = ProviderContainer();
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: SkiftTheme.dark(),
            home: const Scaffold(body: DeckScreen()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 1. Open Equalizer section
      await tester.tap(find.byKey(const Key('sound_lab_tool_eq')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('eq_engine_mode_selector')), findsOneWidget);
      expect(find.byKey(const Key('eq_band_count_31')), findsOneWidget);

      // Switch to 31-band ISO Graphic EQ
      await tester.tap(find.byKey(const Key('eq_band_count_31')));
      await tester.pumpAndSettle();
      expect(container.read(audioFxProvider).graphicBandCount, 31);
      expect(find.byKey(const Key('skift_eq_graphic_31b_deck')), findsOneWidget);

      // Switch to Parametric EQ mode and add a band
      await tester.tap(find.text('Parametric (PEQ)'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('skift_eq_parametric_editor')), findsOneWidget);
      final beforeCount = container.read(audioFxProvider).parametricBands.length;
      await tester.tap(find.byKey(const Key('peq_add_band_button')));
      await tester.pumpAndSettle();
      expect(
        container.read(audioFxProvider).parametricBands.length,
        beforeCount + 1,
      );

      // Navigate back to Hub and open System-Wide EQ
      await tester.tap(find.byKey(const Key('sound_lab_section_back_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('sound_lab_tool_system_eq')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('fx_module_system_eq')), findsOneWidget);
      expect(find.text('FREE · NO PAYWALL'), findsNothing);
      expect(find.text('31B DynamicsProcessing'), findsNothing);

      // Toggle System-Wide EQ ON & switch to Known Players mode
      await tester.tap(find.byKey(const Key('system_eq_master_toggle')));
      await tester.pumpAndSettle();
      expect(container.read(systemEqualizerProvider).enabled, isTrue);

      await tester.tap(find.text('Known Players'));
      await tester.pumpAndSettle();
      expect(
        container.read(systemEqualizerProvider).mode,
        SystemEqEngineMode.sessions,
      );

      // System-Wide Precise Volume is opt-in (OFF by default) and steps by 1% when enabled
      expect(
        container.read(systemEqualizerProvider).preciseVolumeEnabled,
        isFalse,
      );
      final sectionScrollable = find
          .descendant(
            of: find.byKey(const Key('sound_lab_section_system_eq')),
            matching: find.byType(Scrollable),
          )
          .first;
      await tester.scrollUntilVisible(
        find.byKey(const Key('system_eq_precise_volume_toggle')),
        180,
        scrollable: sectionScrollable,
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('system_eq_precise_volume_toggle')));
      await tester.pumpAndSettle();
      expect(
        container.read(systemEqualizerProvider).preciseVolumeEnabled,
        isTrue,
      );
      final pctBefore =
          container.read(systemEqualizerProvider).preciseVolumePercent;
      await tester.tap(find.byKey(const Key('system_eq_precise_vol_plus')));
      await tester.pumpAndSettle();
      expect(
        container.read(systemEqualizerProvider).preciseVolumePercent,
        (pctBefore + 1).clamp(0, 100),
      );
      await tester.tap(find.byKey(const Key('system_eq_precise_vol_minus')));
      await tester.pumpAndSettle();
      expect(
        container.read(systemEqualizerProvider).preciseVolumePercent,
        pctBefore,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets(
      'Custom EQ tab is hidden by default, appears on edit, hides when saved preset is active in PRESETS, and no Skift EQ text is visible',
      (tester) async {
        tester.view.physicalSize = const Size(1170, 2532);
        tester.view.devicePixelRatio = 3.0;
        addTearDown(tester.view.reset);

        final container = ProviderContainer();
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: SkiftTheme.dark(),
              home: const Scaffold(body: DeckScreen()),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // No visible "Skift EQ" keyword on Sound Lab Hub
        expect(find.textContaining('Skift EQ', findRichText: true), findsNothing);

        // Open Equalizer section
        await tester.tap(find.byKey(const Key('sound_lab_tool_eq')));
        await tester.pumpAndSettle();

        expect(find.textContaining('Skift EQ', findRichText: true), findsNothing);

        final ctrl = container.read(audioFxProvider.notifier);

        // 1. Default state: Flat active, Custom tab hidden
        expect(container.read(audioFxProvider).isEqCustom, isFalse);
        expect(container.read(audioFxProvider).eqPreset, EqPreset.flat);
        expect(find.byKey(const Key('eq_quick_preset_custom')), findsNothing);
        expect(find.byKey(const Key('eq_quick_preset_flat')), findsOneWidget);

        // 2. Modifying a band while on Flat switches to Custom without mutating Flat
        ctrl.setEqBand(0, 4.5);
        await tester.pumpAndSettle();
        expect(container.read(audioFxProvider).isEqCustom, isTrue);
        expect(container.read(audioFxProvider).activeEqPresetLabel, 'Custom');
        expect(find.byKey(const Key('eq_quick_preset_custom')), findsOneWidget);
        expect(EqPreset.flat.gains.every((g) => g == 0.0), isTrue);

        // 3. Saving EQ settings shows the saved preset in PRESETS and hides Custom
        await tester.runAsync(() => ctrl.saveCustomPreset('Warm Bass'));
        await tester.pumpAndSettle();
        final afterSave = container.read(audioFxProvider);
        expect(afterSave.isEqCustom, isFalse);
        expect(afterSave.activeEqPresetLabel, 'Warm Bass');
        expect(afterSave.savedPresets.length, 1);
        final savedId = afterSave.savedPresets.first.id;
        expect(afterSave.activeSavedPresetId, savedId);
        expect(find.byKey(const Key('eq_quick_preset_custom')), findsNothing);
        expect(find.byKey(Key('eq_quick_saved_$savedId')), findsOneWidget);

        // 4. Modifying a band while on a saved preset switches back to Custom
        ctrl.setEqBand(9, 2.5);
        await tester.pumpAndSettle();
        expect(container.read(audioFxProvider).isEqCustom, isTrue);
        expect(container.read(audioFxProvider).activeSavedPresetId, isNull);
        expect(find.byKey(const Key('eq_quick_preset_custom')), findsOneWidget);

        // 5. Re-selecting saved preset in PRESETS activates it and hides Custom again
        final savedCard = find.byKey(Key('eq_quick_saved_$savedId'));
        final stripScrollable = find.descendant(
          of: find.byKey(const Key('eq_presets_horizontal_list')),
          matching: find.byType(Scrollable),
        );
        await tester.scrollUntilVisible(
          savedCard,
          120,
          scrollable: stripScrollable,
        );
        await tester.pumpAndSettle();
        await tester.tap(savedCard);
        await tester.pumpAndSettle();
        expect(container.read(audioFxProvider).isEqCustom, isFalse);
        expect(container.read(audioFxProvider).activeSavedPresetId, savedId);
        expect(container.read(audioFxProvider).eqBands[0], closeTo(4.5, 0.01));
        expect(container.read(audioFxProvider).eqBands[9], closeTo(0.0, 0.01));
        expect(find.byKey(const Key('eq_quick_preset_custom')), findsNothing);

        // 6. Tapping Flat resets back to 0 dB default and keeps Custom hidden
        final flatCard = find.byKey(const Key('eq_quick_preset_flat'));
        await tester.scrollUntilVisible(
          flatCard,
          -120,
          scrollable: stripScrollable,
        );
        await tester.pumpAndSettle();
        await tester.tap(flatCard);
        await tester.pumpAndSettle();
        expect(container.read(audioFxProvider).isEqCustom, isFalse);
        expect(container.read(audioFxProvider).activeSavedPresetId, isNull);
        expect(container.read(audioFxProvider).eqPreset, EqPreset.flat);
        expect(
          container.read(audioFxProvider).eqBands.every((g) => g == 0.0),
          isTrue,
        );
        expect(find.byKey(const Key('eq_quick_preset_custom')), findsNothing);

        // 7. Import / Export sheet also has zero Skift EQ text
        final importExportBtn = find.byKey(const Key('eq_import_export_button'));
        await tester.ensureVisible(importExportBtn);
        await tester.pumpAndSettle();
        await tester.tap(importExportBtn);
        await tester.pump(const Duration(milliseconds: 350));
        expect(find.text('Import & Export EQ Presets'), findsOneWidget);
        expect(find.text('Copy EQ JSON'), findsOneWidget);
        expect(find.textContaining('Skift EQ', findRichText: true), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );

    Future<ProviderContainer> openToneDeck(WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 2340);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      final container = ProviderContainer();
      addTearDown(container.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: SkiftTheme.dark(),
            home: const Scaffold(body: DeckScreen()),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('sound_lab_tool_eq')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('eq_tone_knob_deck')));
      await tester.pumpAndSettle();
      return container;
    }

    test(
        'RotaryDialAngularTracker handles ±π wrap, top/bottom arcs, dead-zone, delta clamp & physical stops',
        () {
      const center = Offset(100, 100);
      const radius = 42.0;
      Offset polar(double angleRad, [double r = 36.0]) => Offset(
            center.dx + math.cos(angleRad) * r,
            center.dy + math.sin(angleRad) * r,
          );

      // 1. Full clockwise arc starting bottom-left (135° / 2.356 rad),
      //    crossing the ±π seam at 9 o'clock (180°), over top (-90°), and
      //    moving DOWNWARD along the right side (0° -> +45°) without reversing.
      final tracker = RotaryDialAngularTracker(initialNormalized: 0.0);
      var angle = 135.0 * math.pi / 180.0;
      tracker.begin(
        initialNormalized: 0.0,
        center: center,
        position: polar(angle),
        radius: radius,
      );
      var prev = tracker.normalized;
      // 18 steps of +15° = +270° clockwise (crosses +π -> -π seam cleanly)
      for (var step = 0; step < 18; step++) {
        angle += 15.0 * math.pi / 180.0;
        final updated = tracker.update(
          center: center,
          position: polar(angle),
          radius: radius,
        );
        expect(updated, isNotNull);
        expect(updated!, greaterThan(prev));
        prev = updated;
      }
      // 270° / 300° = 0.90 exact normalized travel
      expect(tracker.normalized, closeTo(0.90, 0.005));

      // 2. Continuing clockwise past 300° hits hard stop at 1.0 (no wrap-around)
      for (var step = 0; step < 6; step++) {
        angle += 15.0 * math.pi / 180.0;
        tracker.update(
          center: center,
          position: polar(angle),
          radius: radius,
        );
      }
      expect(tracker.normalized, 1.0);

      // 3. Counter-clockwise arc back across ±π decreases monotonically to 0.0
      prev = tracker.normalized;
      for (var step = 0; step < 24; step++) {
        angle -= 15.0 * math.pi / 180.0;
        tracker.update(
          center: center,
          position: polar(angle),
          radius: radius,
        );
        expect(tracker.normalized, lessThanOrEqualTo(prev));
        prev = tracker.normalized;
      }
      expect(tracker.normalized, 0.0);

      // 4. Crossing inner dead-zone (< 15% of radius) never causes a 180° flip
      final dz = RotaryDialAngularTracker(initialNormalized: 0.5);
      dz.begin(
        initialNormalized: 0.5,
        center: center,
        position: polar(0.0, 32.0), // 3 o'clock
        radius: radius,
      );
      expect(
        dz.update(center: center, position: center + const Offset(2, 0), radius: radius),
        isNull,
      );
      // Exit on the exact opposite side (9 o'clock): first outside sample re-anchors
      expect(
        dz.update(center: center, position: polar(math.pi, 32.0), radius: radius),
        isNull,
      );
      expect(dz.normalized, closeTo(0.5, 0.0001));

      // 5. Sudden single-frame jump > 0.5 rad is clamped to max 0.5 rad
      final jitter = RotaryDialAngularTracker(initialNormalized: 0.2);
      jitter.begin(
        initialNormalized: 0.2,
        center: center,
        position: polar(-math.pi / 2), // 12 o'clock
        radius: radius,
      );
      final afterJump = jitter.update(
        center: center,
        position: polar(0.0), // +1.57 rad jump in a single frame
        radius: radius,
      );
      expect(
        afterJump,
        closeTo(0.2 + 0.5 / (300.0 * math.pi / 180.0), 0.001),
      );
    });

    testWidgets(
        'EQ tone dials ignore taps & instant slides (scroll-safe) and track clockwise/CCW arcs on hold',
        (tester) async {
      final container = await openToneDeck(tester);
      final bass = find.byKey(const Key('eq_bass_knob'));
      final treble = find.byKey(const Key('eq_treble_knob'));
      final lock = StudioScrollLockScope.maybeOf(tester.element(bass))!;

      // Compute the circular dial's center (top 84x84 square inside the tile)
      Offset dialCenter(Finder f) =>
          tester.getTopLeft(f) + Offset(tester.getSize(f).width / 2, 4 + 42);
      Offset arcPoint(Offset c, double deg, [double r = 34.0]) {
        final rad = deg * math.pi / 180.0;
        return Offset(c.dx + math.cos(rad) * r, c.dy + math.sin(rad) * r);
      }

      // 1. Quick single tap on the dial must NOT focus or alter bassGainDb
      await tester.tapAt(dialCenter(bass));
      await tester.pumpAndSettle();
      expect(lock.isLocked, isFalse);
      expect(container.read(audioFxProvider).bassGainDb, 0.0);

      // 2. Instant slide / vertical scroll without holding must NOT alter bassGainDb
      await tester.dragFrom(
        arcPoint(dialCenter(bass), 220),
        const Offset(50, 0),
      );
      await tester.pumpAndSettle();
      expect(container.read(audioFxProvider).bassGainDb, 0.0);
      await tester.dragFrom(dialCenter(bass), const Offset(0, -140));
      await tester.pumpAndSettle();
      expect(container.read(audioFxProvider).bassGainDb, 0.0);
      await tester.ensureVisible(bass);
      await tester.pumpAndSettle();

      // 3. Hold (> 140 ms) focuses the dial & locks page scrolling; sweeping
      //    clockwise from 140° across 180° (±π seam), over top, and down right
      //    side increases monotonically with zero reversal!
      final bassTopCenter = dialCenter(bass);
      final g = await tester.startGesture(arcPoint(bassTopCenter, 140));
      await tester.pump(const Duration(milliseconds: 170));
      expect(lock.isLocked, isTrue);

      var prevDb = container.read(audioFxProvider).bassGainDb;
      for (final deg in [160.0, 180.0, 200.0, 225.0, 250.0, 275.0, 300.0, 325.0, 350.0, 375.0, 400.0]) {
        await g.moveTo(arcPoint(bassTopCenter, deg));
        await tester.pump();
        final cur = container.read(audioFxProvider).bassGainDb;
        expect(cur, greaterThanOrEqualTo(prevDb));
        prevDb = cur;
      }
      // 260° clockwise out of 300° travel -> ~13.0 dB (zero backfire while moving down right side!)
      expect(prevDb, greaterThan(11.5));
      expect(prevDb, lessThanOrEqualTo(15.0));

      // Continue clockwise past physical stop -> stays clamped at 15.0 dB (no wrap)
      for (final deg in [420.0, 440.0, 460.0]) {
        await g.moveTo(arcPoint(bassTopCenter, deg));
        await tester.pump();
      }
      expect(container.read(audioFxProvider).bassGainDb, 15.0);

      // Reverse counter-clockwise -> decreases cleanly
      await g.moveTo(arcPoint(bassTopCenter, 440.0));
      await tester.pump();
      await g.moveTo(arcPoint(bassTopCenter, 415.0));
      await tester.pump();
      await g.up();
      await tester.pumpAndSettle();
      expect(lock.isLocked, isFalse);
      expect(container.read(audioFxProvider).bassGainDb, lessThan(15.0));

      // 4. Treble hold + clockwise arc + double-tap reset + tap numeric input
      final trebleTopCenter = dialCenter(treble);
      final tg = await tester.startGesture(arcPoint(trebleTopCenter, 210));
      await tester.pump(const Duration(milliseconds: 170));
      expect(lock.isLocked, isTrue);
      for (final deg in [230.0, 255.0, 280.0, 305.0]) {
        await tg.moveTo(arcPoint(trebleTopCenter, deg));
        await tester.pump();
      }
      await tg.up();
      await tester.pumpAndSettle();
      expect(container.read(audioFxProvider).trebleGainDb, greaterThan(3.0));
      expect(lock.isLocked, isFalse);

      final label = find.descendant(of: treble, matching: find.text('Treble'));
      await tester.tap(label);
      await tester.pump(const Duration(milliseconds: 80));
      await tester.tap(label);
      await tester.pumpAndSettle();
      expect(container.read(audioFxProvider).trebleGainDb, 0);
      expect(find.byType(TextField), findsNothing);

      await tester.tap(label);
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsOneWidget);
    });

    testWidgets(
      'Equalizer embeds Bass & Treble rotary tone deck with Equ/Limit/Tone pills and expandable Freq/Q tuning without overflow on 360x780',
      (tester) async {
        final container = await openToneDeck(tester);
        expect(find.byKey(const Key('eq_tone_knob_deck')), findsOneWidget);
        expect(find.byKey(const Key('eq_bass_knob')), findsOneWidget);
        expect(find.byKey(const Key('eq_treble_knob')), findsOneWidget);
        expect(find.byKey(const Key('eq_tone_deck_equ_pill')), findsOneWidget);
        expect(find.byKey(const Key('eq_tone_deck_limit_pill')), findsOneWidget);
        expect(find.byKey(const Key('eq_tone_deck_tone_pill')), findsOneWidget);
        expect(find.byKey(const Key('eq_tone_deck_header_pill')), findsNothing);
        expect(find.textContaining('Skift EQ', findRichText: true), findsNothing);

        // Hold & drag clockwise over the top of Bass knob -> boosts bassGainDb smoothly
        final bassDial = find.byKey(const Key('eq_bass_knob'));
        final bassTop = tester.getTopLeft(bassDial) +
            Offset(tester.getSize(bassDial).width / 2, 10);
        final bassG = await tester.startGesture(bassTop + const Offset(-24, 6));
        await tester.pump(const Duration(milliseconds: 170));
        await bassG.moveBy(const Offset(24, -6));
        await tester.pump();
        await bassG.moveBy(const Offset(24, 6));
        await tester.pump();
        await bassG.up();
        await tester.pumpAndSettle();
        expect(container.read(audioFxProvider).bassGainDb, greaterThan(1.0));
        expect(container.read(audioFxProvider).toneEnabled, isTrue);

        // Hold & drag clockwise over the top of Treble knob -> boosts trebleGainDb smoothly
        final trebleDial = find.byKey(const Key('eq_treble_knob'));
        final trebleTop = tester.getTopLeft(trebleDial) +
            Offset(tester.getSize(trebleDial).width / 2, 10);
        final trebleG =
            await tester.startGesture(trebleTop + const Offset(-20, 6));
        await tester.pump(const Duration(milliseconds: 170));
        await trebleG.moveBy(const Offset(20, -6));
        await tester.pump();
        await trebleG.moveBy(const Offset(20, 6));
        await tester.pump();
        await trebleG.up();
        await tester.pumpAndSettle();
        expect(container.read(audioFxProvider).trebleGainDb, greaterThan(0.5));

        // Toggle Equ & Limit quick pills
        final equBefore = container.read(audioFxProvider).eqEnabled;
        await tester.tap(find.byKey(const Key('eq_tone_deck_equ_pill')));
        await tester.pumpAndSettle();
        expect(container.read(audioFxProvider).eqEnabled, !equBefore);

        final limBefore = container.read(audioFxProvider).limiterEnabled;
        await tester.tap(find.byKey(const Key('eq_tone_deck_limit_pill')));
        await tester.pumpAndSettle();
        expect(container.read(audioFxProvider).limiterEnabled, !limBefore);

        // Tap shelf tuning button to expand Freq & Q tuning drawer
        await tester.tap(find.byKey(const Key('eq_tone_deck_reset_btn')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('eq_bass_freq_fader')), findsOneWidget);
        expect(find.byKey(const Key('eq_treble_freq_fader')), findsOneWidget);

        // Verify precision + and - buttons on 10-band EQ meters & Preamp (0.1 dB exact steps)
        final band0Plus = find.byKey(const Key('eq_band_0_plus'));
        final band0Minus = find.byKey(const Key('eq_band_0_minus'));
        await tester.ensureVisible(band0Plus);
        await tester.pumpAndSettle();
        await tester.tap(band0Plus);
        await tester.tap(band0Plus);
        await tester.tap(band0Plus);
        await tester.pumpAndSettle();
        expect(container.read(audioFxProvider).eqBands[0], closeTo(0.3, 0.001));
        await tester.tap(band0Minus);
        await tester.pumpAndSettle();
        expect(container.read(audioFxProvider).eqBands[0], closeTo(0.2, 0.001));

        // Verify precision + and - buttons on 31-band multi-band EQ meters
        final btn31 = find.byKey(const Key('eq_band_count_31'));
        await tester.ensureVisible(btn31);
        await tester.pumpAndSettle();
        await tester.tap(btn31);
        await tester.pumpAndSettle();
        final multi0Plus = find.byKey(const Key('eq_multi_band_0_plus'));
        final multi0Minus = find.byKey(const Key('eq_multi_band_0_minus'));
        await tester.ensureVisible(multi0Plus);
        await tester.pumpAndSettle();
        final before31 = container.read(audioFxProvider).activeGraphicGains[0];
        await tester.tap(multi0Plus);
        await tester.tap(multi0Plus);
        await tester.pumpAndSettle();
        expect(
          container.read(audioFxProvider).activeGraphicGains[0],
          closeTo(before31 + 0.2, 0.001),
        );
        await tester.tap(multi0Minus);
        await tester.pumpAndSettle();
        expect(
          container.read(audioFxProvider).activeGraphicGains[0],
          closeTo(before31 + 0.1, 0.001),
        );
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'EQ faders ignore taps & instant slides (scroll-safe) and adjust smoothly on hold',
      (tester) async {
        final container = await openToneDeck(tester);
        final band0Plus = find.byKey(const Key('eq_band_0_plus'));
        await tester.ensureVisible(band0Plus);
        await tester.pumpAndSettle();

        final faders = find.byKey(const Key('fx_minimal_eq_faders'));
        final lock = StudioScrollLockScope.maybeOf(tester.element(faders))!;
        // Point directly on band 0's vertical slider track (below its '+' button)
        final trackCenter = tester.getCenter(band0Plus) + const Offset(0, 80);

        // 1. Single tap on slider track must NOT alter band 0
        await tester.tapAt(trackCenter - const Offset(0, 30));
        await tester.pumpAndSettle();
        expect(container.read(audioFxProvider).eqBands[0], 0.0);
        expect(lock.isLocked, isFalse);

        // 2. Instant vertical slide without holding must NOT alter band 0
        await tester.dragFrom(trackCenter, const Offset(0, -60));
        await tester.pumpAndSettle();
        expect(container.read(audioFxProvider).eqBands[0], 0.0);
        await tester.ensureVisible(band0Plus);
        await tester.pumpAndSettle();

        // 3. Hold (> 140 ms) locks scroll without jumping, then dragging UP boosts band 0
        final heldCenter = tester.getCenter(band0Plus) + const Offset(0, 80);
        final g = await tester.startGesture(heldCenter);
        await tester.pump(const Duration(milliseconds: 170));
        expect(lock.isLocked, isTrue);
        expect(container.read(audioFxProvider).eqBands[0], 0.0);

        await g.moveBy(const Offset(0, -45));
        await tester.pump();
        await g.up();
        await tester.pumpAndSettle();
        expect(lock.isLocked, isFalse);
        expect(container.read(audioFxProvider).eqBands[0], greaterThan(3.0));
      },
    );
  });
}

