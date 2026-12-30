import 'package:skift_app/features/deck/widgets/native_eq_response_painter.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:skift_app/core/audio/skift_audio_controller.dart';
import 'package:skift_app/core/audio/skift_sound_lab_dsp.dart';
import 'package:skift_app/core/config/app_config.dart';
import 'package:skift_app/core/models/audio_fx_state.dart';
import 'package:skift_app/core/models/media_track.dart';
import 'package:skift_app/core/network/direct_soundcloud_client.dart';
import 'package:skift_app/core/network/direct_ytmusic_client.dart';
import 'package:skift_app/core/providers/skift_providers.dart';
import 'package:skift_app/core/theme/skift_theme.dart';
import 'package:skift_app/features/deck/deck_screen.dart';
import 'package:material_ui/material_ui.dart';

class _RecordingSoundLabDsp extends SkiftSoundLabDsp {
  final List<Map<String, dynamic>> syncedPayloads = [];
  final List<double> volumeBoostCalls = [];
  int beginPauseTailCalls = 0;
  int cancelPauseTailCalls = 0;
  bool? lastCancelClearBuffers;
  int clearBuffersCalls = 0;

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
    syncedPayloads.add(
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

  @override
  Future<bool> setVolumeBoost(double volumeBoost) async {
    volumeBoostCalls.add(volumeBoost);
    return true;
  }

  @override
  Future<bool> beginPauseTail() async {
    beginPauseTailCalls++;
    return true;
  }

  @override
  Future<void> cancelPauseTail({bool clearBuffers = false}) async {
    cancelPauseTailCalls++;
    lastCancelClearBuffers = clearBuffers;
  }

  @override
  Future<void> clearBuffers() async {
    clearBuffersCalls++;
  }
}

class _TestAudioController extends SkiftAudioController {
  _TestAudioController({
    required super.readConfig,
    required super.readFx,
    required super.ytMusicClient,
    required super.soundCloudClient,
    required super.soundLabDsp,
    PlaybackState? initialState,
  }) {
    if (initialState != null) {
      state = initialState;
    }
  }

  void setTestState(PlaybackState next) => state = next;
}

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  group('Sound Lab DSP sync & sudden-pause reverb tail trigger', () {
    test('every Sound Lab module setter syncs complete DSP params to native bridge', () {
      final dsp = _RecordingSoundLabDsp();
      final container = ProviderContainer(
        overrides: [
          audioControllerProvider.overrideWith(
            (ref) => _TestAudioController(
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

      // Instantiate controller first
      container.read(audioControllerProvider.notifier);
      dsp.syncedPayloads.clear();

      final fx = container.read(audioFxProvider.notifier);
      fx.setTapeWobble(0.35);
      fx.setVinylCrackle(0.25);
      fx.setReverbSpace(ReverbSpaceType.cathedral);
      fx.setReverbWet(0.48);
      fx.setReverbDecay(5.4);
      fx.setReverbPreDelayMs(45.0);
      fx.setReverbHfDampingHz(4200.0);
      fx.setDelayPingPong(false);
      fx.setDelayMix(0.30);
      fx.setDelayTimeMs(410.0);
      fx.setDelayFeedback(0.55);
      fx.setDelayToneHz(3200.0);
      fx.setStutterShape(StutterShape.saw);
      fx.setStutterDepth(0.40);
      fx.setStutterRateHz(12.0);
      fx.setAutoPanDepth(0.50);
      fx.setAutoPanRateHz(2.4);
      fx.setOverdrive(0.33);
      fx.setBitcrusher(0.22);
      fx.setChorusMix(0.44);
      fx.setChorusRateHz(1.8);
      fx.setBassGainDb(6.0);
      fx.setBassFreqHz(110.0);
      fx.setTrebleGainDb(4.0);
      fx.setTrebleFreqHz(7500.0);
      fx.applyCompressorPreset(CompressorPreset.punch);
      fx.toggleSpatial8d(true);
      fx.setStereoPan(-0.25);
      fx.setStereoWidth(1.45);
      fx.setOrbit8dSpeedHz(0.30);
      fx.setEqBand(3, 5.5);
      fx.setFilterType(SweepFilterType.lowpass);
      fx.setFilterCutoffNorm(0.52);
      fx.setFilterResonanceQ(4.5);
      fx.selectAutoEq(AutoEqEntry.defaultProfiles.last); // HD 600

      expect(dsp.syncedPayloads.length, greaterThanOrEqualTo(34));
      final latest = dsp.syncedPayloads.last;
      expect(latest['tapeWobble'], closeTo(0.35, 0.001));
      expect(latest['vinylCrackle'], closeTo(0.25, 0.001));
      expect(latest['reverbSpace'], 'cathedral');
      expect(latest['reverbWet'], closeTo(0.48, 0.001));
      expect(latest['reverbDecay'], closeTo(5.4, 0.001));
      expect(latest['reverbPreDelayMs'], closeTo(45.0, 0.001));
      expect(latest['reverbHfDampingHz'], closeTo(4200.0, 0.001));
      expect(latest['delayPingPong'], isFalse);
      expect(latest['delayMix'], closeTo(0.30, 0.001));
      expect(latest['stutterShape'], 'saw');
      expect(latest['stutterDepth'], closeTo(0.40, 0.001));
      expect(latest['overdrive'], closeTo(0.33, 0.001));
      expect(latest['bitcrusher'], closeTo(0.22, 0.001));
      expect(latest['chorusMix'], closeTo(0.44, 0.001));
      expect(latest['bassGainDb'], closeTo(6.0, 0.001));
      expect(latest['trebleGainDb'], closeTo(4.0, 0.001));
      expect(latest['compMix'], closeTo(CompressorPreset.punch.mix, 0.001));
      expect(latest['spatial8d'], isTrue);
      expect(latest['stereoPan'], closeTo(-0.25, 0.001));
      expect(latest['stereoWidth'], closeTo(1.45, 0.001));
      expect((latest['eqBands'] as List)[3], closeTo(5.5, 0.001));
      expect(latest['filterType'], 'lowpass');
      expect((latest['autoEqBands'] as List)[0], closeTo(5.0, 0.001));

      // Selecting Normal macro cleanly resets non-macro creative FX (no stale leaks!)
      fx.selectMacro(VibeMacro.original);
      final afterNormal = dsp.syncedPayloads.last;
      expect(afterNormal['reverbWet'], 0.0);
      expect(afterNormal['delayMix'], 0.0);
      expect(afterNormal['overdrive'], 0.0);
      expect(afterNormal['stutterDepth'], 0.0);
      expect(afterNormal['compMix'], 0.0);
      expect(afterNormal['filterType'], 'off');
      expect(afterNormal['spatial8d'], isFalse);
      // Preserves EQ, Tone (Bass/Treble), and headphone AutoEQ across macro changes
      expect(afterNormal['bassGainDb'], closeTo(6.0, 0.001));
      expect(afterNormal['trebleGainDb'], closeTo(4.0, 0.001));
      expect((afterNormal['eqBands'] as List)[3], closeTo(5.5, 0.001));
      expect((afterNormal['autoEqBands'] as List)[0], closeTo(5.0, 0.001));

      // Selecting calibrated 8D Sound Presets syncs studio binaural orbit & reverb acoustics
      fx.selectMacro(VibeMacro.spatial8d);
      final p8d = dsp.syncedPayloads.last;
      expect(p8d['spatial8d'], isTrue);
      expect(p8d['reverbSpace'], 'hall');
      expect(p8d['reverbWet'], closeTo(0.22, 0.001));
      expect(p8d['reverbDecay'], closeTo(2.6, 0.001));
      expect(p8d['reverbPreDelayMs'], closeTo(36.0, 0.001));
      expect(p8d['reverbHfDampingHz'], closeTo(9800.0, 0.001));
      expect(p8d['orbit8dSpeedHz'], closeTo(0.14, 0.001));
      expect(p8d['stereoWidth'], closeTo(1.12, 0.001));

      fx.selectMacro(VibeMacro.spatial8dSlowedReverb);
      final p8dSlow = dsp.syncedPayloads.last;
      expect(p8dSlow['spatial8d'], isTrue);
      expect(p8dSlow['reverbSpace'], 'cathedral');
      expect(p8dSlow['reverbWet'], closeTo(0.36, 0.001));
      expect(p8dSlow['orbit8dSpeedHz'], closeTo(0.115, 0.001));

      fx.selectMacro(VibeMacro.spatial8dNightcore);
      final p8dNc = dsp.syncedPayloads.last;
      expect(p8dNc['spatial8d'], isTrue);
      expect(p8dNc['reverbSpace'], 'plate');
      expect(p8dNc['reverbWet'], closeTo(0.18, 0.001));
      expect(p8dNc['orbit8dSpeedHz'], closeTo(0.175, 0.001));
    });

    test('sudden pause triggers native reverb tail drain only when reverb/delay is active and not live/bypassed', () async {
      final dsp = _RecordingSoundLabDsp();
      const musicTrack = MediaTrack(
        id: 'trk_1',
        title: 'Midnight Echo',
        artist: 'Skift',
        provider: TrackProvider.local,
        localFilePath: '/music/test.flac',
      );
      const radioTrack = MediaTrack(
        id: 'rad_1',
        title: 'Live FM',
        artist: 'Radio',
        provider: TrackProvider.radio,
        isLive: true,
      );

      late _TestAudioController audioCtrl;
      final container = ProviderContainer(
        overrides: [
          audioControllerProvider.overrideWith((ref) {
            audioCtrl = _TestAudioController(
              readConfig: () => const SkiftAppConfig(apiBaseUrl: ''),
              readFx: () => ref.read(audioFxProvider),
              ytMusicClient: DirectYtMusicClient(),
              soundCloudClient: DirectSoundCloudClient(),
              soundLabDsp: dsp,
              initialState: const PlaybackState(
                currentTrack: musicTrack,
                isPlaying: true,
              ),
            );
            return audioCtrl;
          }),
        ],
      );
      addTearDown(container.dispose);

      container.read(audioControllerProvider.notifier);
      final fx = container.read(audioFxProvider.notifier);

      // 1. Reverb OFF -> sudden pause does NOT drain tail
      await audioCtrl.pause();
      expect(dsp.beginPauseTailCalls, 0);

      // 2. Reverb ON (45% wet) -> sudden pause MUST trigger native pause tail drain!
      fx.setReverbWet(0.45);
      audioCtrl.setTestState(audioCtrl.state.copyWith(isPlaying: true));
      await audioCtrl.pause();
      expect(dsp.beginPauseTailCalls, 1);

      // 3. Master Bypass ON -> sudden pause does NOT drain tail
      fx.toggleMasterBypass(true);
      audioCtrl.setTestState(audioCtrl.state.copyWith(isPlaying: true));
      await audioCtrl.pause();
      expect(dsp.beginPauseTailCalls, 1);

      // 4. Live Radio (Pure Broadcast Mode) -> sudden pause does NOT drain tail
      fx.toggleMasterBypass(false);
      audioCtrl.setTestState(
        const PlaybackState(currentTrack: radioTrack, isPlaying: true),
      );
      await audioCtrl.pause();
      expect(dsp.beginPauseTailCalls, 1);

      // 5. Seek clears tail buffers cleanly
      audioCtrl.setTestState(
        const PlaybackState(
          currentTrack: musicTrack,
          isPlaying: true,
          duration: Duration(minutes: 3),
        ),
      );
      await audioCtrl.seek(const Duration(seconds: 30));
      expect(dsp.cancelPauseTailCalls, greaterThanOrEqualTo(1));
      expect(dsp.lastCancelClearBuffers, isTrue);
    });

    test('CustomFxPreset round-trips all Sound Lab parameters faithfully', () {
      const preset = CustomFxPreset(
        id: 'p1',
        name: 'Cathedral Tape',
        speed: 0.84,
        pitch: 0.84,
        tapeVarispeed: true,
        tapeWobble: 0.42,
        vinylCrackle: 0.31,
        reverbSpace: ReverbSpaceType.cathedral,
        reverbWet: 0.62,
        reverbDecay: 5.5,
        reverbPreDelayMs: 65.0,
        reverbHfDampingHz: 3800.0,
        delayPingPong: false,
        delayMix: 0.28,
        delayTimeMs: 420.0,
        delayFeedback: 0.54,
        delayToneHz: 2900.0,
        stutterShape: StutterShape.sine,
        stutterDepth: 0.25,
        stutterRateHz: 6.0,
        autoPanDepth: 0.4,
        autoPanRateHz: 1.8,
        bassGainDb: 4.5,
        bassFreqHz: 105.0,
        trebleGainDb: -2.0,
        trebleFreqHz: 7200.0,
        spatial8d: true,
        stereoPan: 0.2,
        stereoWidth: 1.4,
        orbit8dSpeedHz: 0.25,
        eqBands: [2, 1, 0, -1, 0, 1, 2, 3, 1, 0],
        filterType: SweepFilterType.lowpass,
        filterCutoffNorm: 0.62,
        filterResonanceQ: 3.5,
        overdrive: 0.22,
        bitcrusher: 0.12,
        chorusMix: 0.33,
        chorusRateHz: 1.9,
        compPreset: CompressorPreset.punch,
        compMix: 0.6,
        compThresholdDb: -22.0,
        compRatio: 6.0,
        compMakeupDb: 3.5,
        compAttackMs: 6.0,
        compReleaseMs: 130.0,
      );

      final restored = CustomFxPreset.fromJson(preset.toJson());
      expect(restored.tapeWobble, closeTo(0.42, 0.001));
      expect(restored.vinylCrackle, closeTo(0.31, 0.001));
      expect(restored.reverbPreDelayMs, closeTo(65.0, 0.001));
      expect(restored.reverbHfDampingHz, closeTo(3800.0, 0.001));
      expect(restored.delayPingPong, isFalse);
      expect(restored.delayTimeMs, closeTo(420.0, 0.001));
      expect(restored.delayFeedback, closeTo(0.54, 0.001));
      expect(restored.delayToneHz, closeTo(2900.0, 0.001));
      expect(restored.stutterShape, StutterShape.sine);
      expect(restored.stutterDepth, closeTo(0.25, 0.001));
      expect(restored.autoPanDepth, closeTo(0.4, 0.001));
      expect(restored.chorusRateHz, closeTo(1.9, 0.001));
      expect(restored.compPreset, CompressorPreset.punch);
      expect(restored.compThresholdDb, closeTo(-22.0, 0.001));
      expect(restored.stereoPan, closeTo(0.2, 0.001));
      expect(restored.orbit8dSpeedHz, closeTo(0.25, 0.001));
    });
  });

  group('Scroll-safe Sound Lab knobs & controls (zero accidental adjustments)', () {
    testWidgets('vertical scrolling directly on knobs and faders never alters their values, while horizontal drag adjusts knobs', (tester) async {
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

      final reverbKnob = find.byKey(const Key('vst_knob_reverb'));
      final bassKnob = find.byKey(const Key('vst_knob_bass'));
      expect(reverbKnob, findsOneWidget);
      expect(bassKnob, findsOneWidget);

      // 1. Vertical scroll starting DIRECTLY on the Reverb knob -> MUST scroll page and NOT adjust Reverb!
      final reverbPosBefore = tester.getTopLeft(reverbKnob);
      await tester.drag(reverbKnob, const Offset(0, -240));
      await tester.pumpAndSettle();

      expect(container.read(audioFxProvider).reverbWet, 0.0);
      expect(container.read(audioFxProvider).bassGainDb, 0.0);
      // Confirm the Sound Lab list actually scrolled upward
      final scrollAfterDrag =
          tester.getTopLeft(find.byKey(const Key('sound_lab_tool_tempo')));
      expect(scrollAfterDrag.dy, lessThan(reverbPosBefore.dy + 260));

      // Scroll back to top cleanly
      await tester.drag(
        find.byKey(const Key('sound_lab_root')),
        const Offset(0, 320),
      );
      await tester.pumpAndSettle();

      // 2. Vertical scroll starting DIRECTLY on the Speed precision fader -> MUST NOT jump speed!
      final speedFader = find.byKey(const Key('fx_slider_speed'));
      if (speedFader.evaluate().isNotEmpty) {
        await tester.drag(speedFader, const Offset(0, -180));
        await tester.pumpAndSettle();
        expect(container.read(audioFxProvider).speed, 1.0);
        await tester.drag(
          find.byKey(const Key('sound_lab_root')),
          const Offset(0, 220),
        );
        await tester.pumpAndSettle();
      }

      // 3. Deliberate HORIZONTAL drag on Reverb knob -> MUST smoothly increase reverbWet!
      await tester.drag(reverbKnob, const Offset(64, 0));
      await tester.pumpAndSettle();
      expect(container.read(audioFxProvider).reverbWet, greaterThan(0.25));

      // 4. Double-tap on Reverb knob -> resets back to 0.0 cleanly!
      await tester.tap(reverbKnob);
      await tester.pump(const Duration(milliseconds: 50));
      await tester.tap(reverbKnob);
      await tester.pumpAndSettle();
      expect(container.read(audioFxProvider).reverbWet, 0.0);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
      'Sound Lab hides unrelated Intro button; holding a knob locks scroll while swiping left decreases and swiping right increases',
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

        expect(find.byKey(const Key('deck_replay_intro_button')), findsNothing);
        expect(find.text('Intro'), findsNothing);

        final bassKnob = find.byKey(const Key('vst_knob_bass'));
        expect(bassKnob, findsOneWidget);
        final listViewBefore = tester.widget<ListView>(
          find.byKey(const Key('sound_lab_root')),
        );
        final scrollCtrl = listViewBefore.controller!;
        final scrollStart = scrollCtrl.offset;

        // Hold Bass knob (160ms > 140ms hold-focus threshold) then swipe RIGHT
        // even with vertical drift -> must INCREASE Bass and NOT scroll page!
        final center = tester.getCenter(bassKnob);
        final rightGesture = await tester.startGesture(center);
        await tester.pump(const Duration(milliseconds: 170));
        await rightGesture.moveBy(const Offset(56, -45));
        await tester.pump();
        await rightGesture.up();
        await tester.pumpAndSettle();

        final bassAfterRight = container.read(audioFxProvider).bassGainDb;
        expect(bassAfterRight, greaterThan(4.0));
        expect(scrollCtrl.offset, closeTo(scrollStart, 0.5));

        // Hold Bass knob again then swipe LEFT with vertical drift -> must
        // DECREASE Bass and NOT scroll page!
        final leftGesture = await tester.startGesture(center);
        await tester.pump(const Duration(milliseconds: 170));
        await leftGesture.moveBy(const Offset(-96, 55));
        await tester.pump();
        await leftGesture.up();
        await tester.pumpAndSettle();

        final bassAfterLeft = container.read(audioFxProvider).bassGainDb;
        expect(bassAfterLeft, lessThan(bassAfterRight - 4.0));
        expect(bassAfterLeft, closeTo(0.0, 0.01));
        expect(scrollCtrl.offset, closeTo(scrollStart, 0.5));
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'holding an EQ meter locks page scrolling and focuses the band vertically like Skift EQ',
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

        // Open Equalizer dedicated main section and switch to Curve mode
        await tester.tap(find.byKey(const Key('sound_lab_tool_eq')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('fx_minimal_eq_faders')), findsOneWidget);
        expect(
          find.byKey(const Key('sound_lab_section_back_button')),
          findsOneWidget,
        );

        await tester.tap(find.text('Curve'));
        await tester.pumpAndSettle();

        final eqCanvas = find.byKey(const Key('fx_10band_eq_canvas'));
        final sectionScrollable = find
            .descendant(
              of: find.byKey(const Key('sound_lab_section_eq')),
              matching: find.byType(Scrollable),
            )
            .first;
        await tester.scrollUntilVisible(
          eqCanvas,
          200,
          scrollable: sectionScrollable,
        );
        await tester.pumpAndSettle();
        expect(eqCanvas, findsOneWidget);

        final listView = tester.widget<ListView>(
          find.byKey(const Key('sound_lab_section_eq')),
        );
        final scrollCtrl = listView.controller!;
        final scrollBefore = scrollCtrl.offset;

        // Touch/hold band 2 (125 Hz) near 0 dB center, then drag straight UP
        // with slight horizontal drift -> must boost band 2, keep adjacent
        // bands untouched, and NOT scroll the page!
        final rect = tester.getRect(eqCanvas);
        final plot = EqPlot.bounds(rect.size);
        final bandStart = rect.topLeft + Offset(EqPlot.x(plot, 125), EqPlot.y(plot, 0));

        final boostGesture = await tester.startGesture(bandStart);
        await tester.pump(const Duration(milliseconds: 140));
        await boostGesture.moveBy(const Offset(4, -46));
        await tester.pump();
        await boostGesture.up();
        await tester.pumpAndSettle();

        final bandsAfterBoost = container.read(audioFxProvider).eqBands;
        expect(bandsAfterBoost[2], greaterThan(4.0));
        expect(bandsAfterBoost[1], closeTo(0.0, 0.01));
        expect(bandsAfterBoost[3], closeTo(0.0, 0.01));
        expect(scrollCtrl.offset, closeTo(scrollBefore, 0.5));

        // Hold band 2 again and drag DOWN -> must cut band 2 below 0 dB and
        // still NOT scroll the page!
        final cutGesture = await tester.startGesture(bandStart);
        await tester.pump(const Duration(milliseconds: 140));
        await cutGesture.moveBy(const Offset(-3, 52));
        await tester.pump();
        await cutGesture.up();
        await tester.pumpAndSettle();

        final bandsAfterCut = container.read(audioFxProvider).eqBands;
        expect(bandsAfterCut[2], lessThan(-4.0));
        expect(scrollCtrl.offset, closeTo(scrollBefore, 0.5));
        expect(tester.takeException(), isNull);
      },
    );
  });
}
